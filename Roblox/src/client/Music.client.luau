-- 배경 음악: 서 있는 장소(동네 · 바다 · 시골 장터)에 맞는 곡을 틀고, 장소가 바뀌면 천천히 바꿔 튼다.
-- 화면의 "음악 끄기" 버튼(Main.client)은 내 플레이어 속성 MusicOff를 바꾸고, 여기서 그걸 보고 소리를 줄인다.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local MusicData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MusicData"))

local player = Players.LocalPlayer

local sounds: { [string]: Sound } = {}
for zone, track in MusicData.tracks do
	if track.id ~= 0 then
		local s = Instance.new("Sound")
		s.Name = "Music_" .. zone
		s.SoundId = "rbxassetid://" .. track.id
		s.Looped = true
		s.Volume = 0
		s.Parent = SoundService
		sounds[zone] = s
	end
end

local current: string? = nil

local function fade(s: Sound, volume: number)
	local tween = TweenService:Create(s, TweenInfo.new(MusicData.FADE_SECONDS, Enum.EasingStyle.Sine), { Volume = volume })
	tween:Play()
	if volume == 0 then
		tween.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed and s.Volume == 0 then
				s:Pause()
			end
		end)
	end
end

local function apply(zone: string)
	local off = player:GetAttribute("MusicOff") == true
	for name, s in sounds do
		if name == zone and not off then
			if not s.IsPlaying then
				s:Resume()
			end
			fade(s, MusicData.tracks[name].volume)
		elseif s.Volume > 0 or s.IsPlaying then
			fade(s, 0)
		end
	end
	current = zone
end

player:GetAttributeChangedSignal("MusicOff"):Connect(function()
	apply(current or "town")
end)

-- 0.5초마다 내가 어느 장소에 있는지 본다 (원정 문을 지나면 순간이동하므로 이걸로 충분하다)
task.spawn(function()
	while true do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local zone = if root then MusicData.zoneAt(root.Position) else "town"
		if zone ~= current then
			apply(zone)
		end
		task.wait(0.5)
	end
end)
