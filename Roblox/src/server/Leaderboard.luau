-- 명예의 전당: 모든 서버를 통틀어 "지금까지 번 낙곱새" 순위 10등까지를 광장 게시판에 보여 준다.
--  · 2분마다 이 서버 플레이어들의 기록을 OrderedDataStore에 적고, 1~10등을 다시 읽어 게시판을 고친다.
--  · 낙곱새는 금방 아주 큰 수가 되어 정수 칸(약 9백경)을 넘으므로, log10 값에 100만을 곱해 적는다 (앞 6자리까지 정확).
--  · 저장이 안 되는 접속(Studio의 DebugFresh 등)은 적지 않는다.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Format = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Format"))

local Leaderboard = {}

local STORE_NAME = "TopBaked_v1"
local SCALE = 1e6
local REFRESH_SECONDS = 120
local TOP = 10

local C = {
	board = Color3.fromRGB(112, 70, 40),
	cream = Color3.fromRGB(253, 246, 232),
	creamDark = Color3.fromRGB(240, 226, 200),
	ink = Color3.fromRGB(58, 36, 24),
	inkSoft = Color3.fromRGB(130, 100, 80),
	gold = Color3.fromRGB(214, 160, 30),
	red = Color3.fromRGB(214, 64, 36),
}

local function encode(amount: number): number
	return math.floor(math.log10(math.max(amount, 1)) * SCALE)
end

local function decode(value: number): number
	return 10 ^ (value / SCALE)
end

-- 서버는 한국어로 적고, 영어 화면용 문구는 TextEn 속성으로 붙인다 (Localize.client가 바꿔 보여 준다)
local function numberBoth(amount: number): (string, string)
	local ko = Format.number(amount)
	Format.setEnglish(true)
	local en = Format.number(amount)
	Format.setEnglish(false)
	return ko, en
end

local function label(parent: Instance, props): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = C.ink
	t.TextScaled = true
	t.TextXAlignment = Enum.TextXAlignment.Left
	for k, v in props do
		(t :: any)[k] = v
	end
	t.Parent = parent
	return t
end

-- 게시판: 기둥 둘 위에 나무 판, 앞면(광장 쪽)에 크림색 종이
local function buildBoard(parent: Instance, cf: CFrame)
	local model = Instance.new("Model")
	model.Name = "HallOfFame"
	local function part(name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = size
		p.CFrame = at
		p.Color = color
		p.Material = material
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	for _, x in { -6.2, 6.2 } do
		part("Post", Vector3.new(0.8, 14, 0.8), cf * CFrame.new(x, 7, 0.3), C.board, Enum.Material.Wood)
	end
	local panel = part("Panel", Vector3.new(14, 11, 0.5), cf * CFrame.new(0, 8.5, 0), C.board, Enum.Material.Wood)
	part("Roof", Vector3.new(15.5, 0.6, 2), cf * CFrame.new(0, 14.3, 0.2), C.red, Enum.Material.SmoothPlastic)

	local gui = Instance.new("SurfaceGui")
	gui.Name = "Board"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.MaxDistance = 200
	gui.Parent = panel

	local paper = Instance.new("Frame")
	paper.Name = "Paper"
	paper.BackgroundColor3 = C.cream
	paper.Size = UDim2.new(1, -24, 1, -24)
	paper.Position = UDim2.fromOffset(12, 12)
	paper.Parent = gui
	Instance.new("UICorner", paper).CornerRadius = UDim.new(0, 24)

	local title = label(paper, { Name = "Title", Size = UDim2.new(1, -40, 0, 54), Position = UDim2.fromOffset(20, 14), Text = "명예의 전당", TextXAlignment = Enum.TextXAlignment.Center })
	title:SetAttribute("TextEn", "Hall of Fame")
	local sub = label(paper, { Name = "Sub", Size = UDim2.new(1, -40, 0, 26), Position = UDim2.fromOffset(20, 68), Text = "모든 서버 · 지금까지 번 낙곱새", TextColor3 = C.inkSoft, Font = Enum.Font.Gotham, TextXAlignment = Enum.TextXAlignment.Center })
	sub:SetAttribute("TextEn", "All servers · Nakgopsae earned")

	local rows = {}
	local rowH = 28
	for i = 1, TOP do
		local row = Instance.new("Frame")
		row.Name = "Row" .. i
		row.BackgroundColor3 = if i % 2 == 1 then C.creamDark else C.cream
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, -40, 0, rowH)
		row.Position = UDim2.fromOffset(20, 104 + (i - 1) * (rowH + 2))
		row.Parent = paper
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
		local rank = label(row, { Name = "Rank", Size = UDim2.new(0, 50, 1, -6), Position = UDim2.fromOffset(10, 3), Text = tostring(i), TextColor3 = if i <= 3 then C.gold else C.inkSoft })
		local name = label(row, { Name = "Name", Size = UDim2.new(0.6, -70, 1, -6), Position = UDim2.fromOffset(64, 3), Text = "" })
		local amount = label(row, { Name = "Amount", Size = UDim2.new(0.4, -20, 1, -6), Position = UDim2.new(0.6, 0, 0, 3), Text = "", TextXAlignment = Enum.TextXAlignment.Right })
		rows[i] = { rank = rank, name = name, amount = amount }
	end
	local empty = label(paper, { Name = "Empty", Size = UDim2.new(1, -40, 0, 30), Position = UDim2.fromOffset(20, 104 + 4 * (rowH + 2)), Text = "기록을 불러오는 중…", TextColor3 = C.inkSoft, Font = Enum.Font.Gotham, TextXAlignment = Enum.TextXAlignment.Center })
	empty:SetAttribute("TextEn", "Loading records…")

	model.PrimaryPart = panel
	model.Parent = parent
	return rows, empty
end

local nameCache: { [number]: string } = {}
local function nameOf(userId: number): string
	if nameCache[userId] then
		return nameCache[userId]
	end
	local online = Players:GetPlayerByUserId(userId)
	if online then
		nameCache[userId] = online.DisplayName
		return online.DisplayName
	end
	local ok, result = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	if ok and result then
		nameCache[userId] = result
		return result
	end
	return "?"
end

-- api.eachSaveable(fn): 저장되는 접속마다 fn(player, totalBaked)를 부른다
function Leaderboard.init(parent: Instance, cf: CFrame, api)
	local rows, empty = buildBoard(parent, cf)
	local ok, store = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, STORE_NAME)
	if not ok then
		empty.Text = "기록을 볼 수 없어요"
		empty:SetAttribute("TextEn", "Records unavailable")
		warn("[Leaderboard] " .. tostring(store))
		return
	end
	local written: { [number]: number } = {}

	local function writeScores()
		api.eachSaveable(function(player: Player, totalBaked: number)
			local value = encode(totalBaked)
			if value > 0 and written[player.UserId] ~= value then
				local okSet, err = pcall(store.SetAsync, store, tostring(player.UserId), value)
				if okSet then
					written[player.UserId] = value
				else
					warn("[Leaderboard] 기록 실패: " .. tostring(err))
				end
			end
		end)
	end

	local function readTop()
		local okGet, pages = pcall(store.GetSortedAsync, store, false, TOP)
		if not okGet then
			warn("[Leaderboard] 순위 읽기 실패: " .. tostring(pages))
			return
		end
		local entries = pages:GetCurrentPage()
		for i, r in rows do
			local e = entries[i]
			if e then
				local userId = tonumber(e.key) or 0
				local ko, en = numberBoth(decode(e.value))
				r.name.Text = nameOf(userId)
				r.amount.Text = ko
				r.amount:SetAttribute("TextEn", en)
			else
				r.name.Text = ""
				r.amount.Text = ""
				r.amount:SetAttribute("TextEn", "")
			end
		end
		empty.Visible = #entries == 0
		empty.Text = "아직 기록이 없어요"
		empty:SetAttribute("TextEn", "No records yet")
	end

	Players.PlayerRemoving:Connect(function(player)
		written[player.UserId] = nil
	end)

	task.spawn(function()
		task.wait(10) -- 처음 들어온 플레이어들의 세이브가 다 불러와질 때까지
		while true do
			writeScores()
			readTop()
			task.wait(REFRESH_SECONDS)
		end
	end)
end

return Leaderboard
