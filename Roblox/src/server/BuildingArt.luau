--!strict
-- 직접 만든 건물 모양 (블록). 크리에이터 스토어에 어울리는 모델이 없는 건물만 여기서 만든다.
-- Plots는 이 모델을 ServerStorage.BuildingModels 템플릿과 똑같이 다룬다 (칸 크기에 맞춰 키우고, 단계마다 조금씩 커진다).
-- 기준점은 바닥 가운데, 앞(+Z)이 냄비 쪽이다.
--  · mudflat 갯벌 체험장: 진흙 갯벌 위 나무 데크, 작은 매표소, 양동이·호미·조개·게
--  · shrimp_farm 새우 양식장: 물 채운 양식장, 가운데 데크, 물레방아 산소 공급기(빙글빙글), 새우 간판
--  · franchise 낙곱새 프랜차이즈: 2층 가게, 줄무늬 차양, 네온 간판, 지붕 위 큰 냄비(김이 모락모락), 바깥 테이블
local BuildingArt = {}

local C = {
	wood = Color3.fromRGB(150, 98, 58),
	woodDark = Color3.fromRGB(112, 70, 40),
	mud = Color3.fromRGB(96, 74, 56),
	mudWet = Color3.fromRGB(74, 58, 46),
	water = Color3.fromRGB(70, 160, 190),
	concrete = Color3.fromRGB(196, 192, 184),
	red = Color3.fromRGB(214, 64, 36),
	redDark = Color3.fromRGB(160, 40, 26),
	cream = Color3.fromRGB(253, 246, 232),
	wall = Color3.fromRGB(236, 214, 178),
	steel = Color3.fromRGB(190, 190, 196),
	pot = Color3.fromRGB(60, 52, 50),
	orange = Color3.fromRGB(246, 128, 70),
	yellow = Color3.fromRGB(250, 200, 60),
	blue = Color3.fromRGB(70, 130, 200),
	glass = Color3.fromRGB(150, 200, 220),
	ink = Color3.fromRGB(40, 32, 28),
	bulb = Color3.fromRGB(255, 226, 150),
	leaf = Color3.fromRGB(86, 150, 64),
}

type Props = { [string]: any }

local function add(parent: Instance, className: string, size: Vector3, cf: CFrame, color: Color3, extra: Props?): BasePart
	local p = Instance.new(className) :: BasePart
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	p.Size = size
	p.CFrame = cf
	p.Color = color
	for k, v in extra or {} do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

local function box(parent: Instance, size: Vector3, cf: CFrame, color: Color3, extra: Props?): BasePart
	return add(parent, "Part", size, cf, color, extra)
end

local function ball(parent: Instance, d: number, cf: CFrame, color: Color3, extra: Props?): BasePart
	local p = add(parent, "Part", Vector3.new(d, d, d), cf, color, extra)
	p.Shape = Enum.PartType.Ball
	return p
end

-- 세운 원통 (높이 h, 지름 d)
local function cyl(parent: Instance, h: number, d: number, cf: CFrame, color: Color3, extra: Props?): BasePart
	local p = add(parent, "Part", Vector3.new(h, d, d), cf * CFrame.Angles(0, 0, math.rad(90)), color, extra)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function wedge(parent: Instance, size: Vector3, cf: CFrame, color: Color3, extra: Props?): BasePart
	return add(parent, "WedgePart", size, cf, color, extra)
end

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

local function light(parent: BasePart, color: Color3, range: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = 1
	l.Parent = parent
end

-- 앞뒤 양면 글씨판. 한국어와 영어(TextEn, 영어 화면에서 Localize.client가 바꿔 보여 줌)
local function sign(parent: Instance, size: Vector3, cf: CFrame, bg: Color3, fg: Color3, ko: string, en: string, font: Enum.Font?, neon: boolean?): BasePart
	local board = box(parent, size, cf, bg, if neon then { Material = Enum.Material.SmoothPlastic } else nil)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0
		if neon then
			gui.Brightness = 2
		end
		gui.Parent = board
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.TextColor3 = fg
		label.Font = font or Enum.Font.GothamBlack
		label.TextScaled = true
		label.Text = ko
		label:SetAttribute("TextEn", en)
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0.06, 0)
		pad.PaddingRight = UDim.new(0.06, 0)
		pad.PaddingTop = UDim.new(0.12, 0)
		pad.PaddingBottom = UDim.new(0.12, 0)
		pad.Parent = label
		label.Parent = gui
	end
	return board
end

-- 경사 지붕 (앞뒤로 내려오는 박공). 가운데 높이 rise
local function gableRoof(parent: Instance, width: number, depth: number, rise: number, base: CFrame, color: Color3)
	local half = depth / 2
	-- 쐐기는 높은 면이 +Z 쪽이다. 두 쐐기의 높은 면이 가운데에서 만나게 놓는다.
	wedge(parent, Vector3.new(width, rise, half), base * CFrame.new(0, rise / 2, half / 2) * CFrame.Angles(0, math.pi, 0), color)
	wedge(parent, Vector3.new(width, rise, half), base * CFrame.new(0, rise / 2, -half / 2), color)
end

local builders: { [string]: (Model) -> () } = {}

-- ---------------------------------------------------------------- 갯벌 체험장
builders.mudflat = function(m)
	-- 진흙 바닥과 물웅덩이
	box(m, Vector3.new(18, 0.5, 15), at(0, 0.25, 0), C.mud, { Material = Enum.Material.Mud })
	box(m, Vector3.new(18.6, 0.7, 0.6), at(0, 0.35, -7.5), C.woodDark, { Material = Enum.Material.Wood })
	for _, pool in { { -5.5, 3.5, 3.2 }, { 4.8, -2.5, 2.6 }, { 6.2, 4.6, 1.8 }, { -3, -4.5, 2 } } do
		cyl(m, 0.12, pool[3], at(pool[1], 0.52, pool[2]), C.water, { Material = Enum.Material.Glass, Transparency = 0.35, CanCollide = false })
	end
	for _, patch in { { 2, 1, 4, 3 }, { -7, -1, 3, 4 } } do
		box(m, Vector3.new(patch[3], 0.08, patch[4]), at(patch[1], 0.52, patch[2]), C.mudWet, { Material = Enum.Material.Mud, CanCollide = false })
	end

	-- 앞에서 들어가는 나무 데크 (기둥 위)
	for z = 7, -3, -2 do
		box(m, Vector3.new(3.4, 0.25, 1.85), at(0, 1.3, z), C.wood, { Material = Enum.Material.WoodPlanks })
	end
	for _, z in { 7, 3, -1, -3.5 } do
		for _, x in { -1.6, 1.6 } do
			box(m, Vector3.new(0.35, 1.2, 0.35), at(x, 0.7, z), C.woodDark)
		end
	end
	for _, x in { -1.75, 1.75 } do
		box(m, Vector3.new(0.2, 0.2, 10.5), at(x, 2.3, 2.6), C.woodDark)
		for _, z in { 7.5, 4, 0.5, -2.5 } do
			box(m, Vector3.new(0.2, 1, 0.2), at(x, 1.8, z), C.woodDark)
		end
	end
	-- 데크 끝 넓은 판 (체험하는 자리)
	box(m, Vector3.new(7, 0.25, 3.4), at(0, 1.3, -5.2), C.wood, { Material = Enum.Material.WoodPlanks })
	for _, x in { -3.2, 3.2 } do
		box(m, Vector3.new(0.35, 1.2, 0.35), at(x, 0.7, -6.6), C.woodDark)
	end

	-- 매표소 (뒤쪽 왼편)
	local hut = at(-6, 0.5, -4.5)
	box(m, Vector3.new(4.6, 4.2, 4), hut * CFrame.new(0, 2.1, 0), C.wall, { Material = Enum.Material.Plaster })
	box(m, Vector3.new(2.6, 1.4, 0.2), hut * CFrame.new(0, 2.6, 2.05), C.ink, { Material = Enum.Material.Glass, Transparency = 0.3 })
	box(m, Vector3.new(3.2, 0.25, 0.8), hut * CFrame.new(0, 1.8, 2.3), C.wood)
	gableRoof(m, 5.4, 4.8, 1.8, hut * CFrame.new(0, 4.2, 0), C.red)
	sign(m, Vector3.new(4.4, 1.1, 0.2), hut * CFrame.new(0, 3.75, 2.15), C.cream, C.redDark, "갯벌 체험", "Mudflat Tour")

	-- 입구 간판 (데크 앞)
	for _, x in { -2.2, 2.2 } do
		box(m, Vector3.new(0.35, 4.6, 0.35), at(x, 2.3, 7.4), C.woodDark)
	end
	sign(m, Vector3.new(5, 1.3, 0.25), at(0, 4.2, 7.4), C.wood, C.cream, "갯벌 체험장", "Mudflat")

	-- 양동이·호미·조개·게·장화
	local function bucket(x: number, z: number, color: Color3)
		cyl(m, 1, 1.1, at(x, 1, z), color)
		cyl(m, 0.12, 0.9, at(x, 1.52, z), C.mudWet, { CanCollide = false })
		box(m, Vector3.new(1.1, 0.08, 0.08), at(x, 1.75, z), C.steel, { CanCollide = false })
	end
	bucket(4.5, 1.5, C.orange)
	bucket(5.6, 0.6, C.blue)
	bucket(-2.4, -5.4, C.yellow)
	-- 호미 두 자루가 진흙에 꽂혀 있다
	for _, h in { { 3.4, -4.6, 15 }, { -4.2, 1.2, -20 } } do
		local cf = at(h[1], 1.2, h[2]) * CFrame.Angles(0, 0, math.rad(h[3]))
		box(m, Vector3.new(0.18, 1.6, 0.18), cf, C.woodDark, { CanCollide = false })
		box(m, Vector3.new(0.6, 0.12, 0.5), cf * CFrame.new(0, -0.8, 0.2) * CFrame.Angles(math.rad(40), 0, 0), C.steel, { CanCollide = false })
	end
	for _, c in { { 2.5, 5 }, { -4, 5.5 }, { 7, -1 }, { -6.8, 1.8 }, { 1, -1.5 } } do
		local clam = ball(m, 0.7, at(c[1], 0.6, c[2]), C.cream, { CanCollide = false })
		clam.Size = Vector3.new(0.7, 0.35, 0.6)
	end
	for _, c in { { 6, 3.5 }, { -1, 4.5 } } do
		box(m, Vector3.new(0.9, 0.35, 0.7), at(c[1], 0.7, c[2]), C.red, { CanCollide = false })
		for _, s in { -1, 1 } do
			box(m, Vector3.new(0.3, 0.25, 0.3), at(c[1] + s * 0.55, 0.75, c[2] + 0.45), C.redDark, { CanCollide = false })
		end
	end
	for _, x in { 2.4, 2.9 } do
		box(m, Vector3.new(0.4, 1, 0.45), at(x, 1.85, -5.8), C.yellow, { CanCollide = false })
	end
	-- 깃발
	box(m, Vector3.new(0.2, 6, 0.2), at(7.8, 3, -6.5), C.steel)
	box(m, Vector3.new(0.08, 1.4, 2.2), at(7.8, 5.2, -5.4), C.red, { CanCollide = false })
end

-- ---------------------------------------------------------------- 새우 양식장
builders.shrimp_farm = function(m)
	-- 콘크리트 둑과 물
	box(m, Vector3.new(18, 0.4, 15), at(0, 0.2, 0), C.concrete, { Material = Enum.Material.Concrete })
	for _, side in { { 0, 7.2, 18, 0.6 }, { 0, -7.2, 18, 0.6 }, { -8.7, 0, 0.6, 15 }, { 8.7, 0, 0.6, 15 } } do
		box(m, Vector3.new(side[3], 1.6, side[4]), at(side[1], 0.8, side[2]), C.concrete, { Material = Enum.Material.Concrete })
	end
	box(m, Vector3.new(16.8, 1, 13.8), at(0, 0.9, 0), C.water, { Material = Enum.Material.Glass, Transparency = 0.25, CanCollide = false })
	-- 물에 비치는 새우 그림자 몇 마리
	for _, s in { { -4, 3 }, { 3, -4 }, { 5, 2.5 }, { -5.5, -3 }, { 0.5, 4.5 } } do
		ball(m, 0.8, at(s[1], 1.2, s[2]), C.orange, { CanCollide = false, Transparency = 0.35 }).Size = Vector3.new(1.1, 0.25, 0.4)
	end

	-- 가운데를 가로지르는 데크
	box(m, Vector3.new(2.6, 0.3, 15.6), at(0, 1.8, 0), C.wood, { Material = Enum.Material.WoodPlanks })
	for _, x in { -1.35, 1.35 } do
		box(m, Vector3.new(0.18, 0.18, 15.6), at(x, 2.9, 0), C.woodDark)
		for z = -7, 7, 3.5 do
			box(m, Vector3.new(0.18, 1, 0.18), at(x, 2.4, z), C.woodDark)
		end
	end

	-- 물레방아 산소 공급기 둘 (클라이언트가 "Spin" 태그를 보고 돌린다)
	for _, pos in { Vector3.new(-4.8, 1.4, 0), Vector3.new(4.8, 1.4, 0) } do
		local frame = at(pos.X, pos.Y, pos.Z)
		-- 축은 X 방향. 양 끝에 노란 부표, 한쪽 끝에 파란 모터
		for _, dx in { -1.7, 1.7 } do
			box(m, Vector3.new(0.6, 0.5, 1.4), frame * CFrame.new(dx, -0.2, 0), C.yellow)
			box(m, Vector3.new(0.25, 1.1, 0.25), frame * CFrame.new(dx, 0.35, 0), C.steel, { Material = Enum.Material.Metal })
		end
		box(m, Vector3.new(0.9, 0.8, 0.9), frame * CFrame.new(2.2, 0.8, 0), C.blue)
		local wheel = Instance.new("Model")
		wheel.Name = "Paddlewheel"
		local hub = add(wheel, "Part", Vector3.new(3.6, 0.4, 0.4), frame * CFrame.new(0, 0.8, 0), C.steel, { Material = Enum.Material.Metal, CanCollide = false })
		hub.Shape = Enum.PartType.Cylinder
		for k = 0, 5 do
			local a = k / 6 * math.pi * 2
			box(wheel, Vector3.new(2.4, 1, 0.12), frame * CFrame.new(0, 0.8, 0) * CFrame.Angles(a, 0, 0) * CFrame.new(0, 0.7, 0), C.yellow, { CanCollide = false })
		end
		wheel.PrimaryPart = hub
		wheel:SetAttribute("Speed", 3)
		wheel:AddTag("Spin")
		wheel.Parent = m
		-- 물보라
		local splash = Instance.new("ParticleEmitter")
		splash.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		splash.Color = ColorSequence.new(Color3.fromRGB(220, 245, 255))
		splash.Size = NumberSequence.new(0.35)
		splash.Lifetime = NumberRange.new(0.4, 0.7)
		splash.Rate = 14
		splash.Speed = NumberRange.new(3, 5)
		splash.SpreadAngle = Vector2.new(30, 30)
		splash.Acceleration = Vector3.new(0, -18, 0)
		splash.EmissionDirection = Enum.NormalId.Top
		splash.Parent = hub
	end

	-- 뒤쪽 창고와 사료 포대
	local shed = at(-6, 1.6, -9.6)
	box(m, Vector3.new(5, 3.6, 3.2), shed * CFrame.new(0, 1.8, 0), C.blue)
	box(m, Vector3.new(1.4, 2.4, 0.15), shed * CFrame.new(0.8, 1.2, 1.65), C.cream)
	gableRoof(m, 5.6, 3.8, 1.2, shed * CFrame.new(0, 3.6, 0), C.cream)
	for k = 0, 2 do
		box(m, Vector3.new(1.4, 0.6, 0.9), at(-2.4, 2 + k * 0.6, -9.4), if k % 2 == 0 then C.cream else C.yellow, { CanCollide = false })
	end
	-- 새우 간판: 기둥 위 큰 새우
	box(m, Vector3.new(0.4, 6, 0.4), at(6.5, 3.8, 7.6), C.woodDark)
	sign(m, Vector3.new(5.4, 1.2, 0.25), at(6.5, 5, 7.6), C.cream, C.redDark, "새우 양식장", "Shrimp Farm")
	for k = 0, 6 do
		local a = math.rad(200 - k * 30)
		ball(m, 1.3 - k * 0.1, at(6.5 + math.cos(a) * 1.3, 7.6 + math.sin(a) * 1.3, 7.6), C.orange, { CanCollide = false })
	end
	ball(m, 0.3, at(5.2, 7.4, 7.15), C.ink, { CanCollide = false })
end

-- ---------------------------------------------------------------- 낙곱새 프랜차이즈
builders.franchise = function(m)
	local W, D = 15, 11
	-- 1층: 크림 벽, 앞은 큰 유리창과 문
	box(m, Vector3.new(W + 4, 0.4, D + 6), at(0, 0.2, 2), C.concrete, { Material = Enum.Material.Pavement })
	box(m, Vector3.new(W, 7, D), at(0, 3.9, 0), C.wall, { Material = Enum.Material.Plaster })
	box(m, Vector3.new(W + 0.2, 0.6, D + 0.2), at(0, 0.7, 0), C.redDark)
	for _, x in { -4.6, 4.6 } do
		box(m, Vector3.new(4.6, 3.6, 0.2), at(x, 3.6, D / 2 + 0.05), C.glass, { Material = Enum.Material.Glass, Transparency = 0.35 })
		box(m, Vector3.new(4.8, 0.25, 0.3), at(x, 1.7, D / 2 + 0.1), C.redDark)
	end
	box(m, Vector3.new(3, 5, 0.25), at(0, 2.9, D / 2 + 0.1), C.redDark)
	box(m, Vector3.new(2.4, 4.4, 0.1), at(0, 2.7, D / 2 + 0.25), C.glass, { Material = Enum.Material.Glass, Transparency = 0.3 })
	-- 줄무늬 차양
	for k = 0, 9 do
		local x = -W / 2 + (k + 0.5) * (W / 10)
		wedge(m, Vector3.new(W / 10, 1.4, 2.4), at(x, 6.3, D / 2 + 1.2) * CFrame.Angles(0, math.pi, 0), if k % 2 == 0 then C.red else C.cream, { CanCollide = false })
	end
	-- 2층: 빨간 벽, 창문 셋 (밤에 불이 켜진다)
	box(m, Vector3.new(W, 5, D), at(0, 9.9, 0), C.red, { Material = Enum.Material.Plaster })
	for _, x in { -4.8, 0, 4.8 } do
		local win = box(m, Vector3.new(2.6, 2.4, 0.15), at(x, 9.9, D / 2 + 0.05), C.bulb, { Material = Enum.Material.Neon, Transparency = 0.15 })
		box(m, Vector3.new(3, 0.3, 0.4), at(x, 8.55, D / 2 + 0.15), C.cream)
		if x == 0 then
			light(win, C.bulb, 14)
		end
	end
	box(m, Vector3.new(W + 0.6, 0.6, D + 0.6), at(0, 12.7, 0), C.cream)
	-- 지붕 위 네온 간판
	for _, x in { -4, 4 } do
		box(m, Vector3.new(0.3, 1.6, 0.3), at(x, 13.8, D / 2 - 1), C.steel, { Material = Enum.Material.Metal })
	end
	sign(m, Vector3.new(11, 2.8, 0.4), at(0, 15.6, D / 2 - 1), C.ink, Color3.fromRGB(255, 120, 90), "낙곱새", "NAKGOPSAE", Enum.Font.FredokaOne, true)
	-- 지붕 위 큰 냄비 (가게 상징). 김이 모락모락
	local potCf = at(0, 13, -2)
	cyl(m, 2.4, 6.5, potCf * CFrame.new(0, 1.2, 0), C.pot, { Material = Enum.Material.Metal })
	for _, x in { -3.6, 3.6 } do
		box(m, Vector3.new(1.2, 0.4, 0.9), potCf * CFrame.new(x, 2, 0), C.pot, { Material = Enum.Material.Metal })
	end
	local stew = cyl(m, 0.25, 5.8, potCf * CFrame.new(0, 2.35, 0), C.red, { CanCollide = false })
	for _, b in { { -1.2, 0.8, C.orange }, { 1, -0.6, Color3.fromRGB(200, 120, 160) }, { 0.3, 1.5, C.cream }, { -0.4, -1.4, C.orange } } do
		ball(m, 1, potCf * CFrame.new(b[1], 2.5, b[2]), b[3], { CanCollide = false })
	end
	local steam = Instance.new("ParticleEmitter")
	steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
	steam.Color = ColorSequence.new(Color3.new(1, 1, 1))
	steam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	steam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 5) })
	steam.Lifetime = NumberRange.new(1.5, 2.5)
	steam.Rate = 5
	steam.Speed = NumberRange.new(2, 4)
	steam.EmissionDirection = Enum.NormalId.Right -- 누운 원통이라 Right가 위
	steam.Parent = stew
	-- 바깥 테이블 둘 (파라솔)
	for _, x in { -5.5, 5.5 } do
		local t = at(x, 0.4, D / 2 + 3.6)
		cyl(m, 0.2, 2.4, t * CFrame.new(0, 2, 0), C.cream)
		box(m, Vector3.new(0.25, 2, 0.25), t * CFrame.new(0, 1, 0), C.steel)
		box(m, Vector3.new(0.2, 4.4, 0.2), t * CFrame.new(0, 3.2, 0), C.steel, { CanCollide = false })
		cyl(m, 0.3, 4, t * CFrame.new(0, 5.3, 0), C.red, { CanCollide = false })
		for _, dx in { -1.6, 1.6 } do
			cyl(m, 0.3, 1.1, t * CFrame.new(dx, 1.2, 0), C.red)
		end
	end
end

function BuildingArt.has(id: string): boolean
	return builders[id] ~= nil
end

function BuildingArt.build(id: string): Model?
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

return BuildingArt
