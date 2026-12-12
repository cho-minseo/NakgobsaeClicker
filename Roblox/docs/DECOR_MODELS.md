# 가구 모델 (꾸미기)

가구는 `shared/DecorModels.luau`가 만든다. 진짜 모델이 있으면 그걸 쓰고, 없으면 예전 블록 모양으로 보인다.

- 서버가 시작할 때 `server/Decor.luau`가 ServerStorage 모델을 `ReplicatedStorage.DecorAssets`에 아이템 id 이름으로 복사한다.
- 낙지·새우 동상, 해파리 등불, 등불, 깃발, 황금 낙곱새는 원래 있던 모델(SeaModels, RebirthModels)을 쓴다.
- 나머지 16개는 Roblox AI(generate_mesh)로 만든 모델이다. Studio의 `ServerStorage.DecorModels` 폴더에 아이템 id 이름으로 둔다.
- 광장 장식, 시골 장터 나무·허수아비·건초 더미, 바다 바위도 이 모델을 쓴다 (`DecorModels.propAt`).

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
| hay_bale 건초 더미 (시골 장터 장식) | 110382819300140 |

## ServerStorage.DecorModels가 없어졌을 때 되살리기

Studio 명령창(보기 → 명령 모음)에 붙여 넣고 실행한 다음 저장한다.

```lua
local ids = {
	tree = 112031240897862, parasol = 139542866410345, pyeongsang = 127152957343225,
	fence = 72358630282257, bush = 127339528771676, fountain = 83322196437259,
	rock = 128000474602248, flower_bed = 98852832141005, pond = 95201020011799,
	chair = 127008298547157, table = 71818288392369, street_lamp = 97864323683215,
	scarecrow = 129666702556621, cow_statue = 88104032090055, stone_wall = 77449659510162,
	path_tile = 115368687896673, hay_bale = 110382819300140,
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

## 건물·도우미 AI 모델 (12/12)

`Plots`는 `ServerStorage.BuildingModels.<건물 id>`가 있으면 그 모델을, 없으면 `BuildingArt`가 코드로 만든 모양을 쓴다.
(프랜차이즈만 코드 모양이 더 나아 늘 `BuildingArt`를 쓴다.)
`Helpers`는 `ServerStorage.HelperMom` / `HelperFriend`가 있으면 그 R15 모델을, 없으면 기본 몸에 앞치마를 입혀 쓴다.

| 자리 | 어디에 | 만든 방법 |
|---|---|---|
| 새우 양식장 | `BuildingModels.shrimp_farm` | AI 메시, 에셋 116725591244666 |
| 갯벌 체험장 | `BuildingModels.mudflat` | AI 메시 (두 번째 생성본) |
| 엄마 도우미 | `ServerStorage.HelperMom` | AI 메시 → 자동 리깅(R15), 키 5 |
| 친구 도우미 | `ServerStorage.HelperFriend` | AI 메시 → 자동 리깅(R15), 키 4.7 |

- AI 모델은 앞이 -Z라서, 건물은 기준점을 바닥 가운데 + 180° 돌려 저장했다 (건물 앞 = 냄비 쪽 +Z).
- 리깅한 도우미는 에셋 하나로 다시 불러올 수 없다. **Studio에서 저장·게시해야 남는다.** 없어져도 게임은 예전 모양으로 돌아갈 뿐 깨지지 않는다.

## 한옥 꾸러미 (로벅스 게임패스 `hanokSet`, 149 R$)

꾸미기 → 「한옥」 탭. 꾸러미를 사면 낙곱새 없이 놓는다(가격 0). 선물 상자에서는 나오지 않는다.
게임패스 번호(`Passes.hanokSet.id`)가 0이면 게시된 게임에서는 탭이 숨겨진다 (Studio에서는 보임).

| 아이템 id | 이름 | 칸 | 에셋 |
|---|---|---|---|
| hanok_wall | 기와 담장 | 2×1 | 126752145638427 |
| jangdokdae | 장독대 | 2×2 | 130042151736646 |
| seokdeung | 석등 | 1×1 | 101681948140036 |
| cheongsa_lantern | 청사초롱 | 1×1 | 139904262700083 |
| hanok_gate | 한옥 대문 | 3×1 | 110294431544802 |
| jeongja | 정자 | 4×4 | 77894277703695 |

모두 `ServerStorage.DecorModels/<id>`에 있고, 위 되살리기 스크립트의 목록에 id·에셋 번호를 더하면 다시 넣을 수 있다.

## 건물 카툰 통일 (12/12)

건물을 한 스타일(둥글둥글 카툰)로 맞추려고 AI로 새로 만들었다. `ServerStorage.BuildingModels/<id>`에 있고,
예전 모델(스토어 헛간·배 등)은 `ServerStorage.BuildingModelsOld`에 남겨 두었다. 갯벌 체험장·새우 양식장은 이미 카툰이라 그대로.
건물 크기는 `shared/PlotLayout.luau`의 `sizes`(다 지었을 때 긴 쪽 길이)로 정한다.

| 건물 id | 에셋 |
|---|---|
| part_timer | 134506822057934 |
| cow_ranch | 103222495600133 |
| gopchang_alley | 89657837825397 |
| octopus_trap_fleet | (두 번째 생성 · Studio에만) |
| shrimp_trawler | 121004448773265 |
| franchise | 97202854954292 |
| giant_octopus_shrine | 136895902412637 |
| space_ranch | 120592692697715 |
| parallel_kitchen | 90143996370374 |
