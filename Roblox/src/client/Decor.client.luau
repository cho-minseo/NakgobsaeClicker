-- 내 부지 꾸미기 · 가구 상점 (내 화면). 「꾸미기」 버튼이나 B키, 「가구 상점」 버튼으로 켠다.
-- 가구 상점: 낙곱새로 가구를 사면 보관함에 들어간다.
-- 꾸미기: 보관함 가구(와 산 꾸러미 가구)를 고르면 반투명 미리보기가 마우스를 따라온다. 초록이면 놓을 수 있는 자리.
--  PC: 누르면 놓기, R 돌리기, X 치우기 모드, B 끝내기
--  휴대폰: 땅을 톡 누르면 미리보기가 그 자리로, 「놓기」 버튼으로 놓는다. 치우기 모드에서는 누른 것을 치운다.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DecorData = require(Shared.DecorData)
local DecorModels = require(Shared.DecorModels)
local Format = require(Shared.Format)
local Remotes = require(Shared.Remotes)
local Passes = require(Shared.Passes)
local MarketplaceService = game:GetService("MarketplaceService")

local player = Players.LocalPlayer
local T = Format.t

local C = {
	cream = Color3.fromRGB(253, 246, 232),
	creamDark = Color3.fromRGB(232, 214, 186),
	ink = Color3.fromRGB(58, 36, 24),
	inkSoft = Color3.fromRGB(130, 104, 84),
	red = Color3.fromRGB(226, 64, 42),
	redDark = Color3.fromRGB(168, 41, 26),
	shadow = Color3.fromRGB(176, 140, 104),
	ok = Color3.fromRGB(90, 200, 90),
	bad = Color3.fromRGB(230, 60, 50),
	-- 꾸러미(로벅스) 가구는 금빛으로 구분한다
	gold = Color3.fromRGB(255, 232, 176),
	goldDark = Color3.fromRGB(214, 130, 20),
	goldInk = Color3.fromRGB(150, 84, 0),
}
local TITLE_FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local BODY_FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)

local function make(className: string, props, children: { Instance }?): any
	local inst = Instance.new(className)
	for k, v in props do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	for _, child in children or {} do
		child.Parent = inst
	end
	inst.Parent = props.Parent
	return inst
end

local function corner(radius: number): UICorner
	return make("UICorner", { CornerRadius = UDim.new(0, radius) })
end

local function button(props): TextButton
	return make("TextButton", {
		Name = props.Name,
		Size = props.Size,
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		BackgroundColor3 = C.creamDark,
		FontFace = TITLE_FONT,
		TextSize = props.TextSize or 16,
		TextColor3 = C.ink,
		Text = props.Text,
		AutoButtonColor = false,
		LayoutOrder = props.LayoutOrder or 0,
		Parent = props.Parent,
	}, { corner(10) })
end

-- ---------------------------------------------------------------- 상태
local state = nil -- 서버가 보낸 내 진행 (낙곱새, 환생, 도감, 꾸미기 목록)
local decorating = false
local mode = "place" -- "place" 꾸미기 · "shop" 가구 상점
local category = "bag"
local selected: string? = nil
local selectedFromBag = false -- 고른 것이 보관함 가구인지 (놓을 때 값을 안 낸다)
local soldText: string? = nil -- 방금 판 금액 (아래 줄에 잠깐 보여 준다)
local soldSerial = 0
local rotation = 0
local removing = false
local touchMode = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local pointer: Vector2? = nil -- 휴대폰: 마지막으로 누른 화면 위치

local ghost: Model? = nil
local ghostHighlight: Highlight? = nil
local current: DecorData.Entry? = nil -- 지금 미리보기 자리
local currentValid = false
local hoverKey: string? = nil
local hoverHighlight = make("Highlight", {
	Name = "DecorRemoveHover",
	FillColor = C.bad,
	OutlineColor = C.bad,
	FillTransparency = 0.5,
	DepthMode = Enum.HighlightDepthMode.Occluded,
	Enabled = false,
	Parent = workspace,
})

-- ---------------------------------------------------------------- 화면
local gui = make("ScreenGui", {
	Name = "DecorHud",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	DisplayOrder = 3,
	Enabled = false,
	Parent = player:WaitForChild("PlayerGui"),
})

local BAR_W, BAR_H = 800, 214
local barHolder = make("Frame", {
	Name = "Bar",
	Size = UDim2.fromOffset(BAR_W, BAR_H),
	Position = UDim2.new(0.5, 0, 1, -12),
	AnchorPoint = Vector2.new(0.5, 1),
	BackgroundColor3 = C.shadow,
	Parent = gui,
}, { corner(16) })
local barScale = make("UIScale", { Parent = barHolder })
local bar = make("Frame", { Name = "Face", Size = UDim2.new(1, 0, 1, -6), BackgroundColor3 = C.cream, Parent = barHolder }, { corner(16) })
make("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = bar })

-- 위 줄: 분류 탭 (왼쪽) · 도구 (오른쪽)
local tabsRow = make("Frame", { Name = "Tabs", BackgroundTransparency = 1, Size = UDim2.new(0.6, 0, 0, 36), Parent = bar })
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tabsRow })
local tabButtons: { [string]: TextButton } = {}
-- 꾸러미 탭(로벅스)은 게임패스 번호가 정해져야 보인다 (Studio에서는 늘 보임)
local function bundleShown(passName: string?): boolean
	if not passName then
		return true
	end
	local pass = (Passes :: any)[passName]
	return pass ~= nil and (pass.id ~= 0 or RunService:IsStudio())
end
local bundleTab: { [string]: boolean } = {}
for k, cat in DecorData.categories do
	if bundleShown((cat :: any).pass) then
		tabButtons[cat.id] = button({ Name = "Tab_" .. cat.id, Size = UDim2.fromOffset(80, 36), Text = T(cat.name, cat.nameEn), TextSize = 15, LayoutOrder = k + 1, Parent = tabsRow })
		bundleTab[cat.id] = (cat :: any).pass ~= nil
	end
end
-- 보관함: 상점에서 산 가구 · 가구 선물로 받은 가구 (꾸미기 맨 앞 탭)
local BAG = "bag"
tabButtons[BAG] = button({ Name = "Tab_bag", Size = UDim2.fromOffset(80, 36), Text = T("보관함", "Storage"), TextSize = 15, LayoutOrder = 1, Parent = tabsRow })

-- 탭이 이 모드에서 보이는지 (꾸미기: 보관함 + 꾸러미 · 상점: 일반 분류 + 꾸러미)
local function tabInMode(id: string): boolean
	if id == BAG then
		return mode == "place"
	end
	return mode == "shop" or bundleTab[id] == true
end

local toolsRow = make("Frame", { Name = "Tools", BackgroundTransparency = 1, Size = UDim2.new(0.4, 0, 0, 36), Position = UDim2.fromScale(1, 0), AnchorPoint = Vector2.new(1, 0), Parent = bar })
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = toolsRow })
local placeButton = button({ Name = "Place", Size = UDim2.fromOffset(70, 36), Text = T("놓기", "Place"), LayoutOrder = 1, Parent = toolsRow })
placeButton.Visible = touchMode
local rotateButton = button({ Name = "Rotate", Size = UDim2.fromOffset(84, 36), Text = if touchMode then T("돌리기", "Rotate") else T("돌리기 R", "Rotate R"), LayoutOrder = 2, Parent = toolsRow })
local removeButton = button({ Name = "Remove", Size = UDim2.fromOffset(84, 36), Text = if touchMode then T("치우기", "Remove") else T("치우기 X", "Remove X"), LayoutOrder = 3, Parent = toolsRow })
-- 꾸미기 <-> 가구 상점 오가기
local switchButton = button({ Name = "Switch", Size = UDim2.fromOffset(84, 36), Text = "", LayoutOrder = 4, Parent = toolsRow })
local doneButton = button({ Name = "Done", Size = UDim2.fromOffset(84, 36), Text = if touchMode then T("끝내기", "Done") else T("끝내기 B", "Done B"), LayoutOrder = 5, Parent = toolsRow })

-- 가운데: 아이템 카드 (옆으로 넘긴다)
local cards = make("ScrollingFrame", {
	Name = "Items",
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 114),
	Position = UDim2.fromOffset(0, 44),
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.X,
	ScrollingDirection = Enum.ScrollingDirection.X,
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = C.shadow,
	BorderSizePixel = 0,
	Parent = bar,
})
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = cards })
make("UIPadding", { PaddingBottom = UDim.new(0, 6), Parent = cards })

-- 아래 줄: 안내 · 가진 낙곱새 · 개수
local hint = make("TextLabel", {
	Name = "Hint",
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 22),
	Position = UDim2.new(0, 0, 1, 0),
	AnchorPoint = Vector2.new(0, 1),
	FontFace = BODY_FONT,
	TextSize = 15,
	TextColor3 = C.inkSoft,
	TextXAlignment = Enum.TextXAlignment.Left,
	RichText = true,
	Text = "",
	Parent = bar,
})

type Card = { button: TextButton, stroke: UIStroke, edge: UIStroke, price: TextLabel, info: TextLabel, item: DecorData.Item, sell: TextButton? }

local function bagCount(id: string): number
	return if state and state.decorBag then (state.decorBag[id] or 0) else 0
end

-- 보관함 카드 목록이 바뀌었는지 보는 표시 (가진 가구 id들)
local function bagSignature(): string
	local ids = {}
	for _, it in DecorData.items do
		if bagCount(it.id) > 0 then
			table.insert(ids, it.id)
		end
	end
	return table.concat(ids, ",")
end
local builtBag = ""
local emptyLabel: TextLabel? = nil
local cardList: { Card } = {}

local function unlockedOf(it: DecorData.Item): (boolean, string)
	if not state then
		return false, ""
	end
	local ok, ko, en = DecorData.unlocked(it, state.rebirths or 0, state.found or {}, state.ownedPasses)
	return ok, T(ko, en)
end

local function canAfford(it: DecorData.Item): boolean
	return state ~= nil and (state.cookies or 0) >= it.cost
end

local function decorCount(): number
	return if state and state.decor then #state.decor else 0
end

local function refreshCards()
	for _, c in cardList do
		local it = c.item
		local isSelected = selected == it.id and not removing
		c.stroke.Enabled = isSelected
		if c.sell then
			local rarity = DecorData.rarityOf(it)
			c.button.BackgroundColor3 = C.cream
			c.price.Text = string.format('<font color="#%s">%s</font>  ×%d', rarity.color:ToHex(), T(rarity.name, rarity.nameEn), bagCount(it.id))
			c.price.TextColor3 = C.ink
			c.sell.Text = T("팔기 +", "Sell +") .. Format.number(DecorData.sellValue(it), true)
			continue
		end
		local unlocked, need = unlockedOf(it)
		local passName = it.unlock and it.unlock.pass
		if passName then
			-- 꾸러미 가구: 금빛 카드
			c.button.BackgroundColor3 = C.gold
			c.edge.Color = C.goldDark
			if not unlocked then
				c.price.Text = T("꾸러미 ", "Bundle ") .. tostring(((Passes :: any)[passName] or { price = 0 }).price) .. " R$"
			elseif mode == "shop" then
				c.price.Text = T("가짐 · 꾸미기에서 놓기", "Owned · place it")
			else
				c.price.Text = T("공짜로 놓기", "Place free")
			end
			c.price.TextColor3 = C.goldInk
			continue
		end
		local have = bagCount(it.id)
		c.info.Text = string.format(T("%d×%d칸", "%d×%d"), it.w, it.d) .. (if have > 0 then T("  ·  가짐 ", "  ·  have ") .. have else "")
		c.button.BackgroundColor3 = if unlocked then C.cream else C.creamDark
		if not unlocked then
			c.price.Text = need
			c.price.TextColor3 = C.inkSoft
		else
			c.price.Text = Format.number(it.cost) .. " " .. T("낙곱새", "stew")
			-- 살 수 있을 때만 고추장 빨강
			c.price.TextColor3 = if canAfford(it) then C.red else C.inkSoft
		end
	end
	for id, b in tabButtons do
		b.Visible = tabInMode(id)
		local on = id == category
		if bundleTab[id] then
			b.BackgroundColor3 = if on then C.goldDark else C.gold
			b.TextColor3 = if on then C.cream else C.goldInk
		else
			b.BackgroundColor3 = if on then C.red else C.creamDark
			b.TextColor3 = if on then C.cream else C.ink
		end
	end
	local shop = mode == "shop"
	rotateButton.Visible = not shop
	removeButton.Visible = not shop
	placeButton.Visible = touchMode and not shop
	switchButton.Text = if shop then T("꾸미기", "Decorate") else T("가구 상점", "Shop")
	removeButton.BackgroundColor3 = if removing then C.red else C.creamDark
	removeButton.TextColor3 = if removing then C.cream else C.ink
	placeButton.BackgroundColor3 = if currentValid and not removing then C.red else C.creamDark
	placeButton.TextColor3 = if currentValid and not removing then C.cream else C.inkSoft

	local cookies = if state then Format.number(state.cookies or 0) else "0"
	local count = string.format("%d/%d", decorCount(), DecorData.MaxItems)
	local line
	if removing then
		line = if touchMode then T("치울 것을 누르면 보관함으로 돌아가요", "Tap an item to put it back in storage") else T("치울 것을 누르면 보관함으로 돌아가요", "Click an item to put it back in storage")
	elseif soldText then
		line = soldText
	elseif shop then
		line = T("사면 보관함에 들어가요 · 「꾸미기」에서 놓아요", "Bought items go to storage · place them in Decorate")
	elseif selected then
		line = if touchMode then T("땅을 눌러 자리를 고르고 「놓기」", "Tap the ground, then Place") else T("초록일 때 누르면 놓아요 · R 돌리기", "Click when green to place · R rotate")
	elseif category == BAG then
		line = T("가진 가구를 골라 놓아요 · 팔면 상점 값의 절반", "Pick one to place · sells for half price")
	else
		line = T("꾸러미 가구는 몇 개든 공짜로 놓아요", "Bundle items are free to place, any number")
	end
	hint.Text = line .. '   ·   <font color="#3A2418">' .. T("가진 낙곱새 ", "Stew ") .. cookies .. '</font>   ·   ' .. T("꾸민 것 ", "Placed ") .. count
end

local function buildCards()
	for _, c in cardList do
		c.button:Destroy()
	end
	table.clear(cardList)
	if emptyLabel then
		emptyLabel:Destroy()
		emptyLabel = nil
	end
	local inBag = category == BAG
	builtBag = bagSignature()
	if inBag and builtBag == "" then
		emptyLabel = make("TextLabel", { Name = "Empty", BackgroundTransparency = 1, Size = UDim2.fromOffset(600, 100), FontFace = BODY_FONT, TextSize = 16, TextColor3 = C.inkSoft, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, Text = T("아직 비어 있어요. 「가구 상점」에서 사거나, 15분마다 열리는 가구 선물 시간에 상자를 열면 여기 모여요.", "Empty for now. Buy furniture in the Shop, or open gift boxes during furniture gift time (every 15 min)."), Parent = cards })
	end
	local order = 0
	for _, it in DecorData.items do
		if (inBag and bagCount(it.id) <= 0) or (not inBag and it.category ~= category) then
			continue
		end
		local bundle = DecorData.isBundle(it)
		order += 1
		local b = make("TextButton", {
			Name = it.id,
			Size = UDim2.fromOffset(150, 104),
			BackgroundColor3 = C.cream,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = order,
			Parent = cards,
		}, { corner(12) })
		local edge = make("UIStroke", { Color = C.shadow, Thickness = if bundle then 2.5 else 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Name = "Edge", Parent = b })
		local stroke = make("UIStroke", { Color = C.red, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Enabled = false, Parent = b })
		make("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -16, 0, 28), Position = UDim2.fromOffset(8, 8), FontFace = BODY_FONT, TextSize = 18, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Left, TextScaled = false, TextTruncate = Enum.TextTruncate.AtEnd, Text = T(it.name, it.nameEn), Parent = b })
		if bundle then
			-- 꾸러미 표: 오른쪽 위 작은 금빛 띠
			make("TextLabel", { Name = "Badge", Size = UDim2.fromOffset(46, 20), Position = UDim2.new(1, -6, 0, 6), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = C.goldDark, FontFace = BODY_FONT, TextSize = 12, TextColor3 = C.cream, Text = T("꾸러미", "Bundle"), Parent = b }, { corner(6) })
		end
		local info = make("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -16, 0, 20), Position = UDim2.fromOffset(8, 40), Visible = not inBag, FontFace = BODY_FONT, TextSize = 14, TextColor3 = if bundle then C.goldInk else C.inkSoft, TextXAlignment = Enum.TextXAlignment.Left, Text = string.format(T("%d×%d칸", "%d×%d"), it.w, it.d), Parent = b })
		local price = make("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 68), FontFace = BODY_FONT, TextSize = 16, TextColor3 = C.red, TextXAlignment = Enum.TextXAlignment.Left, RichText = true, Text = "", Parent = b })
		local sell: TextButton? = nil
		if inBag then
			-- 보관함 카드: 둘째 줄에 등급·개수, 아래에 팔기(1개) · 모두(전부) 버튼
			price.Position = UDim2.fromOffset(8, 40)
			sell = make("TextButton", { Name = "Sell", Size = UDim2.fromOffset(88, 28), Position = UDim2.fromOffset(8, 68), BackgroundColor3 = C.red, FontFace = BODY_FONT, TextSize = 13, TextColor3 = C.cream, Text = "", AutoButtonColor = true, Parent = b }, { corner(8) })
			local all = make("TextButton", { Name = "SellAll", Size = UDim2.fromOffset(42, 28), Position = UDim2.fromOffset(100, 68), BackgroundColor3 = C.redDark, FontFace = BODY_FONT, TextSize = 13, TextColor3 = C.cream, Text = T("모두", "All"), AutoButtonColor = true, Parent = b }, { corner(8) })
			;(sell :: TextButton).MouseButton1Click:Connect(function()
				Remotes.Decor:FireServer("sell", it.id, 1)
			end)
			all.MouseButton1Click:Connect(function()
				Remotes.Decor:FireServer("sell", it.id, "all")
			end)
		end
		local card: Card = { button = b, stroke = stroke, edge = edge, price = price, info = info, item = it, sell = sell }
		table.insert(cardList, card)
	end
	cards.CanvasPosition = Vector2.zero
end

-- ---------------------------------------------------------------- 부지 · 미리보기
local function myPlot(): Model?
	local index = player:GetAttribute("PlotIndex")
	local plots = workspace:FindFirstChild("Plots")
	return if index and plots then plots:FindFirstChild("Plot" .. index) :: Model? else nil
end

local function clearGhost()
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	ghostHighlight = nil
	current = nil
	currentValid = false
end

local function makeGhost(id: string)
	clearGhost()
	local model = DecorModels.build(id)
	if not model then
		return
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			d.Transparency = 0.35 + d.Transparency * 0.65
			if d:IsA("Seat") then
				d.Disabled = true
			end
		elseif d:IsA("Light") or d:IsA("ParticleEmitter") or d:IsA("SurfaceGui") then
			(d :: any).Enabled = false
		end
	end
	model.Name = "DecorGhost"
	ghostHighlight = make("Highlight", {
		FillTransparency = 0.6,
		OutlineTransparency = 0.1,
		DepthMode = Enum.HighlightDepthMode.Occluded,
		Parent = model,
	})
	ghost = model
end

local function pointerRay(): Ray?
	local camera = workspace.CurrentCamera
	local at = if touchMode then pointer else UserInputService:GetMouseLocation()
	if not camera or not at then
		return nil
	end
	-- 마우스 좌표(GetMouseLocation)는 위쪽 막대까지 포함하고, 터치 좌표는 뺀 값이다
	if touchMode then
		return camera:ScreenPointToRay(at.X, at.Y)
	end
	return camera:ViewportPointToRay(at.X, at.Y)
end

local function castInto(targets: { Instance }): RaycastResult?
	local ray = pointerRay()
	if not ray then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = targets
	return workspace:Raycast(ray.Origin, ray.Direction * 600, params)
end

local function updateGhost()
	local plot = myPlot()
	local origin = plot and plot:GetAttribute("Origin")
	local ground = plot and plot:FindFirstChild("Ground")
	local it = selected and DecorData.byId[selected]
	if not ghost or not it or typeof(origin) ~= "CFrame" or not ground or removing then
		if ghost then
			ghost.Parent = nil
		end
		current = nil
		currentValid = false
		return
	end
	local hit = castInto({ ground })
	if not hit then
		ghost.Parent = nil
		current = nil
		currentValid = false
		return
	end
	local localPos = origin:PointToObjectSpace(hit.Position)
	local x, z = DecorData.snap(it, localPos.X, localPos.Z, rotation)
	local entry = { id = it.id, x = x, z = z, r = rotation }
	local cx, cz = DecorData.center(it, x, z, rotation)
	ghost:PivotTo(origin * CFrame.new(cx, 0, cz) * CFrame.Angles(0, -rotation * math.pi / 2, 0))
	ghost.Parent = workspace
	local unlocked = unlockedOf(it)
	currentValid = state ~= nil
		and (if selectedFromBag then bagCount(it.id) > 0 else unlocked and canAfford(it))
		and decorCount() < DecorData.MaxItems
		and DecorData.canPlace(state.decor or {}, entry)
	current = entry
	if ghostHighlight then
		ghostHighlight.FillColor = if currentValid then C.ok else C.bad
		ghostHighlight.OutlineColor = if currentValid then C.ok else C.bad
	end
end

local function updateHover()
	hoverKey = nil
	local plot = myPlot()
	local folder = plot and plot:FindFirstChild("Decor")
	if removing and folder then
		local hit = castInto({ folder })
		local inst = hit and hit.Instance
		while inst and inst.Parent ~= folder do
			inst = inst.Parent
		end
		if inst then
			hoverKey = inst:GetAttribute("DecorKey")
			hoverHighlight.Adornee = inst
		end
	end
	hoverHighlight.Enabled = hoverKey ~= nil
end

-- ---------------------------------------------------------------- 동작
local function showNote(textValue: string, seconds: number)
	soldSerial += 1
	local serial = soldSerial
	soldText = textValue
	refreshCards()
	task.delay(seconds, function()
		if soldSerial == serial then
			soldText = nil
			refreshCards()
		end
	end)
end

local setMode: (string, string?) -> ()

local function chooseItem(id: string)
	local it = DecorData.byId[id]
	local fromBag = category == BAG
	if it and mode == "shop" and not DecorData.isBundle(it) then
		-- 가구 상점: 하나 사서 보관함에 넣는다
		local ok, need = unlockedOf(it)
		if not ok then
			showNote(need, 2)
		elseif not canAfford(it) then
			showNote(T("낙곱새가 모자라요", "Not enough stew"), 2)
		else
			Remotes.Decor:FireServer("buy", id)
		end
		return
	end
	if it and mode == "shop" and DecorData.isBundle(it) and unlockedOf(it) then
		-- 이미 산 꾸러미: 꾸미기의 그 탭으로
		setMode("place", it.category)
		return
	end
	if it and not fromBag and not unlockedOf(it) and it.unlock and it.unlock.pass then
		-- 아직 안 산 꾸러미 가구: 꾸러미(게임패스) 사기
		local pass = (Passes :: any)[it.unlock.pass]
		if pass and pass.id ~= 0 then
			MarketplaceService:PromptGamePassPurchase(player, pass.id)
		else
			showNote(T("꾸러미 게임패스 번호가 아직 없어요 (Passes.luau)", "Bundle pass id not set yet (Passes.luau)"), 3)
		end
		return
	end
	if not it or (if fromBag then bagCount(id) <= 0 else not unlockedOf(it)) then
		return
	end
	removing = false
	if selected == id and selectedFromBag == fromBag then
		-- 같은 걸 다시 누르면 내려놓기
		selected = nil
		clearGhost()
	else
		selected = id
		selectedFromBag = fromBag
		makeGhost(id)
	end
	refreshCards()
end

local function rotate()
	rotation = (rotation + 1) % 4
end

local function setRemoving(on: boolean)
	removing = on
	if on then
		selected = nil
		clearGhost()
	end
	refreshCards()
end

local function act()
	if removing then
		if hoverKey then
			Remotes.Decor:FireServer("remove", hoverKey)
		end
	elseif current and currentValid then
		Remotes.Decor:FireServer("place", current.id, current.x, current.z, current.r)
	end
end

local function fitBar()
	local size = gui.AbsoluteSize
	if size.X < 1 then
		return
	end
	-- 휴대폰은 아래 왼쪽이 이동 조이스틱이라 위쪽에 둔다
	if touchMode or size.X < 900 or size.Y < 520 then
		barScale.Scale = math.min(1, (size.X - 20) / BAR_W, (size.Y * 0.4) / BAR_H)
		barHolder.AnchorPoint = Vector2.new(0.5, 0)
		barHolder.Position = UDim2.new(0.5, 0, 0, 6)
	else
		-- PC: 왼쪽 아래 낙곱새 카드(폭 340)를 피해서 오른쪽 아래 (꾸미는 동안 상점은 닫혀 있다)
		barScale.Scale = math.min(1, (size.X - 380) / BAR_W, (size.Y * 0.4) / BAR_H)
		barHolder.AnchorPoint = Vector2.new(1, 1)
		barHolder.Position = UDim2.new(1, -14, 1, -12)
	end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitBar)

local function setDecorating(on: boolean)
	if decorating == on then
		return
	end
	decorating = on
	gui.Enabled = on
	if on then
		mode = if player:GetAttribute("DecorMode") == "shop" then "shop" else "place"
		category = if mode == "shop" then DecorData.categories[1].id else BAG
		fitBar()
		buildCards()
		refreshCards()
	else
		selected = nil
		removing = false
		clearGhost()
		hoverKey = nil
		hoverHighlight.Enabled = false
	end
	if (player:GetAttribute("Decorating") == true) ~= on then
		player:SetAttribute("Decorating", on)
	end
end

-- 열린 채로 꾸미기 <-> 상점 바꾸기 (cat: 그 모드에서 열 탭)
setMode = function(newMode: string, cat: string?)
	mode = newMode
	player:SetAttribute("DecorMode", newMode)
	category = cat or (if newMode == "shop" then DecorData.categories[1].id else BAG)
	selected = nil
	removing = false
	clearGhost()
	buildCards()
	refreshCards()
end
switchButton.MouseButton1Click:Connect(function()
	setMode(if mode == "shop" then "place" else "shop")
end)
player:GetAttributeChangedSignal("DecorMode"):Connect(function()
	local want = if player:GetAttribute("DecorMode") == "shop" then "shop" else "place"
	if decorating and want ~= mode then
		setMode(want)
	end
end)

player:GetAttributeChangedSignal("Decorating"):Connect(function()
	setDecorating(player:GetAttribute("Decorating") == true)
end)

for id, b in tabButtons do
	b.MouseButton1Click:Connect(function()
		category = id
		if selected then
			-- 탭을 바꾸면 고른 것을 내려놓는다 (보관함 가구를 상점 값으로 놓거나, 그 반대가 되지 않게)
			selected = nil
			clearGhost()
		end
		buildCards()
		refreshCards()
	end)
end
cards.ChildAdded:Connect(function(child)
	if child:IsA("TextButton") then
		child.MouseButton1Click:Connect(function()
			chooseItem(child.Name)
		end)
	end
end)
rotateButton.MouseButton1Click:Connect(rotate)
removeButton.MouseButton1Click:Connect(function()
	setRemoving(not removing)
end)
doneButton.MouseButton1Click:Connect(function()
	setDecorating(false)
end)
placeButton.MouseButton1Click:Connect(act)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.B then
		if not decorating then
			player:SetAttribute("DecorMode", "place")
		end
		setDecorating(not decorating)
		return
	end
	if not decorating then
		return
	end
	if mode == "shop" then
		return
	end
	if input.KeyCode == Enum.KeyCode.R then
		rotate()
	elseif input.KeyCode == Enum.KeyCode.X then
		setRemoving(not removing)
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 and not touchMode then
		act()
	end
end)

-- 휴대폰: 땅을 톡 누르면 미리보기를 거기로 옮긴다 (치우기 모드면 바로 치운다)
UserInputService.TouchTap:Connect(function(positions, processed)
	if processed or not decorating or not touchMode or #positions == 0 then
		return
	end
	local p = positions[1]
	pointer = Vector2.new(p.X, p.Y)
	if removing then
		updateHover()
		act()
	end
end)

RunService.RenderStepped:Connect(function()
	if not decorating then
		return
	end
	updateGhost()
	updateHover()
end)

Remotes.State.OnClientEvent:Connect(function(snapshot)
	state = snapshot
	if decorating then
		-- 보관함 가구가 새로 생기거나 다 떨어지면 카드를 다시 만든다
		if category == BAG and bagSignature() ~= builtBag then
			if selected and selectedFromBag and bagCount(selected) <= 0 then
				selected = nil
				clearGhost()
			end
			buildCards()
		end
		refreshCards()
	end
end)

-- 놓은 직후 상태가 오기 전에도 같은 자리에 또 놓지 않게 잠깐 빨갛게
Remotes.Purchased.OnClientEvent:Connect(function(kind, detail, fromBag)
	if kind == "decor" and state and current then
		table.insert(state.decor, current)
		if fromBag and state.decorBag then
			state.decorBag[current.id] = math.max(0, (state.decorBag[current.id] or 0) - 1)
		end
		refreshCards()
	elseif kind == "decorBought" and typeof(detail) == "string" then
		local it = DecorData.byId[detail]
		if it then
			showNote('<font color="#E2402A">' .. T(it.name, it.nameEn) .. "</font> " .. T("보관함에 넣었어요 · 「꾸미기」에서 놓아요", "added to storage · place it in Decorate"), 2.5)
		end
	elseif kind == "decorSold" and typeof(detail) == "number" then
		showNote('<font color="#E2402A">+' .. Format.number(detail, true) .. "</font> " .. T("낙곱새로 팔았어요", "stew from the sale"), 2.5)
	end
end)
