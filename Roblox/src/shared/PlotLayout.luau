-- 부지 안 배치 (서버 Plots · 꾸미기 둘 다 쓴다)
-- 좌표는 부지 기준 (부지 가운데 = 냄비, -Z = 광장 쪽 입구). 단위는 칸(stud).
-- 건물은 실제 크기 비율에 맞춰 "다 지었을 때 긴 쪽 길이"를 정해 두고, 줄마다 왼쪽부터 늘어놓는다.
local PlotLayout = {}

PlotLayout.RING_RADIUS = 190 -- 광장 가운데에서 부지 가운데까지 (이보다 작으면 이웃 부지와 겹친다)
PlotLayout.WIDTH = 148 -- 부지 가로
PlotLayout.FRONT = -58 -- 부지 앞 끝 (광장 쪽)
PlotLayout.BACK = 90 -- 부지 뒤 끝

-- 다 지었을 때(마지막 단계) 긴 쪽 길이. 작은 포차 < 배 < 큰 배·신전 처럼 실제 비율대로.
PlotLayout.sizes = {
	part_timer = 11,
	cow_ranch = 26,
	mudflat = 22,
	shrimp_farm = 24,
	gopchang_alley = 22,
	octopus_trap_fleet = 18,
	shrimp_trawler = 32,
	franchise = 26,
	giant_octopus_shrine = 30,
	space_ranch = 28,
	parallel_kitchen = 20,
} :: { [string]: number }

-- 줄 (앞줄부터). 줄 안에서는 가로로 고르게 띄운다.
local ROWS = {
	{ "part_timer", "cow_ranch", "mudflat", "shrimp_farm" },
	{ "gopchang_alley", "octopus_trap_fleet", "shrimp_trawler", "franchise" },
	{ "giant_octopus_shrine", "space_ranch", "parallel_kitchen" },
}
local ROW_START = -14 -- 첫 줄 앞 끝 (그 앞은 내 가게)
local ROW_GAP = 6
local USABLE = 136 -- 줄이 쓰는 가로 폭

-- id → { x, z, size } (건물 한가운데)
PlotLayout.spots = {} :: { [string]: { x: number, z: number, size: number } }
do
	local front = ROW_START
	for _, row in ROWS do
		local depth, total = 0, 0
		for _, id in row do
			depth = math.max(depth, PlotLayout.sizes[id])
			total += PlotLayout.sizes[id]
		end
		local gap = (USABLE - total) / (#row - 1)
		local x = -USABLE / 2
		for _, id in row do
			local size = PlotLayout.sizes[id]
			PlotLayout.spots[id] = { x = x + size / 2, z = front + depth / 2, size = size }
			x += size + gap
		end
		front += depth + ROW_GAP
	end
end

-- 꾸미기를 못 놓는 곳 { x0, z0, x1, z1 }: 내 가게 · 입구 길 · 건물 자리
PlotLayout.blocked = {
	{ -13, -44, 13, -17 },
	{ -4, -58, 4, -44 },
}
for _, spot in PlotLayout.spots do
	local h = spot.size / 2 + 1
	table.insert(PlotLayout.blocked, { spot.x - h, spot.z - h, spot.x + h, spot.z + h })
end

return PlotLayout
