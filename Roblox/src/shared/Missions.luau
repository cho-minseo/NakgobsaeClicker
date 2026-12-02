--!strict
-- 일일 미션. 날마다(한국 시간 자정) 사람마다 3개가 정해진다: 냄비 하나 · 가게 하나 · 바깥 나들이 하나.
-- 하나 끝낼 때마다 그때 초당 생산 10분어치, 셋 다 끝내면 30분어치를 더 준다 (게임패스·환생 배율 포함).
-- 서버가 진행을 세고 상을 주며, 화면은 이 표를 보고 글을 쓴다.
local Missions = {}

export type Kind = "click" | "golden" | "buy" | "play" | "sea" | "farm"
export type Def = { id: string, kind: Kind, target: number, ko: string, en: string }
export type Slot = { id: string, progress: number, done: boolean }
export type State = { day: number, slots: { Slot }, bonus: boolean }

local defs: { Def } = {
	{ id = "click300", kind = "click", target = 300, ko = "냄비 300번 누르기", en = "Tap the pot 300 times" },
	{ id = "click800", kind = "click", target = 800, ko = "냄비 800번 누르기", en = "Tap the pot 800 times" },
	{ id = "golden2", kind = "golden", target = 2, ko = "황금 낙곱새 2개 먹기", en = "Grab 2 golden stews" },
	{ id = "buy10", kind = "buy", target = 10, ko = "건물 10채 사기", en = "Buy 10 buildings" },
	{ id = "buy25", kind = "buy", target = 25, ko = "건물 25채 사기", en = "Buy 25 buildings" },
	{ id = "play15", kind = "play", target = 900, ko = "15분 동안 장사하기", en = "Run your shop for 15 min" },
	{ id = "sea2", kind = "sea", target = 2, ko = "바다 재료 2개 배달하기", en = "Deliver 2 sea ingredients" },
	{ id = "sea4", kind = "sea", target = 4, ko = "바다 재료 4개 배달하기", en = "Deliver 4 sea ingredients" },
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
	{ "click300", "click800" },
	{ "golden2", "buy10", "buy25", "play15" },
	{ "sea2", "sea4", "farm6", "farm12" },
}

Missions.EACH_SECONDS = 600 -- 하나 끝내면 초당 생산 × 이만큼
Missions.ALL_SECONDS = 1800 -- 셋 다 끝내면 더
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

-- 날짜와 사람에 따라 늘 같은 3개 (다시 들어와도 그대로)
function Missions.newState(day: number, userId: number): State
	local rng = Random.new(day * 7919 + userId % 1000003)
	local slots = {}
	for _, group in GROUPS do
		table.insert(slots, { id = group[rng:NextInteger(1, #group)], progress = 0, done = false })
	end
	return { day = day, slots = slots, bonus = false }
end

function Missions.reward(cps: number, mult: number, all: boolean): number
	local seconds = if all then Missions.ALL_SECONDS else Missions.EACH_SECONDS
	local floor = if all then Missions.ALL_MIN else Missions.EACH_MIN
	return math.floor(math.max(cps * seconds, floor) * mult)
end

return Missions
