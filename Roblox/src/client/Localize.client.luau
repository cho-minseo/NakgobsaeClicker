-- 영어 화면: 서버가 세상에 적은 글씨(간판·문·이름표·순위표·뜰채)를 내 화면에서만 영어로 바꿔 보여 준다.
-- 서버는 한국어로 적고 영어 문구를 속성으로 붙여 둔다:
--   TextLabel의 TextEn · ProximityPrompt의 ActionTextEn/ObjectTextEn · Tool의 NameEn/ToolTipEn
--   순위표 낙곱새(StringValue)의 Amount (숫자) → 영어 단위(million·billion)로 다시 적는다
-- 한국어 화면이면 아무것도 하지 않는다. 내 화면의 상점·도감 같은 글씨는 Main.client가 처음부터 언어에 맞게 만든다.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Format = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Format"))

if not Format.isEnglish() then
	return
end

local player = Players.LocalPlayer

-- 서버가 Text를 다시 쓰면(복제) 곧바로 영어로 되돌린다
local function watchLabel(label: TextLabel)
	local function apply()
		local en = label:GetAttribute("TextEn")
		if typeof(en) == "string" and en ~= "" and label.Text ~= en then
			label.Text = en
		end
	end
	label:GetAttributeChangedSignal("TextEn"):Connect(apply)
	label:GetPropertyChangedSignal("Text"):Connect(apply)
	apply()
end

local function watchPrompt(prompt: ProximityPrompt)
	local action, object = prompt:GetAttribute("ActionTextEn"), prompt:GetAttribute("ObjectTextEn")
	if typeof(action) == "string" then
		prompt.ActionText = action
	end
	if typeof(object) == "string" then
		prompt.ObjectText = object
	end
end

local function watchTool(tool: Tool)
	local function apply()
		local name, tip = tool:GetAttribute("NameEn"), tool:GetAttribute("ToolTipEn")
		if typeof(name) == "string" and tool.Name ~= name then
			tool.Name = name
		end
		if typeof(tip) == "string" and tool.ToolTip ~= tip then
			tool.ToolTip = tip
		end
	end
	tool:GetAttributeChangedSignal("ToolTipEn"):Connect(apply)
	apply()
end

local watched = setmetatable({}, { __mode = "k" })
local function consider(inst: Instance)
	if watched[inst] then
		return
	end
	if (inst:IsA("TextLabel") or inst:IsA("TextButton")) and inst:GetAttribute("TextEn") ~= nil then
		watched[inst] = true
		watchLabel(inst :: TextLabel)
	elseif inst:IsA("ProximityPrompt") and inst:GetAttribute("ActionTextEn") ~= nil then
		watched[inst] = true
		watchPrompt(inst)
	elseif inst:IsA("Tool") and inst:GetAttribute("NameEn") ~= nil then
		watched[inst] = true
		watchTool(inst)
	end
end

-- 글씨 칸이 먼저 생기고 TextEn이 나중에 붙는 경우도 있어서, 속성이 붙을 때도 다시 본다
local function hook(inst: Instance)
	consider(inst)
	if inst:IsA("TextLabel") or inst:IsA("TextButton") then
		inst:GetAttributeChangedSignal("TextEn"):Connect(function()
			consider(inst)
		end)
	end
end

for _, inst in workspace:GetDescendants() do
	hook(inst)
end
workspace.DescendantAdded:Connect(hook)

local backpack = player:WaitForChild("Backpack")
for _, inst in backpack:GetChildren() do
	hook(inst)
end
backpack.ChildAdded:Connect(hook)
player.ChildAdded:Connect(function(child)
	if child:IsA("Backpack") then
		for _, inst in child:GetChildren() do
			hook(inst)
		end
		child.ChildAdded:Connect(hook)
	end
end)

-- ---------------------------------------------------------------- 순위표
-- 칸 이름은 서버와 같아야 서버가 값을 넣을 수 있으므로, 이름은 서버 것 그대로 두고 내 화면에서만 바꾼다.
local STAT_NAMES = { ["낙곱새"] = "Stew", ["환생"] = "Rebirths" }

local function watchStat(stat: Instance)
	local en = STAT_NAMES[stat.Name]
	if not en then
		return
	end
	stat.Name = en
	if stat:IsA("StringValue") then
		local function apply()
			local amount = stat:GetAttribute("Amount")
			if typeof(amount) == "number" then
				local text = Format.number(amount)
				if stat.Value ~= text then
					stat.Value = text
				end
			end
		end
		stat:GetAttributeChangedSignal("Amount"):Connect(apply)
		stat:GetPropertyChangedSignal("Value"):Connect(apply)
		apply()
	end
end

local function watchPlayer(other: Player)
	local function onStats(stats: Instance)
		for _, stat in stats:GetChildren() do
			watchStat(stat)
		end
		stats.ChildAdded:Connect(watchStat)
	end
	local stats = other:FindFirstChild("leaderstats")
	if stats then
		onStats(stats)
	end
	other.ChildAdded:Connect(function(child)
		if child.Name == "leaderstats" then
			onStats(child)
		end
	end)
end

for _, other in Players:GetPlayers() do
	watchPlayer(other)
end
Players.PlayerAdded:Connect(watchPlayer)
