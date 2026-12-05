-- 식재료 원정. 광장 동쪽 '바다 길' 문으로 들어가면 멀리 떨어진 바다 지역(항구 → 갯벌 → 앞바다 → 깊은 바다)으로 간다.
--  · 바다에 흩어진 재료를 주워 머리에 이고, 내 부지(냄비)까지 가져오면 낙곱새를 받는다.
--  · 항구·광장·부지는 안전 구역. 바다 길 위에서만 싸울 수 있다.
--      - 뜰채: 앞의 사람을 밀쳐 날려 보낸다. 재료를 들고 있었으면 그 자리에 떨어뜨린다 (누구나 주울 수 있다).
--      - 먹물 덫: 재료를 든 채 밟으면 몇 초 동안 못 움직인다.
--  · 처음 가져온 재료는 바다 도감에 올라가고, 한 구역을 다 채우면 뜰채가 강해진다.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SeaData = require(Shared.SeaData)
local Remotes = require(Shared.Remotes)

local Expedition = {}

-- ---------------------------------------------------------------- 배치
local SEA_X = 1000 -- 바다 지역 시작 x (부지·광장과 멀리 떨어뜨린다)
local HARBOR_LENGTH = 60
local ZONE_LENGTH = 130
local WIDTH = 72
local FIGHT_START_X = SEA_X + HARBOR_LENGTH -- 이보다 바다 쪽이면 싸움 구역
local POINTS_PER_ZONE = 7
local RESPAWN_SECONDS = 6
local DROPPED_LIFETIME = 20
local STUN_SECONDS = 3
local NET_COOLDOWN = 1.2
local CARRY_SPEED = 14
local NORMAL_SPEED = 16
local HOME_RADIUS = 58 -- 부지 가운데에서 이만큼 안이면 "집에 도착"

-- 헤엄 구간: 앞바다와 깊은 바다 사이 물길. 깊은 바다(와 보물 제단)로 가려면 헤엄쳐 건너야 한다.
--  · 물에서는 느리고(SWIM_SPEED_RATE), 뜰채를 못 쓰고 맞지도 않는다.
--  · 물 위를 오가는 해파리에 쏘이면 잠깐 못 움직인다 (재료를 들었든 안 들었든).
local SWIM_AFTER = 2 -- 이 구역 다음에 물길
local SWIM_LENGTH = 48 -- 지형 칸(4) 배수
local SWIM_DEPTH = 12
local SWIM_SPEED_RATE = 0.6
local JELLY_COUNT = 5
local JELLY_RADIUS = 3.6
local JELLY_STUN = 2

local PLAZA_GATE = CFrame.new(31, 0.5, 0) * CFrame.Angles(0, math.rad(90), 0) -- 광장 동쪽 가장자리
local HARBOR_ARRIVAL = CFrame.new(SEA_X + 22, 4, 0) * CFrame.Angles(0, math.rad(-90), 0) -- 바다 쪽(+X)을 보고 선다
local PLAZA_ARRIVAL = CFrame.new(24, 4, 0) * CFrame.Angles(0, math.rad(90), 0) -- 광장 쪽(-X)을 보고 선다

local COLORS = {
	wood = Color3.fromRGB(150, 98, 58),
	woodDark = Color3.fromRGB(112, 70, 40),
	rock = Color3.fromRGB(96, 92, 88),
	gate = Color3.fromRGB(70, 170, 230),
	ink = Color3.fromRGB(12, 10, 16),
	cream = Color3.fromRGB(253, 246, 232),
	ink2 = Color3.fromRGB(58, 36, 24),
}

local api -- Main에서 넘겨주는 함수들 (init 참고)
local root: Folder
local rng = Random.new()
local carrying: { [Player]: { item: SeaData.Item, zone: number, visual: Model } } = {}
local stunnedUntil: { [Player]: number } = {}
local lastSwing: { [Player]: number } = {}

-- 오늘의 보물 (아래 "오늘의 보물" 부분 참고)
local TREASURE_ALTAR = Vector3.new(FIGHT_START_X + ZONE_LENGTH * 3 + SWIM_LENGTH - 16, 2.6, 0) -- 깊은 바다 끝 제단 위
local treasure = {
	state = "waiting", -- waiting(기다리는 중) · ground(바닥에 있음) · carried(누가 들고 있음) · claimed(오늘 주인이 정해짐)
	item = nil :: SeaData.Item?,
	start = 0,
	finish = 0,
	removeGround = nil :: (() -> ())?,
	holder = nil :: Player?,
}
local placeTreasure: (Vector3) -> ()
local startTreasure: () -> ()
local function isTreasure(it: SeaData.Item): boolean
	return it.rarity == "treasure"
end

local function part(props): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

-- 앞뒤 양면에 글씨가 있는 판자 간판. 카메라를 따라 도는 말풍선(BillboardGui)은 가까이 가면 화면을 크게 가려서 쓰지 않는다.
-- cframe의 앞(-Z)과 뒤 양쪽에서 읽힌다.
local function board(cframe: CFrame, text: string, width: number)
	local plank = part({ Name = "SignBoard", Size = Vector3.new(width, 3, 0.5), CFrame = cframe, Color = COLORS.woodDark, Material = Enum.Material.Wood })
	plank.Parent = root
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0
		gui.Parent = plank
		local t = Instance.new("TextLabel")
		t.Size = UDim2.new(1, -16, 1, -16)
		t.Position = UDim2.fromOffset(8, 8)
		t.BackgroundColor3 = COLORS.cream
		t.TextColor3 = COLORS.ink2
		t.Font = Enum.Font.GothamBold
		t.TextScaled = true
		-- "한국어|English": 한국어는 그대로 쓰고, 영어는 속성으로 붙여 둔다 (Localize.client가 영어 화면에서 바꿔 보여 준다)
		local ko, en = string.match(text, "^(.-)|(.*)$")
		t.Text = ko or text
		t:SetAttribute("TextEn", en)
		t.Parent = gui
		Instance.new("UICorner", t).CornerRadius = UDim.new(0.2, 0)
		local pad = Instance.new("UIPadding", t)
		pad.PaddingLeft = UDim.new(0.04, 0)
		pad.PaddingRight = UDim.new(0.04, 0)
		pad.PaddingTop = UDim.new(0.1, 0)
		pad.PaddingBottom = UDim.new(0.1, 0)
	end
	return plank
end

local function zoneStartX(z: number): number
	return FIGHT_START_X + (z - 1) * ZONE_LENGTH + (if z > SWIM_AFTER then SWIM_LENGTH else 0)
end

local SWIM_X0 = FIGHT_START_X + SWIM_AFTER * ZONE_LENGTH
local SWIM_X1 = SWIM_X0 + SWIM_LENGTH
local function inWater(position: Vector3): boolean
	return position.X > SWIM_X0 and position.X < SWIM_X1 and math.abs(position.Z) < WIDTH / 2 and position.Y < 2.5
end
local swimming: { [Player]: boolean } = {}
local jellyImmuneUntil: { [Player]: number } = {}

local function inFightZone(position: Vector3): boolean
	return position.X > FIGHT_START_X and position.X < zoneStartX(#SeaData.zones + 1) and math.abs(position.Z) < WIDTH / 2 + 4
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- ---------------------------------------------------------------- 재료 모양 (파트로 만든 작은 해산물)
local function ingredientModel(it: SeaData.Item): Model
	local m = Instance.new("Model")
	m.Name = "Visual"
	local c = it.color
	local function add(props)
		local p = part(props)
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Color = props.Color or c
		p.Parent = m
		return p
	end
	-- 3D 모델(ServerStorage.SeaModels)이 있으면 그것을 쓴다. 원래 색과 가까우면 무늬를 살리고, 아니면 재료 색으로 칠한다.
	local seaModels = ServerStorage:FindFirstChild("SeaModels")
	local name = if it.shape == "crab" then "Crab"
		elseif it.shape == "octopus" then "Octopus"
		elseif it.shape == "clam" then "Clam"
		elseif it.shape == "shrimp" then "Shrimp"
		elseif it.id == "silver_hairtail" then "Ribbonfish"
		else "Monkfish"
	local mesh = seaModels and seaModels:FindFirstChild(name)
	if mesh and mesh:IsA("MeshPart") then
		local p = mesh:Clone()
		local base = p:GetAttribute("BaseColor")
		local look = p:FindFirstChildWhichIsA("SurfaceAppearance")
		local close = typeof(base) == "Color3" and math.abs(base.R - c.R) + math.abs(base.G - c.G) + math.abs(base.B - c.B) < 0.45
		local legacy = name == "Crab" or name == "Octopus"
		if legacy then
			if look and not close then
				look:Destroy()
			end
		else
			-- 생성기가 요청 상자보다 작게 만든 메시도 기존 줍기 크기에 맞춘다.
			local size = p.Size
			local span = if name == "Ribbonfish" then 2.35 elseif name == "Clam" then 1.9 else 2.05
			p.Size = size * (span / math.max(size.X, size.Y, size.Z))
			if it.id == "razor_clam" or it.id == "mussel" then
				p.Size *= Vector3.new(0.72, 0.9, 1.15)
			end
			p.CFrame = CFrame.identity
			if look then
				look.Color = c
			end
		end
		p.Color = c
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Material = Enum.Material.SmoothPlastic
		p.Parent = m
	elseif it.shape == "octopus" then
		add({ Shape = Enum.PartType.Ball, Size = Vector3.new(1.8, 1.8, 1.8), CFrame = CFrame.new(0, 0.7, 0) })
		for k = 0, 7 do
			local a = k / 8 * math.pi * 2
			add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.3, 0.32, 0.32), CFrame = CFrame.new(math.cos(a) * 0.75, -0.2, math.sin(a) * 0.75) * CFrame.Angles(0, -a, math.rad(-35)) })
		end
		add({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.35, 0.35, 0.35), CFrame = CFrame.new(-0.35, 0.85, -0.8), Color = Color3.new(1, 1, 1) })
		add({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.35, 0.35, 0.35), CFrame = CFrame.new(0.35, 0.85, -0.8), Color = Color3.new(1, 1, 1) })
	elseif it.shape == "shrimp" then
		for k = 0, 5 do
			local a = k / 5 * math.rad(150)
			local size = 1.1 - k * 0.13
			add({ Shape = Enum.PartType.Ball, Size = Vector3.new(size, size, size), CFrame = CFrame.new(math.cos(a) * 0.9, math.sin(a) * 0.9, 0) })
		end
		add({ Size = Vector3.new(0.15, 0.15, 1.6), CFrame = CFrame.new(0.9, 0.3, -0.6) * CFrame.Angles(math.rad(20), 0, 0) })
	elseif it.shape == "crab" then
		add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 1.8, 1.8), CFrame = CFrame.Angles(0, 0, math.rad(90)) })
		for _, side in { -1, 1 } do
			add({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.7, 0.7, 0.7), CFrame = CFrame.new(side * 1.2, 0.2, -0.7) })
			for k = 0, 2 do
				add({ Size = Vector3.new(0.9, 0.15, 0.15), CFrame = CFrame.new(side * 1.1, -0.15, -0.3 + k * 0.4) * CFrame.Angles(0, 0, side * math.rad(-25)) })
			end
		end
	elseif it.shape == "clam" then
		add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.35, 1.7, 1.4), CFrame = CFrame.new(0, 0, 0.1) * CFrame.Angles(0, math.rad(90), math.rad(90)) * CFrame.Angles(math.rad(-20), 0, 0) })
		add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.35, 1.7, 1.4), CFrame = CFrame.new(0, 0, -0.1) * CFrame.Angles(0, math.rad(90), math.rad(90)) * CFrame.Angles(math.rad(20), 0, 0) })
	else -- fish
		add({ Shape = Enum.PartType.Ball, Size = Vector3.new(1.8, 1.4, 1.4), CFrame = CFrame.new() })
		add({ Size = Vector3.new(0.15, 1, 0.9), CFrame = CFrame.new(1.1, 0, 0) * CFrame.Angles(math.rad(45), 0, 0) })
		add({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.3, 0.3, 0.3), CFrame = CFrame.new(-0.5, 0.95, 0), Color = Color3.fromRGB(255, 240, 150), Material = Enum.Material.Neon })
		add({ Size = Vector3.new(0.08, 0.6, 0.08), CFrame = CFrame.new(-0.5, 0.65, 0) })
	end
	-- 희귀할수록 빛난다
	if it.rarity ~= "common" then
		local glow = m:GetChildren()[1] :: BasePart
		local light = Instance.new("PointLight")
		light.Color = SeaData.Rarity[it.rarity].color
		light.Range = if it.rarity == "legend" or it.rarity == "treasure" then 14 else 8
		light.Brightness = 1.5
		light.Parent = glow
		if it.rarity == "epic" or it.rarity == "legend" or it.rarity == "treasure" then
			local sparkle = Instance.new("ParticleEmitter")
			sparkle.Color = ColorSequence.new(SeaData.Rarity[it.rarity].color)
			sparkle.LightEmission = 1
			sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
			sparkle.Lifetime = NumberRange.new(0.6, 1)
			sparkle.Rate = 8
			sparkle.Speed = NumberRange.new(1, 2)
			sparkle.SpreadAngle = Vector2.new(180, 180)
			sparkle.Parent = glow
		end
	end
	local first = m:GetChildren()[1] :: BasePart
	m.PrimaryPart = first
	m:ScaleTo(if it.rarity == "treasure" then 2.2 else 1.4)
	return m
end

-- ---------------------------------------------------------------- 바닥에 놓인 재료 (주울 수 있는 것)
-- 누가 주우면 onTaken(player)를 부른다. 성공하면 바닥에서 사라진다.
local function placePickup(it: SeaData.Item, zone: number, position: Vector3, onGone: (() -> ())?, lifetime: number?): () -> ()
	local holder = Instance.new("Model")
	holder.Name = "Pickup_" .. it.id
	local hitbox = part({
		Name = "Hitbox",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(4, 4, 4),
		Transparency = 1,
		CanCollide = false,
		CanTouch = false,
		CFrame = CFrame.new(position + Vector3.new(0, 2, 0)),
	})
	hitbox.Parent = holder
	holder.PrimaryPart = hitbox
	local visual = ingredientModel(it)
	visual:PivotTo(hitbox.CFrame)
	visual.Parent = holder

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "줍기"
	prompt.ObjectText = it.name .. " · " .. SeaData.Rarity[it.rarity].name
	prompt:SetAttribute("ActionTextEn", "Pick up")
	prompt:SetAttribute("ObjectTextEn", it.nameEn .. " · " .. SeaData.Rarity[it.rarity].nameEn)
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = hitbox

	holder.Parent = root
	CollectionService:AddTag(holder, "GoldenSpin") -- 둥실둥실 도는 움직임은 황금 낙곱새와 같은 걸 쓴다

	local gone = false
	local function remove()
		if gone then
			return
		end
		gone = true
		holder:Destroy()
		if onGone then
			onGone()
		end
	end
	prompt.Triggered:Connect(function(player)
		if gone or carrying[player] or not api.sessionOf(player) then
			return
		end
		if (stunnedUntil[player] or 0) > os.clock() then
			return
		end
		remove()
		Expedition.carry(player, it, zone)
	end)
	if lifetime then
		task.delay(lifetime, remove)
	end
	return remove
end

-- ---------------------------------------------------------------- 들고 다니기
local function setSpeed(player: Player)
	local humanoid = humanoidOf(player)
	if not humanoid then
		return
	end
	if (stunnedUntil[player] or 0) > os.clock() then
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
	else
		-- 달리기 신발 단계에 따른 속도. 재료를 들고 있으면 조금 느려진다.
		local speed = api.walkSpeedOf(player)
		speed = if carrying[player] then math.max(speed - (NORMAL_SPEED - CARRY_SPEED), 12) else speed
		if swimming[player] then
			speed = math.floor(speed * SWIM_SPEED_RATE)
		end
		humanoid.WalkSpeed = speed
		humanoid.JumpPower = 50
	end
end
Expedition.refreshSpeed = setSpeed

function Expedition.carry(player: Player, it: SeaData.Item, zone: number)
	local character = player.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	local visual = ingredientModel(it)
	visual.Name = "CarriedIngredient"
	if isTreasure(it) then
		visual:ScaleTo(1.5) -- 바닥에서는 크게, 머리에 이면 앞이 보이게 조금 작게
	end
	for _, p in visual:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.Massless = true
		end
	end
	visual:PivotTo(head.CFrame * CFrame.new(0, 2.6, 0))
	for _, p in visual:GetDescendants() do
		if p:IsA("BasePart") then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = head
			weld.Part1 = p
			weld.Parent = p
		end
	end
	visual.Parent = character
	if isTreasure(it) then
		-- 보물을 든 사람은 멀리서도 보이게 몸 전체가 빛난다
		local glow = Instance.new("Highlight")
		glow.Name = "TreasureGlow"
		glow.Adornee = character
		glow.FillColor = Color3.fromRGB(255, 200, 60)
		glow.FillTransparency = 0.55
		glow.OutlineColor = Color3.fromRGB(255, 240, 180)
		glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		glow.Parent = visual
		treasure.state = "carried"
		treasure.holder = player
		Remotes.Announce:FireAllClients("treasureTaken", { id = it.id, name = player.DisplayName })
	end
	carrying[player] = { item = it, zone = zone, visual = visual }
	player:SetAttribute("Carrying", it.id)
	setSpeed(player)
end

local function clearCarry(player: Player): { item: SeaData.Item, zone: number, visual: Model }?
	local info = carrying[player]
	if not info then
		return nil
	end
	carrying[player] = nil
	if info.visual.Parent then
		info.visual:Destroy()
	end
	player:SetAttribute("Carrying", nil)
	setSpeed(player)
	return info
end

-- 들고 있던 재료를 그 자리에 떨어뜨린다. 누구나 주울 수 있고, 아무도 안 주우면 잠시 뒤 사라진다.
local function dropCarry(player: Player)
	local info = clearCarry(player)
	local rootPart = rootOf(player)
	if info and isTreasure(info.item) then
		-- 보물은 사라지지 않는다. 떨어진 자리(몸이 없으면 제단)에 그대로 남는다.
		if rootPart then
			local spot = rootPart.Position + Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3))
			placeTreasure(Vector3.new(spot.X, 0.5, spot.Z))
		else
			placeTreasure(TREASURE_ALTAR)
		end
		Remotes.Announce:FireAllClients("treasureDropped", { id = info.item.id, name = player.DisplayName })
		return
	end
	if info and rootPart then
		local spot = rootPart.Position + Vector3.new(rng:NextNumber(-3, 3), -2, rng:NextNumber(-3, 3))
		placePickup(info.item, info.zone, Vector3.new(spot.X, 0.5, spot.Z), nil, DROPPED_LIFETIME)
	end
end

local function deliver(player: Player)
	local info = clearCarry(player)
	if not info then
		return
	end
	local session = api.sessionOf(player)
	if not session then
		return
	end
	local it = info.item
	local amount = (if isTreasure(it) then SeaData.treasureReward(session.production.cps) else SeaData.reward(info.zone, it.rarity, session.production.cps)) * api.incomeMult(player)
	local isNew = not session.state.found[it.id]
	local tierBefore = SeaData.netTier(session.state.found)
	if isNew then
		session.state.found[it.id] = true
		amount *= 3 -- 처음 가져온 재료는 세 배
	end
	api.earn(session, amount)
	api.mission(player, "sea", 1)
	api.sync(player, session)
	local tierAfter = SeaData.netTier(session.state.found)
	if isTreasure(it) then
		treasure.state = "claimed"
		treasure.holder = nil
		workspace:SetAttribute("TreasureWinner", player.DisplayName)
		Remotes.Announce:FireAllClients("treasureClaimed", { id = it.id, name = player.DisplayName, amount = amount, isNew = isNew, userId = player.UserId })
		return
	end
	Remotes.Announce:FireClient(player, "delivered", { id = it.id, amount = amount, isNew = isNew, tier = if tierAfter > tierBefore then tierAfter else nil })
	if tierAfter > tierBefore then
		Expedition.giveNet(player)
	end
end

-- ---------------------------------------------------------------- 뜰채
local function netTierOf(player: Player): number
	local session = api.sessionOf(player)
	return if session then SeaData.netTier(session.state.found) else 1
end

local function swing(player: Player, tool: Tool)
	local now = os.clock()
	if (lastSwing[player] or 0) + NET_COOLDOWN > now then
		return
	end
	lastSwing[player] = now
	-- 휘두르는 모양: 잠깐 앞으로 기울였다가 돌아온다
	local grip = tool.Grip
	tool.Grip = grip * CFrame.Angles(math.rad(-70), 0, 0)
	task.delay(0.18, function()
		if tool.Parent then
			tool.Grip = grip
		end
	end)

	local myRoot = rootOf(player)
	if not myRoot or not inFightZone(myRoot.Position) or inWater(myRoot.Position) or (stunnedUntil[player] or 0) > now then
		return
	end
	local tier = SeaData.NetTiers[netTierOf(player)]
	local forward = myRoot.CFrame.LookVector * Vector3.new(1, 0, 1)
	for _, other in Players:GetPlayers() do
		if other == player then
			continue
		end
		local otherRoot = rootOf(other)
		if not otherRoot or not inFightZone(otherRoot.Position) or inWater(otherRoot.Position) then
			continue
		end
		local offset = (otherRoot.Position - myRoot.Position) * Vector3.new(1, 0, 1)
		if offset.Magnitude > tier.range or offset.Magnitude < 0.1 then
			continue
		end
		if offset.Unit:Dot(forward.Unit) < 0.2 then
			continue -- 등 뒤나 옆은 못 맞힌다
		end
		if carrying[other] then
			dropCarry(other)
			Remotes.Announce:FireClient(other, "knocked", player.DisplayName)
		end
		Remotes.Knock:FireClient(other, offset.Unit * tier.push + Vector3.new(0, 35, 0))
	end
end

local function makeNet(tierIndex: number): Tool
	local tool = Instance.new("Tool")
	tool.Name = "뜰채"
	tool.ToolTip = "바다 길에서 앞사람을 밀쳐요 (" .. tierIndex .. "단계)"
	tool:SetAttribute("NameEn", "Net")
	tool:SetAttribute("ToolTipEn", "Push people ahead on the sea road (level " .. tierIndex .. ")")
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool:SetAttribute("Tier", tierIndex)
	local handle = part({ Name = "Handle", Size = Vector3.new(0.3, 0.3, 4.5), Color = COLORS.wood, Material = Enum.Material.Wood, Anchored = false, CanCollide = false, Massless = true })
	handle.Parent = tool
	local ringSize = 1.6 + tierIndex * 0.35
	local ring = part({
		Name = "Net",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, ringSize, ringSize),
		Color = if tierIndex >= 4 then Color3.fromRGB(240, 170, 20) elseif tierIndex >= 3 then Color3.fromRGB(170, 80, 220) elseif tierIndex >= 2 then Color3.fromRGB(60, 140, 220) else Color3.fromRGB(230, 230, 220),
		Material = Enum.Material.Fabric,
		Transparency = 0.25,
		Anchored = false,
		CanCollide = false,
		Massless = true,
	})
	ring.CFrame = handle.CFrame * CFrame.new(0, 0, -2.25 - ringSize / 2) * CFrame.Angles(0, 0, math.rad(90))
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = ring
	weld.Parent = ring
	ring.Parent = tool
	tool.Grip = CFrame.new(0, 0, 1.6)
	return tool
end

function Expedition.giveNet(player: Player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end
	local tier = netTierOf(player)
	-- 이미 같은 단계 뜰채가 있으면 그대로
	for _, holder in { backpack, player.Character } do
		local existing = holder and holder:FindFirstChild("뜰채")
		if existing then
			if existing:GetAttribute("Tier") == tier then
				return
			end
			existing:Destroy()
		end
	end
	local tool = makeNet(tier)
	tool.Activated:Connect(function()
		swing(player, tool)
	end)
	tool.Parent = backpack
end

-- ---------------------------------------------------------------- 바다 지역 만들기
local function buildGate(cframe: CFrame, text: string, onTouch: (Player) -> ())
	local function post(x: number)
		part({ Name = "GatePost", Size = Vector3.new(1.4, 12, 1.4), CFrame = cframe * CFrame.new(x, 6, 0), Color = COLORS.woodDark, Material = Enum.Material.Wood }).Parent = root
	end
	post(-6)
	post(6)
	part({ Name = "GateTop", Size = Vector3.new(15, 1.4, 1.8), CFrame = cframe * CFrame.new(0, 12.4, 0), Color = COLORS.woodDark, Material = Enum.Material.Wood }).Parent = root
	local portal = part({
		Name = "Portal",
		Size = Vector3.new(10.6, 11, 0.6),
		CFrame = cframe * CFrame.new(0, 6, 0),
		Color = COLORS.gate,
		Material = Enum.Material.Neon,
		Transparency = 0.55,
		CanCollide = false,
	})
	portal.Parent = root
	board(cframe * CFrame.new(0, 14.6, 0), text, 15)
	local cooldown: { [Player]: number } = {}
	portal.Touched:Connect(function(hit)
		local player = Players:GetPlayerFromCharacter(hit.Parent)
		if not player or (cooldown[player] or 0) > os.clock() then
			return
		end
		cooldown[player] = os.clock() + 2
		onTouch(player)
	end)
end

-- ---------------------------------------------------------------- 헤엄 구간
-- 해파리는 물 위를 좌우(z)로 오간다. 위치는 시간으로 정해지는 식이라, 서버는 같은 식으로 맞았는지 재고
-- 움직임은 각 화면(Ambient의 Jelly)이 그린다 (네트워크로 위치를 보내지 않아 부드럽다).
local jellies: { { x: number, amp: number, speed: number, phase: number } } = {}

local function jellyZ(j, t: number): number
	return math.sin(t * j.speed + j.phase) * j.amp
end

local function stun(player: Player, seconds: number, kind: string)
	stunnedUntil[player] = os.clock() + seconds
	player:SetAttribute("Stunned", kind)
	setSpeed(player)
	Remotes.Announce:FireClient(player, "stunned", seconds)
	task.delay(seconds, function()
		if player.Parent then
			player:SetAttribute("Stunned", nil)
			setSpeed(player)
		end
	end)
end

local function jellyModel(): Model
	local m = Instance.new("Model")
	m.Name = "Jellyfish"
	local bell = part({
		Name = "Bell",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(4, 3, 4),
		Color = Color3.fromRGB(255, 140, 200),
		Material = Enum.Material.Glass,
		Transparency = 0.35,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	bell.Parent = m
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 120, 200)
	light.Range = 10
	light.Brightness = 1.2
	light.Parent = bell
	local models = ServerStorage:FindFirstChild("SeaModels")
	local template = models and models:FindFirstChild("Jellyfish")
	if template and template:IsA("MeshPart") then
		local jelly = template:Clone()
		jelly.Size = Vector3.new(4, 5.35, 4)
		jelly.CFrame = bell.CFrame * CFrame.new(0, -0.95, 0)
		jelly.Anchored = true
		jelly.CanCollide = false
		jelly.CanQuery = false
		jelly.CanTouch = false
		jelly.Parent = m
		bell.Transparency = 1
	else
		for k = 0, 5 do
			local a = k / 6 * math.pi * 2
			part({
				Name = "Tentacle",
				Size = Vector3.new(0.25, 3, 0.25),
				CFrame = CFrame.new(math.cos(a) * 1.1, -2, math.sin(a) * 1.1),
				Color = Color3.fromRGB(255, 180, 220),
				Material = Enum.Material.Neon,
				Transparency = 0.4,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
			}).Parent = m
		end
	end
	m.PrimaryPart = bell
	return m
end

local function buildSwim()
	local cx = (SWIM_X0 + SWIM_X1) / 2
	-- 물 (지형 물이라 로블록스 기본 헤엄이 된다). 물 높이 0 = 바닥 윗면(0.5)보다 살짝 낮아 쉽게 올라선다.
	local terrain = workspace.Terrain
	terrain.WaterColor = Color3.fromRGB(30, 120, 170)
	terrain.WaterTransparency = 0.55
	terrain.WaterWaveSize = 0.12
	terrain.WaterWaveSpeed = 8
	terrain:FillBlock(CFrame.new(cx, -SWIM_DEPTH / 2, 0), Vector3.new(SWIM_LENGTH, SWIM_DEPTH, WIDTH), Enum.Material.Water)
	-- 물웅덩이 바닥과 벽 (물 밖으로 새어 나가지 않게)
	local rock = Color3.fromRGB(70, 80, 90)
	part({ Name = "SwimBottom", Size = Vector3.new(SWIM_LENGTH + 4, 2, WIDTH + 4), CFrame = CFrame.new(cx, -SWIM_DEPTH - 1, 0), Color = rock, Material = Enum.Material.Rock }).Parent = root
	for _, z in { -1, 1 } do
		part({ Name = "SwimWall", Size = Vector3.new(SWIM_LENGTH + 4, SWIM_DEPTH, 2), CFrame = CFrame.new(cx, -SWIM_DEPTH / 2 - 0.5, z * (WIDTH / 2 + 1)), Color = rock, Material = Enum.Material.Rock }).Parent = root
	end
	for _, x in { SWIM_X0 - 1, SWIM_X1 + 1 } do
		part({ Name = "SwimWall", Size = Vector3.new(2, SWIM_DEPTH, WIDTH + 4), CFrame = CFrame.new(x, -SWIM_DEPTH / 2 - 0.5, 0), Color = rock, Material = Enum.Material.Rock }).Parent = root
	end
	-- 양쪽 물가에 물속 비탈: 헤엄치다 바닥에 발이 닿으면 걸어서 올라선다 (점프를 몰라도 나올 수 있게)
	for _, side in { { x = SWIM_X0 + 5, turn = -90 }, { x = SWIM_X1 - 5, turn = 90 } } do
		local ramp = Instance.new("WedgePart")
		ramp.Name = "SwimRamp"
		ramp.Anchored = true
		ramp.Size = Vector3.new(WIDTH, 4, 10)
		ramp.CFrame = CFrame.new(side.x, -1.5, 0) * CFrame.Angles(0, math.rad(side.turn), 0)
		ramp.Color = Color3.fromRGB(196, 180, 140)
		ramp.Material = Enum.Material.Sand
		ramp.Parent = root
	end
	-- 물길 위 아치 간판
	for _, z in { -1, 1 } do
		part({ Name = "ArchPost", Size = Vector3.new(1, 15, 1), CFrame = CFrame.new(SWIM_X0 - 2, 7.5, z * 16), Color = COLORS.woodDark, Material = Enum.Material.Wood }).Parent = root
	end
	board(CFrame.new(SWIM_X0 - 2, 14.5, 0) * CFrame.Angles(0, math.rad(90), 0), "헤엄 구간 · 해파리 조심|Swim zone · watch out for jellyfish", 32)

	-- 해파리
	local layout = Random.new(20261201)
	for k = 1, JELLY_COUNT do
		local j = {
			x = SWIM_X0 + 6 + (k - 0.5) * (SWIM_LENGTH - 12) / JELLY_COUNT,
			amp = layout:NextNumber(18, 30),
			speed = layout:NextNumber(0.35, 0.7),
			phase = layout:NextNumber(0, math.pi * 2),
		}
		table.insert(jellies, j)
		local m = jellyModel()
		m:PivotTo(CFrame.new(j.x, 1.2, 0))
		m:SetAttribute("Amp", j.amp)
		m:SetAttribute("Speed", j.speed)
		m:SetAttribute("Phase", j.phase)
		m.Parent = root
		CollectionService:AddTag(m, "Jelly")
	end
end

-- 0.2초마다: 누가 물에 있는지, 해파리에 닿았는지
local function checkSwimmers()
	local t = workspace:GetServerTimeNow()
	for _, player in Players:GetPlayers() do
		local rootPart = rootOf(player)
		local wet = rootPart ~= nil and inWater(rootPart.Position)
		if wet ~= (swimming[player] == true) then
			swimming[player] = wet or nil
			player:SetAttribute("Swimming", wet or nil)
			setSpeed(player)
		end
		if wet and rootPart and (stunnedUntil[player] or 0) <= os.clock() and (jellyImmuneUntil[player] or 0) <= os.clock() then
			for _, j in jellies do
				local d = Vector2.new(rootPart.Position.X - j.x, rootPart.Position.Z - jellyZ(j, t)).Magnitude
				if d < JELLY_RADIUS then
					jellyImmuneUntil[player] = os.clock() + JELLY_STUN + 1.5 -- 풀리자마자 또 쏘이지 않게
					stun(player, JELLY_STUN, "jelly")
					break
				end
			end
		end
	end
end

local function buildSea()
	-- 항구 (안전 구역)
	part({ Name = "Harbor", Size = Vector3.new(HARBOR_LENGTH, 1, WIDTH), CFrame = CFrame.new(SEA_X + HARBOR_LENGTH / 2, 0, 0), Color = COLORS.wood, Material = Enum.Material.WoodPlanks }).Parent = root
	-- 항구 이름은 길 왼쪽 벽 가까이에 세운다 (길 한가운데 서면 지나갈 때 가린다)
	for _, z in { -1, 1 } do
		part({ Name = "SignPost", Size = Vector3.new(0.6, 8, 0.6), CFrame = CFrame.new(SEA_X + 40, 4.5, z * 26), Color = COLORS.woodDark, Material = Enum.Material.Wood }).Parent = root
		board(CFrame.new(SEA_X + 40, 9.5, z * 26) * CFrame.Angles(0, math.rad(90), 0), "항구 · 안전 구역|Harbor · safe zone", 12)
	end

	-- 구역
	local layout = Random.new(20261130) -- 늘 같은 배치
	for z, zone in SeaData.zones do
		local x0 = zoneStartX(z)
		part({ Name = "Floor_" .. zone.id, Size = Vector3.new(ZONE_LENGTH, 1, WIDTH), CFrame = CFrame.new(x0 + ZONE_LENGTH / 2, 0, 0), Color = zone.floor, Material = zone.material }).Parent = root
		-- 구역 이름 표지
		-- 구역 시작에 길을 가로지르는 아치 간판 (높이 떠 있어 지나가도 안 가린다)
		for _, z in { -1, 1 } do
			part({ Name = "ArchPost", Size = Vector3.new(1, 15, 1), CFrame = CFrame.new(x0, 7.5, z * 16), Color = COLORS.woodDark, Material = Enum.Material.Wood }).Parent = root
		end
		board(CFrame.new(x0, 14.5, 0) * CFrame.Angles(0, math.rad(90), 0), zone.name .. "|" .. zone.nameEn, 32)
		-- 바위·해초 장식
		for _ = 1, 10 do
			local px, pz = x0 + layout:NextNumber(6, ZONE_LENGTH - 6), layout:NextNumber(-WIDTH / 2 + 4, WIDTH / 2 - 4)
			if layout:NextNumber() < 0.5 then
				local size = layout:NextNumber(2, 5)
				part({ Name = "Rock", Size = Vector3.new(size, size * 0.7, size), CFrame = CFrame.new(px, 0.5 + size * 0.3, pz) * CFrame.Angles(0, layout:NextNumber(0, 6.28), 0.2), Color = COLORS.rock, Material = Enum.Material.Rock }).Parent = root
			else
				for k = 1, 3 do
					part({ Name = "Seaweed", Size = Vector3.new(0.4, 4 + k, 0.4), CFrame = CFrame.new(px + k * 0.6, 2.5 + k / 2, pz) * CFrame.Angles(0, 0, math.rad(-10 + k * 8)), Color = Color3.fromRGB(60, 140, 80), Material = Enum.Material.Grass, CanCollide = false }).Parent = root
				end
			end
		end
		-- 재료가 나오는 자리
		for _ = 1, POINTS_PER_ZONE do
			local spot = Vector3.new(x0 + layout:NextNumber(10, ZONE_LENGTH - 10), 0.5, layout:NextNumber(-WIDTH / 2 + 6, WIDTH / 2 - 6))
			local function spawnHere()
				placePickup(SeaData.roll(z, rng), z, spot, function()
					task.delay(RESPAWN_SECONDS, spawnHere)
				end)
			end
			spawnHere()
		end
		-- 먹물 덫
		for _ = 1, zone.traps do
			local spot = Vector3.new(x0 + layout:NextNumber(12, ZONE_LENGTH - 12), 0.56, layout:NextNumber(-WIDTH / 2 + 8, WIDTH / 2 - 8))
			local trap = part({
				Name = "InkTrap",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.15, 7, 7),
				CFrame = CFrame.new(spot) * CFrame.Angles(0, 0, math.rad(90)),
				Color = COLORS.ink,
				Material = Enum.Material.SmoothPlastic,
				Reflectance = 0,
				CanCollide = false,
			})
			trap.Parent = root
			trap.Touched:Connect(function(hit)
				local player = Players:GetPlayerFromCharacter(hit.Parent)
				if not player or not carrying[player] or (stunnedUntil[player] or 0) > os.clock() then
					return
				end
				stunnedUntil[player] = os.clock() + STUN_SECONDS
				player:SetAttribute("Stunned", true)
				setSpeed(player)
				Remotes.Announce:FireClient(player, "stunned", STUN_SECONDS)
				task.delay(STUN_SECONDS, function()
					if player.Parent then
						player:SetAttribute("Stunned", nil)
						setSpeed(player)
					end
				end)
			end)
		end
	end
	-- 양옆 절벽과 끝 벽
	buildSwim()
	local total = HARBOR_LENGTH + ZONE_LENGTH * #SeaData.zones + SWIM_LENGTH
	for _, side in { -1, 1 } do
		part({ Name = "Cliff", Size = Vector3.new(total, 16, 4), CFrame = CFrame.new(SEA_X + total / 2, 7.5, side * (WIDTH / 2 + 2)), Color = Color3.fromRGB(120, 110, 100), Material = Enum.Material.Rock }).Parent = root
	end
	part({ Name = "EndWall", Size = Vector3.new(4, 16, WIDTH + 8), CFrame = CFrame.new(SEA_X + total + 2, 7.5, 0), Color = Color3.fromRGB(120, 110, 100), Material = Enum.Material.Rock }).Parent = root
	part({ Name = "BackWall", Size = Vector3.new(4, 16, WIDTH + 8), CFrame = CFrame.new(SEA_X - 2, 7.5, 0), Color = Color3.fromRGB(120, 110, 100), Material = Enum.Material.Rock }).Parent = root

	-- 문: 광장 ↔ 항구
	buildGate(PLAZA_GATE, "바다 길 · 식재료 원정|Sea Road · ingredient run", function(player)
		local character = player.Character
		if character then
			character:PivotTo(HARBOR_ARRIVAL)
		end
	end)
	buildGate(CFrame.new(SEA_X + 6, 0.5, 0) * CFrame.Angles(0, math.rad(90), 0), "광장으로 돌아가기|Back to plaza", function(player)
		local character = player.Character
		if character then
			character:PivotTo(PLAZA_ARRIVAL)
		end
	end)
end

-- ---------------------------------------------------------------- 오늘의 보물
-- 하루에 한 번(한국 시간 저녁 8시부터 30분) 서버마다 하나만 나온다. 제단에서 주워 내 부지까지 가져가면 내 것.
-- 바다 길에서는 뜰채에 맞으면 떨어뜨리고, 보물은 사라지지 않고 그 자리에 남아 다른 사람이 주울 수 있다.
-- 상태는 workspace 속성으로 모두에게 알린다 (클라이언트가 남은 시간과 위치 안내를 그린다).
local beamPart: BasePart? = nil
local statusBoards: { BasePart } = {}
local debugOffset = 0 -- Studio 테스트: 시계를 앞당긴다

local function setBoardText(plank: BasePart, text: string, textEn: string)
	for _, gui in plank:GetChildren() do
		local label = gui:FindFirstChildOfClass("TextLabel")
		if label then
			label:SetAttribute("TextEn", textEn)
			label.Text = text
		end
	end
end

local function clearTreasureGround()
	if treasure.removeGround then
		local remove = treasure.removeGround
		treasure.removeGround = nil
		remove()
	end
	if beamPart then
		beamPart:Destroy()
		beamPart = nil
	end
end

placeTreasure = function(position: Vector3)
	clearTreasureGround()
	local it = treasure.item
	if not it then
		return
	end
	treasure.state = "ground"
	treasure.holder = nil
	treasure.removeGround = placePickup(it, #SeaData.zones, position, function()
		treasure.removeGround = nil
		if beamPart then
			beamPart:Destroy()
			beamPart = nil
		end
	end)
	-- 하늘로 솟는 빛기둥: 멀리서도 어디 있는지 보인다
	local beam = part({
		Name = "TreasureBeam",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(120, 3, 3),
		CFrame = CFrame.new(position + Vector3.new(0, 60, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 210, 90),
		Material = Enum.Material.Neon,
		Transparency = 0.45,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
	beam.Parent = root
	beamPart = beam
end

local function treasureTick()
	local now = os.time() + debugOffset
	local start, finish, it = SeaData.treasureWindow(now)
	local live = now >= start and now < finish
	if live and treasure.start ~= start then
		-- 새 보물 시간이 시작됐다
		treasure.start, treasure.finish, treasure.item = start, finish, it
		workspace:SetAttribute("TreasureWinner", nil)
		placeTreasure(TREASURE_ALTAR)
		Remotes.Announce:FireAllClients("treasureSpawned", { id = it.id, left = finish - now })
	elseif not live and (treasure.state == "ground" or treasure.state == "carried") then
		-- 시간이 끝났는데 아무도 못 가져갔다
		local lostItem = treasure.item
		clearTreasureGround()
		if treasure.holder then
			clearCarry(treasure.holder)
		end
		treasure.state = "waiting"
		treasure.holder = nil
		if lostItem then
			Remotes.Announce:FireAllClients("treasureExpired", { id = lostItem.id })
		end
	elseif not live and treasure.state == "claimed" then
		treasure.state = "waiting"
	end

	-- 모두에게 보이는 상태 (시각은 진짜 서버 시각으로 바꿔서 보낸다)
	local showItem: SeaData.Item = if live and treasure.item then treasure.item else it
	workspace:SetAttribute("TreasureState", treasure.state)
	workspace:SetAttribute("TreasureId", showItem.id)
	workspace:SetAttribute("TreasureStart", start - debugOffset)
	workspace:SetAttribute("TreasureEnd", finish - debugOffset)
	workspace:SetAttribute("TreasureHolder", if treasure.holder then treasure.holder.DisplayName else nil)

	-- 항구 간판
	local name, nameEn = showItem.name, showItem.nameEn
	local line, lineEn
	if treasure.state == "ground" then
		line = "오늘의 보물 " .. name .. " · 깊은 바다 끝 제단에 나타났어요!"
		lineEn = "Daily treasure " .. nameEn .. " · appeared at the deep sea altar!"
	elseif treasure.state == "carried" and treasure.holder then
		line = treasure.holder.DisplayName .. "님이 " .. name .. " 들고 달리는 중!"
		lineEn = treasure.holder.DisplayName .. " is running with the " .. nameEn .. "!"
	elseif treasure.state == "claimed" then
		line = "오늘의 보물 주인: " .. tostring(workspace:GetAttribute("TreasureWinner"))
		lineEn = "Today's treasure went to " .. tostring(workspace:GetAttribute("TreasureWinner"))
	else
		local wait = math.max(0, start - now)
		line = string.format("오늘의 보물 %s · 저녁 8시 (%d:%02d:%02d 뒤)", name, wait // 3600, wait % 3600 // 60, wait % 60)
		lineEn = string.format("Daily treasure %s · 8 PM KST (in %d:%02d:%02d)", nameEn, wait // 3600, wait % 3600 // 60, wait % 60)
	end
	for _, plank in statusBoards do
		setBoardText(plank, line, lineEn)
	end
end

startTreasure = function()
	-- 깊은 바다 끝 제단
	part({ Name = "TreasureAltar", Size = Vector3.new(10, 2, 10), CFrame = CFrame.new(TREASURE_ALTAR.X, 1, 0), Color = Color3.fromRGB(70, 66, 80), Material = Enum.Material.Slate }).Parent = root
	part({ Name = "TreasureAltarTop", Size = Vector3.new(7, 0.6, 7), CFrame = CFrame.new(TREASURE_ALTAR.X, 2.3, 0), Color = Color3.fromRGB(240, 190, 70), Material = Enum.Material.Metal }).Parent = root
	-- 간판은 빛기둥에 가리지 않게 제단 옆에 세운다
	for _, z in { -19, -7 } do
		part({ Name = "SignPost", Size = Vector3.new(0.6, 9, 0.6), CFrame = CFrame.new(TREASURE_ALTAR.X + 4, 4.5, z), Color = COLORS.woodDark, Material = Enum.Material.Wood }).Parent = root
	end
	board(CFrame.new(TREASURE_ALTAR.X + 4, 10, -13) * CFrame.Angles(0, math.rad(90), 0), "보물 제단 · 매일 저녁 8시|Treasure altar · daily 8 PM (KST)", 13)
	-- 상태 간판: 항구 도착 자리 앞, 바다 쪽 길 위에 높이
	for _, z in { -1, 1 } do
		part({ Name = "SignPost", Size = Vector3.new(0.6, 17, 0.6), CFrame = CFrame.new(SEA_X + 50, 8.5, z * 16), Color = COLORS.woodDark, Material = Enum.Material.Wood }).Parent = root
	end
	table.insert(statusBoards, board(CFrame.new(SEA_X + 50, 16.5, 0) * CFrame.Angles(0, math.rad(90), 0), "", 32))

	if RunService:IsStudio() then
		-- workspace:SetAttribute("DebugTreasure", 초): 그 초 뒤에 보물 시간이 시작되게 시계를 당긴다 (0이면 지금)
		workspace:GetAttributeChangedSignal("DebugTreasure"):Connect(function()
			local seconds = tonumber(workspace:GetAttribute("DebugTreasure"))
			if seconds then
				workspace:SetAttribute("DebugTreasure", nil)
				local start = SeaData.treasureWindow(os.time())
				debugOffset = start - os.time() - seconds
				-- 진행 중인 보물은 치우고 처음부터
				clearTreasureGround()
				if treasure.holder then
					clearCarry(treasure.holder)
				end
				treasure.state, treasure.holder, treasure.start = "waiting", nil, 0
				treasureTick()
			end
		end)
	end

	task.spawn(function()
		while true do
			local ok, err = pcall(treasureTick)
			if not ok then
				warn("treasure:", err)
			end
			task.wait(1)
		end
	end)
end

-- ---------------------------------------------------------------- 시작
-- deps = { sessionOf: (Player) -> Session?, earn: (Session, number) -> (), sync: (Player, Session) -> (), plotOf: (Player) -> Plot? }
function Expedition.init(deps)
	api = deps
	root = Instance.new("Folder")
	root.Name = "Sea"
	root.Parent = workspace
	buildSea()
	startTreasure()

	local function onCharacter(player: Player, character: Model)
		local info = carrying[player]
		if info and isTreasure(info.item) then
			-- 새 몸으로 바뀌면 보물은 제단으로 돌아간다
			clearCarry(player)
			placeTreasure(TREASURE_ALTAR)
		else
			clearCarry(player)
		end
		stunnedUntil[player] = nil
		player:SetAttribute("Stunned", nil)
		task.defer(Expedition.giveNet, player)
		local humanoid = character:WaitForChild("Humanoid", 5) :: Humanoid?
		task.defer(setSpeed, player)
		if humanoid then
			humanoid.Died:Connect(function()
				dropCarry(player)
			end)
		end
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			onCharacter(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local info = carrying[player]
		if info and isTreasure(info.item) then
			dropCarry(player) -- 보물을 들고 나가면 그 자리에 떨어뜨린다
		end
		clearCarry(player)
		carrying[player] = nil
		stunnedUntil[player] = nil
		lastSwing[player] = nil
		swimming[player] = nil
		jellyImmuneUntil[player] = nil
	end)

	-- 재료를 든 사람이 자기 부지에 들어오면 도착
	local timer = 0
	RunService.Heartbeat:Connect(function(dt)
		timer += dt
		if timer < 0.2 then
			return
		end
		timer = 0
		checkSwimmers()
		for player in carrying do
			local rootPart = rootOf(player)
			local plot = api.plotOf(player)
			if rootPart and plot then
				local flat = (rootPart.Position - plot.origin.Position) * Vector3.new(1, 0, 1)
				if flat.Magnitude < HOME_RADIUS then
					deliver(player)
				end
			end
		end
	end)
end

-- Studio 테스트용: 플레이어를 항구로 보낸다
function Expedition.toHarbor(player: Player)
	local character = player.Character
	if character then
		character:PivotTo(HARBOR_ARRIVAL)
	end
end

return Expedition
