-- 부지 겉모습 조각 (블록으로 직접 만든다). 언제 무엇을 놓을지는 Plots가 정하고, 여기는 "모양"만 책임진다.
--  · constructionSite: 아직 안 산 건물 칸에 놓는 공사 터 (울타리 + "공사 예정" 표지판)
--  · rebirth: 환생 횟수에 따라 영원히 남는 가게 꾸밈 (환생해도 안 사라짐)
--      1번  입구 아치와 "환생 N" 현판
--      3번  아치 양옆 깃발
--      5번  아치가 금색으로, 양끝에 등불
--      10번 뒷마당에 금빛 냄비 동상
--
-- 좌표 약속 (모양을 다시 만들 때도 지켜 주세요)
--  · constructionSite(parent, base): base는 칸 한가운데 바닥(부지 잔디 윗면). base의 +Z 쪽이 냄비(손님) 쪽 = 정면.
--    칸 크기는 가로세로 약 18 stud 안. 그 밖으로 나가면 옆 칸 건물과 겹친다.
--  · rebirth(parent, origin, rebirths): origin은 부지 한가운데 바닥, -Z가 광장 쪽(부지 입구).
--    입구 길은 x -4~4, z -58~-44 (꾸미기 아이템을 못 놓는 띠). 아치·깃발은 이 띠 안에 기둥을 세운다.
--    동상 자리는 (12, 0, 40) 둘레 약 10 stud (건물 뒷줄 빈칸, 꾸미기 금지 구역).
--    길 위 높이 9 stud 아래는 비워 둔다 (사람이 지나간다).
--  · 글씨는 한국어로 쓰고 영어는 TextLabel의 TextEn 속성에 붙인다 (Localize.client가 영어 화면에서 바꿔 보여 준다).
--  · 모든 부품은 Anchored, 장식은 CanCollide=false 가 기본 (사람이 걸려 넘어지지 않게). 스크립트는 넣지 않는다.
local ServerStorage = game:GetService("ServerStorage")

local PlotArt = {}

local VEHICLE_HEIGHT = 3.2 -- 공사 차 높이 (사람 키 약 5)
local VEHICLE_YAW = 0 -- 메시 정면을 칸 정면(+Z)에 맞추는 보정

local C = {
	wood = Color3.fromRGB(150, 98, 58),
	woodDark = Color3.fromRGB(112, 70, 40),
	dirt = Color3.fromRGB(140, 104, 70),
	cream = Color3.fromRGB(253, 246, 232),
	ink = Color3.fromRGB(58, 36, 24),
	red = Color3.fromRGB(214, 64, 36),
	gold = Color3.fromRGB(230, 180, 60),
	stone = Color3.fromRGB(170, 162, 150),
}

local function part(parent: Instance, props): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		(p :: any)[k] = v
	end
	p.CanTouch = false
	p.CanQuery = p.CanCollide
	p.Parent = parent
	return p
end

-- 판자에 글씨 붙이기 (face 쪽 면에)
local function write(board: BasePart, face: Enum.NormalId, ko: string, en: string, color: Color3?, textColor: Color3?)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.MaxDistance = 150
	gui.Parent = board
	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(1, -10, 1, -10)
	t.Position = UDim2.fromOffset(5, 5)
	t.BackgroundColor3 = color or C.cream
	t.TextColor3 = textColor or C.ink
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.Text = ko
	t:SetAttribute("TextEn", en)
	t.Parent = gui
	Instance.new("UICorner", t).CornerRadius = UDim.new(0.2, 0)
	local pad = Instance.new("UIPadding", t)
	pad.PaddingTop = UDim.new(0.12, 0)
	pad.PaddingBottom = UDim.new(0.12, 0)
	pad.PaddingLeft = UDim.new(0.06, 0)
	pad.PaddingRight = UDim.new(0.06, 0)
end

-- 기본 블록과 세로 원기둥은 각 모양의 기준 좌표에서 놓는다.
local function block(parent, at, name, size, position, color, collide)
	return part(parent, {
		Name = name, Size = size, CFrame = at * CFrame.new(position),
		Color = color, CanCollide = collide == true,
	})
end

local function disk(parent, at, name, height, diameter, y, color)
	return part(parent, {
		Name = name, Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, diameter, diameter),
		CFrame = at * CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = color,
	})
end

-- 메시 한 조각을 지정한 크기 안에 놓는다. 울타리와 지붕도 각 칸의 배치 폭에 맞춘다.
local function mesh(parent, folder, name, at, bounds, tint)
	local template = folder and folder:FindFirstChild(name)
	if not template or not template:IsA("MeshPart") then
		return nil
	end
	local clone = template:Clone()
	clone.Size = bounds
	clone.CFrame = at
	clone.Anchored = true
	clone.CanCollide = false
	clone.CanQuery = false
	clone.CanTouch = false
	if tint then
		clone.Color = tint
		for _, child in clone:GetChildren() do
			if child:IsA("SurfaceAppearance") then
				child.Color = tint
			end
		end
	end
	clone.Parent = parent
	return clone
end

-- ---------------------------------------------------------------- 공사 터
function PlotArt.constructionSite(parent: Instance, base: CFrame)
	-- 칸마다 자재 위치를 좌우로 바꿔서 줄지어 놓여도 복사한 티가 덜 나게 한다.
	local cell = math.floor(base.Position.X / 24 + 0.5) + math.floor(base.Position.Z / 22 + 0.5)
	local f = if cell % 2 == 0 then 1 else -1
	local models = ServerStorage:FindFirstChild("SiteModels")

	block(parent, base, "Dirt", Vector3.new(16, 0.2, 16), Vector3.new(0, 0.1, 0), C.dirt)
	block(parent, base, "Foundation", Vector3.new(10.8, 0.28, 9.4), Vector3.new(0, 0.34, -0.7), C.stone)
	-- 콘크리트 기초 (밝은 크림색이면 멀리서 빈 얼음판처럼 보여서 회색으로)
	block(parent, base, "FoundationInset", Vector3.new(9.7, 0.08, 8.3), Vector3.new(0, 0.52, -0.7), Color3.fromRGB(150, 146, 140)).Material = Enum.Material.Concrete

	-- 크림색 가로대에 붉은 띠를 둘러 정면 작업 통로를 표시한다.
	local barricade = models and models:FindFirstChild("SiteBarricade")
	if barricade and barricade:IsA("MeshPart") then
		for _, offset in { -5, 0, 5 } do
			mesh(parent, models, "SiteBarricade", base * CFrame.new(offset, 1.05, -7.5), Vector3.new(4.9, 2.1, 0.55))
			for _, side in { -1, 1 } do
				local at = base * CFrame.new(side * 7.5, 1.05, offset) * CFrame.Angles(0, side * math.pi / 2, 0)
				mesh(parent, models, "SiteBarricade", at, Vector3.new(4.9, 2.1, 0.55))
			end
		end
		for _, x in { -5, 5 } do
			mesh(parent, models, "SiteBarricade", base * CFrame.new(x, 1.05, 7.5), Vector3.new(4.9, 2.1, 0.55))
		end
	else
		for _, section in {
			{ 0, -7.5, 15, 0 }, { -7.5, 0, 15, math.pi / 2 }, { 7.5, 0, 15, math.pi / 2 },
			{ -5, 7.5, 5, 0 }, { 5, 7.5, 5, 0 },
		} do
			local rail = base * CFrame.new(section[1], 0, section[2]) * CFrame.Angles(0, section[4], 0)
			block(parent, rail, "LowerRail", Vector3.new(section[3], 0.28, 0.22), Vector3.new(0, 0.8, 0), C.wood)
			block(parent, rail, "UpperRail", Vector3.new(section[3], 0.48, 0.26), Vector3.new(0, 1.65, 0), C.cream)
			for _, offset in (if section[3] > 10 then { -0.28, 0.28 } else { 0 }) do
				block(parent, rail, "RailStripe", Vector3.new(0.58, 0.48, 0.3), Vector3.new(section[3] * offset, 1.65, 0), C.red)
			end
		end
		for _, post in {
			{ -7.5, -7.5 }, { 7.5, -7.5 }, { -7.5, 7.5 }, { 7.5, 7.5 },
			{ -2.5, 7.5 }, { 2.5, 7.5 }, { -7.5, 0 }, { 7.5, 0 }, { 0, -7.5 },
		} do
			block(parent, base, "FencePost", Vector3.new(0.44, 2.12, 0.44), Vector3.new(post[1], 1.06, post[2]), C.woodDark)
		end
	end

	local crane = base * CFrame.new(-f * 3.4, 3.45, -3.6) * CFrame.Angles(0, if f == 1 then 0 else math.pi, 0)
	if not mesh(parent, models, "SiteCrane", crane, Vector3.new(5.7, 5.8, 2.8)) then
		-- 뒤쪽 모서리에 세우다 만 나무 골조: 키가 있어야 멀리서도 "짓는 중"으로 읽힌다.
		local frame = base * CFrame.new(-f * 3.4, 0.56, -3.6)
		for _, dx in { -1.8, 0, 1.8 } do
			block(parent, frame, "FrameStud", Vector3.new(0.4, 5, 0.4), Vector3.new(dx, 2.5, 0), C.wood)
		end
		block(parent, frame, "FramePlate", Vector3.new(4, 0.4, 0.45), Vector3.new(0, 5.2, 0), C.woodDark)
		block(parent, frame, "FrameNoggin", Vector3.new(4, 0.35, 0.4), Vector3.new(0, 2.6, 0), C.woodDark)
	end

	-- 자재 더미: 나무 받침 위에 큰 벽돌 두 층, 옆에 판자 묶음 (작으면 빨간 얼룩처럼 보여서 크게)
	local pile = base * CFrame.new(f * 2.6, 0.56, -1.2)
	if not mesh(parent, models, "BrickPallet", pile * CFrame.new(0, 0.78, 0), Vector3.new(3.8, 1.56, 2.8)) then
		block(parent, pile, "Pallet", Vector3.new(3.8, 0.35, 2.8), Vector3.new(0, 0.18, 0), C.wood)
		for i = 0, 2 do
			block(parent, pile, "Brick", Vector3.new(1.15, 0.6, 2.4), Vector3.new(-1.2 + i * 1.2, 0.65, 0), C.red)
		end
		for i = 0, 1 do
			block(parent, pile, "Brick", Vector3.new(1.15, 0.6, 2.4), Vector3.new(-0.6 + i * 1.2, 1.25, 0), C.red)
		end
	end
	for i = 0, 2 do
		local plank = base * CFrame.new(f * 2.6, 0.72 + i * 0.3, 2.4) * CFrame.Angles(0, math.rad(9 - i * 7), 0)
		block(parent, plank, "Plank", Vector3.new(3.6, 0.3, 1), Vector3.zero, if i == 1 then C.woodDark else C.wood)
	end

	-- 줄마다 굴착기·레미콘을 번갈아 세운다.
	local row = math.floor(base.Position.Z / 22 + 0.5)
	local excavator = row % 2 == 0
	local template = models and models:FindFirstChild(if excavator then "Excavator" else "Mixer")
	local vehicle = base * CFrame.new(-f * 2.7, 0.56, 1.6) * CFrame.Angles(0, f * math.rad(35) + VEHICLE_YAW, 0)
	if template and template:IsA("Model") and template:FindFirstChildWhichIsA("BasePart", true) then
		local truck = template:Clone()
		local _, size = truck:GetBoundingBox()
		local scale = math.min(VEHICLE_HEIGHT / size.Y, 4.7 / size.X, 4.7 / size.Z)
		truck:ScaleTo(truck:GetScale() * scale)
		local box, scaledSize = truck:GetBoundingBox()
		local center = vehicle * CFrame.new(0, scaledSize.Y / 2, 0)
		truck:PivotTo(center * box:ToObjectSpace(truck:GetPivot()))
		for _, child in truck:GetDescendants() do
			if child:IsA("BasePart") then
				child.Anchored = true
				child.CanCollide = false
				child.CanQuery = false
				child.CanTouch = false
			elseif child:IsA("LuaSourceContainer") then
				child:Destroy()
			end
		end
		truck.Parent = parent
	else
		for _, wheel in { -0.76, 0.76 } do
			block(parent, vehicle, "VehicleTrack", Vector3.new(0.48, 0.46, 2.4), Vector3.new(wheel, 0.23, 0), C.ink)
		end
		block(parent, vehicle, "VehicleBody", Vector3.new(1.8, 0.56, 2.55), Vector3.new(0, 0.6, 0), C.gold)
		block(parent, vehicle, "VehicleCab", Vector3.new(1.14, 0.95, 0.8), Vector3.new(-0.27, 1.22, 0.55), C.cream)
		block(parent, vehicle, "VehicleEquipment", if excavator then Vector3.new(0.48, 0.46, 1.6) else Vector3.new(1.24, 1, 1.3), Vector3.new(0.4, 1.18, -0.57), C.red)
	end

	for _, x in { -1.8, 1.8 } do
		local cone = base * CFrame.new(x, 0.2, 7.7)
		if not mesh(parent, models, "TrafficCone", cone * CFrame.new(0, 0.53, 0), Vector3.new(0.95, 1.06, 0.95)) then
			block(parent, cone, "ConeBase", Vector3.new(0.95, 0.16, 0.95), Vector3.new(0, 0.08, 0), C.ink)
			disk(parent, cone, "ConeBottom", 0.34, 0.72, 0.33, C.red)
			disk(parent, cone, "ConeStripe", 0.22, 0.55, 0.61, C.cream)
			disk(parent, cone, "ConeTop", 0.33, 0.38, 0.885, C.red)
		end
	end
	for _, x in { -6.4, -3.6 } do
		block(parent, base, "SignPost", Vector3.new(0.3, 3.1, 0.32), Vector3.new(x, 1.55, 7.1), C.ink)
	end
	local board = block(parent, base, "SignBoard", Vector3.new(4.4, 1.42, 0.3), Vector3.new(-5, 2.98, 7.3), C.woodDark)
	write(board, Enum.NormalId.Back, "공사 예정", "Coming soon")
	block(parent, base, "SignCap", Vector3.new(4.7, 0.22, 0.5), Vector3.new(-5, 3.77, 7.3), C.red)
end

-- ---------------------------------------------------------------- 환생 꾸밈
local ARCH_Z = -54
local ARCH_X = 3.3

local function arch(parent: Instance, origin: CFrame, rebirths: number, golden: boolean)
	local at = origin * CFrame.new(0, 0, ARCH_Z)
	local models = ServerStorage:FindFirstChild("RebirthModels")
	local frame = if golden then C.gold else C.woodDark
	for _, x in { -ARCH_X, ARCH_X } do
		block(parent, at, "ArchPost", Vector3.new(0.96, 11.2, 1.05), Vector3.new(x, 5.6, 0), frame, true)
		block(parent, at, "ArchFoot", Vector3.new(1.36, 0.62, 1.45), Vector3.new(x, 0.31, 0), C.ink, true)
		block(parent, at, "PostInset", Vector3.new(0.32, 7.6, 1.12), Vector3.new(x, 4.7, 0), if golden then C.cream else C.wood)
		for _, y in { 0.92, 9.65, 10.84 } do
			block(parent, at, "PostBand", Vector3.new(1.28, 0.25, 1.34), Vector3.new(x, y, 0), if golden then C.woodDark else C.red)
		end
	end
	block(parent, at, "ArchBeam", Vector3.new(9.8, 0.74, 1.5), Vector3.new(0, 11.56, 0), frame)
	local roofSize = if golden then Vector3.new(10.8, 2.25, 2.8) else Vector3.new(9.8, 1.6, 2.45)
	local roof = at * CFrame.new(0, 11.92 + roofSize.Y / 2, 0)
	if not mesh(parent, models, "ArchCrown", roof, roofSize, if golden then nil else Color3.fromRGB(176, 126, 103)) then
		for i, width in { 10.4, 8.8, 6.8 } do
			block(parent, at, "RoofStep", Vector3.new(width, 0.38, 2.7 - i * 0.4), Vector3.new(0, 11.93 + i * 0.38, 0), if i == 1 then C.red else frame)
		end
		block(parent, at, "Crest", Vector3.new(2.4, 0.64, 1.1), Vector3.new(0, 13.39, 0), if golden then C.cream else C.red)
	end
	if golden then
		block(parent, at, "CrestTop", Vector3.new(1.35, 0.42, 0.84), Vector3.new(0, 13.92, 0), C.gold)
		for _, x in { -4.55, 4.55 } do
			block(parent, at, "RoofFinial", Vector3.new(0.55, 0.74, 0.65), Vector3.new(x, 12.68, 0), C.gold)
		end
	end
	local board = block(parent, at, "ArchBoard", Vector3.new(5.9, 1.72, 0.45), Vector3.new(0, 10.36, 0), frame)
	for _, x in { -2.98, 2.98 } do
		block(parent, at, "SignFrame", Vector3.new(0.24, 1.84, 0.56), Vector3.new(x, 10.36, 0), if golden then C.gold else C.red)
	end
	local ko, en = "환생 " .. rebirths .. "번 가게", "Rebirth " .. rebirths .. " shop"
	write(board, Enum.NormalId.Front, ko, en, C.cream, C.ink)
	write(board, Enum.NormalId.Back, ko, en, C.cream, C.ink)
end

local function flags(parent: Instance, origin: CFrame, golden: boolean)
	local models = ServerStorage:FindFirstChild("RebirthModels")
	local trim = if golden then C.gold else C.cream
	for _, side in { -1, 1 } do
		local pole = origin * CFrame.new(side * ARCH_X, 0, ARCH_Z + 5)
		block(parent, pole, "FlagFoot", Vector3.new(0.96, 0.46, 0.96), Vector3.new(0, 0.23, 0), C.ink, true)
		block(parent, pole, "FlagPole", Vector3.new(0.34, 14.7, 0.34), Vector3.new(0, 7.35, 0), C.woodDark, true)
		block(parent, pole, "FlagFinial", Vector3.new(0.56, 0.52, 0.56), Vector3.new(0, 14.84, 0), trim)
		local banner = pole * CFrame.new(side * 1.5, 0, 0)
		if not mesh(parent, models, "FestivalBanner", banner * CFrame.new(0, 12.61, 0), Vector3.new(3.1, 3.95, 0.64)) then
			block(parent, banner, "FlagCrossbar", Vector3.new(3.22, 0.22, 0.25), Vector3.new(-side * 0.13, 14.44, 0), trim)
			local cloth = block(parent, banner, "FlagCloth", Vector3.new(2.72, 3.55, 0.17), Vector3.new(0, 12.54, 0), C.red)
			write(cloth, Enum.NormalId.Front, "낙곱새", "Stew", C.red, C.cream)
			write(cloth, Enum.NormalId.Back, "낙곱새", "Stew", C.red, C.cream)
			for _, x in { -0.91, 0, 0.91 } do
				block(parent, banner, "FlagHem", Vector3.new(0.9, 0.28, 0.21), Vector3.new(x, 10.63 - (if x == 0 then 0.24 else 0), 0), trim)
			end
		end
	end
end

local function lanterns(parent: Instance, origin: CFrame)
	local models = ServerStorage:FindFirstChild("RebirthModels")
	for _, x in { -4.47, 4.47 } do
		local at = origin * CFrame.new(x, 0, ARCH_Z)
		block(parent, at, "LanternHanger", Vector3.new(0.17, 0.64, 0.17), Vector3.new(0, 10.92, 0), C.ink)
		local lamp = mesh(parent, models, "FestivalLantern", at * CFrame.new(0, 10.07, 0), Vector3.new(1.28, 1.8, 1.28))
		if not lamp then
			lamp = block(parent, at, "LanternCore", Vector3.new(0.92, 0.98, 0.92), Vector3.new(0, 10.1, 0), Color3.fromRGB(255, 206, 127))
			lamp.Material = Enum.Material.Neon
			for _, y in { 9.54, 10.64 } do
				block(parent, at, "LanternCap", Vector3.new(1.16, 0.17, 1.16), Vector3.new(0, y, 0), C.gold)
			end
			for _, dx in { -0.47, 0.47 } do
				for _, dz in { -0.47, 0.47 } do
					block(parent, at, "LanternFrame", Vector3.new(0.12, 1.06, 0.12), Vector3.new(dx, 10.1, dz), C.red)
				end
			end
		end
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 175, 101)
		light.Range = 12
		light.Brightness = 1.4
		light.Parent = lamp
	end
end

local function statue(parent: Instance, origin: CFrame)
	local at = origin * CFrame.new(12, 0, 40) -- 현판은 광장 쪽(-Z)을 본다.
	local models = ServerStorage:FindFirstChild("RebirthModels")
	local paleGold = Color3.fromRGB(255, 215, 112)
	block(parent, at, "PedestalStep", Vector3.new(8.8, 0.55, 8.8), Vector3.new(0, 0.275, 0), C.woodDark)
	block(parent, at, "Pedestal", Vector3.new(7.4, 2.7, 7.4), Vector3.new(0, 1.9, 0), C.ink)
	block(parent, at, "PedestalCrown", Vector3.new(8.2, 0.42, 8.2), Vector3.new(0, 3.46, 0), C.gold)
	local plate = block(parent, at, "StatuePlate", Vector3.new(5.6, 1.26, 0.22), Vector3.new(0, 1.95, -3.73), C.gold)
	write(plate, Enum.NormalId.Front, "환생 10번 기념", "10 rebirths", C.gold, C.ink)

	for _, x in { -3.22, 3.22 } do
		local rivet = at * CFrame.new(x, 1.95, -3.75) * CFrame.Angles(math.pi / 2, 0, 0)
		disk(parent, rivet, "PedestalMedallion", 0.18, 0.46, 0, paleGold).Material = Enum.Material.Metal
	end
	local trophy = mesh(parent, models, "GoldenStewStatue", at * CFrame.new(0, 7.48, 0), Vector3.new(8.5, 7.65, 8), Color3.fromRGB(255, 191, 69))
	if trophy then
		trophy.Material = Enum.Material.Metal
		return
	end

	-- 넓어지는 냄비 몸통과 양쪽 손잡이, 위로 솟은 국자로 실루엣을 만든다.
	disk(parent, at, "PotFoot", 0.46, 4.4, 3.9, C.woodDark)
	disk(parent, at, "PotBase", 0.68, 5.35, 4.45, C.gold).Material = Enum.Material.Metal
	disk(parent, at, "PotBody", 1.9, 6.22, 5.7, C.gold).Material = Enum.Material.Metal
	disk(parent, at, "PotRim", 0.42, 6.8, 6.74, paleGold).Material = Enum.Material.Metal
	disk(parent, at, "StatueStew", 0.12, 5.86, 6.99, C.red)
	for _, side in { -1, 1 } do
		for _, z in { -0.75, 0.75 } do
			block(parent, at, "HandleMount", Vector3.new(1, 0.42, 0.36), Vector3.new(side * 3.45, 6.17, z), C.gold)
		end
		block(parent, at, "HandleGrip", Vector3.new(0.43, 0.48, 1.84), Vector3.new(side * 4.02, 6.17, 0), paleGold)
	end
	for _, piece in { { -1.3, -0.6 }, { -0.3, 1.25 }, { 1.15, -1 }, { 1.35, 0.65 } } do
		local garnish = at * CFrame.new(piece[1], 7.03, piece[2]) * CFrame.Angles(0, piece[1], 0)
		block(parent, garnish, "StewPiece", Vector3.new(0.72, 0.25, 0.52), Vector3.zero, paleGold)
	end
	local ladle = at * CFrame.new(0.75, 8.56, 1.2) * CFrame.Angles(0, 0, math.rad(-24))
	block(parent, ladle, "LadleHandle", Vector3.new(0.34, 4.55, 0.35), Vector3.zero, paleGold)
	block(parent, ladle, "LadleGrip", Vector3.new(0.58, 0.74, 0.52), Vector3.new(0, 2.08, 0), C.gold)
end

function PlotArt.rebirth(parent: Instance, origin: CFrame, rebirths: number)
	if rebirths >= 1 then
		arch(parent, origin, rebirths, rebirths >= 5)
	end
	if rebirths >= 3 then
		flags(parent, origin, rebirths >= 5)
	end
	if rebirths >= 5 then
		lanterns(parent, origin)
	end
	if rebirths >= 10 then
		statue(parent, origin)
	end
end

return PlotArt
