--!strict
-- 내 부지 꾸미기: 아이템 목록, 놓을 수 있는 자리 규칙.
-- 좌표는 부지 기준(부지 원점, -Z가 광장 쪽)이고, 격자 한 칸은 2칸(stud)이다.
-- 놓인 아이템 하나 = { id, x, z, r }: x·z는 차지한 칸들 중 가장 작은 칸 번호, r은 90도씩 돌린 횟수(0~3).
-- 서버가 진짜로 검사하고, 클라이언트는 같은 함수로 미리보기 색(초록/빨강)을 정한다.
local Shared = script.Parent
local SeaData = require(Shared.SeaData)
local FarmData = require(Shared.FarmData)
local PlotLayout = require(Shared.PlotLayout)

export type Unlock = { rebirths: number?, sea: boolean?, farm: boolean?, pass: string? }
export type Item = {
	id: string,
	name: string,
	nameEn: string,
	category: string,
	cost: number,
	w: number, -- 가로 칸 수 (돌리기 전)
	d: number, -- 세로 칸 수
	unlock: Unlock?,
}
export type Entry = { id: string, x: number, z: number, r: number }

local DecorData = {}

DecorData.GRID = 2
DecorData.MaxItems = 150
DecorData.RefundRate = 0.5
-- 부지 안쪽 끝 (꾸미기 칸 단위 · 한 칸 = GRID stud). 가장자리 2 stud는 남긴다. (부지 크기는 PlotLayout)
DecorData.BoundsX = 36
DecorData.BoundsFront = -28
DecorData.BoundsBack = 44

DecorData.categories = {
	{ id = "nature", name = "자연", nameEn = "Nature" },
	{ id = "shop", name = "가게", nameEn = "Shop" },
	{ id = "fence", name = "울타리·길", nameEn = "Fences" },
	{ id = "special", name = "특별", nameEn = "Special" },
	{ id = "hanok", name = "한옥", nameEn = "Hanok", pass = "hanokSet" },
}

local function item(id: string, name: string, nameEn: string, category: string, cost: number, w: number, d: number, unlock: Unlock?): Item
	return { id = id, name = name, nameEn = nameEn, category = category, cost = cost, w = w, d = d, unlock = unlock }
end

DecorData.items = {
	-- 자연
	item("bush", "덤불", "Bush", "nature", 150, 2, 2),
	item("rock", "바위", "Rock", "nature", 100, 2, 2),
	item("flower_bed", "꽃밭", "Flower Bed", "nature", 300, 2, 2),
	item("tree", "나무", "Tree", "nature", 1500, 3, 3),
	item("pond", "연못", "Pond", "nature", 4000, 4, 3),
	-- 가게
	item("chair", "의자", "Chair", "shop", 400, 1, 1),
	item("table", "테이블", "Table", "shop", 600, 2, 2),
	item("lantern", "빨간 등불", "Red Lantern", "shop", 800, 1, 1),
	item("banner", "낙곱새 깃발", "Stew Banner", "shop", 1000, 1, 1),
	item("parasol", "파라솔", "Parasol", "shop", 1200, 2, 2),
	item("pyeongsang", "평상", "Pyeongsang", "shop", 2500, 4, 3),
	-- 울타리·길
	item("path_tile", "돌길", "Stone Path", "fence", 50, 2, 2),
	item("fence", "나무 울타리", "Wood Fence", "fence", 80, 2, 1),
	item("stone_wall", "돌담", "Stone Wall", "fence", 150, 2, 1),
	item("street_lamp", "가로등", "Street Lamp", "fence", 900, 1, 1),
	-- 특별: 환생하거나 도감을 채우면 풀린다
	item("fountain", "분수", "Fountain", "special", 30000, 4, 4),
	item("octopus_statue", "낙지 동상", "Octopus Statue", "special", 10000, 3, 3, { rebirths = 1 }),
	item("cow_statue", "소 동상", "Cow Statue", "special", 20000, 3, 3, { rebirths = 2 }),
	item("shrimp_statue", "새우 동상", "Shrimp Statue", "special", 40000, 3, 3, { rebirths = 3 }),
	item("golden_stew", "황금 낙곱새", "Golden Stew", "special", 100000, 3, 3, { rebirths = 5 }),
	item("jellyfish_lamp", "해파리 등불", "Jellyfish Lamp", "special", 5000, 1, 1, { sea = true }),
	item("scarecrow", "허수아비", "Scarecrow", "special", 5000, 2, 1, { farm = true }),
	-- 한옥 꾸러미 (로벅스 게임패스): 사면 낙곱새 없이 놓는다. 선물 상자에서는 나오지 않는다.
	item("hanok_wall", "기와 담장", "Tiled Wall", "hanok", 0, 2, 1, { pass = "hanokSet" }),
	item("jangdokdae", "장독대", "Crock Terrace", "hanok", 0, 2, 2, { pass = "hanokSet" }),
	item("seokdeung", "석등", "Stone Lantern", "hanok", 0, 1, 1, { pass = "hanokSet" }),
	item("cheongsa_lantern", "청사초롱", "Silk Lantern", "hanok", 0, 1, 1, { pass = "hanokSet" }),
	item("hanok_gate", "한옥 대문", "Hanok Gate", "hanok", 0, 3, 1, { pass = "hanokSet" }),
	item("jeongja", "정자", "Pavilion", "hanok", 0, 4, 4, { pass = "hanokSet" }),
} :: { Item }

DecorData.byId = {} :: { [string]: Item }
for _, it in DecorData.items do
	DecorData.byId[it.id] = it
end

-- ---------------------------------------------------------------- 가구 선물 (등급 · 팔기)
-- 등급은 가격으로 정한다: 1,000 아래 일반, 10,000 아래 희귀, 그 위(분수·동상·황금 낙곱새) 전설.
-- 판매가는 "지금 초당 수입 × 등급별 초" (사는 값의 절반보다는 적지 않게). 선물로 받은 것만 팔 수 있어서 사서 되팔기는 안 된다.
export type Rarity = { id: string, name: string, nameEn: string, chance: number, sellSeconds: number, color: Color3 }
DecorData.rarities = {
	{ id = "common", name = "일반", nameEn = "Common", chance = 0.80, sellSeconds = 20, color = Color3.fromRGB(130, 104, 84) },
	{ id = "rare", name = "희귀", nameEn = "Rare", chance = 0.17, sellSeconds = 60, color = Color3.fromRGB(40, 120, 220) },
	{ id = "legendary", name = "전설", nameEn = "Legendary", chance = 0.03, sellSeconds = 300, color = Color3.fromRGB(196, 110, 0) },
} :: { Rarity }
DecorData.BagMaxEach = 999

function DecorData.rarityOf(it: Item): Rarity
	local r = DecorData.rarities
	return if it.cost < 1000 then r[1] elseif it.cost < 10000 then r[2] else r[3]
end

-- 보관함 가구를 팔면 상점 값의 절반
function DecorData.sellValue(it: Item): number
	return math.floor(it.cost * DecorData.RefundRate)
end

-- 꾸러미(로벅스) 가구: 사면 보관함 없이 몇 개든 놓는다
function DecorData.isBundle(it: Item): boolean
	return it.unlock ~= nil and it.unlock.pass ~= nil
end

-- 선물 상자에서 나올 가구 하나 (등급을 먼저 뽑고, 그 등급 안에서 고르게)
function DecorData.roll(): Item
	local roll = math.random()
	local tier = DecorData.rarities[#DecorData.rarities]
	for _, r in DecorData.rarities do
		if roll < r.chance then
			tier = r
			break
		end
		roll -= r.chance
	end
	local pool = {}
	for _, it in DecorData.items do
		if DecorData.rarityOf(it) == tier and not (it.unlock and it.unlock.pass) then
			table.insert(pool, it)
		end
	end
	return pool[math.random(#pool)]
end

-- 못 놓는 자리 (부지 기준 칸(stud) 좌표 사각형 x0, z0, x1, z1)
-- 내 가게(평상·데크·의자), 건물 줄(가장 커졌을 때 크기), 입구에서 냄비로 걸어가는 길
DecorData.Blocked = PlotLayout.blocked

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

-- 풀렸는지. 안 풀렸으면 (false, 조건 글).
-- passes: 가진 게임패스 이름들 (꾸러미 가구)
function DecorData.unlocked(it: Item, rebirths: number, found: { [string]: boolean }, passes: { [string]: boolean }?): (boolean, string, string)
	local u = it.unlock
	if not u then
		return true, "", ""
	end
	if u.pass and not (passes and passes[u.pass]) then
		return false, "꾸러미", "Bundle"
	end
	if u.rebirths and rebirths < u.rebirths then
		return false, "환생 " .. u.rebirths .. "번", "Rebirth " .. u.rebirths
	end
	if u.sea and not seaComplete(found) then
		return false, "바다 도감 완성", "Finish sea index"
	end
	if u.farm and not farmComplete(found) then
		return false, "농장 도감 완성", "Finish farm index"
	end
	return true, "", ""
end

-- 돌린 뒤의 크기 (칸 수)
function DecorData.footprint(it: Item, r: number): (number, number)
	if r % 2 == 1 then
		return it.d, it.w
	end
	return it.w, it.d
end

-- 부지 기준 가운데 위치 (stud)
function DecorData.center(it: Item, x: number, z: number, r: number): (number, number)
	local w, d = DecorData.footprint(it, r)
	return (x + w / 2) * DecorData.GRID, (z + d / 2) * DecorData.GRID
end

-- 부지 기준 점(stud) 위에 가운데가 오도록 칸을 맞춘다
function DecorData.snap(it: Item, px: number, pz: number, r: number): (number, number)
	local w, d = DecorData.footprint(it, r)
	return math.floor(px / DecorData.GRID - w / 2 + 0.5), math.floor(pz / DecorData.GRID - d / 2 + 0.5)
end

local function overlaps(ax0: number, az0: number, ax1: number, az1: number, bx0: number, bz0: number, bx1: number, bz1: number): boolean
	return ax0 < bx1 and bx0 < ax1 and az0 < bz1 and bz0 < az1
end

local function rectOf(entry: Entry): (number, number, number, number)
	local it = DecorData.byId[entry.id]
	local w, d = DecorData.footprint(it, entry.r)
	local g = DecorData.GRID
	return entry.x * g, entry.z * g, (entry.x + w) * g, (entry.z + d) * g
end

function DecorData.canPlace(entries: { Entry }, entry: Entry): boolean
	local it = DecorData.byId[entry.id]
	if not it or entry.r < 0 or entry.r > 3 or entry.r % 1 ~= 0 or entry.x % 1 ~= 0 or entry.z % 1 ~= 0 then
		return false
	end
	local x0, z0, x1, z1 = rectOf(entry)
	local g = DecorData.GRID
	if x0 < -DecorData.BoundsX * g or x1 > DecorData.BoundsX * g or z0 < DecorData.BoundsFront * g or z1 > DecorData.BoundsBack * g then
		return false
	end
	for _, b in DecorData.Blocked do
		if overlaps(x0, z0, x1, z1, b[1], b[2], b[3], b[4]) then
			return false
		end
	end
	for _, other in entries do
		local ox0, oz0, ox1, oz1 = rectOf(other)
		if overlaps(x0, z0, x1, z1, ox0, oz0, ox1, oz1) then
			return false
		end
	end
	return true
end

function DecorData.keyOf(entry: Entry): string
	return entry.x .. "," .. entry.z
end

return table.freeze(DecorData)
