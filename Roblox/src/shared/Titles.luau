--!strict
-- 칭호. 하나를 골라 달면 머리 위 이름표에 보인다 (꾸밈만, 능력은 없음).
--  · 업적 칭호: 이미 저장되는 기록(클릭 수, 번 낙곱새, 환생, 도감, 하트, 가구, 노는 시간)이 기준을 넘으면 열린다.
--  · 로벅스 칭호: 게임패스를 가지면 열린다 (pass = Passes의 이름). 게임패스 id가 0이면 아직 안 만든 것이라 창에도 안 띄운다.
-- 서버와 화면이 같은 표로 판단한다. 서버는 고를 때 다시 확인한다.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local SeaData = require(Shared:WaitForChild("SeaData"))
local FarmData = require(Shared:WaitForChild("FarmData"))
local Passes = require(Shared:WaitForChild("Passes"))

export type Progress = {
	clicks: number,
	totalBaked: number,
	rebirths: number,
	found: { [string]: boolean },
	hearts: number,
	decor: { any },
	playTime: number,
}

export type Title = {
	id: string,
	name: string,
	nameEn: string,
	-- 어떻게 여는지 (창에 보이는 글)
	how: string,
	howEn: string,
	color: Color3, -- 이름표 바탕색
	text: Color3?, -- 글자색 (없으면 크림색)
	pass: string?, -- 로벅스 칭호: Passes의 이름
	check: ((Progress) -> boolean)?, -- 업적 칭호: 열렸는지
}

local Titles = {}

local CREAM = Color3.fromRGB(253, 246, 232)
local INK = Color3.fromRGB(60, 40, 30)

local function seaComplete(found: { [string]: boolean }): boolean
	return SeaData.completedZones(found) >= #SeaData.zones
end

local function farmComplete(found: { [string]: boolean }): boolean
	for z in FarmData.zones do
		if not FarmData.zoneComplete(found, z) then
			return false
		end
	end
	return true
end

-- 도감 완성 (칭호 · 수입 보너스 둘 다 쓴다)
Titles.seaComplete = seaComplete
Titles.farmComplete = farmComplete
Titles.IndexBonus = 0.1 -- 도감 하나를 다 채울 때마다 모든 수입 +10% (영구)
function Titles.indexBonus(found: { [string]: boolean }): number
	return Titles.IndexBonus * ((if seaComplete(found) then 1 else 0) + (if farmComplete(found) then 1 else 0))
end

local function title(id: string, name: string, nameEn: string, how: string, howEn: string, color: Color3, check: ((Progress) -> boolean)?, pass: string?, text: Color3?): Title
	return { id = id, name = name, nameEn = nameEn, how = how, howEn = howEn, color = color, check = check, pass = pass, text = text }
end

local BROWN = Color3.fromRGB(130, 96, 70)
local RED = Color3.fromRGB(226, 64, 42)
local GREEN = Color3.fromRGB(70, 150, 80)
local BLUE = Color3.fromRGB(40, 120, 220)
local PURPLE = Color3.fromRGB(140, 80, 200)
local PINK = Color3.fromRGB(230, 100, 150)
local GOLD = Color3.fromRGB(244, 168, 20)

Titles.list = {
	-- 처음부터
	title("rookie", "새내기 사장", "Rookie Owner", "처음부터 있어요", "From the start", BROWN, function()
		return true
	end),
	-- 냄비 클릭
	title("stirrer", "냄비 지킴이", "Pot Keeper", "냄비 1,000번 누르기", "Click the pot 1,000 times", BROWN, function(p)
		return p.clicks >= 1000
	end),
	title("wrist", "손목 장인", "Wrist Master", "냄비 30,000번 누르기", "Click the pot 30,000 times", RED, function(p)
		return p.clicks >= 30000
	end),
	-- 번 낙곱새 (모든 판을 합친 것)
	title("millionaire", "백만 낙곱새", "Millionaire", "낙곱새 100만 벌기", "Earn 1M stew", GREEN, function(p)
		return p.totalBaked >= 1e6
	end),
	title("billionaire", "억만 낙곱새", "Billionaire", "낙곱새 1억 벌기", "Earn 100M stew", BLUE, function(p)
		return p.totalBaked >= 1e8
	end),
	title("tycoon", "낙곱새 재벌", "Stew Tycoon", "낙곱새 1조 벌기", "Earn 1T stew", PURPLE, function(p)
		return p.totalBaked >= 1e12
	end),
	-- 환생
	title("reborn", "다시 시작", "Fresh Start", "환생 1번", "Rebirth once", RED, function(p)
		return p.rebirths >= 1
	end),
	title("reborn5", "환생 달인", "Rebirth Pro", "환생 5번", "Rebirth 5 times", PURPLE, function(p)
		return p.rebirths >= 5
	end),
	title("legend", "전설의 셰프", "Legendary Chef", "환생 10번", "Rebirth 10 times", GOLD, function(p)
		return p.rebirths >= 10
	end, nil, INK),
	-- 바다·장터
	title("diver", "바다 탐험가", "Sea Explorer", "바다 도감 완성", "Finish the sea index", BLUE, function(p)
		return seaComplete(p.found)
	end),
	title("farmer", "시골 농부", "Country Farmer", "농장 도감 완성", "Finish the farm index", GREEN, function(p)
		return farmComplete(p.found)
	end),
	-- 이웃
	title("popular", "동네 인기인", "Town Favorite", "하트 10개 받기", "Get 10 hearts", PINK, function(p)
		return p.hearts >= 10
	end),
	title("star", "동네 스타", "Town Star", "하트 100개 받기", "Get 100 hearts", PINK, function(p)
		return p.hearts >= 100
	end),
	-- 꾸미기
	title("decorator", "인테리어 장인", "Decorator", "가구 30개 놓기", "Place 30 furniture", BROWN, function(p)
		return #p.decor >= 30
	end),
	-- 노는 시간
	title("regular", "단골 손님", "Regular", "10시간 놀기", "Play for 10 hours", BROWN, function(p)
		return p.playTime >= 10 * 3600
	end),
	-- 게임패스
	title("supporter", "든든한 후원자", "Supporter", "낙곱새 2배 게임패스", "Double Stew pass", GOLD, nil, "double", INK),
	title("golden_chef", "황금 셰프", "Golden Chef", "로벅스로 사기", "Buy with Robux", GOLD, nil, "titleGold", INK),
	title("stew_king", "낙곱새 왕", "Stew King", "로벅스로 사기", "Buy with Robux", Color3.fromRGB(120, 40, 160), nil, "titleKing", CREAM),
} :: { Title }

Titles.byId = {} :: { [string]: Title }
for _, t in Titles.list do
	Titles.byId[t.id] = t
end

Titles.default = "rookie"

-- 이 칭호를 창에 보여 줄지 (게임패스를 아직 안 만든 로벅스 칭호는 숨긴다)
function Titles.visible(t: Title): boolean
	if t.pass then
		local pass = (Passes :: any)[t.pass]
		return pass ~= nil and pass.id ~= 0
	end
	return true
end

-- 열렸는지. owned: 가진 게임패스 이름 → true
function Titles.unlocked(t: Title, p: Progress, owned: { [string]: boolean }): boolean
	if t.pass then
		return Titles.visible(t) and owned[t.pass] == true
	end
	return t.check ~= nil and (t.check :: (Progress) -> boolean)(p)
end

return table.freeze(Titles)
