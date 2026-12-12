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

-- 부지의 꾸미기를 저장된 목록대로 다시 세운다.
-- 부지 배치가 바뀌어 지금은 놓을 수 없는 자리(새 건물 자리 등)에 있던 가구는 보관함으로 돌려준다.
function Decor.load(plot, entries: { DecorData.Entry }, bag: { [string]: number }?)
	folderOf(plot):ClearAllChildren()
	local kept = {}
	for _, entry in entries do
		local it = DecorData.byId[entry.id]
		if it and DecorData.canPlace(kept, entry) then
			table.insert(kept, entry)
		elseif it and bag and not DecorData.isBundle(it) then
			bag[it.id] = math.min(DecorData.BagMaxEach, (bag[it.id] or 0) + 1)
		end
	end
	table.clear(entries)
	for _, entry in kept do
		table.insert(entries, entry)
		spawnModel(plot, entry, false)
	end
end

function Decor.clear(plot)
	folderOf(plot):ClearAllChildren()
end

-- 가구는 가구 상점에서 사면 보관함에 들어가고, 꾸미기에서 보관함 것을 꺼내 놓는다.
-- 꾸러미(로벅스) 가구만 보관함 없이 몇 개든 놓는다.
local function place(player: Player, session, id: any, x: any, z: any, r: any, fromBag: any)
	if typeof(id) ~= "string" or typeof(x) ~= "number" or typeof(z) ~= "number" or typeof(r) ~= "number" then
		return
	end
	local it = DecorData.byId[id]
	local plot = api.plotOf(player)
	local state = session.state
	if not it or not plot or #state.decor >= DecorData.MaxItems then
		return
	end
	local bag = not DecorData.isBundle(it)
	if bag then
		if (state.decorBag[id] or 0) <= 0 then
			return
		end
	elseif not DecorData.unlocked(it, state.rebirths, state.found, session.ownedPasses) then
		return
	end
	local entry = { id = id, x = x, z = z, r = r }
	if not DecorData.canPlace(state.decor, entry) then
		return
	end
	if bag then
		local left = state.decorBag[id] - 1
		state.decorBag[id] = if left > 0 then left else nil
	end
	table.insert(state.decor, entry)
	spawnModel(plot, entry, true)
	Remotes.Purchased:FireClient(player, "decor", id, bag)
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
			-- 치운 가구는 보관함으로 돌아간다 (꾸러미 가구는 그냥 사라진다 · 언제든 다시 놓을 수 있으니까)
			local it = DecorData.byId[entry.id]
			if it and not DecorData.isBundle(it) then
				state.decorBag[it.id] = math.min(DecorData.BagMaxEach, (state.decorBag[it.id] or 0) + 1)
			end
			for _, model in folderOf(plot):GetChildren() do
				if model:GetAttribute("DecorKey") == key then
					model:Destroy()
				end
			end
			Remotes.Purchased:FireClient(player, "decorRemoved", entry.id)
			api.sync(player, session)
			return
		end
	end
end

-- 보관함의 가구를 count개 판다 (count가 "all"이면 그 가구 전부)
local function sell(player: Player, session, id: any, count: any)
	if typeof(id) ~= "string" then
		return
	end
	local it = DecorData.byId[id]
	local state = session.state
	local have = state.decorBag[id] or 0
	if not it or have <= 0 then
		return
	end
	local n = if count == "all" then have elseif typeof(count) == "number" and count == count then math.clamp(math.floor(count), 1, have) else 1
	local amount = DecorData.sellValue(it) * n
	state.decorBag[id] = if have - n > 0 then have - n else nil
	api.earn(session, amount)
	Remotes.Purchased:FireClient(player, "decorSold", amount)
	api.sync(player, session)
end

-- 가구 상점: 낙곱새를 내고 보관함에 하나 넣는다
local function buy(player: Player, session, id: any)
	if typeof(id) ~= "string" then
		return
	end
	local it = DecorData.byId[id]
	local state = session.state
	if not it or DecorData.isBundle(it) or not DecorData.unlocked(it, state.rebirths, state.found, session.ownedPasses) then
		return
	end
	if state.cookies < it.cost or (state.decorBag[id] or 0) >= DecorData.BagMaxEach then
		return
	end
	state.cookies -= it.cost
	state.decorBag[id] = (state.decorBag[id] or 0) + 1
	Remotes.Purchased:FireClient(player, "decorBought", id)
	api.sync(player, session)
end

-- deps = { sessionOf, sync, plotOf, sellBase, earn }
function Decor.init(deps)
	api = deps
	DecorModels.prepareAssets()
	Remotes.Decor.OnServerEvent:Connect(function(player, action, a, b, c, d, e)
		local session = api.sessionOf(player)
		if not session then
			return
		end
		if action == "place" then
			place(player, session, a, b, c, d, e)
		elseif action == "buy" then
			buy(player, session, a)
		elseif action == "sell" then
			sell(player, session, a, b)
		elseif action == "remove" then
			remove(player, session, a)
		end
	end)
end

return Decor
