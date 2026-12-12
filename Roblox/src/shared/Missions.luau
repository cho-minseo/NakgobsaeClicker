--!strict
-- 일일 미션. 날마다(한국 시간 자정) 사람마다 3개가 정해진다: 냄비 하나 · 가게 하나 · 바깥 나들이 하나.
-- 하나 끝낼 때마다 그때 초당 생산 10분어치, 셋 다 끝내면 30분어치를 더 준다 (게임패스·환생 배율 포함).
-- 서버가 진행을 세고 상을 주며, 화면은 이 표를 보고 글을 쓴다.
local Missions = {}

export type Kind = "click" | "golden" | "buy" | "play" | "sea" | "farm"
export type Def = { id: string, kind: Kind, target: number, ko: string, en: string, item: string? } -- item: 이 재료만 센다 (바다 재료 id)
export type Slot = { id: string, progress: number, done: boolean }
export type State = { day: number, slots: { Slot }, bonus: boolean, round: number?, nextAt: number? } -- round: 오늘 몇 번째 세트, nextAt: 다음 세트가 나오는 시각

local defs: { Def } = {
	{ id = "click300", kind = "click", target = 300, ko = "냄비 300번 누르기", en = "Tap the pot 300 times" },
	{ id = "click500", kind = "click", target = 500, ko = "냄비 500번 누르기", en = "Tap the pot 500 times" },
	{ id = "click800", kind = "click", target = 800, ko = "냄비 800번 누르기", en = "Tap the pot 800 times" },
	{ id = "click1200", kind = "click", target = 1200, ko = "냄비 1200번 누르기", en = "Tap the pot 1200 times" },
	{ id = "golden2", kind = "golden", target = 2, ko = "황금 낙곱새 2개 먹기", en = "Grab 2 golden stews" },
	{ id = "buy10", kind = "buy", target = 10, ko = "건물 10채 사기", en = "Buy 10 buildings" },
	{ id = "buy25", kind = "buy", target = 25, ko = "건물 25채 사기", en = "Buy 25 buildings" },
	{ id = "play15", kind = "play", target = 900, ko = "15분 동안 장사하기", en = "Run your shop for 15 min" },
	-- 바다: 정해진 재료를 가져오기. 처음 시작한 사람도 갈 수 있는 갯벌·앞바다의 흔한 재료만 쓴다.
	{ id = "sea_clam3", kind = "sea", item = "clam", target = 3, ko = "바지락 3개 가져오기", en = "Bring 3 Manila Clams" },
	{ id = "sea_crab3", kind = "sea", item = "mud_crab", target = 3, ko = "칠게 3개 가져오기", en = "Bring 3 Mud Crabs" },
	{ id = "sea_mussel2", kind = "sea", item = "mussel", target = 2, ko = "홍합 2개 가져오기", en = "Bring 2 Mussels" },
	{ id = "sea_octo2", kind = "sea", item = "webfoot_octopus", target = 2, ko = "주꾸미 2개 가져오기", en = "Bring 2 Webfoot Octopuses" },
	-- 예전 미션 (오늘 이미 받은 사람의 세이브가 깨지지 않게 남겨 둔다. 새로 뽑히지는 않는다)
	{ id = "sea2", kind = "sea", target = 2, ko = "바다 재료 2개 배달하기", en = "Deliver 2 sea ingredients" },
	{ id = "sea4", kind = "sea", target = 4, ko = "바다 재료 4개 배달하기", en = "Deliver 4 sea ingredients" },
	-- 시골 장터: 정해진 재료 얻기. 밭은 빨리 많이, 목장은 한 마리씩이라 수를 다르게.
	{ id = "farm_onion5", kind = "farm", item = "green_onion", target = 5, ko = "대파 5개 거두기", en = "Harvest 5 Green Onions" },
	{ id = "farm_bulb5", kind = "farm", item = "onion", target = 5, ko = "양파 5개 거두기", en = "Harvest 5 Onions" },
	{ id = "farm_egg2", kind = "farm", item = "egg", target = 2, ko = "달걀 2개 얻기 (닭)", en = "Get 2 Eggs (chickens)" },
	{ id = "farm_cheese2", kind = "farm", item = "cheese", target = 2, ko = "치즈 2개 얻기 (젖소)", en = "Get 2 Cheeses (dairy cows)" },
	-- 예전 미션 (세이브 호환용, 새로 뽑히지 않는다)
	{ id = "farm6", kind = "farm", target = 6, ko = "시골 장터에서 재료 6개 얻기", en = "Get 6 items in the countryside" },
	{ id = "farm12", kind = "farm", target = 12, ko = "시골 장터에서 재료 12개 얻기", en = "Get 12 items in the countryside" },
}
Missions.defs = defs

local byId: { [string]: Def } = {}
for _, d in defs do
	byId[d.id] = d
end
Missions.byId = byId

-- 세 칸에 각각 어떤 미션이 들어갈 수 있는지
local GROUPS: { { string } } = {
	{ "click300", "click500", "click800", "click1200" },
	{ "golden2", "buy10", "buy25", "play15" },
	{ "sea_clam3", "sea_crab3", "sea_mussel2", "sea_octo2", "farm_onion5", "farm_bulb5", "farm_egg2", "farm_cheese2" },
}

Missions.EACH_SECONDS = 600 -- 하나 끝내면 초당 생산 × 이만큼
Missions.ALL_SECONDS = 1800 -- 셋 다 끝내면 더
-- 셋 다 끝내면 REFILL_SECONDS 뒤 새 세트가 나온다. 두 번째 세트부터는 상이 작다.
Missions.REFILL_SECONDS = 900
Missions.EACH_SECONDS_AGAIN = 90 -- 15분마다 나오니 30분일 때의 절반 (1시간 총량은 같다)
Missions.ALL_SECONDS_AGAIN = 300
Missions.EACH_MIN = 1000 -- 막 시작한 사람도 받을 만큼은 준다
Missions.ALL_MIN = 5000

-- 한국 시간(UTC+9) 기준 날짜 번호. 자정에 바뀐다.
function Missions.today(now: number?): number
	return (math.floor(((now or os.time()) + 9 * 3600) / 86400))
end

-- 다음 자정까지 남은 초
function Missions.secondsLeft(now: number?): number
	local t = (now or os.time()) + 9 * 3600
	return 86400 - t % 86400
end

-- 칸마다 그날 미션 순서를 섞어 두고 세트마다 하나씩 꺼낸다. 그 칸의 미션을 한 번씩 다 쓰기 전에는 같은 것이 다시 나오지 않고,
-- 다 쓰면 새로 섞되 바로 앞 세트와 같은 것으로 시작하지 않는다. 날짜·사람·세트 번호만으로 정해져서 다시 들어와도 그대로다.
local function pick(group: { string }, day: number, userId: number, slot: number, round: number): string
	local n = #group
	local cycle = (round - 1) // n
	local last: string? = nil
	local order: { string } = {}
	for c = 0, cycle do
		order = table.clone(group)
		local rng = Random.new(day * 7919 + userId % 1000003 + slot * 104729 + c * 15485863)
		for i = n, 2, -1 do
			local j = rng:NextInteger(1, i)
			order[i], order[j] = order[j], order[i]
		end
		if n > 1 and order[1] == last then
			order[1], order[2] = order[2], order[1]
		end
		last = order[n]
	end
	return order[(round - 1) % n + 1]
end

function Missions.newState(day: number, userId: number, round: number?): State
	local r = round or 1
	local slots = {}
	for index, group in GROUPS do
		table.insert(slots, { id = pick(group, day, userId, index, r), progress = 0, done = false })
	end
	return { day = day, slots = slots, bonus = false, round = r }
end

function Missions.reward(cps: number, mult: number, all: boolean, round: number?): number
	local again = (round or 1) > 1
	local seconds = if all then (if again then Missions.ALL_SECONDS_AGAIN else Missions.ALL_SECONDS) else (if again then Missions.EACH_SECONDS_AGAIN else Missions.EACH_SECONDS)
	local floor = (if all then Missions.ALL_MIN else Missions.EACH_MIN) * (if again then 0.15 else 1)
	return math.floor(math.max(cps * seconds, floor) * mult)
end

return Missions
