--!strict
-- 엄마·친구 도우미: 혼자 장사하는 사람의 냄비를 잠깐 저어 주러 오는 NPC.
-- 모양은 ServerStorage에 HelperMom / HelperFriend 모델이 있으면 그것을 쓰고,
-- 없으면 로블록스 기본 캐릭터에 색만 입힌 임시 모습을 만든다. (언제 오는지·효과는 Main.server가 정한다)
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local Helpers = {}

export type Kind = { id: string, name: string, nameEn: string, template: string, shirt: Color3, pants: Color3, skin: Color3 }

Helpers.kinds = table.freeze({
	{ id = "mom", name = "엄마", nameEn = "Mom", template = "HelperMom", shirt = Color3.fromRGB(232, 120, 130), pants = Color3.fromRGB(90, 70, 60), skin = Color3.fromRGB(244, 205, 170) },
	{ id = "friend", name = "친구", nameEn = "Friend", template = "HelperFriend", shirt = Color3.fromRGB(90, 150, 220), pants = Color3.fromRGB(50, 60, 90), skin = Color3.fromRGB(240, 200, 160) },
} :: { Kind })

-- 임시 모습: 기본 R15 몸에 색만 (만들기 실패하면 nil)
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
		warn("[Helpers] 임시 도우미를 못 만들었어요: " .. tostring(model))
		return nil
	end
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
	local stick = Instance.new("Part")
	stick.Name = "HelperLadle"
	stick.Size = Vector3.new(0.25, 3.4, 0.25) -- 팔을 내린 자세에서 아래로 → 팔을 앞으로 들면 냄비 쪽으로
	stick.Color = Color3.fromRGB(150, 100, 60)
	stick.Material = Enum.Material.Wood
	stick.CanCollide = false
	stick.Massless = true
	stick.CFrame = hand.CFrame * CFrame.new(0, -1.6, 0)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hand
	weld.Part1 = stick
	weld.Parent = stick
	stick.Parent = model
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
