<#
  Blood Donor Connect - start everything for a demo on this computer.

    1. Database + API in Docker (no Node.js or MySQL install needed)
    2. Demo data (admin/admin123, donor1..donor5/password123)
    3. USB phone: port forwarding so the app reaches the API
    4. The app: built with Flutter, or a prebuilt APK

  Usage (or double-click start-demo.bat):
    .\start-demo.ps1                      build and run the app with Flutter
    .\start-demo.ps1 -Apk app-debug.apk   install a prebuilt APK instead (no Flutter build)
    .\start-demo.ps1 -BackendOnly         only start the database and API
#>
param(
  [string]$Apk,
  [switch]$BackendOnly
)

$ErrorActionPreference = 'Continue'
$root = $PSScriptRoot
Set-Location $root

function Step([string]$msg) { Write-Host ''; Write-Host "==> $msg" -ForegroundColor Cyan }
function Info([string]$msg) { Write-Host "    $msg" }
function Fail([string]$msg) { Write-Host ''; Write-Host "ERROR: $msg" -ForegroundColor Red; exit 1 }

# Run a native command without PowerShell turning its stderr into red errors.
function Run([string]$cmd) { cmd /c "$cmd 2>&1" | Out-Host; return ($LASTEXITCODE -eq 0) }
function Quiet([string]$cmd) { cmd /c "$cmd >nul 2>&1"; return ($LASTEXITCODE -eq 0) }

# ---- 1. Docker ---------------------------------------------------------------
Step 'Checking Docker'
if (-not (Quiet 'docker --version')) { Fail 'Docker is not installed. Install Docker Desktop first.' }
if (-not (Quiet 'docker info')) { Fail 'Docker is not running. Open Docker Desktop, wait until it says "Engine running", then try again.' }
Info 'Docker is running.'

# Another MySQL (XAMPP, WAMP...) on port 3306 would block the database container.
$dbRunning = (cmd /c 'docker compose ps --status running -q db 2>nul' | Out-String).Trim()
if (-not $dbRunning) {
  $busy = Get-NetTCPConnection -LocalPort 3306 -State Listen -ErrorAction SilentlyContinue
  if ($busy) {
    $env:DB_HOST_PORT = '3307'
    Info 'Port 3306 is used by another program (probably XAMPP MySQL); using 3307 for the database.'
  }
}

Step 'Starting database and API (first time downloads images, a few minutes)'
if (-not (Run 'docker compose up -d --build')) { Fail 'docker compose failed. See the messages above.' }

Step 'Waiting for the API'
$healthy = $false
for ($i = 0; $i -lt 90; $i++) {
  try {
    $r = Invoke-RestMethod -Uri 'http://localhost:4000/api/health' -TimeoutSec 2
    if ($r.ok) { $healthy = $true; break }
  } catch {}
  Start-Sleep -Seconds 2
}
if (-not $healthy) {
  cmd /c 'docker compose logs --tail 40 api 2>&1' | Out-Host
  Fail 'The API did not start. Check the log above (docker compose logs api).'
}
Info 'API is up at http://localhost:4000'

Step 'Loading demo data'
if (-not (Run 'docker compose exec -T api node db/seed.js')) { Fail 'Could not load demo data.' }

if ($BackendOnly) {
  Step 'Backend is running. Stop it later with: docker compose down'
  exit 0
}

# ---- 2. Phone ------------------------------------------------------------------
function Find-Adb {
  $candidates = @()
  $onPath = Get-Command adb -ErrorAction SilentlyContinue
  if ($onPath) { $candidates += $onPath.Source }
  if ($env:ANDROID_HOME) { $candidates += Join-Path $env:ANDROID_HOME 'platform-tools\adb.exe' }
  if ($env:ANDROID_SDK_ROOT) { $candidates += Join-Path $env:ANDROID_SDK_ROOT 'platform-tools\adb.exe' }
  $candidates += Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
  $found = $candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
  if ($found) { return $found }
  # Last resort: ask Flutter where the Android SDK is
  $doctor = cmd /c 'flutter doctor -v 2>&1' | Out-String
  if ($doctor -match 'Android SDK at (.+)') {
    $path = Join-Path $Matches[1].Trim() 'platform-tools\adb.exe'
    if (Test-Path $path) { return $path }
  }
  return $null
}

Step 'Looking for the phone'
$adb = Find-Adb
if (-not $adb) { Fail 'adb was not found. Run "flutter doctor" and install the Android SDK platform-tools.' }
$devices = & $adb devices | Select-String -Pattern '^(\S+)\s+device$' | ForEach-Object { $_.Matches[0].Groups[1].Value }
if (-not $devices) {
  $unauthorized = & $adb devices | Select-String 'unauthorized'
  if ($unauthorized) { Fail 'Phone found but not authorized. Unlock it and tap "Allow USB debugging", then run again.' }
  Fail 'No phone found. Connect it by USB with USB debugging turned on, then run again.'
}
$serial = @($devices)[0]
Info "Using phone $serial ($(& $adb -s $serial shell getprop ro.product.model))"

& $adb -s $serial reverse tcp:4000 tcp:4000 | Out-Null
Info 'Port 4000 forwarded to the phone.'

# ---- 3. App ----------------------------------------------------------------------
if ($Apk) {
  Step "Installing $Apk"
  if (-not (Test-Path $Apk)) { Fail "APK not found: $Apk" }
  if (-not (Run "`"$adb`" -s $serial install -r `"$Apk`"")) { Fail 'Install failed. If the app is already installed from another computer, uninstall it from the phone first.' }
  & $adb -s $serial shell monkey -p com.bdc.blood_donor_connect -c android.intent.category.LAUNCHER 1 | Out-Null
  Step 'Done. The app is open on the phone. Demo login: donor1 / password123'
  exit 0
}

Step 'Checking Flutter'
$version = (cmd /c 'flutter --version 2>nul' | Select-Object -First 1)
if (-not $version) { Fail 'Flutter is not installed or not on PATH.' }
Info $version
if ($version -match 'Flutter (\d+)\.(\d+)') {
  if ([int]$Matches[1] -lt 3 -or ([int]$Matches[1] -eq 3 -and [int]$Matches[2] -lt 35)) {
    Fail 'Flutter 3.35 or newer is needed. Run "flutter upgrade", or use: .\start-demo.ps1 -Apk app-debug.apk'
  }
}

Step 'Building and running the app (first build takes 5-15 minutes)'
Info 'Keys while running: r = hot reload, R = restart, q = quit'
Set-Location (Join-Path $root 'mobile')
cmd /c 'flutter pub get 2>&1' | Out-Null
flutter run -d $serial
