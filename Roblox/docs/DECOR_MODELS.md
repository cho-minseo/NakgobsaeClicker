# 가구 모델 (꾸미기)

가구는 `shared/DecorModels.luau`가 만든다. 진짜 모델이 있으면 그걸 쓰고, 없으면 예전 블록 모양으로 보인다.

- 서버가 시작할 때 `server/Decor.luau`가 ServerStorage 모델을 `ReplicatedStorage.DecorAssets`에 아이템 id 이름으로 복사한다.
- 낙지·새우 동상, 해파리 등불, 등불, 깃발, 황금 낙곱새는 원래 있던 모델(SeaModels, RebirthModels)을 쓴다.
- 나머지 16개는 Roblox AI(generate_mesh)로 만든 모델이다. Studio의 `ServerStorage.DecorModels` 폴더에 아이템 id 이름으로 둔다.

## AI 모델 에셋 번호 (내 계정에 저장됨)

| 아이템 | 에셋 번호 |
|---|---|
| tree 나무 | 112031240897862 |
| parasol 파라솔 | 139542866410345 |
| pyeongsang 평상 | 127152957343225 |
| fence 나무 울타리 | 72358630282257 |
| bush 덤불 | 127339528771676 |
| fountain 분수 | 83322196437259 |
| rock 바위 | 128000474602248 |
| flower_bed 꽃밭 | 98852832141005 |
| pond 연못 | 95201020011799 |
| chair 의자 | 127008298547157 |
| table 테이블 | 71818288392369 |
| street_lamp 가로등 | 97864323683215 |
| cow_statue 소 동상 | 88104032090055 |
| stone_wall 돌담 | 77449659510162 |
| path_tile 돌길 | 115368687896673 |
| scarecrow 허수아비 | 129666702556621 |

## ServerStorage.DecorModels가 없어졌을 때 되살리기

Studio 명령창(보기 → 명령 모음)에 붙여 넣고 실행한 다음 저장한다.

```lua
local ids = {
	tree = 112031240897862, parasol = 139542866410345, pyeongsang = 127152957343225,
	fence = 72358630282257, bush = 127339528771676, fountain = 83322196437259,
	rock = 128000474602248, flower_bed = 98852832141005, pond = 95201020011799,
	chair = 127008298547157, table = 71818288392369, street_lamp = 97864323683215,
	scarecrow = 129666702556621, cow_statue = 88104032090055, stone_wall = 77449659510162,
	path_tile = 115368687896673,
}
local folder = game.ServerStorage:FindFirstChild("DecorModels") or Instance.new("Folder")
folder.Name = "DecorModels"
folder.Parent = game.ServerStorage
for id, assetId in ids do
	if not folder:FindFirstChild(id) then
		local got = game:GetService("InsertService"):LoadAsset(assetId)
		local m = got:GetChildren()[1]
		if m then
			if not m:IsA("Model") then
				local wrap = Instance.new("Model")
				m.Parent = wrap
				m = wrap
			end
			for _, d in m:GetDescendants() do
				if d:IsA("LuaSourceContainer") then d:Destroy() end
			end
			m.Name = id
			m.Parent = folder
		end
		got:Destroy()
	end
end
print("DecorModels:", #folder:GetChildren())
```
