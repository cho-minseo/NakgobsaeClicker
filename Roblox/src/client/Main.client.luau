-- 내 화면: 왼쪽 아래 낙곱새 카드, 오른쪽 아래 상점(건물·업그레이드), 위쪽 알림 카드, 냄비 클릭 연출.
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
local DecorData = require(Shared.DecorData)

local player = Players.LocalPlayer
local T = Format.t

-- 이름 뒤 "이/가": 마지막 글자에 받침이 있으면 "이", 없으면 "가" (한글이 아니면 "이(가)")
local function subjectJosa(name: string): string
	local last = 0
	for _, code in utf8.codes(name) do
		last = code
	end
	if last < 0xAC00 or last > 0xD7A3 then
		return "이(가)"
	end
	return if (last - 0xAC00) % 28 > 0 then "이" else "가"
end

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

-- 왼쪽 아래: 낙곱새 개수
local counter = card({ Name = "Counter", Size = UDim2.fromOffset(340, 92), Position = UDim2.new(0, 14, 1, -12), AnchorPoint = Vector2.new(0, 1), Parent = gui })
local counterValue = text({ Parent = counter, Size = UDim2.new(1, -24, 0, 50), Position = UDim2.fromOffset(12, 6), Font = TITLE_FONT, TextSize = 38, AlignX = Enum.TextXAlignment.Center, Text = "0" })
local counterCps = text({ Parent = counter, Size = UDim2.new(1, -24, 0, 24), Position = UDim2.fromOffset(12, 56), TextSize = 17, Color = C.inkSoft, AlignX = Enum.TextXAlignment.Center })

-- 황금 낙곱새 타이머 위: 대박 장사 중일 때만 보이는 빨간 띠
local frenzyChip = make("TextLabel", {
	Name = "Frenzy",
	Size = UDim2.fromOffset(340, 32),
	Position = UDim2.new(0, 14, 1, -152),
	AnchorPoint = Vector2.new(0, 1),
	BackgroundColor3 = C.red,
	FontFace = TITLE_FONT,
	TextSize = 18,
	TextColor3 = C.cream,
	Visible = false,
	Parent = gui,
}, { corner(16) })
local frenzyLeft = 0

-- 낙곱새 카드 바로 위: 다음 황금 낙곱새까지 남은 시간 (늘 보인다)
local timerChip = make("TextLabel", {
	Name = "GoldenTimer",
	Size = UDim2.fromOffset(340, 32),
	Position = UDim2.new(0, 14, 1, -112),
	AnchorPoint = Vector2.new(0, 1),
	BackgroundColor3 = C.cream,
	FontFace = BODY_FONT,
	TextSize = 16,
	TextColor3 = C.ink,
	RichText = true,
	Text = "",
	Parent = gui,
}, { corner(16), make("UIStroke", { Color = Color3.fromRGB(244, 168, 20), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) })
local goldenIn: number? = nil
local plazaIn: number? = nil

-- 오늘의 보물 칩: 보물 시간 1시간 전부터, 그리고 보물이 나와 있는 동안 보인다 (아래 "오늘의 보물" 부분에서 채운다)
local treasureChip = make("TextLabel", {
	Name = "TreasureChip",
	Size = UDim2.fromOffset(340, 32),
	Position = UDim2.new(0, 14, 1, -192),
	AnchorPoint = Vector2.new(0, 1),
	BackgroundColor3 = C.cream,
	FontFace = BODY_FONT,
	TextSize = 16,
	TextColor3 = C.ink,
	RichText = true,
	Text = "",
	Visible = false,
	Parent = gui,
}, { corner(16), make("UIStroke", { Color = Color3.fromRGB(255, 90, 120), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) })

-- 가구 선물 시간 칩: 다음 선물 시간까지 남은 시간, 열려 있으면 끝날 때까지 (서버가 ReplicatedStorage 속성으로 알려 준다)
local giftChip = make("TextLabel", {
	Name = "GiftChip",
	Size = UDim2.fromOffset(340, 32),
	Position = UDim2.new(0, 14, 1, -232),
	AnchorPoint = Vector2.new(0, 1),
	BackgroundColor3 = C.cream,
	FontFace = BODY_FONT,
	TextSize = 16,
	TextColor3 = C.ink,
	RichText = true,
	Text = "",
	Visible = false,
	Parent = gui,
}, { corner(16), make("UIStroke", { Name = "Edge", Color = C.red, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) })

local function clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

-- 오른쪽 아래: 상점. 오른쪽 위는 로블록스 순위표 자리라 비워 두고, 아래쪽에 붙인다.
local store = card({ Name = "Store", Size = UDim2.new(0, 340, 1, -250), Position = UDim2.new(1, -14, 1, -66), AnchorPoint = Vector2.new(1, 1), Depth = 6, Parent = gui })
make("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = store })

-- 상점 열고 닫기 버튼. 닫으면 상점이 오른쪽 화면 밖으로 미끄러져 나간다.
local storeHolder = store.Parent :: Frame
local counterHolder = counter.Parent :: Frame
local storeOpen = true
local openPos, closedPos = storeHolder.Position, storeHolder.Position
local toggleFace = card({ Name = "StoreToggle", Size = UDim2.fromOffset(120, 42), Position = UDim2.new(1, -14, 1, -12), AnchorPoint = Vector2.new(1, 1), Depth = 4, Parent = gui })
local toggleHolder = toggleFace.Parent :: Frame
local toggleButton = make("TextButton", {
	Name = "Button",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	FontFace = TITLE_FONT,
	TextSize = 18,
	TextColor3 = C.ink,
	Parent = toggleFace,
})
local function setStoreOpen(open: boolean, instant: boolean?)
	storeOpen = open
	toggleButton.Text = if open then T("상점 닫기", "Close shop") else T("상점 열기", "Open shop")
	local goal = if open then openPos else closedPos
	if instant then
		storeHolder.Position = goal
	else
		TweenService:Create(storeHolder, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = goal }):Play()
	end
end
toggleButton.MouseButton1Click:Connect(function()
	setStoreOpen(not storeOpen)
end)

-- ---------------------------------------------------------------- 화면 크기에 맞춘 배치
-- 넓은 화면(PC): 낙곱새 카드 왼쪽 아래, 상점 오른쪽 아래, 처음엔 상점을 연다.
-- 좁은 화면(휴대폰): 왼쪽 아래는 이동 조이스틱, 오른쪽 아래는 점프 버튼 자리라 비운다.
--   낙곱새 카드는 위쪽 가운데에 작게, 상점 버튼은 왼쪽 가운데, 상점은 처음엔 닫아 두고 열면 오른쪽에 화면 높이만큼.
local compact: boolean? = nil
local uiScale = 1
local toastTop = 16
local toastShift = 0 -- 처음 해 보기 카드가 보이는 동안 알림 카드를 그만큼 아래로

local function scaleOf(inst: Instance): UIScale
	local s = inst:FindFirstChild("LayoutScale")
	if not s then
		s = make("UIScale", { Name = "LayoutScale", Parent = inst })
	end
	return s :: UIScale
end

local function applyLayout()
	local size = gui.AbsoluteSize
	if size.X < 1 then
		return
	end
	local nowCompact = size.X < 900 or size.Y < 520
	-- Studio 테스트 전용: player:SetAttribute("DebugLayout", "phone" 또는 "pc")로 배치를 강제한다
	local forced = if RunService:IsStudio() then player:GetAttribute("DebugLayout") else nil
	if forced == "phone" then
		nowCompact = true
	elseif forced == "pc" then
		nowCompact = false
	end
	uiScale = if not nowCompact then 1 elseif size.Y < 420 then 0.62 else 0.72
	for _, inst in { counterHolder, timerChip, frenzyChip, treasureChip, giftChip } do
		scaleOf(inst).Scale = uiScale
	end
	-- 상점과 상점 버튼은 손가락으로 누르고 글을 읽어야 해서 덜 줄인다
	local storeScale = if nowCompact then 0.85 else 1
	scaleOf(storeHolder).Scale = storeScale
	scaleOf(toggleHolder).Scale = storeScale
	local s = uiScale
	if nowCompact then
		counterHolder.AnchorPoint = Vector2.new(0.5, 0)
		counterHolder.Position = UDim2.new(0.5, 0, 0, 6)
		local y = 6 + 92 * s + 4
		timerChip.AnchorPoint = Vector2.new(0.5, 0)
		timerChip.Position = UDim2.new(0.5, 0, 0, y)
		frenzyChip.AnchorPoint = Vector2.new(0.5, 0)
		frenzyChip.Position = UDim2.new(0.5, 0, 0, y + 32 * s + 4)
		treasureChip.AnchorPoint = Vector2.new(0.5, 0)
		treasureChip.Position = UDim2.new(0.5, 0, 0, y + 2 * (32 * s + 4))
		giftChip.AnchorPoint = Vector2.new(0.5, 0)
		giftChip.Position = UDim2.new(0.5, 0, 0, y + 3 * (32 * s + 4))
		toastTop = y + 4 * (32 * s + 4) + 4
		toggleHolder.AnchorPoint = Vector2.new(0, 0.5)
		toggleHolder.Position = UDim2.new(0, 10, 0.42, 0)
		storeHolder.AnchorPoint = Vector2.new(1, 0)
		storeHolder.Size = UDim2.new(0, 340, 1 / storeScale, -16 / storeScale)
		openPos = UDim2.new(1, -10, 0, 8)
	else
		counterHolder.AnchorPoint = Vector2.new(0, 1)
		counterHolder.Position = UDim2.new(0, 14, 1, -12)
		timerChip.AnchorPoint = Vector2.new(0, 1)
		timerChip.Position = UDim2.new(0, 14, 1, -112)
		frenzyChip.AnchorPoint = Vector2.new(0, 1)
		frenzyChip.Position = UDim2.new(0, 14, 1, -152)
		treasureChip.AnchorPoint = Vector2.new(0, 1)
		treasureChip.Position = UDim2.new(0, 14, 1, -192)
		giftChip.AnchorPoint = Vector2.new(0, 1)
		giftChip.Position = UDim2.new(0, 14, 1, -232)
		toastTop = 16
		toggleHolder.AnchorPoint = Vector2.new(1, 1)
		toggleHolder.Position = UDim2.new(1, -14, 1, -12)
		storeHolder.AnchorPoint = Vector2.new(1, 1)
		storeHolder.Size = UDim2.new(0, 340, 1, -250)
		openPos = UDim2.new(1, -14, 1, -66)
	end
	closedPos = UDim2.new(1, 340 * storeScale + 30, openPos.Y.Scale, openPos.Y.Offset)
	-- 처음이거나 화면 종류가 바뀌면: PC는 열고, 휴대폰은 닫고 시작
	local open = if compact ~= nowCompact then not nowCompact else storeOpen
	compact = nowCompact
	setStoreOpen(open, true)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout)
player:GetAttributeChangedSignal("DebugLayout"):Connect(applyLayout)
task.defer(applyLayout)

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

-- 업그레이드 탭 맨 위: 달리기 신발 (낙곱새로 걷는 속도를 산다)
local speedRow = makeRow(50)
speedRow.button.MouseButton1Click:Connect(function()
	Remotes.Buy:FireServer("speed", 0)
end)

local emptyUpgrades = text({ Parent = list, Size = UDim2.new(1, 0, 0, 60), Color = C.inkSoft, TextSize = 15, Wrapped = true, AlignX = Enum.TextXAlignment.Center, Text = T("지금 살 수 있는 업그레이드가 없어요.\n냄비를 젓고 건물을 모으면 또 나와요!", "No upgrades right now.\nStir the pot and collect buildings to unlock more!") })
emptyUpgrades.LayoutOrder = 999

-- ---------------------------------------------------------------- 화면 갱신

local function styleRow(row: Row, affordable: boolean)
	row.face.BackgroundColor3 = C.cream
	row.price.TextColor3 = if affordable then C.red else C.inkSoft
	row.button.BackgroundColor3 = if affordable then C.redDark else C.shadow
end

local function refreshStore()
	-- 고른 탭은 ×1·×10·×100 버튼처럼 진하게 (상점 바탕이 크림색이라 크림색 탭은 묻혀서 반대 탭이 골라진 것처럼 보였다)
	buildingTab.BackgroundColor3 = if tab == "building" then C.ink else C.creamDark
	buildingTab.TextColor3 = if tab == "building" then C.cream else C.ink
	upgradeTab.BackgroundColor3 = if tab == "upgrade" then C.ink else C.creamDark
	upgradeTab.TextColor3 = if tab == "upgrade" then C.cream else C.ink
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
	-- 달리기 신발
	local level = state.speedLevel or 0
	speedRow.button.Visible = tab == "upgrade"
	speedRow.title.Text = T("달리기 신발 ", "Running Shoes ") .. "Lv." .. level
	speedRow.owned.Text = ""
	if level >= Economy.Speed.maxLevel then
		speedRow.sub.Text = T("걷는 속도 " .. Economy.walkSpeed(level) .. " · 최고 단계", "Speed " .. Economy.walkSpeed(level) .. " · max level")
		speedRow.price.Text = T("다 샀어요", "Maxed")
		styleRow(speedRow, false)
	else
		local cost = Economy.speedCost(level)
		speedRow.sub.Text = T("걷는 속도 ", "Speed ") .. Economy.walkSpeed(level) .. " → " .. Economy.walkSpeed(level + 1)
		speedRow.price.Text = Format.number(cost) .. " " .. T(GameData.currencyName, "stew")
		styleRow(speedRow, cookiesShown >= cost)
	end
	emptyUpgrades.Visible = false
	if tab == "upgrade" and not anyUpgrade then
		emptyUpgrades.Visible = true
	end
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
	frenzyLeft = snapshot.frenzy or 0
	goldenIn = snapshot.goldenIn
	plazaIn = snapshot.plazaIn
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
	local boost = state.friendBoost or 0
	local help = state.helpBoost or 0
	counterCps.Text = T("초당 ", "per second: ") .. Format.number(state.cps, true)
		.. (if boost > 0 then T(" · 친구 부스트 +", " · Friend boost +") .. math.floor(boost * 100 + 0.5) .. "%" else "")
		.. (if help > 0 then T(" · 젓는 중 +", " · Stirring +") .. math.floor(help * 100 + 0.5) .. "%" else "")

	-- 황금 낙곱새 카운트다운: 내 부지 / 광장(두 명 이상일 때)
	local GOLD = '<font color="#C46E00">'
	local parts = {}
	if goldenIn then
		goldenIn = math.max(0, goldenIn - dt)
		table.insert(parts, T("황금 낙곱새 ", "Golden ") .. GOLD .. (if goldenIn <= 0 then T("지금!", "now!") else clock(goldenIn)) .. "</font>")
	end
	if plazaIn then
		plazaIn = math.max(0, plazaIn - dt)
		table.insert(parts, T("광장 ", "Plaza ") .. GOLD .. (if plazaIn <= 0 then T("지금!", "now!") else clock(plazaIn)) .. "</font>")
	end
	timerChip.Visible = #parts > 0
	-- 가구 선물 시간 (휴대폰은 화면이 좁아서 열리기 1분 전부터만)
	local serverNow = workspace:GetServerTimeNow()
	local giftEnds = ReplicatedStorage:GetAttribute("GiftEndsAt")
	local giftNext = ReplicatedStorage:GetAttribute("GiftNextAt")
	if typeof(giftEnds) == "number" then
		giftChip.Visible = true
		giftChip.BackgroundColor3 = C.red
		giftChip.TextColor3 = C.cream
		giftChip.Text = T("가구 선물 시간! ", "Gift time! ") .. clock(giftEnds - serverNow) .. T(" · 상자를 눌러요", " · tap the boxes")
	elseif typeof(giftNext) == "number" then
		local left = giftNext - serverNow
		giftChip.Visible = not compact or left <= 60
		giftChip.BackgroundColor3 = C.cream
		giftChip.TextColor3 = C.ink
		giftChip.Text = T("가구 선물까지 ", "Furniture gifts in ") .. '<font color="#E2402A">' .. clock(left) .. "</font>"
	else
		giftChip.Visible = false
	end
	timerChip.Text = table.concat(parts, "   ·   ")
	frenzyLeft = math.max(0, frenzyLeft - dt)
	frenzyChip.Visible = frenzyLeft > 0
	if frenzyLeft > 0 then
		frenzyChip.Text = T("대박 장사 ×", "Frenzy ×") .. GameData.frenzyMultiplier .. T(" · " .. math.ceil(frenzyLeft) .. "초", " · " .. math.ceil(frenzyLeft) .. "s")
	end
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

-- pot: 남의 냄비를 저어 줄 때는 그 냄비 (없으면 내 냄비)
local function floatText(amount: number, potArg: BasePart?)
	local pot = potArg or myPot()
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
	-- 톡 튀어나오며 살짝 기울어진 채 떠오른다
	label.Rotation = math.random(-12, 12)
	local pop = make("UIScale", { Scale = 0.4, Parent = label })
	TweenService:Create(pop, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.15 }):Play()
	local info = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(label, info, { Position = label.Position - UDim2.fromOffset(0, 70), TextTransparency = 1 }):Play()
	task.delay(0.9, label.Destroy, label)
	-- 예측: 서버 값이 오기 전에 화면 숫자부터 올린다.
	cookiesShown += amount
end

local squashing = false
local function squashPot(potArg: BasePart?)
	local pot = potArg or myPot()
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

Remotes.Clicked.OnClientEvent:Connect(function(amount, pot)
	floatText(amount, pot)
	task.spawn(squashPot, pot)
end)

Remotes.Purchased.OnClientEvent:Connect(function()
	-- 소리는 효과음을 올린 뒤에 붙인다.
	refreshStore()
end)

refreshStore()

-- ---------------------------------------------------------------- 황금 낙곱새 알림

-- 화면 맨 위 가운데에 잠깐 뜨는 알림. 카드 없이 테두리 친 글씨만, 톡 튀어나왔다가 사라진다.
-- 한 번에 하나만 그 자리에 뜬다. 뒤에 알림이 기다리면 지금 것은 조금(1.6초) 보여 준 뒤 닫고, 같은 자리에서 다음 것이 튀어나온다.
-- duration초 뒤에 저절로 닫히고, 돌려주는 함수를 부르면 바로 닫힌다 (아직 차례를 기다리는 중이면 줄에서 빠진다).
local toastState = { queue = {} :: { any }, current = nil :: any }
local function toast(title: string, sub: string, gold: boolean, duration: number?): (() -> (), TextLabel)
	local holder = make("Frame", {
		Name = "Toast",
		Size = UDim2.fromOffset(460, 76),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
	})
	local titleLabel = text({ Parent = holder, Size = UDim2.new(1, 0, 0, 42), Font = TITLE_FONT, TextSize = 32, AlignX = Enum.TextXAlignment.Center, Text = title, Color = if gold then Color3.fromRGB(255, 206, 70) else C.cream })
	make("UIStroke", { Color = Color3.fromRGB(58, 30, 12), Thickness = 3, Parent = titleLabel })
	local subLabel = text({ Parent = holder, Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, 44), TextSize = 18, AlignX = Enum.TextXAlignment.Center, Text = sub, Color = C.cream })
	make("UIStroke", { Color = Color3.fromRGB(58, 30, 12), Thickness = 2.2, Parent = subLabel })
	local scale = make("UIScale", { Scale = 0.6 * uiScale, Parent = holder })
	local entry = { shown = false, closed = false, shownAt = 0 }
	local function showNext()
		if toastState.current or #toastState.queue == 0 then
			return
		end
		table.remove(toastState.queue, 1).show()
	end
	local function close()
		if entry.closed then
			return
		end
		entry.closed = true
		if not entry.shown then
			local at = table.find(toastState.queue, entry)
			if at then
				table.remove(toastState.queue, at)
			end
			holder:Destroy()
			return
		end
		local out = TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 })
		out:Play()
		out.Completed:Connect(function()
			holder:Destroy()
			if toastState.current == entry then
				toastState.current = nil
			end
			showNext()
		end)
	end
	entry.close = close
	entry.show = function()
		entry.shown = true
		entry.shownAt = os.clock()
		toastState.current = entry
		holder.Position = UDim2.new(0.5, 0, 0, toastTop + toastShift)
		holder.Parent = gui
		TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = uiScale }):Play()
		task.delay(duration or 2.8, close)
		if #toastState.queue > 0 then
			task.delay(1.6, close)
		end
	end
	table.insert(toastState.queue, entry)
	local current = toastState.current
	if current then
		-- 지금 떠 있는 알림은 1.6초는 보여 준 뒤 닫고 다음 차례로
		task.delay(math.max(0, current.shownAt + 1.6 - os.clock()), current.close)
	else
		showNext()
	end
	return close, subLabel
end

-- 알림 카드의 아랫줄을 1초마다 다시 써서 남은 시간을 센다 (카드가 닫히면 멈춘다)
local function countdown(subLabel: TextLabel, seconds: number, line: (left: number) -> string)
	task.spawn(function()
		local endsAt = os.clock() + seconds
		while subLabel.Parent do
			local left = math.max(0, math.ceil(endsAt - os.clock()))
			subLabel.Text = line(left)
			if left <= 0 then
				break
			end
			task.wait(0.25)
		end
	end)
end

-- "나타났어요" 알림은 황금 낙곱새가 떠 있는 동안 남아 있다가, 먹거나 사라지면 닫힌다.
local closeSpawnNotice: (() -> ())? = nil

local WHERE = {
	entrance = { "부지 입구 쪽", "near your entrance" },
	left = { "부지 왼쪽", "on the left of your plot" },
	right = { "부지 오른쪽", "on the right of your plot" },
}

Remotes.Golden.OnClientEvent:Connect(function(result)
	if closeSpawnNotice then
		closeSpawnNotice()
		closeSpawnNotice = nil
	end
	local prefix = if result.plaza then T("광장 ", "Plaza ") else ""
	if result.effect == "lucky" then
		toast(prefix .. T("황금 낙곱새!", "Golden stew!"), "+" .. Format.number(result.amount, true) .. " " .. T(GameData.currencyName, "stew"), true)
	else
		toast(prefix .. T("대박 장사!", "Frenzy!"), T(result.duration .. "초 동안 생산·젓기 ×" .. result.multiplier, "×" .. result.multiplier .. " production & stirring for " .. result.duration .. "s"), true)
		frenzyLeft = result.duration
	end
end)

Remotes.Announce.OnClientEvent:Connect(function(kind, detail, lifetime)
	if kind == "plotSpawned" then
		goldenIn = 0 -- 서버 값이 오기 전에 타이머를 바로 "지금!"으로
		if closeSpawnNotice then
			closeSpawnNotice()
		end
		local where = WHERE[detail] or WHERE.entrance
		local close, subLabel = toast(T("황금 낙곱새가 나타났어요!", "A golden stew appeared!"), "", true, lifetime)
		closeSpawnNotice = close
		countdown(subLabel, lifetime, function(left)
			return T(where[1] .. "에 있어요 · " .. left .. "초 남았어요", "It's " .. where[2] .. " · " .. left .. "s left")
		end)
	elseif kind == "plazaSpawned" then
		plazaIn = 0
		if closeSpawnNotice then
			closeSpawnNotice()
		end
		local close, subLabel = toast(T("광장에 황금 낙곱새!", "Golden stew in the plaza!"), "", true, lifetime)
		closeSpawnNotice = close
		countdown(subLabel, lifetime, function(left)
			return T("광장으로 달려가요! 먼저 누르면 내 것 · " .. left .. "초", "Run to the plaza! First click wins · " .. left .. "s")
		end)
	elseif kind == "plazaClaimed" then
		if closeSpawnNotice then
			closeSpawnNotice()
			closeSpawnNotice = nil
		end
		if detail ~= player.DisplayName then
			toast(T(detail .. "님이 먹었어요", detail .. " got it"), T("광장 황금 낙곱새", "Plaza golden stew"), false)
		end
	end
end)

-- ---------------------------------------------------------------- 손맛: 소리와 튀는 효과
-- 소리는 Roblox가 직접 올린 공식 효과음(Roblox_UI_…)이라 따로 업로드하지 않아도 어느 게임에서나 쓸 수 있다.
local SoundService = game:GetService("SoundService")
local SFX = {
	pop = { id = 15675055424, volume = 0.5 }, -- 냄비 누를 때: Roblox_UI_Cute_Pop
	buy = { id = 15675059323, volume = 0.6 }, -- 살 때: Roblox_UI_Bright_Click
	tap = { id = 15675032796, volume = 0.4 }, -- 상점 버튼: Roblox_UI_Small_Click
	golden = { id = 15675085146, volume = 0.7 }, -- 황금 낙곱새 등장: Roblox_UI_Indicator
	win = { id = 15675043410, volume = 0.7 }, -- 황금 낙곱새 먹음 · 가게 단계 올라감: Roblox_UI_Tonal_Stinger
}
local sfxTemplates = {}
for name, info in SFX do
	sfxTemplates[name] = make("Sound", { Name = "Sfx_" .. name, SoundId = "rbxassetid://" .. info.id, Volume = info.volume, Parent = SoundService })
end
-- 같은 소리가 겹쳐도 끊기지 않게 복사해서 튼다. pitch를 조금씩 흔들어 반복해도 덜 질리게.
local function playSfx(name: string, pitchJitter: number?)
	local template = sfxTemplates[name]
	if not template then
		return
	end
	local sound = template:Clone()
	sound.PlaybackSpeed = 1 + (math.random() * 2 - 1) * (pitchJitter or 0)
	sound.Parent = SoundService
	sound:Play()
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	task.delay(5, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

-- 낙곱새 카드가 톡 커졌다 돌아온다 (돈이 들어온 느낌)
local counterBump = make("UIScale", { Name = "Bump", Parent = counter })
local function bumpCounter(size: number)
	counterBump.Scale = size
	TweenService:Create(counterBump, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- 냄비에서 국물 방울이 튄다. 내 화면에서만 만드는 효과라 서버·네트워크를 쓰지 않는다.
local splash: ParticleEmitter? = nil
local function potSplash(potArg: BasePart?)
	local pot = potArg or myPot()
	if not pot then
		return
	end
	if not splash or not splash.Parent or splash.Parent.Parent ~= pot then
		-- 냄비 원통은 옆으로 눕혀 세운 모양이라 부품 기준 위쪽이 실제로는 옆이다. 월드 기준으로 냄비 위에 똑바로 둔다.
		local attach = make("Attachment", { Name = "SplashPoint", Parent = pot })
		attach.WorldCFrame = CFrame.new(pot.Position + Vector3.new(0, pot.Size.X / 2 + 0.5, 0))
		splash = make("ParticleEmitter", {
			Name = "Splash",
			Enabled = false,
			Color = ColorSequence.new(Color3.fromRGB(220, 60, 30), Color3.fromRGB(255, 150, 60)),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0.1) }),
			Lifetime = NumberRange.new(0.45, 0.7),
			Speed = NumberRange.new(10, 16),
			SpreadAngle = Vector2.new(35, 35),
			Acceleration = Vector3.new(0, -45, 0),
			EmissionDirection = Enum.NormalId.Top,
			LightEmission = 0.2,
			Parent = attach,
		})
	end
	(splash :: ParticleEmitter):Emit(7)
end

Remotes.Clicked.OnClientEvent:Connect(function(_, pot)
	playSfx("pop", 0.12)
	potSplash(pot)
	bumpCounter(1.06)
end)

-- 가게 단계가 올라가면 소리를 하나 더. 서버는 "샀다" 알림을 먼저 보내고 새 상태를 그 뒤에 보내므로,
-- 알림을 받은 순간의 단계가 산 직전 단계다.
local function stageNow(index: number): number
	return state and state.buildings and Economy.stageOf(state.buildings[index] or 0) or 0
end
Remotes.Purchased.OnClientEvent:Connect(function(kind, index)
	if kind == "building" and typeof(index) == "number" then
		local before = stageNow(index)
		task.delay(0.15, function()
			if stageNow(index) > before then
				playSfx("win")
			end
		end)
	end
	playSfx("buy", 0.05)
	bumpCounter(1.1)
end)
Remotes.Golden.OnClientEvent:Connect(function()
	playSfx("win")
	bumpCounter(1.15)
end)
Remotes.Announce.OnClientEvent:Connect(function(kind)
	if kind == "plotSpawned" or kind == "plazaSpawned" then
		playSfx("golden")
	end
end)

-- 상점 안의 작은 버튼(탭, ×1/×10/×100, 열고 닫기)은 짧은 딸깍 소리
for _, button in gui:GetDescendants() do
	if button:IsA("TextButton") and not button.Name:match("^Row") then
		button.MouseButton1Click:Connect(function()
			playSfx("tap", 0.05)
		end)
	end
end

-- ---------------------------------------------------------------- 처음 해 보기 안내
-- 처음 온 사람에게 위쪽 가운데 카드로 한 단계씩 알려 준다. 끝내거나 건너뛰면 저장해서 다시 안 나온다.
--  1) 냄비 누르기: 냄비 위에 "눌러요!" 화살표, 자동 국자 값까지 모으기
--  2) 자동 국자 사기: 상점을 열고 국자 줄을 반짝반짝
--  3) 바다 다녀오기: 광장 동쪽 "바다 길" 문 위에 화살표 → 재료를 주워 내 부지로 가져오기
-- 단계는 따로 저장하지 않고 진행 상황(돈·건물·도감)으로 정한다.
local LADLE = 1
local SEA_GATE = Vector3.new(31, 13, 0) -- Expedition의 광장 쪽 바다 길 문 (꼭대기 위)
local SEA_X = 900 -- 이보다 동쪽이면 바다 지역 안
local tutorialArrow: BillboardGui? = nil
local gateArrow: BillboardGui? = nil
local gateAnchor: Part? = nil
local ladleGlow: UIStroke? = nil
local tutorialFinished = false -- 이번 접속에서 끝냄 (서버 답을 기다리지 않고 바로 숨긴다)
local finishedAt = 0

local function totalBuildings(): number
	local n = 0
	for _, count in (state and state.buildings) or {} do
		n += count
	end
	return n
end

local function bounce(billboard: BillboardGui, low: Vector3, high: Vector3)
	billboard.StudsOffset = low
	TweenService:Create(billboard, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { StudsOffset = high }):Play()
end

-- 머리 위 말풍선 + 빨간 ▼ (3D 말풍선은 ScreenGui 안에서는 안 그려져서 PlayerGui에 바로 둔다)
-- below = true면 거꾸로: 빨간 ▲가 기준점을 위로 가리키고 말풍선은 그 아래 (기준점 위 하늘이 가려질 때)
local function arrowBubble(name: string, adornee: BasePart, label: string, alwaysOnTop: boolean, below: boolean?): (BillboardGui, TextLabel)
	local billboard = make("BillboardGui", {
		Name = name,
		Adornee = adornee,
		Size = UDim2.fromOffset(200, 86),
		AlwaysOnTop = alwaysOnTop,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local bubble = card({ Name = "Bubble", Size = UDim2.new(1, 0, 0, 48), Position = UDim2.fromOffset(0, if below then 38 else 0), Parent = billboard })
	local labelText = text({ Parent = bubble, Font = TITLE_FONT, TextSize = 20, AlignX = Enum.TextXAlignment.Center, Text = label })
	text({ Parent = billboard, Name = "Arrow", Size = UDim2.new(1, 0, 0, 36), Position = UDim2.fromOffset(0, if below then 0 else 46), Font = TITLE_FONT, TextSize = 34, Color = C.red, AlignX = Enum.TextXAlignment.Center, Text = if below then "▲" else "▼" })
	if below then
		-- 말풍선 전체를 기준점 아래로 내려 ▲ 끝이 기준점에 오게
		billboard.SizeOffset = Vector2.new(0, -0.5)
	end
	return billboard, labelText
end

local function showArrow(pot: BasePart)
	if tutorialArrow and tutorialArrow.Parent then
		return
	end
	local billboard = arrowBubble("TutorialArrow", pot, T("냄비를 눌러요!", "Click the pot!"), false)
	-- 천막(약 10칸 높이) 아래, 냄비 바로 위.
	-- 휴대폰은 위쪽 가운데 낙곱새 카드가 냄비 위 하늘을 가려서 냄비에 더 붙여 띄운다.
	if compact then
		bounce(billboard, Vector3.new(0, 1.8, 0), Vector3.new(0, 2.4, 0))
	else
		bounce(billboard, Vector3.new(0, 5.2, 0), Vector3.new(0, 6.2, 0))
	end
	tutorialArrow = billboard
end

local function hideArrow()
	if tutorialArrow then
		tutorialArrow:Destroy()
		tutorialArrow = nil
	end
end

local gateLabel: TextLabel? = nil
local gateArrowCompact = false
local function showGateArrow(distance: number)
	-- 화면 종류가 바뀌면 화살표 모양도 바꿔야 하니 새로 만든다
	if gateArrow and gateArrowCompact ~= (compact == true) then
		gateArrow:Destroy()
		gateArrow = nil
	end
	if not (gateArrow and gateArrow.Parent) then
		if not gateAnchor then
			-- 바다 길 문은 멀어서 아직 안 내려왔을 수 있다(스트리밍). 내 화면에만 보이는 투명 기준점을 둔다.
			gateAnchor = make("Part", {
				Name = "TutorialGateAnchor",
				Anchored = true,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Transparency = 1,
				Size = Vector3.new(1, 1, 1),
				Position = SEA_GATE,
				Parent = workspace,
			})
		end
		-- 멀리서도 보이게 벽 너머로 그린다.
		-- 휴대폰은 위쪽 가운데 낙곱새 카드가 멀리 있는 문 위 하늘을 가려서, 문 밑동을 ▲로 가리키고 말풍선은 그 아래에 둔다.
		gateArrowCompact = compact == true
		local anchor = gateAnchor :: Part
		anchor.Position = if gateArrowCompact then SEA_GATE - Vector3.new(0, 11, 0) else SEA_GATE
		gateArrow, gateLabel = arrowBubble("TutorialGateArrow", anchor, "", true, gateArrowCompact)
		if gateArrowCompact then
			bounce(gateArrow :: BillboardGui, Vector3.new(0, -1, 0), Vector3.new(0, 0, 0))
		else
			bounce(gateArrow :: BillboardGui, Vector3.new(0, 1, 0), Vector3.new(0, 2.5, 0))
		end
	end
	if gateLabel then
		gateLabel.Text = T("바다 길 · " .. math.floor(distance) .. "m", "Sea Road · " .. math.floor(distance) .. "m")
	end
end

local function hideGateArrow()
	if gateArrow then
		gateArrow:Destroy()
		gateArrow = nil
		gateLabel = nil
	end
end

local function setLadleGlow(on: boolean)
	local row = buildingRows[LADLE]
	if on and not ladleGlow and row then
		ladleGlow = make("UIStroke", { Color = Color3.fromRGB(244, 168, 20), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = row.button })
		TweenService:Create(ladleGlow :: UIStroke, TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Thickness = 5 }):Play()
	elseif not on and ladleGlow then
		ladleGlow:Destroy()
		ladleGlow = nil
	end
end

-- 단계 카드. PC는 위쪽 가운데(알림 카드 자리 바로 위, 보이는 동안 알림은 그 아래로 내려간다).
-- 휴대폰은 위쪽 카드 아래가 바로 냄비 자리라 가리지 않게 아래쪽 가운데(조이스틱과 점프 버튼 사이)에 둔다.
local GUIDE_H = 96
local GUIDE_W = 400
local guideHolder = make("Frame", { Name = "Guide", BackgroundTransparency = 1, Size = UDim2.fromOffset(GUIDE_W, GUIDE_H), AnchorPoint = Vector2.new(0.5, 0), Visible = false, Parent = gui })
local guideScale = make("UIScale", { Parent = guideHolder })
local guideFace = card({ Name = "Card", Size = UDim2.fromScale(1, 1), Depth = 5, Parent = guideHolder })
local guideStep = text({ Parent = guideFace, Size = UDim2.new(1, -120, 0, 20), Position = UDim2.fromOffset(16, 8), TextSize = 14, Color = C.inkSoft })
local guideTitle = text({ Parent = guideFace, Size = UDim2.new(1, -32, 0, 32), Position = UDim2.fromOffset(16, 28), Font = TITLE_FONT, TextSize = 24 })
local guideSub = text({ Parent = guideFace, Size = UDim2.new(1, -32, 0, 22), Position = UDim2.fromOffset(16, 60), TextSize = 15, Color = C.inkSoft })
local skipButton = make("TextButton", {
	Name = "Skip",
	Size = UDim2.fromOffset(92, 26),
	Position = UDim2.new(1, -10, 0, 8),
	AnchorPoint = Vector2.new(1, 0),
	BackgroundColor3 = C.creamDark,
	FontFace = BODY_FONT,
	TextSize = 14,
	TextColor3 = C.inkSoft,
	Text = T("건너뛰기", "Skip"),
	AutoButtonColor = true,
	Parent = guideFace,
}, { corner(10) })

local guideShown = false
local storeOpenedByGuide = false
local function setGuide(step: number?, title: string?, sub: string?)
	local show = step ~= nil
	if show then
		guideStep.Text = T("처음 해 보기 · " .. step .. "/3", "Getting started · " .. step .. "/3")
		guideTitle.Text = title or ""
		guideSub.Text = sub or ""
	end
	if compact then
		guideHolder.AnchorPoint = Vector2.new(0.5, 1)
		-- 상점이 열려 있으면 오른쪽을 상점이 덮으니, 왼쪽 버튼 줄과 상점 사이 빈 곳 가운데로
		local x = gui.AbsoluteSize.X / 2
		if storeOpen then
			local left = toggleHolder.AbsolutePosition.X + toggleHolder.AbsoluteSize.X
			local right = gui.AbsoluteSize.X - 10 - 340 * 0.85
			if right - left >= GUIDE_W * uiScale then
				x = (left + right) / 2
			end
		end
		guideHolder.Position = UDim2.new(0, x, 1, -14)
	else
		guideHolder.AnchorPoint = Vector2.new(0.5, 0)
		guideHolder.Position = UDim2.new(0.5, 0, 0, toastTop)
	end
	guideScale.Scale = uiScale
	-- PC에서 보이는 동안 알림 카드가 겹치지 않게 그 아래부터 띄운다
	toastShift = if show and not compact then (GUIDE_H + 8) * uiScale else 0
	if show ~= guideShown then
		guideShown = show
		guideHolder.Visible = show
		if show then
			guideScale.Scale = 0.6 * uiScale
			TweenService:Create(guideScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = uiScale }):Play()
		end
	end
end

local function clearTutorial()
	hideArrow()
	hideGateArrow()
	setLadleGlow(false)
	setGuide(nil)
end

local function finishTutorial(skipped: boolean)
	if tutorialFinished then
		return
	end
	tutorialFinished = true
	finishedAt = os.clock()
	clearTutorial()
	Remotes.Setting:FireServer("tutorial", true)
	if not skipped then
		toast(T("준비 끝!", "You're all set!"), T("건물을 모으고 재료를 날라 가게를 키워 봐요", "Grow your shop with buildings and ingredients"), true, 4.5)
	end
end

skipButton.MouseButton1Click:Connect(function()
	finishTutorial(true)
end)

local function updateTutorial()
	if not state then
		return
	end
	-- Studio의 "처음부터" 테스트(DebugFresh)로 다시 0이 되면 안내도 다시 보이게 (서버가 받았을 시간은 넉넉히 둔다)
	if tutorialFinished and not state.tutorialDone and os.clock() - finishedAt > 3 and totalBuildings() == 0 and next(state.found or {}) == nil then
		tutorialFinished = false
	end
	if tutorialFinished or state.tutorialDone or (state.rebirths or 0) > 0 then
		clearTutorial()
		return
	end
	if next(state.found or {}) ~= nil then
		-- 재료를 처음 가져왔다 = 마지막 단계까지 끝
		finishTutorial(false)
		return
	end
	local pot = myPot()
	local ladleCost = Economy.buildingCost(LADLE, 0, 1)
	if totalBuildings() == 0 and cookiesShown < ladleCost then
		hideGateArrow()
		setLadleGlow(false)
		if pot then
			showArrow(pot)
		end
		setGuide(1, T("냄비를 눌러 낙곱새를 만들어요", "Click the pot to cook stew"),
			T("자동 국자 값까지 모아 봐요  " .. Format.number(math.floor(cookiesShown)) .. " / " .. Format.number(ladleCost), "Save up for an auto ladle  " .. Format.number(math.floor(cookiesShown)) .. " / " .. Format.number(ladleCost)))
	elseif totalBuildings() == 0 then
		hideArrow()
		hideGateArrow()
		setLadleGlow(true)
		if not storeOpen then
			setStoreOpen(true)
			storeOpenedByGuide = true
		end
		setGuide(2, T("상점에서 자동 국자를 사요", "Buy an auto ladle in the shop"), T("국자가 대신 저어서 가만히 있어도 낙곱새가 쌓여요", "It stirs for you, so stew piles up on its own"))
	else
		hideArrow()
		setLadleGlow(false)
		-- 휴대폰에서 안내가 열어 준 상점은 국자를 사면 다시 닫는다 (화면을 거의 덮어서 바다 가는 길이 안 보인다)
		if storeOpenedByGuide then
			storeOpenedByGuide = false
			if compact and storeOpen then
				setStoreOpen(false)
			end
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local inSea = root ~= nil and root.Position.X > SEA_X
		local carrying = player:GetAttribute("Carrying") ~= nil or #(state.seaBag or {}) > 0
		if carrying then
			hideGateArrow()
			setGuide(3, T("재료를 들고 내 부지로 돌아가요", "Carry it back to your plot"), T("내 부지에 들어가면 바로 낙곱새로 바뀌어요", "It turns into stew as soon as you're home"))
		elseif inSea then
			hideGateArrow()
			setGuide(3, T("재료 가까이 가서 \"줍기\"를 눌러요", "Walk up to an ingredient and press \"Pick up\""), T("빙글빙글 도는 게 재료예요. 해파리와 덫은 피해요!", "The spinning things are ingredients. Avoid jellyfish and traps!"))
		else
			if root then
				showGateArrow((root.Position - SEA_GATE).Magnitude)
			end
			setGuide(3, T("바다에서 재료를 가져와요", "Fetch an ingredient from the sea"), T("광장 동쪽 \"바다 길\" 문으로 가요", "Head to the \"Sea Road\" gate east of the plaza"))
		end
	end
end

task.spawn(function()
	while true do
		updateTutorial()
		task.wait(0.25)
	end
end)

-- ---------------------------------------------------------------- 내 부지로 순간이동한 뒤 카메라 돌리기
-- 서버가 캐릭터를 부지 시작 자리(냄비를 보는 방향)로 옮겨도 카메라는 예전 방향을 그대로 본다.
-- 그러면 처음 들어온 사람이 냄비 대신 광장을 보게 되니, 도착하면 캐릭터 등 뒤에서 냄비 쪽을 보게 돌려 준다.
local function faceMyPotOnArrival(character: Model)
	task.spawn(function()
		local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
		if not root then
			return
		end
		for _ = 1, 60 do
			local pot = myPot()
			if pot and (root.Position - pot.Position).Magnitude < 45 then
				task.wait(0.1)
				local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
				if look.Magnitude < 0.1 then
					return
				end
				look = look.Unit
				workspace.CurrentCamera.CFrame = CFrame.lookAt(root.Position - look * 14 + Vector3.new(0, 7, 0), root.Position + look * 8)
				return
			end
			task.wait(0.1)
		end
	end)
end
player.CharacterAdded:Connect(faceMyPotOnArrival)
if player.Character then
	faceMyPotOnArrival(player.Character)
end

-- ---------------------------------------------------------------- 자리 비운 사이 번 낙곱새
local function awayText(seconds: number): (string, string)
	local hours = seconds // 3600
	local minutes = (seconds % 3600) // 60
	if hours > 0 then
		return hours .. "시간 " .. minutes .. "분", hours .. "h " .. minutes .. "m"
	end
	return minutes .. "분", minutes .. "m"
end

Remotes.Announce.OnClientEvent:Connect(function(kind, amount, seconds)
	if kind ~= "offline" then
		return
	end
	local ko, en = awayText(seconds)
	toast(
		T("자리 비운 " .. ko .. " 동안", "While you were away for " .. en),
		T("+" .. Format.number(amount, true) .. " 낙곱새를 끓여 놨어요", "+" .. Format.number(amount, true) .. " stew was cooked"),
		true,
		6
	)
	playSfx("win")
	bumpCounter(1.2)
end)

-- ---------------------------------------------------------------- 식재료 원정 · 바다 도감
local SeaData = require(Shared.SeaData)
local FarmData = require(Shared.FarmData)
local found: { [string]: boolean } = {}
local seaBag: { { id: string, zone: number } } = {} -- 안전 구역까지 가져와 가방에 넣은 바다 재료

-- 뜰채에 맞으면 날아간다. 캐릭터는 내 화면이 움직이는 것이라 서버가 아니라 여기서 속도를 준다.
Remotes.Knock.OnClientEvent:Connect(function(velocity: Vector3)
	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if rootPart and humanoid then
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		rootPart.AssemblyLinearVelocity = velocity
	end
end)

-- 뜰채를 휘두르면 휙 소리
local whoosh = make("Sound", { Name = "Sfx_whoosh", SoundId = "rbxassetid://15675024286", Volume = 0.6, Parent = SoundService })
local function watchTool(tool: Instance)
	if tool:IsA("Tool") and tool:GetAttribute("Tier") ~= nil and not tool:GetAttribute("Hooked") then
		tool:SetAttribute("Hooked", true)
		tool.Activated:Connect(function()
			local s = whoosh:Clone()
			s.PlaybackSpeed = 0.9 + math.random() * 0.2
			s.Parent = SoundService
			s:Play()
			s.Ended:Once(function()
				s:Destroy()
			end)
		end)
	end
end
local function watchCharacter(character: Model)
	character.ChildAdded:Connect(watchTool)
	for _, c in character:GetChildren() do
		watchTool(c)
	end
end
player.CharacterAdded:Connect(watchCharacter)
if player.Character then
	watchCharacter(player.Character)
end

-- 재료를 들고 있는 동안 뜨는 빨간 띠
local carryBanner = make("TextLabel", {
	Name = "CarryBanner",
	Size = UDim2.fromOffset(420, 40),
	Position = UDim2.new(0.5, 0, 1, -170),
	AnchorPoint = Vector2.new(0.5, 1),
	BackgroundColor3 = C.red,
	FontFace = TITLE_FONT,
	TextSize = 20,
	TextColor3 = C.cream,
	Visible = false,
	Parent = gui,
}, { corner(20) })
local function itemLabel(id: string): string
	local entry = SeaData.byId[id]
	if not entry then
		return id
	end
	local rarity = SeaData.Rarity[entry.item.rarity]
	return T(entry.item.name, entry.item.nameEn) .. " · " .. T(rarity.name, rarity.nameEn)
end
-- 바다 길(싸움 구역) 범위. 서버 Expedition과 같은 값: 항구 끝(1060)부터 깊은 바다 끝(1498, 물길 48칸 포함)까지
local SEA_FIGHT_START, SEA_FIGHT_END = 1060, 1498
-- 가방 글자: "가방 3/10"
local function bagText(): string
	if #seaBag == 0 then
		return ""
	end
	return T("  · 가방 ", "  · Bag ") .. #seaBag .. "/" .. SeaData.BAG_MAX
end
local function updateCarryBanner()
	local id = player:GetAttribute("Carrying")
	local stunned = player:GetAttribute("Stunned")
	if stunned == "jelly" then
		carryBanner.Visible = true
		carryBanner.BackgroundColor3 = Color3.fromRGB(200, 70, 150)
		carryBanner.TextColor3 = C.cream
		carryBanner.Text = T("해파리에 쏘였어요! 잠깐 못 움직여요", "Jellyfish sting! Can't move for a moment")
	elseif stunned then
		carryBanner.Visible = true
		carryBanner.BackgroundColor3 = Color3.fromRGB(40, 34, 48)
		carryBanner.TextColor3 = C.cream
		carryBanner.Text = T("먹물에 미끄러졌어요! 잠깐 못 움직여요", "Slipped on ink! Can't move for a moment")
	elseif id and player:GetAttribute("Swimming") then
		-- 물에서는 뜰채가 안 닿는다. 대신 해파리 조심.
		carryBanner.Visible = true
		carryBanner.BackgroundColor3 = Color3.fromRGB(40, 130, 180)
		carryBanner.TextColor3 = C.cream
		carryBanner.Text = T("헤엄 중 · 해파리 조심!  ", "Swimming · mind the jellyfish!  ") .. itemLabel(id)
	elseif id then
		-- 바다 길(싸움 구역)에서만 빨갛게 경고하고, 항구·광장·부지(안전 구역)에서는 차분한 크림색으로
		local character = player.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local p = rootPart and rootPart.Position
		local danger = p ~= nil and p.X > SEA_FIGHT_START and p.X < SEA_FIGHT_END and math.abs(p.Z) < 40
		carryBanner.Visible = true
		if danger then
			carryBanner.BackgroundColor3 = C.red
			carryBanner.TextColor3 = C.cream
			carryBanner.Text = T("항구까지 가져가요  ", "Get it to the harbor  ") .. itemLabel(id) .. bagText()
		else
			carryBanner.BackgroundColor3 = C.cream
			carryBanner.TextColor3 = C.ink
			-- 가방이 꽉 차서 못 넣었을 때만 머리에 인 채로 안전 구역에 있다
			carryBanner.Text = T("가방이 꽉 찼어요 · 내 부지로 가져가요  ", "Bag full · bring it home  ") .. itemLabel(id)
		end
	elseif player:GetAttribute("Leading") then
		-- 목장 동물을 데리고 다닐 때
		local n = tonumber(player:GetAttribute("Leading")) or 0
		carryBanner.Visible = true
		carryBanner.BackgroundColor3 = C.cream
		carryBanner.TextColor3 = C.ink
		local max = FarmData.maxFollowers(found)
		carryBanner.Text = T("동물 " .. n .. "/" .. max .. " · 헛간 앞 우리로 데려가요", "Animals " .. n .. "/" .. max .. " · lead them into the pen")
			.. (if n < max then T("  (더 잡을 수 있어요)", "  (catch more!)") else "")
	elseif #seaBag > 0 then
		-- 가방에 든 재료는 뜰채에 맞아도 안 떨어진다. 바다에서 더 모으거나 부지로 가져가면 된다.
		carryBanner.Visible = true
		carryBanner.BackgroundColor3 = C.cream
		carryBanner.TextColor3 = C.ink
		carryBanner.Text = T("가방 ", "Bag ") .. #seaBag .. "/" .. SeaData.BAG_MAX .. T(" · 더 모으거나 내 부지로 가져가요", " · fetch more or bring it home")
	else
		carryBanner.Visible = false
	end
	scaleOf(carryBanner).Scale = uiScale
end
task.spawn(function()
	while true do
		task.wait(0.3)
		if player:GetAttribute("Carrying") then
			updateCarryBanner()
		end
	end
end)
player:GetAttributeChangedSignal("Carrying"):Connect(updateCarryBanner)
player:GetAttributeChangedSignal("Stunned"):Connect(updateCarryBanner)
player:GetAttributeChangedSignal("Swimming"):Connect(updateCarryBanner)
player:GetAttributeChangedSignal("Leading"):Connect(updateCarryBanner)

Remotes.Announce.OnClientEvent:Connect(function(kind, info)
	if kind == "delivered" then
		local name = itemLabel(info.id)
		if info.isNew then
			toast(T("새 재료 발견!", "New ingredient!"), name .. "  +" .. Format.number(info.amount, true) .. T(" (처음이라 ×3)", " (first time ×3)"), true, 4)
		else
			toast(T("재료 배달 완료", "Delivered"), name .. "  +" .. Format.number(info.amount, true), false)
		end
		playSfx("win")
		bumpCounter(1.15)
		if info.tier then
			local tier = SeaData.NetTiers[info.tier]
			toast(T("뜰채 " .. info.tier .. "단계!", "Net level " .. info.tier .. "!"), T("구역 도감 완성 · 밀치는 거리 " .. tier.range .. "칸", "Zone complete · reach " .. tier.range), true, 5)
		end
	elseif kind == "deliveredMany" and typeof(info) == "table" then
		-- 가방째 배달: 재료 이름을 이어 붙이고 합계를 보여 준다
		local counts, order, newCount = {}, {}, 0
		for _, e in info.items do
			if not counts[e.id] then
				counts[e.id] = 0
				table.insert(order, e.id)
			end
			counts[e.id] += 1
			if e.isNew then
				newCount += 1
			end
		end
		local parts = {}
		for _, id in order do
			local entry = SeaData.byId[id]
			table.insert(parts, (if entry then T(entry.item.name, entry.item.nameEn) else id) .. " " .. counts[id])
		end
		local title = T("재료 " .. #info.items .. "개 배달 완료", "Delivered " .. #info.items .. " ingredients")
		if newCount > 0 then
			title ..= T(" · 새 재료 " .. newCount .. "개!", " · " .. newCount .. " new!")
		end
		toast(title, table.concat(parts, ", ") .. "  +" .. Format.number(info.amount, true), newCount > 0, 4)
		playSfx("win")
		bumpCounter(1.2)
		if info.tier then
			local tier = SeaData.NetTiers[info.tier]
			toast(T("뜰채 " .. info.tier .. "단계!", "Net level " .. info.tier .. "!"), T("구역 도감 완성 · 밀치는 거리 " .. tier.range .. "칸", "Zone complete · reach " .. tier.range), true, 5)
		end
	elseif kind == "bagged" and typeof(info) == "table" then
		toast(T("가방에 넣었어요", "Into the bag"), itemLabel(info.id) .. "  (" .. info.count .. "/" .. info.max .. T(") · 이제 안 떨어져요", ") · safe now"), false, 2.5)
		playSfx("tap")
	elseif kind == "bagFull" then
		toast(T("가방이 꽉 찼어요", "Bag is full"), T("내 부지로 가져가면 비워져요 (최대 " .. tostring(info) .. "개)", "Bring it home to empty it (max " .. tostring(info) .. ")"), false, 3)
	elseif kind == "knocked" then
		toast(T(tostring(info) .. "님 뜰채에 맞았어요", "Hit by " .. tostring(info)), T("들고 있던 재료를 떨어뜨렸어요", "You dropped your ingredient"), false)
	elseif kind == "stunned" then
		playSfx("tap")
	end
end)

-- ---------- 바다 도감 화면
local indexFace = card({ Name = "IndexToggle", Size = UDim2.fromOffset(120, 42), Position = UDim2.new(1, -144, 1, -12), AnchorPoint = Vector2.new(1, 1), Depth = 4, Parent = gui })
local indexHolder = indexFace.Parent :: Frame
local indexButton = make("TextButton", { Name = "Button", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, FontFace = TITLE_FONT, TextSize = 18, TextColor3 = C.ink, Text = T("도감", "Index"), Parent = indexFace })

local panelHolder = make("Frame", {
	Name = "SeaIndex",
	Size = UDim2.fromOffset(640, 520),
	Position = UDim2.fromScale(0.5, 0.5),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = C.shadow,
	Visible = false,
	ZIndex = 20,
	Parent = gui,
}, { corner(18) })
local panelScale = make("UIScale", { Parent = panelHolder })
local panel = make("Frame", { Name = "Face", Size = UDim2.new(1, 0, 1, -6), BackgroundColor3 = C.cream, ZIndex = 20, Parent = panelHolder }, { corner(18) })
make("UIPadding", { PaddingTop = UDim.new(0, 16), PaddingBottom = UDim.new(0, 16), PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18), Parent = panel })
local panelTitle = text({ Parent = panel, Size = UDim2.new(1, -270, 0, 34), Font = TITLE_FONT, TextSize = 28, Text = "" })
panelTitle.ZIndex = 21
local panelSub = text({ Parent = panel, Size = UDim2.new(1, -50, 0, 22), Position = UDim2.fromOffset(0, 36), TextSize = 15, Color = C.inkSoft, Text = "" })
panelSub.ZIndex = 21
local closeButton = make("TextButton", { Name = "Close", Size = UDim2.fromOffset(40, 40), Position = UDim2.new(1, 0, 0, -4), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = C.creamDark, FontFace = TITLE_FONT, TextSize = 22, TextColor3 = C.ink, Text = "X", ZIndex = 21, Parent = panel }, { corner(12) })

local columns = make("Frame", { Name = "Zones", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 330), Position = UDim2.fromOffset(0, 70), ZIndex = 21, Parent = panel })
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = columns })
local slotLabels: { [string]: { name: TextLabel, tag: TextLabel, face: Frame } } = {}
local zoneTitles: { TextLabel } = {}
for z, zone in SeaData.zones do
	local col = make("Frame", { Name = zone.id, BackgroundTransparency = 1, Size = UDim2.new(1 / 3, -8, 1, 0), LayoutOrder = z, ZIndex = 21, Parent = columns })
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = col })
	local title = text({ Parent = col, Size = UDim2.new(1, 0, 0, 26), Font = TITLE_FONT, TextSize = 20, Text = "" })
	title.ZIndex = 22
	zoneTitles[z] = title
	for k, it in zone.items do
		local slot = make("Frame", { Name = it.id, Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = C.creamDark, LayoutOrder = k, ZIndex = 22, Parent = col }, { corner(10) })
		local nameLabel = text({ Parent = slot, Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 3), TextSize = 16, Text = "" })
		nameLabel.ZIndex = 23
		local tagLabel = text({ Parent = slot, Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(8, 24), TextSize = 12, Text = "" })
		tagLabel.ZIndex = 23
		slotLabels[it.id] = { name = nameLabel, tag = tagLabel, face = slot }
	end
end

-- 도감 맨 아래: 오늘의 보물 (날마다 바뀌는 4종)
local treasureTitle = text({ Parent = panel, Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 408), Font = TITLE_FONT, TextSize = 18, Text = "" })
treasureTitle.ZIndex = 21
local treasureRow = make("Frame", { Name = "Treasures", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 436), ZIndex = 21, Parent = panel })
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = treasureRow })
local treasureSlots: { [string]: { name: TextLabel, face: Frame } } = {}
for k, it in SeaData.treasures do
	local slot = make("Frame", { Name = it.id, Size = UDim2.new(0.25, -6, 1, 0), BackgroundColor3 = C.creamDark, LayoutOrder = k, ZIndex = 22, Parent = treasureRow }, { corner(10) })
	local nameLabel = text({ Parent = slot, Size = UDim2.new(1, -12, 1, 0), Position = UDim2.fromOffset(6, 0), TextSize = 15, AlignX = Enum.TextXAlignment.Center, Text = "" })
	nameLabel.ZIndex = 23
	treasureSlots[it.id] = { name = nameLabel, face = slot }
end

-- 도감 탭: 바다 / 농장·목장
local indexTab = "sea"
local seaParts: { GuiObject } = { columns, treasureTitle, treasureRow }
local tabButtons: { [string]: TextButton } = {}
for k, info in { { "sea", T("바다", "Sea") }, { "farm", T("농장·목장", "Farm") } } do
	tabButtons[info[1]] = make("TextButton", {
		Name = "Tab_" .. info[1],
		Size = UDim2.fromOffset(100, 34),
		Position = UDim2.new(1, -50 - (3 - k) * 106, 0, -2),
		BackgroundColor3 = C.creamDark,
		FontFace = TITLE_FONT,
		TextSize = 18,
		TextColor3 = C.ink,
		Text = info[2],
		ZIndex = 21,
		Parent = panel,
	}, { corner(12) })
end

local farmPage = make("Frame", { Name = "FarmPage", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 410), Position = UDim2.fromOffset(0, 70), Visible = false, ZIndex = 21, Parent = panel })
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = farmPage })
local farmTitles: { TextLabel } = {}
local farmHints: { TextLabel } = {}
for z, zone in FarmData.zones do
	local col = make("Frame", { Name = zone.id, BackgroundTransparency = 1, Size = UDim2.new(0.5, -6, 1, 0), LayoutOrder = z, ZIndex = 21, Parent = farmPage })
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = col })
	local title = text({ Parent = col, Size = UDim2.new(1, 0, 0, 26), Font = TITLE_FONT, TextSize = 20, Text = "" })
	title.ZIndex = 22
	farmTitles[z] = title
	for k, it in zone.items do
		local slot = make("Frame", { Name = it.id, Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = C.creamDark, LayoutOrder = k, ZIndex = 22, Parent = col }, { corner(10) })
		local nameLabel = text({ Parent = slot, Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 3), TextSize = 16, Text = "" })
		nameLabel.ZIndex = 23
		local tagLabel = text({ Parent = slot, Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(8, 24), TextSize = 12, Text = "" })
		tagLabel.ZIndex = 23
		slotLabels[it.id] = { name = nameLabel, tag = tagLabel, face = slot }
	end
	local hint = text({
		Parent = col,
		Size = UDim2.new(1, 0, 0, 40),
		TextSize = 13,
		Color = C.inkSoft,
		Wrapped = true,
		Text = "",
	})
	farmHints[z] = hint
	hint.ZIndex = 22
	hint.LayoutOrder = 99
end

local function refreshFarmIndex()
	local count = 0
	for z, zone in FarmData.zones do
		local have = 0
		for _, it in zone.items do
			local slot = slotLabels[it.id]
			local rarity = SeaData.Rarity[it.rarity]
			if found[it.id] then
				have += 1
				slot.name.Text = T(it.name, it.nameEn)
				slot.name.TextColor3 = C.ink
				slot.face.BackgroundColor3 = C.cream
			else
				slot.name.Text = "???"
				slot.name.TextColor3 = C.inkSoft
				slot.face.BackgroundColor3 = C.creamDark
			end
			slot.tag.Text = T(rarity.name, rarity.nameEn) .. (if it.animal then " · " .. T(it.animal, it.animalEn or "") else "")
			slot.tag.TextColor3 = rarity.color
		end
		count += have
		local done = have == #zone.items
		if zone.id == "field" then
			local window = FarmData.comboWindow(found)
			farmHints[z].Text = T(
				"익은 채소를 밟으면 수확 · " .. window .. "초 안에 이어 거두면 콤보 최대 ×" .. FarmData.Combo.max .. (if done then "" else " · 다 모으면 콤보 시간 " .. FarmData.Perks.comboWindow .. "초"),
				"Step on ripe crops · chain within " .. window .. "s for up to ×" .. FarmData.Combo.max .. (if done then "" else " · complete for " .. FarmData.Perks.comboWindow .. "s")
			)
		else
			local max = FarmData.maxFollowers(found)
			farmHints[z].Text = T(
				"동물에 닿으면 따라와요 · " .. max .. "마리까지 줄줄이" .. (if done then "" else " · 다 모으면 " .. FarmData.Perks.maxFollowers .. "마리"),
				"Touch an animal to lead it · up to " .. max .. " at once" .. (if done then "" else " · complete for " .. FarmData.Perks.maxFollowers)
			)
		end
		farmHints[z].TextColor3 = if done then Color3.fromRGB(63, 138, 58) else C.inkSoft
		farmTitles[z].Text = T(zone.name, zone.nameEn) .. "  " .. have .. "/" .. #zone.items
		farmTitles[z].TextColor3 = if have == #zone.items then Color3.fromRGB(63, 138, 58) else C.ink
	end
	panelTitle.Text = T("농장·목장 도감  ", "Farm Index  ") .. count .. " / " .. FarmData.totalItems
	panelSub.Text = T("광장 서쪽 문 → 시골 장터 · 처음 얻은 재료는 세 배", "West plaza gate → Countryside · first finds pay ×3")
		.. (if count >= FarmData.totalItems then T("  ·  완성! 수입 +10%", "  ·  Done! Income +10%") else T("  ·  다 채우면 수입 +10%", "  ·  Complete for +10% income"))
end

local function refreshSeaIndex()
	local count = 0
	for id in found do
		if SeaData.byId[id] and not SeaData.byId[id].treasure then
			count += 1
		end
	end
	local tierIndex = SeaData.netTier(found)
	local tier = SeaData.NetTiers[tierIndex]
	panelTitle.Text = T("바다 도감  ", "Sea Index  ") .. count .. " / " .. SeaData.totalItems
	panelSub.Text = T(
		"뜰채 " .. tierIndex .. "단계 · 구역을 채우면 뜰채가 강해져요" .. (if count >= SeaData.totalItems then "  ·  완성! 수입 +10%" else "  ·  다 채우면 수입 +10%"),
		"Net level " .. tierIndex .. " · zones upgrade it" .. (if count >= SeaData.totalItems then "  ·  Done! Income +10%" else "  ·  Complete for +10% income")
	)
	for z, zone in SeaData.zones do
		local have = 0
		for _, it in zone.items do
			local slot = slotLabels[it.id]
			local rarity = SeaData.Rarity[it.rarity]
			if found[it.id] then
				have += 1
				slot.name.Text = T(it.name, it.nameEn)
				slot.name.TextColor3 = C.ink
				slot.face.BackgroundColor3 = C.cream
			else
				slot.name.Text = "???"
				slot.name.TextColor3 = C.inkSoft
				slot.face.BackgroundColor3 = C.creamDark
			end
			slot.tag.Text = T(rarity.name, rarity.nameEn)
			slot.tag.TextColor3 = rarity.color
		end
		zoneTitles[z].Text = T(zone.name, zone.nameEn) .. "  " .. have .. "/" .. #zone.items
		zoneTitles[z].TextColor3 = if have == #zone.items then Color3.fromRGB(63, 138, 58) else C.ink
	end
	local haveTreasure = 0
	for _, it in SeaData.treasures do
		local slot = treasureSlots[it.id]
		if found[it.id] then
			haveTreasure += 1
			slot.name.Text = T(it.name, it.nameEn)
			slot.name.TextColor3 = Color3.fromRGB(200, 50, 90)
			slot.face.BackgroundColor3 = Color3.fromRGB(255, 228, 234)
		else
			slot.name.Text = "???"
			slot.name.TextColor3 = C.inkSoft
			slot.face.BackgroundColor3 = C.creamDark
		end
	end
	treasureTitle.Text = T("오늘의 보물 (매일 저녁 8시, 서버에 하나)  ", "Daily treasures (8 PM KST, one per server)  ") .. haveTreasure .. "/" .. #SeaData.treasures
end

local function refreshIndex()
	for _, inst in seaParts do
		inst.Visible = indexTab == "sea"
	end
	farmPage.Visible = indexTab == "farm"
	for name, button in tabButtons do
		button.BackgroundColor3 = if name == indexTab then C.red else C.creamDark
		button.TextColor3 = if name == indexTab then C.cream else C.ink
	end
	if indexTab == "sea" then
		refreshSeaIndex()
	else
		refreshFarmIndex()
	end
end
for name, button in tabButtons do
	button.MouseButton1Click:Connect(function()
		indexTab = name
		refreshIndex()
		playSfx("tap", 0.05)
	end)
end

local function fitPanel()
	local size = gui.AbsoluteSize
	panelScale.Scale = math.min(1, (size.X - 24) / 640, (size.Y - 24) / 520)
end
indexButton.MouseButton1Click:Connect(function()
	panelHolder.Visible = not panelHolder.Visible
	if panelHolder.Visible then
		fitPanel()
		refreshIndex()
	end
	playSfx("tap", 0.05)
end)
closeButton.MouseButton1Click:Connect(function()
	panelHolder.Visible = false
	playSfx("tap", 0.05)
end)

Remotes.State.OnClientEvent:Connect(function(snapshot)
	found = snapshot.found or {}
	local before = #seaBag
	seaBag = snapshot.seaBag or {}
	if #seaBag ~= before then
		updateCarryBanner()
	end
	if panelHolder.Visible then
		refreshIndex()
	end
end)

-- 게임패스 버튼: 낙곱새 2배 (게임패스 번호가 정해져야 보인다)
local Passes = require(Shared.Passes)
local MarketplaceService = game:GetService("MarketplaceService")
local passFace = card({ Name = "PassToggle", Size = UDim2.fromOffset(120, 42), Position = UDim2.new(1, -272, 1, -12), AnchorPoint = Vector2.new(1, 1), Depth = 4, Color = C.red, ShadowColor = C.redDark, Parent = gui })
local passHolder = passFace.Parent :: Frame
passHolder.Visible = Passes.double.id ~= 0
local passButton = make("TextButton", { Name = "Button", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, FontFace = TITLE_FONT, TextSize = 18, TextColor3 = C.cream, Text = T("낙곱새 ×2", "Stew ×2"), Parent = passFace })
local ownsDouble = false
local function refreshPassButton()
	if ownsDouble then
		passFace.BackgroundColor3 = C.cream
		passHolder.BackgroundColor3 = C.shadow
		passButton.TextColor3 = C.ink
		passButton.Text = T("×2 적용 중", "×2 active")
	else
		passFace.BackgroundColor3 = C.red
		passHolder.BackgroundColor3 = C.redDark
		passButton.TextColor3 = C.cream
		passButton.Text = T("낙곱새 ×2", "Stew ×2")
	end
end
passButton.MouseButton1Click:Connect(function()
	playSfx("tap", 0.05)
	if not ownsDouble and Passes.double.id ~= 0 then
		MarketplaceService:PromptGamePassPurchase(player, Passes.double.id)
	end
end)
Remotes.State.OnClientEvent:Connect(function(snapshot)
	if (snapshot.doubleIncome == true) ~= ownsDouble then
		ownsDouble = snapshot.doubleIncome == true
		refreshPassButton()
	end
end)
-- 도감 완성 축하 창 (수입 +10% · 칭호 · 가구)
do -- (지역 변수 한도 때문에 블록 안에)
local showIndexComplete = function(kind: string)
	local sea = kind == "sea"
	local holder = make("Frame", { Name = "IndexComplete", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, ZIndex = 50, Parent = gui })
	local face = card({ Size = UDim2.fromOffset(400, 300), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Depth = 6, Parent = holder })
	for _, d in { face.Parent, face } do
		(d :: GuiObject).ZIndex = 51
	end
	local function line(y: number, h: number, str: string, size: number, color: Color3, font: Font?)
		local t = text({ Text = str, Size = UDim2.new(1, -40, 0, h), Position = UDim2.fromOffset(20, y), TextSize = size, Color = color, Font = font, AlignX = Enum.TextXAlignment.Center, Parent = face })
		t.ZIndex = 52
		return t
	end
	line(22, 40, if sea then T("바다 도감 완성!", "Sea Index complete!") else T("농장·목장 도감 완성!", "Farm Index complete!"), 30, C.ink, TITLE_FONT)
	line(70, 22, T("보상", "Rewards"), 15, C.inkSoft)
	line(100, 30, T("모든 수입 +10% (영구)", "All income +10% (forever)"), 22, C.red)
	line(138, 26, if sea then T("칭호 「바다 탐험가」", "Title: Sea Explorer") else T("칭호 「시골 농부」", "Title: Country Farmer"), 18, C.ink)
	line(168, 26, if sea then T("가구 「해파리 등불」 (가구 상점 → 특별)", "Decor: Jellyfish Lamp (Furniture → Special)") else T("가구 「허수아비」 (가구 상점 → 특별)", "Decor: Scarecrow (Furniture → Special)"), 18, C.ink)
	local okFace = card({ Size = UDim2.fromOffset(160, 46), Position = UDim2.new(0.5, 0, 1, -20), AnchorPoint = Vector2.new(0.5, 1), Color = C.red, ShadowColor = C.redDark, Depth = 4, Parent = face })
	for _, d in { okFace.Parent, okFace } do
		(d :: GuiObject).ZIndex = 52
	end
	local ok = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = T("좋아요!", "Nice!"), FontFace = BODY_FONT, TextSize = 20, TextColor3 = C.cream, ZIndex = 53, Parent = okFace })
	ok.MouseButton1Click:Connect(function()
		holder:Destroy()
		playSfx("tap", 0.05)
	end)
	playSfx("win")
	bumpCounter(1.25)
end

Remotes.Announce.OnClientEvent:Connect(function(kind, info)
	if kind == "indexComplete" then
		showIndexComplete(info.kind)
	elseif kind == "passBought" then
		toast(T("낙곱새 2배!", "Double stew!"), T("이제 모든 수입이 2배예요 · 고마워요!", "All income is doubled · thank you!"), true, 5)
		playSfx("win")
		bumpCounter(1.25)
	elseif kind == "bundleBought" then
		toast(T("한옥 꾸러미!", "Hanok bundle!"), T("꾸미기 → 한옥 탭에서 공짜로 놓아요 · 고마워요!", "Place them free from Decorate → Hanok · thank you!"), true, 5)
		playSfx("win")
	end
end)
end

-- ---------- 환생: 버튼은 환생할 수 있을 때만 빨강. 누르면 확인 창.
local rebirthFace = card({ Name = "RebirthToggle", Size = UDim2.fromOffset(120, 42), Position = UDim2.new(1, -400, 1, -12), AnchorPoint = Vector2.new(1, 1), Depth = 4, Parent = gui })
local rebirthHolder = rebirthFace.Parent :: Frame
local rebirthButton = make("TextButton", { Name = "Button", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, FontFace = TITLE_FONT, TextSize = 18, TextColor3 = C.ink, Text = T("환생", "Rebirth"), Parent = rebirthFace })

local rebirthPanelHolder = make("Frame", {
	Name = "RebirthPanel",
	Size = UDim2.fromOffset(440, if Passes.rebirthSkip.id ~= 0 or RunService:IsStudio() then 384 else 320),
	Position = UDim2.fromScale(0.5, 0.5),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = C.shadow,
	Visible = false,
	ZIndex = 20,
	Parent = gui,
}, { corner(18) })
local rebirthPanelScale = make("UIScale", { Parent = rebirthPanelHolder })
local rebirthPanel = make("Frame", { Name = "Face", Size = UDim2.new(1, 0, 1, -6), BackgroundColor3 = C.cream, ZIndex = 20, Parent = rebirthPanelHolder }, { corner(18) })
make("UIPadding", { PaddingTop = UDim.new(0, 16), PaddingBottom = UDim.new(0, 16), PaddingLeft = UDim.new(0, 20), PaddingRight = UDim.new(0, 20), Parent = rebirthPanel })
local function panelText(props): TextLabel
	props.Parent = rebirthPanel
	local label = text(props)
	label.ZIndex = 21
	return label
end
local rebirthTitle = panelText({ Size = UDim2.new(1, -50, 0, 34), Font = TITLE_FONT, TextSize = 28, Text = T("환생", "Rebirth") })
local rebirthClose = make("TextButton", { Name = "Close", Size = UDim2.fromOffset(40, 40), Position = UDim2.new(1, 0, 0, -4), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = C.creamDark, FontFace = TITLE_FONT, TextSize = 22, TextColor3 = C.ink, Text = "X", ZIndex = 21, Parent = rebirthPanel }, { corner(12) })
local rebirthMult = panelText({ Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 44), Font = TITLE_FONT, TextSize = 26, Rich = true, AlignX = Enum.TextXAlignment.Center, Text = "" })
local rebirthMultSub = panelText({ Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 84), TextSize = 14, Color = C.inkSoft, AlignX = Enum.TextXAlignment.Center, Text = T("모든 수입에 곱해져요", "Applies to all income") })
local barBack = make("Frame", { Name = "Bar", Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, 116), BackgroundColor3 = C.creamDark, ZIndex = 21, Parent = rebirthPanel }, { corner(13) })
local barFill = make("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.red, ZIndex = 22, Parent = barBack }, { corner(13) })
local barLabel = text({ Parent = barBack, TextSize = 14, AlignX = Enum.TextXAlignment.Center, Text = "" })
barLabel.ZIndex = 23
local rebirthGoalLine = panelText({ Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 146), TextSize = 14, Color = C.inkSoft, AlignX = Enum.TextXAlignment.Center, Text = "" })
panelText({
	Size = UDim2.new(1, 0, 0, 44),
	Position = UDim2.fromOffset(0, 178),
	TextSize = 15,
	Rich = true,
	Wrapped = true,
	AlignY = Enum.TextYAlignment.Top,
	Text = T(
		'<font color="#E2402A">처음으로</font>  낙곱새 · 건물 · 업그레이드\n<font color="#4E8A3A">그대로</font>  바다·농장 도감 · 달리기 신발 · 게임패스',
		'<font color="#E2402A">Reset</font>  stew · buildings · upgrades\n<font color="#4E8A3A">Kept</font>  sea & farm index · running shoes · game pass'
	),
})
local doRebirthHolder = make("Frame", { Name = "DoRebirth", Size = UDim2.new(1, 0, 0, 52), Position = UDim2.new(0, 0, 1, 0), AnchorPoint = Vector2.new(0, 1), BackgroundColor3 = C.shadow, ZIndex = 21, Parent = rebirthPanel }, { corner(14) })
local doRebirth = make("TextButton", { Name = "Face", Size = UDim2.new(1, 0, 1, -5), BackgroundColor3 = C.creamDark, FontFace = TITLE_FONT, TextSize = 22, TextColor3 = C.inkSoft, Text = "", AutoButtonColor = false, ZIndex = 22, Parent = doRebirthHolder }, { corner(14) })
-- 환생 건너뛰기 (로벅스): 낙곱새·건물은 그대로, 환생 횟수만 +1. 상품 번호가 정해져야 보인다 (Studio에서는 늘 보임).
local skipShown = Passes.rebirthSkip.id ~= 0 or RunService:IsStudio()
local skipHolder = make("Frame", { Name = "SkipRebirth", Size = UDim2.new(1, 0, 0, 52), Position = UDim2.new(0, 0, 1, -62), AnchorPoint = Vector2.new(0, 1), BackgroundColor3 = Color3.fromRGB(150, 110, 20), Visible = skipShown, ZIndex = 21, Parent = rebirthPanel }, { corner(14) })
local skipButton = make("TextButton", { Name = "Face", Size = UDim2.new(1, 0, 1, -5), BackgroundColor3 = Color3.fromRGB(244, 190, 60), FontFace = TITLE_FONT, TextSize = 19, TextColor3 = C.ink, RichText = true, Text = T("환생 건너뛰기 · ", "Skip to rebirth · ") .. Passes.rebirthSkip.price .. " R$", AutoButtonColor = true, ZIndex = 22, Parent = skipHolder }, { corner(14) })
make("TextLabel", { Name = "Sub", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.new(0, 0, 1, -18), FontFace = BODY_FONT, TextSize = 12, TextColor3 = C.ink, Text = T("낙곱새·건물은 그대로 · 환생만 +1", "Keep stew & buildings · +1 rebirth"), ZIndex = 23, Parent = skipButton })
skipButton.TextYAlignment = Enum.TextYAlignment.Top
make("UIPadding", { PaddingTop = UDim.new(0, 6), Parent = skipButton })
skipButton.MouseButton1Click:Connect(function()
	playSfx("tap", 0.05)
	if Passes.rebirthSkip.id == 0 then
		toast(T("상품 번호가 아직 없어요", "No product id yet"), T("Passes.luau의 rebirthSkip id를 채워 주세요", "Fill rebirthSkip id in Passes.luau"), false, 4)
		return
	end
	MarketplaceService:PromptProductPurchase(player, Passes.rebirthSkip.id)
end)

local function rebirthReady(): boolean
	return state ~= nil and (state.runBaked or 0) >= Economy.rebirthGoal(state.rebirths or 0)
end

local function refreshRebirth()
	if not state then
		return
	end
	local n = state.rebirths or 0
	local ready = rebirthReady()
	-- 버튼: 할 수 있을 때만 고추장 빨강
	rebirthFace.BackgroundColor3 = if ready then C.red else C.cream
	rebirthHolder.BackgroundColor3 = if ready then C.redDark else C.shadow
	rebirthButton.TextColor3 = if ready then C.cream else C.ink
	rebirthButton.Text = if n > 0 then T("환생 " .. n, "Rebirth " .. n) else T("환생", "Rebirth")
	if not rebirthPanelHolder.Visible then
		return
	end
	local now, nextMult = Economy.rebirthMultiplier(n), Economy.rebirthMultiplier(n + 1)
	rebirthTitle.Text = if n > 0 then T("환생 " .. n .. "번째 → " .. (n + 1) .. "번째", "Rebirth " .. n .. " → " .. (n + 1)) else T("첫 환생", "First rebirth")
	rebirthMult.Text = string.format('×%s  →  <font color="#E2402A">×%s</font>', Format.number(now, true), Format.number(nextMult, true))
	local goal = Economy.rebirthGoal(n)
	local have = math.min(state.runBaked or 0, goal)
	barFill.Size = UDim2.fromScale(math.clamp(have / goal, 0, 1), 1)
	barLabel.Text = Format.number(have) .. " / " .. Format.number(goal)
	barLabel.TextColor3 = if ready then C.cream else C.ink
	rebirthGoalLine.Text = T("이번 판에 번 낙곱새가 목표를 넘으면 환생할 수 있어요", "Bake enough stew this run to rebirth")
	doRebirth.BackgroundColor3 = if ready then C.red else C.creamDark
	doRebirthHolder.BackgroundColor3 = if ready then C.redDark else C.shadow
	doRebirth.TextColor3 = if ready then C.cream else C.inkSoft
	doRebirth.Text = if ready then T("환생하기", "Rebirth now") else T("아직 부족해요", "Not yet")
end

local function fitRebirthPanel()
	local size = gui.AbsoluteSize
	rebirthPanelScale.Scale = math.min(1, (size.X - 24) / 440, (size.Y - 24) / rebirthPanelHolder.Size.Y.Offset)
end
rebirthButton.MouseButton1Click:Connect(function()
	rebirthPanelHolder.Visible = not rebirthPanelHolder.Visible
	if rebirthPanelHolder.Visible then
		panelHolder.Visible = false
		fitRebirthPanel()
		refreshRebirth()
	end
	playSfx("tap", 0.05)
end)
rebirthClose.MouseButton1Click:Connect(function()
	rebirthPanelHolder.Visible = false
	playSfx("tap", 0.05)
end)
doRebirth.MouseButton1Click:Connect(function()
	playSfx("tap", 0.05)
	if rebirthReady() then
		Remotes.Buy:FireServer("rebirth", 0)
	end
end)
Remotes.State.OnClientEvent:Connect(refreshRebirth)
task.spawn(function()
	while true do
		task.wait(0.25)
		refreshRebirth()
	end
end)
Remotes.Purchased.OnClientEvent:Connect(function(kind, count)
	if kind == "rebirth" or kind == "rebirthSkip" then
		rebirthPanelHolder.Visible = false
		local sub = T("이제 모든 수입 ×", "All income ×") .. Format.number(Economy.rebirthMultiplier(count), true)
		if kind == "rebirthSkip" then
			sub ..= T(" · 낙곱새·건물은 그대로!", " · stew & buildings kept!")
		end
		toast(T("환생 " .. tostring(count) .. "번째!", "Rebirth " .. tostring(count) .. "!"), sub, true, 5)
		playSfx("win")
		bumpCounter(1.3)
	end
end)
Remotes.Announce.OnClientEvent:Connect(function(kind, info)
	if kind == "rebirth" and typeof(info) == "table" and info.self ~= player then
		toast(T(tostring(info.name) .. " 님이 환생!", tostring(info.name) .. " reborn!"), T("환생 " .. tostring(info.count) .. "번째", "Rebirth " .. tostring(info.count)), false, 3)
	end
end)

-- ---------- 칭호: 버튼을 누르면 칭호 창. 하나를 골라 달면 머리 위 이름표에 보인다.
local Titles = require(Shared.Titles)
local titleFace = card({ Name = "TitleToggle", Size = UDim2.fromOffset(120, 42), Position = UDim2.new(1, -656, 1, -12), AnchorPoint = Vector2.new(1, 1), Depth = 4, Parent = gui })
local titleHolder = titleFace.Parent :: Frame
local titleButton = make("TextButton", { Name = "Button", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, FontFace = TITLE_FONT, TextSize = 18, TextColor3 = C.ink, Text = T("칭호", "Titles"), Parent = titleFace })

local TITLE_W, TITLE_H = 460, 460
local titlePanelHolder = make("Frame", { Name = "TitlePanel", Size = UDim2.fromOffset(TITLE_W, TITLE_H), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C.shadow, Visible = false, ZIndex = 20, Parent = gui }, { corner(18) })
local titlePanelScale = make("UIScale", { Parent = titlePanelHolder })
local titlePanel = make("Frame", { Name = "Face", Size = UDim2.new(1, 0, 1, -6), BackgroundColor3 = C.cream, ZIndex = 20, Parent = titlePanelHolder }, { corner(18) })
make("UIPadding", { PaddingTop = UDim.new(0, 16), PaddingBottom = UDim.new(0, 16), PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18), Parent = titlePanel })
local titleHead = text({ Parent = titlePanel, Size = UDim2.new(1, -50, 0, 34), Font = TITLE_FONT, TextSize = 28, Text = T("칭호", "Titles") })
titleHead.ZIndex = 21
local titleCount = text({ Parent = titlePanel, Size = UDim2.new(1, -50, 0, 20), Position = UDim2.fromOffset(0, 36), TextSize = 14, Color = C.inkSoft, Text = "" })
titleCount.ZIndex = 21
local titleClose = make("TextButton", { Name = "Close", Size = UDim2.fromOffset(40, 40), Position = UDim2.new(1, 0, 0, -4), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = C.creamDark, FontFace = TITLE_FONT, TextSize = 22, TextColor3 = C.ink, Text = "X", ZIndex = 21, Parent = titlePanel }, { corner(12) })
local titleList = make("ScrollingFrame", { Name = "List", Size = UDim2.new(1, 0, 1, -66), Position = UDim2.fromOffset(0, 66), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = C.shadow, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 21, Parent = titlePanel })
make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = titleList })
make("UIPadding", { PaddingRight = UDim.new(0, 10), Parent = titleList })

local function titleProgress(): Titles.Progress
	local s = state or {}
	return { clicks = s.clicks or 0, totalBaked = s.totalBaked or 0, rebirths = s.rebirths or 0, found = s.found or {}, hearts = s.hearts or 0, decor = s.decor or {}, playTime = s.playTime or 0 }
end
local function titleOwned(): { [string]: boolean }
	return if state and state.ownedPasses then state.ownedPasses else {}
end

type TitleRow = { title: Titles.Title, pill: TextLabel, how: TextLabel, action: TextButton }
local titleRows: { TitleRow } = {}
for order, t in Titles.list do
	if not Titles.visible(t) then
		continue
	end
	local row = make("Frame", { Name = t.id, Size = UDim2.new(1, 0, 0, 56), BackgroundColor3 = C.creamDark, LayoutOrder = order, ZIndex = 22, Parent = titleList }, { corner(12) })
	local pillLabel = make("TextLabel", { Name = "Pill", Size = UDim2.fromOffset(0, 28), AutomaticSize = Enum.AutomaticSize.X, Position = UDim2.fromOffset(10, 6), BackgroundColor3 = t.color, FontFace = TITLE_FONT, TextSize = 16, TextColor3 = t.text or C.cream, Text = T(t.name, t.nameEn), ZIndex = 23, Parent = row }, { corner(14), make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }) })
	local how = text({ Parent = row, Size = UDim2.new(1, -130, 0, 16), Position = UDim2.fromOffset(12, 36), TextSize = 12, Color = C.inkSoft, Text = T(t.how, t.howEn) })
	how.ZIndex = 23
	local action = make("TextButton", { Name = "Action", Size = UDim2.fromOffset(100, 38), Position = UDim2.new(1, -8, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = C.cream, FontFace = TITLE_FONT, TextSize = 16, TextColor3 = C.ink, Text = "", AutoButtonColor = true, ZIndex = 23, Parent = row }, { corner(10) })
	table.insert(titleRows, { title = t, pill = pillLabel, how = how, action = action })
	action.MouseButton1Click:Connect(function()
		playSfx("tap", 0.05)
		local p, owned = titleProgress(), titleOwned()
		if Titles.unlocked(t, p, owned) then
			Remotes.Title:FireServer("equip", t.id)
		elseif t.pass then
			local pass = (Passes :: any)[t.pass]
			if pass and pass.id ~= 0 then
				MarketplaceService:PromptGamePassPurchase(player, pass.id)
			end
		end
	end)
end

local function refreshTitles()
	if not state then
		return
	end
	local p, owned = titleProgress(), titleOwned()
	local equipped = state.title or Titles.default
	local have, total = 0, 0
	for _, r in titleRows do
		local t = r.title
		local open = Titles.unlocked(t, p, owned)
		total += 1
		if open then
			have += 1
		end
		r.pill.BackgroundTransparency = if open then 0 else 0.55
		r.pill.TextTransparency = if open then 0 else 0.35
		if equipped == t.id then
			r.action.Text = T("다는 중", "Wearing")
			r.action.BackgroundColor3 = C.ink
			r.action.TextColor3 = C.cream
		elseif open then
			r.action.Text = T("달기", "Wear")
			r.action.BackgroundColor3 = C.red
			r.action.TextColor3 = C.cream
		elseif t.pass and t.pass ~= "double" then
			local pass = (Passes :: any)[t.pass]
			r.action.Text = tostring(pass.price) .. " R$"
			r.action.BackgroundColor3 = Color3.fromRGB(244, 190, 60)
			r.action.TextColor3 = C.ink
		elseif t.pass == "double" then
			r.action.Text = T("게임패스", "Game pass")
			r.action.BackgroundColor3 = C.cream
			r.action.TextColor3 = C.inkSoft
		else
			r.action.Text = T("잠김", "Locked")
			r.action.BackgroundColor3 = C.cream
			r.action.TextColor3 = C.inkSoft
		end
	end
	titleCount.Text = T("모은 칭호 ", "Collected ") .. have .. " / " .. total
end

-- 새로 열린 칭호 알림 (처음 받은 상태는 알리지 않는다)
local knownTitles: { [string]: boolean }? = nil
local function checkNewTitles()
	if not state then
		return
	end
	local p, owned = titleProgress(), titleOwned()
	local now = {}
	for _, t in Titles.list do
		if Titles.visible(t) and Titles.unlocked(t, p, owned) then
			now[t.id] = true
		end
	end
	if knownTitles then
		-- 한꺼번에 여러 개 생기면(큰 돈을 한 번에 벌 때 등) 알림 하나로 묶는다
		local fresh = {}
		for _, t in Titles.list do
			if now[t.id] and not knownTitles[t.id] then
				table.insert(fresh, T(t.name, t.nameEn))
			end
		end
		if #fresh == 1 then
			toast(T("새 칭호: ", "New title: ") .. fresh[1], T("프로필 → 칭호에서 달 수 있어요", "Wear it from Profile → Titles"), true, 4)
			playSfx("win")
		elseif #fresh > 1 then
			toast(T("새 칭호 " .. #fresh .. "개!", #fresh .. " new titles!"), table.concat(fresh, " · "), true, 5)
			playSfx("win")
		end
	end
	knownTitles = now
end

local function fitTitlePanel()
	local size = gui.AbsoluteSize
	titlePanelScale.Scale = math.min(1, (size.X - 24) / TITLE_W, (size.Y - 24) / TITLE_H)
end
titleButton.MouseButton1Click:Connect(function()
	titlePanelHolder.Visible = not titlePanelHolder.Visible
	if titlePanelHolder.Visible then
		panelHolder.Visible = false
		rebirthPanelHolder.Visible = false
		fitTitlePanel()
		refreshTitles()
	end
	playSfx("tap", 0.05)
end)
rebirthButton.MouseButton1Click:Connect(function()
	titlePanelHolder.Visible = false -- 환생 창과 겹치지 않게
end)
titleClose.MouseButton1Click:Connect(function()
	titlePanelHolder.Visible = false
	playSfx("tap", 0.05)
end)
Remotes.State.OnClientEvent:Connect(function()
	task.defer(function()
		checkNewTitles()
		if titlePanelHolder.Visible then
			refreshTitles()
		end
	end)
end)
Remotes.Announce.OnClientEvent:Connect(function(kind, info)
	if kind == "titleBought" and typeof(info) == "table" then
		local t = Titles.byId[info.id]
		if t then
			toast(T("칭호 " .. t.name .. "!", "Title " .. t.nameEn .. "!"), T("머리 위에 달았어요 · 고마워요!", "Now wearing it · thank you!"), true, 5)
			playSfx("win")
		end
	end
end)

-- ---------- 꾸미기 버튼: 누르면 꾸미기 모드 (Decor.client가 player 속성 "Decorating"을 보고 켠다)
local decorFace = card({ Name = "DecorToggle", Size = UDim2.fromOffset(120, 42), Position = UDim2.new(1, -528, 1, -12), AnchorPoint = Vector2.new(1, 1), Depth = 4, Parent = gui })
local decorHolder = decorFace.Parent :: Frame
local decorButton = make("TextButton", { Name = "Button", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, FontFace = TITLE_FONT, TextSize = 18, TextColor3 = C.ink, Text = T("꾸미기", "Decorate"), Parent = decorFace })
decorButton.MouseButton1Click:Connect(function()
	playSfx("tap", 0.05)
	player:SetAttribute("DecorMode", "place")
	player:SetAttribute("Decorating", true)
end)

-- ---------- 가구 상점 버튼: 같은 꾸미기 창을 상점으로 연다 (사면 보관함으로)
-- (Main은 지역 변수가 200개 한도에 가까워서, 새 화면 조각은 이 표 하나에 담는다)
local ui = {} :: any
ui.shopFace = card({ Name = "DecorShopToggle", Size = UDim2.fromOffset(120, 42), Position = UDim2.new(1, -272, 1, -12), AnchorPoint = Vector2.new(1, 1), Depth = 4, Parent = gui })
ui.shopHolder = ui.shopFace.Parent :: Frame
make("TextButton", { Name = "Button", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, FontFace = TITLE_FONT, TextSize = 18, TextColor3 = C.ink, Text = T("가구 상점", "Furniture"), Parent = ui.shopFace }).MouseButton1Click:Connect(function()
	playSfx("tap", 0.05)
	player:SetAttribute("DecorMode", "shop")
	player:SetAttribute("Decorating", true)
end)

-- ---------- 프로필: 칭호 · 도감 · 환생 버튼을 한 창에 모은다 (아래 버튼 줄을 줄이려고)
ui.profileFace = card({ Name = "ProfileToggle", Size = UDim2.fromOffset(120, 42), Position = UDim2.new(1, -144, 1, -12), AnchorPoint = Vector2.new(1, 1), Depth = 4, Parent = gui })
ui.profileHolder = ui.profileFace.Parent :: Frame
ui.profilePanelHolder = make("Frame", { Name = "ProfilePanel", Size = UDim2.fromOffset(440, 250), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C.shadow, Visible = false, ZIndex = 20, Parent = gui }, { corner(18) })
do
	local profileScale = make("UIScale", { Parent = ui.profilePanelHolder })
	ui.fitProfilePanel = function()
		local size = gui.AbsoluteSize
		profileScale.Scale = math.min(1, (size.X - 24) / 440, (size.Y - 24) / 250)
	end
end
do
	local profileFace, profilePanelHolder, fitProfilePanel = ui.profileFace, ui.profilePanelHolder, ui.fitProfilePanel
	local profileButton = make("TextButton", { Name = "Button", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, FontFace = TITLE_FONT, TextSize = 18, TextColor3 = C.ink, Text = T("프로필", "Profile"), Parent = profileFace })
	-- 환생할 수 있으면 프로필 버튼 오른쪽 위에 빨간 점
	local dot = make("Frame", { Name = "Dot", Size = UDim2.fromOffset(14, 14), Position = UDim2.new(1, -2, 0, 2), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C.red, Visible = false, ZIndex = 5, Parent = profileFace }, { corner(7) })
	make("UIStroke", { Color = C.cream, Thickness = 2, Parent = dot })
	local function refreshDot()
		dot.Visible = rebirthFace.BackgroundColor3 == C.red
	end
	rebirthFace:GetPropertyChangedSignal("BackgroundColor3"):Connect(refreshDot)
	refreshDot()

	local face = make("Frame", { Name = "Face", Size = UDim2.new(1, 0, 1, -6), BackgroundColor3 = C.cream, ZIndex = 20, Parent = profilePanelHolder }, { corner(18) })
	local nameLabel = make("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -90, 0, 34), Position = UDim2.fromOffset(24, 18), FontFace = TITLE_FONT, TextSize = 26, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = player.DisplayName, ZIndex = 21, Parent = face })
	local titleLine = make("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -48, 0, 24), Position = UDim2.fromOffset(24, 56), FontFace = BODY_FONT, TextSize = 17, TextColor3 = C.inkSoft, TextXAlignment = Enum.TextXAlignment.Left, RichText = true, Text = "", ZIndex = 21, Parent = face })
	local multLine = make("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -48, 0, 52), Position = UDim2.fromOffset(24, 86), FontFace = BODY_FONT, TextSize = 16, TextColor3 = C.inkSoft, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, RichText = true, Text = "", ZIndex = 21, Parent = face })
	local close = make("TextButton", { Name = "Close", Size = UDim2.fromOffset(40, 40), Position = UDim2.new(1, -16, 0, 14), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = C.creamDark, FontFace = TITLE_FONT, TextSize = 22, TextColor3 = C.ink, Text = "X", ZIndex = 21, Parent = face }, { corner(12) })
	_ = nameLabel

	-- 칭호 · 도감 · 환생 버튼을 이 창 아래로 옮긴다 (누르면 프로필 창은 닫고 그 창을 연다)
	for i, holder in { titleHolder, indexHolder, rebirthHolder } do
		holder.Parent = face
		holder.AnchorPoint = Vector2.new(0, 1)
		holder.Position = UDim2.new(0, 24 + (i - 1) * 136, 1, -20)
		for _, d in holder:GetDescendants() do
			if d:IsA("GuiObject") then
				d.ZIndex = 22
			end
		end
		holder.ZIndex = 21
		local b = holder:FindFirstChild("Button", true) :: TextButton
		b.MouseButton1Click:Connect(function()
			profilePanelHolder.Visible = false
		end)
	end

	local function fmtMult(m: number): string
		local str = string.format("%.2f", m):gsub("0+$", ""):gsub("%.$", "")
		return "×" .. str
	end
	local function refreshProfile()
		if not state then
			return
		end
		local t = Titles.byId[state.title or Titles.default] or Titles.byId[Titles.default]
		titleLine.Text = T("칭호  ", "Title  ") .. string.format('<font color="#%s">%s</font>', t.color:ToHex(), T(t.name, t.nameEn))
		local rebirthMult = Economy.rebirthMultiplier(state.rebirths or 0)
		local index = Titles.indexBonus(state.found or {})
		local pass = if ownsDouble then Passes.double.multiplier else 1
		local parts = { T("환생 ", "Rebirth ") .. fmtMult(rebirthMult) }
		table.insert(parts, T("도감 +", "Index +") .. math.floor(index * 100 + 0.5) .. "%")
		if ownsDouble then
			table.insert(parts, T("게임패스 ", "Pass ") .. fmtMult(pass))
		end
		multLine.Text = T("모든 수입 ", "All income ") .. '<font color="#E2402A">' .. fmtMult(rebirthMult * (1 + index) * pass) .. "</font>\n" .. table.concat(parts, "  ·  ")
	end

	profileButton.MouseButton1Click:Connect(function()
		profilePanelHolder.Visible = not profilePanelHolder.Visible
		if profilePanelHolder.Visible then
			panelHolder.Visible = false
			rebirthPanelHolder.Visible = false
			titlePanelHolder.Visible = false
			fitProfilePanel()
			refreshProfile()
		end
		playSfx("tap", 0.05)
	end)
	close.MouseButton1Click:Connect(function()
		profilePanelHolder.Visible = false
		playSfx("tap", 0.05)
	end)
	Remotes.State.OnClientEvent:Connect(function()
		task.defer(function()
			if profilePanelHolder.Visible then
				refreshProfile()
			end
		end)
	end)
end
-- 꾸미는 동안은 아래 버튼 줄과 상점·창을 치워 화면을 넓게 쓴다
local storeWasOpen = false
player:GetAttributeChangedSignal("Decorating"):Connect(function()
	local on = player:GetAttribute("Decorating") == true
	if on then
		storeWasOpen = storeOpen
		setStoreOpen(false)
		panelHolder.Visible = false
		rebirthPanelHolder.Visible = false
	elseif storeWasOpen and not compact then
		setStoreOpen(true)
	end
	for _, holder in { toggleHolder, decorHolder, ui.shopHolder, ui.profileHolder } do
		holder.Visible = not on
	end
	if on then
		titlePanelHolder.Visible = false
		ui.profilePanelHolder.Visible = false
	end
	-- 2배 게임패스 버튼은 아직 안 샀을 때만 (산 뒤에는 프로필 창에 적용 중으로 보인다)
	passHolder.Visible = not on and Passes.double.id ~= 0 and not ownsDouble
end)

-- 도감 버튼 자리: PC는 상점 버튼 왼쪽, 휴대폰은 상점 버튼 바로 아래
local function placeIndexButton()
	task.defer(function()
		local s = if compact then 0.85 else 1
		-- 아래 버튼 줄: 프로필(칭호·도감·환생) · 가구 상점 · 꾸미기 · (2배 게임패스)
		local profileHolder, shopHolder = ui.profileHolder, ui.shopHolder
		for _, holder in { profileHolder, shopHolder, decorHolder, passHolder } do
			scaleOf(holder).Scale = s
		end
		local passShown = Passes.double.id ~= 0 and not ownsDouble
		if compact then
			-- 휴대폰: 왼쪽에 세로로
			profileHolder.AnchorPoint = Vector2.new(0, 0.5)
			profileHolder.Position = UDim2.new(0, 10, 0.42, 50 * s)
			shopHolder.AnchorPoint = Vector2.new(0, 0.5)
			shopHolder.Position = UDim2.new(0, 10, 0.42, 100 * s)
			decorHolder.AnchorPoint = Vector2.new(0, 0.5)
			decorHolder.Position = UDim2.new(0, 10, 0.42, 150 * s)
			passHolder.AnchorPoint = Vector2.new(0, 0.5)
			passHolder.Position = UDim2.new(0, 10, 0.42, 200 * s)
			carryBanner.Position = UDim2.new(0.5, 0, 0, toastTop)
			carryBanner.AnchorPoint = Vector2.new(0.5, 0)
		else
			profileHolder.AnchorPoint = Vector2.new(1, 1)
			profileHolder.Position = UDim2.new(1, -144, 1, -12)
			shopHolder.AnchorPoint = Vector2.new(1, 1)
			shopHolder.Position = UDim2.new(1, -272, 1, -12)
			decorHolder.AnchorPoint = Vector2.new(1, 1)
			decorHolder.Position = UDim2.new(1, -400, 1, -12)
			passHolder.AnchorPoint = Vector2.new(1, 1)
			passHolder.Position = UDim2.new(1, -528, 1, -12)
			carryBanner.Position = UDim2.new(0.5, 0, 1, -170)
			carryBanner.AnchorPoint = Vector2.new(0.5, 1)
		end
		scaleOf(carryBanner).Scale = uiScale
		fitPanel()
		fitRebirthPanel()
		fitTitlePanel()
		ui.fitProfilePanel()
	end)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeIndexButton)
-- 2배 게임패스를 사면 그 버튼이 빠지니 줄을 다시 놓는다
do
	local lastOwned = ownsDouble
	Remotes.State.OnClientEvent:Connect(function()
		task.defer(function()
			if ownsDouble ~= lastOwned then
				lastOwned = ownsDouble
				passHolder.Visible = Passes.double.id ~= 0 and not ownsDouble and player:GetAttribute("Decorating") ~= true
				placeIndexButton()
			end
		end)
	end)
end
player:GetAttributeChangedSignal("DebugLayout"):Connect(placeIndexButton)
placeIndexButton()

-- ---------------------------------------------------------------- 오늘의 보물
-- 서버가 workspace 속성(TreasureState · TreasureId · TreasureStart · TreasureEnd · TreasureHolder · TreasureWinner)으로 알려 준다.
local PINK = '<font color="#D8325A">'

local function treasureName(id: any): string
	local entry = SeaData.byId[tostring(id)]
	return if entry then T(entry.item.name, entry.item.nameEn) else "?"
end

local function longClock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	if s >= 3600 then
		return string.format("%d:%02d:%02d", s // 3600, s % 3600 // 60, s % 60)
	end
	return clock(s)
end

local function updateTreasureChip()
	local state = workspace:GetAttribute("TreasureState")
	local start = tonumber(workspace:GetAttribute("TreasureStart"))
	local finish = tonumber(workspace:GetAttribute("TreasureEnd"))
	if not state or not start or not finish then
		treasureChip.Visible = false
		return
	end
	local now = workspace:GetServerTimeNow()
	local name = treasureName(workspace:GetAttribute("TreasureId"))
	local holder = workspace:GetAttribute("TreasureHolder")
	local text
	if state == "ground" then
		text = T("보물 " .. PINK .. name .. "</font> · 깊은 바다 끝 · ", "Treasure " .. PINK .. name .. "</font> · end of Deep Sea · ") .. clock(finish - now)
	elseif state == "carried" then
		if holder == player.DisplayName then
			text = PINK .. T("보물을 내 부지로!", "Bring the treasure home!") .. "</font> · " .. clock(finish - now)
		else
			text = T(tostring(holder) .. "님이 보물을 들고 있어요 · ", tostring(holder) .. " has the treasure · ") .. clock(finish - now)
		end
	elseif state == "claimed" then
		text = T("오늘의 보물 주인 ", "Today's treasure: ") .. PINK .. tostring(workspace:GetAttribute("TreasureWinner")) .. "</font>"
	elseif start - now <= 3600 then
		text = T("오늘의 보물 " .. PINK .. name .. "</font> · ", "Treasure " .. PINK .. name .. "</font> in ") .. longClock(start - now)
	end
	treasureChip.Visible = text ~= nil
	treasureChip.Text = text or ""
end
task.spawn(function()
	while true do
		pcall(updateTreasureChip)
		task.wait(0.25)
	end
end)

Remotes.Announce.OnClientEvent:Connect(function(kind, info)
	if typeof(info) ~= "table" then
		return
	end
	if kind == "treasureSpawned" then
		local _, subLabel = toast(T("오늘의 보물 등장!", "Daily treasure!"), "", true, 8)
		local name = treasureName(info.id)
		countdown(subLabel, 8, function()
			return T(name .. " · 깊은 바다 끝 제단 · 먼저 가져가면 내 것!", name .. " · altar at the end of the Deep Sea · first one home wins!")
		end)
		playSfx("golden")
	elseif kind == "treasureTaken" then
		if info.name == player.DisplayName then
			toast(T("보물을 주웠어요!", "You got the treasure!"), T("내 부지까지 달려요 · 모두가 노려요", "Run home · everyone is after you"), true, 4)
		else
			toast(T(info.name .. "님이 보물을 주웠어요", info.name .. " grabbed the treasure"), T("바다 길에서 뜰채로 떨어뜨릴 수 있어요", "Knock it loose with your net on the sea road"), false, 4)
		end
		playSfx("golden")
	elseif kind == "treasureDropped" then
		toast(T("보물이 떨어졌어요!", "Treasure dropped!"), T(info.name .. "님이 놓쳤어요 · 빨리 주워요", info.name .. " lost it · grab it!"), true, 4)
		playSfx("golden")
	elseif kind == "treasureClaimed" then
		if info.name == player.DisplayName then
			toast(T("오늘의 보물은 내 것!", "The treasure is yours!"), treasureName(info.id) .. "  +" .. Format.number(info.amount, true) .. (if info.isNew then T(" (처음이라 ×3)", " (first ×3)") else ""), true, 6)
			bumpCounter(1.25)
		else
			toast(T(info.name .. "님이 차지했어요", info.name .. " won it"), T("오늘의 보물 " .. treasureName(info.id) .. " · 내일 저녁 8시에 또 나와요", "Today's treasure · back tomorrow at 8 PM KST"), false, 5)
		end
		playSfx("win")
	elseif kind == "treasureExpired" then
		toast(T("보물이 바다로 돌아갔어요", "The treasure slipped away"), T("내일 저녁 8시에 다시 나와요", "Back tomorrow at 8 PM KST"), false, 4)
	end
end)

-- ---------------------------------------------------------------- 시골 장터 (밭·목장)
local function farmLabel(id: string): string
	local entry = FarmData.byId[id]
	if not entry then
		return id
	end
	local rarity = SeaData.Rarity[entry.item.rarity]
	return T(entry.item.name, entry.item.nameEn) .. " · " .. T(rarity.name, rarity.nameEn)
end

-- 세상 속 한 지점 위로 숫자가 톡 튀어 오른다 (수확한 자리)
local function worldPop(position: Vector3, line: string, color: Color3, size: number)
	local camera = workspace.CurrentCamera
	local point, onScreen = camera:WorldToViewportPoint(position)
	if not onScreen then
		return
	end
	local label = text({
		Parent = gui,
		Size = UDim2.fromOffset(260, 40),
		Position = UDim2.fromOffset(point.X, point.Y - 36),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Font = TITLE_FONT,
		TextSize = size,
		Color = color,
		AlignX = Enum.TextXAlignment.Center,
		Text = line,
	})
	make("UIStroke", { Color = C.redDark, Thickness = 2.5, Parent = label })
	local pop = make("UIScale", { Scale = 0.4, Parent = label })
	TweenService:Create(pop, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = uiScale }):Play()
	TweenService:Create(label, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = label.Position - UDim2.fromOffset(0, 80), TextTransparency = 1 }):Play()
	task.delay(1, label.Destroy, label)
end

local function animalName(id: string): string
	local entry = FarmData.byId[id]
	return if entry then T(entry.item.animal or "", entry.item.animalEn or "") else ""
end

Remotes.Announce.OnClientEvent:Connect(function(kind, info)
	if typeof(info) ~= "table" then
		return
	end
	if kind == "harvested" then
		local line = "+" .. Format.number(info.amount, true)
		if (info.combo or 1) > 1 then
			line ..= T("  콤보 " .. info.combo .. " ×", "  combo " .. info.combo .. " ×") .. string.format("%g", info.mult)
		end
		local entry = FarmData.byId[info.id]
		local color = C.cream
		if entry and entry.item.rarity ~= "common" then
			color = SeaData.Rarity[entry.item.rarity].color:Lerp(C.cream, 0.2)
		end
		worldPop(Vector3.new(info.x, info.y, info.z), line, color, if (info.combo or 1) >= 5 then 32 else 26)
		-- 콤보가 이어질수록 소리가 조금씩 높아진다
		local template = sfxTemplates.pop
		if template then
			local sound = template:Clone()
			sound.PlaybackSpeed = 1 + math.min(info.combo or 1, 12) * 0.05
			sound.Parent = SoundService
			sound:Play()
			task.delay(2, sound.Destroy, sound)
		end
		if info.isNew then
			toast(T("새 채소 발견!", "New crop!"), farmLabel(info.id) .. "  +" .. Format.number(info.amount, true) .. T(" (처음이라 ×3)", " (first ×3)"), true, 4)
			playSfx("win")
		end
		bumpCounter(1.08)
	elseif kind == "caught" then
		local name = animalName(info.id)
		toast(T(name .. " 잡았어요!", "Caught a " .. name .. "!"), T("졸졸 따라와요 · " .. info.count .. "/" .. info.max .. " · 우리로 데려가요", "It follows you · " .. info.count .. "/" .. info.max .. " · lead it to the pen"), false, 2.5)
		playSfx("buy")
	elseif kind == "escaped" then
		local name = animalName(info.id)
		toast(T(name .. subjectJosa(name) .. " 도망갔어요", "The " .. name .. " ran off"), T("너무 멀어지면 목장으로 돌아가요", "Animals go home if you get too far"), false, 3)
	elseif kind == "farmComplete" then
		if info.zone == FarmData.FIELD then
			toast(T("밭 도감 완성!", "Field complete!"), T("콤보 시간 " .. FarmData.Combo.window .. "초 → " .. FarmData.Perks.comboWindow .. "초", "Combo window " .. FarmData.Combo.window .. "s → " .. FarmData.Perks.comboWindow .. "s"), true, 5)
		else
			toast(T("목장 도감 완성!", "Ranch complete!"), T("이제 동물 " .. FarmData.Perks.maxFollowers .. "마리까지 데려가요", "Lead up to " .. FarmData.Perks.maxFollowers .. " animals now"), true, 5)
		end
		playSfx("win")
	elseif kind == "penned" then
		local names, anyNew = {}, false
		for _, row in info.items do
			table.insert(names, farmLabel(row.id) .. (if row.isNew then T(" (처음이라 ×3)", " (first ×3)") else ""))
			anyNew = anyNew or row.isNew
		end
		toast(if anyNew then T("새 재료 발견!", "New ingredient!") else T("우리에 넣었어요", "Penned!"), "+" .. Format.number(info.total, true) .. "  " .. table.concat(names, ", "), anyNew, 4)
		playSfx("win")
		bumpCounter(1.15)
	end
end)


-- ---------------------------------------------------------------- 일일 미션
-- PC: 왼쪽 아래 낙곱새 카드 위쪽에 늘 보이는 작은 카드 (제목을 누르면 접고 편다).
-- 휴대폰: 왼쪽 버튼 줄의 "미션" 버튼을 누르면 화면 가운데에 같은 카드가 뜬다.
local Missions = require(Shared.Missions)
local GREEN = Color3.fromRGB(78, 138, 58)
local MISSION_W, ROW_H = 340, 30

local missionCard = card({ Name = "Missions", Size = UDim2.fromOffset(MISSION_W, 40 + 3 * ROW_H + 15), Position = UDim2.new(0, 14, 1, -232), AnchorPoint = Vector2.new(0, 1), Depth = 5, Parent = gui })
local missionHolder = missionCard.Parent :: Frame
local missionHeader = make("TextButton", { Name = "Header", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), Text = "", AutoButtonColor = false, Parent = missionCard })
local missionTitle = text({ Parent = missionHeader, Size = UDim2.new(0.5, 0, 1, 0), Position = UDim2.fromOffset(14, 2), Font = TITLE_FONT, TextSize = 19, Text = T("미션", "Missions") })
local missionInfo = text({ Parent = missionHeader, Size = UDim2.new(1, -80, 1, 0), Position = UDim2.fromOffset(66, 2), TextSize = 13, Color = C.inkSoft, AlignX = Enum.TextXAlignment.Right, Text = "" })
local missionClose = make("TextButton", { Name = "Close", Size = UDim2.fromOffset(30, 30), Position = UDim2.new(1, -6, 0, 4), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = C.creamDark, FontFace = TITLE_FONT, TextSize = 18, TextColor3 = C.ink, Text = "X", Visible = false, Parent = missionCard }, { corner(10) })

local missionRows = {}
for i = 1, 3 do
	local row = make("Frame", { Name = "Row" .. i, BackgroundColor3 = C.creamDark, Size = UDim2.new(1, -20, 0, ROW_H - 4), Position = UDim2.fromOffset(10, 36 + (i - 1) * ROW_H), Parent = missionCard }, { corner(8) })
	local fill = make("Frame", { Name = "Fill", BackgroundColor3 = Color3.fromRGB(246, 214, 160), Size = UDim2.fromScale(0, 1), Parent = row }, { corner(8) })
	local label = text({ Parent = row, Size = UDim2.new(1, -100, 1, 0), Position = UDim2.fromOffset(10, 0), TextSize = 14, Text = "" })
	label.RichText = true -- 미션 이름 뒤에 상을 작은 주황 글씨로
	local count = text({ Parent = row, Size = UDim2.new(0, 84, 1, 0), Position = UDim2.new(1, -94, 0, 0), TextSize = 14, AlignX = Enum.TextXAlignment.Right, Text = "" })
	missionRows[i] = { row = row, fill = fill, label = label, count = count }
end

local missionState = nil
local missionLeft = 0
local missionNext: number? = nil -- 셋 다 끝냈을 때 다음 세트까지 남은 초
local missionNextAt: number? = nil -- 위 값을 받은 순간 기준으로 다음 세트가 나오는 os.clock() 시각 (초마다 줄어드는 시계용)
local missionRound = 1 -- 오늘 몇 번째 세트
local missionReward: { each: number, all: number }? = nil -- 지금 끝내면 받을 상 (서버가 계산)
local missionFolded = false
local missionPhoneOpen = false

-- 배경 음악 켜고 끄기 (Music.client가 내 플레이어 속성 MusicOff를 본다). PC는 미션 카드 위, 휴대폰은 왼쪽 버튼 줄 맨 아래.
local musicFace = card({ Name = "MusicToggle", Size = UDim2.fromOffset(120, 36), Position = UDim2.new(0, 14, 1, -310), AnchorPoint = Vector2.new(0, 1), Depth = 4, Parent = gui })
local musicHolder = musicFace.Parent :: Frame
local musicButton = make("TextButton", { Name = "Button", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, FontFace = TITLE_FONT, TextSize = 16, TextColor3 = C.ink, Text = "", Parent = musicFace })
local function refreshMusicButton()
	musicButton.Text = if player:GetAttribute("MusicOff") == true then T("음악 켜기", "Music on") else T("음악 끄기", "Music off")
end
refreshMusicButton()
-- 서버가 저장해 둔 설정을 들어올 때 넣어 주므로 속성이 바뀔 때마다 글씨를 맞춘다
player:GetAttributeChangedSignal("MusicOff"):Connect(refreshMusicButton)
musicButton.MouseButton1Click:Connect(function()
	local off = player:GetAttribute("MusicOff") ~= true
	player:SetAttribute("MusicOff", off) -- 바로 반응하도록 내 화면에서 먼저 바꾸고
	Remotes.Setting:FireServer("music", off) -- 서버에 저장을 부탁한다
	playSfx("tap", 0.05)
end)

local function progressText(def, progress: number): string
	if def.kind == "play" then
		return string.format("%d/%d", math.floor(progress / 60), math.floor(def.target / 60)) .. T("분", " min")
	end
	return string.format("%d/%d", math.floor(progress), def.target)
end

local function refreshMissions()
	local m = missionState
	local doneCount = 0
	for i, r in missionRows do
		local slot = m and m.slots and m.slots[i]
		local def = slot and Missions.byId[slot.id]
		if not def then
			r.label.Text = "…"
			r.count.Text = ""
			r.fill.Size = UDim2.fromScale(0, 1)
			continue
		end
		r.label.Text = T(def.ko, def.en)
		if not slot.done and missionReward then
			r.label.Text ..= string.format('  <font size="12" color="#B5651D">+%s</font>', Format.number(missionReward.each))
		end
		if slot.done then
			doneCount += 1
			r.count.Text = T("완료", "Done")
			r.count.TextColor3 = GREEN
			r.label.TextColor3 = C.inkSoft
			r.fill.BackgroundColor3 = Color3.fromRGB(200, 226, 176)
			r.fill.Size = UDim2.fromScale(1, 1)
		else
			r.count.Text = progressText(def, slot.progress)
			r.count.TextColor3 = C.ink
			r.label.TextColor3 = C.ink
			r.fill.BackgroundColor3 = Color3.fromRGB(246, 214, 160)
			r.fill.Size = UDim2.fromScale(math.clamp(slot.progress / def.target, 0, 1), 1)
		end
	end
	if doneCount >= 3 and missionNextAt then
		-- 다 끝냈으면 다음 세트까지 남은 시간을 초 단위로 (황금 낙곱새 시계처럼 29:59 → 0:00)
		local left = math.max(0, math.ceil(missionNextAt - os.clock()))
		local h = left // 3600
		local clock = if h > 0 then string.format("%d:%02d:%02d", h, left % 3600 // 60, left % 60) else string.format("%d:%02d", left // 60, left % 60)
		missionInfo.Text = T("새 미션까지 ", "New in ") .. clock
	else
		-- 하는 중에는 오늘 몇 번째 세트인지
		missionInfo.Text = doneCount .. "/3 · " .. T(missionRound .. "번째 세트", "set #" .. missionRound)
		if missionReward then
			missionInfo.Text ..= T(" · 셋 다 +", " · all 3 +") .. Format.number(missionReward.all)
		end
	end
end

local function layoutMissions()
	task.defer(function()
		local decorating = player:GetAttribute("Decorating") == true
		missionClose.Visible = compact == true
		missionInfo.Size = UDim2.new(0.5, if compact then -48 else -14, 1, 0) -- 휴대폰은 닫기 버튼 자리를 비운다
		if compact then
			scaleOf(missionHolder).Scale = 0.85
			missionHolder.AnchorPoint = Vector2.new(0.5, 0.5)
			missionHolder.Position = UDim2.fromScale(0.5, 0.5)
			missionHolder.Size = UDim2.fromOffset(MISSION_W, 40 + 3 * ROW_H + 10 + 5)
			missionHolder.Visible = missionPhoneOpen and not decorating
		else
			scaleOf(missionHolder).Scale = 1
			missionHolder.AnchorPoint = Vector2.new(0, 1)
			-- 낙곱새 카드 · 황금 타이머 위로, 보이는 띠(대박 장사 · 보물 · 가구 선물)만 빈칸 없이 쌓고 그 위에 미션
			local top = -152
			for _, chip in { frenzyChip, treasureChip, giftChip } do
				if chip.Visible then
					chip.Position = UDim2.new(0, 14, 1, top)
					top -= 40
				end
			end
			missionHolder.Position = UDim2.new(0, 14, 1, top)
			local height = if missionFolded then 42 else 40 + 3 * ROW_H + 10 + 5
			missionHolder.Size = UDim2.fromOffset(MISSION_W, height)
			missionHolder.Visible = not decorating
			scaleOf(musicHolder).Scale = 1
			musicHolder.AnchorPoint = Vector2.new(0, 1)
			musicHolder.Position = UDim2.new(0, 14, 1, top - height - 8)
			musicHolder.Size = UDim2.fromOffset(120, 36)
			musicButton.TextSize = 16
		end
		musicHolder.Visible = not decorating
		for _, r in missionRows do
			r.row.Visible = compact or not missionFolded
		end
	end)
end

-- 휴대폰: 왼쪽 버튼 줄 맨 아래 "미션" 버튼
local missionFace = card({ Name = "MissionToggle", Size = UDim2.fromOffset(120, 42), Position = UDim2.new(0, 10, 0.42, 250), AnchorPoint = Vector2.new(0, 0.5), Depth = 4, Parent = gui })
local missionToggleHolder = missionFace.Parent :: Frame
local missionToggle = make("TextButton", { Name = "Button", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, FontFace = TITLE_FONT, TextSize = 18, TextColor3 = C.ink, Text = T("미션", "Missions"), Parent = missionFace })
local function placeMissionToggle()
	task.defer(function()
		local s = 0.85
		scaleOf(missionToggleHolder).Scale = s
		local passShown = Passes.double.id ~= 0
		missionToggleHolder.Position = UDim2.new(0, 10, 0.42, (if passShown then 250 else 200) * s)
		missionToggleHolder.Visible = compact == true and player:GetAttribute("Decorating") ~= true
		if compact then
			scaleOf(musicHolder).Scale = s
			musicHolder.AnchorPoint = Vector2.new(0, 0.5)
			musicHolder.Position = UDim2.new(0, 10, 0.42, (if passShown then 300 else 250) * s)
			musicHolder.Size = UDim2.fromOffset(120, 42) -- 위 버튼들과 같은 크기
			musicButton.TextSize = 18
		end
	end)
end

missionHeader.MouseButton1Click:Connect(function()
	if compact then
		return
	end
	missionFolded = not missionFolded
	playSfx("tap", 0.05)
	layoutMissions()
end)
missionToggle.MouseButton1Click:Connect(function()
	missionPhoneOpen = not missionPhoneOpen
	playSfx("tap", 0.05)
	layoutMissions()
end)
missionClose.MouseButton1Click:Connect(function()
	missionPhoneOpen = false
	playSfx("tap", 0.05)
	layoutMissions()
end)

for _, signal in { gui:GetPropertyChangedSignal("AbsoluteSize"), player:GetAttributeChangedSignal("DebugLayout"), player:GetAttributeChangedSignal("Decorating"), frenzyChip:GetPropertyChangedSignal("Visible"), treasureChip:GetPropertyChangedSignal("Visible"), giftChip:GetPropertyChangedSignal("Visible") } do
	signal:Connect(function()
		layoutMissions()
		placeMissionToggle()
	end)
end
layoutMissions()
placeMissionToggle()

-- 다음 세트를 기다리는 동안 머리글 시계를 1초마다 줄인다 (서버 동기화 사이에도 움직이게)
task.spawn(function()
	while true do
		task.wait(1)
		if missionNextAt and missionState then
			refreshMissions()
		end
	end
end)

Remotes.State.OnClientEvent:Connect(function(snapshot)
	missionState = snapshot.missions
	missionLeft = tonumber(snapshot.missionLeft) or 0
	missionNext = tonumber(snapshot.missionNext)
	missionNextAt = if missionNext then os.clock() + missionNext else nil
	missionRound = tonumber(snapshot.missionRound) or 1
	missionReward = snapshot.missionReward
	refreshMissions()
end)

-- ---------------------------------------------------------------- 함께 장사하기 알림
Remotes.Announce.OnClientEvent:Connect(function(kind, info)
	if type(info) ~= "table" then
		return
	end
	local name = tostring(info.name or "")
	if kind == "helped" then
		toast(T(name .. "님이 냄비를 저어 주고 있어요!", name .. " is stirring your pot!"), T("젓는 동안 생산 +20%", "+20% income while they stir"), true, 4)
	elseif kind == "helperCame" then
		local who = T(name, tostring(info.nameEn or name))
		toast(T(who .. subjectJosa(who) .. " 냄비를 저어 주러 왔어요!", who .. " came to stir your pot!"), T("1분 동안 생산 +20%", "+20% income for 1 min"), true, 5)
	elseif kind == "helpTip" then
		toast(T(name .. "님 냄비를 도와줬어요!", "You helped " .. name .. "!"), T("오늘 첫 도움 덤 +", "First help today +") .. Format.number(info.amount or 0, true), true, 4)
		playSfx("win")
	elseif kind == "heartSent" then
		toast(T(name .. "님 가게에 하트를 남겼어요 ♥", "You left a heart for " .. name .. " ♥"), T("내일 또 남길 수 있어요", "You can leave another tomorrow"), false, 3)
	elseif kind == "heartAlready" then
		toast(T("오늘은 이미 하트를 남겼어요", "Already left a heart today"), T("내일 또 남길 수 있어요", "Come back tomorrow"), false, 3)
	elseif kind == "giftStart" then
		toast(T("가구 선물 시간!", "Furniture gift time!"), T("3분 동안 15초마다 가게 앞에 상자가 떨어져요", "A gift box drops by your shop every 15s for 3 min"), true, 5)
		playSfx("buy")
	elseif kind == "giftOpened" then
		local it = DecorData.byId[tostring(info.id)]
		if it then
			local rarity = DecorData.rarityOf(it)
			toast(T(rarity.name .. "! " .. it.name, rarity.nameEn .. "! " .. it.nameEn), T("보관함에 넣었어요 · 꾸미기(B)에서 놓거나 팔아요", "Saved to storage · place or sell it in Decorate (B)"), rarity.id ~= "common", 3)
			playSfx(if rarity.id == "common" then "pop" else "win")
		end
	elseif kind == "giftLegend" then
		local it = DecorData.byId[tostring(info.id)]
		if it and info.self ~= player then
			toast(T(name .. "님이 전설 가구를 받았어요!", name .. " got a legendary gift!"), T(it.name, it.nameEn), true, 4)
		end
	elseif kind == "giftEnd" then
		local opened = tonumber(info.opened) or 0
		toast(T("가구 선물 시간 끝!", "Gift time is over!"), T("상자 " .. opened .. "개를 열었어요 · 다음은 15분 뒤", "You opened " .. opened .. " boxes · next in 15 min"), false, 4)
	elseif kind == "heartGot" then
		toast(T(name .. "님이 하트를 남겼어요 ♥", name .. " left you a heart ♥"), T("지금까지 ♥ ", "Total ♥ ") .. tostring(info.total or 0), true, 4)
		playSfx("win")
	end
end)

-- 내 부지 간판의 "하트 남기기"는 내 화면에서만 끈다 (남들 화면에서는 켜져 있어야 하니 서버는 그대로 둔다)
local function hideOwnHeartPrompt()
	local index = player:GetAttribute("PlotIndex")
	local plots = workspace:FindFirstChild("Plots")
	if not plots then
		return
	end
	for _, plotModel in plots:GetChildren() do
		local prompt = plotModel:FindFirstChild("HeartPrompt", true)
		if prompt and prompt:IsA("ProximityPrompt") then
			local mine = plotModel.Name == "Plot" .. tostring(index)
			if mine then
				prompt.Enabled = false
				if not prompt:GetAttribute("WatchedMine") then
					prompt:SetAttribute("WatchedMine", true)
					prompt:GetPropertyChangedSignal("Enabled"):Connect(function()
						if prompt.Enabled and plotModel.Name == "Plot" .. tostring(player:GetAttribute("PlotIndex")) then
							prompt.Enabled = false
						end
					end)
				end
			end
		end
	end
end
player:GetAttributeChangedSignal("PlotIndex"):Connect(hideOwnHeartPrompt)
task.defer(hideOwnHeartPrompt)

Remotes.Announce.OnClientEvent:Connect(function(kind, info)
	if kind == "missionNew" then
		toast(T("새 미션이 나왔어요!", "New missions!"), T(tostring(info) .. "번째 세트예요", "Set #" .. tostring(info)), true, 4)
		playSfx("buy")
	end
	if kind == "missionDone" and typeof(info) == "table" then
		local def = Missions.byId[info.id]
		toast(T("미션 완료!", "Mission complete!"), (if def then T(def.ko, def.en) .. "  " else "") .. "+" .. Format.number(info.amount, true), true, 4)
		playSfx("win")
		bumpCounter(1.15)
		local r = missionRows[info.index]
		if r then
			local pop = make("UIScale", { Scale = 1.08, Parent = r.row })
			TweenService:Create(pop, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			task.delay(0.5, function()
				pop:Destroy()
			end)
		end
	elseif kind == "missionAll" and typeof(info) == "table" then
		toast(T("미션 세트 완료!", "Mission set complete!"), T("보너스 +", "Bonus +") .. Format.number(info.amount, true) .. T(" · 15분 뒤 새 미션이 나와요", " · new missions in 15 min"), true, 5)
		playSfx("win")
		bumpCounter(1.3)
	end
end)
