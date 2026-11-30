--!strict
-- 식재료 원정 · 바다 도감 데이터.
-- 바다 길은 구역 3개(갯벌 → 앞바다 → 깊은 바다)로 이어지고, 구역마다 재료 6종이 있다.
-- 재료를 내 부지(냄비)까지 들고 오면 낙곱새를 받는다. 처음 가져온 재료는 도감에 올라간다.
-- 한 구역의 재료를 다 모으면 뜰채가 한 단계 강해진다 (더 멀리, 더 세게 밀친다).

export type Rarity = "common" | "rare" | "epic" | "legend"
export type Shape = "octopus" | "shrimp" | "crab" | "clam" | "fish"

export type Item = {
	id: string,
	name: string,
	nameEn: string,
	rarity: Rarity,
	shape: Shape,
	color: Color3,
}

export type Zone = {
	id: string,
	name: string,
	nameEn: string,
	floor: Color3,
	material: Enum.Material,
	-- 보상: max(base, 초당 생산 × seconds) × 희귀도 배율
	base: number,
	seconds: number,
	traps: number,
	items: { Item },
}

local SeaData = {}

SeaData.Rarity = {
	common = { name = "보통", nameEn = "Common", weight = 60, multiplier = 1, color = Color3.fromRGB(140, 120, 100) },
	rare = { name = "희귀", nameEn = "Rare", weight = 28, multiplier = 2, color = Color3.fromRGB(60, 140, 220) },
	epic = { name = "아주 희귀", nameEn = "Epic", weight = 10, multiplier = 4, color = Color3.fromRGB(170, 80, 220) },
	legend = { name = "전설", nameEn = "Legend", weight = 4, multiplier = 10, color = Color3.fromRGB(240, 170, 20) },
}

local function item(id: string, name: string, nameEn: string, rarity: Rarity, shape: Shape, r: number, g: number, b: number): Item
	return { id = id, name = name, nameEn = nameEn, rarity = rarity, shape = shape, color = Color3.fromRGB(r, g, b) }
end

SeaData.zones = {
	{
		id = "mudflat",
		name = "갯벌",
		nameEn = "Mudflat",
		floor = Color3.fromRGB(120, 92, 66),
		material = Enum.Material.Mud,
		base = 60,
		seconds = 30,
		traps = 2,
		items = {
			item("clam", "바지락", "Manila Clam", "common", "clam", 196, 176, 150),
			item("mud_crab", "칠게", "Mud Crab", "common", "crab", 130, 110, 90),
			item("baby_octopus", "세발낙지", "Baby Octopus", "rare", "octopus", 214, 120, 110),
			item("razor_clam", "맛조개", "Razor Clam", "rare", "clam", 222, 200, 160),
			item("mud_shrimp", "쏙", "Mud Shrimp", "epic", "shrimp", 200, 140, 100),
			item("golden_clam", "황금 바지락", "Golden Clam", "legend", "clam", 255, 196, 48),
		},
	},
	{
		id = "shallows",
		name = "앞바다",
		nameEn = "Shallows",
		floor = Color3.fromRGB(214, 196, 150),
		material = Enum.Material.Sand,
		base = 800,
		seconds = 90,
		traps = 4,
		items = {
			item("mussel", "홍합", "Mussel", "common", "clam", 40, 40, 60),
			item("webfoot_octopus", "주꾸미", "Webfoot Octopus", "common", "octopus", 190, 110, 120),
			item("blue_crab", "꽃게", "Blue Crab", "rare", "crab", 90, 120, 170),
			item("king_prawn", "대하", "King Prawn", "rare", "shrimp", 230, 150, 130),
			item("cuttlefish", "갑오징어", "Cuttlefish", "epic", "octopus", 230, 220, 200),
			item("rainbow_shrimp", "무지개 새우", "Rainbow Shrimp", "legend", "shrimp", 120, 220, 230),
		},
	},
	{
		id = "deep",
		name = "깊은 바다",
		nameEn = "Deep Sea",
		floor = Color3.fromRGB(52, 76, 110),
		material = Enum.Material.Slate,
		base = 9000,
		seconds = 240,
		traps = 6,
		items = {
			item("rock_octopus", "돌문어", "Rock Octopus", "common", "octopus", 150, 70, 60),
			item("abalone", "전복", "Abalone", "common", "clam", 110, 140, 120),
			item("snow_crab", "대게", "Snow Crab", "rare", "crab", 240, 120, 80),
			item("dokdo_shrimp", "독도새우", "Dokdo Shrimp", "rare", "shrimp", 240, 80, 70),
			item("anglerfish", "심해 아귀", "Anglerfish", "epic", "fish", 80, 70, 90),
			item("giant_octopus", "대왕 문어", "Giant Octopus", "legend", "octopus", 200, 40, 50),
		},
	},
} :: { Zone }

-- id로 재료와 구역 찾기
SeaData.byId = {} :: { [string]: { item: Item, zone: number } }
for z, zone in SeaData.zones do
	for _, it in zone.items do
		SeaData.byId[it.id] = { item = it, zone = z }
	end
end

SeaData.totalItems = 0
for _, zone in SeaData.zones do
	SeaData.totalItems += #zone.items
end

-- 뜰채 단계: 1 + 다 채운 구역 수
SeaData.NetTiers = {
	{ range = 8, push = 55 },
	{ range = 10, push = 80 },
	{ range = 12, push = 110 },
	{ range = 14, push = 140 },
}

function SeaData.completedZones(found: { [string]: boolean }): number
	local done = 0
	for _, zone in SeaData.zones do
		local all = true
		for _, it in zone.items do
			if not found[it.id] then
				all = false
				break
			end
		end
		if all then
			done += 1
		end
	end
	return done
end

function SeaData.netTier(found: { [string]: boolean }): number
	return math.min(1 + SeaData.completedZones(found), #SeaData.NetTiers)
end

-- 희귀도 가중치로 구역 안 재료 하나 뽑기
function SeaData.roll(zoneIndex: number, rng: Random): Item
	local zone = SeaData.zones[zoneIndex]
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

function SeaData.reward(zoneIndex: number, rarity: Rarity, cps: number): number
	local zone = SeaData.zones[zoneIndex]
	return math.max(zone.base, cps * zone.seconds) * SeaData.Rarity[rarity].multiplier
end

return table.freeze(SeaData)
