--!strict
-- 시골 장터: 광장 서쪽 문으로 가는 농장·목장 지역. 바다 길과 달리 싸움이 없는 쉬어 가는 곳이다.
--  · 밭: 채소가 여기저기 솟아 익었다가 금방 시든다. 익은 채소를 밟으면 바로 수확. 쉬지 않고 이어 거두면 콤보 배율.
--  · 목장: 풀어 둔 동물은 사람이 다가오면 도망간다. 몸으로 닿으면 졸졸 따라오고(최대 3마리), 우리에 데려가면 재료를 받는다.
-- 처음 얻은 재료는 세 배이고 도감(found)에 올라간다.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FarmData = require(Shared.FarmData)
local DecorModels = require(Shared.DecorModels)
local SeaData = require(Shared.SeaData)
local Remotes = require(Shared.Remotes)

local Farm = {}

-- ---------------------------------------------------------------- 배치 (바다는 +X 1000, 시골은 -X 1000)
local PLAZA_GATE = CFrame.new(-31, 0.5, 0) * CFrame.Angles(0, math.rad(90), 0) -- 광장 서쪽 가장자리
local FARM_ARRIVAL = CFrame.new(-1022, 4, 0) * CFrame.Angles(0, math.rad(90), 0) -- 시골 쪽(-X)을 보고 선다
local PLAZA_ARRIVAL = CFrame.new(-24, 4, 0) * CFrame.Angles(0, math.rad(-90), 0) -- 광장 쪽(+X)을 보고 선다

local REGION_MIN = Vector3.new(-1175, 0, -75)
local REGION_MAX = Vector3.new(-995, 0, 85)

-- 밭: 6 × 4 칸
local FIELD_CENTER = Vector3.new(-1100, 0, -40)
local FIELD_COLS, FIELD_ROWS = 6, 4
local TILE, TILE_STEP = 8, 11
local HARVEST_RADIUS = 4.4
local SPROUT_SECONDS = 2
local RIPE_SECONDS = 4.5
local WILT_SECONDS = 1.2

-- 목장 울타리 안 (동물이 돌아다니는 곳)과 우리 (데려가면 배달)
local MEADOW_MIN = Vector3.new(-1165, 0, 12)
local MEADOW_MAX = Vector3.new(-1080, 0, 72)
local MEADOW_DOOR_Z = { 34, 48 } -- 동쪽 울타리의 드나드는 틈
local PEN_MIN = Vector3.new(-1066, 0, 42)
local PEN_MAX = Vector3.new(-1040, 0, 66)
local MEADOW_ANIMALS = 8
local FLEE_RADIUS = 14
local WANDER_SPEED = 4
local ESCAPE_DISTANCE = 45
local RESPAWN_SECONDS = 4

local COLORS = {
	grass = Color3.fromRGB(116, 176, 84),
	path = Color3.fromRGB(196, 160, 110),
	soil = Color3.fromRGB(110, 74, 46),
	soilWet = Color3.fromRGB(86, 56, 36),
	wood = Color3.fromRGB(150, 98, 58),
	woodDark = Color3.fromRGB(112, 70, 40),
	hedge = Color3.fromRGB(70, 130, 60),
	barn = Color3.fromRGB(190, 60, 46),
	roof = Color3.fromRGB(90, 60, 50),
	hay = Color3.fromRGB(230, 196, 100),
	gate = Color3.fromRGB(120, 200, 90),
	cream = Color3.fromRGB(253, 246, 232),
	ink2 = Color3.fromRGB(58, 36, 24),
	sprout = Color3.fromRGB(110, 190, 80),
	wilt = Color3.fromRGB(120, 96, 60),
}

local api -- Main에서 넘겨주는 함수들
local root: Folder
local rng = Random.new()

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

-- 앞뒤 양면 판자 간판 (바다 쪽과 같은 모양)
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

local function signPost(position: Vector3, text: string, width: number, yaw: number)
	for _, dx in { -width / 2 + 0.6, width / 2 - 0.6 } do
		part({ Name = "SignPost", Size = Vector3.new(0.6, 7, 0.6), CFrame = CFrame.new(position) * CFrame.Angles(0, yaw, 0) * CFrame.new(dx, 3.5, 0), Color = COLORS.woodDark, Material = Enum.Material.Wood }).Parent = root
	end
	board(CFrame.new(position) * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 7.5, 0), text, width)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function inBox(p: Vector3, lo: Vector3, hi: Vector3, pad: number?): boolean
	local d = pad or 0
	return p.X > lo.X - d and p.X < hi.X + d and p.Z > lo.Z - d and p.Z < hi.Z + d
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- 재료 하나를 받았을 때 (밭·목장 공통). 처음이면 세 배, 도감에 올린다.
local function foundOf(player: Player): { [string]: boolean }
	local session = api.sessionOf(player)
	return if session then session.state.found else {}
end

local function grant(player: Player, it: FarmData.Item, zone: number, multiplier: number): (number?, boolean)
	local session = api.sessionOf(player)
	if not session then
		return nil, false
	end
	local wasComplete = FarmData.zoneComplete(session.state.found, zone)
	local amount = FarmData.reward(zone, it.rarity, session.production.cps) * multiplier * api.incomeMult(player)
	local isNew = not session.state.found[it.id]
	if isNew then
		session.state.found[it.id] = true
		amount *= 3
	end
	amount = math.floor(amount)
	api.earn(session, amount)
	api.mission(player, "farm", 1, it.id)
	api.sync(player, session)
	if not wasComplete and FarmData.zoneComplete(session.state.found, zone) then
		-- 도감 완성 보상 알림 (뜰채 단계처럼)
		task.delay(1.2, function()
			if player.Parent then
				Remotes.Announce:FireClient(player, "farmComplete", { zone = zone })
			end
		end)
	end
	return amount, isNew
end

-- ---------------------------------------------------------------- 밭
type Tile = {
	center: Vector3,
	soil: BasePart,
	state: string, -- empty · sprout · ripe · wilt
	item: FarmData.Item?,
	model: Model?,
	token: number,
}
local tiles: { Tile } = {}
local combo: { [Player]: { count: number, last: number } } = {}

local function cropModel(it: FarmData.Item): Model
	local m = Instance.new("Model")
	m.Name = "Crop_" .. it.id
	local c = it.color
	local leaf = Color3.fromRGB(70, 150, 60)
	local function add(props)
		local p = part(props)
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Color = props.Color or c
		p.Parent = m
		return p
	end
	local models = ServerStorage:FindFirstChild("FarmModels")
	local name = if it.shape == "leek" then "Leek"
		elseif it.shape == "bulb" then "Onion"
		elseif it.shape == "cabbage" then "NapaCabbage"
		elseif it.shape == "chili" then "ChiliPlant"
		else "Perilla"
	local template = models and models:FindFirstChild(name)
	if template and template:IsA("MeshPart") then
		local plant = template:Clone()
		local size = plant.Size
		-- 익었을 때 1.4배 커져도 지름 6.4의 빛 고리 안에 들어간다.
		local scale = math.min(1, 4.4 / math.sqrt(size.X^2 + size.Z^2), 4.6 / size.Y)
		plant.Size = size * scale
		plant.CFrame = CFrame.new(0, plant.Size.Y / 2, 0)
		if it.id == "golden_chili" then
			local texture = plant:FindFirstChildWhichIsA("SurfaceAppearance")
			if texture then texture:Destroy() end
			plant.TextureID = ""
			plant.Color = it.color
			plant.Material = Enum.Material.Metal
		end
		plant.Anchored = true
		plant.CanCollide = false
		plant.CanQuery = false
		plant.CanTouch = false
		plant.Parent = m
	elseif it.shape == "leek" then
		add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.2, 0.7, 0.7), CFrame = CFrame.new(0, 1.1, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(240, 240, 225) })
		for k = -1, 1 do
			add({ Size = Vector3.new(0.35, 3, 0.35), CFrame = CFrame.new(k * 0.25, 3.5, 0) * CFrame.Angles(0, 0, math.rad(k * 12)) })
		end
	elseif it.shape == "bulb" then
		add({ Shape = Enum.PartType.Ball, Size = Vector3.new(1.8, 1.6, 1.8), CFrame = CFrame.new(0, 0.8, 0) })
		add({ Size = Vector3.new(0.25, 1.6, 0.25), CFrame = CFrame.new(0, 2.2, 0), Color = leaf })
		add({ Size = Vector3.new(0.25, 1.3, 0.25), CFrame = CFrame.new(0.2, 2.1, 0) * CFrame.Angles(0, 0, math.rad(-20)), Color = leaf })
	elseif it.shape == "cabbage" then
		add({ Shape = Enum.PartType.Ball, Size = Vector3.new(1.9, 2.6, 1.9), CFrame = CFrame.new(0, 1.3, 0), Color = Color3.fromRGB(240, 236, 190) })
		for k = 0, 3 do
			local a = k / 4 * math.pi * 2
			add({ Shape = Enum.PartType.Ball, Size = Vector3.new(1.2, 2.6, 1.6), CFrame = CFrame.new(math.cos(a) * 0.55, 1.4, math.sin(a) * 0.55) * CFrame.Angles(0, -a, math.rad(10)) })
		end
	elseif it.shape == "chili" then
		add({ Shape = Enum.PartType.Ball, Size = Vector3.new(2.4, 1.8, 2.4), CFrame = CFrame.new(0, 1.6, 0), Color = leaf })
		add({ Size = Vector3.new(0.3, 1, 0.3), CFrame = CFrame.new(0, 0.5, 0), Color = Color3.fromRGB(90, 120, 50) })
		for k = 0, 3 do
			local a = k / 4 * math.pi * 2 + 0.4
			add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.3, 0.35, 0.35), CFrame = CFrame.new(math.cos(a) * 1.2, 1.1, math.sin(a) * 1.2) * CFrame.Angles(0, -a, math.rad(70)) })
		end
	else -- leaf (깻잎)
		for k = 0, 5 do
			local a = k / 6 * math.pi * 2
			add({ Size = Vector3.new(1.4, 0.12, 1.1), CFrame = CFrame.new(math.cos(a) * 0.8, 1 + (k % 2) * 0.5, math.sin(a) * 0.8) * CFrame.Angles(0, -a, math.rad(25)) })
		end
		add({ Size = Vector3.new(0.25, 1.6, 0.25), CFrame = CFrame.new(0, 0.8, 0), Color = Color3.fromRGB(90, 120, 50) })
	end
	local base = add({ Name = "Base", Size = Vector3.new(0.5, 0.2, 0.5), CFrame = CFrame.new(), Transparency = 1 })
	m.PrimaryPart = base
	return m
end

local function sproutModel(): Model
	local m = Instance.new("Model")
	m.Name = "Sprout"
	local stem = part({ Name = "Base", Size = Vector3.new(0.2, 0.9, 0.2), CFrame = CFrame.new(0, 0.45, 0), Color = COLORS.sprout, CanCollide = false, CanQuery = false, CanTouch = false })
	stem.Parent = m
	local models = ServerStorage:FindFirstChild("FarmModels")
	local template = models and models:FindFirstChild("Sprout")
	if template and template:IsA("MeshPart") then
		local plant = template:Clone()
		plant.CFrame = CFrame.new(0, plant.Size.Y / 2, 0)
		plant.Anchored = true
		plant.CanCollide = false
		plant.CanQuery = false
		plant.CanTouch = false
		plant.Parent = m
		stem.Transparency = 1
	else
		for _, side in { -1, 1 } do
			part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.7, 0.17, 0.45), CFrame = CFrame.new(side * 0.35, 0.9, 0) * CFrame.Angles(0, 0, math.rad(side * -20)), Color = COLORS.sprout, CanCollide = false, CanQuery = false, CanTouch = false }).Parent = m
		end
	end
	m.PrimaryPart = stem
	return m
end

local function clearTile(tile: Tile)
	if tile.model then
		tile.model:Destroy()
	end
	tile.model = nil
	tile.item = nil
	tile.state = "empty"
	tile.soil.Color = COLORS.soil
	tile.token += 1
end

local function showRipe(tile: Tile, it: FarmData.Item)
	if tile.model then
		tile.model:Destroy()
	end
	local m = cropModel(it)
	-- 익은 채소 밑에 희귀도 색 빛 고리. 희귀할수록 반짝인다.
	local ring = part({
		Name = "Ring",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.12, 6.4, 6.4),
		CFrame = CFrame.new(0, 0.06, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = if it.rarity == "common" then Color3.fromRGB(255, 226, 120) else SeaData.Rarity[it.rarity].color,
		Material = Enum.Material.Neon,
		Transparency = if it.rarity == "common" then 0.7 else 0.45,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	ring.Parent = m
	if it.rarity ~= "common" then
		local light = Instance.new("PointLight")
		light.Color = SeaData.Rarity[it.rarity].color
		light.Range = if it.rarity == "legend" then 16 else 9
		light.Brightness = 1.6
		light.Parent = ring
	end
	if it.rarity == "epic" or it.rarity == "legend" then
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Color = ColorSequence.new(SeaData.Rarity[it.rarity].color)
		sparkle.LightEmission = 1
		sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
		sparkle.Lifetime = NumberRange.new(0.6, 1)
		sparkle.Rate = 10
		sparkle.Speed = NumberRange.new(1.5, 3)
		sparkle.SpreadAngle = Vector2.new(60, 60)
		sparkle.EmissionDirection = Enum.NormalId.Right -- 눕힌 원통 기준 위쪽
		sparkle.Parent = ring
	end
	m:ScaleTo(1.4)
	m:PivotTo(CFrame.new(tile.center) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	m.Parent = root
	m:AddTag("Ripe") -- 각 화면에서 통통 튄다 (Ambient)
	tile.model = m
end

local function plant(tile: Tile)
	local it = FarmData.roll(FarmData.FIELD, rng)
	tile.item = it
	tile.state = "sprout"
	tile.soil.Color = COLORS.soilWet
	tile.token += 1
	local token = tile.token
	local sprout = sproutModel()
	sprout:PivotTo(CFrame.new(tile.center + Vector3.new(0, 0.45, 0)))
	sprout.Parent = root
	tile.model = sprout
	task.delay(SPROUT_SECONDS, function()
		if tile.token ~= token then
			return
		end
		tile.state = "ripe"
		showRipe(tile, it)
		task.delay(RIPE_SECONDS, function()
			if tile.token ~= token then
				return
			end
			-- 시든다: 갈색으로 바래며 쪼그라든다
			tile.state = "wilt"
			local model = tile.model
			if model then
				model:RemoveTag("Ripe")
				for _, p in model:GetDescendants() do
					if p:IsA("BasePart") and p.Name ~= "Ring" then
						p.Color = p.Color:Lerp(COLORS.wilt, 0.75)
					elseif p:IsA("BasePart") then
						p:Destroy()
					end
				end
				model:ScaleTo(model:GetScale() * 0.7)
				model:PivotTo(CFrame.new(tile.center) * CFrame.Angles(0, 0, math.rad(25)))
			end
			task.delay(WILT_SECONDS, function()
				if tile.token == token then
					clearTile(tile)
				end
			end)
		end)
	end)
end

local function harvest(player: Player, tile: Tile)
	local it = tile.item
	if not it then
		return
	end
	local position = tile.center
	clearTile(tile)
	local now = os.clock()
	local c = combo[player]
	if c and now - c.last <= FarmData.comboWindow(foundOf(player)) then
		c.count += 1
		c.last = now
	else
		c = { count = 1, last = now }
		combo[player] = c
	end
	local multiplier = FarmData.comboMultiplier(c.count)
	local amount, isNew = grant(player, it, FarmData.FIELD, multiplier)
	if amount then
		Remotes.Announce:FireClient(player, "harvested", { id = it.id, amount = amount, isNew = isNew, combo = c.count, mult = multiplier, x = position.X, y = position.Y + 3, z = position.Z })
	end
end

local function playersInField(): number
	local n = 0
	for _, player in Players:GetPlayers() do
		local r = rootOf(player)
		if r and inBox(r.Position, tiles[1].center - Vector3.new(TILE, 0, TILE), tiles[#tiles].center + Vector3.new(TILE, 0, TILE), 20) then
			n += 1
		end
	end
	return n
end

-- 밭 범위 (양 끝 칸 중심 기준)
local fieldLo, fieldHi = Vector3.zero, Vector3.zero

local function buildField()
	local w = (FIELD_COLS - 1) * TILE_STEP + TILE + 6
	local d = (FIELD_ROWS - 1) * TILE_STEP + TILE + 6
	-- 밭두렁 (낮은 흙둑, 걸어서 넘을 수 있다)
	part({ Name = "FieldBed", Size = Vector3.new(w, 0.3, d), CFrame = CFrame.new(FIELD_CENTER + Vector3.new(0, 0.55, 0)), Color = Color3.fromRGB(150, 110, 70), Material = Enum.Material.Ground }).Parent = root
	for c = 1, FIELD_COLS do
		for r = 1, FIELD_ROWS do
			local center = FIELD_CENTER + Vector3.new((c - (FIELD_COLS + 1) / 2) * TILE_STEP, 0.9, (r - (FIELD_ROWS + 1) / 2) * TILE_STEP)
			local soil = part({ Name = "Soil", Size = Vector3.new(TILE, 0.4, TILE), CFrame = CFrame.new(center - Vector3.new(0, 0.2, 0)), Color = COLORS.soil, Material = Enum.Material.Ground })
			soil.Parent = root
			-- 고랑 무늬
			for k = -1, 1 do
				part({ Name = "Furrow", Size = Vector3.new(TILE - 1, 0.1, 0.5), CFrame = CFrame.new(center + Vector3.new(0, 0.02, k * 2.4)), Color = Color3.fromRGB(80, 52, 32), Material = Enum.Material.Ground, CanCollide = false, CanQuery = false }).Parent = root
			end
			table.insert(tiles, { center = center, soil = soil, state = "empty", item = nil, model = nil, token = 0 })
		end
	end
	fieldLo = FIELD_CENTER - Vector3.new(w / 2, 0, d / 2)
	fieldHi = FIELD_CENTER + Vector3.new(w / 2, 0, d / 2)
	-- 허수아비
	local scare = FIELD_CENTER + Vector3.new(w / 2 + 4, 0.5, -d / 2 - 2)
	-- 꾸미기 허수아비 모델로 (없으면 블록)
	if not DecorModels.propAt(root, "scarecrow", CFrame.new(scare - Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, math.rad(-90), 0), 8, 6) then
		part({ Name = "Scarecrow", Size = Vector3.new(0.5, 7, 0.5), CFrame = CFrame.new(scare + Vector3.new(0, 3.5, 0)), Color = COLORS.woodDark, Material = Enum.Material.Wood }).Parent = root
		part({ Name = "Scarecrow", Size = Vector3.new(5, 0.4, 0.4), CFrame = CFrame.new(scare + Vector3.new(0, 5, 0)), Color = COLORS.woodDark, Material = Enum.Material.Wood }).Parent = root
		part({ Name = "Scarecrow", Shape = Enum.PartType.Ball, Size = Vector3.new(1.6, 1.6, 1.6), CFrame = CFrame.new(scare + Vector3.new(0, 7.2, 0)), Color = COLORS.hay, Material = Enum.Material.Fabric }).Parent = root
		part({ Name = "Scarecrow", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 2.6, 2.6), CFrame = CFrame.new(scare + Vector3.new(0, 8, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(200, 160, 80), Material = Enum.Material.Fabric }).Parent = root
		part({ Name = "Scarecrow", Size = Vector3.new(2.2, 2.4, 1), CFrame = CFrame.new(scare + Vector3.new(0, 5.4, 0)), Color = Color3.fromRGB(70, 110, 170), Material = Enum.Material.Fabric }).Parent = root
	end
	signPost(FIELD_CENTER + Vector3.new(w / 2 + 3, 0.5, d / 2 - 6), "밭 · 익은 채소를 밟아요|Field · step on ripe crops", 14, math.rad(90))
	-- 수확한 채소 바구니 (3D 모델, ServerStorage.FarmModels.Basket)
	local models = ServerStorage:FindFirstChild("FarmModels")
	local basket = models and models:FindFirstChild("Basket")
	if basket and basket:IsA("BasePart") then
		for k, offset in { Vector3.new(-w / 2 - 3.5, 0, -d / 2 + 3), Vector3.new(-w / 2 - 3, 0, -d / 2 + 8) } do
			local b = basket:Clone()
			b.Anchored = true
			b.CFrame = CFrame.new(FIELD_CENTER + offset + Vector3.new(0, 0.5 + b.Size.Y / 2, 0)) * CFrame.Angles(0, math.rad(k * 70), 0)
			b.Parent = root
		end
	end
end

local function fieldTick()
	-- 사람이 많을수록 채소가 더 많이 난다
	local active = 0
	local empty = {}
	for _, tile in tiles do
		if tile.state == "empty" then
			table.insert(empty, tile)
		else
			active += 1
		end
	end
	local cap = math.min(#tiles - 2, 6 + 3 * playersInField())
	if active < cap and #empty > 0 then
		plant(empty[rng:NextInteger(1, #empty)])
	end
end

local function checkHarvest()
	for _, player in Players:GetPlayers() do
		local r = rootOf(player)
		if r and r.Position.Y < 12 and inBox(r.Position, fieldLo, fieldHi, 2) then
			for _, tile in tiles do
				if tile.state == "ripe" and flat(r.Position - tile.center).Magnitude < HARVEST_RADIUS then
					harvest(player, tile)
				end
			end
		end
	end
end

-- ---------------------------------------------------------------- 목장
type Animal = {
	item: FarmData.Item,
	model: Model,
	body: BasePart,
	humanoid: Humanoid,
	mode: string, -- wild · follow
	owner: Player?,
	nextWander: number,
	radius: number,
}
local animals: { Animal } = {}
local followers: { [Player]: { Animal } } = {}
local templates: Folder? = nil

local function meadowSpot(): Vector3
	return Vector3.new(rng:NextNumber(MEADOW_MIN.X + 6, MEADOW_MAX.X - 6), 0, rng:NextNumber(MEADOW_MIN.Z + 6, MEADOW_MAX.Z - 6))
end

local function clampMeadow(p: Vector3): Vector3
	return Vector3.new(math.clamp(p.X, MEADOW_MIN.X + 3, MEADOW_MAX.X - 3), 0, math.clamp(p.Z, MEADOW_MIN.Z + 3, MEADOW_MAX.Z - 3))
end

-- 템플릿이 없을 때(다른 장소에서 열었을 때)를 위한 단순한 대체 모양
local function fallbackAnimal(shape: string): Model
	local m = Instance.new("Model")
	local function add(name, size, position, color, rounded)
		local p = part({
			Name = name, Size = size, CFrame = CFrame.new(position), Color = color,
			Shape = if rounded then Enum.PartType.Ball else Enum.PartType.Block,
			CanCollide = false, CanQuery = false, CanTouch = false,
		})
		p.Parent = m
		return p
	end
	local white = Color3.fromRGB(253, 246, 232)
	local dark = Color3.fromRGB(58, 36, 24)
	local pink = Color3.fromRGB(238, 156, 139)
	local base = add("Base", Vector3.new(0.5, 0.2, 0.5), Vector3.new(0, 0.1, 0), white)
	base.Transparency = 1
	if shape == "cow" then
		m.Name = "Cow"
		add("Torso", Vector3.new(3.55, 2.72, 4.85), Vector3.new(0, 2.52, 0.32), white, true)
		add("Head", Vector3.new(2, 1.95, 2.1), Vector3.new(0, 3.25, -2.13), white, true)
		add("Muzzle", Vector3.new(1.76, 0.94, 0.87), Vector3.new(0, 3, -3.05), pink, true)
		add("Forelock", Vector3.new(0.93, 0.51, 0.66), Vector3.new(0, 4.06, -2.59), white, true)
		add("Tail", Vector3.new(0.27, 1.3, 0.28), Vector3.new(0, 2.13, 2.36), white, true)
		add("TailTuft", Vector3.new(0.49, 0.53, 0.46), Vector3.new(0, 1.55, 2.40), dark, true)
		add("Udder", Vector3.new(1.45, 0.6, 1.5), Vector3.new(0, 1.45, 1.1), pink, true)
		for _, x in { -1, 1 } do
			add("Ear", Vector3.new(0.92, 0.45, 0.55), Vector3.new(x * 1.15, 3.83, -2.13), dark, true)
			add("EarInner", Vector3.new(0.64, 0.28, 0.18), Vector3.new(x * 1.21, 3.83, -2.38), pink, true)
			add("Horn", Vector3.new(0.32, 0.52, 0.36), Vector3.new(x * 0.65, 4.29, -2), white, true)
			add("Eye", Vector3.new(0.27, 0.33, 0.21), Vector3.new(x * 0.53, 3.56, -3), dark, true)
			add("EyeGlint", Vector3.new(0.088, 0.088, 0.07), Vector3.new(x * 0.53 - 0.04, 3.62, -3.099), white, true)
			add("Nostril", Vector3.new(0.17, 0.11, 0.07), Vector3.new(x * 0.36, 3.05, -3.435), dark, true)
			add("Patch", Vector3.new(0.49, 1.32, 1.47), Vector3.new(x * 1.57, 2.65, 0.48 * x), dark, true)
			for _, z in { -1.2, 1.46 } do
				add("Leg", Vector3.new(0.68, 1.45, 0.7), Vector3.new(x, 0.99, z), white)
				add("Hoof", Vector3.new(0.73, 0.38, 0.76), Vector3.new(x, 0.22, z), dark)
			end
		end
	else
		m.Name = "Chicken"
		local orange = Color3.fromRGB(230, 161, 50)
		local red = Color3.fromRGB(214, 64, 36)
		local feather = Color3.fromRGB(231, 219, 194)
		add("Torso", Vector3.new(1.32, 1.31, 1.45), Vector3.new(0, 0.95, 0.1), white, true)
		add("Head", Vector3.new(0.94, 0.95, 0.91), Vector3.new(0, 1.6, -0.45), white, true)
		for i = 0, 2 do
			local height = 0.27 + i * 0.06
			add("Comb", Vector3.new(0.24, height, 0.26), Vector3.new(0, 1.96 + height / 2, -0.23 - i * 0.16), red, true)
		end
		add("Beak", Vector3.new(0.35, 0.2, 0.33), Vector3.new(0, 1.57, -0.92), orange, true)
		add("Wattle", Vector3.new(0.23, 0.29, 0.19), Vector3.new(0, 1.39, -0.84), red, true)
		for _, side in { -1, 0, 1 } do
			local plume = add("TailFeather", Vector3.new(0.3, 0.73 - math.abs(side) * 0.12, 0.29), Vector3.new(side * 0.21, 1.24, 0.72), if side == 0 then white else feather, true)
			plume.CFrame *= CFrame.Angles(math.rad(28), 0, math.rad(-side * 24))
		end
		for _, side in { -1, 1 } do
			add("Eye", Vector3.new(0.18, 0.2, 0.15), Vector3.new(side * 0.25, 1.73, -0.805), dark, true)
			add("EyeGlint", Vector3.new(0.055, 0.055, 0.035), Vector3.new(side * 0.25 - 0.025, 1.77, -0.87), white, true)
			add("Wing", Vector3.new(0.31, 0.64, 0.81), Vector3.new(side * 0.58, 0.99, 0.11), white, true)
			add("WingFeather", Vector3.new(0.14, 0.29, 0.53), Vector3.new(side * 0.72, 0.93, 0.19), feather, true)
			add("Shank", Vector3.new(0.14, 0.29, 0.15), Vector3.new(side * 0.28, 0.25, -0.08), orange, true)
			add("Foot", Vector3.new(0.36, 0.15, 0.39), Vector3.new(side * 0.28, 0.15, -0.15), orange, true)
		end
	end
	m.PrimaryPart = base
	return m
end

local function animalVisual(it: FarmData.Item): Model
	local name = if it.shape == "cow" then "Cow" else "Chicken"
	local variant = if it.id == "quail_egg" then "Quail" elseif it.id == "silkie_egg" then "Silkie" else nil
	local special = variant and templates and templates:FindFirstChild(variant)
	local template = if it.shape == "cow" or it.id == "egg" then nil else templates and templates:FindFirstChild(name)
	local m: Model
	local textured = special and special:IsA("MeshPart")
	if textured then
		m = Instance.new("Model")
		m.Name = name
		local base = part({
			Name = "Base", Size = Vector3.new(0.5, 0.2, 0.5), CFrame = CFrame.new(0, 0.1, 0),
			Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false,
		})
		base.Parent = m
		m.PrimaryPart = base
		local bird = (special :: MeshPart):Clone()
		bird.Size = if variant == "Quail" then Vector3.new(1.36, 1.95, 1.9) else Vector3.new(1.42, 2.3, 1.96)
		bird.CFrame = base.CFrame * CFrame.new(0, bird.Size.Y / 2, 0)
		bird.Parent = m
	elseif template and template:IsA("Model") and template.PrimaryPart then
		m = template:Clone()
	else
		m = fallbackAnimal(it.shape)
	end
	m:ScaleTo(m:GetScale() * (it.scale or 1))
	-- 같은 모양을 다시 칠하되 표정과 눈·부리, 소의 귀·발굽·젖통은 살린다.
	for _, p in m:GetDescendants() do
		if p:IsA("LuaSourceContainer") then
			p:Destroy()
		elseif p:IsA("BasePart") then
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			if p:IsA("UnionOperation") then
				p.UsePartColor = true
			end
			if p.Name == "Base" or textured then
				continue
			end
			if it.id == "butter" then
				if p.Name == "Ear" or p.Name:find("Hoof") or p.Name == "TailTuft" then
					p.Color = Color3.fromRGB(115, 70, 37)
				elseif p.Name == "Torso" or p.Name == "Head" or p.Name == "Leg" or p.Name == "Tail" then
					p.Color = Color3.fromRGB(209, 148, 76)
				elseif p.Name == "Patch" or p.Name == "Forelock" then
					p.Color = Color3.fromRGB(183, 119, 59)
				end
			elseif variant or it.id == "golden_egg" then
				if p.Name == "Eye" or p.Name == "Beak" or p.Name == "Foot" then
					continue
				end
				if p:IsA("MeshPart") then
					local look = p:FindFirstChildWhichIsA("SurfaceAppearance")
					if look then look:Destroy() end
					p.TextureID = ""
				end
				p.Color = it.color
				if it.id == "golden_egg" then
					p.Material = Enum.Material.Metal
					p.Reflectance = 0.15
				end
			end
		end
	end
	return m
end

local function spawnAnimal(position: Vector3?)
	local it = FarmData.roll(FarmData.RANCH, rng)
	local visual = animalVisual(it)
	local _, size = visual:GetBoundingBox()
	local height = size.Y
	local body = part({
		Name = "HumanoidRootPart",
		Size = Vector3.new(math.max(1, size.X * 0.6), 1, math.max(1, size.Z * 0.6)),
		Transparency = 1,
		CanCollide = true,
		Anchored = false,
		Massless = false,
	})
	local model = Instance.new("Model")
	model.Name = "Animal_" .. it.id
	local spot = position or meadowSpot()
	local pivot = CFrame.new(spot.X, 0.5, spot.Z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	-- 모델 바닥(Base)을 땅에 맞추고, 몸통 부품은 높이의 가운데에 둔다
	visual:PivotTo(pivot)
	body.CFrame = pivot * CFrame.new(0, height / 2, 0)
	body.Parent = model
	for _, p in visual:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = body
			weld.Part1 = p
			weld.Parent = p
		end
	end
	visual.Parent = model
	local humanoid = Instance.new("Humanoid")
	humanoid.HipHeight = math.max(0.1, height / 2 - 0.5)
	humanoid.WalkSpeed = WANDER_SPEED
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = math.huge
	humanoid.Health = math.huge
	humanoid.Parent = model
	for _, s in { Enum.HumanoidStateType.FallingDown, Enum.HumanoidStateType.Ragdoll, Enum.HumanoidStateType.Climbing, Enum.HumanoidStateType.Seated, Enum.HumanoidStateType.Dead, Enum.HumanoidStateType.Swimming } do
		humanoid:SetStateEnabled(s, false)
	end
	model.PrimaryPart = body

	-- 머리 위 이름표 (가까이 오면 보인다)
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(140, 26)
	tag.StudsOffsetWorldSpace = Vector3.new(0, height / 2 + 1.4, 0)
	tag.MaxDistance = 55
	tag.AlwaysOnTop = false
	tag.LightInfluence = 0
	tag.Parent = body
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = if it.rarity == "common" then COLORS.cream else SeaData.Rarity[it.rarity].color
	label.TextStrokeTransparency = 0.3
	label.Text = (it.animal or "?") .. " · " .. SeaData.Rarity[it.rarity].name
	label:SetAttribute("TextEn", (it.animalEn or "?") .. " · " .. SeaData.Rarity[it.rarity].nameEn)
	label.Parent = tag

	if it.rarity == "epic" or it.rarity == "legend" then
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Color = ColorSequence.new(SeaData.Rarity[it.rarity].color)
		sparkle.LightEmission = 1
		sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
		sparkle.Lifetime = NumberRange.new(0.5, 0.9)
		sparkle.Rate = 10
		sparkle.Speed = NumberRange.new(1, 2)
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.Parent = body
	end

	model.Parent = root
	body:SetNetworkOwner(nil)
	table.insert(animals, {
		item = it,
		model = model,
		body = body,
		humanoid = humanoid,
		mode = "wild",
		owner = nil,
		nextWander = 0,
		radius = math.max(size.X, size.Z) / 2,
	})
end

local function removeAnimal(a: Animal)
	local index = table.find(animals, a)
	if index then
		table.remove(animals, index)
	end
	a.model:Destroy()
end

local function setLeading(player: Player)
	local list = followers[player]
	local n = if list then #list else 0
	player:SetAttribute("Leading", if n > 0 then n else nil)
end

-- 따라오던 동물이 놓쳐서 목장으로 돌아간다
local function release(a: Animal, poof: boolean)
	local owner = a.owner
	a.mode = "wild"
	a.owner = nil
	a.nextWander = 0
	if owner then
		local list = followers[owner]
		if list then
			local i = table.find(list, a)
			if i then
				table.remove(list, i)
			end
		end
		setLeading(owner)
	end
	if poof and a.model.Parent then
		local spot = meadowSpot()
		a.model:PivotTo(CFrame.new(spot.X, 0.5 + a.body.Size.Y / 2 + a.humanoid.HipHeight, spot.Z))
	end
end

local function releaseAll(player: Player, poof: boolean)
	local list = followers[player]
	if not list then
		return
	end
	for i = #list, 1, -1 do
		release(list[i], poof)
	end
	followers[player] = nil
	setLeading(player)
end

local function catch(player: Player, a: Animal)
	local list = followers[player] or {}
	followers[player] = list
	table.insert(list, a)
	a.mode = "follow"
	a.owner = player
	setLeading(player)
	Remotes.Announce:FireClient(player, "caught", { id = a.item.id, count = #list, max = FarmData.maxFollowers(foundOf(player)) })
end

local function deliverAnimals(player: Player)
	local list = followers[player]
	if not list or #list == 0 then
		return
	end
	followers[player] = nil
	setLeading(player)
	local total, items = 0, {}
	for _, a in list do
		local amount, isNew = grant(player, a.item, FarmData.RANCH, 1)
		if amount then
			total += amount
			table.insert(items, { id = a.item.id, amount = amount, isNew = isNew })
		end
		removeAnimal(a)
		task.delay(RESPAWN_SECONDS, spawnAnimal)
	end
	Remotes.Announce:FireClient(player, "penned", { total = total, items = items })
end

local function ranchTick()
	local now = os.clock()
	local people = {}
	for _, player in Players:GetPlayers() do
		local r = rootOf(player)
		if r then
			table.insert(people, { player = player, root = r })
		end
	end
	for _, a in animals do
		local pos = a.body.Position
		if a.mode == "wild" then
			-- 울타리 밖으로 밀려 나갔으면 목장 안으로 돌려보낸다
			if not inBox(pos, MEADOW_MIN, MEADOW_MAX, 2) or pos.Y < -10 then
				release(a, true)
				continue
			end
			local nearest, nearestDist = nil, FLEE_RADIUS
			for _, person in people do
				local d = flat(pos - person.root.Position).Magnitude
				if d < nearestDist then
					nearest, nearestDist = person, d
				end
			end
			if nearest then
				-- 사람 반대쪽으로 도망. 벽에 막히면 옆으로 꺾어 가장 멀어지는 쪽을 고른다.
				local away = flat(pos - nearest.root.Position)
				away = if away.Magnitude > 0.01 then away.Unit else Vector3.new(1, 0, 0)
				local best, bestScore = pos, -math.huge
				for _, turn in { 0, 40, -40, 80, -80, 120, -120 } do
					local dir = CFrame.Angles(0, math.rad(turn), 0):VectorToWorldSpace(away)
					local target = clampMeadow(pos + dir * 12)
					local score = flat(target - nearest.root.Position).Magnitude + flat(target - pos).Magnitude * 0.5 - math.abs(turn) * 0.02
					if score > bestScore then
						best, bestScore = target, score
					end
				end
				a.humanoid.WalkSpeed = a.item.speed or 12
				a.humanoid:MoveTo(Vector3.new(best.X, pos.Y, best.Z))
				a.nextWander = now + rng:NextNumber(1, 2)
			elseif now >= a.nextWander then
				local target = clampMeadow(pos + Vector3.new(rng:NextNumber(-14, 14), 0, rng:NextNumber(-14, 14)))
				a.humanoid.WalkSpeed = WANDER_SPEED
				a.humanoid:MoveTo(Vector3.new(target.X, pos.Y, target.Z))
				a.nextWander = now + rng:NextNumber(2, 5)
			end
		elseif a.mode == "follow" then
			local owner = a.owner
			local ownerRoot = owner and rootOf(owner)
			if not owner or not ownerRoot or flat(pos - ownerRoot.Position).Magnitude > ESCAPE_DISTANCE then
				local who = owner
				release(a, true)
				if who and who.Parent then
					Remotes.Announce:FireClient(who, "escaped", { id = a.item.id })
				end
				continue
			end
			local list = followers[owner :: Player] or {}
			local index = table.find(list, a) or 1
			local behind = ownerRoot.CFrame.LookVector * -1
			local target = ownerRoot.Position + flat(behind).Unit * (3 + index * 3.5)
			local d = flat(pos - target).Magnitude
			local ownerHumanoid = (owner :: Player).Character and (owner :: Player).Character:FindFirstChildOfClass("Humanoid")
			local ownerSpeed = if ownerHumanoid then ownerHumanoid.WalkSpeed else 16
			a.humanoid.WalkSpeed = if d > 6 then ownerSpeed + 6 else ownerSpeed
			if d > 1.5 then
				a.humanoid:MoveTo(Vector3.new(target.X, pos.Y, target.Z))
			end
		end
	end
end

local function checkRanch()
	for _, player in Players:GetPlayers() do
		local r = rootOf(player)
		if not r then
			continue
		end
		local list = followers[player]
		-- 우리 안에 들어가면 데려온 동물을 모두 넘긴다
		if list and #list > 0 and inBox(r.Position, PEN_MIN, PEN_MAX) then
			deliverAnimals(player)
			continue
		end
		if (list and #list or 0) >= FarmData.maxFollowers(foundOf(player)) then
			continue
		end
		if not inBox(r.Position, MEADOW_MIN, MEADOW_MAX, 4) then
			continue
		end
		for _, a in animals do
			if a.mode == "wild" then
				local d = flat(a.body.Position - r.Position).Magnitude
				if d < a.radius + 1.6 and math.abs(a.body.Position.Y - r.Position.Y) < 5 then
					catch(player, a)
					break
				end
			end
		end
	end
end

local function fence(from: Vector3, to: Vector3)
	local mid = (from + to) / 2
	local length = (to - from).Magnitude
	local cf = CFrame.lookAt(mid, to)
	for _, y in { 1.6, 3 } do
		part({ Name = "FenceRail", Size = Vector3.new(0.3, 0.4, length), CFrame = cf + Vector3.new(0, y, 0), Color = COLORS.wood, Material = Enum.Material.Wood }).Parent = root
	end
	-- 동물이 빠져나가지 않게 보이지 않는 벽
	part({ Name = "FenceWall", Size = Vector3.new(0.4, 6, length), CFrame = cf + Vector3.new(0, 3.5, 0), Transparency = 1 }).Parent = root
	local posts = math.max(1, math.floor(length / 6))
	for k = 0, posts do
		local p = from:Lerp(to, k / posts)
		part({ Name = "FencePost", Size = Vector3.new(0.6, 4, 0.6), CFrame = CFrame.new(p + Vector3.new(0, 2.5, 0)), Color = COLORS.woodDark, Material = Enum.Material.Wood }).Parent = root
	end
end

local function buildRanch()
	local y = 0.5
	local lo, hi = MEADOW_MIN, MEADOW_MAX
	part({ Name = "Meadow", Size = Vector3.new(hi.X - lo.X, 0.2, hi.Z - lo.Z), CFrame = CFrame.new((lo.X + hi.X) / 2, 0.55, (lo.Z + hi.Z) / 2), Color = Color3.fromRGB(132, 190, 92), Material = Enum.Material.Grass }).Parent = root
	fence(Vector3.new(lo.X, y, lo.Z), Vector3.new(hi.X, y, lo.Z))
	fence(Vector3.new(lo.X, y, hi.Z), Vector3.new(hi.X, y, hi.Z))
	fence(Vector3.new(lo.X, y, lo.Z), Vector3.new(lo.X, y, hi.Z))
	fence(Vector3.new(hi.X, y, lo.Z), Vector3.new(hi.X, y, MEADOW_DOOR_Z[1]))
	fence(Vector3.new(hi.X, y, MEADOW_DOOR_Z[2]), Vector3.new(hi.X, y, hi.Z))
	-- 동쪽 틈으로 사람이 드나든다. 풀린 동물은 늘 울타리 안쪽 지점으로만 움직이고, 밀려 나가면 안으로 돌려보낸다.
	signPost(Vector3.new(hi.X + 3, y, MEADOW_DOOR_Z[2] + 6), "목장 · 동물에 닿으면 따라와요|Ranch · touch an animal to lead it", 16, math.rad(90))

	-- 건초 더미·물통
	for k = 1, 5 do
		local spot = meadowSpot()
		if not DecorModels.propAt(root, "hay_bale", CFrame.new(spot.X, 0.5, spot.Z) * CFrame.Angles(0, k, 0), 2.8, 3.4) then
			part({ Name = "Hay", Shape = Enum.PartType.Cylinder, Size = Vector3.new(3, 3, 3), CFrame = CFrame.new(spot.X, 2, spot.Z) * CFrame.Angles(0, k, math.rad(90)), Color = COLORS.hay, Material = Enum.Material.Fabric }).Parent = root
		end
	end

	-- 우리 (울타리 3면 + 남쪽으로 열림) 와 빨간 헛간
	local plo, phi = PEN_MIN, PEN_MAX
	part({ Name = "PenFloor", Size = Vector3.new(phi.X - plo.X, 0.2, phi.Z - plo.Z), CFrame = CFrame.new((plo.X + phi.X) / 2, 0.6, (plo.Z + phi.Z) / 2), Color = Color3.fromRGB(214, 186, 120), Material = Enum.Material.Fabric }).Parent = root
	fence(Vector3.new(plo.X, y, plo.Z), Vector3.new(plo.X, y, phi.Z))
	fence(Vector3.new(phi.X, y, plo.Z), Vector3.new(phi.X, y, phi.Z))
	local barnZ = phi.Z + 7
	local barnX = (plo.X + phi.X) / 2
	part({ Name = "Barn", Size = Vector3.new(phi.X - plo.X + 4, 14, 12), CFrame = CFrame.new(barnX, 7.5, barnZ), Color = COLORS.barn, Material = Enum.Material.WoodPlanks }).Parent = root
	for _, side in { -1, 1 } do
		part({
			Name = "BarnRoof",
			Size = Vector3.new(phi.X - plo.X + 6, 1, 9),
			CFrame = CFrame.new(barnX, 17, barnZ + side * 3.2) * CFrame.Angles(math.rad(side * 35), 0, 0),
			Color = COLORS.roof,
			Material = Enum.Material.Slate,
		}).Parent = root
	end
	-- 지붕 밑 양쪽 세모 벽 (없으면 옆에서 지붕 속이 비어 보인다)
	local barnW = phi.X - plo.X + 4
	for _, xs in { -1, 1 } do
		for _, zs in { -1, 1 } do
			local gable = Instance.new("WedgePart")
			gable.Name = "BarnGable"
			gable.Anchored = true
			gable.Size = Vector3.new(0.6, 4.2, 6)
			gable.CFrame = CFrame.new(barnX + xs * (barnW / 2 - 0.3), 14.5 + 2.1, barnZ + zs * 3) * CFrame.Angles(0, if zs > 0 then math.pi else 0, 0)
			gable.Color = COLORS.barn
			gable.Material = Enum.Material.WoodPlanks
			gable.TopSurface = Enum.SurfaceType.Smooth
			gable.BottomSurface = Enum.SurfaceType.Smooth
			gable.Parent = root
		end
	end
	part({ Name = "BarnDoor", Size = Vector3.new(8, 9, 0.4), CFrame = CFrame.new(barnX, 5, barnZ - 6.1), Color = Color3.fromRGB(240, 230, 210), Material = Enum.Material.WoodPlanks }).Parent = root
	board(CFrame.new(barnX, 11.5, barnZ - 6.3), "우리 · 여기로 데려와요|Pen · bring animals here", 16)
	-- 우리 바닥 위 은은한 표시
	local glow = part({
		Name = "PenGlow",
		Size = Vector3.new(phi.X - plo.X - 2, 0.1, phi.Z - plo.Z - 2),
		CFrame = CFrame.new((plo.X + phi.X) / 2, 0.72, (plo.Z + phi.Z) / 2),
		Color = Color3.fromRGB(255, 220, 120),
		Material = Enum.Material.Neon,
		Transparency = 0.8,
		CanCollide = false,
		CanQuery = false,
	})
	glow.Parent = root
end

-- ---------------------------------------------------------------- 지역 전체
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

local function buildRegion()
	local size = REGION_MAX - REGION_MIN
	local center = (REGION_MIN + REGION_MAX) / 2
	part({ Name = "Ground", Size = Vector3.new(size.X, 1, size.Z), CFrame = CFrame.new(center.X, 0, center.Z), Color = COLORS.grass, Material = Enum.Material.Grass }).Parent = root
	-- 울타리 대신 둘레 산울타리 (높아서 못 넘는다)
	for _, side in { -1, 1 } do
		part({ Name = "Hedge", Size = Vector3.new(size.X + 8, 10, 4), CFrame = CFrame.new(center.X, 5, center.Z + side * (size.Z / 2 + 2)), Color = COLORS.hedge, Material = Enum.Material.Grass }).Parent = root
		part({ Name = "Hedge", Size = Vector3.new(4, 10, size.Z), CFrame = CFrame.new(center.X + side * (size.X / 2 + 2), 5, center.Z), Color = COLORS.hedge, Material = Enum.Material.Grass }).Parent = root
	end
	-- 흙길: 입구 → 밭 · 목장
	part({ Name = "Path", Size = Vector3.new(80, 0.2, 8), CFrame = CFrame.new(-1040, 0.55, 0), Color = COLORS.path, Material = Enum.Material.Ground }).Parent = root
	part({ Name = "Path", Size = Vector3.new(8, 0.2, 40), CFrame = CFrame.new(-1076, 0.56, 22), Color = COLORS.path, Material = Enum.Material.Ground }).Parent = root
	part({ Name = "Path", Size = Vector3.new(8, 0.2, 14), CFrame = CFrame.new(-1076, 0.56, -10), Color = COLORS.path, Material = Enum.Material.Ground }).Parent = root
	-- 나무 몇 그루
	local layout = Random.new(20261201)
	for _ = 1, 14 do
		local x = layout:NextNumber(REGION_MIN.X + 6, REGION_MAX.X - 6)
		local z = if layout:NextNumber() < 0.5 then layout:NextNumber(REGION_MIN.Z + 4, REGION_MIN.Z + 12) else layout:NextNumber(REGION_MAX.Z - 10, REGION_MAX.Z - 4)
		if x > -1070 and z > 30 then
			continue -- 헛간 자리
		end
		local h = layout:NextNumber(5, 8)
		if not DecorModels.propAt(root, "tree", CFrame.new(x, 0.5, z) * CFrame.Angles(0, layout:NextNumber(0, 6.28), 0), h + 4, 8) then
			part({ Name = "Trunk", Size = Vector3.new(1.2, h, 1.2), CFrame = CFrame.new(x, h / 2 + 0.5, z), Color = COLORS.woodDark, Material = Enum.Material.Wood }).Parent = root
			part({ Name = "Leaves", Shape = Enum.PartType.Ball, Size = Vector3.new(6, 6, 6), CFrame = CFrame.new(x, h + 2.5, z), Color = Color3.fromRGB(80, 150, 70), Material = Enum.Material.Grass }).Parent = root
		end
	end
	signPost(Vector3.new(-1040, 0.5, -12), "시골 장터 · 밭과 목장|Countryside · field & ranch", 16, math.rad(90))

	buildField()
	buildRanch()

	buildGate(PLAZA_GATE, "시골 장터 · 밭과 목장|Countryside · field & ranch", function(player)
		local character = player.Character
		if character then
			character:PivotTo(FARM_ARRIVAL)
		end
	end)
	buildGate(CFrame.new(-1006, 0.5, 0) * CFrame.Angles(0, math.rad(90), 0), "광장으로 돌아가기|Back to plaza", function(player)
		releaseAll(player, true)
		local character = player.Character
		if character then
			character:PivotTo(PLAZA_ARRIVAL)
		end
	end)
end

function Farm.init(deps)
	api = deps
	templates = ServerStorage:FindFirstChild("FarmModels") :: Folder?
	if not templates then
		warn("[Farm] ServerStorage.FarmModels가 없어 단순한 동물 모양을 씁니다")
	end
	root = Instance.new("Folder")
	root.Name = "Farm"
	root.Parent = workspace
	buildRegion()
	for _ = 1, MEADOW_ANIMALS do
		spawnAnimal()
	end

	local function onCharacter(player: Player)
		releaseAll(player, true)
		combo[player] = nil
	end
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			onCharacter(player)
		end)
	end)
	for _, player in Players:GetPlayers() do
		player.CharacterAdded:Connect(function()
			onCharacter(player)
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		releaseAll(player, true)
		followers[player] = nil
		combo[player] = nil
	end)

	local fast, slow, grow = 0, 0, 0
	RunService.Heartbeat:Connect(function(dt)
		fast += dt
		slow += dt
		grow += dt
		if fast >= 0.1 then
			fast = 0
			checkHarvest()
			checkRanch()
		end
		if slow >= 0.25 then
			slow = 0
			ranchTick()
		end
		if grow >= 0.45 then
			grow = 0
			fieldTick()
		end
	end)
end

-- Studio 테스트용: 시골 장터 입구로 보낸다
function Farm.toFarm(player: Player)
	local character = player.Character
	if character then
		character:PivotTo(FARM_ARRIVAL)
	end
end

return Farm
