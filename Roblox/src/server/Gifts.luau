-- 가구 선물 상자 모양 만들기. 언제·어디에 떨어지고 누가 여는지는 Main이 정한다.
-- 하늘에서 툭 떨어져 바닥에 앉고, 누르면(ClickDetector) 위로 튀며 사라진다. 시간이 다 되면 작아지며 사라진다.
local TweenService = game:GetService("TweenService")

local Gifts = {}

local SIZE = 3
local RED = Color3.fromRGB(226, 64, 42)
local GOLD = Color3.fromRGB(244, 190, 40)

local function part(props): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	-- 공(Ball)은 가장 짧은 변 크기의 구가 되어 버려서, 납작한 타원은 블록 + 구 모양 메시로 만든다
	if p.Shape == Enum.PartType.Ball and (p.Size.X ~= p.Size.Y or p.Size.Y ~= p.Size.Z) then
		p.Shape = Enum.PartType.Block
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	return p
end

-- 상자 하나 (바닥 가운데가 원점)
local function boxModel(): (Model, Part)
	local model = Instance.new("Model")
	model.Name = "GiftBox"
	local body = part({ Name = "Body", Size = Vector3.new(SIZE, SIZE * 0.8, SIZE), Color = RED, Material = Enum.Material.SmoothPlastic, CFrame = CFrame.new(0, SIZE * 0.4, 0) })
	body.Parent = model
	part({ Name = "Lid", Size = Vector3.new(SIZE * 1.08, SIZE * 0.22, SIZE * 1.08), Color = RED, Material = Enum.Material.SmoothPlastic, CFrame = CFrame.new(0, SIZE * 0.88, 0) }).Parent = model
	-- 금색 리본 (십자) + 위의 나비
	part({ Name = "RibbonX", Size = Vector3.new(SIZE * 1.1, SIZE * 1.02, SIZE * 0.2), Color = GOLD, CFrame = CFrame.new(0, SIZE * 0.5, 0) }).Parent = model
	part({ Name = "RibbonZ", Size = Vector3.new(SIZE * 0.2, SIZE * 1.02, SIZE * 1.1), Color = GOLD, CFrame = CFrame.new(0, SIZE * 0.5, 0) }).Parent = model
	-- 나비 리본: 양쪽 고리(납작하고 넓은 타원, 가운데 짙은 구멍이 앞뒤로 비쳐 보여 '고리'로 읽힌다) + 가운데 매듭 + 뚜껑 위로 흘러내린 꼬리 둘
	local top = SIZE * 0.99
	local hole = Color3.fromRGB(176, 120, 14)
	for _, side in { -1, 1 } do
		local loop = CFrame.new(side * SIZE * 0.26, top + SIZE * 0.2, 0) * CFrame.Angles(0, 0, math.rad(side * -30))
		part({ Name = "BowLoop", Shape = Enum.PartType.Ball, Size = Vector3.new(SIZE * 0.56, SIZE * 0.36, SIZE * 0.16), Color = GOLD, CFrame = loop }).Parent = model
		part({ Name = "BowHole", Shape = Enum.PartType.Ball, Size = Vector3.new(SIZE * 0.3, SIZE * 0.14, SIZE * 0.17), Color = hole, CFrame = loop * CFrame.new(side * SIZE * 0.03, 0, 0) }).Parent = model
		part({ Name = "BowTail", Size = Vector3.new(SIZE * 0.13, SIZE * 0.04, SIZE * 0.5), Color = GOLD, CFrame = CFrame.new(side * SIZE * 0.12, top + SIZE * 0.02, -SIZE * 0.22) * CFrame.Angles(0, math.rad(side * -22), 0) }).Parent = model
		part({ Name = "BowTailEnd", Size = Vector3.new(SIZE * 0.13, SIZE * 0.3, SIZE * 0.04), Color = GOLD, CFrame = CFrame.new(side * SIZE * 0.22, top - SIZE * 0.1, -SIZE * 0.5) * CFrame.Angles(0, math.rad(side * -22), 0) }).Parent = model
	end
	part({ Name = "BowKnot", Size = Vector3.new(SIZE * 0.16, SIZE * 0.16, SIZE * 0.2), Color = hole, CFrame = CFrame.new(0, top + SIZE * 0.12, 0) }).Parent = model
	part({ Name = "BowKnotWrap", Size = Vector3.new(SIZE * 0.12, SIZE * 0.18, SIZE * 0.22), Color = GOLD, CFrame = CFrame.new(0, top + SIZE * 0.12, 0) }).Parent = model
	-- 누르기 쉽게 보이지 않는 큰 공이 클릭을 받는다
	local hitbox = part({ Name = "Hitbox", Shape = Enum.PartType.Ball, Size = Vector3.one * SIZE * 2.2, Transparency = 1, CFrame = CFrame.new(0, SIZE * 0.5, 0) })
	hitbox.Parent = model
	model.PrimaryPart = hitbox
	model.WorldPivot = CFrame.new()
	return model, hitbox
end

-- ground(바닥 위 자리)에 상자를 떨어뜨린다. 누가 누르면 onClick(player)이 true를 돌려줄 때만 열린다.
-- lifetime초가 지나면 저절로 사라진다. 돌려주는 함수를 부르면 바로 치운다.
function Gifts.spawn(parent: Instance, ground: CFrame, lifetime: number, onClick: (Player) -> boolean): () -> ()
	local model, hitbox = boxModel()

	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Color = ColorSequence.new(Color3.fromRGB(255, 236, 150))
	sparkle.LightEmission = 1
	sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) })
	sparkle.Lifetime = NumberRange.new(0.6, 1.1)
	sparkle.Rate = 12
	sparkle.Speed = NumberRange.new(2, 4)
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Parent = hitbox

	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 10
	light.Brightness = 1.5
	light.Parent = hitbox

	local click = Instance.new("ClickDetector")
	click.MaxActivationDistance = 120
	click.Parent = hitbox

	-- 하늘에서 떨어진다 (통 튀며 앉는다)
	local turn = CFrame.Angles(0, math.random() * math.pi * 2, 0)
	local drop = Instance.new("NumberValue")
	drop.Value = 30
	model:PivotTo(ground * CFrame.new(0, drop.Value, 0) * turn)
	drop.Changed:Connect(function(v)
		if model.Parent then
			model:PivotTo(ground * CFrame.new(0, v, 0) * turn)
		end
	end)
	model.Parent = parent
	local fall = TweenService:Create(drop, TweenInfo.new(0.9, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out), { Value = 0 })
	fall:Play()
	fall.Completed:Once(function()
		drop:Destroy()
	end)

	local alive = true
	local function remove(opened: boolean)
		if not alive then
			return
		end
		alive = false
		click:Destroy()
		sparkle.Enabled = false
		fall:Cancel()
		local value = Instance.new("NumberValue")
		value.Value = 1
		local scale0 = model:GetScale()
		local pivot0 = model:GetPivot()
		value.Changed:Connect(function(v)
			model:ScaleTo(math.max(scale0 * v, 0.01))
			model:PivotTo(pivot0 + Vector3.new(0, if opened then (1 - v) * 6 else 0, 0))
		end)
		local tween = TweenService:Create(value, TweenInfo.new(if opened then 0.35 else 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Value = 0 })
		tween:Play()
		tween.Completed:Connect(function()
			model:Destroy()
		end)
	end

	click.MouseClick:Connect(function(player)
		if alive and onClick(player) then
			remove(true)
		end
	end)
	task.delay(lifetime, remove, false)

	return function()
		remove(false)
	end
end

return Gifts
