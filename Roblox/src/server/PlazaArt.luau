-- 광장 꾸미기. 모두가 처음 들어오는 가운데 광장을 동네 쉼터처럼 꾸민다 (꾸미기 아이템 모델을 크게 써서).
--  · 광장과 부지 사이 회색 바닥을 잔디로 덮는다
--  · 광장 테두리 돌과 안쪽 둥근 무늬
--  · 길 입구마다 가로등 둘, 길과 문 사이 네 곳에 쉼터 (분수 · 당산나무와 평상 · 평상과 파라솔 · 꽃밭과 의자)
--  · 가운데 시작 자리 옆 길 안내 표지판 (바다 길 · 시골 장터 · 내 가게)
-- 비워 둘 곳: 가운데 시작 자리(8×8), 광장 황금 낙곱새가 떨어지는 반지름 14 둘레(높이 6), 각 부지 길(0·60·…·300도)과 바다·장터 문(동·서, x=±31).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DecorModels = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DecorModels"))

local PlazaArt = {}

local PLAZA_RADIUS = 35
local GROUND_RADIUS = 310 -- 모든 부지(중심 반지름 190, 가로 148 · 뒤로 90)를 덮는 잔디
local PATH_COUNT = 6

local C = {
	grass = Color3.fromRGB(122, 178, 92),
	path = Color3.fromRGB(226, 205, 160),
	rim = Color3.fromRGB(150, 140, 126),
	ring = Color3.fromRGB(196, 170, 128),
	woodDark = Color3.fromRGB(112, 70, 40),
	cream = Color3.fromRGB(253, 246, 232),
	ink = Color3.fromRGB(58, 36, 24),
	sea = Color3.fromRGB(70, 150, 220),
	farm = Color3.fromRGB(110, 160, 70),
	home = Color3.fromRGB(214, 64, 36),
}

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

-- 바닥에 눕힌 원판 (윗면 높이 top)
local function disc(parent: Instance, name: string, diameter: number, top: number, thick: number, color: Color3, material: Enum.Material)
	part({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(thick, diameter, diameter),
		CFrame = CFrame.new(0, top - thick / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = material,
	}).Parent = parent
end

-- 광장 가운데에서 각도(도, +Z에서 +X 쪽으로)와 거리로 자리를 잡는다. 앞(-Z)이 광장 가운데를 본다.
local function spot(angleDeg: number, radius: number, y: number?): CFrame
	local a = math.rad(angleDeg)
	local pos = Vector3.new(math.sin(a) * radius, y or 0.55, math.cos(a) * radius)
	return CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0))
end

local function place(parent: Instance, id: string, cf: CFrame, scale: number)
	local m = DecorModels.build(id)
	if not m then
		return
	end
	m.Name = "Plaza_" .. id
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	m:ScaleTo(scale)
	m:PivotTo(cf)
	m.Parent = parent
end

-- 표지판 판자 하나. 앞면(-Z)과 뒷면에서 화살표 방향이 다르게 보이므로 글씨를 따로 쓴다.
local function arrowBoard(parent: Instance, cf: CFrame, color: Color3, front: string, frontEn: string, back: string, backEn: string)
	local plank = part({ Name = "SignArrow", Size = Vector3.new(7, 1.5, 0.35), CFrame = cf, Color = color })
	plank.Parent = parent
	for _, side in { { Enum.NormalId.Front, front, frontEn }, { Enum.NormalId.Back, back, backEn } } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = side[1]
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0
		gui.Parent = plank
		local t = Instance.new("TextLabel")
		t.Size = UDim2.new(1, -10, 1, -10)
		t.Position = UDim2.fromOffset(5, 5)
		t.BackgroundColor3 = C.cream
		t.TextColor3 = C.ink
		t.Font = Enum.Font.GothamBold
		t.TextScaled = true
		t.Text = side[2]
		t:SetAttribute("TextEn", side[3])
		t.Parent = gui
		Instance.new("UICorner", t).CornerRadius = UDim.new(0.25, 0)
		local pad = Instance.new("UIPadding", t)
		pad.PaddingTop = UDim.new(0.12, 0)
		pad.PaddingBottom = UDim.new(0.12, 0)
	end
end

local function buildSignpost(parent: Instance)
	-- 시작 자리 북쪽(-Z) 바로 앞. 판자는 X축으로 길어서 남북 양쪽에서 읽힌다.
	-- 남쪽(시작 자리)에서 보면 판자 뒷면(+Z)이 보이고 오른쪽이 동쪽(+X).
	local base = CFrame.new(0, 0.55, -7.5)
	part({ Name = "SignPost", Size = Vector3.new(0.6, 8, 0.6), CFrame = base * CFrame.new(0, 4, 0), Color = C.woodDark, Material = Enum.Material.Wood }).Parent = parent
	arrowBoard(parent, base * CFrame.new(2.6, 7, 0), C.sea, "◀ 바다 길", "◀ Sea Road", "바다 길 ▶", "Sea Road ▶")
	arrowBoard(parent, base * CFrame.new(-2.6, 5.4, 0), C.farm, "시골 장터 ▶", "Countryside ▶", "◀ 시골 장터", "◀ Countryside")
	arrowBoard(parent, base * CFrame.new(0, 3.6, 0.35), C.home, "내 가게: 이름 간판 길로", "My shop: follow your sign", "내 가게: 이름 간판 길로", "My shop: follow your sign")
end

function PlazaArt.build(parent: Instance)
	DecorModels.prepareAssets()
	local folder = Instance.new("Folder")
	folder.Name = "PlazaArt"
	folder.Parent = parent

	-- 장소 파일에 원래 있던 기본 시작 발판(회색, 무늬 있음)은 숨긴다. 시작 자리는 광장 가운데 나무 발판(LobbySpawn)이 맡는다.
	local default = workspace:FindFirstChild("SpawnLocation")
	if default and default:IsA("SpawnLocation") then
		default.Enabled = false
		default.Transparency = 1
		default.CanCollide = false
		for _, d in default:GetChildren() do
			if d:IsA("Decal") then
				d:Destroy()
			end
		end
	end

	-- 바닥: 잔디 → 테두리 돌 → (원래 광장 바닥 지름 70, 윗면 0.55) → 안쪽 둥근 무늬
	disc(folder, "Lawn", GROUND_RADIUS * 2, 0.2, 1, C.grass, Enum.Material.Grass)
	disc(folder, "PlazaRim", PLAZA_RADIUS * 2 + 3, 0.5, 0.6, C.rim, Enum.Material.Slate)
	disc(folder, "InnerRing", 40, 0.6, 0.2, C.ring, Enum.Material.Pavement)
	disc(folder, "InnerFloor", 37, 0.62, 0.2, C.path, Enum.Material.Pavement)

	-- 길 입구 양옆 가로등 (길 너비 8)
	for i = 0, PATH_COUNT - 1 do
		local a = i * 360 / PATH_COUNT
		for _, side in { -1, 1 } do
			local offset = math.deg(math.atan2(6.5, PLAZA_RADIUS + 1)) * side
			place(folder, "street_lamp", spot(a + offset, PLAZA_RADIUS + 1, 0.2), 1.3)
		end
	end

	-- 길과 문 사이 네 곳 쉼터 (30·150·210·330도). 앞(-Z)이 광장 가운데를 본다.
	place(folder, "fountain", spot(30, 25), 1.5)
	place(folder, "tree", spot(330, 29), 1.5) -- 당산나무
	place(folder, "pyeongsang", spot(330, 21), 1)
	place(folder, "pyeongsang", spot(150, 24), 1)
	place(folder, "parasol", spot(150, 24) * CFrame.new(0, 0, 4.2), 1.2)
	place(folder, "flower_bed", spot(210, 27), 1.3)
	place(folder, "flower_bed", spot(203, 22), 1)
	place(folder, "flower_bed", spot(217, 22), 1)
	place(folder, "chair", spot(198, 26.5), 1.2)
	place(folder, "chair", spot(222, 26.5), 1.2)

	-- 시작 자리 네 귀퉁이 꽃밭 (황금 낙곱새 둘레보다 안쪽, 낮게)
	for _, a in { 45, 135, 225, 315 } do
		place(folder, "flower_bed", spot(a, 7.5) * CFrame.Angles(0, math.rad(45), 0), 0.8)
	end

	buildSignpost(folder)
end

return PlazaArt
