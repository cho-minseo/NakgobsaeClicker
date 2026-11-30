-- 황금 낙곱새 모양 만들기. 언제·어디에 나타나고 누가 먹는지는 Main이 정한다.
-- 겉모습: 직접 만든 냄비 모델(ServerStorage.PotModel)을 금색으로 칠한 것. 없으면 금색 원반.
-- 누르기 쉽게 보이지 않는 큰 공(Hitbox)이 클릭을 받는다. 빙글빙글 도는 건 클라이언트(Ambient)가 한다.
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Golden = {}

local GOLD = Color3.fromRGB(244, 168, 20)
local WIDTH = 4.5

local function goldVisual(): Model
	local template = ServerStorage:FindFirstChild("PotModel")
	local model: Model
	if template then
		model = template:Clone()
		for _, d in model:GetDescendants() do
			if d:IsA("SurfaceAppearance") or d:IsA("LuaSourceContainer") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Color = GOLD
				d.Material = Enum.Material.SmoothPlastic
				d.Reflectance = 0.15
				if d:IsA("MeshPart") then
					d.TextureID = ""
				end
			end
		end
	else
		model = Instance.new("Model")
		local disc = Instance.new("Part")
		disc.Shape = Enum.PartType.Cylinder
		disc.Size = Vector3.new(1.2, WIDTH, WIDTH)
		disc.CFrame = CFrame.Angles(0, 0, math.rad(90))
		disc.Color = GOLD
		disc.Reflectance = 0.15
		disc.Parent = model
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
		end
	end
	local _, size = model:GetBoundingBox()
	model:ScaleTo(model:GetScale() * WIDTH / math.max(size.X, size.Z, 0.1))
	return model
end

-- cframe 자리에 황금 낙곱새를 띄운다. 누가 누르면 onClick(player)이 true를 돌려줄 때만 사라진다.
-- lifetime초가 지나면 저절로 사라진다. 돌려주는 함수를 부르면 바로 치운다.
function Golden.spawn(parent: Instance, cframe: CFrame, lifetime: number, onClick: (Player) -> boolean, big: boolean?): () -> ()
	local holder = Instance.new("Model")
	holder.Name = if big then "PlazaGolden" else "Golden"

	local hitbox = Instance.new("Part")
	hitbox.Name = "Hitbox"
	hitbox.Shape = Enum.PartType.Ball
	hitbox.Size = Vector3.one * (if big then 10 else 7)
	hitbox.Transparency = 1
	hitbox.Anchored = true
	hitbox.CanCollide = false
	hitbox.CanTouch = false
	hitbox.CFrame = cframe
	hitbox.Parent = holder
	holder.PrimaryPart = hitbox

	local visual = goldVisual()
	if big then
		visual:ScaleTo(visual:GetScale() * 1.6)
	end
	-- 모델 가운데가 cframe에 오게 (모델 피벗이 가운데가 아닐 수 있다)
	local box = visual:GetBoundingBox()
	visual:PivotTo(cframe * box:ToObjectSpace(visual:GetPivot()))
	visual.Name = "Visual"
	visual.Parent = holder

	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = if big then 20 else 12
	light.Brightness = 2
	light.Parent = hitbox

	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Color = ColorSequence.new(Color3.fromRGB(255, 236, 150))
	sparkle.LightEmission = 1
	sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	sparkle.Lifetime = NumberRange.new(0.6, 1.2)
	sparkle.Rate = if big then 30 else 14
	sparkle.Speed = NumberRange.new(2, 4)
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Parent = hitbox

	local click = Instance.new("ClickDetector")
	click.MaxActivationDistance = 120
	click.Parent = hitbox

	holder.Parent = parent
	CollectionService:AddTag(holder, "GoldenSpin")

	local alive = true
	local function remove(claimed: boolean)
		if not alive then
			return
		end
		alive = false
		click:Destroy()
		sparkle.Enabled = false
		CollectionService:RemoveTag(holder, "GoldenSpin")
		-- 먹으면 위로 톡 튀며 사라지고, 시간이 다 되면 작아지며 사라진다.
		local value = Instance.new("NumberValue")
		value.Value = 1
		local scale0 = visual:GetScale()
		local pivot0 = visual:GetPivot()
		value.Changed:Connect(function(v)
			visual:ScaleTo(math.max(scale0 * v, 0.01))
			visual:PivotTo(pivot0 + Vector3.new(0, if claimed then (1 - v) * 6 else 0, 0))
		end)
		local tween = TweenService:Create(value, TweenInfo.new(if claimed then 0.35 else 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Value = 0 })
		tween:Play()
		tween.Completed:Connect(function()
			holder:Destroy()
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

return Golden
