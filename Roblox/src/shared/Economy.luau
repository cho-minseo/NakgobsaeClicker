-- 생산량·가격 계산. Unity의 ProductionCalculator·CookieGame과 같은 규칙이다.
-- 서버가 진짜 값을 계산하고, 클라이언트는 같은 함수로 가격·버튼 색을 미리 보여 준다.
local GameData = require(script.Parent.GameData)

local Economy = {}

export type State = {
	cookies: number,
	totalBaked: number,
	handmade: number,
	clicks: number,
	playTime: number,
	buildings: { number }, -- GameData.buildings 순서대로 가진 개수
	upgrades: { boolean }, -- GameData.upgrades 순서대로 샀는지
	found: { [string]: boolean }, -- 바다 도감: 한 번이라도 가져온 재료 id
	speedLevel: number, -- 달리기 신발 단계 (0부터)
	rebirths: number, -- 환생 횟수
	title: string?, -- 머리 위에 단 칭호 id (없으면 기본)
	receipts: { string }?, -- 처리한 로벅스 구매 번호 (최근 것만, 두 번 주지 않게)
	runBaked: number, -- 마지막 환생 뒤로 번 낙곱새 (환생 조건)
	decor: { { id: string, x: number, z: number, r: number } }, -- 내 부지 꾸미기 (환생해도 남는다)
	missions: any?, -- 일일 미션 (Missions.State). 서버가 날짜를 보고 채운다.
	musicOff: boolean?, -- 배경 음악을 껐는지 (다시 들어와도 그대로)
	tutorialDone: boolean?, -- 처음 해 보기 안내를 끝냈거나 건너뛰었는지
	seaBag: { { id: string, zone: number } }, -- 바다 가방: 안전 구역까지 가져온 재료 (부지에 오면 낙곱새로 바뀐다)
	decorBag: { [string]: number }, -- 가구 선물로 받은 가구 보관함 (id → 개수, 환생해도 남는다)
	hearts: number, -- 다른 사람들이 내 부지에 남긴 하트 (환생해도 남는다)
	social: { day: number, helped: { number }, hearted: { number } }?, -- 오늘 냄비를 도와준(첫 도움 덤을 받은) 주인 · 하트를 남긴 주인 UserId
	bestStages: { number }, -- 건물마다 지금까지 가장 크게 지어 본 단계 (환생해도 남아서, 부지에 흐릿한 모습으로 보여 준다)
}

export type Production = {
	unitCps: { number },
	cps: number,
	clickMultiplier: number,
	clickCpsPercent: number,
}

-- 달리기 신발: 단계마다 걷는 속도 +2 (기본 16, 최대 10단계 = 36). 값은 단계마다 2.5배.
Economy.Speed = { base = 16, step = 2, maxLevel = 10 }
function Economy.walkSpeed(level: number): number
	return Economy.Speed.base + Economy.Speed.step * math.clamp(level, 0, Economy.Speed.maxLevel)
end
function Economy.speedCost(level: number): number
	return math.floor(200 * 2.5 ^ level)
end

-- 환생: 낙곱새·건물·업그레이드를 처음으로 돌리는 대신, 모든 수입이 영원히 +50%씩 쌓인다.
-- 조건은 이번 판에 번 낙곱새. 첫 환생 100만, 그다음부터 10배씩.
Economy.Rebirth = { bonus = 0.5, firstGoal = 1e6, goalGrowth = 10 }
function Economy.rebirthGoal(rebirths: number): number
	return Economy.Rebirth.firstGoal * Economy.Rebirth.goalGrowth ^ rebirths
end
function Economy.rebirthMultiplier(rebirths: number): number
	return 1 + Economy.Rebirth.bonus * rebirths
end

function Economy.newState(): State
	local buildings, upgrades, best = {}, {}, {}
	for i = 1, #GameData.buildings do
		buildings[i] = 0
		best[i] = 0
	end
	for i = 1, #GameData.upgrades do
		upgrades[i] = false
	end
	return { cookies = 0, totalBaked = 0, handmade = 0, clicks = 0, playTime = 0, buildings = buildings, upgrades = upgrades, found = {}, speedLevel = 0, rebirths = 0, runBaked = 0, decor = {}, bestStages = best, seaBag = {}, hearts = 0, decorBag = {} }
end

-- 지금 건물 개수로 "가장 크게 지어 본 단계"를 올린다 (내려가지는 않는다)
function Economy.noteBest(state: State)
	for i, count in state.buildings do
		state.bestStages[i] = math.max(state.bestStages[i] or 0, Economy.stageOf(count))
	end
end

function Economy.production(state: State): Production
	local multipliers = {}
	for i = 1, #GameData.buildings do
		multipliers[i] = 1
	end
	local result = { unitCps = {}, cps = 0, clickMultiplier = 1, clickCpsPercent = 0 }
	for u, upgrade in GameData.upgrades do
		if not state.upgrades[u] then
			continue
		end
		if upgrade.effect == "BuildingMultiplier" then
			if upgrade.target then
				multipliers[upgrade.target] *= upgrade.multiplier
			end
			if upgrade.alsoAffectsClick then
				result.clickMultiplier *= upgrade.multiplier
			end
		else
			result.clickCpsPercent += upgrade.clickCpsPercent
		end
	end
	for i, building in GameData.buildings do
		result.unitCps[i] = building.baseCps * multipliers[i]
		result.cps += result.unitCps[i] * state.buildings[i]
	end
	return result
end

function Economy.perClick(production: Production): number
	return production.clickMultiplier + production.cps * production.clickCpsPercent
end

-- 건물 amount개를 한꺼번에 살 때 가격 (등비수열 합)
function Economy.buildingCost(index: number, owned: number, amount: number): number
	local growth = GameData.costGrowth
	local first = GameData.buildings[index].baseCost * growth ^ owned
	if amount <= 1 then
		return math.ceil(first)
	end
	return math.ceil(first * (growth ^ amount - 1) / (growth - 1))
end

-- 첫 건물과 이미 산 건물은 항상 보이고, 나머지는 누적 생산량이 가격의 절반을 넘으면 드러난다.
function Economy.isBuildingRevealed(state: State, index: number): boolean
	if index == 1 or state.buildings[index] > 0 then
		return true
	end
	return state.totalBaked >= GameData.buildings[index].baseCost * GameData.revealCostRatio
end

function Economy.isUpgradeAvailable(state: State, index: number): boolean
	if state.upgrades[index] then
		return false
	end
	local upgrade = GameData.upgrades[index]
	if upgrade.requiredBuilding and state.buildings[upgrade.requiredBuilding] < upgrade.requiredCount then
		return false
	end
	return state.handmade >= upgrade.requiredHandmade
end

-- 건물 개수별 겉모습 단계 (Unity BuildingStagesInstaller와 같음). 0이면 아직 없음.
Economy.StageThresholds = table.freeze({ 1, 10, 25, 50, 100 })

function Economy.stageOf(count: number): number
	local stage = 0
	for i, threshold in Economy.StageThresholds do
		if count >= threshold then
			stage = i
		end
	end
	return stage
end

Economy.BuyAmounts = table.freeze({ 1, 10, 100 })

return table.freeze(Economy)
