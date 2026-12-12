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
local DecorModels = require(Shared.DecorModels)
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
local carrying: { [Player]: { item: SeaData.Item, zone: number, visual: Model, bagFullSaid: boolean? } } = {}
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
	-- 공(Ball)은 가장 짧은 변 크기의 구가 되어 버려서, 납작한 타원은 블록 + 구 모양 메시로 만든다
	if p.Shape == Enum.PartType.Ball and (p.Size.X ~= p.Size.Y or p.Size.Y ~= p.Size.Z) then
		p.Shape = Enum.PartType.Block
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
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
-- Ball은 축 길이가 달라도 구로 보인다. 납작한 껍데기와 긴 다리는 타원체로 그린다.
local function seaArtPart(props): Part
	local p = part(props)
	if props.Shape == Enum.PartType.Ball then
		p.Shape = Enum.PartType.Block
		p.Size = props.Size
		local sphere = Instance.new("SpecialMesh")
		sphere.MeshType = Enum.MeshType.Sphere
		sphere.Parent = p
	end
	return p
end

-- Creator Store 템플릿은 크기를 맞춰 복제하고, 비어 있으면 기존 모양을 쓴다.
local function seaStoreVisual(name: string, at: CFrame, span: number, ground: boolean): Model?
	local models = ServerStorage:FindFirstChild("SeaModels")
	local template = models and models:FindFirstChild(name)
	if not template or not template:IsA("Model") or not template:FindFirstChildWhichIsA("BasePart") then
		return nil
	end
	local clone = template:Clone()
	local _, size = clone:GetBoundingBox()
	local dimension = if ground then size.Y else math.max(size.X, size.Y, size.Z)
	clone:ScaleTo(clone:GetScale() * span / dimension)
	local box, bounds = clone:GetBoundingBox()
	local lift = if ground then bounds.Y / 2 else 0
	clone:PivotTo(at * CFrame.new(0, lift, 0) * CFrame.new(clone:GetPivot().Position - box.Position))
	return clone
end

local function ingredientModel(it: SeaData.Item): Model
	local m = Instance.new("Model")
	m.Name = "Visual"
	local c = it.color
	local function add(props)
		local p = seaArtPart(props)
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Color = props.Color or c
		p.Parent = m
		return p
	end
	-- 3D 모델(ServerStorage.SeaModels)이 있으면 그것을 쓴다. 원래 색과 가까우면 무늬를 살리고, 아니면 재료 색으로 칠한다.
	local seaModels = ServerStorage:FindFirstChild("SeaModels")
	local name = if it.id == "rock_octopus" or it.id == "giant_octopus" or it.id == "golden_giant_octopus" then "Octopus"
		elseif it.shape == "octopus" then ""
		elseif it.shape == "clam" then "Clam"
		elseif it.id == "silver_hairtail" then "Ribbonfish"
		else "Monkfish"
	local mesh = seaModels and seaModels:FindFirstChild(name)
	local dark = Color3.fromRGB(39, 27, 37)
	local light = Color3.fromRGB(255, 242, 220)
	local function oval(name, size, cf, color)
		return add({ Name = name, Shape = Enum.PartType.Ball, Size = size, CFrame = cf, Color = color })
	end
	local function limb(name, a, b, width, color)
		return oval(name, Vector3.new(width, width, (b - a).Magnitude + width * 0.65), CFrame.lookAt((a + b) / 2, b), color)
	end
	local function eye(at)
		oval("Eye", Vector3.new(0.24, 0.29, 0.2), at, dark)
		oval("EyeGlint", Vector3.new(0.069, 0.073, 0.04), at * CFrame.new(-0.035, 0.065, -0.09), light)
	end
	local storeName = if it.id == "baby_octopus" or it.id == "webfoot_octopus" then "StoreOctopus"
		elseif it.id == "clam" then "StoreClam"
		elseif it.id == "blue_crab" then "BlueCrab"
		else nil
	local storeSpan = if storeName == "BlueCrab" then 2.75 elseif storeName == "StoreOctopus" then 2.46 else 1.81
	local store = storeName and seaStoreVisual(storeName, CFrame.identity, storeSpan, false)
	if store then
		for _, p in store:GetChildren() do
			if p:IsA("BasePart") then
				if storeName == "StoreClam" then
					p.Color = c:Lerp(light, 0.46)
				end
				p.Parent = m
			end
		end
		store:Destroy()
	elseif it.shape == "crab" then
		local underside = c:Lerp(light, 0.62)
		local tip = c:Lerp(dark, 0.39)
		oval("Shell", Vector3.new(1.78, 0.67, 1.23), CFrame.identity, c)
		oval("CreamBelly", Vector3.new(1.62, 0.4, 1.12), CFrame.new(0, -0.14, 0.015), underside)
		for _, side in { -1, 1 } do
			for k = 0, 2 do
				local z = -0.15 + k * 0.34
				local knee = Vector3.new(side * (1.05 + k * 0.035), -0.04, z + 0.09)
				limb("Leg", Vector3.new(side * 0.69, -0.11, z), knee, 0.19, underside)
				limb("LegTip", knee, Vector3.new(side * 1.37, -0.28, z - 0.07), 0.15, c)
			end
			local claw = Vector3.new(side * 0.97, 0.2 + side * 0.07, -0.58)
			limb("ClawArm", Vector3.new(side * 0.63, -0.01, -0.34), claw, 0.25, underside)
			oval("Claw", Vector3.new(0.49, 0.44, 0.46), CFrame.new(claw), c)
			limb("OuterPincer", claw + Vector3.new(side * 0.12, 0.07, -0.10), claw + Vector3.new(side * 0.12, 0.34, -0.22), 0.23, tip)
			limb("InnerPincer", claw + Vector3.new(-side * 0.10, 0.05, -0.12), claw + Vector3.new(-side * 0.13, 0.23, -0.28), 0.17, c)
			local pupil = Vector3.new(side * 0.29, 0.53, -0.49)
			limb("EyeStalk", Vector3.new(side * 0.24, 0.14, -0.43), pupil, 0.15, underside)
			eye(CFrame.new(pupil))
		end
	elseif it.shape == "shrimp" then
		local belly = c:Lerp(light, 0.65)
		oval("Head", Vector3.new(0.89, 0.88, 0.8), CFrame.new(0, 0.15, -0.55), c)
		for i = 0, 4 do
			local t = i / 4
			local turn = CFrame.new(0, 0.22 - t^2 * 0.57, -0.18 + t * 0.92) * CFrame.Angles(t * 0.7, 0, 0)
			local width = 0.91 - t * 0.42
			oval("ShellSegment", Vector3.new(width, width * 0.87, 0.53 - t * 0.15), turn, c:Lerp(light, 0.07 + i % 2 * 0.10))
			oval("BellySegment", Vector3.new(width * 0.77, width * 0.44, 0.38), turn * CFrame.new(0, -width * 0.27, 0), belly)
		end
		for _, side in { -1, 1 } do
			eye(CFrame.new(side * 0.24, 0.32, -0.89))
			local bend = Vector3.new(side * 0.31, 0.93, -0.67)
			limb("Antenna", Vector3.new(side * 0.16, 0.48, -0.70), bend, 0.075, c)
			limb("AntennaTip", bend, Vector3.new(side * 0.46, 0.91, -0.54), 0.06, c)
			for i = 0, 2 do
				local z = -0.42 + i * 0.32
				limb("WalkingLeg", Vector3.new(side * 0.25, -0.11, z), Vector3.new(side * 0.42, -0.46, z - 0.09), 0.12, belly)
			end
			local fan = CFrame.new(side * 0.15, -0.44, 0.93) * CFrame.Angles(0.35, side * 0.5, 0)
			oval("TailFan", Vector3.new(0.32, 0.15, 0.51), fan, c)
		end
	elseif it.id == "clam" or it.id == "golden_clam" then
		local dark = c:Lerp(Color3.fromRGB(100, 66, 50), 0.35)
		local pearl = c:Lerp(Color3.fromRGB(255, 248, 227), 0.57)
		add({ Name = "ShellBase", Shape = Enum.PartType.Ball, Size = Vector3.new(1.65, 0.47, 1.38), Color = dark })
		add({ Name = "ShellLip", Shape = Enum.PartType.Ball, Size = Vector3.new(1.77, 0.21, 1.41), CFrame = CFrame.new(0, 0.12, -0.025), Color = pearl })
		add({ Name = "ShellTop", Shape = Enum.PartType.Ball, Size = Vector3.new(1.67, 0.54, 1.39), CFrame = CFrame.new(0, 0.24, 0), Color = c })
		for i = -2, 2 do
			local ridge = CFrame.new(0, 0.4, 0.37) * CFrame.Angles(0, i * 0.28, 0) * CFrame.new(0, 0, -0.37)
			add({ Name = "ShellRidge", Shape = Enum.PartType.Ball, Size = Vector3.new(0.13, 0.16, 0.83), CFrame = ridge, Color = if i % 2 == 0 then pearl else c:Lerp(pearl, 0.45) })
		end
	elseif mesh and mesh:IsA("MeshPart") then
		local p = mesh:Clone()
		local base = p:GetAttribute("BaseColor")
		local look = p:FindFirstChildWhichIsA("SurfaceAppearance")
		local close = typeof(base) == "Color3" and math.abs(base.R - c.R) + math.abs(base.G - c.G) + math.abs(base.B - c.B) < 0.45
		local legacy = name == "Octopus"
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
		local squid = it.id == "cuttlefish"
		local mantle = if squid then Vector3.new(1.43, 1.02, 1.93) else Vector3.new(1.49, 1.49, 1.46)
		oval("Mantle", mantle, CFrame.new(0, 0.48, 0), c)
		for _, side in { -1, 1 } do
			eye(CFrame.new(side * 0.33, 0.53, if squid then -0.86 else -0.63))
			if squid then
				oval("Fin", Vector3.new(0.56, 0.19, 1.5), CFrame.new(side * 0.66, 0.32, 0.19), c:Lerp(dark, 0.25))
			else
				oval("Cheek", Vector3.new(0.21, 0.11, 0.08), CFrame.new(side * 0.42, 0.35, -0.58), c:Lerp(light, 0.4))
			end
		end
		for i = 0, 7 do
			local arm = CFrame.Angles(0, i * math.pi / 4, 0)
			local bend = arm:PointToWorldSpace(Vector3.new(0.02, -0.19, -0.75))
			local tip = arm:PointToWorldSpace(Vector3.new(0.19, -0.055 + 0.06 * (i % 2), -1.08))
			limb("SoftArm", arm:PointToWorldSpace(Vector3.new(0, 0.15, -0.35)), bend, 0.43, c)
			limb("CurledTip", bend, tip, 0.32, c)
			oval("Sucker", Vector3.new(0.16, 0.09, 0.16), arm * CFrame.new(0.08, -0.075, -0.9), c:Lerp(light, 0.68))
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
			sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.16), NumberSequenceKeypoint.new(1, 0) })
			sparkle.Lifetime = NumberRange.new(0.6, 1)
			sparkle.Rate = 3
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
	-- 줍기 프롬프트는 손 닿는 높이에 두고, 외형의 밑면만 바닥 가까이 낮춘다.
	local box, size = visual:GetBoundingBox()
	local bottom = box.Position.Y - size.Y / 2
	local pivotHeight = position.Y + 0.14 + visual:GetPivot().Position.Y - bottom
	visual:PivotTo(CFrame.new(position.X, pivotHeight, position.Z))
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

-- 안전 구역에 들어오면 머리에 인 재료를 가방에 넣는다 (가방이 차 있거나 보물이면 그대로 머리에 인다)
local function stash(player: Player)
	local info = carrying[player]
	local session = api.sessionOf(player)
	if not info or not session or isTreasure(info.item) then
		return
	end
	local bag = session.state.seaBag
	if #bag >= SeaData.BAG_MAX then
		if not info.bagFullSaid then
			info.bagFullSaid = true
			Remotes.Announce:FireClient(player, "bagFull", SeaData.BAG_MAX)
		end
		return
	end
	clearCarry(player)
	table.insert(bag, { id = info.item.id, zone = info.zone })
	session.dirty = true
	api.sync(player, session)
	Remotes.Announce:FireClient(player, "bagged", { id = info.item.id, count = #bag, max = SeaData.BAG_MAX })
end

-- 재료 하나를 낙곱새로 바꾼다 (도감·미션 포함). 받은 양과 처음 찾은 재료인지 돌려준다.
local function cashIn(player: Player, session, it: SeaData.Item, zone: number): (number, boolean)
	local amount = (if isTreasure(it) then SeaData.treasureReward(session.production.cps) else SeaData.reward(zone, it.rarity, session.production.cps)) * api.incomeMult(player)
	local isNew = not session.state.found[it.id]
	if isNew then
		session.state.found[it.id] = true
		amount *= 3 -- 처음 가져온 재료는 세 배
	end
	api.earn(session, amount)
	api.mission(player, "sea", 1, it.id)
	return amount, isNew
end

-- 내 부지에 도착: 머리에 인 재료와 가방에 든 재료를 한꺼번에 낙곱새로 바꾼다
local function deliver(player: Player)
	local session = api.sessionOf(player)
	if not session then
		return
	end
	local info = clearCarry(player)
	local list = {}
	if info then
		table.insert(list, { item = info.item, zone = info.zone })
	end
	for _, e in session.state.seaBag do
		local entry = SeaData.byId[e.id]
		if entry then
			table.insert(list, { item = entry.item, zone = e.zone })
		end
	end
	if #list == 0 then
		return
	end
	table.clear(session.state.seaBag)
	session.dirty = true
	local tierBefore = SeaData.netTier(session.state.found)
	local total, items = 0, {}
	for _, e in list do
		local amount, isNew = cashIn(player, session, e.item, e.zone)
		total += amount
		if isTreasure(e.item) then
			treasure.state = "claimed"
			treasure.holder = nil
			workspace:SetAttribute("TreasureWinner", player.DisplayName)
			Remotes.Announce:FireAllClients("treasureClaimed", { id = e.item.id, name = player.DisplayName, amount = amount, isNew = isNew, userId = player.UserId })
		else
			table.insert(items, { id = e.item.id, amount = amount, isNew = isNew })
		end
	end
	api.sync(player, session)
	local tierAfter = SeaData.netTier(session.state.found)
	if #items > 0 then
		local tier = if tierAfter > tierBefore then tierAfter else nil
		if #items == 1 then
			Remotes.Announce:FireClient(player, "delivered", { id = items[1].id, amount = items[1].amount, isNew = items[1].isNew, tier = tier })
		else
			Remotes.Announce:FireClient(player, "deliveredMany", { items = items, amount = total, tier = tier })
		end
	end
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
	local handle = part({
		Name = "Handle", Size = Vector3.new(0.32, 0.28, 4.5), Color = COLORS.wood,
		Material = Enum.Material.Wood, Anchored = false, CanCollide = false,
		CanTouch = false, CanQuery = false, Massless = true,
	})
	handle.Parent = tool
	local radius = (1.6 + tierIndex * 0.35) / 2
	local center = Vector3.new(0, 0, -2.22 - radius)
	local cream = Color3.fromRGB(246, 232, 211)
	local blue = Color3.fromRGB(108, 162, 210)
	local gold = Color3.fromRGB(232, 180, 64)
	local rim = if tierIndex >= 4 then gold elseif tierIndex >= 3 then blue else cream
	local yarn = if tierIndex >= 4 then blue:Lerp(cream, 0.44) else cream:Lerp(Color3.fromRGB(118, 115, 120), 0.25)
	local function strand(name, a, b, width, color, material)
		local p = part({
			Name = name, Size = Vector3.new(width, width, (a - b).Magnitude + width * 0.45),
			CFrame = handle.CFrame * CFrame.lookAt((a + b) / 2, b), Color = color, Material = material,
			Anchored = false, CanCollide = false, CanQuery = false, CanTouch = false, Massless = true,
		})
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = p
		weld.Parent = p
		p.Parent = tool
	end
	local function point(angle, span, depth)
		return center + Vector3.new(math.cos(angle) * span, -depth, math.sin(angle) * span)
	end
	for i = 0, 15 do
		local a, b = i * math.pi / 8, (i + 1) * math.pi / 8
		local color = if tierIndex == 2 and i % 4 == 0 then blue else rim
		strand("NetRim", point(a, radius, 0), point(b, radius, 0), 0.135, color, Enum.Material.SmoothPlastic)
	end
	for i = 0, 7 do
		local a, b = i * math.pi / 4, (i + 1) * math.pi / 4
		local middle = point(a, radius * 0.78, radius * 0.52)
		local bottom = point(a, radius * 0.43, radius * 0.83)
		strand("NetCord", point(a, radius, 0), middle, 0.047, yarn, Enum.Material.Fabric)
		strand("NetCord", middle, bottom, 0.047, yarn, Enum.Material.Fabric)
		strand("NetWeave", middle, point(b, radius * 0.78, radius * 0.52), 0.047, yarn, Enum.Material.Fabric)
		strand("NetWeave", bottom, point(b, radius * 0.43, radius * 0.83), 0.047, yarn, Enum.Material.Fabric)
		if i < 4 then
			strand("NetBottom", bottom, point(a + math.pi, radius * 0.43, radius * 0.83), 0.047, yarn, Enum.Material.Fabric)
		end
	end
	strand("Collar", Vector3.new(0, 0, -1.87), Vector3.new(0, 0, -2.26), 0.36, rim, Enum.Material.SmoothPlastic)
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
		-- 물가 경계가 일자로 보이지 않게 모래 둔덕과 자갈을 흩뿌린다 (부딪히지 않게)
		local shore = Random.new(math.floor(side.x))
		local edgeX = if side.turn < 0 then SWIM_X0 else SWIM_X1 -- 물가 (물과 바닥이 만나는 줄)
		for k = 1, 9 do
			local z = -WIDTH / 2 + (k - 0.5) * WIDTH / 9 + shore:NextNumber(-2, 2)
			local w = shore:NextNumber(5, 9)
			part({ Name = "ShoreSand", Shape = Enum.PartType.Ball, Size = Vector3.new(w, 1.2, w * 0.8), CFrame = CFrame.new(edgeX + shore:NextNumber(-2.5, 2.5), 0.1, z), Color = Color3.fromRGB(206, 190, 150), Material = Enum.Material.Sand, CanCollide = false }).Parent = root
			if shore:NextNumber() < 0.6 then
				local r = shore:NextNumber(0.8, 1.8)
				part({ Name = "ShorePebble", Shape = Enum.PartType.Ball, Size = Vector3.new(r * 1.3, r * 0.8, r), CFrame = CFrame.new(edgeX + shore:NextNumber(-3, 3), 0.3, z + shore:NextNumber(-2, 2)), Color = Color3.fromRGB(140, 132, 122), Material = Enum.Material.Rock, CanCollide = false }).Parent = root
			end
		end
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

	-- 장식은 재료 줍기와 덫의 접촉 판정에 관여하지 않는다.
	local function seabed(name, size, cf, color, shape, opacity)
		seaArtPart({
			Name = name, Size = size, CFrame = cf, Shape = shape,
			Color = color, Transparency = opacity or 0,
			CanCollide = false, CanQuery = false, CanTouch = false,
		}).Parent = root
	end
	local ball = Enum.PartType.Ball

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
		for patch = 1, 10 do
			local px, pz = x0 + layout:NextNumber(6, ZONE_LENGTH - 6), layout:NextNumber(-WIDTH / 2 + 4, WIDTH / 2 - 4)
			if layout:NextNumber() < 0.5 then
				local size = layout:NextNumber(2, 5)
				local yaw = layout:NextNumber(0, 6.28)
				if not DecorModels.propAt(root, "rock", CFrame.new(px, 0.5, pz) * CFrame.Angles(0, yaw, 0), size * 0.7, size * 1.2) then
					part({ Name = "Rock", Size = Vector3.new(size, size * 0.7, size), CFrame = CFrame.new(px, 0.5 + size * 0.3, pz) * CFrame.Angles(0, yaw, 0.2), Color = COLORS.rock, Material = Enum.Material.Rock }).Parent = root
				end
			else
				local at = CFrame.new(px, 0.5, pz) * CFrame.Angles(0, patch * 1.77, 0)
				if z > 1 and patch % 2 == 0 then
					local coral = if z == 2 then Color3.fromRGB(219, 116, 104) else Color3.fromRGB(154, 111, 180)
					seabed("CoralBase", Vector3.new(2.12, 0.72, 1.5), at * CFrame.new(0, 0.27, 0), coral, ball)
					for branch = -1, 1 do
						local stem = at * CFrame.new(branch * 0.56, 0.36, 0) * CFrame.Angles(0, 0, -branch * 0.35)
						local height = 2.3 - math.abs(branch) * 0.6
						seabed("CoralBranch", Vector3.new(0.54, height, 0.5), stem * CFrame.new(0, height / 2, 0), coral, ball)
						seabed("CoralTip", Vector3.new(0.5, 0.58, 0.49), stem * CFrame.new(0, height - 0.08, 0), coral:Lerp(Color3.fromRGB(255, 214, 172), 0.4), ball)
					end
				else
					local kelp = seaStoreVisual("StoreKelp", at, 4.15, true)
					if kelp then
						kelp.Parent = root
						continue
					end
					local olive = Color3.fromRGB(76, 121, 73)
					local jade = Color3.fromRGB(55, 148, 104)
					for blade = -1, 1 do
						local stem = at * CFrame.new(blade * 0.49, 0, 0) * CFrame.Angles(0, 0, blade * 0.27)
						local h = 4.1 - math.abs(blade) * 0.8
						seabed("KelpBlade", Vector3.new(0.79, h, 0.24), stem * CFrame.new(0, h / 2, 0), if blade == 0 then jade else olive, ball)
						for _, side in { -1, 1 } do
							local leaf = stem * CFrame.new(side * 0.26, h * (0.46 + side * 0.12), 0) * CFrame.Angles(0, 0, -side * 0.58)
							seabed("KelpLobe", Vector3.new(0.62, h * 0.48, 0.18), leaf, jade:Lerp(olive, 0.3), ball)
						end
					end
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
			trap.Transparency = 1
			trap.Parent = root
			-- 먹물은 가운데가 어둡고 가장자리에 불규칙한 번짐과 물빛 반사가 보인다.
			local at = CFrame.new(spot) * CFrame.Angles(0, 0.48, 0)
			local edge = Color3.fromRGB(19, 15, 34)
			local ink = Color3.fromRGB(30, 24, 62)
			seabed("InkSilhouette", Vector3.new(6.68, 0.16, 6.05), at, edge, ball)
			seabed("InkSurface", Vector3.new(5.94, 0.16, 5.51), at * CFrame.new(0.12, 0.035, 0.09), ink, ball)
			seabed("InkDepth", Vector3.new(4.04, 0.09, 3.77), at * CFrame.new(-0.28, 0.079, -0.15), Color3.fromRGB(26, 21, 53), ball)
			for i = 0, 7 do
				local a = i * math.pi / 4 + 0.09 * math.sin(i * 2)
				local fringe = at * CFrame.Angles(0, a, 0)
				local reach = 2.72 + 0.26 * math.sin(i * 1.8)
				seabed("InkSpread", Vector3.new(0.73, 0.115, 1.12), fringe * CFrame.new(reach, -0.004, 0), edge, ball)
				if i % 2 == 0 then
					seabed("InkDroplet", Vector3.new(0.21 + 0.035 * (i % 3), 0.09, 0.29), fringe * CFrame.new(3.34, 0.003, 0.23), edge, ball)
					seabed("InkGlint", Vector3.new(0.12, 0.06, 0.47), fringe * CFrame.new(reach - 0.37, 0.074, -0.19), Color3.fromRGB(106, 94, 155), ball)
				end
			end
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
	-- 절벽: 뒤에 이어진 벽(막아 주는 역할) + 앞에 높이·두께가 들쭉날쭉한 바위 덩어리를 겹쳐 놓아 통로처럼 반듯해 보이지 않게
	local cliffColors = { Color3.fromRGB(120, 110, 100), Color3.fromRGB(106, 98, 90), Color3.fromRGB(134, 124, 110), Color3.fromRGB(96, 92, 88) }
	local rocky = Random.new(20261212)
	for _, side in { -1, 1 } do
		part({ Name = "Cliff", Size = Vector3.new(total, 14, 4), CFrame = CFrame.new(SEA_X + total / 2, 6.5, side * (WIDTH / 2 + 3)), Color = cliffColors[4], Material = Enum.Material.Rock }).Parent = root
		local x = SEA_X
		while x < SEA_X + total do
			local len = rocky:NextNumber(8, 16)
			local h = rocky:NextNumber(9, 21)
			local depth = rocky:NextNumber(3, 5.5)
			local inward = rocky:NextNumber(0, 1.4) -- 통로 쪽으로 조금씩 튀어나오게
			local cx = math.min(x + len / 2, SEA_X + total - len / 2)
			part({
				Name = "CliffRock",
				Size = Vector3.new(len + 2, h, depth),
				CFrame = CFrame.new(cx, h / 2 - 0.5, side * (WIDTH / 2 + depth / 2 - inward)) * CFrame.Angles(rocky:NextNumber(-0.06, 0.06), rocky:NextNumber(-0.12, 0.12), rocky:NextNumber(-0.05, 0.05)),
				Color = cliffColors[rocky:NextInteger(1, #cliffColors)],
				Material = if rocky:NextNumber() < 0.5 then Enum.Material.Rock else Enum.Material.Slate,
			}).Parent = root
			-- 가끔 꼭대기에 둥근 바위
			if rocky:NextNumber() < 0.35 then
				local r = rocky:NextNumber(3, 6)
				part({ Name = "CliffTop", Shape = Enum.PartType.Ball, Size = Vector3.new(r * 1.3, r, r), CFrame = CFrame.new(cx + rocky:NextNumber(-3, 3), h - 1, side * (WIDTH / 2 + depth / 2 + 0.5)), Color = cliffColors[rocky:NextInteger(1, #cliffColors)], Material = Enum.Material.Rock }).Parent = root
			end
			x += len
		end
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

	-- 재료를 든 사람이 안전 구역에 들어오면 가방에 넣고, 자기 부지에 들어오면 (가방까지) 도착
	local timer = 0
	RunService.Heartbeat:Connect(function(dt)
		timer += dt
		if timer < 0.2 then
			return
		end
		timer = 0
		checkSwimmers()
		for _, player in Players:GetPlayers() do
			local session = api.sessionOf(player)
			local hasBag = session ~= nil and #session.state.seaBag > 0
			if not carrying[player] and not hasBag then
				continue
			end
			local rootPart = rootOf(player)
			local plot = api.plotOf(player)
			if not rootPart then
				continue
			end
			local home = false
			if plot then
				local flat = (rootPart.Position - plot.origin.Position) * Vector3.new(1, 0, 1)
				home = flat.Magnitude < HOME_RADIUS
			end
			if home then
				deliver(player)
			elseif carrying[player] and not inFightZone(rootPart.Position) and not swimming[player] then
				stash(player)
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
