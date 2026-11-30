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

function Economy.newState(): State
	local buildings, upgrades = {}, {}
	for i = 1, #GameData.buildings do
		buildings[i] = 0
	end
	for i = 1, #GameData.upgrades do
		upgrades[i] = false
	end
	return { cookies = 0, totalBaked = 0, handmade = 0, clicks = 0, playTime = 0, buildings = buildings, upgrades = upgrades, found = {}, speedLevel = 0 }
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
