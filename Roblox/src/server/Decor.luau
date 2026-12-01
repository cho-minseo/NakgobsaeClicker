-- 내 부지 꾸미기 (서버). 놓기·치우기를 검사하고, 부지에 아이템을 세운다.
-- 꾸민 것은 환생해도 그대로 남는다 (state.decor는 환생 때 건드리지 않는다).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DecorData = require(Shared.DecorData)
local DecorModels = require(Shared.DecorModels)
local Remotes = require(Shared.Remotes)

local Decor = {}

local api

local function folderOf(plot): Folder
	local folder = plot.model:FindFirstChild("Decor") :: Folder?
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Decor"
		folder.Parent = plot.model
	end
	return folder :: Folder
end

local function spawnModel(plot, entry: DecorData.Entry, pop: boolean)
	local it = DecorData.byId[entry.id]
	local model = DecorModels.build(entry.id)
	if not it or not model then
		return
	end
	local cx, cz = DecorData.center(it, entry.x, entry.z, entry.r)
	local target = plot.origin * CFrame.new(cx, 0, cz) * CFrame.Angles(0, -entry.r * math.pi / 2, 0)
	model:SetAttribute("DecorKey", DecorData.keyOf(entry))
	model:PivotTo(target)
	model.Parent = folderOf(plot)
	if pop then
		-- 뿅 하고 커지며 나타난다
		model:ScaleTo(0.2)
		local scale = Instance.new("NumberValue")
		scale.Value = 0.2
		scale.Changed:Connect(function(v)
			if model.Parent then
				model:ScaleTo(math.max(v, 0.01))
			end
		end)
		local tween = TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Value = 1 })
		tween.Completed:Once(function()
			scale:Destroy()
		end)
		tween:Play()
	end
end

-- 부지의 꾸미기를 저장된 목록대로 다시 세운다
function Decor.load(plot, entries: { DecorData.Entry })
	folderOf(plot):ClearAllChildren()
	for _, entry in entries do
		spawnModel(plot, entry, false)
	end
end

function Decor.clear(plot)
	folderOf(plot):ClearAllChildren()
end

local function place(player: Player, session, id: any, x: any, z: any, r: any)
	if typeof(id) ~= "string" or typeof(x) ~= "number" or typeof(z) ~= "number" or typeof(r) ~= "number" then
		return
	end
	local it = DecorData.byId[id]
	local plot = api.plotOf(player)
	local state = session.state
	if not it or not plot or #state.decor >= DecorData.MaxItems then
		return
	end
	if not DecorData.unlocked(it, state.rebirths, state.found) or state.cookies < it.cost then
		return
	end
	local entry = { id = id, x = x, z = z, r = r }
	if not DecorData.canPlace(state.decor, entry) then
		return
	end
	state.cookies -= it.cost
	table.insert(state.decor, entry)
	spawnModel(plot, entry, true)
	Remotes.Purchased:FireClient(player, "decor", id)
	api.sync(player, session)
end

local function remove(player: Player, session, key: any)
	if typeof(key) ~= "string" then
		return
	end
	local plot = api.plotOf(player)
	local state = session.state
	if not plot then
		return
	end
	for i, entry in state.decor do
		if DecorData.keyOf(entry) == key then
			table.remove(state.decor, i)
			local it = DecorData.byId[entry.id]
			local refund = math.floor((if it then it.cost else 0) * DecorData.RefundRate)
			state.cookies += refund
			for _, model in folderOf(plot):GetChildren() do
				if model:GetAttribute("DecorKey") == key then
					model:Destroy()
				end
			end
			Remotes.Purchased:FireClient(player, "decorRemoved", refund)
			api.sync(player, session)
			return
		end
	end
end

-- deps = { sessionOf, sync, plotOf }
function Decor.init(deps)
	api = deps
	Remotes.Decor.OnServerEvent:Connect(function(player, action, a, b, c, d)
		local session = api.sessionOf(player)
		if not session then
			return
		end
		if action == "place" then
			place(player, session, a, b, c, d)
		elseif action == "remove" then
			remove(player, session, a)
		end
	end)
end

return Decor
