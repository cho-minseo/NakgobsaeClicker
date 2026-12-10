# 새 컴퓨터(노트북)에서 로블록스 낙곱새 작업 환경을 한 번에 준비하는 스크립트
# 사용법: 저장소를 clone 한 뒤, PowerShell 에서
#   powershell -ExecutionPolicy Bypass -File .\Roblox\tools\setup-laptop.ps1
# 미리 설치해 둘 것: Git, Roblox Studio (한 번 실행해서 로그인까지)

$ErrorActionPreference = 'Stop'
$robloxDir = Split-Path -Parent $PSScriptRoot

function Step($msg) { Write-Host "`n== $msg" -ForegroundColor Cyan }

Step 'Git 확인'
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host 'Git 이 없어요. https://git-scm.com 에서 설치한 뒤 다시 실행해 주세요.' -ForegroundColor Red
    exit 1
}
git --version

Step 'Rokit 설치 (Rojo 버전 관리 도구)'
$rokitBin = Join-Path $env:USERPROFILE '.rokit\bin'
if (-not (Test-Path (Join-Path $rokitBin 'rokit.exe'))) {
    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'aarch64' } else { 'x86_64' }
    $url = "https://github.com/rojo-rbx/rokit/releases/download/v1.2.0/rokit-1.2.0-windows-$arch.zip"
    $tmp = Join-Path $env:TEMP "rokit-setup-$(Get-Random)"
    New-Item -ItemType Directory -Path $tmp | Out-Null
    Invoke-WebRequest -Uri $url -OutFile (Join-Path $tmp 'rokit.zip')
    Expand-Archive -Path (Join-Path $tmp 'rokit.zip') -DestinationPath $tmp
    & (Join-Path $tmp 'rokit.exe') self-install
    Remove-Item -Recurse -Force $tmp
} else {
    Write-Host '이미 설치돼 있어요.'
}
$env:Path = "$rokitBin;$env:Path"

Step 'Rojo 7.7.1 설치 (rokit.toml 기준)'
Push-Location $robloxDir
try {
    rokit install --no-trust-check
    rojo --version

    Step 'Studio 에 Rojo 플러그인 설치'
    rojo plugin install
} finally {
    Pop-Location
}

Step '끝났어요'
Write-Host @"
다음 순서로 이어서 작업하면 돼요.
 1. Roblox Studio 를 (다시) 열고 플레이스 101341474859539 를 열기
 2. 이 폴더에서 Claude 세션을 열고 "Rojo 연결해줘" 라고 말하기
    (직접 할 때: Roblox 폴더에서  rojo serve  → Studio 플러그인 탭 Rojo → Connect)
 3. 두 컴퓨터의 Studio 를 동시에 열어 두지 않기 (나중에 저장한 쪽이 덮어써요)
"@
