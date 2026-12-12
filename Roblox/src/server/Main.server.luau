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
local Golden = require(script.Parent.Golden)
local Expedition = require(script.Parent.Expedition)
local MarketplaceService = game:GetService("MarketplaceService")
local Passes = require(Shared.Passes)
local Farm = require(script.Parent.Farm)
local Decor = require(script.Parent.Decor)
local Leaderboard = require(script.Parent.Leaderboard)
local Missions = require(Shared.Missions)
local Titles = require(Shared.Titles)
local SeaData = require(Shared.SeaData)
local Helpers = require(script.Parent.Helpers)
local Gifts = require(script.Parent.Gifts)
local DecorData = require(Shared.DecorData)

local AUTOSAVE_INTERVAL = 60
local SYNC_INTERVAL = 1
-- 사람이 누를 수 있는 속도보다 넉넉하게. 넘는 클릭은 버린다 (오토클릭 방지).
local MAX_CLICKS_PER_SECOND = 16
-- 광장 황금 낙곱새: 두 명 이상 있을 때 가끔 광장 가운데 떨어진다. 먼저 누른 사람이 갖는다.
local PLAZA_GOLDEN_INTERVAL = { 150, 270 }
local PLAZA_GOLDEN_LIFETIME = 20
-- 친구 부스트: 같은 서버에 있는 로블록스 친구 1명당 생산 +10%, 최대 +30%
local FRIEND_BOOST_EACH = 0.1
local FRIEND_BOOST_MAX = 0.3
-- 꺼 둔 동안 벌기: 자리를 비운 시간 × 초당 생산의 절반. 최대 8시간까지, 1분 미만은 없음.
local OFFLINE_RATE = 0.5
local OFFLINE_MAX_SECONDS = 8 * 3600
local OFFLINE_MIN_SECONDS = 60
-- 이웃 냄비 저어 주기: 누가 내 냄비를 젓는 동안(마지막으로 누른 뒤 HELP_WINDOW초) 생산 +20%. 여러 명이어도 +20%까지.
local HELP_BOOST = 0.2
local HELP_WINDOW = 3
-- 남의 부지를 그날 처음 도와주면 덤: 내 초당 생산 × 이만큼 (막 시작한 사람도 받을 만큼은 준다)
local HELP_TIP_SECONDS = 60
local HELP_TIP_MIN = 50
-- 엄마·친구 도우미: 최근 HELPER_QUIET초 동안 진짜 사람이 안 도와줬으면 가끔 와서 HELPER_STAY초 동안 저어 준다
local HELPER_FIRST = { 240, 360 } -- 들어와서 첫 방문까지
local HELPER_INTERVAL = { 540, 660 } -- 그다음 방문 간격 (약 10분)
local HELPER_STAY = 60
local HELPER_QUIET = 600

-- 가구 선물 시간: 서버 시계로 15분마다(매시 7:30, 22:30, 37:30, 52:30) 3분 동안, 15초마다 내 부지에 상자가 하나씩 떨어진다
local GIFT_PERIOD = 900
local GIFT_OFFSET = 450 -- 정각에서 7분 30초 밀어서, 미션 세트(15분)와 겹치지 않을 때가 많게
local GIFT_DURATION = 180
local GIFT_EVERY = 15

type Session = {
	state: Economy.State,
	production: Economy.Production,
	plot: any,
	canSave: boolean,
	lost: boolean?, -- 다른 서버가 세이브를 넘겨받음 (더 저장하지 않는다)
	clickTokens: number,
	dirty: boolean,
	frenzyLeft: number, -- 대박 장사(생산 ×7) 남은 시간
	goldenTimer: number, -- 다음 내 부지 황금 낙곱새까지 남은 시간
	goldenRemove: (() -> ())?, -- 지금 떠 있는 내 황금 낙곱새 (없으면 nil)
	friendBoost: number, -- 친구 부스트 (0.2 = +20%)
	doubleIncome: boolean, -- 낙곱새 2배 게임패스
	ownedPasses: { [string]: boolean }, -- 가진 게임패스 이름 (칭호용)
	helpedUntil: number, -- 이 시각(os.clock)까지 누가 내 냄비를 젓는 중 → 생산 +20%
	helperName: string?, -- 지금 젓고 있는 사람 이름 (화면 표시용)
	lastHumanHelp: number, -- 진짜 사람이 마지막으로 도와준 시각 (os.clock, 없으면 -무한)
	helpToastAt: number, -- "누가 도와주고 있어요" 알림을 마지막으로 띄운 시각 (너무 자주 안 띄우게)
	nextHelperAt: number, -- 다음 엄마·친구 방문 시각 (os.clock)
	helperRemove: (() -> ())?, -- 지금 와 있는 도우미 (없으면 nil)
	helperKind: number, -- 다음에 올 도우미 (Helpers.kinds 번호, 번갈아)
	giftRemove: (() -> ())?, -- 지금 떠 있는 가구 선물 상자
	giftKey: string?, -- 마지막으로 상자를 떨어뜨린 차례 ("이벤트 시작:번호")
	giftEvent: number?, -- 지금 참여 중인 가구 선물 시간 (시작 시각)
	giftOpened: number, -- 이번 가구 선물 시간에 연 상자 수
	indexDone: { sea: boolean, farm: boolean }?, -- 지난번 동기화 때 도감 완성 여부 (새로 완성되면 축하)
}

local sessions: { [Player]: Session } = {}
local grantRebirthSkip: (Player, Session) -> () -- 환생 건너뛰기 (아래 로벅스 상품 칸에서 채운다)
-- 아래 "함께 장사하기"에서 채운다 (디버그 명령과 냄비 클릭이 먼저 이름을 알아야 해서 미리 선언)
local helpedByHuman: (Player, Session, string) -> ()
local receiveHeart: (Player, Session, string) -> ()
local helperVisit: (Player, Session) -> ()
local giftDebugStart: number? = nil -- Studio 테스트: 가구 선물 시간을 이 시각부터 연다

Format.setEnglish(false)
Plots.init()

local function recalc(session: Session)
	session.production = Economy.production(session.state)
	session.dirty = true
end

-- 광장 황금 낙곱새 타이머 (화면 카운트다운에도 보낸다)
local plazaGoldenTimer = 0
local plazaGoldenUp = false

-- 게임패스 × 환생 × 도감 완성 배율 (모든 수입에 곱한다)
local function incomeMult(session: Session): number
	local pass = if session.doubleIncome then Passes.double.multiplier else 1
	return pass * Economy.rebirthMultiplier(session.state.rebirths) * (1 + Titles.indexBonus(session.state.found))
end

local function helpBoost(session: Session): number
	return if os.clock() < session.helpedUntil then HELP_BOOST else 0
end

local function cpsNow(session: Session): number
	local frenzy = if session.frenzyLeft > 0 then GameData.frenzyMultiplier else 1
	return session.production.cps * frenzy * (1 + session.friendBoost + helpBoost(session)) * incomeMult(session)
end

-- 가구 판매가 기준 초당 수입 (대박 장사·도움 부스트 같은 잠깐짜리는 빼고, 게임패스·환생은 넣는다)
local function sellBase(session: Session): number
	return session.production.cps * incomeMult(session)
end

local function randomBetween(range: { number }): number
	return range[1] + math.random() * (range[2] - range[1])
end

-- 대박 장사 중에는 냄비를 직접 누를 때 받는 양도 같은 배수로 늘어난다
local function clickFrenzy(session: Session): number
	return if session.frenzyLeft > 0 then GameData.frenzyMultiplier else 1
end

local function snapshot(session: Session)
	local s, p = session.state, session.production
	return {
		cookies = s.cookies,
		totalBaked = s.totalBaked,
		handmade = s.handmade,
		cps = cpsNow(session),
		frenzy = session.frenzyLeft,
		friendBoost = session.friendBoost,
		helpBoost = helpBoost(session),
		helpedBy = if helpBoost(session) > 0 then session.helperName else nil,
		hearts = s.hearts,
		found = s.found,
		seaBag = s.seaBag,
		speedLevel = s.speedLevel,
		rebirths = s.rebirths,
		runBaked = s.runBaked,
		decor = s.decor,
		decorBag = s.decorBag,
		sellBase = sellBase(session),
		missions = s.missions,
		tutorialDone = s.tutorialDone == true,
		missionLeft = Missions.secondsLeft(),
		missionRound = if s.missions then s.missions.round or 1 else 1,
		-- 지금 끝내면 받을 상 (미션 하나 / 셋 다). 초당 생산이 늘면 함께 는다.
		missionReward = {
			each = Missions.reward(p.cps, incomeMult(session), false, if s.missions then s.missions.round else 1),
			all = Missions.reward(p.cps, incomeMult(session), true, if s.missions then s.missions.round else 1),
		},
		-- 다 끝냈으면 다음 세트까지 남은 초 (자정이 더 빠르면 자정까지)
		missionNext = if s.missions and s.missions.nextAt then math.max(0, math.min(s.missions.nextAt - os.time(), Missions.secondsLeft())) else nil,
		-- 다음 황금 낙곱새까지 남은 초. 지금 떠 있으면 0, 광장은 두 명 이상일 때만 (아니면 nil)
		goldenIn = if session.goldenRemove then 0 else session.goldenTimer,
		plazaIn = if #Players:GetPlayers() >= 2 then (if plazaGoldenUp then 0 else plazaGoldenTimer) else nil,
		perClick = Economy.perClick(p) * incomeMult(session) * clickFrenzy(session),
		doubleIncome = session.doubleIncome,
		ownedPasses = session.ownedPasses,
		title = s.title or Titles.default,
		clicks = s.clicks,
		playTime = s.playTime,
		buildings = s.buildings,
		upgrades = s.upgrades,
	}
end

local function sync(player: Player, session: Session)
	session.dirty = false
	-- 도감을 방금 다 채웠으면 축하 (처음 들어왔을 때 이미 채워져 있던 건 알리지 않는다)
	local found = session.state.found
	local done = { sea = Titles.seaComplete(found), farm = Titles.farmComplete(found) }
	local before = session.indexDone
	if before then
		for _, kind in { "sea", "farm" } do
			if (done :: any)[kind] and not (before :: any)[kind] then
				Remotes.Announce:FireClient(player, "indexComplete", { kind = kind })
			end
		end
	end
	session.indexDone = done
	Remotes.State:FireClient(player, snapshot(session))
	local stats = player:FindFirstChild("leaderstats")
	if stats then
		local cookieStat = stats:FindFirstChild("낙곱새") :: StringValue
		-- 순위표 숫자는 서버가 한국어 단위(만·억)로 적는다. 영어 화면은 Amount를 보고 다시 적는다.
		cookieStat:SetAttribute("Amount", session.state.cookies)
		cookieStat.Value = Format.number(session.state.cookies)
		local rebirthStat = stats:FindFirstChild("환생") :: IntValue?
		if rebirthStat then
			rebirthStat.Value = session.state.rebirths
		end
	end
end

-- 머리 위 "환생 N" 표 (한 번이라도 환생했을 때만)
-- 머리 위 이름표: 위에 칭호, 아래에 환생 횟수 (환생 전이면 칭호만)
local function pill(parent: Instance, name: string, order: number): TextLabel
	local label = parent:FindFirstChild(name) :: TextLabel?
	if label then
		return label
	end
	local made = Instance.new("TextLabel")
	made.Name = name
	made.LayoutOrder = order
	made.Size = UDim2.fromOffset(0, 26)
	made.AutomaticSize = Enum.AutomaticSize.X
	made.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	made.TextSize = 17
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0, 13)
	round.Parent = made
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = made
	made.Parent = parent
	return made
end

local function updateRebirthTag(player: Player, rebirths: number)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not head then
		return
	end
	local tag = head:FindFirstChild("RebirthTag") :: BillboardGui?
	if not tag then
		local billboard = Instance.new("BillboardGui")
		billboard.Name = "RebirthTag"
		billboard.Size = UDim2.fromOffset(240, 58)
		billboard.StudsOffset = Vector3.new(0, 3.1, 0)
		billboard.MaxDistance = 80
		billboard.LightInfluence = 0
		local list = Instance.new("UIListLayout")
		list.FillDirection = Enum.FillDirection.Vertical
		list.HorizontalAlignment = Enum.HorizontalAlignment.Center
		list.VerticalAlignment = Enum.VerticalAlignment.Bottom
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Padding = UDim.new(0, 4)
		list.Parent = billboard
		billboard.Parent = head
		tag = billboard
	end
	local session = sessions[player]
	local t = Titles.byId[session and session.state.title or Titles.default] or Titles.byId[Titles.default]
	-- 칭호는 동그라미 없이 글씨만: 칭호 색 글씨 + 짙은 테두리 (어느 배경에서도 읽히게)
	local titleLabel = pill(tag :: BillboardGui, "Title", 1)
	titleLabel.BackgroundTransparency = 1
	titleLabel.TextSize = 22
	-- 칭호 색을 조금 밝혀 짙은 테두리 위에서 또렷하게 (갈색·보라 같은 어두운 칭호도 읽히게)
	titleLabel.TextColor3 = t.color:Lerp(Color3.new(1, 1, 1), 0.3)
	local stroke = titleLabel:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(40, 24, 16)
	stroke.Thickness = 2.5
	stroke.Parent = titleLabel
	titleLabel.Text = t.name
	titleLabel:SetAttribute("TextEn", t.nameEn)
	local label = pill(tag :: BillboardGui, "Label", 2)
	label.Visible = rebirths > 0
	label.BackgroundColor3 = Color3.fromRGB(226, 64, 42)
	label.TextColor3 = Color3.fromRGB(253, 246, 232)
	label:SetAttribute("TextEn", "Rebirth " .. rebirths)
	label.Text = "환생 " .. rebirths
end

local function earn(session: Session, amount: number)
	session.state.cookies += amount
	session.state.totalBaked += amount
	session.state.runBaked += amount
end

-- ---------------------------------------------------------------- 일일 미션
-- 오늘 미션이 아니면 새로 정한다 (자정을 넘겨도 접속 중에 바뀐다)
local function ensureMissions(player: Player, session: Session): Missions.State
	local today = Missions.today()
	local m = session.state.missions
	if not m or m.day ~= today then
		m = Missions.newState(today, player.UserId)
		session.state.missions = m
		session.dirty = true
	elseif not m.nextAt and m.bonus then
		-- 새 세트 시간이 생기기 전에 셋 다 끝낸 세이브: 다음 세트 시각이 없어 자정까지 멈춰 있었다 → 지금부터 15분 뒤
		m.nextAt = os.time() + Missions.REFILL_SECONDS
		session.dirty = true
	end
	if m.nextAt and os.time() >= m.nextAt then
		-- 다 끝내고 15분이 지났으면 오늘의 다음 세트
		m = Missions.newState(today, player.UserId, (m.round or 1) + 1)
		session.state.missions = m
		session.dirty = true
		Remotes.Announce:FireClient(player, "missionNew", m.round)
	end
	return m
end

-- kind 종류 미션을 amount만큼 진행한다. 다 채우면 바로 상을 주고 화면에 알린다.
-- item을 주면 그 재료만 세는 미션(예: 바지락 3개)도 함께 진행한다.
local function missionProgress(player: Player, session: Session, kind: string, amount: number, item: string?)
	local m = ensureMissions(player, session)
	for index, slot in m.slots do
		local def = Missions.byId[slot.id]
		if slot.done or not def or def.kind ~= kind or (def.item ~= nil and def.item ~= item) then
			continue
		end
		slot.progress = math.min(def.target, slot.progress + amount)
		session.dirty = true
		if slot.progress >= def.target then
			slot.done = true
			local reward = Missions.reward(session.production.cps, incomeMult(session), false, m.round)
			earn(session, reward)
			Remotes.Announce:FireClient(player, "missionDone", { index = index, id = slot.id, amount = reward })
			local all = true
			for _, other in m.slots do
				all = all and other.done
			end
			if all and not m.bonus then
				m.bonus = true
				m.nextAt = os.time() + Missions.REFILL_SECONDS
				local bonus = Missions.reward(session.production.cps, incomeMult(session), true, m.round)
				earn(session, bonus)
				task.delay(1.5, function()
					if player.Parent then
						Remotes.Announce:FireClient(player, "missionAll", { amount = bonus })
					end
				end)
			end
		end
	end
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

-- 식재료 원정 (바다 길) 시작
Expedition.init({
	sessionOf = function(player: Player)
		return sessions[player]
	end,
	earn = earn,
	sync = sync,
	plotOf = Plots.of,
	mission = function(player: Player, kind: string, amount: number, item: string?)
		local session = sessions[player]
		if session then
			missionProgress(player, session, kind, amount, item)
		end
	end,
	walkSpeedOf = function(player: Player): number
		local session = sessions[player]
		return Economy.walkSpeed(if session then session.state.speedLevel or 0 else 0)
	end,
	incomeMult = function(player: Player): number
		local session = sessions[player]
		return if session then incomeMult(session) else 1
	end,
})

-- 시골 장터 (밭·목장) 시작
Farm.init({
	sessionOf = function(player: Player)
		return sessions[player]
	end,
	mission = function(player: Player, kind: string, amount: number, item: string?)
		local session = sessions[player]
		if session then
			missionProgress(player, session, kind, amount, item)
		end
	end,
	earn = earn,
	sync = sync,
	incomeMult = function(player: Player): number
		local session = sessions[player]
		return if session then incomeMult(session) else 1
	end,
})

-- 내 부지 꾸미기
Decor.init({
	sessionOf = function(player: Player)
		return sessions[player]
	end,
	sync = sync,
	plotOf = Plots.of,
	sellBase = function(player: Player): number
		local session = sessions[player]
		return if session then sellBase(session) else 0
	end,
	earn = earn,
})

-- 명예의 전당 게시판: 광장 밖 잔디, 분수 뒤(30도, 반지름 45)에서 광장 가운데를 본다
do
	local a = math.rad(30)
	local pos = Vector3.new(math.sin(a) * 45, 0.2, math.cos(a) * 45)
	Leaderboard.init(workspace, CFrame.lookAt(pos, Vector3.new(0, 0.2, 0)), {
		eachSaveable = function(fn)
			for player, session in sessions do
				if session.canSave and not session.lost then
					fn(player, session.state.totalBaked)
				end
			end
		end,
	})
end

-- 게임 안에서 게임패스를 사면 바로 적용
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
	local session = sessions[player]
	if not purchased or not session or passId == 0 then
		return
	end
	if passId == Passes.double.id then
		session.doubleIncome = true
		session.ownedPasses.double = true
		sync(player, session)
		Remotes.Announce:FireClient(player, "passBought", { pass = "double" })
	end
	-- 가구 꾸러미: 사면 그 스타일 가구를 바로 놓을 수 있다
	for name, pass in Passes :: any do
		if typeof(pass) == "table" and pass.id == passId and string.sub(name, -3) == "Set" then
			session.ownedPasses[name] = true
			sync(player, session)
			Remotes.Announce:FireClient(player, "bundleBought", { pass = name })
		end
	end
	-- 로벅스 칭호: 사면 바로 달아 준다
	for _, t in Titles.list do
		local pass = t.pass and (Passes :: any)[t.pass]
		if pass and pass.id == passId and t.pass ~= "double" then
			session.ownedPasses[t.pass :: string] = true
			session.state.title = t.id
			updateRebirthTag(player, session.state.rebirths)
			sync(player, session)
			Remotes.Announce:FireClient(player, "titleBought", { id = t.id })
		end
	end
end)

-- ---------------------------------------------------------------- 함께 장사하기 (저어 주기 · 하트 · 엄마·친구 도우미)
-- 오늘 도와준 부지·하트 남긴 부지 목록 (한국 날짜가 바뀌면 비운다)
local function socialToday(state: Economy.State): { day: number, helped: { number }, hearted: { number } }
	local today = Missions.today()
	if not state.social or state.social.day ~= today then
		state.social = { day = today, helped = {}, hearted = {} }
	end
	return state.social :: any
end

-- 누군가(진짜 사람) 내 냄비를 한 번 저었다 → HELP_WINDOW초 동안 +20%
function helpedByHuman(host: Player, hostSession: Session, name: string)
	local was = os.clock() < hostSession.helpedUntil
	hostSession.helpedUntil = math.max(hostSession.helpedUntil, os.clock() + HELP_WINDOW)
	hostSession.helperName = name
	hostSession.lastHumanHelp = os.clock()
	if not was then
		sync(host, hostSession)
		if os.clock() - hostSession.helpToastAt > 30 then
			hostSession.helpToastAt = os.clock()
			Remotes.Announce:FireClient(host, "helped", { name = name, boost = HELP_BOOST })
		end
	end
end

-- 내 부지에 하트가 왔다 (보상 없이 간판 숫자와 알림만)
function receiveHeart(host: Player, hostSession: Session, name: string)
	hostSession.state.hearts += 1
	hostSession.dirty = true
	Plots.setHearts(hostSession.plot, hostSession.state.hearts)
	Remotes.Announce:FireClient(host, "heartGot", { name = name, total = hostSession.state.hearts })
	sync(host, hostSession)
end

-- 엄마·친구가 와서 HELPER_STAY초 동안 냄비를 저어 준다 (번갈아 온다)
function helperVisit(player: Player, session: Session)
	local kind = Helpers.kinds[session.helperKind] or Helpers.kinds[1]
	session.helperKind = session.helperKind % #Helpers.kinds + 1
	session.nextHelperAt = math.huge -- 가고 나서 다시 정한다
	local plot = session.plot
	session.helpedUntil = math.max(session.helpedUntil, os.clock() + HELPER_STAY)
	session.helperName = kind.name
	sync(player, session)
	Remotes.Announce:FireClient(player, "helperCame", { name = kind.name, nameEn = kind.nameEn, seconds = HELPER_STAY, boost = HELP_BOOST })
	-- 평상 옆(냄비를 보고 선 기준 왼쪽) 땅 위
	local stand = (plot.origin * CFrame.new(9.3, 0, -30)).Position
	local remove = Helpers.spawn(kind, stand, plot.pot.Position, plot.model)
	session.helperRemove = remove
	task.delay(HELPER_STAY, function()
		if session.helperRemove == remove then
			remove()
			session.helperRemove = nil
			session.nextHelperAt = os.clock() + randomBetween(HELPER_INTERVAL)
			if sessions[player] == session then
				sync(player, session)
			end
		end
	end)
end

-- ---------------------------------------------------------------- 친구 부스트
-- 친구 여부는 로블록스 서버에 물어봐야 해서 느리다. 한 번 물어본 짝은 기억해 둔다.
local friendCache: { [string]: boolean } = {}
local function areFriends(a: Player, b: Player): boolean
	local lo, hi = math.min(a.UserId, b.UserId), math.max(a.UserId, b.UserId)
	local key = lo .. ":" .. hi
	if friendCache[key] == nil then
		local ok, result = pcall(a.IsFriendsWith, a, b.UserId)
		friendCache[key] = ok and result == true
	end
	return friendCache[key]
end

-- 누가 들어오거나 나가면 모두의 친구 부스트를 다시 센다.
local function refreshFriendBoosts()
	for player, session in sessions do
		local count = 0
		for other in sessions do
			if other ~= player and other.Parent and areFriends(player, other) then
				count += 1
			end
		end
		-- Studio 테스트 전용: player:SetAttribute("DebugFriends", 숫자)로 친구 수를 흉내 낸다
		if RunService:IsStudio() and tonumber(player:GetAttribute("DebugFriends")) then
			count = tonumber(player:GetAttribute("DebugFriends")) :: number
		end
		local boost = math.min(count * FRIEND_BOOST_EACH, FRIEND_BOOST_MAX)
		if sessions[player] == session and session.friendBoost ~= boost then
			session.friendBoost = boost
			sync(player, session)
		end
	end
end

-- 자리 비운 동안 번 낙곱새를 준다. 황금 낙곱새·친구 부스트는 빼고 기본 생산으로만 센다.
local function grantOffline(player: Player, session: Session, seconds: number)
	if seconds < OFFLINE_MIN_SECONDS then
		return
	end
	seconds = math.min(seconds, OFFLINE_MAX_SECONDS)
	local amount = session.production.cps * seconds * OFFLINE_RATE * incomeMult(session)
	if amount < 1 then
		return
	end
	earn(session, amount)
	sync(player, session)
	Remotes.Announce:FireClient(player, "offline", amount, seconds)
end

local function onPlayerAdded(player: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local cookies = Instance.new("StringValue")
	cookies.Name = "낙곱새"
	cookies.Value = "…"
	cookies.Parent = stats
	local rebirthStat = Instance.new("IntValue")
	rebirthStat.Name = "환생"
	rebirthStat.Parent = stats
	stats.Parent = player

	local status, state, savedAt = PlayerData.load(player)
	local ok = status == "ok"
	if not player.Parent then
		if ok then
			task.spawn(PlayerData.release, player)
		end
		return
	end
	-- 세이브를 못 불러오면 들여보내지 않는다. 저장 안 되는 채로 놀다가 진행을 잃는 것보다 낫다.
	if status == "locked" then
		player:Kick("이전 서버에서 저장을 마무리하고 있어요. 잠시 후 다시 들어와 주세요. (Your save is still in use by another server. Please rejoin in a moment.)")
		return
	elseif not ok then
		player:Kick("세이브를 불러오지 못했어요. 잠시 후 다시 들어와 주세요. (Couldn't load your save. Please rejoin in a moment.)")
		return
	end

	local plot = Plots.claim(player)
	if not plot then
		task.spawn(PlayerData.release, player)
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
		frenzyLeft = 0,
		goldenTimer = randomBetween(GameData.goldenSpawnInterval),
		goldenRemove = nil,
		friendBoost = 0,
		doubleIncome = false,
		ownedPasses = {},
		helpedUntil = 0,
		helperName = nil,
		lastHumanHelp = -math.huge,
		helpToastAt = -math.huge,
		nextHelperAt = os.clock() + randomBetween(HELPER_FIRST),
		helperRemove = nil,
		helperKind = math.random(1, #Helpers.kinds),
		giftRemove = nil,
		giftKey = nil,
		giftEvent = nil,
		giftOpened = 0,
	}
	sessions[player] = session
	ensureMissions(player, session)
	-- 저장해 둔 음악 설정 (Music.client가 이 속성을 본다)
	player:SetAttribute("MusicOff", state.musicOff == true)
	-- 게임패스를 가졌는지 로블록스에 물어본다 (느려서 기다리지 않고 따로)
	for name, pass in Passes :: any do
		if pass.id ~= 0 and not pass.product then
			task.spawn(function()
				local owns, result = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.id)
				if owns and result and sessions[player] == session then
					session.ownedPasses[name] = true
					if name == "double" then
						session.doubleIncome = true
					end
					sync(player, session)
				end
			end)
		end
	end
	Economy.noteBest(state)
	Plots.refresh(plot, state.buildings, false, state.bestStages)
	Plots.setRebirths(plot, state.rebirths)
	Plots.setHearts(plot, state.hearts)
	Decor.load(plot, state.decor, state.decorBag)
	sync(player, session)
	task.spawn(refreshFriendBoosts)
	-- 화면 스크립트가 준비될 시간을 조금 주고 알려 준다
	if savedAt and ok then
		local away = os.time() - savedAt
		task.delay(3, function()
			if sessions[player] == session then
				grantOffline(player, session, away)
			end
		end)
	end
	if RunService:IsStudio() then
		player:GetAttributeChangedSignal("DebugFriends"):Connect(refreshFriendBoosts)
	end

	-- Studio 테스트 전용: 서버 명령줄에서 player:SetAttribute("DebugGrant", 숫자)로 낙곱새를 넣는다. 게시된 게임에서는 동작하지 않는다.
	if RunService:IsStudio() then
		player:GetAttributeChangedSignal("DebugGrant"):Connect(function()
			local amount = tonumber(player:GetAttribute("DebugGrant"))
			if amount then
				earn(session, amount)
				sync(player, session)
			end
		end)
		-- player:SetAttribute("DebugHarbor", true): 바다 항구로 보낸다
		player:GetAttributeChangedSignal("DebugHarbor"):Connect(function()
			if player:GetAttribute("DebugHarbor") then
				player:SetAttribute("DebugHarbor", nil)
				Expedition.toHarbor(player)
			end
		end)
		-- player:SetAttribute("DebugCarry", "재료id"): 그 바다 재료를 머리에 인 상태로 만든다
		player:GetAttributeChangedSignal("DebugCarry"):Connect(function()
			local id = player:GetAttribute("DebugCarry")
			if typeof(id) == "string" then
				player:SetAttribute("DebugCarry", nil)
				local entry = SeaData.byId[id]
				if entry and not player:GetAttribute("Carrying") then
					Expedition.carry(player, entry.item, entry.zone)
				end
			end
		end)
		-- player:SetAttribute("DebugFound", "id,id,..."): 도감을 이 재료들만 찾은 상태로 바꾼다 ("" = 비우기)
		player:GetAttributeChangedSignal("DebugFound"):Connect(function()
			local list = player:GetAttribute("DebugFound")
			if typeof(list) == "string" then
				player:SetAttribute("DebugFound", nil)
				table.clear(session.state.found)
				for id in string.gmatch(list, "[^,]+") do
					session.state.found[id] = true
				end
				sync(player, session)
			end
		end)
		-- player:SetAttribute("DebugRebirthSkip", true): 환생 건너뛰기를 산 것처럼 (로벅스 없이)
		player:GetAttributeChangedSignal("DebugRebirthSkip"):Connect(function()
			if player:GetAttribute("DebugRebirthSkip") then
				player:SetAttribute("DebugRebirthSkip", nil)
				grantRebirthSkip(player, session)
			end
		end)
		-- player:SetAttribute("DebugPass", "titleGold"): 그 게임패스를 가진 것처럼 (칭호 시험)
		player:GetAttributeChangedSignal("DebugPass"):Connect(function()
			local name = player:GetAttribute("DebugPass")
			if type(name) == "string" then
				player:SetAttribute("DebugPass", nil)
				session.ownedPasses[name] = true
				sync(player, session)
			end
		end)
		-- player:SetAttribute("DebugDouble", true/false): 낙곱새 2배 게임패스를 가진 것처럼
		player:GetAttributeChangedSignal("DebugDouble"):Connect(function()
			local on = player:GetAttribute("DebugDouble")
			if on ~= nil then
				player:SetAttribute("DebugDouble", nil)
				session.doubleIncome = on == true
				session.ownedPasses.double = if on == true then true else nil
				sync(player, session)
			end
		end)
		-- player:SetAttribute("DebugMission", "종류:양"): 일일 미션을 그만큼 진행한다 (예: "click:300", "play:900")
		-- "next:초": 다 끝낸 뒤 다음 세트까지 남은 시간을 그만큼으로 줄인다 (예: "next:5")
		player:GetAttributeChangedSignal("DebugMission"):Connect(function()
			local kind, amount = string.match(tostring(player:GetAttribute("DebugMission") or ""), "^(%a+):([%d%.]+)$")
			if kind == "next" then
				player:SetAttribute("DebugMission", nil)
				local m = session.state.missions
				if m and m.nextAt then
					m.nextAt = os.time() + (tonumber(amount) :: number)
				end
				sync(player, session)
			elseif kind then
				player:SetAttribute("DebugMission", nil)
				missionProgress(player, session, kind, tonumber(amount) :: number)
				sync(player, session)
			end
		end)
		-- player:SetAttribute("DebugRebirths", 숫자): 환생 횟수를 바꾼다
		player:GetAttributeChangedSignal("DebugRebirths"):Connect(function()
			local n = tonumber(player:GetAttribute("DebugRebirths"))
			if n then
				player:SetAttribute("DebugRebirths", nil)
				session.state.rebirths = math.max(0, math.floor(n))
				updateRebirthTag(player, session.state.rebirths)
				Plots.setRebirths(session.plot, session.state.rebirths)
				sync(player, session)
			end
		end)
		-- player:SetAttribute("DebugFarm", true): 시골 장터 입구로 보낸다
		player:GetAttributeChangedSignal("DebugFarm"):Connect(function()
			if player:GetAttribute("DebugFarm") then
				player:SetAttribute("DebugFarm", nil)
				Farm.toFarm(player)
			end
		end)
		-- player:SetAttribute("DebugOffline", 초): 그만큼 자리를 비웠다가 돌아온 것처럼 낙곱새를 받는다
		player:GetAttributeChangedSignal("DebugOffline"):Connect(function()
			local seconds = tonumber(player:GetAttribute("DebugOffline"))
			if seconds then
				grantOffline(player, session, seconds)
			end
		end)
		-- player:SetAttribute("DebugFresh", true): 처음 온 플레이어처럼 0부터 (이번 접속은 저장하지 않아 실제 기록은 그대로)
		player:GetAttributeChangedSignal("DebugFresh"):Connect(function()
			if player:GetAttribute("DebugFresh") then
				session.canSave = false
				session.state = Economy.newState()
				recalc(session)
				Plots.refresh(session.plot, session.state.buildings, false, session.state.bestStages)
				Plots.setRebirths(session.plot, 0)
				Plots.setHearts(session.plot, 0)
				updateRebirthTag(player, 0)
				Decor.load(session.plot, session.state.decor, session.state.decorBag)
				sync(player, session)
			end
		end)
		-- player:SetAttribute("DebugGift", true): 가구 선물 시간을 지금 시작한다 (서버 전체)
		player:GetAttributeChangedSignal("DebugGift"):Connect(function()
			if player:GetAttribute("DebugGift") then
				player:SetAttribute("DebugGift", nil)
				giftDebugStart = workspace:GetServerTimeNow()
			end
		end)
		-- player:SetAttribute("DebugHelper", "mom"|"friend"): 엄마·친구 도우미를 지금 부른다
		player:GetAttributeChangedSignal("DebugHelper"):Connect(function()
			local id = player:GetAttribute("DebugHelper")
			if id then
				player:SetAttribute("DebugHelper", nil)
				for i, kind in Helpers.kinds do
					if kind.id == id then
						session.helperKind = i
					end
				end
				session.lastHumanHelp = -math.huge
				session.nextHelperAt = 0
			end
		end)
		-- player:SetAttribute("DebugHelpedBy", "이름"): 그 이름의 이웃이 내 냄비를 한 번 저어 준 것처럼
		player:GetAttributeChangedSignal("DebugHelpedBy"):Connect(function()
			local name = player:GetAttribute("DebugHelpedBy")
			if name then
				player:SetAttribute("DebugHelpedBy", nil)
				helpedByHuman(player, session, tostring(name))
			end
		end)
		-- player:SetAttribute("DebugHeartFrom", "이름"): 그 이름의 이웃이 하트를 남긴 것처럼
		player:GetAttributeChangedSignal("DebugHeartFrom"):Connect(function()
			local name = player:GetAttribute("DebugHeartFrom")
			if name then
				player:SetAttribute("DebugHeartFrom", nil)
				receiveHeart(player, session, tostring(name))
			end
		end)
	end

	player.CharacterAdded:Connect(function(character)
		task.defer(teleportToPlot, player, session)
		character:WaitForChild("Head", 5)
		updateRebirthTag(player, session.state.rebirths)
	end)
	if player.Character then
		teleportToPlot(player, session)
		updateRebirthTag(player, session.state.rebirths)
	end
end

-- 지금 진행 중인 저장 수. 서버가 꺼질 때 이게 0이 될 때까지 기다린다.
local savesInFlight = 0
local function saveSession(player: Player, session: Session, leaving: boolean?)
	if session.lost then
		return
	end
	savesInFlight += 1
	if session.canSave then
		local result = PlayerData.save(player, session.state, leaving)
		if result == "lost" and not leaving then
			-- 다른 서버가 이 세이브를 넘겨받았다. 여기서 더 놀면 진행이 저장되지 않으니 내보낸다.
			session.lost = true
			player:Kick("다른 서버에서 같은 계정으로 들어와서 이 서버는 닫았어요. (You joined from another server.)")
		end
	elseif leaving then
		PlayerData.release(player) -- 저장은 안 하지만 잠금은 풀어 준다
	end
	savesInFlight -= 1
end

local function onPlayerRemoving(player: Player)
	local session = sessions[player]
	sessions[player] = nil
	if session and session.goldenRemove then
		session.goldenRemove()
	end
	if session and session.helperRemove then
		session.helperRemove()
		session.helperRemove = nil
	end
	if session and session.giftRemove then
		session.giftRemove()
		session.giftRemove = nil
	end
	if session and session.plot then
		Decor.clear(session.plot)
	end
	Plots.release(player)
	task.spawn(refreshFriendBoosts)
	if session then
		saveSession(player, session, true)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

-- 냄비 클릭: 내 냄비를 누르면 내가 벌고, 남의 냄비를 누르면 "저어 주기"
-- (나는 내 냄비를 누른 것과 똑같이 벌고, 주인은 젓는 동안 생산 +20%)
for _, plot in Plots.all() do
	local click = plot.click
	click.MouseClick:Connect(function(player)
		local session = sessions[player]
		if not session or session.clickTokens < 1 then
			return
		end
		local host = plot.owner
		local helping = session.plot ~= plot
		local hostSession = host and sessions[host]
		if helping and (not hostSession or host == player) then
			return -- 빈 부지 냄비
		end
		session.clickTokens -= 1
		local amount = Economy.perClick(session.production) * incomeMult(session) * clickFrenzy(session)
		earn(session, amount)
		session.state.handmade += amount
		session.state.clicks += 1
		session.dirty = true
		Remotes.Clicked:FireClient(player, amount, if helping then plot.pot else nil)
		missionProgress(player, session, "click", 1)
		if helping and host and hostSession then
			helpedByHuman(host, hostSession, player.DisplayName)
			-- 이 부지를 오늘 처음 도와줬으면 덤
			local social = socialToday(session.state)
			if not table.find(social.helped, host.UserId) and #social.helped < 100 then
				table.insert(social.helped, host.UserId)
				local tip = math.floor(math.max(session.production.cps * HELP_TIP_SECONDS, HELP_TIP_MIN) * incomeMult(session))
				earn(session, tip)
				Remotes.Announce:FireClient(player, "helpTip", { name = host.DisplayName, amount = tip })
				sync(player, session)
			end
		end
	end)
end

-- ---------------------------------------------------------------- 하트
for _, plot in Plots.all() do
	plot.heartPrompt.Triggered:Connect(function(player)
		local session = sessions[player]
		local host = plot.owner
		local hostSession = host and sessions[host]
		if not session or not host or not hostSession or host == player then
			return
		end
		local social = socialToday(session.state)
		if table.find(social.hearted, host.UserId) then
			Remotes.Announce:FireClient(player, "heartAlready", { name = host.DisplayName })
			return
		end
		if #social.hearted >= 100 then
			return
		end
		table.insert(social.hearted, host.UserId)
		session.dirty = true
		Remotes.Announce:FireClient(player, "heartSent", { name = host.DisplayName })
		receiveHeart(host, hostSession, player.DisplayName)
	end)
end

-- ---------------------------------------------------------------- 황금 낙곱새
-- 먹으면 반반 확률로: 행운(가진 낙곱새의 15%, 단 초당 생산 15분어치까지) 또는 대박 장사(77초 동안 생산 ×7).
local function claimGolden(player: Player, session: Session, plaza: boolean)
	local result
	if math.random() < 0.5 then
		local fromBank = session.state.cookies * GameData.luckyBankRatio
		local fromCps = session.production.cps * GameData.luckyMaxCpsSeconds
		local reward = (math.min(fromBank, fromCps) + 13) * incomeMult(session)
		earn(session, reward)
		result = { effect = "lucky", amount = reward, plaza = plaza }
	else
		session.frenzyLeft = GameData.frenzyDuration
		result = { effect = "frenzy", duration = GameData.frenzyDuration, multiplier = GameData.frenzyMultiplier, plaza = plaza }
	end
	Remotes.Golden:FireClient(player, result)
	missionProgress(player, session, "golden", 1)
	sync(player, session)
end

-- 내 부지의 빈 잔디 위 아무 곳 (평상·가게·건물 칸을 피해서 앞쪽 띠나 내 가게 양옆)
-- 어느 쪽에 나타났는지도 돌려준다 (냄비를 보고 선 기준: +Z가 앞, -X가 오른쪽)
local function randomPlotSpot(plot): (CFrame, string)
	local x, z, where
	if math.random() < 0.5 then
		x, z, where = math.random(-38, 38), math.random(-54, -46), "entrance"
	else
		local side = if math.random() < 0.5 then -1 else 1
		-- 건물 줄(z -14 뒤)은 피해서 내 가게 양옆 잔디에
		x, z, where = side * math.random(20, 62), math.random(-54, -20), if side < 0 then "right" else "left"
	end
	return plot.origin * CFrame.new(x, 4, z), where
end

local function spawnPlotGolden(player: Player, session: Session)
	if session.goldenRemove then
		return
	end
	local spot, where = randomPlotSpot(session.plot)
	Remotes.Announce:FireClient(player, "plotSpawned", where, GameData.goldenLifetime)
	session.goldenRemove = Golden.spawn(session.plot.model, spot, GameData.goldenLifetime, function(clicker)
		-- 내 부지 황금 낙곱새는 나만 먹을 수 있다
		if clicker ~= player or sessions[player] ~= session then
			return false
		end
		claimGolden(player, session, false)
		return true
	end)
	task.delay(GameData.goldenLifetime + 1, function()
		session.goldenRemove = nil
	end)
end

plazaGoldenTimer = randomBetween(PLAZA_GOLDEN_INTERVAL)
local function spawnPlazaGolden()
	if plazaGoldenUp then
		return
	end
	plazaGoldenUp = true
	local angle = math.random() * math.pi * 2
	local spot = CFrame.new(math.cos(angle) * 14, 6, math.sin(angle) * 14)
	Golden.spawn(workspace, spot, PLAZA_GOLDEN_LIFETIME, function(clicker)
		local session = sessions[clicker]
		if not session then
			return false
		end
		claimGolden(clicker, session, true)
		Remotes.Announce:FireAllClients("plazaClaimed", clicker.DisplayName)
		return true
	end, true)
	Remotes.Announce:FireAllClients("plazaSpawned", nil, PLAZA_GOLDEN_LIFETIME)
	task.delay(PLAZA_GOLDEN_LIFETIME + 1, function()
		plazaGoldenUp = false
	end)
end

-- Studio 테스트 전용: 서버 명령줄에서 player:SetAttribute("DebugGolden", "plot" 또는 "plaza")
if RunService:IsStudio() then
	Players.PlayerAdded:Connect(function(player)
		player:GetAttributeChangedSignal("DebugGolden"):Connect(function()
			local kind = player:GetAttribute("DebugGolden")
			local session = sessions[player]
			if kind == "plot" and session then
				spawnPlotGolden(player, session)
			elseif kind == "plaza" then
				spawnPlazaGolden()
			end
			player:SetAttribute("DebugGolden", nil)
		end)
	end)
end

-- 설정 저장: 음악 끄기, 처음 해 보기 안내 끝냄
Remotes.Setting.OnServerEvent:Connect(function(player, key, value)
	local session = sessions[player]
	if not session or type(value) ~= "boolean" then
		return
	end
	if key == "music" then
		session.state.musicOff = value
		player:SetAttribute("MusicOff", value)
	elseif key == "tutorial" and value then
		session.state.tutorialDone = true
		sync(player, session)
	end
end)

-- ---------------------------------------------------------------- 칭호
local function titleProgress(state: Economy.State): Titles.Progress
	return { clicks = state.clicks, totalBaked = state.totalBaked, rebirths = state.rebirths, found = state.found, hearts = state.hearts, decor = state.decor, playTime = state.playTime }
end

Remotes.Title.OnServerEvent:Connect(function(player, action, id)
	local session = sessions[player]
	if not session or action ~= "equip" or type(id) ~= "string" then
		return
	end
	local t = Titles.byId[id]
	if not t or not Titles.unlocked(t, titleProgress(session.state), session.ownedPasses) then
		return
	end
	session.state.title = if id == Titles.default then nil else id
	updateRebirthTag(player, session.state.rebirths)
	sync(player, session)
end)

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
		Economy.noteBest(state)
		Plots.refresh(session.plot, state.buildings, true, state.bestStages)
		Remotes.Purchased:FireClient(player, "building", index)
		missionProgress(player, session, "buy", amount)
	elseif kind == "speed" then
		local level = state.speedLevel or 0
		if level >= Economy.Speed.maxLevel then
			return
		end
		local cost = Economy.speedCost(level)
		if state.cookies < cost then
			return
		end
		state.cookies -= cost
		state.speedLevel = level + 1
		Expedition.refreshSpeed(player)
		Remotes.Purchased:FireClient(player, "speed", state.speedLevel)
	elseif kind == "rebirth" then
		-- 낙곱새·건물·업그레이드·손으로 번 양을 처음으로. 도감·신발·게임패스·누적 기록은 그대로.
		if state.runBaked < Economy.rebirthGoal(state.rebirths) then
			return
		end
		local fresh = Economy.newState()
		state.cookies = 0
		state.handmade = 0
		state.runBaked = 0
		state.buildings = fresh.buildings
		state.upgrades = fresh.upgrades
		state.rebirths += 1
		state.tutorialDone = true -- 환생까지 했으면 처음 해 보기 안내는 다시 안 띄운다
		recalc(session)
		Plots.refresh(session.plot, state.buildings, false, state.bestStages)
		Plots.setRebirths(session.plot, state.rebirths)
		updateRebirthTag(player, state.rebirths)
		Remotes.Purchased:FireClient(player, "rebirth", state.rebirths)
		Remotes.Announce:FireAllClients("rebirth", { name = player.DisplayName, count = state.rebirths, self = player })
		task.spawn(saveSession, player, session)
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

-- ---------------------------------------------------------------- 환생 건너뛰기 (로벅스 개발자 상품)
-- 낙곱새·건물·업그레이드는 그대로 두고 환생 횟수만 1 올린다 (수입 배수·환생 보상·환생 가구도 함께).
-- 같은 구매를 두 번 주지 않도록 처리한 구매 번호를 세이브에 남기고, 저장에 성공해야 "줬다"고 답한다.
function grantRebirthSkip(player: Player, session: Session)
	local state = session.state
	state.rebirths += 1
	state.tutorialDone = true
	recalc(session)
	Plots.setRebirths(session.plot, state.rebirths)
	updateRebirthTag(player, state.rebirths)
	Remotes.Purchased:FireClient(player, "rebirthSkip", state.rebirths)
	Remotes.Announce:FireAllClients("rebirth", { name = player.DisplayName, count = state.rebirths, self = player })
	sync(player, session)
end

MarketplaceService.ProcessReceipt = function(info)
	local product = Passes.rebirthSkip
	if product.id == 0 or info.ProductId ~= product.id then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local player = Players:GetPlayerByUserId(info.PlayerId)
	local session = player and sessions[player]
	if not player or not session or session.lost then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- 다음에 들어왔을 때 로블록스가 다시 묻는다
	end
	local state = session.state
	local receipts = state.receipts or {}
	state.receipts = receipts
	if table.find(receipts, info.PurchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	grantRebirthSkip(player, session)
	table.insert(receipts, info.PurchaseId)
	while #receipts > 50 do
		table.remove(receipts, 1)
	end
	if session.canSave then
		if PlayerData.save(player, state) ~= "ok" then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
	elseif not RunService:IsStudio() then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- ---------------------------------------------------------------- 가구 선물 시간
-- 지금 열려 있으면 (true, 시작 시각), 아니면 (false, 다음 시작 시각). 서버 시계 기준이라 모두 같은 때 열린다.
local function giftPhase(now: number): (boolean, number)
	if giftDebugStart and now - giftDebugStart < GIFT_DURATION then
		return true, giftDebugStart
	end
	local t = (now - GIFT_OFFSET) % GIFT_PERIOD
	local start = now - t
	if t < GIFT_DURATION then
		return true, start
	end
	return false, start + GIFT_PERIOD
end

-- 내 부지 앞쪽 잔디 (평상 양옆, 냄비에서 잘 보이는 곳). 가게·건물 줄·입구 길은 피한다.
local function giftSpot(plot): CFrame
	local side = if math.random() < 0.5 then -1 else 1
	return plot.origin * CFrame.new(side * math.random(16, 36), 0.5, math.random(-50, -22))
end

local function openGift(player: Player, session: Session)
	local it = DecorData.roll()
	local bag = session.state.decorBag
	bag[it.id] = math.min((bag[it.id] or 0) + 1, DecorData.BagMaxEach)
	session.giftOpened += 1
	local rarity = DecorData.rarityOf(it)
	Remotes.Announce:FireClient(player, "giftOpened", { id = it.id, rarity = rarity.id, count = bag[it.id] })
	if rarity.id == "legendary" then
		Remotes.Announce:FireAllClients("giftLegend", { name = player.DisplayName, id = it.id, self = player })
	end
	sync(player, session)
end

local function dropGift(player: Player, session: Session)
	if session.giftRemove then
		session.giftRemove()
	end
	session.giftRemove = Gifts.spawn(session.plot.model, giftSpot(session.plot), GIFT_EVERY, function(clicker)
		-- 내 부지 상자는 나만 연다
		if clicker ~= player or sessions[player] ~= session then
			return false
		end
		session.giftRemove = nil
		openGift(player, session)
		return true
	end)
end

local giftWasActive = false
local function updateGifts()
	local now = workspace:GetServerTimeNow()
	local active, at = giftPhase(now)
	-- 화면 카운트다운용 (클라이언트는 GetServerTimeNow와 비교한다)
	ReplicatedStorage:SetAttribute("GiftEndsAt", if active then at + GIFT_DURATION else nil)
	ReplicatedStorage:SetAttribute("GiftNextAt", if active then nil else at)
	if active then
		local key = string.format("%d:%d", at, math.floor((now - at) / GIFT_EVERY))
		for player, session in sessions do
			if not session.plot then
				continue
			end
			if session.giftEvent ~= at then
				session.giftEvent = at
				session.giftOpened = 0
				Remotes.Announce:FireClient(player, "giftStart", { seconds = math.ceil(at + GIFT_DURATION - now), every = GIFT_EVERY })
			end
			if session.giftKey ~= key then
				session.giftKey = key
				dropGift(player, session)
			end
		end
	elseif giftWasActive then
		for player, session in sessions do
			if session.giftEvent then
				Remotes.Announce:FireClient(player, "giftEnd", { opened = session.giftOpened })
				session.giftEvent = nil
			end
		end
	end
	giftWasActive = active
end

-- 생산: 매 프레임 조금씩 벌고, 1초마다 화면에 보낸다.
local syncTimer, saveTimer = 0, 0
RunService.Heartbeat:Connect(function(dt)
	syncTimer += dt
	saveTimer += dt
	for player, session in sessions do
		earn(session, cpsNow(session) * dt)
		session.state.playTime += dt
		session.clickTokens = math.min(MAX_CLICKS_PER_SECOND, session.clickTokens + MAX_CLICKS_PER_SECOND * dt)
		if session.frenzyLeft > 0 then
			session.frenzyLeft = math.max(0, session.frenzyLeft - dt)
			if session.frenzyLeft == 0 then
				sync(player, session) -- 대박 장사가 끝나면 화면 숫자를 바로 맞춘다
			end
		end
		if not session.helperRemove and os.clock() >= session.nextHelperAt then
			if os.clock() - session.lastHumanHelp < HELPER_QUIET then
				session.nextHelperAt = os.clock() + 120 -- 이웃이 도와주고 있으니 나중에 다시 본다
			else
				helperVisit(player, session)
			end
		end
		if not session.goldenRemove then
			session.goldenTimer -= dt
			if session.goldenTimer <= 0 then
				session.goldenTimer = randomBetween(GameData.goldenSpawnInterval)
				spawnPlotGolden(player, session)
			end
		end
	end
	updateGifts()
	if #Players:GetPlayers() >= 2 and not plazaGoldenUp then
		plazaGoldenTimer -= dt
		if plazaGoldenTimer <= 0 then
			plazaGoldenTimer = randomBetween(PLAZA_GOLDEN_INTERVAL)
			spawnPlazaGolden()
		end
	end
	if syncTimer >= SYNC_INTERVAL then
		local elapsed = syncTimer
		syncTimer = 0
		for player, session in sessions do
			missionProgress(player, session, "play", elapsed)
			ensureMissions(player, session) -- 다음 세트 시간이 됐으면 바꾼다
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
-- 아직 남은 사람을 저장하고, 방금 나간 사람의 저장(PlayerRemoving에서 시작한 것)이 끝날 때까지도 기다린다.
-- 마지막 사람이 나가면 서버가 바로 닫히므로, 이걸 기다리지 않으면 그 사람의 마지막 진행이 사라진다.
game:BindToClose(function()
	for player, session in sessions do
		task.spawn(saveSession, player, session, true)
	end
	task.wait() -- 위에서 시작한 저장들이 숫자를 올릴 틈
	local started = os.clock()
	while savesInFlight > 0 and os.clock() - started < 25 do
		task.wait(0.1)
	end
end)
