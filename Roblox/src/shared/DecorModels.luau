--!strict
-- 꾸미기 아이템 겉모습. 전부 블록으로 만든다 (게임 전체가 블록 느낌).
-- 서버는 진짜 아이템을, 클라이언트는 같은 함수로 반투명 미리보기를 만든다.
-- 모델의 기준점(Pivot)은 차지한 칸의 가운데 바닥이고, 앞(-Z)이 광장 쪽이다.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DecorModels = {}

-- 진짜 모델로 보여 주는 아이템: ServerStorage의 이 모델을 서버가 ReplicatedStorage.DecorAssets에 아이템 id 이름으로 복사해 둔다.
-- 복사본이 없으면(모델을 지웠거나 아직 안 왔으면) 아래 블록 모양 그대로.
DecorModels.assetSources = {
	golden_stew = "RebirthModels/GoldenStewStatue",
	lantern = "RebirthModels/FestivalLantern",
	banner = "RebirthModels/FestivalBanner",
	octopus_statue = "SeaModels/Octopus",
	shrimp_statue = "SeaModels/Shrimp",
	jellyfish_lamp = "SeaModels/Jellyfish",
}
-- AI로 만든 가구 모델 (Studio ServerStorage.DecorModels 안에 아이템 id 이름으로 둔다)
-- 꾸미기 아이템은 아니지만 다른 곳 장식에 쓰는 모델 (시골 장터 건초 더미)
DecorModels.assetSources.hay_bale = "DecorModels/hay_bale"
for _, id in { "bush", "rock", "flower_bed", "tree", "pond", "chair", "table", "parasol", "pyeongsang", "fence", "street_lamp", "cow_statue", "stone_wall", "path_tile", "fountain", "scarecrow", "hanok_wall", "jangdokdae", "seokdeung", "cheongsa_lantern", "hanok_gate", "jeongja" } do
	DecorModels.assetSources[id] = "DecorModels/" .. id
end

local C = {
	wood = Color3.fromRGB(150, 98, 58),
	woodDark = Color3.fromRGB(112, 70, 40),
	leaf = Color3.fromRGB(86, 150, 64),
	leafDark = Color3.fromRGB(62, 122, 50),
	stone = Color3.fromRGB(160, 156, 148),
	stoneDark = Color3.fromRGB(122, 118, 112),
	dirt = Color3.fromRGB(120, 84, 56),
	water = Color3.fromRGB(80, 160, 220),
	red = Color3.fromRGB(214, 64, 36),
	cream = Color3.fromRGB(253, 246, 232),
	steel = Color3.fromRGB(190, 190, 196),
	gold = Color3.fromRGB(255, 196, 48),
	lamp = Color3.fromRGB(255, 226, 150),
	pink = Color3.fromRGB(255, 140, 190),
	orange = Color3.fromRGB(246, 128, 70),
	cow = Color3.fromRGB(245, 245, 240),
	ink = Color3.fromRGB(40, 32, 28),
}

type Props = { [string]: any }

local function add(model: Model, props: Props): BasePart
	local className = props.Class or "Part"
	local p = Instance.new(className) :: BasePart
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		if k ~= "Class" and k ~= "At" then
			(p :: any)[k] = v
		end
	end
	if props.At then
		p.CFrame = props.At
	end
	p.Parent = model
	return p
end

local function box(model: Model, size: Vector3, at: CFrame, color: Color3, extra: Props?): BasePart
	local props: Props = { Size = size, At = at, Color = color }
	for k, v in extra or {} do
		props[k] = v
	end
	return add(model, props)
end

local function ball(model: Model, d: number, at: CFrame, color: Color3, extra: Props?): BasePart
	local props: Props = { Shape = Enum.PartType.Ball, Size = Vector3.new(d, d, d), At = at, Color = color }
	for k, v in extra or {} do
		props[k] = v
	end
	return add(model, props)
end

-- 세운 원통 (높이 h, 지름 d)
local function cylinder(model: Model, h: number, d: number, at: CFrame, color: Color3, extra: Props?): BasePart
	local props: Props = { Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, d, d), At = at * CFrame.Angles(0, 0, math.rad(90)), Color = color }
	for k, v in extra or {} do
		props[k] = v
	end
	return add(model, props)
end

local function light(parent: BasePart, color: Color3, range: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = 1.2
	l.Parent = parent
end

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

local builders: { [string]: (Model) -> () } = {}

-- 서버 전용: ServerStorage 모델을 ReplicatedStorage.DecorAssets에 아이템 id 이름으로 복사한다 (꾸미기 미리보기도 써야 해서).
-- 광장 꾸미기가 부지보다 먼저 만들어지니, 무언가를 짓기 전에 한 번 부른다. 여러 번 불러도 괜찮다.
function DecorModels.prepareAssets()
	local ServerStorage = game:GetService("ServerStorage")
	local assets = ReplicatedStorage:FindFirstChild("DecorAssets") or Instance.new("Folder")
	assets.Name = "DecorAssets"
	for id, path in DecorModels.assetSources do
		local folderName, name = string.match(path, "^(.-)/(.+)$")
		local folder = folderName and ServerStorage:FindFirstChild(folderName)
		local source = folder and folder:FindFirstChild(name)
		if source and not assets:FindFirstChild(id) then
			local copy = source:Clone()
			for _, d in copy:GetDescendants() do
				if d:IsA("LuaSourceContainer") then
					d:Destroy()
				end
			end
			copy.Name = id
			copy.Parent = assets
		end
	end
	assets.Parent = ReplicatedStorage
end

-- 진짜 모델을 m 안에 넣는다. 높이 height(가로·세로는 maxW 안)로 맞추고, 바닥 가운데가 cf에 오게. 모델이 없으면 false.
local function figure(m: Model, id: string, height: number, maxW: number, cf: CFrame, tint: Color3?): boolean
	local folder = ReplicatedStorage:FindFirstChild("DecorAssets")
	local template = folder and folder:FindFirstChild(id)
	if not template then
		return false
	end
	local fig: Model
	if template:IsA("Model") then
		fig = template:Clone()
	else
		fig = Instance.new("Model")
		local part = template:Clone()
		part.Parent = fig
		if part:IsA("BasePart") then
			fig.PrimaryPart = part
		end
	end
	fig.Name = "Figure"
	for _, d in fig:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanTouch = false
			if tint then
				-- 그림(텍스처)을 빼고 한 색으로 칠한다 (황금 동상처럼 반짝이게)
				d.Color = tint
				d.Material = Enum.Material.SmoothPlastic
				d.Reflectance = 0.05
				if d:IsA("MeshPart") then
					d.TextureID = ""
				end
			end
		elseif tint and d:IsA("SurfaceAppearance") then
			d:Destroy()
		end
	end
	local _, size = fig:GetBoundingBox()
	local s = math.min(height / math.max(size.Y, 0.01), maxW / math.max(size.X, size.Z, 0.01))
	fig:ScaleTo(fig:GetScale() * s)
	local box, size2 = fig:GetBoundingBox()
	fig:PivotTo(cf * CFrame.new(0, size2.Y / 2, 0) * box:ToObjectSpace(fig:GetPivot()))
	fig.Parent = m
	return true
end

-- 진짜 모델이 있으면 그걸로, 없으면 블록 모양(fallback)으로
local function withAsset(id: string, real: (Model) -> boolean, fallback: (Model) -> ())
	builders[id] = function(m)
		if not real(m) then
			m:ClearAllChildren()
			fallback(m)
		end
	end
end

-- ---------------------------------------------------------------- 자연
builders.bush = function(m)
	ball(m, 3, at(-0.4, 1.3, 0.3), C.leaf)
	ball(m, 2.4, at(0.9, 1.1, -0.4), C.leafDark)
	ball(m, 2, at(0.2, 2.2, -0.2), C.leaf)
end

builders.rock = function(m)
	box(m, Vector3.new(3, 1.8, 2.6), at(0, 0.9, 0) * CFrame.Angles(0, math.rad(20), math.rad(6)), C.stone, { Material = Enum.Material.Slate })
	box(m, Vector3.new(1.4, 1, 1.4), at(1.2, 0.5, 1), C.stoneDark, { Material = Enum.Material.Slate })
end

builders.flower_bed = function(m)
	box(m, Vector3.new(3.8, 0.6, 3.8), at(0, 0.3, 0), C.dirt, { Material = Enum.Material.Ground })
	local colors = { C.red, C.pink, C.gold, C.cream, C.red, C.pink, C.gold, C.cream, C.red }
	local k = 0
	for i = -1, 1 do
		for j = -1, 1 do
			k += 1
			box(m, Vector3.new(0.25, 0.9, 0.25), at(i * 1.15, 1.05, j * 1.15), C.leafDark, { CanCollide = false })
			ball(m, 0.8, at(i * 1.15, 1.6, j * 1.15), colors[k], { CanCollide = false })
		end
	end
end

builders.tree = function(m)
	cylinder(m, 5, 1.3, at(0, 2.5, 0), C.woodDark, { Material = Enum.Material.Wood })
	box(m, Vector3.new(5.4, 3.2, 5.4), at(0, 6, 0), C.leaf)
	box(m, Vector3.new(3.6, 2.4, 3.6), at(0, 8.6, 0) * CFrame.Angles(0, math.rad(45), 0), C.leafDark)
end

builders.pond = function(m)
	for _, side in { { 0, -2.7, 7.8, 0.6 }, { 0, 2.7, 7.8, 0.6 }, { -3.7, 0, 0.6, 5.4 }, { 3.7, 0, 0.6, 5.4 } } do
		box(m, Vector3.new(side[3], 0.7, side[4]), at(side[1], 0.35, side[2]), C.stone, { Material = Enum.Material.Slate })
	end
	box(m, Vector3.new(6.8, 0.3, 4.8), at(0, 0.3, 0), C.water, { Material = Enum.Material.Glass, Transparency = 0.2, CanCollide = false })
	cylinder(m, 0.12, 1.4, at(-1.5, 0.48, 0.8), C.leaf, { CanCollide = false })
	cylinder(m, 0.12, 1, at(1.6, 0.48, -0.9), C.leaf, { CanCollide = false })
	ball(m, 0.5, at(-1.5, 0.6, 0.8), C.pink, { CanCollide = false })
end

-- ---------------------------------------------------------------- 가게
local function seat(m: Model, size: Vector3, cf: CFrame, color: Color3)
	add(m, { Class = "Seat", Size = size, At = cf, Color = color, Material = Enum.Material.WoodPlanks })
end

builders.chair = function(m)
	seat(m, Vector3.new(1.8, 0.3, 1.8), at(0, 1.6, 0), C.wood)
	for _, x in { -0.75, 0.75 } do
		for _, z in { -0.75, 0.75 } do
			box(m, Vector3.new(0.25, 1.5, 0.25), at(x, 0.75, z), C.woodDark)
		end
	end
	box(m, Vector3.new(1.8, 1.8, 0.25), at(0, 2.6, 0.8), C.wood)
end

builders.table = function(m)
	cylinder(m, 0.3, 3.4, at(0, 2.4, 0), C.wood, { Material = Enum.Material.WoodPlanks })
	cylinder(m, 2.2, 0.4, at(0, 1.15, 0), C.woodDark)
	cylinder(m, 0.2, 1.8, at(0, 0.1, 0), C.woodDark)
	-- 작은 낙곱새 냄비
	cylinder(m, 0.6, 1.4, at(0, 2.85, 0), Color3.fromRGB(60, 52, 50), { Material = Enum.Material.Metal, CanCollide = false })
	cylinder(m, 0.1, 1.2, at(0, 3.15, 0), C.red, { CanCollide = false })
end

builders.lantern = function(m)
	box(m, Vector3.new(0.3, 4.4, 0.3), at(0, 2.2, 0.5), C.woodDark)
	box(m, Vector3.new(1.4, 0.2, 0.2), at(0, 4.3, 0), C.woodDark)
	local bulb = ball(m, 1.5, at(0, 3.2, -0.3), C.red, { Material = Enum.Material.Neon, CanCollide = false })
	light(bulb, Color3.fromRGB(255, 120, 80), 12)
end

builders.banner = function(m)
	box(m, Vector3.new(0.3, 7, 0.3), at(0.8, 3.5, 0), C.woodDark)
	local flag = box(m, Vector3.new(1.5, 4, 0.15), at(0, 4.6, 0), C.red, { CanCollide = false })
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0
		gui.Parent = flag
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.TextColor3 = C.cream
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.Text = "낙\n곱\n새"
		label.Parent = gui
	end
end

builders.parasol = function(m)
	box(m, Vector3.new(0.3, 6, 0.3), at(0, 3, 0), C.steel, { Material = Enum.Material.Metal })
	cylinder(m, 0.4, 5.2, at(0, 6, 0), C.red, { CanCollide = false })
	cylinder(m, 0.5, 3, at(0, 6.3, 0), C.cream, { CanCollide = false })
	ball(m, 0.6, at(0, 6.6, 0), C.red, { CanCollide = false })
end

builders.pyeongsang = function(m)
	seat(m, Vector3.new(7.6, 0.6, 5.6), at(0, 1.6, 0), C.wood)
	for _, x in { -3.4, 3.4 } do
		for _, z in { -2.4, 2.4 } do
			box(m, Vector3.new(0.6, 1.3, 0.6), at(x, 0.65, z), C.woodDark)
		end
	end
	-- 방석 둘
	box(m, Vector3.new(1.6, 0.3, 1.6), at(-1.8, 2.05, 0), C.red, { CanCollide = false })
	box(m, Vector3.new(1.6, 0.3, 1.6), at(1.8, 2.05, 0), C.red, { CanCollide = false })
end

-- ---------------------------------------------------------------- 울타리·길
builders.path_tile = function(m)
	box(m, Vector3.new(1.8, 0.2, 1.8), at(-0.95, 0.1, -0.95), C.stone, { Material = Enum.Material.Slate })
	box(m, Vector3.new(1.8, 0.2, 1.8), at(0.95, 0.1, -0.95), C.stoneDark, { Material = Enum.Material.Slate })
	box(m, Vector3.new(1.8, 0.2, 1.8), at(-0.95, 0.1, 0.95), C.stoneDark, { Material = Enum.Material.Slate })
	box(m, Vector3.new(1.8, 0.2, 1.8), at(0.95, 0.1, 0.95), C.stone, { Material = Enum.Material.Slate })
end

builders.fence = function(m)
	for _, x in { -1.7, 1.7 } do
		box(m, Vector3.new(0.5, 3, 0.5), at(x, 1.5, 0), C.woodDark)
	end
	box(m, Vector3.new(4, 0.4, 0.25), at(0, 2.2, 0), C.wood)
	box(m, Vector3.new(4, 0.4, 0.25), at(0, 1.2, 0), C.wood)
end

builders.stone_wall = function(m)
	box(m, Vector3.new(2, 1.2, 1.6), at(-1, 0.6, 0), C.stone, { Material = Enum.Material.Slate })
	box(m, Vector3.new(2, 1.2, 1.6), at(1, 0.6, 0), C.stoneDark, { Material = Enum.Material.Slate })
	box(m, Vector3.new(2, 1.1, 1.5), at(0, 1.75, 0), C.stone, { Material = Enum.Material.Slate })
	box(m, Vector3.new(1, 1.1, 1.5), at(-1.5, 1.75, 0), C.stoneDark, { Material = Enum.Material.Slate })
	box(m, Vector3.new(1, 1.1, 1.5), at(1.5, 1.75, 0), C.stoneDark, { Material = Enum.Material.Slate })
end

builders.street_lamp = function(m)
	cylinder(m, 0.4, 1.4, at(0, 0.2, 0), C.ink, { Material = Enum.Material.Metal })
	cylinder(m, 7.5, 0.35, at(0, 4, 0), C.ink, { Material = Enum.Material.Metal })
	box(m, Vector3.new(1.2, 0.2, 1.2), at(0, 8.4, 0), C.ink, { Material = Enum.Material.Metal })
	local lamp = box(m, Vector3.new(0.9, 1, 0.9), at(0, 7.8, 0), C.lamp, { Material = Enum.Material.Neon, CanCollide = false })
	light(lamp, C.lamp, 16)
end

-- ---------------------------------------------------------------- 특별
local function pedestal(m: Model, size: number, color: Color3?)
	box(m, Vector3.new(size, 1, size), at(0, 0.5, 0), color or C.stone, { Material = Enum.Material.Slate })
	box(m, Vector3.new(size - 0.8, 0.4, size - 0.8), at(0, 1.2, 0), C.stoneDark, { Material = Enum.Material.Slate })
end

builders.fountain = function(m)
	for _, side in { { 0, -3.6, 8, 0.8 }, { 0, 3.6, 8, 0.8 }, { -3.6, 0, 0.8, 6.4 }, { 3.6, 0, 0.8, 6.4 } } do
		box(m, Vector3.new(side[3], 1.4, side[4]), at(side[1], 0.7, side[2]), C.stone, { Material = Enum.Material.Slate })
	end
	box(m, Vector3.new(6.4, 0.3, 6.4), at(0, 1.1, 0), C.water, { Material = Enum.Material.Glass, Transparency = 0.2, CanCollide = false })
	cylinder(m, 3, 1, at(0, 2.5, 0), C.stone, { Material = Enum.Material.Slate })
	cylinder(m, 0.4, 3, at(0, 4, 0), C.stone, { Material = Enum.Material.Slate })
	local spout = ball(m, 0.8, at(0, 4.5, 0), C.water, { Material = Enum.Material.Glass, Transparency = 0.3, CanCollide = false })
	local water = Instance.new("ParticleEmitter")
	water.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	water.Color = ColorSequence.new(Color3.fromRGB(170, 220, 255))
	water.Size = NumberSequence.new(0.4)
	water.Lifetime = NumberRange.new(0.8, 1.1)
	water.Rate = 30
	water.Speed = NumberRange.new(6, 8)
	water.SpreadAngle = Vector2.new(18, 18)
	water.Acceleration = Vector3.new(0, -20, 0)
	water.EmissionDirection = Enum.NormalId.Top
	water.Parent = spout
end

builders.octopus_statue = function(m)
	pedestal(m, 5)
	local red = Color3.fromRGB(200, 70, 80)
	ball(m, 3, at(0, 4.2, 0), red, { Material = Enum.Material.Marble })
	ball(m, 0.6, at(-0.6, 4.3, -1.35), C.cream)
	ball(m, 0.6, at(0.6, 4.3, -1.35), C.cream)
	ball(m, 0.3, at(-0.6, 4.3, -1.6), C.ink)
	ball(m, 0.3, at(0.6, 4.3, -1.6), C.ink)
	for k = 1, 8 do
		local a = (k - 1) / 8 * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local base = Vector3.new(0, 2.8, 0) + dir * 0.9
		add(m, {
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(2.2, 0.5, 0.5),
			At = CFrame.lookAt(base + dir * 0.9 - Vector3.new(0, 0.6, 0), base + dir * 2) * CFrame.Angles(0, math.rad(90), 0),
			Color = red,
			Material = Enum.Material.Marble,
			CanCollide = false,
		})
	end
end

builders.cow_statue = function(m)
	pedestal(m, 5.6)
	box(m, Vector3.new(2, 1.8, 3.4), at(0, 3.6, 0.3), C.cow)
	box(m, Vector3.new(1.4, 1.4, 1.3), at(0, 4.2, -1.9), C.cow)
	box(m, Vector3.new(1, 0.6, 0.3), at(0, 3.8, -2.6), C.pink)
	box(m, Vector3.new(0.8, 0.8, 0.1), at(0.6, 3.9, 0.9), C.ink)
	box(m, Vector3.new(0.9, 0.7, 0.1), at(-0.5, 3.4, -0.4), C.ink)
	box(m, Vector3.new(0.25, 0.5, 0.25), at(-0.55, 5.1, -1.9), C.cream)
	box(m, Vector3.new(0.25, 0.5, 0.25), at(0.55, 5.1, -1.9), C.cream)
	for _, x in { -0.65, 0.65 } do
		for _, z in { -0.9, 1.5 } do
			box(m, Vector3.new(0.5, 1.3, 0.5), at(x, 2.05, z), C.cow)
		end
	end
end

builders.shrimp_statue = function(m)
	pedestal(m, 5)
	-- 몸통 마디를 반원으로 둥글게
	for k = 0, 6 do
		local a = math.rad(200 - k * 30)
		local size = 1.5 - k * 0.12
		ball(m, size, at(math.cos(a) * 1.5, 3.6 + math.sin(a) * 1.5, 0), C.orange, { Material = Enum.Material.Marble })
	end
	ball(m, 0.35, at(-1.5, 3.4, -0.55), C.ink)
	box(m, Vector3.new(0.1, 0.1, 2.5), at(-1.6, 3.2, -1.2) * CFrame.Angles(math.rad(-20), 0, 0), C.orange, { CanCollide = false })
	box(m, Vector3.new(1.2, 0.3, 0.8), at(1.4, 4.8, 0), C.orange, { CanCollide = false })
end

builders.golden_stew = function(m)
	pedestal(m, 5, C.gold)
	cylinder(m, 1.8, 4, at(0, 2.3, 0), C.gold, { Material = Enum.Material.Metal })
	cylinder(m, 0.3, 3.5, at(0, 3.25, 0), C.red, { Material = Enum.Material.Neon, CanCollide = false })
	for _, x in { -2.3, 2.3 } do
		box(m, Vector3.new(0.8, 0.3, 0.6), at(x, 2.9, 0), C.gold, { Material = Enum.Material.Metal })
	end
	local top = ball(m, 1, at(0, 3.6, 0), C.gold, { Material = Enum.Material.Neon, CanCollide = false })
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkle.Color = ColorSequence.new(C.gold)
	sparkle.Size = NumberSequence.new(0.6)
	sparkle.Lifetime = NumberRange.new(1, 1.6)
	sparkle.Rate = 8
	sparkle.Speed = NumberRange.new(1, 2)
	sparkle.SpreadAngle = Vector2.new(60, 60)
	sparkle.Parent = top
	light(top, C.gold, 14)
end

builders.jellyfish_lamp = function(m)
	box(m, Vector3.new(0.25, 3.4, 0.25), at(0, 1.7, 0.6), C.steel, { Material = Enum.Material.Metal })
	box(m, Vector3.new(0.25, 0.25, 0.9), at(0, 3.4, 0.25), C.steel, { Material = Enum.Material.Metal })
	local dome = ball(m, 1.6, at(0, 2.8, -0.2), C.pink, { Material = Enum.Material.Neon, Transparency = 0.25, CanCollide = false })
	for k = 0, 3 do
		local a = k / 4 * math.pi * 2
		box(m, Vector3.new(0.12, 1.2, 0.12), at(math.cos(a) * 0.4, 1.7, -0.2 + math.sin(a) * 0.4), C.pink, { Transparency = 0.3, CanCollide = false })
	end
	light(dome, C.pink, 12)
end

builders.scarecrow = function(m)
	box(m, Vector3.new(0.4, 5.5, 0.4), at(0, 2.75, 0), C.woodDark)
	box(m, Vector3.new(3.6, 0.35, 0.35), at(0, 4, 0), C.woodDark)
	box(m, Vector3.new(1.8, 2, 0.8), at(0, 3.6, 0), C.red)
	ball(m, 1.4, at(0, 5.3, 0), Color3.fromRGB(230, 200, 140))
	cylinder(m, 0.2, 2.6, at(0, 5.95, 0), Color3.fromRGB(220, 180, 70))
	cylinder(m, 0.7, 1.2, at(0, 6.3, 0), Color3.fromRGB(220, 180, 70))
	for _, x in { -1.6, 1.6 } do
		box(m, Vector3.new(0.5, 0.5, 0.5), at(x, 3.8, 0), Color3.fromRGB(220, 180, 70), { CanCollide = false })
	end
end

-- ---------------------------------------------------------------- 진짜 모델로 바꾼 것 (위 블록 모양은 모델이 없을 때만)
local function glow(parent: BasePart, color: Color3, range: number, sparkles: boolean)
	light(parent, color, range)
	if sparkles then
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkle.Color = ColorSequence.new(color)
		sparkle.Size = NumberSequence.new(0.5)
		sparkle.Lifetime = NumberRange.new(1, 1.6)
		sparkle.Rate = 6
		sparkle.Speed = NumberRange.new(1, 2)
		sparkle.SpreadAngle = Vector2.new(70, 70)
		sparkle.Parent = parent
	end
end

-- 동상: 돌 받침대 위에 재료 모델 (전설이라 반짝이)
-- yaw: 모델이 옆모습으로 만들어진 것(새우)은 돌려서 앞(-Z)에서 옆모습이 보이게
local function statue(id: string, pedestalSize: number, height: number, yaw: number?)
	local old = builders[id]
	withAsset(id, function(m)
		pedestal(m, pedestalSize)
		if not figure(m, id, height, pedestalSize - 0.8, at(0, 1.4, 0) * CFrame.Angles(0, math.rad(yaw or 0), 0)) then
			return false
		end
		local anchor = box(m, Vector3.new(0.2, 0.2, 0.2), at(0, 1.4 + height * 0.6, 0), C.gold, { Transparency = 1, CanCollide = false, CanQuery = false })
		glow(anchor, Color3.fromRGB(255, 220, 140), 10, true)
		return true
	end, old)
end
statue("octopus_statue", 5, 3.6)
statue("shrimp_statue", 5, 3.8, 90)
statue("cow_statue", 5.6, 3.8)

withAsset("golden_stew", function(m)
	pedestal(m, 5.6, C.gold)
	if not figure(m, "golden_stew", 5, 5, at(0, 1.4, 0), Color3.fromRGB(244, 168, 20)) then
		return false
	end
	local anchor = box(m, Vector3.new(0.2, 0.2, 0.2), at(0, 4, 0), C.gold, { Transparency = 1, CanCollide = false, CanQuery = false })
	glow(anchor, C.gold, 14, true)
	return true
end, builders.golden_stew)

-- 기둥에 매단 것 (등불·해파리 등불): 나무/쇠 기둥 + 위 팔 + 매달린 모델
withAsset("lantern", function(m)
	box(m, Vector3.new(0.3, 5, 0.3), at(0, 2.5, 0.6), C.woodDark)
	box(m, Vector3.new(0.25, 0.25, 1.2), at(0, 4.9, 0.1), C.woodDark)
	box(m, Vector3.new(0.06, 0.5, 0.06), at(0, 4.55, -0.35), C.ink, { CanCollide = false })
	if not figure(m, "lantern", 1.9, 1.7, at(0, 2.4, -0.35)) then
		return false
	end
	local anchor = box(m, Vector3.new(0.2, 0.2, 0.2), at(0, 3.3, -0.35), C.red, { Transparency = 1, CanCollide = false, CanQuery = false })
	glow(anchor, Color3.fromRGB(255, 120, 80), 12, false)
	return true
end, builders.lantern)

withAsset("jellyfish_lamp", function(m)
	-- 기둥은 옆에 두고 팔 끝에 해파리를 매단다 (뒤에 두면 해파리 사이로 비쳐 보인다)
	box(m, Vector3.new(0.5, 0.25, 0.5), at(0.75, 0.12, 0), C.ink, { Material = Enum.Material.Metal })
	box(m, Vector3.new(0.22, 5.4, 0.22), at(0.75, 2.7, 0), C.ink, { Material = Enum.Material.Metal })
	box(m, Vector3.new(1.0, 0.22, 0.22), at(0.3, 5.3, 0), C.ink, { Material = Enum.Material.Metal })
	box(m, Vector3.new(0.05, 0.7, 0.05), at(-0.1, 4.9, 0), C.ink, { CanCollide = false })
	if not figure(m, "jellyfish_lamp", 2.4, 1.5, at(-0.1, 2.65, 0)) then
		return false
	end
	local anchor = box(m, Vector3.new(0.2, 0.2, 0.2), at(-0.1, 3.6, 0), C.pink, { Transparency = 1, CanCollide = false, CanQuery = false })
	glow(anchor, C.pink, 12, false)
	return true
end, builders.jellyfish_lamp)

-- 깃발: 기둥 옆에 축제 깃발을 매단다 (광장 아치 깃발과 같은 모델)
withAsset("banner", function(m)
	box(m, Vector3.new(0.6, 0.3, 0.6), at(0.75, 0.15, 0), C.ink)
	box(m, Vector3.new(0.22, 6.6, 0.22), at(0.75, 3.3, 0), C.woodDark)
	ball(m, 0.4, at(0.75, 6.7, 0), C.gold)
	return figure(m, "banner", 3.2, 1.6, at(-0.15, 4.3, 0))
end, builders.banner)

-- ---------------------------------------------------------------- 한옥 꾸러미 (모델이 없을 때 블록 모양)
local tile = Color3.fromRGB(70, 74, 82)
local plaster = Color3.fromRGB(238, 232, 218)
builders.hanok_wall = function(m)
	box(m, Vector3.new(3.9, 1.6, 0.8), at(0, 0.8, 0), C.stone, { Material = Enum.Material.Cobblestone })
	box(m, Vector3.new(3.9, 0.7, 0.7), at(0, 1.95, 0), plaster, { Material = Enum.Material.Plaster })
	box(m, Vector3.new(4.2, 0.3, 1.4), at(0, 2.45, 0), tile, { Material = Enum.Material.Slate })
end
builders.jangdokdae = function(m)
	box(m, Vector3.new(3.8, 0.5, 3.8), at(0, 0.25, 0), C.stone, { Material = Enum.Material.Cobblestone })
	for _, j in { { -0.9, -0.9, 1.5 }, { 0.9, -0.9, 1.2 }, { -0.9, 0.9, 1.2 }, { 0.9, 0.9, 1.0 } } do
		ball(m, j[3], at(j[1], 0.5 + j[3] * 0.45, j[2]), Color3.fromRGB(92, 52, 30))
	end
end
builders.seokdeung = function(m)
	box(m, Vector3.new(1.2, 0.3, 1.2), at(0, 0.15, 0), C.stoneDark)
	box(m, Vector3.new(0.5, 1.4, 0.5), at(0, 1, 0), C.stone)
	box(m, Vector3.new(1, 0.8, 1), at(0, 2.1, 0), C.stone)
	box(m, Vector3.new(1.4, 0.3, 1.4), at(0, 2.65, 0), C.stoneDark)
	box(m, Vector3.new(0.6, 0.5, 0.6), at(0, 2.1, 0), C.lamp, { Material = Enum.Material.Neon })
end
builders.cheongsa_lantern = function(m)
	box(m, Vector3.new(0.25, 5, 0.25), at(-0.5, 2.5, 0), C.woodDark)
	box(m, Vector3.new(1.2, 0.2, 0.2), at(0, 4.9, 0), C.woodDark)
	box(m, Vector3.new(0.8, 0.6, 0.8), at(0.4, 4.2, 0), Color3.fromRGB(40, 70, 160))
	box(m, Vector3.new(0.8, 0.6, 0.8), at(0.4, 3.6, 0), Color3.fromRGB(200, 40, 50))
end
builders.hanok_gate = function(m)
	for _, x in { -2.5, 2.5 } do
		box(m, Vector3.new(0.5, 4.6, 0.5), at(x, 2.3, 0), C.woodDark)
	end
	box(m, Vector3.new(4.5, 3.8, 0.25), at(0, 1.9, 0), C.wood, { Material = Enum.Material.Wood })
	box(m, Vector3.new(6.2, 0.4, 1.8), at(0, 4.9, 0), tile, { Material = Enum.Material.Slate })
end
builders.jeongja = function(m)
	box(m, Vector3.new(7.6, 0.8, 7.6), at(0, 0.4, 0), C.wood, { Material = Enum.Material.WoodPlanks })
	for _, x in { -3.4, 3.4 } do
		for _, z in { -3.4, 3.4 } do
			box(m, Vector3.new(0.5, 4.6, 0.5), at(x, 3.1, z), C.woodDark)
		end
	end
	box(m, Vector3.new(8.6, 0.5, 8.6), at(0, 5.6, 0), tile, { Material = Enum.Material.Slate })
	box(m, Vector3.new(5, 0.8, 5), at(0, 6.2, 0), tile, { Material = Enum.Material.Slate })
end

-- 모델 하나만 세우면 되는 것: { 높이 상한, 가로·세로 상한 }
local SIMPLE = {
	bush = { 3, 3.8 },
	rock = { 2.2, 3.8 },
	flower_bed = { 2.8, 3.8 },
	tree = { 9, 5.8 },
	pond = { 1.2, 5.8 },
	table = { 3.2, 3.8 },
	parasol = { 7, 3.8 },
	fence = { 3, 3.9 },
	stone_wall = { 1.8, 3.9 },
	path_tile = { 0.4, 3.9 },
	scarecrow = { 6.5, 3.9 },
	hanok_wall = { 2.8, 3.9 },
	jangdokdae = { 2.6, 3.8 },
	seokdeung = { 3.2, 1.9 },
	hanok_gate = { 5.5, 5.9 },
	jeongja = { 8, 7.8 },
}
for id, fit in SIMPLE do
	withAsset(id, function(m)
		return figure(m, id, fit[1], fit[2], at(0, 0, 0))
	end, builders[id])
end

-- 앉을 수 있는 것: 모델 위에 투명한 좌석
local function invisibleSeat(m: Model, size: Vector3, cf: CFrame)
	add(m, { Class = "Seat", Size = size, At = cf, Transparency = 1, Color = C.wood })
end
withAsset("chair", function(m)
	if not figure(m, "chair", 3.2, 1.9, at(0, 0, 0)) then
		return false
	end
	invisibleSeat(m, Vector3.new(1.6, 0.3, 1.6), at(0, 1.5, 0))
	return true
end, builders.chair)
withAsset("pyeongsang", function(m)
	if not figure(m, "pyeongsang", 2.4, 7.8, at(0, 0, 0)) then
		return false
	end
	invisibleSeat(m, Vector3.new(7.2, 0.3, 5.2), at(0, 1.5, 0))
	return true
end, builders.pyeongsang)

-- 가로등: 위에 불빛
withAsset("street_lamp", function(m)
	if not figure(m, "street_lamp", 7, 1.9, at(0, 0, 0)) then
		return false
	end
	local anchor = box(m, Vector3.new(0.2, 0.2, 0.2), at(0, 6.2, 0), C.lamp, { Transparency = 1, CanCollide = false, CanQuery = false })
	glow(anchor, C.lamp, 16, false)
	return true
end, builders.street_lamp)

-- 청사초롱: AI 모델은 초롱만 있어서, 나무 기둥과 팔은 블록으로 세우고 팔 끝에 초롱을 매단다
withAsset("cheongsa_lantern", function(m)
	if not figure(m, "cheongsa_lantern", 2.2, 1.3, at(0.25, 3.05, 0)) then
		return false
	end
	box(m, Vector3.new(0.3, 5.5, 0.3), at(-0.7, 2.75, 0), C.woodDark, { Material = Enum.Material.Wood })
	box(m, Vector3.new(1.4, 0.22, 0.22), at(-0.1, 5.35, 0), C.woodDark, { Material = Enum.Material.Wood })
	box(m, Vector3.new(0.06, 0.2, 0.06), at(0.25, 5.2, 0), C.ink)
	box(m, Vector3.new(0.8, 0.2, 0.8), at(-0.7, 0.1, 0), C.stoneDark)
	local anchor = box(m, Vector3.new(0.2, 0.2, 0.2), at(0.25, 4, 0), C.lamp, { Transparency = 1, CanCollide = false, CanQuery = false })
	glow(anchor, Color3.fromRGB(255, 200, 150), 12, false)
	return true
end, builders.cheongsa_lantern)

-- 분수: 가운데에서 물이 솟는다
withAsset("fountain", function(m)
	if not figure(m, "fountain", 5, 7.8, at(0, 0, 0)) then
		return false
	end
	local _, size = m:GetBoundingBox()
	local spout = box(m, Vector3.new(0.2, 0.2, 0.2), at(0, size.Y, 0), C.water, { Transparency = 1, CanCollide = false, CanQuery = false })
	local water = Instance.new("ParticleEmitter")
	water.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	water.Color = ColorSequence.new(Color3.fromRGB(170, 220, 255))
	water.Size = NumberSequence.new(0.4)
	water.Lifetime = NumberRange.new(0.8, 1.1)
	water.Rate = 30
	water.Speed = NumberRange.new(6, 8)
	water.SpreadAngle = Vector2.new(18, 18)
	water.Acceleration = Vector3.new(0, -20, 0)
	water.EmissionDirection = Enum.NormalId.Top
	water.Parent = spout
	return true
end, builders.fountain)

-- 서버 전용: 꾸미기 모델 하나만 세운다 (시골 장터 나무·바다 바위처럼 다른 곳 장식에 쓴다). 모델이 없으면 nil이라 부른 쪽이 블록으로 대신한다.
-- cf: 바닥 가운데, height: 높이, maxW: 가로·세로 상한
function DecorModels.propAt(parent: Instance, id: string, cf: CFrame, height: number, maxW: number): Model?
	DecorModels.prepareAssets()
	local m = Instance.new("Model")
	m.Name = id
	if not figure(m, id, height, maxW, cf) then
		m:Destroy()
		return nil
	end
	m.Parent = parent
	return m
end

function DecorModels.build(id: string): Model?
	local builder = builders[id]
	if not builder then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = id
	builder(model)
	model.WorldPivot = CFrame.new()
	return model
end

return DecorModels
