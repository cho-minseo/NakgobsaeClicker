--!strict
-- 엄마·친구 도우미: 혼자 장사하는 사람의 냄비를 잠깐 저어 주러 오는 NPC.
-- 모양은 ServerStorage에 HelperMom / HelperFriend 모델이 있으면 그것을 쓰고,
-- 없으면 기본 R15 관절에 머리 장식과 앞치마를 붙인다. (언제 오는지·효과는 Main.server가 정한다)
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local Helpers = {}

export type Kind = { id: string, name: string, nameEn: string, template: string, shirt: Color3, pants: Color3, skin: Color3 }

Helpers.kinds = table.freeze({
	{ id = "mom", name = "엄마", nameEn = "Mom", template = "HelperMom", shirt = Color3.fromRGB(232, 120, 130), pants = Color3.fromRGB(90, 70, 60), skin = Color3.fromRGB(244, 205, 170) },
	{ id = "friend", name = "친구", nameEn = "Friend", template = "HelperFriend", shirt = Color3.fromRGB(90, 150, 220), pants = Color3.fromRGB(50, 60, 90), skin = Color3.fromRGB(240, 200, 160) },
} :: { Kind })

-- 기본 관절에 장식을 용접해 머리와 옷이 젓는 동작을 따라가게 한다.
local function detail(anchor: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3, rounded: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.CFrame = anchor.CFrame * offset
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	if rounded then
		local sphere = Instance.new("SpecialMesh")
		sphere.MeshType = Enum.MeshType.Sphere
		sphere.Parent = p
	end
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = anchor
	weld.Part1 = p
	weld.Parent = p
	p.Parent = anchor
	return p
end

local function dress(model: Model, kind: Kind)
	local mom = kind.id == "mom"
	local cream = Color3.fromRGB(253, 246, 232)
	local apron = if mom then Color3.fromRGB(172, 70, 56) else Color3.fromRGB(53, 111, 105)
	local seam = if mom then Color3.fromRGB(223, 132, 98) else Color3.fromRGB(126, 180, 151)
	local hair = if mom then Color3.fromRGB(67, 42, 32) else Color3.fromRGB(56, 43, 40)
	-- 몸도 관절에 붙인다. 기본 몸체 메시가 아직 내려오지 않아도 같은 외형이 보인다.
	local shoe = Color3.fromRGB(68, 51, 50)
	for _, limb in model:GetChildren() do
		if limb:IsA("BasePart") and limb.Name ~= "HumanoidRootPart" then
			local name = limb.Name
			local color = if name:find("Foot") then shoe
				elseif name:find("Leg") or name == "LowerTorso" then kind.pants
				elseif name:find("UpperArm") or name == "UpperTorso" then kind.shirt
				else kind.skin
			local factor = if name == "Head" then Vector3.new(0.98, 1, 0.97)
				elseif name == "UpperTorso" or name == "LowerTorso" then Vector3.new(1.04, 1.1, 0.98)
				else Vector3.new(1.04, 1.16, 1.04)
			detail(limb, "HelperBody", limb.Size * factor, CFrame.identity, color, true)
			limb.Transparency = 1
			for _, child in limb:GetChildren() do
				if child:IsA("Decal") then child.Transparency = 1 end
			end
		end
	end
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		local y = head.Size.Y / 2
		local nose = head.Size.Z / 2
		for _, side in { -1, 1 } do
			detail(head, "Eye", Vector3.new(0.095, 0.14, 0.075),
				CFrame.new(side * head.Size.X * 0.19, 0.035, -nose * 0.9), hair, true)
			detail(head, "Cheek", Vector3.new(0.15, 0.081, 0.061),
				CFrame.new(side * head.Size.X * 0.29, -0.11, -nose * 0.79), Color3.fromRGB(226, 132, 115), true)
		end
		detail(head, "Smile", Vector3.new(0.14, 0.06, 0.057), CFrame.new(0, -0.14, -nose * 0.93), hair, true)
		detail(head, "HairCap", Vector3.new(head.Size.X * 1.11, 0.45, head.Size.Z * 1.08), CFrame.new(0, y - 0.13, 0.05), hair, true)
		if mom then
			detail(head, "HairBun", Vector3.new(0.65, 0.57, 0.64), CFrame.new(0.1, y - 0.03, head.Size.Z * 0.55), hair, true)
			detail(head, "HairRibbon", Vector3.new(0.44, 0.17, 0.3), CFrame.new(0.1, y + 0.17, head.Size.Z * 0.43), seam, true)
		else
			detail(head, "Bandana", Vector3.new(head.Size.X * 1.15, 0.23, head.Size.Z * 1.15), CFrame.new(0, y - 0.14, 0.015), seam, true)
			detail(head, "BandanaKnot", Vector3.new(0.3, 0.21, 0.27), CFrame.new(-0.54, y - 0.14, 0.29), seam, true)
		end
	end
	local upper = model:FindFirstChild("UpperTorso")
	if upper and upper:IsA("BasePart") then
		local front = -upper.Size.Z / 2
		for _, side in { -1, 1 } do
			detail(upper, "ApronStrap", Vector3.new(0.13, upper.Size.Y * 0.72, 0.065),
				CFrame.new(side * upper.Size.X * 0.23, upper.Size.Y * 0.12, front - 0.035) * CFrame.Angles(0, 0, side * 0.12), seam, false)
		end
		detail(upper, "ApronBib", Vector3.new(upper.Size.X * 0.68, upper.Size.Y * 0.59, 0.1), CFrame.new(0, -upper.Size.Y * 0.17, front - 0.066), apron, false)
		detail(upper, "ApronBadge", Vector3.new(0.2, 0.2, 0.055), CFrame.new(0.19, -upper.Size.Y * 0.14, front - 0.13), cream, true)
	end
	local waist = model:FindFirstChild("LowerTorso")
	if waist and waist:IsA("BasePart") then
		local front = -waist.Size.Z / 2
		detail(waist, "ApronSkirt", Vector3.new(waist.Size.X * 0.93, waist.Size.Y + 0.47, 0.11), CFrame.new(0, -0.26, front - 0.075), apron, false)
		detail(waist, "ApronPocket", Vector3.new(0.58, 0.28, 0.06), CFrame.new(if mom then 0 else -0.21, -0.35, front - 0.154), seam, false)
	end
end

-- 전용 템플릿이 없으면 기본 R15 관절에 직접 만든 외형을 붙인다.
local function placeholder(kind: Kind): Model?
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = kind.skin
	desc.LeftArmColor = kind.skin
	desc.RightArmColor = kind.skin
	desc.TorsoColor = kind.shirt
	desc.LeftLegColor = kind.pants
	desc.RightLegColor = kind.pants
	local ok, model = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if not ok or not model then
		warn("[Helpers] 도우미 관절을 못 만들었어요: " .. tostring(model))
		return nil
	end
	dress(model, kind)
	return model
end

local function build(kind: Kind): Model?
	local template = ServerStorage:FindFirstChild(kind.template)
	if template and template:IsA("Model") then
		local clone = template:Clone()
		-- 가게에서 받은 모델에 스크립트가 섞여 있으면 빼고 쓴다
		for _, d in clone:GetDescendants() do
			if d:IsA("LuaSourceContainer") then
				d:Destroy()
			end
		end
		return clone
	end
	return placeholder(kind)
end

-- 이름표 (머리 위)
local function nameTag(model: Model, kind: Kind)
	local head = model:FindFirstChild("Head") :: BasePart?
	local anchor = head or model.PrimaryPart
	if not anchor then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Name = "HelperTag"
	board.Size = UDim2.fromOffset(90, 28)
	board.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0)
	board.AlwaysOnTop = false
	board.MaxDistance = 90
	board.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(253, 246, 232)
	label.TextColor3 = Color3.fromRGB(58, 36, 24)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = kind.name
	label:SetAttribute("TextEn", kind.nameEn)
	label.Parent = board
	Instance.new("UICorner", label).CornerRadius = UDim.new(0.4, 0)
	local pad = Instance.new("UIPadding", label)
	pad.PaddingTop = UDim.new(0.15, 0)
	pad.PaddingBottom = UDim.new(0.15, 0)
	board.Parent = anchor
end

-- 오른손에 쥔 나무 국자 (손 방향을 따라 움직인다)
local function ladle(model: Model)
	local hand = (model:FindFirstChild("RightHand") or model:FindFirstChild("Right Arm")) :: BasePart?
	if not hand then
		return
	end
	local wood = Color3.fromRGB(150, 98, 58)
	local stick = detail(hand, "HelperLadle", Vector3.new(0.24, 3.15, 0.24), CFrame.new(0, -1.43, 0), wood, true)
	local rim = CFrame.new(0, -1.55, 0.06) * CFrame.Angles(math.rad(16), 0, 0)
	local bowl = detail(stick, "LadleBowl", Vector3.new(0.81, 0.35, 0.74), rim, wood, true)
	detail(bowl, "LadleInterior", Vector3.new(0.64, 0.085, 0.58), CFrame.new(0, 0.14, 0), Color3.fromRGB(108, 65, 39), true)
end

-- 부지의 평상 옆에 세우고 냄비를 젓게 한다. 돌려주는 함수를 부르면 사라진다.
-- stand: 서 있을 자리(땅 높이), pot: 바라볼 냄비 위치
function Helpers.spawn(kind: Kind, stand: Vector3, pot: Vector3, parent: Instance): () -> ()
	local model = build(kind)
	if not model then
		return function() end
	end
	model.Name = "Helper_" .. kind.id
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	local root = (model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart) :: BasePart?
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = d == root
			d.CanCollide = false
		end
	end
	-- 발이 땅에 닿게: 뿌리 높이 = 엉덩이 높이 + 뿌리 반
	local lift = if humanoid and root then humanoid.HipHeight + root.Size.Y / 2 else 3
	local look = Vector3.new(pot.X, stand.Y + lift, pot.Z)
	local at = CFrame.lookAt(stand + Vector3.new(0, lift, 0), look)
	if root then
		model.PrimaryPart = root
	end
	model:PivotTo(at)
	-- 엉덩이 높이 값이 실제 몸과 다른 모델(AI로 만든 도우미 등)도 있어서, 발바닥을 재서 땅에 딱 붙인다
	local lowest = math.huge
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d ~= root then
			lowest = math.min(lowest, d.Position.Y - d.Size.Y / 2)
		end
	end
	if lowest < math.huge then
		model:PivotTo(model:GetPivot() + Vector3.new(0, stand.Y - lowest, 0))
	end
	ladle(model)
	nameTag(model, kind)
	model.Parent = parent

	-- 젓는 동작: 오른 어깨를 앞으로 들고 작은 원을 그린다 (애니메이션 에셋 없이 관절만)
	-- (요즘 기본 몸은 관절이 AnimationConstraint라 C0 대신 Transform을 바꾼다. 예전 Motor6D 몸이면 C0)
	local shoulder = model:FindFirstChild("RightShoulder", true)
	local base = if shoulder and shoulder:IsA("Motor6D") then shoulder.C0 else nil
	local alive = true
	task.spawn(function()
		local t = 0
		while alive and model.Parent do
			t += 0.1
			local swing = CFrame.Angles(math.rad(70) + math.sin(t * 4) * 0.25, math.cos(t * 4) * 0.35, 0)
			if shoulder and shoulder:IsA("AnimationConstraint") then
				shoulder.Transform = swing
			elseif shoulder and shoulder:IsA("Motor6D") and base then
				shoulder.C0 = base * swing
			end
			task.wait(0.1)
		end
	end)
	return function()
		alive = false
		model:Destroy()
	end
end

return Helpers
