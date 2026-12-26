# Builds the file for Google Play: dist\sunlit-chess-<version>.aab
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..\..' | Resolve-Path
$mobile = Join-Path $root 'apps\mobile'
if (-not (Test-Path (Join-Path $mobile 'android\key.properties'))) { Write-Host 'There is no key yet. Run tools\store\make-key.ps1 first.'; exit 1 }
$version = (Select-String -Path (Join-Path $mobile 'pubspec.yaml') -Pattern '^version: (.+)$').Matches[0].Groups[1].Value.Trim()
Push-Location $mobile
try {
    & 'C:\dev\sdk\flutter-3.50.4\bin\flutter.bat' build appbundle --release --target-platform android-arm64 --dart-define=CHESS_SERVER=https://chess.belastih.com
    if ($LASTEXITCODE -ne 0) { exit 1 }
} finally { Pop-Location }
$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force $dist | Out-Null
$file = Join-Path $dist "sunlit-chess-$version.aab"
Copy-Item (Join-Path $mobile 'build\app\outputs\bundle\release\app-release.aab') $file -Force
Write-Host "Ready for Google Play: $file"
