-- 진행 상황 저장 (DataStore). 건물·업그레이드는 순서가 아니라 id로 저장해서, 나중에 건물을 추가·정렬해도 세이브가 깨지지 않는다.
-- 세이브 안전장치:
--  · 세션 잠금: 불러올 때 세이브에 "이 서버가 쓰는 중"(lock) 표시를 남긴다. 다른 서버가 잠근 세이브는 풀릴 때까지 기다리고,
--    끝내 안 풀리면 들어오지 않게 한다. 두 서버가 같은 세이브를 번갈아 덮어써 진행이 사라지는 일을 막는다.
--    잠금은 자동 저장 때마다 갱신하고 나갈 때 푼다. 서버가 갑자기 죽어 못 푼 잠금은 LOCK_STALE초가 지나면 넘겨받는다.
--  · 저장할 때 잠금 주인이 아직 이 서버인지 확인한다. 다른 서버가 넘겨받았으면 덮어쓰지 않는다 ("lost").
--  · 지금까지 번 총량(totalBaked)이 세이브보다 줄어드는 저장은 버그로 보고 하지 않는다.
--  · 불러올 때 원래 세이브를 백업 저장소에 한 벌 복사해 둔다 (문제가 생기면 되돌릴 수 있게).
--  · 불러오기에 실패한 플레이어는 저장하지 않는다 (빈 진행으로 원래 세이브를 덮어쓰지 않게).
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared.GameData)
local Economy = require(Shared.Economy)
local SeaData = require(Shared.SeaData)
local FarmData = require(Shared.FarmData)
local DecorData = require(Shared.DecorData)
local Missions = require(Shared.Missions)
local Titles = require(Shared.Titles)

local PlayerData = {}

local STORE_NAME = "NakgopsaeSave_v1"
local SAVE_VERSION = 1

local BACKUP_NAME = "NakgopsaeBackup_v1"
local LOCK_STALE = 300 -- 잠금이 이만큼(초) 갱신되지 않으면 주인 서버가 죽은 것으로 보고 넘겨받는다 (자동 저장은 60초마다 갱신)
local LOCK_WAIT_TRIES = 8 -- 다른 서버가 잠근 세이브를 기다리는 횟수 (앞 서버가 나가며 저장을 마칠 시간)
local LOCK_WAIT_SECONDS = 4

-- 이 서버를 나타내는 표시. 스튜디오는 JobId가 비어 있어 따로 만든다.
local SERVER_ID = if game.JobId ~= "" then game.JobId else "studio-" .. HttpService:GenerateGUID(false)

local store: DataStore? = nil
local backup: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
		backup = DataStoreService:GetDataStore(BACKUP_NAME)
	else
		warn("[PlayerData] DataStore를 쓸 수 없어 저장하지 않습니다:", result)
	end
end

local function keyOf(player: Player): string
	return "player_" .. player.UserId
end

local function withRetry<T>(label: string, fn: () -> T): (boolean, T?)
	for attempt = 1, 3 do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		warn(string.format("[PlayerData] %s 실패 (%d/3): %s", label, attempt, tostring(result)))
		task.wait(attempt)
	end
	return false, nil
end

local function serialize(state: Economy.State)
	local buildings, upgrades = {}, {}
	for i, building in GameData.buildings do
		if state.buildings[i] > 0 then
			buildings[building.id] = state.buildings[i]
		end
	end
	for i, upgrade in GameData.upgrades do
		if state.upgrades[i] then
			table.insert(upgrades, upgrade.id)
		end
	end
	local found = {}
	for id in state.found do
		table.insert(found, id)
	end
	return {
		version = SAVE_VERSION,
		savedAt = os.time(),
		cookies = state.cookies,
		totalBaked = state.totalBaked,
		handmade = state.handmade,
		clicks = state.clicks,
		playTime = state.playTime,
		buildings = buildings,
		upgrades = upgrades,
		found = found,
		speedLevel = state.speedLevel,
		rebirths = state.rebirths,
		runBaked = state.runBaked,
		missions = state.missions,
		musicOff = if state.musicOff then true else nil,
		tutorialDone = if state.tutorialDone then true else nil,
		hearts = if state.hearts > 0 then state.hearts else nil,
		title = state.title,
		receipts = if state.receipts and #state.receipts > 0 then state.receipts else nil,
		social = state.social,
		decorBag = if next(state.decorBag) then state.decorBag else nil,
		-- 바다 가방은 "id:구역" 글자로
		bag = (function()
			local list = {}
			for _, e in state.seaBag do
				table.insert(list, e.id .. ":" .. e.zone)
			end
			return if #list > 0 then list else nil
		end)(),
		best = (function()
			local list = {}
			for i, building in GameData.buildings do
				if (state.bestStages[i] or 0) > 0 then
					list[building.id] = state.bestStages[i]
				end
			end
			return list
		end)(),
		-- 꾸미기는 "id:x:z:r" 글자로 줄여서 저장한다
		decor = (function()
			local list = {}
			for _, e in state.decor do
				table.insert(list, string.format("%s:%d:%d:%d", e.id, e.x, e.z, e.r))
			end
			return list
		end)(),
	}
end

local function deserialize(data): Economy.State
	local state = Economy.newState()
	if type(data) ~= "table" then
		return state
	end
	state.cookies = tonumber(data.cookies) or 0
	state.totalBaked = tonumber(data.totalBaked) or state.cookies
	state.handmade = tonumber(data.handmade) or 0
	state.clicks = tonumber(data.clicks) or 0
	state.playTime = tonumber(data.playTime) or 0
	for i, building in GameData.buildings do
		state.buildings[i] = math.max(0, math.floor(tonumber((data.buildings or {})[building.id]) or 0))
		local best = if type(data.best) == "table" then tonumber(data.best[building.id]) else nil
		state.bestStages[i] = math.clamp(math.floor(best or 0), 0, #Economy.StageThresholds)
	end
	-- 예전 세이브는 기록이 없으니 지금 가진 건물부터 기억한다
	Economy.noteBest(state)
	local bought = {}
	for _, id in data.upgrades or {} do
		bought[id] = true
	end
	for i, upgrade in GameData.upgrades do
		state.upgrades[i] = bought[upgrade.id] == true
	end
	state.rebirths = math.max(0, math.floor(tonumber(data.rebirths) or 0))
	for _, line in (if type(data.decor) == "table" then data.decor else {}) do
		local id, x, z, r = string.match(tostring(line), "^([%w_]+):(%-?%d+):(%-?%d+):(%d)$")
		local entry = id and { id = id, x = tonumber(x) :: number, z = tonumber(z) :: number, r = tonumber(r) :: number }
		-- 규칙이 바뀌어 겹치거나 못 놓는 자리가 된 것은 버린다
		if entry and DecorData.canPlace(state.decor, entry) then
			table.insert(state.decor, entry)
		end
	end
	-- 환생이 생기기 전 세이브는 지금까지 번 것 전부가 이번 판
	state.runBaked = tonumber(data.runBaked) or state.totalBaked
	-- 일일 미션: 모르는 미션이 섞였거나 모양이 이상하면 버린다 (서버가 오늘 것으로 새로 만든다)
	local m = data.missions
	if type(m) == "table" and type(m.day) == "number" and type(m.slots) == "table" and #m.slots == 3 then
		local slots = {}
		for _, slot in m.slots do
			if type(slot) == "table" and Missions.byId[slot.id] then
				table.insert(slots, { id = slot.id, progress = math.max(0, tonumber(slot.progress) or 0), done = slot.done == true })
			end
		end
		if #slots == 3 then
			local round = math.max(1, math.floor(tonumber(m.round) or 1))
			state.missions = { day = m.day, slots = slots, bonus = m.bonus == true, round = round, nextAt = tonumber(m.nextAt) }
		end
	end
	state.musicOff = data.musicOff == true
	state.speedLevel = math.clamp(math.floor(tonumber(data.speedLevel) or 0), 0, Economy.Speed.maxLevel)
	for _, id in data.found or {} do
		if SeaData.byId[id] or FarmData.byId[id] then
			state.found[id] = true
		end
	end
	for _, line in (if type(data.bag) == "table" then data.bag else {}) do
		local id, zone = string.match(tostring(line), "^([%w_]+):(%d+)$")
		local entry = id and SeaData.byId[id]
		if entry and not entry.treasure and #state.seaBag < SeaData.BAG_MAX then
			table.insert(state.seaBag, { id = id :: string, zone = math.clamp(tonumber(zone) :: number, 1, #SeaData.zones) })
		end
	end
	state.hearts = math.max(0, math.floor(tonumber(data.hearts) or 0))
	-- 칭호: 모르는 id는 버린다 (열렸는지는 서버가 고를 때 다시 본다)
	if type(data.title) == "string" and Titles.byId[data.title] then
		state.title = data.title
	end
	-- 처리한 로벅스 구매 번호: 글자만, 최근 50개
	if type(data.receipts) == "table" then
		local list = {}
		for _, id in data.receipts do
			if type(id) == "string" and #list < 50 then
				table.insert(list, id)
			end
		end
		state.receipts = list
	end
	-- 가구 보관함: 모르는 가구는 버리고 개수는 0~999
	if type(data.decorBag) == "table" then
		for id, n in data.decorBag do
			local count = math.clamp(math.floor(tonumber(n) or 0), 0, DecorData.BagMaxEach)
			if type(id) == "string" and DecorData.byId[id] and count > 0 then
				state.decorBag[id] = count
			end
		end
	end
	-- 오늘 도와준 부지·하트 남긴 부지 (UserId 숫자 목록). 모양이 이상하면 버린다.
	local social = data.social
	if type(social) == "table" and type(social.day) == "number" then
		local function ids(list): { number }
			local out = {}
			for _, v in (if type(list) == "table" then list else {}) do
				local n = tonumber(v)
				if n and #out < 100 then
					table.insert(out, math.floor(n))
				end
			end
			return out
		end
		state.social = { day = social.day, helped = ids(social.helped), hearted = ids(social.hearted) }
	end
	-- 안내가 생기기 전부터 하던 사람(환생했거나, 재료를 가져와 봤거나, 많이 번 사람)은 안내를 다시 보여 주지 않는다
	state.tutorialDone = data.tutorialDone == true or state.rebirths > 0 or next(state.found) ~= nil or state.totalBaked >= 1e5
	return state
end

-- 접속(Player)마다 새 표시를 쓴다. 같은 서버에 나갔다 바로 다시 들어와도 앞 접속의 늦은 저장이 새 접속을 덮어쓰지 않게.
local tokens: { [Player]: string } = setmetatable({}, { __mode = "k" }) :: any

local function ownsLock(data, token: string?): boolean
	local lock = type(data) == "table" and data.lock
	return type(lock) == "table" and lock.server == SERVER_ID and lock.token == token
end

local function lockedByOther(data): boolean
	local lock = type(data) == "table" and data.lock
	return type(lock) == "table" and lock.server ~= SERVER_ID and os.time() - (tonumber(lock.at) or 0) < LOCK_STALE
end

-- 결과: (상태 글자, 진행, 마지막 저장 시각)
--  "ok": 불러오고 잠금까지 걸었다. DataStore가 없으면(저장 꺼짐) 새 게임으로 "ok".
--  "locked": 다른 서버가 아직 이 세이브를 쓰고 있다 (기다려도 안 풀림).
--  "error": DataStore 오류.
-- 마지막 저장 시각은 "자리 비운 사이 번 낙곱새"를 계산하는 데 쓴다. 처음 온 사람은 nil.
function PlayerData.load(player: Player): (string, Economy.State, number?)
	if not store then
		return "ok", Economy.newState(), nil
	end
	local key = keyOf(player)
	local token = HttpService:GenerateGUID(false)
	tokens[player] = token
	for attempt = 1, LOCK_WAIT_TRIES do
		local original
		local ok = withRetry("불러오기", function()
			return (store :: DataStore):UpdateAsync(key, function(data)
				original = data
				if lockedByOther(data) then
					return nil -- 바꾸지 않는다
				end
				local nextData = if type(data) == "table" then table.clone(data) else { version = SAVE_VERSION }
				nextData.lock = { server = SERVER_ID, token = token, at = os.time() }
				nextData.released = nil
				return nextData
			end)
		end)
		if not ok then
			return "error", Economy.newState(), nil
		end
		if not player.Parent then
			return "error", Economy.newState(), nil
		end
		if not lockedByOther(original) then
			-- 원래 세이브를 백업해 둔다 (실패해도 게임은 계속)
			if backup and type(original) == "table" then
				task.spawn(pcall, function()
					local copy = table.clone(original)
					copy.lock = nil
					copy.backedUpAt = os.time();
					(backup :: DataStore):SetAsync(key, copy)
				end)
			end
			local savedAt = if type(original) == "table" then tonumber(original.savedAt) else nil
			return "ok", deserialize(original), savedAt
		end
		if attempt < LOCK_WAIT_TRIES then
			task.wait(LOCK_WAIT_SECONDS)
		end
	end
	warn("[PlayerData] 다른 서버가 세이브를 쓰는 중이라 불러오지 않습니다:", player.Name)
	return "locked", Economy.newState(), nil
end

-- 결과: "ok"(저장함) · "lost"(다른 서버가 세이브를 넘겨받아 저장하지 않음) · "error"(DataStore 오류)
-- release가 true면 저장하면서 잠금을 푼다 (나갈 때).
function PlayerData.save(player: Player, state: Economy.State, release: boolean?): string
	if not store then
		return "error"
	end
	local payload = serialize(state)
	if release then
		payload.released = tokens[player] -- 이 서버는 손을 뗐다는 표시 (늦게 끝난 자동 저장이 잠금을 다시 걸지 않게)
	else
		payload.lock = { server = SERVER_ID, token = tokens[player], at = os.time() }
	end
	local result = "ok"
	local ok = withRetry("저장", function()
		result = "ok"
		return (store :: DataStore):UpdateAsync(keyOf(player), function(data)
			local lock = type(data) == "table" and data.lock
			if type(lock) == "table" and not ownsLock(data, tokens[player]) then
				result = "lost"
				return nil
			end
			-- 이미 나가며 저장을 마친 뒤에 끝난 늦은 자동 저장: 더 새 진행을 덮어쓰지 않는다
			if not release and type(data) == "table" and data.released == tokens[player] then
				result = "lost"
				return nil
			end
			-- 지금까지 번 총량은 줄지 않는다. 줄었다면 무언가 잘못된 것이니 덮어쓰지 않는다.
			if type(data) == "table" and (tonumber(data.totalBaked) or 0) > payload.totalBaked + 1 then
				result = "error"
				warn("[PlayerData] 저장하려는 진행이 세이브보다 적어서 저장하지 않습니다:", player.Name)
				return nil
			end
			return payload
		end)
	end)
	if not ok then
		return "error"
	end
	return result
end

-- 저장하지 않고 잠금만 푼다 (이번 접속을 저장하지 않기로 한 경우, 예: 스튜디오 DebugFresh)
function PlayerData.release(player: Player)
	if not store then
		return
	end
	withRetry("잠금 풀기", function()
		return (store :: DataStore):UpdateAsync(keyOf(player), function(data)
			if not ownsLock(data, tokens[player]) then
				return nil
			end
			local nextData = table.clone(data)
			nextData.lock = nil
			nextData.released = tokens[player]
			return nextData
		end)
	end)
end

PlayerData.isStudio = RunService:IsStudio()

return PlayerData
