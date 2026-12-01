--!strict
-- 농장 · 목장 데이터. 광장 서쪽 문으로 가는 "시골 장터" 지역.
--  · 밭: 채소가 여기저기 솟아나 잠깐 익었다가 시든다. 익었을 때 밟으면 수확. 빨리 이어서 거두면 콤보.
--  · 목장: 풀어 둔 동물이 사람을 보면 도망간다. 몸으로 닿으면 졸졸 따라오고, 우리까지 데려가면 재료를 받는다.
-- 도감 칸(found)은 바다 도감과 같은 저장 공간을 쓴다 (id가 겹치지 않는다).
local Shared = script.Parent
local SeaData = require(Shared.SeaData)

export type Rarity = SeaData.Rarity
export type Item = {
	id: string,
	name: string,
	nameEn: string,
	rarity: Rarity,
	color: Color3,
	-- 밭: 채소 모양 / 목장: 동물 모양과 재료
	shape: string,
	animal: string?,
	animalEn: string?,
	scale: number?, -- 목장 동물 크기 배율
	speed: number?, -- 목장 동물이 도망가는 속도 (사람 기본 16)
}
export type Zone = {
	id: string,
	name: string,
	nameEn: string,
	base: number,
	seconds: number,
	items: { Item },
}

local FarmData = {}

local function crop(id: string, name: string, nameEn: string, rarity: Rarity, shape: string, r: number, g: number, b: number): Item
	return { id = id, name = name, nameEn = nameEn, rarity = rarity, shape = shape, color = Color3.fromRGB(r, g, b) }
end

local function animal(id: string, name: string, nameEn: string, rarity: Rarity, shape: string, animalName: string, animalEn: string, scale: number, speed: number, r: number, g: number, b: number): Item
	return {
		id = id,
		name = name,
		nameEn = nameEn,
		rarity = rarity,
		shape = shape,
		animal = animalName,
		animalEn = animalEn,
		scale = scale,
		speed = speed,
		color = Color3.fromRGB(r, g, b),
	}
end

FarmData.zones = {
	{
		id = "field",
		name = "밭",
		nameEn = "Field",
		-- 하나하나는 작지만 빨리 많이 거둔다. 콤보 배율이 붙는다.
		base = 20,
		seconds = 4,
		items = {
			crop("green_onion", "대파", "Green Onion", "common", "leek", 90, 170, 70),
			crop("onion", "양파", "Onion", "common", "bulb", 220, 170, 110),
			crop("cabbage", "배추", "Napa Cabbage", "rare", "cabbage", 170, 210, 120),
			crop("chili", "청양고추", "Cheongyang Chili", "rare", "chili", 60, 150, 50),
			crop("perilla", "깻잎", "Perilla Leaf", "epic", "leaf", 50, 120, 60),
			crop("golden_chili", "황금 고추", "Golden Chili", "legend", "chili", 255, 196, 48),
		},
	},
	{
		id = "ranch",
		name = "목장",
		nameEn = "Ranch",
		-- 한 마리씩 잡아서 우리까지 데려가야 한다. 세 마리까지 줄줄이 데려갈 수 있다.
		base = 200,
		seconds = 40,
		items = {
			animal("egg", "달걀", "Egg", "common", "chicken", "닭", "Chicken", 1, 12, 255, 255, 255),
			animal("cheese", "치즈", "Cheese", "common", "cow", "젖소", "Dairy Cow", 1, 9, 255, 210, 80),
			animal("quail_egg", "메추리알", "Quail Egg", "rare", "chicken", "메추리", "Quail", 0.65, 15, 150, 110, 70),
			animal("butter", "버터", "Butter", "rare", "cow", "누렁소", "Brown Cow", 1.1, 11, 200, 140, 70),
			animal("silkie_egg", "오골계 알", "Silkie Egg", "epic", "chicken", "오골계", "Silkie", 0.9, 16, 50, 45, 55),
			animal("golden_egg", "황금 달걀", "Golden Egg", "legend", "chicken", "황금 닭", "Golden Hen", 1.1, 18, 255, 196, 48),
		},
	},
} :: { Zone }

FarmData.FIELD = 1
FarmData.RANCH = 2

-- 콤보: 직전 수확 뒤 COMBO_WINDOW초 안에 또 거두면 한 단계씩 오른다. 배율 = 1 + (단계-1) × step, 최대 max
FarmData.Combo = { window = 2.5, step = 0.25, max = 3 }
FarmData.MaxFollowers = 3
-- 도감 완성 보상: 밭을 다 모으면 콤보가 더 오래 이어지고, 목장을 다 모으면 한 마리 더 데려간다
FarmData.Perks = { comboWindow = 3.5, maxFollowers = 4 }

FarmData.byId = {} :: { [string]: { item: Item, zone: number } }
for z, zone in FarmData.zones do
	for _, it in zone.items do
		FarmData.byId[it.id] = { item = it, zone = z }
	end
end

FarmData.totalItems = 0
for _, zone in FarmData.zones do
	FarmData.totalItems += #zone.items
end

function FarmData.roll(zoneIndex: number, rng: Random): Item
	local zone = FarmData.zones[zoneIndex]
	local total = 0
	for _, it in zone.items do
		total += SeaData.Rarity[it.rarity].weight
	end
	local pick = rng:NextNumber() * total
	for _, it in zone.items do
		pick -= SeaData.Rarity[it.rarity].weight
		if pick <= 0 then
			return it
		end
	end
	return zone.items[1]
end

function FarmData.reward(zoneIndex: number, rarity: Rarity, cps: number): number
	local zone = FarmData.zones[zoneIndex]
	return math.max(zone.base, cps * zone.seconds) * SeaData.Rarity[rarity].multiplier
end

function FarmData.zoneComplete(found: { [string]: boolean }, zoneIndex: number): boolean
	for _, it in FarmData.zones[zoneIndex].items do
		if not found[it.id] then
			return false
		end
	end
	return true
end

function FarmData.comboWindow(found: { [string]: boolean }): number
	return if FarmData.zoneComplete(found, FarmData.FIELD) then FarmData.Perks.comboWindow else FarmData.Combo.window
end

function FarmData.maxFollowers(found: { [string]: boolean }): number
	return if FarmData.zoneComplete(found, FarmData.RANCH) then FarmData.Perks.maxFollowers else FarmData.MaxFollowers
end

function FarmData.comboMultiplier(combo: number): number
	return math.min(FarmData.Combo.max, 1 + (math.max(combo, 1) - 1) * FarmData.Combo.step)
end

return table.freeze(FarmData)
