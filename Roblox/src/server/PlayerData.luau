-- 진행 상황 저장 (DataStore). 건물·업그레이드는 순서가 아니라 id로 저장해서, 나중에 건물을 추가·정렬해도 세이브가 깨지지 않는다.
-- 불러오기에 실패한 플레이어는 저장하지 않는다 (빈 진행으로 원래 세이브를 덮어쓰지 않게).
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared.GameData)
local Economy = require(Shared.Economy)
local SeaData = require(Shared.SeaData)
local FarmData = require(Shared.FarmData)
local DecorData = require(Shared.DecorData)

local PlayerData = {}

local STORE_NAME = "NakgopsaeSave_v1"
local SAVE_VERSION = 1

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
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
	end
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
	state.speedLevel = math.clamp(math.floor(tonumber(data.speedLevel) or 0), 0, Economy.Speed.maxLevel)
	for _, id in data.found or {} do
		if SeaData.byId[id] or FarmData.byId[id] then
			state.found[id] = true
		end
	end
	return state
end

-- 성공하면 (true, 상태, 마지막 저장 시각). DataStore가 없으면(저장 꺼짐) 새 게임으로 (true, 새 상태, nil).
-- 마지막 저장 시각은 "자리 비운 사이 번 낙곱새"를 계산하는 데 쓴다. 처음 온 사람은 nil.
function PlayerData.load(player: Player): (boolean, Economy.State, number?)
	if not store then
		return true, Economy.newState(), nil
	end
	local ok, data = withRetry("불러오기", function()
		return (store :: DataStore):GetAsync(keyOf(player))
	end)
	if not ok then
		return false, Economy.newState(), nil
	end
	local savedAt = if type(data) == "table" then tonumber(data.savedAt) else nil
	return true, deserialize(data), savedAt
end

function PlayerData.save(player: Player, state: Economy.State): boolean
	if not store then
		return false
	end
	local payload = serialize(state)
	local ok = withRetry("저장", function()
		return (store :: DataStore):UpdateAsync(keyOf(player), function()
			return payload
		end)
	end)
	return ok
end

PlayerData.isStudio = RunService:IsStudio()

return PlayerData
