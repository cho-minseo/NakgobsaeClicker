-- 플레이어 부지. 서버가 시작할 때 가운데 광장을 두고 둥글게 6칸을 만든다.
-- 부지마다: 잔디 바닥, 평상 + 낙곱새 냄비(클릭), 주인 이름 간판, 내 가게(HomeShop), 건물 11칸.
-- 건물은 산 개수 단계(1·10·25·50·100)마다 커진다. ServerStorage.BuildingModels.<건물 id> 모델이 있으면 그걸 쓰고,
-- 없으면 색깔 블록 건물을 만든다. "자동 국자"는 칸을 차지하지 않고 내 가게가 커지는 걸로 보여 준다.
-- ServerStorage.PotModel이 있으면 냄비 겉모습으로 쓴다 (클릭은 그대로 투명한 원통이 받는다).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared.GameData)
local PlotLayout = require(Shared.PlotLayout)
local Economy = require(Shared.Economy)
local HomeShop = require(script.Parent.HomeShop)
local BuildingArt = require(script.Parent.BuildingArt)
local PlazaArt = require(script.Parent.PlazaArt)
local PlotArt = require(script.Parent.PlotArt)

local Plots = {}

local PLOT_COUNT = 6
local RING_RADIUS = PlotLayout.RING_RADIUS
local PLOT_WIDTH = PlotLayout.WIDTH
local PLOT_FRONT, PLOT_BACK = PlotLayout.FRONT, PlotLayout.BACK

local COLORS = {
	grass = Color3.fromRGB(122, 178, 92),
	path = Color3.fromRGB(226, 205, 160),
	wood = Color3.fromRGB(150, 98, 58),
	woodDark = Color3.fromRGB(112, 70, 40),
	potBody = Color3.fromRGB(60, 52, 50),
	stew = Color3.fromRGB(214, 64, 36),
	cream = Color3.fromRGB(253, 246, 232),
	ink = Color3.fromRGB(58, 36, 24),
}

export type Plot = {
	index: number,
	model: Model,
	origin: CFrame,
	owner: Player?,
	pot: BasePart,
	click: ClickDetector,
	signs: { TextLabel }, -- 간판 앞면·뒷면 글씨
	heartPrompt: ProximityPrompt, -- 간판 앞에서 "하트 남기기" (주인이 있을 때만 켜진다)
	hearts: number, -- 간판에 보여 줄 하트 수
	slots: { Model },
	stages: { number },
	ghosts: { number }, -- 칸마다 흐릿하게 보여 주는 단계 (0 = 흐릿한 모습 없음)
}

local plots: { Plot } = {}
local root: Folder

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

local function label(parent: Instance, text: string, size: UDim2, offset: Vector3, distance: number?): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Size = size
	gui.StudsOffsetWorldSpace = offset
	gui.MaxDistance = distance or 120
	gui.LightInfluence = 0
	gui.Parent = parent
	local text_ = Instance.new("TextLabel")
	text_.Size = UDim2.fromScale(1, 1)
	text_.BackgroundColor3 = COLORS.cream
	text_.TextColor3 = COLORS.ink
	text_.Font = Enum.Font.GothamBold
	text_.TextScaled = true
	text_.Text = text
	text_.Parent = gui
	Instance.new("UICorner", text_).CornerRadius = UDim.new(0.2, 0)
	local stroke = Instance.new("UIStroke", text_)
	stroke.Color = COLORS.woodDark
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local pad = Instance.new("UIPadding", text_)
	pad.PaddingLeft = UDim.new(0.06, 0)
	pad.PaddingRight = UDim.new(0.06, 0)
	return text_
end

-- 부지 좌표: -Z가 광장 쪽. 광장에서 걸어 들어오면 냄비(평상)가 먼저 있고, 그 뒤로 건물이 두 줄로 늘어선다.
-- 부지 안 건물 칸 위치: 냄비 뒤로 4칸씩 3줄. 뒷줄일수록 비싼 건물이고, 문이 냄비 쪽을 본다.
local SLOT_COLUMNS = 4
local HOME_ID = "ladle" -- 이 건물은 칸 대신 내 가게(HomeShop) 단계로 보여 준다
local WORKER_ID = "part_timer" -- 이 건물 옆에는 일하는 알바생 NPC가 선다
-- 건물 번호 → 칸 번호 (내 가게 건물은 빼고 앞에서부터 채운다)
local gridIndex = {}
do
	local next_ = 0
	for i, info in GameData.buildings do
		if info.id ~= HOME_ID then
			next_ += 1
			gridIndex[i] = next_
		end
	end
end

-- 건물 자리 (PlotLayout에 정한 곳 · 없으면 예전 격자)
local function slotOffset(i: number): CFrame
	local spot = PlotLayout.spots[GameData.buildings[i].id]
	if spot then
		return CFrame.new(spot.x, 0, spot.z) * CFrame.Angles(0, math.pi, 0)
	end
	local cell = gridIndex[i] or i
	local row = (cell - 1) // SLOT_COLUMNS
	local col = (cell - 1) % SLOT_COLUMNS
	return CFrame.new((col - (SLOT_COLUMNS - 1) / 2) * 24, 0, -4 + row * 22) * CFrame.Angles(0, math.pi, 0)
end

local function buildPot(model: Model, origin: CFrame): (BasePart, ClickDetector)
	local bench = part({
		Name = "Pyeongsang",
		Size = Vector3.new(16, 1.4, 12),
		CFrame = origin * CFrame.new(0, 1.3, -30),
		Color = COLORS.wood,
		Material = Enum.Material.WoodPlanks,
	})
	bench.Parent = model
	for _, leg in { Vector3.new(-7, 0, -5), Vector3.new(7, 0, -5), Vector3.new(-7, 0, 5), Vector3.new(7, 0, 5) } do
		part({
			Name = "Leg",
			Size = Vector3.new(1, 1.2, 1),
			CFrame = bench.CFrame * CFrame.new(leg + Vector3.new(0, -1.2, 0)),
			Color = COLORS.woodDark,
		}).Parent = model
	end

	local pot = part({
		Name = "Pot",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(3.2, 7, 7),
		CFrame = bench.CFrame * CFrame.new(0, 2.3, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = COLORS.potBody,
		Material = Enum.Material.Metal,
	})
	pot.Parent = model
	local stew = part({
		Name = "Stew",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 6.2, 6.2),
		CFrame = pot.CFrame * CFrame.new(1.5, 0, 0),
		Color = COLORS.stew,
		CanCollide = false,
	})
	stew.Parent = model
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = pot, stew
	weld.Parent = stew

	-- 보글보글 김
	local steam = Instance.new("ParticleEmitter")
	steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
	steam.Color = ColorSequence.new(Color3.new(1, 1, 1))
	steam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	steam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 4) })
	steam.Lifetime = NumberRange.new(1.5, 2.5)
	steam.Rate = 6
	steam.Speed = NumberRange.new(2, 4)
	steam.EmissionDirection = Enum.NormalId.Right -- 실린더가 옆으로 누워 있어 Right가 위쪽
	steam.Parent = stew

	-- 직접 만든 낙곱새 냄비 모델이 있으면 그걸 보여 주고, 원통은 투명하게 두어 클릭만 받는다.
	local potModel = ServerStorage:FindFirstChild("PotModel")
	if potModel then
		local visual = potModel:Clone()
		visual.Name = "PotVisual"
		for _, d in visual:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
			end
		end
		local _, raw = visual:GetBoundingBox()
		visual:ScaleTo(visual:GetScale() * 8 / math.max(raw.X, raw.Z, 0.1))
		local box, size = visual:GetBoundingBox()
		local benchTop = bench.Position + Vector3.new(0, bench.Size.Y / 2, 0)
		visual:PivotTo(visual:GetPivot() + (benchTop - (box.Position - Vector3.new(0, size.Y / 2, 0))))
		visual.Parent = model
		pot.Transparency = 1
		stew.Transparency = 1
	end

	local click = Instance.new("ClickDetector")
	click.MaxActivationDistance = 80
	click.CursorIcon = ""
	click.Parent = pot
	return pot, click
end

local function buildPlot(index: number): Plot
	local angle = (index - 1) / PLOT_COUNT * math.pi * 2
	local center = Vector3.new(math.sin(angle) * RING_RADIUS, 0, math.cos(angle) * RING_RADIUS)
	-- 냄비가 광장(가운데)을 바라보게
	local origin = CFrame.lookAt(center, Vector3.new(0, 0, 0)) -- -Z(LookVector)가 광장 쪽

	local model = Instance.new("Model")
	model.Name = "Plot" .. index

	part({
		Name = "Ground",
		Size = Vector3.new(PLOT_WIDTH, 1, PLOT_BACK - PLOT_FRONT),
		CFrame = origin * CFrame.new(0, 0, (PLOT_FRONT + PLOT_BACK) / 2),
		Color = COLORS.grass,
		Material = Enum.Material.Grass,
	}).Parent = model
	part({
		Name = "Path",
		Size = Vector3.new(8, 1.05, RING_RADIUS + PLOT_FRONT - 34),
		CFrame = origin * CFrame.new(0, 0, PLOT_FRONT - (RING_RADIUS + PLOT_FRONT - 34) / 2),
		Color = COLORS.path,
		Material = Enum.Material.Sand,
	}).Parent = model

	local pot, click = buildPot(model, origin * CFrame.new(0, 0.5, 0))

	-- 주인 이름 간판: 부지 입구 길 옆에 꽂힌 판자. 앞면은 광장 쪽, 뒷면은 부지 안쪽에서 읽힌다.
	-- (예전에는 카메라를 따라 도는 말풍선 간판이라, 시작 자리 바로 뒤에서 화면 구석을 크게 가렸다.)
	local signPost = part({
		Name = "SignPost",
		Size = Vector3.new(0.8, 9, 0.8),
		CFrame = origin * CFrame.new(9, 5, -62),
		Color = COLORS.woodDark,
	})
	signPost.Parent = model
	local board = part({
		Name = "SignBoard",
		Size = Vector3.new(12, 2.8, 0.5),
		CFrame = origin * CFrame.new(9, 10.6, -62),
		Color = COLORS.woodDark,
	})
	board.Parent = model
	local signs = {}
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0
		gui.Parent = board
		local text_ = Instance.new("TextLabel")
		text_.Size = UDim2.new(1, -16, 1, -16)
		text_.Position = UDim2.fromOffset(8, 8)
		text_.BackgroundColor3 = COLORS.cream
		text_.TextColor3 = COLORS.ink
		text_.Font = Enum.Font.GothamBold
		text_.TextScaled = true
		text_.Text = "빈 부지"
		text_:SetAttribute("TextEn", "Empty plot")
		text_.Parent = gui
		Instance.new("UICorner", text_).CornerRadius = UDim.new(0.2, 0)
		local pad = Instance.new("UIPadding", text_)
		pad.PaddingLeft = UDim.new(0.05, 0)
		pad.PaddingRight = UDim.new(0.05, 0)
		pad.PaddingTop = UDim.new(0.1, 0)
		pad.PaddingBottom = UDim.new(0.1, 0)
		table.insert(signs, text_)
	end

	-- 하트: 남의 부지 간판 앞에 가면 뜨는 버튼. 주인 화면에서는 클라이언트가 자기 것만 끈다.
	local heartPrompt = Instance.new("ProximityPrompt")
	heartPrompt.Name = "HeartPrompt"
	heartPrompt.ActionText = "♥ 하트 남기기"
	heartPrompt:SetAttribute("ActionTextEn", "♥ Leave a heart")
	heartPrompt.HoldDuration = 0
	heartPrompt.MaxActivationDistance = 14
	heartPrompt.RequiresLineOfSight = false
	heartPrompt.Enabled = false
	heartPrompt.Parent = board

	local spawn = Instance.new("Part")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Size = Vector3.new(4, 1, 4)
	spawn.CFrame = origin * CFrame.new(0, 3, -46) * CFrame.Angles(0, math.pi, 0) -- 냄비·건물 쪽을 보고 선다
	spawn.Parent = model

	local slots = {}
	for i in GameData.buildings do
		local slot = Instance.new("Model")
		slot.Name = "Slot_" .. GameData.buildings[i].id
		slot:SetAttribute("BuildingIndex", i)
		slot.Parent = model
		slots[i] = slot
	end

	model:SetAttribute("Origin", origin * CFrame.new(0, 0.5, 0)) -- 꾸미기 미리보기가 부지 좌표를 계산할 때 쓴다
	model.Parent = root
	return {
		index = index,
		model = model,
		origin = origin * CFrame.new(0, 0.5, 0),
		owner = nil,
		pot = pot,
		click = click,
		signs = signs,
		heartPrompt = heartPrompt,
		hearts = 0,
		slots = slots,
		stages = table.create(#GameData.buildings, 0),
		ghosts = table.create(#GameData.buildings, 0),
	}
end

local function buildPlaza()
	local plaza = part({
		Name = "Plaza",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1, 70, 70),
		CFrame = CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = COLORS.path,
		Material = Enum.Material.Pavement,
	})
	plaza.Parent = root
	local lobby = Instance.new("SpawnLocation")
	lobby.Name = "LobbySpawn"
	lobby.Anchored = true
	lobby.Size = Vector3.new(8, 1, 8)
	lobby.CFrame = CFrame.new(0, 0.6, 0)
	lobby.Color = COLORS.wood
	lobby.Material = Enum.Material.WoodPlanks
	lobby.Neutral = true
	lobby.Duration = 0
	lobby.Parent = root
	PlazaArt.build(root)
end

-- 흐릿한 모습 기본값 (PlotArt.ghost가 없을 때): 반투명하게, 부딪히지 않게, 알바생은 빼고, 이름표는 "다시 짓기 전"
local function ghostify(slot: Model, info)
	for _, d in slot:GetDescendants() do
		if d:IsA("Model") and CollectionService:HasTag(d, "Worker") then
			d:Destroy()
		end
	end
	for _, d in slot:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Transparency < 1 then
				d.Transparency = 1 - (1 - d.Transparency) * 0.35
			end
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
		elseif d:IsA("Decal") or d:IsA("Texture") then
			d.Transparency = 1 - (1 - d.Transparency) * 0.35
		elseif d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Beam") or d:IsA("Trail") then
			d.Enabled = false
		end
	end
	local tag = slot:FindFirstChild("NameTag", true) :: TextLabel?
	if tag then
		tag:SetAttribute("TextEn", info.nameEn .. " · rebuild me")
		tag.Text = info.name .. " · 다시 짓기 전"
		tag.TextTransparency = 0.35
	end
end

-- 건물 한 칸의 겉모습을 단계에 맞게 다시 만든다.
-- ghost > 0이면 (지금은 0개지만 예전에 그 단계까지 지어 봤으면) 그 모습을 흐릿하게 보여 준다.
local function buildBuilding(plot: Plot, i: number, stage: number, animate: boolean, ghost: number?)
	local slot = plot.slots[i]
	slot:ClearAllChildren()
	local info = GameData.buildings[i]
	if stage <= 0 and (ghost or 0) > 0 and plot.owner and info.id ~= HOME_ID then
		buildBuilding(plot, i, ghost :: number, false)
		if PlotArt.ghost then
			PlotArt.ghost(slot, plot.origin * slotOffset(i), info.id)
		else
			ghostify(slot, info)
		end
		return
	end
	if stage <= 0 then
		-- 주인 있는 부지의 빈 칸은 휑하지 않게 공사 터로 보여 준다
		if plot.owner and info.id ~= HOME_ID then
			PlotArt.constructionSite(slot, plot.origin * slotOffset(i))
		end
		return
	end
	if info.id == HOME_ID then
		HomeShop.build(plot, stage, animate)
		return
	end
	local base = plot.origin * slotOffset(i)
	local height = 6 + stage * 3
	local custom = ServerStorage:FindFirstChild("BuildingModels")
	-- ServerStorage.BuildingModels에 AI 모델(한 스타일로 맞춘 카툰)이 있으면 그걸, 없으면 코드로 만든 BuildingArt를 쓴다.
	local stored = custom and custom:FindFirstChild(info.id)
	local template = stored or BuildingArt.build(info.id)
	local main: BasePart
	local modelScale = 1 -- 가져온 모델을 몇 배로 키웠는지 (알바생도 같은 비율로 키워 수레와 키를 맞춘다)

	if template and template:IsA("Model") then
		-- 가져온 모델은 크기가 제각각이라, 가로·세로 중 긴 쪽을 그 건물의 실제 크기(PlotLayout.sizes)에 맞춘다.
		-- 단계마다 조금씩 커져서 마지막 단계에 딱 그 크기가 된다.
		local copy = template:Clone()
		copy:PivotTo(base)
		local _, rawSize = copy:GetBoundingBox()
		local target = PlotLayout.sizes[info.id] or 18
		local fit = target / math.max(rawSize.X, rawSize.Z, 0.1)
		modelScale = fit * (0.75 + stage * 0.05)
		copy:ScaleTo(copy:GetScale() * modelScale)
		-- 바닥에 딱 붙이고 칸 한가운데로 (UFO처럼 HoverHeight가 있으면 그만큼 띄운다)
		local box, size = copy:GetBoundingBox()
		local hover = tonumber(template:GetAttribute("HoverHeight")) or 0
		local bottom = box.Position - Vector3.new(0, size.Y / 2, 0)
		copy:PivotTo(copy:GetPivot() + (base.Position + Vector3.new(0, hover, 0) - bottom))
		copy.Parent = slot
		height = size.Y + hover
		-- 이름표를 달 투명한 기준점 (모델 맨 위)
		main = part({
			Name = "TagAnchor",
			Size = Vector3.new(1, 1, 1),
			CFrame = base * CFrame.new(0, height / 2, 0),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
		})
		main.Parent = slot
	else
		local color = Color3.new(info.color[1], info.color[2], info.color[3])
		main = part({
			Name = "Body",
			Size = Vector3.new(14, height, 14),
			CFrame = base * CFrame.new(0, height / 2, 0),
			Color = color,
		})
		main.Parent = slot
		part({
			Name = "Roof",
			Size = Vector3.new(16, 1.2, 16),
			CFrame = base * CFrame.new(0, height + 0.6, 0),
			Color = color:Lerp(Color3.new(0, 0, 0), 0.35),
		}).Parent = slot
		part({
			Name = "Door",
			Size = Vector3.new(3, 4.5, 0.4),
			CFrame = base * CFrame.new(0, 2.25, 7.1),
			Color = COLORS.woodDark,
		}).Parent = slot
	end

	-- 알바생: 노점 앞에 셰프 NPC가 서서 일한다. 단계가 오를수록 사람이 늘어난다 (최대 3명).
	-- 팔 움직임은 클라이언트가 "Worker" 태그를 보고 붙인다.
	local npc = info.id == WORKER_ID and ServerStorage:FindFirstChild("NPC")
	local workerTemplate = npc and npc:FindFirstChild("Worker")
	if workerTemplate then
		local box, size = slot:GetBoundingBox()
		-- 노점은 냄비 반대쪽이 열려 있어서, 알바생은 수레 뒤(칸 기준 -Z)에 서서 냄비 쪽을 보고 일한다.
		local front = base * CFrame.new(0, 0, -(size.Z / 2 + 1.5))
		for k = 1, math.min(stage, 3) do
			local worker = workerTemplate:Clone()
			-- 사람 키는 건물 크기와 상관없이 그대로
			local x = (k - (math.min(stage, 3) + 1) / 2) * 3.4
			local stand = front * CFrame.new(x, 0, 0)
			-- 수레를 바라보게 세우고, 발을 바닥에 붙인다
			worker:PivotTo(CFrame.lookAt(stand.Position, Vector3.new(box.Position.X, stand.Position.Y, box.Position.Z)))
			local wbox, wsize = worker:GetBoundingBox()
			worker:PivotTo(worker:GetPivot() + Vector3.new(0, stand.Position.Y - (wbox.Position.Y - wsize.Y / 2), 0))
			worker:SetAttribute("Phase", k * 1.7)
			CollectionService:AddTag(worker, "Worker")
			worker.Parent = slot
		end
	end

	local count = plot.owner and plot.owner:GetAttribute("Count_" .. info.id) or 0
	local tag = label(main, "", UDim2.fromScale(9, 1.6), Vector3.new(0, height / 2 + 3, 0), 90)
	tag.Name = "NameTag"
	tag:SetAttribute("TextEn", string.format("%s ×%d", info.nameEn, count))
	tag.Text = string.format("%s ×%d", info.name, count)

	if animate and PlotArt.revive and (plot.ghosts[i] or 0) > 0 then
		-- 흐릿하던 건물을 다시 샀다: 살아나는 연출 (PlotArt 담당)
		PlotArt.revive(slot, base, info.id)
	elseif animate then
		-- 뿅 하고 솟아오르기
		for _, p in slot:GetDescendants() do
			if p:IsA("BasePart") then
				local goal = p.CFrame
				p.CFrame = goal * CFrame.new(0, -height, 0)
				TweenService:Create(p, TweenInfo.new(0.7, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = goal }):Play()
			end
		end
	end
end

function Plots.init()
	root = Instance.new("Folder")
	root.Name = "Plots"
	root.Parent = workspace
	buildPlaza()
	for i = 1, PLOT_COUNT do
		table.insert(plots, buildPlot(i))
	end
end

local function writeSign(plot: Plot)
	local owner = plot.owner
	for _, s in plot.signs do
		if not owner then
			s.Text = "빈 부지"
			s:SetAttribute("TextEn", "Empty plot")
		else
			local heart = if plot.hearts > 0 then "  ♥" .. plot.hearts else ""
			s:SetAttribute("TextEn", owner.DisplayName .. "'s Stew House" .. heart)
			s.Text = owner.DisplayName .. "의 낙곱새집" .. heart
		end
	end
end

-- 간판 끝에 하트 수를 붙인다 (0이면 안 붙인다)
function Plots.setHearts(plot: Plot, hearts: number)
	plot.hearts = hearts
	writeSign(plot)
end

function Plots.all(): { Plot }
	return plots
end

function Plots.claim(player: Player): Plot?
	for _, plot in plots do
		if plot.owner == nil then
			plot.owner = player
			plot.hearts = 0
			writeSign(plot)
			plot.heartPrompt.Enabled = true
			plot.model:SetAttribute("OwnerUserId", player.UserId)
			player:SetAttribute("PlotIndex", plot.index)
			-- 빈 칸마다 공사 터 (산 건물은 곧 refresh가 덮어쓴다)
			for i in plot.slots do
				plot.stages[i] = 0
				plot.ghosts[i] = 0
				buildBuilding(plot, i, 0, false)
			end
			return plot
		end
	end
	return nil
end

function Plots.release(player: Player)
	for _, plot in plots do
		if plot.owner == player then
			plot.owner = nil
			plot.hearts = 0
			writeSign(plot)
			plot.heartPrompt.Enabled = false
			plot.model:SetAttribute("OwnerUserId", nil)
			for i in plot.slots do
				plot.stages[i] = 0
				plot.ghosts[i] = 0
				plot.slots[i]:ClearAllChildren()
			end
			HomeShop.build(plot, 0, false)
			Plots.setRebirths(plot, 0)
		end
	end
end

-- 환생 꾸밈: 횟수가 바뀔 때마다 통째로 다시 만든다 (환생해도 남고, 주인이 나가면 치운다)
function Plots.setRebirths(plot: Plot, rebirths: number)
	local old = plot.model:FindFirstChild("RebirthArt")
	if old then
		old:Destroy()
	end
	if rebirths <= 0 then
		return
	end
	local folder = Instance.new("Model")
	folder.Name = "RebirthArt"
	PlotArt.rebirth(folder, plot.origin, rebirths)
	folder.Parent = plot.model
end

function Plots.of(player: Player): Plot?
	for _, plot in plots do
		if plot.owner == player then
			return plot
		end
	end
	return nil
end

function Plots.ownerOfPot(click: ClickDetector): Plot?
	for _, plot in plots do
		if plot.click == click then
			return plot
		end
	end
	return nil
end

-- 건물 개수가 바뀌면 단계·이름표를 맞춘다. 처음 불러올 때는 솟아오르는 연출 없이.
-- best: 건물마다 지금까지 가장 크게 지어 본 단계. 지금 0개인 칸은 그 모습을 흐릿하게 남긴다 (환생 뒤에도 부지가 안 비게).
function Plots.refresh(plot: Plot, buildings: { number }, animate: boolean, best: { number }?)
	for i, count in buildings do
		if plot.owner then
			plot.owner:SetAttribute("Count_" .. GameData.buildings[i].id, count)
		end
		local stage = Economy.stageOf(count)
		local ghost = if stage == 0 and best then best[i] or 0 else 0
		if stage ~= plot.stages[i] or ghost ~= (plot.ghosts[i] or 0) then
			local grew = stage > plot.stages[i]
			plot.stages[i] = stage
			buildBuilding(plot, i, stage, animate and grew, ghost)
			plot.ghosts[i] = ghost
		elseif stage > 0 then
			local tag = plot.slots[i]:FindFirstChild("NameTag", true) :: TextLabel?
			if tag then
				tag:SetAttribute("TextEn", string.format("%s ×%d", GameData.buildings[i].nameEn, count))
				tag.Text = string.format("%s ×%d", GameData.buildings[i].name, count)
			end
		end
	end
end

function Plots.spawnCFrame(plot: Plot): CFrame
	return (plot.model:FindFirstChild("Spawn") :: BasePart).CFrame
end

return Plots
