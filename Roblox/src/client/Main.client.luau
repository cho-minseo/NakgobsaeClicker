-- 내 화면: 위쪽 낙곱새 카드, 오른쪽 상점(건물·업그레이드), 냄비 클릭 연출.
-- 디자인은 Unity판 "동네 평상"과 같다: 크림색 카드 + 아래 두꺼운 그림자, 갈색 글씨, 살 수 있는 것만 고추장 빨강, 아이콘 없음.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared.GameData)
local Economy = require(Shared.Economy)
local Format = require(Shared.Format)
local Remotes = require(Shared.Remotes)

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
}
local TITLE_FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local BODY_FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)

-- ---------------------------------------------------------------- 상태 (서버가 보내 준 값 + 그 사이 예측)

local state = nil
local cookiesShown = 0
local buyAmount = 1
local tab = "building"

-- ---------------------------------------------------------------- UI 만들기 도우미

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

-- 크림 카드 + 아래쪽 두꺼운 그림자 (평상 느낌)
local function card(props): Frame
	local depth = props.Depth or 5
	local holder = make("Frame", {
		Name = props.Name or "Card",
		Size = props.Size,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		BackgroundColor3 = props.ShadowColor or C.shadow,
		LayoutOrder = props.LayoutOrder or 0,
		Parent = props.Parent,
	}, { corner(14) })
	local face = make("Frame", {
		Name = "Face",
		Size = UDim2.new(1, 0, 1, -depth),
		BackgroundColor3 = props.Color or C.cream,
		Parent = holder,
	}, { corner(14) })
	return face
end

local function text(props): TextLabel
	return make("TextLabel", {
		Name = props.Name or "Text",
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.fromScale(1, 1),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		FontFace = props.Font or BODY_FONT,
		Text = props.Text or "",
		TextColor3 = props.Color or C.ink,
		TextSize = props.TextSize or 18,
		TextScaled = props.Scaled or false,
		TextWrapped = props.Wrapped or false,
		TextXAlignment = props.AlignX or Enum.TextXAlignment.Left,
		TextYAlignment = props.AlignY or Enum.TextYAlignment.Center,
		RichText = props.Rich or false,
		Parent = props.Parent,
	})
end

-- ---------------------------------------------------------------- 화면 틀

local gui = make("ScreenGui", {
	Name = "NakgopsaeHud",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = player:WaitForChild("PlayerGui"),
})

-- 위쪽 가운데: 낙곱새 개수
local counter = card({ Name = "Counter", Size = UDim2.fromOffset(340, 92), Position = UDim2.new(0.5, 0, 0, 12), AnchorPoint = Vector2.new(0.5, 0), Parent = gui })
local counterValue = text({ Parent = counter, Size = UDim2.new(1, -24, 0, 50), Position = UDim2.fromOffset(12, 6), Font = TITLE_FONT, TextSize = 38, AlignX = Enum.TextXAlignment.Center, Text = "0" })
local counterCps = text({ Parent = counter, Size = UDim2.new(1, -24, 0, 24), Position = UDim2.fromOffset(12, 56), TextSize = 17, Color = C.inkSoft, AlignX = Enum.TextXAlignment.Center })

-- 오른쪽: 상점
local store = card({ Name = "Store", Size = UDim2.new(0, 340, 1, -150), Position = UDim2.new(1, -14, 0, 120), AnchorPoint = Vector2.new(1, 0), Depth = 6, Parent = gui })
make("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = store })

-- 상점 열고 닫기: 상점 위 오른쪽 버튼. 닫으면 상점이 오른쪽 화면 밖으로 미끄러져 나간다.
local storeHolder = store.Parent :: Frame
local OPEN_POS = storeHolder.Position
local CLOSED_POS = UDim2.new(1, storeHolder.Size.X.Offset + 20, 0, OPEN_POS.Y.Offset)
local storeOpen = true
local toggleFace = card({ Name = "StoreToggle", Size = UDim2.fromOffset(120, 42), Position = UDim2.new(1, -14, 0, 70), AnchorPoint = Vector2.new(1, 0), Depth = 4, Parent = gui })
local toggleButton = make("TextButton", {
	Name = "Button",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	FontFace = TITLE_FONT,
	TextSize = 18,
	TextColor3 = C.ink,
	Parent = toggleFace,
})
local function setStoreOpen(open: boolean)
	storeOpen = open
	toggleButton.Text = if open then T("상점 닫기", "Close shop") else T("상점 열기", "Open shop")
	TweenService:Create(storeHolder, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = if open then OPEN_POS else CLOSED_POS,
	}):Play()
end
toggleButton.MouseButton1Click:Connect(function()
	setStoreOpen(not storeOpen)
end)
setStoreOpen(true)

local function tabButton(name: string, label: string, x: number): TextButton
	return make("TextButton", {
		Name = name,
		Size = UDim2.new(0.5, -4, 0, 34),
		Position = UDim2.new(x, x > 0 and 4 or 0, 0, 0),
		BackgroundColor3 = C.creamDark,
		FontFace = TITLE_FONT,
		TextSize = 20,
		TextColor3 = C.ink,
		Text = label,
		AutoButtonColor = false,
		Parent = store,
	}, { corner(10) })
end
local buildingTab = tabButton("BuildingTab", T("건물", "Buildings"), 0)
local upgradeTab = tabButton("UpgradeTab", T("업그레이드", "Upgrades"), 0.5)

-- 몇 개씩 살지 (건물 탭에서만 보임)
local amountRow = make("Frame", { Name = "Amounts", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 42), Parent = store })
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Right, Parent = amountRow })
local amountButtons = {}
for _, amount in Economy.BuyAmounts do
	amountButtons[amount] = make("TextButton", {
		Name = "x" .. amount,
		Size = UDim2.fromOffset(56, 30),
		BackgroundColor3 = C.cream,
		FontFace = BODY_FONT,
		TextSize = 16,
		TextColor3 = C.ink,
		Text = "×" .. amount,
		AutoButtonColor = false,
		Parent = amountRow,
	}, { corner(8) })
end

local list = make("ScrollingFrame", {
	Name = "List",
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Size = UDim2.new(1, 0, 1, -80),
	Position = UDim2.fromOffset(0, 80),
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = C.shadow,
	Parent = store,
})
make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
make("UIPadding", { PaddingRight = UDim.new(0, 10), PaddingBottom = UDim.new(0, 6), Parent = list })

-- 상점 줄 하나: 이름 / 설명 / 가격. 누르면 산다.
type Row = { button: TextButton, face: Frame, title: TextLabel, sub: TextLabel, price: TextLabel, owned: TextLabel }

local function makeRow(order: number): Row
	local holder = make("TextButton", {
		Name = "Row" .. order,
		Size = UDim2.new(1, 0, 0, 74),
		BackgroundColor3 = C.shadow,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = order,
		Parent = list,
	}, { corner(12) })
	local face = make("Frame", { Name = "Face", Size = UDim2.new(1, 0, 1, -4), BackgroundColor3 = C.cream, Parent = holder }, { corner(12) })
	local row = {
		button = holder,
		face = face,
		title = text({ Parent = face, Size = UDim2.new(1, -70, 0, 26), Position = UDim2.fromOffset(12, 6), Font = TITLE_FONT, TextSize = 19 }),
		sub = text({ Parent = face, Size = UDim2.new(1, -24, 0, 18), Position = UDim2.fromOffset(12, 30), TextSize = 13, Color = C.inkSoft }),
		price = text({ Parent = face, Size = UDim2.new(1, -24, 0, 20), Position = UDim2.fromOffset(12, 48), TextSize = 16 }),
		owned = text({ Parent = face, Size = UDim2.new(0, 60, 0, 40), Position = UDim2.new(1, -12, 0, 6), AnchorPoint = Vector2.new(1, 0), Font = TITLE_FONT, TextSize = 30, Color = C.creamDark, AlignX = Enum.TextXAlignment.Right }),
	}
	row.sub.TextTruncate = Enum.TextTruncate.AtEnd
	return row
end

local buildingRows: { Row } = {}
for i in GameData.buildings do
	local row = makeRow(i)
	row.button.MouseButton1Click:Connect(function()
		Remotes.Buy:FireServer("building", i, buyAmount)
	end)
	buildingRows[i] = row
end
local upgradeRows: { Row } = {}
for i in GameData.upgrades do
	local row = makeRow(100 + i)
	row.button.MouseButton1Click:Connect(function()
		Remotes.Buy:FireServer("upgrade", i)
	end)
	upgradeRows[i] = row
end
-- 업그레이드는 가격 순으로
do
	local order = {}
	for i in GameData.upgrades do
		table.insert(order, i)
	end
	table.sort(order, function(a, b)
		return GameData.upgrades[a].cost < GameData.upgrades[b].cost
	end)
	for rank, i in order do
		upgradeRows[i].button.LayoutOrder = 100 + rank
	end
end

local emptyUpgrades = text({ Parent = list, Size = UDim2.new(1, 0, 0, 60), Color = C.inkSoft, TextSize = 15, Wrapped = true, AlignX = Enum.TextXAlignment.Center, Text = T("지금 살 수 있는 업그레이드가 없어요.\n건물을 더 모아 보세요!", "No upgrades right now.\nCollect more buildings!") })
emptyUpgrades.LayoutOrder = 999

-- ---------------------------------------------------------------- 화면 갱신

local function styleRow(row: Row, affordable: boolean)
	row.face.BackgroundColor3 = C.cream
	row.price.TextColor3 = if affordable then C.red else C.inkSoft
	row.button.BackgroundColor3 = if affordable then C.redDark else C.shadow
end

local function refreshStore()
	buildingTab.BackgroundColor3 = if tab == "building" then C.cream else C.creamDark
	upgradeTab.BackgroundColor3 = if tab == "upgrade" then C.cream else C.creamDark
	amountRow.Visible = tab == "building"
	for amount, button in amountButtons do
		button.BackgroundColor3 = if amount == buyAmount then C.ink else C.creamDark
		button.TextColor3 = if amount == buyAmount then C.cream else C.ink
	end
	if not state then
		return
	end

	local revealedNext = false
	for i, info in GameData.buildings do
		local row = buildingRows[i]
		local revealed = Economy.isBuildingRevealed(state, i)
		-- 드러난 건물 바로 다음 하나만 "???"로 보여 주고 그 뒤는 숨긴다.
		local show = tab == "building" and (revealed or not revealedNext)
		row.button.Visible = show
		if not revealed then
			revealedNext = true
		end
		if not show then
			continue
		end
		local cost = Economy.buildingCost(i, state.buildings[i], buyAmount)
		if revealed then
			row.title.Text = T(info.name, info.nameEn)
			row.sub.Text = T("하나당 초당 ", "Each makes ") .. Format.number(state.unitCps and state.unitCps[i] or info.baseCps, true) .. T("", "/s")
		else
			row.title.Text = "???"
			row.sub.Text = T("조금 더 벌면 공개돼요", "Earn a bit more to reveal")
		end
		row.price.Text = Format.number(cost) .. " " .. T(GameData.currencyName, "stew")
		row.owned.Text = if state.buildings[i] > 0 then tostring(state.buildings[i]) else ""
		styleRow(row, revealed and cookiesShown >= cost)
	end

	local anyUpgrade = false
	for i, info in GameData.upgrades do
		local row = upgradeRows[i]
		local show = tab == "upgrade" and Economy.isUpgradeAvailable(state, i)
		row.button.Visible = show
		if not show then
			continue
		end
		anyUpgrade = true
		row.title.Text = T(info.name, info.nameEn)
		row.sub.Text = T(info.description, info.descriptionEn)
		row.price.Text = Format.number(info.cost) .. " " .. T(GameData.currencyName, "stew")
		row.owned.Text = ""
		styleRow(row, cookiesShown >= info.cost)
	end
	emptyUpgrades.Visible = tab == "upgrade" and not anyUpgrade
end

buildingTab.MouseButton1Click:Connect(function()
	tab = "building"
	refreshStore()
end)
upgradeTab.MouseButton1Click:Connect(function()
	tab = "upgrade"
	refreshStore()
end)
for amount, button in amountButtons do
	button.MouseButton1Click:Connect(function()
		buyAmount = amount
		refreshStore()
	end)
end

Remotes.State.OnClientEvent:Connect(function(snapshot)
	state = snapshot
	state.unitCps = Economy.production(snapshot).unitCps
	-- 서버 값이 진짜. 예측이 조금 앞서 있었으면 그대로 두지 않고 맞춘다.
	cookiesShown = snapshot.cookies
	refreshStore()
end)

-- 서버 값 사이에는 초당 생산량으로 부드럽게 올린다.
local storeTimer = 0
RunService.RenderStepped:Connect(function(dt)
	if not state then
		return
	end
	cookiesShown += state.cps * dt
	counterValue.Text = Format.number(cookiesShown) .. " " .. T(GameData.currencyName, "stew")
	counterCps.Text = T("초당 ", "per second: ") .. Format.number(state.cps, true)
	storeTimer += dt
	if storeTimer > 0.25 then
		storeTimer = 0
		refreshStore()
	end
end)

-- ---------------------------------------------------------------- 냄비 클릭 연출

local function myPot(): BasePart?
	local index = player:GetAttribute("PlotIndex")
	local plots = workspace:FindFirstChild("Plots")
	local plot = index and plots and plots:FindFirstChild("Plot" .. index)
	return plot and plot:FindFirstChild("Pot") :: BasePart?
end

local function floatText(amount: number)
	local pot = myPot()
	if not pot then
		return
	end
	local camera = workspace.CurrentCamera
	local point, onScreen = camera:WorldToViewportPoint(pot.Position + Vector3.new(0, 3, 0))
	if not onScreen then
		return
	end
	local label = text({
		Parent = gui,
		Size = UDim2.fromOffset(200, 40),
		Position = UDim2.fromOffset(point.X + math.random(-40, 40), point.Y - 36),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Font = TITLE_FONT,
		TextSize = 30,
		Color = C.cream,
		AlignX = Enum.TextXAlignment.Center,
		Text = "+" .. Format.number(amount, true),
	})
	make("UIStroke", { Color = C.redDark, Thickness = 2.5, Parent = label })
	local info = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(label, info, { Position = label.Position - UDim2.fromOffset(0, 70), TextTransparency = 1 }):Play()
	task.delay(0.9, label.Destroy, label)
	-- 예측: 서버 값이 오기 전에 화면 숫자부터 올린다.
	cookiesShown += amount
end

local squashing = false
local function squashPot()
	local pot = myPot()
	if not pot or squashing then
		return
	end
	squashing = true
	-- 직접 만든 냄비 모델이 있으면 그 모델을 통째로 꾹 눌렀다 놓는다 (바닥은 그대로 두고 크기만).
	local visual = pot.Parent and pot.Parent:FindFirstChild("PotVisual")
	if visual and visual:IsA("Model") then
		local scale0 = visual:GetScale()
		local bottom = visual:GetPivot()
		local value = Instance.new("NumberValue")
		value.Value = 1
		local conn = value.Changed:Connect(function(v)
			visual:ScaleTo(scale0 * v)
			visual:PivotTo(bottom)
		end)
		local down = TweenService:Create(value, TweenInfo.new(0.06), { Value = 0.9 })
		local up = TweenService:Create(value, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Value = 1 })
		down:Play()
		down.Completed:Wait()
		up:Play()
		up.Completed:Wait()
		conn:Disconnect()
		value:Destroy()
		squashing = false
		return
	end
	local base = pot.Size
	local down = TweenService:Create(pot, TweenInfo.new(0.06), { Size = base * Vector3.new(0.85, 1.08, 1.08) })
	local up = TweenService:Create(pot, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = base })
	down:Play()
	down.Completed:Wait()
	up:Play()
	up.Completed:Wait()
	squashing = false
end

Remotes.Clicked.OnClientEvent:Connect(function(amount)
	floatText(amount)
	task.spawn(squashPot)
end)

Remotes.Purchased.OnClientEvent:Connect(function()
	-- 소리는 효과음을 올린 뒤에 붙인다.
	refreshStore()
end)

refreshStore()
