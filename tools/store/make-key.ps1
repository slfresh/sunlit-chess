# Makes the key that signs Sunlit Chess for Google Play. Run it once. Only you see the password.
param([string]$Folder = (Join-Path $env:USERPROFILE 'SunlitChess-key'))
$ErrorActionPreference = 'Stop'
$android = Join-Path $PSScriptRoot '..\..\apps\mobile\android' | Resolve-Path
$store = Join-Path $Folder 'sunlit-chess-upload.jks'
$settings = Join-Path $android 'key.properties'
if ((Test-Path $store) -or (Test-Path $settings)) {
    Write-Host "There is already a key ($store or $settings). Nothing was changed."
    exit 1
}
$keytool = 'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe'
if (-not (Test-Path $keytool)) { $keytool = (Get-Command keytool).Source }

function Read-Secret($text) {
    [Net.NetworkCredential]::new('', (Read-Host $text -AsSecureString)).Password
}
Write-Host 'Choose a password for the key: at least 12 letters and digits (a to z, A to Z, 0 to 9).'
Write-Host 'Nothing appears while you type. Save it in your password manager now.'
while ($true) {
    $password = Read-Secret 'Password'
    if ($password -cnotmatch '^[A-Za-z0-9]{12,}$') { Write-Host 'Please use at least 12 characters, only letters and digits.'; continue }
    if ($password -cne (Read-Secret 'The same password again')) { Write-Host 'The two were different. Once more, please.'; continue }
    break
}
New-Item -ItemType Directory -Force $Folder | Out-Null
$env:SUNLIT_KEY = $password
try {
    # Windows PowerShell treats every note from keytool as an error, so only its result counts.
    $ErrorActionPreference = 'Continue'
    & $keytool -genkeypair -keystore $store -storetype PKCS12 -alias upload -keyalg RSA -keysize 4096 -validity 10950 `
        -dname 'CN=Sunlit Chess' -storepass:env SUNLIT_KEY -keypass:env SUNLIT_KEY 2>&1 | Out-Null
    $result = $LASTEXITCODE
} finally {
    $ErrorActionPreference = 'Stop'
    Remove-Item Env:SUNLIT_KEY
}
if ($result -ne 0 -or -not (Test-Path $store)) { Write-Host 'The key could not be made.'; exit 1 }
$lines = "storeFile=$($store -replace '\\', '/')", "storePassword=$password", 'keyAlias=upload', "keyPassword=$password"
[IO.File]::WriteAllText($settings, ($lines -join "`n") + "`n")
# Only this Windows user may read the two files.
foreach ($file in $store, $settings) { icacls $file /inheritance:r /grant:r "$($env:USERDOMAIN)\$($env:USERNAME):F" | Out-Null }
Write-Host ''
Write-Host "Done. Your key: $store"
Write-Host 'Copy this file to a second safe place, such as a USB stick or your cloud drive.'
