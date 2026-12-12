-- 내 가게(본점). "자동 국자"는 따로 건물을 세우지 않고, 냄비가 있는 평상 주변이 국자 개수 단계마다 커진다.
--  1단계: 국자가 냄비를 젓는다
--  2단계: 빨강·크림 줄무늬 포장마차 천막
--  3단계: 카운터 · 손님 의자 · 빨간 등불
--  4단계: 뒷벽·옆벽이 생겨 작은 가게가 된다
--  5단계: 지붕 위 "낙곱새" 네온 간판과 줄 전구
-- 모든 좌표는 평상 기준(bench CFrame). -Z가 손님(광장) 쪽, +Z가 가게 안쪽.
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local ServerStorage = game:GetService("ServerStorage")

local LADLE_LENGTH = 6.2 -- 국자 전체 길이 (손잡이 끝 ~ 국자 머리)

local HomeShop = {}

local C = {
	red = Color3.fromRGB(214, 64, 36),
	cream = Color3.fromRGB(253, 246, 232),
	wood = Color3.fromRGB(150, 98, 58),
	woodDark = Color3.fromRGB(112, 70, 40),
	wall = Color3.fromRGB(236, 214, 178),
	steel = Color3.fromRGB(190, 190, 196),
	lamp = Color3.fromRGB(255, 96, 60),
	bulb = Color3.fromRGB(255, 226, 150),
}

local function part(parent: Instance, props): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

local function ladle(folder: Model, pot: BasePart)
	-- 냄비 가장자리에 비스듬히 꽂힌 국자. 클라이언트가 냄비 가운데를 축으로 빙글빙글 돌린다.
	-- 직접 만든 냄비 모델(PotVisual)이 있으면 그 모델의 윗면을 기준으로 한다 (클릭용 원통은 더 높고 투명하다).
	local top = pot.Position + Vector3.new(0, pot.Size.X / 2, 0)
	local visual = pot.Parent and pot.Parent:FindFirstChild("PotVisual")
	if visual and visual:IsA("Model") then
		local box, size = visual:GetBoundingBox()
		top = box.Position + Vector3.new(0, size.Y / 2 - 0.6, 0) -- 국물 높이쯤
	end
	local spin = Instance.new("Model")
	spin.Name = "StirLadle"
	local at = CFrame.new(top + Vector3.new(1.4, 2.53, 0)) * CFrame.Angles(0, 0, math.rad(25))

	-- ServerStorage.LadleModel(메시 국자)이 있으면 그걸 쓴다. 약속: 손잡이가 +Y(위), 국자 머리가 아래, 머리 오목한 쪽이 +X.
	local template = ServerStorage:FindFirstChild("LadleModel")
	if template and template:IsA("Model") then
		local copy = template:Clone()
		local _, size = copy:GetBoundingBox()
		copy:ScaleTo(copy:GetScale() * LADLE_LENGTH / math.max(size.Y, 0.1))
		local box = copy:GetBoundingBox()
		copy:PivotTo(at * box:ToObjectSpace(copy:GetPivot())) -- 상자 가운데를 국자 자리(at)에 맞춘다
		local first: BasePart? = nil
		for _, d in copy:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.Parent = spin
				first = first or d
			end
		end
		copy:Destroy()
		if first then
			spin.PrimaryPart = first
			spin:SetAttribute("Center", top)
			spin.Parent = folder
			CollectionService:AddTag(spin, "StirLadle")
			return
		end
	end
	local function piece(name, size, cf, color, material, shape)
		return part(spin, {
			Name = name, Size = size, CFrame = cf, Color = color, Material = material, Shape = shape,
			CanCollide = false, CanQuery = false, CanTouch = false,
		})
	end
	local ball = Enum.PartType.Ball
	local cylinder = Enum.PartType.Cylinder
	local vertical = CFrame.Angles(0, 0, math.pi / 2)
	local handle = piece("Handle", Vector3.new(4.85, 0.22, 0.22), at * vertical, C.steel, Enum.Material.Metal, cylinder)
	piece("WoodGrip", Vector3.new(1.76, 0.40, 0.38), at * CFrame.new(0, 2.02, 0) * vertical, C.woodDark, Enum.Material.Wood, cylinder)
	piece("Ferrule", Vector3.new(0.24, 0.41, 0.39), at * CFrame.new(0, 1.22, 0) * vertical, C.steel, Enum.Material.Metal, cylinder)
	local scoop = CFrame.new(at:PointToWorldSpace(Vector3.new(0, -2.56, 0))) * CFrame.Angles(math.rad(11), 0, math.rad(13))
	piece("Bowl", Vector3.new(1.69, 0.51, 1.47), scoop, Color3.fromRGB(136, 151, 160), Enum.Material.Metal, ball)
	piece("BowlInterior", Vector3.new(1.38, 0.13, 1.20), scoop * CFrame.new(0, 0.17, 0), Color3.fromRGB(105, 119, 131), Enum.Material.Metal, ball)
	for i = 0, 11 do
		local a = i * math.pi / 6
		local b = a + math.pi / 6
		local p = scoop:PointToWorldSpace(Vector3.new(0.77 * math.cos(a), 0.22, 0.66 * math.sin(a)))
		local q = scoop:PointToWorldSpace(Vector3.new(0.77 * math.cos(b), 0.22, 0.66 * math.sin(b)))
		piece("RolledRim", Vector3.new(0.11, 0.11, (q - p).Magnitude + 0.09), CFrame.lookAt((p + q) / 2, q), C.steel, Enum.Material.Metal, ball)
	end
	spin.PrimaryPart = handle
	spin:SetAttribute("Center", top)
	spin.Parent = folder
	CollectionService:AddTag(spin, "StirLadle")
end

local function canopy(folder: Model, bench: CFrame)
	for _, corner in { Vector3.new(-9.5, 0, -7.5), Vector3.new(9.5, 0, -7.5), Vector3.new(-9.5, 0, 7.5), Vector3.new(9.5, 0, 7.5) } do
		part(folder, { Name = "Pole", Size = Vector3.new(0.5, 11, 0.5), CFrame = bench * CFrame.new(corner + Vector3.new(0, 4.8, 0)), Color = C.steel, Material = Enum.Material.Metal })
	end
	-- 줄무늬 천막: 앞쪽으로 살짝 기울게
	local stripes = 8
	for s = 1, stripes do
		local x = -10.5 + (s - 0.5) * (21 / stripes)
		part(folder, {
			Name = "Awning",
			Size = Vector3.new(21 / stripes, 0.3, 18),
			CFrame = bench * CFrame.new(x, 10.6, 0) * CFrame.Angles(math.rad(-6), 0, 0),
			Color = if s % 2 == 0 then C.cream else C.red,
			Material = Enum.Material.Fabric,
		})
	end
	-- 앞쪽 처마 끝 장식
	for s = 1, 14 do
		part(folder, {
			Name = "Fringe",
			Size = Vector3.new(1.3, 0.9, 0.2),
			CFrame = bench * CFrame.new(-9.75 + (s - 0.5) * 1.5, 9.6, -9),
			Color = if s % 2 == 0 then C.cream else C.red,
			Material = Enum.Material.Fabric,
			CanCollide = false,
		})
	end
end

local function counterAndSeats(folder: Model, bench: CFrame)
	-- 손님 쪽(-Z) 긴 카운터와 의자 4개
	part(folder, { Name = "Counter", Size = Vector3.new(18, 3.4, 1.6), CFrame = bench * CFrame.new(0, 0.9, -8.6), Color = C.wood, Material = Enum.Material.WoodPlanks })
	part(folder, { Name = "CounterTop", Size = Vector3.new(19, 0.4, 2.4), CFrame = bench * CFrame.new(0, 2.8, -8.6), Color = C.woodDark, Material = Enum.Material.Wood })
	for s = 1, 4 do
		local x = -6.75 + (s - 1) * 4.5
		part(folder, { Name = "StoolLeg", Size = Vector3.new(0.4, 2.6, 0.4), CFrame = bench * CFrame.new(x, -0.2, -11.2), Color = C.steel, Material = Enum.Material.Metal })
		part(folder, { Name = "Stool", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 2.2, 2.2), CFrame = bench * CFrame.new(x, 1.2, -11.2) * CFrame.Angles(0, 0, math.rad(90)), Color = C.red })
	end
	-- 빨간 등불 두 개
	for _, x in { -7, 7 } do
		local lamp = part(folder, {
			Name = "Lantern",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(2.2, 2.2, 2.2),
			CFrame = bench * CFrame.new(x, 8.2, -8.4),
			Color = C.lamp,
			Material = Enum.Material.Neon,
			CanCollide = false,
		})
		local light = Instance.new("PointLight")
		light.Color = C.lamp
		light.Range = 14
		light.Brightness = 1.2
		light.Parent = lamp
		part(folder, { Name = "Cord", Size = Vector3.new(0.1, 1.4, 0.1), CFrame = bench * CFrame.new(x, 9.9, -8.4), Color = C.woodDark, CanCollide = false })
	end
end

local function walls(folder: Model, bench: CFrame)
	part(folder, { Name = "BackWall", Size = Vector3.new(21, 10, 0.8), CFrame = bench * CFrame.new(0, 4.3, 8.6), Color = C.wall, Material = Enum.Material.Plaster })
	for _, x in { -10.4, 10.4 } do
		part(folder, { Name = "SideWall", Size = Vector3.new(0.8, 10, 9), CFrame = bench * CFrame.new(x, 4.3, 4.5), Color = C.wall, Material = Enum.Material.Plaster })
	end
	-- 뒷벽 선반과 그릇
	part(folder, { Name = "Shelf", Size = Vector3.new(16, 0.4, 1.4), CFrame = bench * CFrame.new(0, 5.2, 7.7), Color = C.woodDark, Material = Enum.Material.Wood })
	-- 그릇: 굽 + 몸통 + 짙은 속(오목해 보이게)을 두 개씩 포개 놓는다
	local up = CFrame.Angles(0, 0, math.rad(90)) -- 원통을 세운다
	for s = 1, 6 do
		local color = if s % 2 == 0 then C.cream else C.steel
		local inside = if s % 2 == 0 then Color3.fromRGB(214, 196, 168) else Color3.fromRGB(150, 156, 164)
		local x = -6.25 + (s - 1) * 2.5
		for k = 0, 1 do
			local y = 5.4 + k * 0.42
			part(folder, { Name = "BowlFoot", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.14, 0.9, 0.9), CFrame = bench * CFrame.new(x, y + 0.07, 7.7) * up, Color = color })
			part(folder, { Name = "Bowl", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 1.6, 1.6), CFrame = bench * CFrame.new(x, y + 0.34, 7.7) * up, Color = color })
			part(folder, { Name = "BowlRimTop", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.06, 1.72, 1.72), CFrame = bench * CFrame.new(x, y + 0.55, 7.7) * up, Color = color })
		end
		part(folder, { Name = "BowlInside", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.04, 1.36, 1.36), CFrame = bench * CFrame.new(x, 5.4 + 0.42 + 0.58, 7.7) * up, Color = inside })
	end
	-- 바닥 마루를 넓힌다
	part(folder, { Name = "Deck", Size = Vector3.new(24, 0.6, 22), CFrame = bench * CFrame.new(0, -1.2, -1), Color = C.wood, Material = Enum.Material.WoodPlanks })
end

local function neon(folder: Model, bench: CFrame)
	local board = part(folder, { Name = "SignBoard", Size = Vector3.new(14, 4, 0.6), CFrame = bench * CFrame.new(0, 14, -7), Color = C.woodDark })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 0
	gui.Brightness = 2
	gui.PixelsPerStud = 40
	gui.Parent = board
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Text = "낙곱새"
	text.TextScaled = true
	text.Font = Enum.Font.FredokaOne
	text.TextColor3 = Color3.fromRGB(255, 120, 90)
	text.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 220, 200)
	stroke.Thickness = 3
	stroke.Parent = text
	-- 판이 손님 쪽(-Z)을 보게: Front 면이 -Z라 그대로 둔다
	part(folder, { Name = "SignPost", Size = Vector3.new(0.4, 3, 0.4), CFrame = bench * CFrame.new(-5, 11.5, -7), Color = C.steel })
	part(folder, { Name = "SignPost", Size = Vector3.new(0.4, 3, 0.4), CFrame = bench * CFrame.new(5, 11.5, -7), Color = C.steel })
	-- 처마 아래 줄 전구
	for s = 1, 9 do
		local bulb = part(folder, {
			Name = "Bulb",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.7, 0.7, 0.7),
			CFrame = bench * CFrame.new(-9 + (s - 1) * 2.25, 9 - math.sin((s - 1) / 8 * math.pi) * 0.6, -9.3),
			Color = C.bulb,
			Material = Enum.Material.Neon,
			CanCollide = false,
		})
		bulb:SetAttribute("Blink", s)
	end
	CollectionService:AddTag(folder, "ChaseBulbs")
end

-- 단계에 맞게 가게를 다시 짓는다. 새로 생긴 단계는 위에서 톡 떨어지며 나타난다.
function HomeShop.build(plot, stage: number, animate: boolean)
	local folder = plot.model:FindFirstChild("HomeShop")
	if folder then
		folder:Destroy()
	end
	if stage <= 0 then
		return
	end
	folder = Instance.new("Model")
	folder.Name = "HomeShop"
	local bench = (plot.model:FindFirstChild("Pyeongsang") :: BasePart).CFrame
	local layers = {}
	local function layer(level: number, fn)
		if stage < level then
			return
		end
		local m = Instance.new("Model")
		m.Name = "Stage" .. level
		m.Parent = folder
		fn(m)
		layers[level] = m
	end
	layer(1, function(m)
		ladle(m, plot.pot)
	end)
	layer(2, function(m)
		canopy(m, bench)
	end)
	layer(3, function(m)
		counterAndSeats(m, bench)
	end)
	layer(4, function(m)
		walls(m, bench)
	end)
	layer(5, function(m)
		neon(m, bench)
	end)
	folder.Parent = plot.model

	if animate and layers[stage] then
		for _, p in layers[stage]:GetDescendants() do
			if p:IsA("BasePart") then
				local goal = p.CFrame
				-- 세상 기준 위에서 떨어진다 (부품 기준 위는 눕혀 만든 원통에선 옆·아래라 땅속에서 올라오게 된다)
				p.CFrame = goal + Vector3.new(0, 12, 0)
				TweenService:Create(p, TweenInfo.new(0.6, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out), { CFrame = goal }):Play()
			end
		end
	end
end

return HomeShop
