# 다른 컴퓨터에서 이어서 작업하기

코드는 GitHub에, 맵·모델(꽃게, 부지 장식 등)은 로블록스 플레이스(101341474859539)에 있어요.

## 처음 한 번
1. Git, Roblox Studio, Claude 데스크톱 앱 설치. Studio는 한 번 열어서 로그인.
2. 저장소 받기
   ```powershell
   git clone https://github.com/cho-minseo/NakgobsaeClicker.git
   ```
3. 받은 폴더에서 설치 스크립트 실행 (Rokit, Rojo 7.7.1, Studio용 Rojo 플러그인)
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\Roblox\tools\setup-laptop.ps1
   ```
4. Claude 메모리(작업 규칙) 옮기기: 바탕화면의 `claude-memory.zip` 안의 `memory` 폴더를
   `%USERPROFILE%\.claude\projects\<폴더 경로를 - 로 바꾼 이름>\memory` 에 넣기.
   저장소를 `C:\Users\owner\Desktop\CookieClicker` 에 받았다면 이름은 `C--Users-owner-Desktop-CookieClicker`.
   (Claude 세션을 한 번 열면 그 폴더가 생겨요.)

## 매번
- 시작할 때: `git pull` → Studio에서 플레이스 열기 → Claude에게 "Rojo 연결해줘"
- 끝낼 때: Claude에게 "올려줘" (코드) + Studio에서 파일 → Roblox에 저장 (모델·맵)
- 두 컴퓨터에서 Studio를 동시에 열어 두지 않기. 나중에 저장한 쪽이 덮어써요.
