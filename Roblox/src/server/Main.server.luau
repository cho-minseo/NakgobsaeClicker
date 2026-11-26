-- 서버 진입점. 플레이어가 들어오면 세이브를 불러와 부지를 주고, 낙곱새 계산은 전부 여기서 한다 (클라이언트는 보여 주기만).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared.GameData)
local Economy = require(Shared.Economy)
local Format = require(Shared.Format)
local Remotes = require(Shared.Remotes)
local PlayerData = require(script.Parent.PlayerData)
local Plots = require(script.Parent.Plots)

local AUTOSAVE_INTERVAL = 60
local SYNC_INTERVAL = 1
-- 사람이 누를 수 있는 속도보다 넉넉하게. 넘는 클릭은 버린다 (오토클릭 방지).
local MAX_CLICKS_PER_SECOND = 16

type Session = {
	state: Economy.State,
	production: Economy.Production,
	plot: any,
	canSave: boolean,
	clickTokens: number,
	dirty: boolean,
}

local sessions: { [Player]: Session } = {}

Format.setEnglish(false)
Plots.init()

local function recalc(session: Session)
	session.production = Economy.production(session.state)
	session.dirty = true
end

local function snapshot(session: Session)
	local s, p = session.state, session.production
	return {
		cookies = s.cookies,
		totalBaked = s.totalBaked,
		handmade = s.handmade,
		cps = p.cps,
		perClick = Economy.perClick(p),
		buildings = s.buildings,
		upgrades = s.upgrades,
	}
end

local function sync(player: Player, session: Session)
	session.dirty = false
	Remotes.State:FireClient(player, snapshot(session))
	local stats = player:FindFirstChild("leaderstats")
	if stats then
		(stats:FindFirstChild("낙곱새") :: StringValue).Value = Format.number(session.state.cookies)
	end
end

local function earn(session: Session, amount: number)
	session.state.cookies += amount
	session.state.totalBaked += amount
end

local function teleportToPlot(player: Player, session: Session)
	local character = player.Character
	if not character or not session.plot then
		return
	end
	local root = character:WaitForChild("HumanoidRootPart", 5)
	if root then
		character:PivotTo(Plots.spawnCFrame(session.plot) + Vector3.new(0, 3, 0))
	end
end

local function onPlayerAdded(player: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local cookies = Instance.new("StringValue")
	cookies.Name = "낙곱새"
	cookies.Value = "…"
	cookies.Parent = stats
	stats.Parent = player

	local ok, state = PlayerData.load(player)
	if not player.Parent then
		return
	end
	if not ok then
		warn("[Main] 세이브를 못 불러와서 이번 접속은 저장하지 않습니다:", player.Name)
	end

	local plot = Plots.claim(player)
	if not plot then
		player:Kick("서버가 가득 찼어요. 다른 서버로 들어와 주세요. (Server full)")
		return
	end

	local session: Session = {
		state = state,
		production = Economy.production(state),
		plot = plot,
		canSave = ok,
		clickTokens = MAX_CLICKS_PER_SECOND,
		dirty = true,
	}
	sessions[player] = session
	Plots.refresh(plot, state.buildings, false)
	sync(player, session)

	-- Studio 테스트 전용: 서버 명령줄에서 player:SetAttribute("DebugGrant", 숫자)로 낙곱새를 넣는다. 게시된 게임에서는 동작하지 않는다.
	if RunService:IsStudio() then
		player:GetAttributeChangedSignal("DebugGrant"):Connect(function()
			local amount = tonumber(player:GetAttribute("DebugGrant"))
			if amount then
				earn(session, amount)
				sync(player, session)
			end
		end)
	end

	player.CharacterAdded:Connect(function()
		task.defer(teleportToPlot, player, session)
	end)
	if player.Character then
		teleportToPlot(player, session)
	end
end

local function saveSession(player: Player, session: Session)
	if session.canSave then
		PlayerData.save(player, session.state)
	end
end

local function onPlayerRemoving(player: Player)
	local session = sessions[player]
	sessions[player] = nil
	Plots.release(player)
	if session then
		saveSession(player, session)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

-- 냄비 클릭: 자기 부지 냄비만 된다. 남의 냄비는 눌러도 아무 일 없음.
for _, plotModel in workspace:WaitForChild("Plots"):GetChildren() do
	local pot = plotModel:FindFirstChild("Pot")
	local click = pot and pot:FindFirstChildOfClass("ClickDetector")
	if not click then
		continue
	end
	click.MouseClick:Connect(function(player)
		local session = sessions[player]
		if not session or session.plot.click ~= click then
			return
		end
		if session.clickTokens < 1 then
			return
		end
		session.clickTokens -= 1
		local amount = Economy.perClick(session.production)
		earn(session, amount)
		session.state.handmade += amount
		session.state.clicks += 1
		session.dirty = true
		Remotes.Clicked:FireClient(player, amount)
	end)
end

Remotes.Buy.OnServerEvent:Connect(function(player, kind, index, amount)
	local session = sessions[player]
	if not session or type(index) ~= "number" then
		return
	end
	local state = session.state
	if kind == "building" then
		if not GameData.buildings[index] or not table.find(Economy.BuyAmounts, amount) then
			return
		end
		local cost = Economy.buildingCost(index, state.buildings[index], amount)
		if state.cookies < cost then
			return
		end
		state.cookies -= cost
		state.buildings[index] += amount
		recalc(session)
		Plots.refresh(session.plot, state.buildings, true)
		Remotes.Purchased:FireClient(player, "building", index)
	elseif kind == "upgrade" then
		local upgrade = GameData.upgrades[index]
		if not upgrade or not Economy.isUpgradeAvailable(state, index) or state.cookies < upgrade.cost then
			return
		end
		state.cookies -= upgrade.cost
		state.upgrades[index] = true
		recalc(session)
		Remotes.Purchased:FireClient(player, "upgrade", index)
	else
		return
	end
	sync(player, session)
end)

-- 생산: 매 프레임 조금씩 벌고, 1초마다 화면에 보낸다.
local syncTimer, saveTimer = 0, 0
RunService.Heartbeat:Connect(function(dt)
	syncTimer += dt
	saveTimer += dt
	for player, session in sessions do
		earn(session, session.production.cps * dt)
		session.state.playTime += dt
		session.clickTokens = math.min(MAX_CLICKS_PER_SECOND, session.clickTokens + MAX_CLICKS_PER_SECOND * dt)
	end
	if syncTimer >= SYNC_INTERVAL then
		syncTimer = 0
		for player, session in sessions do
			sync(player, session)
		end
	end
	if saveTimer >= AUTOSAVE_INTERVAL then
		saveTimer = 0
		for player, session in sessions do
			task.spawn(saveSession, player, session)
		end
	end
end)

-- 서버가 꺼질 때 모두 저장 (최대 30초까지 기다려 준다)
game:BindToClose(function()
	local pending = 0
	for player, session in sessions do
		pending += 1
		task.spawn(function()
			saveSession(player, session)
			pending -= 1
		end)
	end
	local started = os.clock()
	while pending > 0 and os.clock() - started < 25 do
		task.wait(0.1)
	end
end)
