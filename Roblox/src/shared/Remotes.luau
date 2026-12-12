-- 서버 ↔ 클라이언트 통신 통로. 서버가 만들고 클라이언트는 기다렸다가 가져간다.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	"State", -- 서버 → 클라: 내 진행 상황 (낙곱새, 초당 생산, 건물·업그레이드)
	"Buy", -- 클라 → 서버: ("building", 번호, 개수) / ("upgrade", 번호)
	"Clicked", -- 서버 → 클라: 냄비 클릭으로 번 양 (떠오르는 숫자 연출)
	"Purchased", -- 서버 → 클라: 구매 성공 (소리·연출)
	"Golden", -- 서버 → 클라: 내가 먹은 황금 낙곱새 결과 { effect = "lucky"|"frenzy", amount?, duration?, plaza }
	"Announce", -- 서버 → 모두: 광장 소식 ("plazaSpawned" / "plazaClaimed", 이름)
	"Knock", -- 서버 → 맞은 사람: 뜰채에 밀려 날아갈 속도 (캐릭터는 각자 화면이 움직이므로 거기서 적용)
	"Decor", -- 클라 → 서버: 꾸미기 ("place", id, x, z, r) / ("remove", 자리 key)
	"Setting", -- 클라 → 서버: 저장해 둘 설정 ("music", 껐는지)
	"Title", -- 클라 → 서버: 칭호 달기 ("equip", id)
}

local folder = ReplicatedStorage:FindFirstChild("Remotes")
if RunService:IsServer() and not folder then
	folder = Instance.new("Folder")
	folder.Name = "Remotes"
	for _, name in NAMES do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	folder.Parent = ReplicatedStorage
elseif not folder then
	folder = ReplicatedStorage:WaitForChild("Remotes")
end

local remotes = {}
for _, name in NAMES do
	remotes[name] = (folder :: Instance):WaitForChild(name) :: RemoteEvent
end
return table.freeze(remotes)
