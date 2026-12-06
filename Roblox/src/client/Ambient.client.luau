-- 동네가 살아 있는 느낌을 주는 움직임. 서버는 물건만 놓고, 움직임은 각자 화면에서 그린다 (네트워크를 쓰지 않아 부드럽다).
--  · StirLadle: 냄비 가운데를 축으로 국자가 빙글빙글
--  · Worker: 알바생이 팔을 앞뒤로 움직이며 일한다 (어깨·팔꿈치 관절을 살짝 돌림)
--  · ChaseBulbs: 가게 줄 전구가 차례로 반짝
--  · GoldenSpin: 황금 낙곱새가 둥실둥실 떠서 빙글빙글
--  · Ripe: 밭에서 익은 채소가 통통 튄다 (수확하라는 신호)
--  · Spin: 새우 양식장 물레방아처럼 제자리에서 도는 것 (모델 기준점의 X축으로, 속성 Speed 라디안/초)
--  · Jelly: 헤엄 구간 해파리가 물 위를 좌우로 오가며 출렁 (서버가 맞았는지 재는 식과 같다: z = sin(t·Speed + Phase)·Amp)
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local STIR_SPEED = 1.6 -- 라디안/초 (약 4초에 한 바퀴)

-- 처음 놓인 자리를 기억해 두고 그 기준으로 움직인다 (누적 오차가 없게).
local ladles: { [Model]: { base: CFrame, center: Vector3 } } = {}
local workers: { [Model]: { joints: { [Motor6D]: CFrame }, phase: number } } = {}
local bulbFolders: { [Instance]: boolean } = {}
local goldens: { [Model]: { base: CFrame, born: number, phase: number, creature: boolean } } = {}
local jellies: { [Model]: { base: CFrame, amp: number, speed: number, phase: number } } = {}
local ripes: { [Model]: { base: CFrame, phase: number } } = {}
local spins: { [Model]: { base: CFrame, speed: number } } = {}

-- 서버에서 막 생긴 모델은 부품이 몇 프레임에 걸쳐 내려온다. 준비될 때까지 잠깐 기다렸다 붙인다.
-- 멀리 있는 모델은 내가 가까이 갈 때까지 부품이 안 내려올 수도 있으니(스트리밍), 시간 제한 없이 부품이 들어올 때마다 다시 본다.
local function whenReady(model: Instance, ready: () -> boolean, add: () -> (), attribute: string?)
	if ready() then
		add()
		return
	end
	local connections: { RBXScriptConnection } = {}
	local function stop()
		for _, c in connections do
			c:Disconnect()
		end
		table.clear(connections)
	end
	local function check()
		if not model.Parent then
			stop()
		elseif ready() then
			stop()
			add()
		end
	end
	table.insert(connections, model.DescendantAdded:Connect(function()
		task.defer(check)
	end))
	table.insert(connections, model.AncestryChanged:Connect(check))
	if attribute then
		table.insert(connections, model:GetAttributeChangedSignal(attribute):Connect(check))
	end
	if model:IsA("Model") then
		table.insert(connections, model:GetPropertyChangedSignal("PrimaryPart"):Connect(check))
	end
end

local function addLadle(model: Instance)
	if not model:IsA("Model") or not model.PrimaryPart then
		return
	end
	local center = model:GetAttribute("Center")
	if typeof(center) ~= "Vector3" then
		return
	end
	ladles[model] = { base = model:GetPivot(), center = center }
end

local function addWorker(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local joints = {}
	for _, name in { "RightShoulder", "LeftShoulder", "RightElbow", "LeftElbow", "Neck" } do
		local motor = model:FindFirstChild(name, true)
		if motor and motor:IsA("Motor6D") then
			joints[motor] = motor.C0
		end
	end
	workers[model] = { joints = joints, phase = tonumber(model:GetAttribute("Phase")) or 0 }
end

local function watch(tag: string, add: (Instance) -> (), remove: (Instance) -> ())
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(remove)
	for _, inst in CollectionService:GetTagged(tag) do
		add(inst)
	end
end

watch("StirLadle", function(m)
	whenReady(m, function()
		return m:IsA("Model") and m.PrimaryPart ~= nil and typeof(m:GetAttribute("Center")) == "Vector3"
	end, function()
		-- 처음 살 때 국자가 떨어지는 연출(0.6초)이 끝난 뒤 자리를 기억한다 (도중에 기억하면 엉뚱한 데서 휘젓는다)
		task.delay(0.9, function()
			if m.Parent and m:HasTag("StirLadle") then
				addLadle(m)
			end
		end)
	end, "Center")
end, function(m)
	ladles[m :: Model] = nil
end)
watch("Worker", function(m)
	whenReady(m, function()
		return m:FindFirstChild("RightShoulder", true) ~= nil and m:FindFirstChild("LeftElbow", true) ~= nil
	end, function()
		addWorker(m)
	end)
end, function(m)
	workers[m :: Model] = nil
end)
watch("ChaseBulbs", function(f)
	bulbFolders[f] = true
end, function(f)
	bulbFolders[f] = nil
end)

watch("GoldenSpin", function(m)
	whenReady(m, function()
		return (m :: Model).PrimaryPart ~= nil and m:FindFirstChild("Visual") ~= nil
	end, function()
		if m:IsA("Model") and m:HasTag("GoldenSpin") then
			goldens[m] = { base = m:GetPivot(), born = os.clock(), phase = math.random() * math.pi * 2, creature = string.sub(m.Name, 1, 7) == "Pickup_" }
		end
	end)
end, function(m)
	goldens[m :: Model] = nil
end)

watch("Spin", function(m)
	-- 건물이 솟아오르는 연출(0.7초)이 끝난 뒤 자리를 기억한다
	task.delay(1, function()
		if m:IsA("Model") and m.Parent and m.PrimaryPart and m:HasTag("Spin") then
			spins[m] = { base = m:GetPivot(), speed = tonumber(m:GetAttribute("Speed")) or 2 }
		end
	end)
end, function(m)
	spins[m :: Model] = nil
end)

watch("Jelly", function(m)
	whenReady(m, function()
		return (m :: Model).PrimaryPart ~= nil and m:GetAttribute("Amp") ~= nil
	end, function()
		if m:IsA("Model") and m:HasTag("Jelly") then
			jellies[m] = {
				base = m:GetPivot(),
				amp = m:GetAttribute("Amp") :: number,
				speed = m:GetAttribute("Speed") :: number,
				phase = m:GetAttribute("Phase") :: number,
			}
		end
	end)
end, function(m)
	jellies[m :: Model] = nil
end)

watch("Ripe", function(m)
	whenReady(m, function()
		return (m :: Model).PrimaryPart ~= nil
	end, function()
		if m:IsA("Model") and m:HasTag("Ripe") then
			ripes[m] = { base = m:GetPivot(), phase = math.random() * 6 }
		end
	end)
end, function(m)
	ripes[m :: Model] = nil
end)

local bulbTimer = 0
RunService.RenderStepped:Connect(function(dt)
	local t = os.clock()

	for model, info in ripes do
		if not model.Parent or not model:HasTag("Ripe") then
			ripes[model] = nil
			continue
		end
		local hop = math.abs(math.sin(t * 5 + info.phase)) * 0.5
		model:PivotTo(info.base + Vector3.new(0, hop, 0))
	end

	for model, info in spins do
		if not model.Parent then
			spins[model] = nil
			continue
		end
		model:PivotTo(info.base * CFrame.Angles(t * info.speed, 0, 0))
	end

	local serverT = workspace:GetServerTimeNow()
	for model, info in jellies do
		if not model.Parent then
			jellies[model] = nil
			continue
		end
		local z = math.sin(serverT * info.speed + info.phase) * info.amp
		local bob = math.sin(serverT * 2.2 + info.phase) * 0.35
		local squish = 1 + math.sin(serverT * 4 + info.phase) * 0.08
		model:PivotTo(CFrame.new(info.base.Position + Vector3.new(0, bob, z)) * CFrame.Angles(0, serverT * 0.5, 0))
		local bell = model.PrimaryPart
		if bell then
			bell.Size = Vector3.new(4 * squish, 3 / squish, 4 * squish)
		end
	end

	for model, info in ladles do
		if not model.Parent then
			ladles[model] = nil
			continue
		end
		-- 냄비 가운데를 세로축으로 국자째 빙글빙글 돌린다.
		local pivot = CFrame.new(info.center)
		model:PivotTo(pivot * CFrame.Angles(0, t * STIR_SPEED, 0) * pivot:Inverse() * info.base)
	end

	for model, info in workers do
		if not model.Parent then
			workers[model] = nil
			continue
		end
		local p = t * 5 + info.phase
		for motor, c0 in info.joints do
			local name = motor.Name
			if name == "RightShoulder" then
				motor.C0 = c0 * CFrame.Angles(math.rad(-55 + math.sin(p) * 25), 0, 0)
			elseif name == "LeftShoulder" then
				motor.C0 = c0 * CFrame.Angles(math.rad(-50 + math.sin(p + math.pi) * 20), 0, 0)
			elseif name == "RightElbow" or name == "LeftElbow" then
				motor.C0 = c0 * CFrame.Angles(math.rad(35 + math.sin(p * 2) * 10), 0, 0)
			elseif name == "Neck" then
				motor.C0 = c0 * CFrame.Angles(math.rad(-12 + math.sin(p * 0.3) * 5), math.rad(math.sin(p * 0.17) * 15), 0)
			end
		end
	end

	for model, info in goldens do
		if not model.Parent then
			goldens[model] = nil
			continue
		end
		-- 처음엔 작게 톡 튀어나오고, 그다음 위아래로 둥실거리며 돈다.
		local age = t - info.born
		local pop = math.min(age / 0.35, 1)
		local p = info.phase
		if info.creature then
			-- 바닥의 바다 재료(게·문어…): 저마다 다른 쪽을 보고, 두리번거리듯 천천히 좌우로 돌며 살짝 들썩인다
			local bob = math.abs(math.sin(t * 2 + p)) * 0.3
			model:PivotTo(info.base * CFrame.new(0, bob, 0) * CFrame.Angles(0, p + math.sin(t * 0.7 + p) * 0.8, 0))
		else
			-- 황금 낙곱새: 처음엔 작게 톡 튀어나오고, 그다음 위아래로 둥실거리며 돈다 (저마다 다른 각도에서 시작)
			local lift = (1 - (1 - pop) ^ 3) * 1 + math.sin(t * 2.4 + p) * 0.6
			model:PivotTo(info.base * CFrame.new(0, lift - 1, 0) * CFrame.Angles(0, t * 1.8 + p, math.rad(12)))
		end
	end

	bulbTimer += dt
	if bulbTimer > 0.25 then
		bulbTimer = 0
		local step = math.floor(t * 4) % 3
		for folder in bulbFolders do
			for _, bulb in folder:GetDescendants() do
				local n = bulb:GetAttribute("Blink")
				if n and bulb:IsA("BasePart") then
					bulb.Transparency = if (n % 3) == step then 0.6 else 0
				end
			end
		end
	end
end)
