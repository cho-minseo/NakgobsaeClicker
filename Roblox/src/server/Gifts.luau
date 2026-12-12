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
	part({ Name = "BowL", Shape = Enum.PartType.Ball, Size = Vector3.one * SIZE * 0.32, Color = GOLD, CFrame = CFrame.new(-SIZE * 0.17, SIZE * 1.1, 0) }).Parent = model
	part({ Name = "BowR", Shape = Enum.PartType.Ball, Size = Vector3.one * SIZE * 0.32, Color = GOLD, CFrame = CFrame.new(SIZE * 0.17, SIZE * 1.1, 0) }).Parent = model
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
