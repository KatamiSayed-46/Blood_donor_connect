#!/usr/bin/env bash
# Blood Donor Connect - start everything for a demo on Linux (or macOS).
#
#   1. Database + API in Docker (no Node.js or MySQL install needed)
#   2. Demo data (admin/admin123, donor1..donor5/password123)
#   3. USB phone: port forwarding so the app reaches the API
#   4. The app: built with Flutter, or a prebuilt APK
#
# Usage:
#   ./start-demo.sh                   build and run the app with Flutter
#   ./start-demo.sh --apk FILE.apk    install a prebuilt APK instead (no Flutter build)
#   ./start-demo.sh --backend-only    only start the database and API
set -u
cd "$(dirname "$0")"
ROOT="$PWD"

APK=""
BACKEND_ONLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --apk) APK="${2:-}"; shift 2 ;;
    --backend-only) BACKEND_ONLY=1; shift ;;
    -h | --help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1 (see --help)"; exit 1 ;;
  esac
done

step() { printf '\n\033[36m==> %s\033[0m\n' "$1"; }
info() { printf '    %s\n' "$1"; }
fail() { printf '\n\033[31mERROR: %s\033[0m\n' "$1"; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

# ---- 1. Docker ---------------------------------------------------------------
step 'Checking Docker'
have docker || fail 'Docker is not installed. See https://docs.docker.com/engine/install/'
DOCKER="docker"
if ! docker info >/dev/null 2>&1; then
  if docker info 2>&1 | grep -qi 'permission denied'; then
    info 'Your user cannot use Docker directly, so sudo is used (you may be asked for your password).'
    info 'To avoid this: sudo usermod -aG docker $USER   then log out and log in again.'
    DOCKER="sudo docker"
  fi
  $DOCKER info >/dev/null 2>&1 || fail 'Docker is not running. Start it with: sudo systemctl start docker'
fi
if $DOCKER compose version >/dev/null 2>&1; then
  COMPOSE="$DOCKER compose"
elif have docker-compose; then
  COMPOSE="${DOCKER%docker}docker-compose"
else
  fail 'Docker Compose is missing. Install it with: sudo apt install docker-compose-plugin'
fi
info "Using: $COMPOSE"

# A MySQL installed on this computer would block port 3306; use 3307 for the container instead.
port_busy() {
  if have ss; then ss -ltn 2>/dev/null | awk '{print $4}' | grep -qE "[:.]$1\$"
  elif have lsof; then lsof -iTCP:"$1" -sTCP:LISTEN >/dev/null 2>&1
  else return 1
  fi
}
if port_busy 3306 && ! $DOCKER ps --format '{{.Ports}}' 2>/dev/null | grep -q ':3306->' && ! grep -qs '^DB_HOST_PORT=' .env; then
  echo 'DB_HOST_PORT=3307' >>.env
  info 'Port 3306 is used by another MySQL on this computer; the database container will use 3307 (saved in .env).'
fi

step 'Starting database and API (first time downloads images, a few minutes)'
$COMPOSE up -d --build || fail 'docker compose failed. See the messages above.'

http_ok() {
  if have curl; then curl -fsS -m 2 "$1" >/dev/null 2>&1
  elif have wget; then wget -q -T 2 -O /dev/null "$1"
  else (exec 3<>/dev/tcp/127.0.0.1/4000) 2>/dev/null
  fi
}

step 'Waiting for the API'
ok=0
for _ in $(seq 1 90); do
  if http_ok http://localhost:4000/api/health; then ok=1; break; fi
  sleep 2
done
if [ "$ok" != 1 ]; then
  $COMPOSE logs --tail 40 api
  fail 'The API did not start. See the log above.'
fi
info 'API is up at http://localhost:4000'

step 'Loading demo data'
$COMPOSE exec -T api node db/seed.js || fail 'Could not load demo data.'

if [ "$BACKEND_ONLY" = 1 ]; then
  step 'Backend is running. Stop it later with: ./stop-demo.sh'
  exit 0
fi

# ---- 2. Phone ------------------------------------------------------------------
find_adb() {
  if have adb; then command -v adb; return; fi
  for d in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/Android/Sdk" "$HOME/Library/Android/sdk"; do
    if [ -n "$d" ] && [ -x "$d/platform-tools/adb" ]; then echo "$d/platform-tools/adb"; return; fi
  done
  if have flutter; then
    sdk=$(flutter doctor -v 2>/dev/null | sed -n 's/.*Android SDK at \(.*\)$/\1/p' | head -1)
    if [ -n "$sdk" ] && [ -x "$sdk/platform-tools/adb" ]; then echo "$sdk/platform-tools/adb"; fi
  fi
}

step 'Looking for the phone'
ADB=$(find_adb)
[ -n "$ADB" ] || fail 'adb was not found. Run "flutter doctor" and install the Android SDK platform-tools.'
devices=$("$ADB" devices)
SERIAL=$(printf '%s\n' "$devices" | awk 'NR > 1 && $2 == "device" { print $1; exit }')
if [ -z "$SERIAL" ]; then
  if printf '%s' "$devices" | grep -q 'no permissions'; then
    fail 'Linux is blocking USB access to the phone. Run: sudo apt install android-sdk-platform-tools-common && sudo usermod -aG plugdev $USER  then log out/in and replug the phone.'
  fi
  if printf '%s' "$devices" | grep -q 'unauthorized'; then
    fail 'Phone found but not authorized. Unlock it and tap "Allow USB debugging", then run again.'
  fi
  fail 'No phone found. Connect it by USB with USB debugging turned on, then run again.'
fi
info "Using phone $SERIAL ($("$ADB" -s "$SERIAL" shell getprop ro.product.model | tr -d '\r'))"
"$ADB" -s "$SERIAL" reverse tcp:4000 tcp:4000 >/dev/null || fail 'Port forwarding to the phone failed.'
info 'Port 4000 forwarded to the phone.'

# ---- 3. App ----------------------------------------------------------------------
if [ -n "$APK" ]; then
  step "Installing $APK"
  [ -f "$APK" ] || fail "APK not found: $APK"
  "$ADB" -s "$SERIAL" install -r "$APK" ||
    fail 'Install failed. If the app came from another computer, uninstall it from the phone first.'
  "$ADB" -s "$SERIAL" shell monkey -p com.bdc.blood_donor_connect -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
  step 'Done. The app is open on the phone. Demo login: donor1 / password123'
  exit 0
fi

step 'Checking Flutter'
have flutter || fail 'Flutter is not installed or not on PATH.'
version=$(flutter --version 2>/dev/null | grep -m1 '^Flutter ')
info "$version"
major=$(printf '%s' "$version" | sed -n 's/^Flutter \([0-9]*\)\.\([0-9]*\).*/\1/p')
minor=$(printf '%s' "$version" | sed -n 's/^Flutter \([0-9]*\)\.\([0-9]*\).*/\2/p')
if [ -n "$major" ] && { [ "$major" -lt 3 ] || { [ "$major" -eq 3 ] && [ "$minor" -lt 35 ]; }; }; then
  fail 'Flutter 3.35 or newer is needed. Run "flutter upgrade", or use: ./start-demo.sh --apk app-debug.apk'
fi

# The Android build (Gradle 8.12) runs on Java 17-23. A newer Java such as 25 fails immediately,
# so point Flutter at an installed JDK 17 or 21 when needed.
step 'Checking Java for the Android build'
java_major=$(flutter doctor -v 2>/dev/null | sed -n 's/.*Java version.*(build \([0-9]*\).*/\1/p' | head -1)
info "Flutter uses Java ${java_major:-unknown}"
if [ -n "$java_major" ] && { [ "$java_major" -lt 17 ] || [ "$java_major" -gt 23 ]; }; then
  JDK=""
  for d in /usr/lib/jvm/java-17-openjdk* /usr/lib/jvm/temurin-17* /usr/lib/jvm/java-21-openjdk* /usr/lib/jvm/temurin-21*; do
    if [ -x "$d/bin/java" ]; then JDK="$d"; break; fi
  done
  if [ -z "$JDK" ]; then
    fail "Java $java_major can't build this app (needs 17-23). Install JDK 17:  sudo apt install openjdk-17-jdk   then run this script again. Or skip the build: ./start-demo.sh --apk ../app-debug.apk"
  fi
  info "Switching Flutter to $JDK"
  flutter config --jdk-dir="$JDK" >/dev/null || fail "Could not set the JDK. Run: flutter config --jdk-dir=$JDK"
fi

step 'Building and running the app (first build takes 5-15 minutes)'
info 'Keys while running: r = hot reload, R = restart, q = quit'
cd "$ROOT/mobile"
flutter pub get >/dev/null
exec flutter run -d "$SERIAL"
