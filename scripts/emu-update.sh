#!/usr/bin/env bash
#
# emu:update — refresh the local `wolfmod` Android emulator to the latest
# finished EAS Android build, then boot + launch it.
#
# Booting `emulator -avd wolfmod` alone never updates the installed app; this
# fetches the newest EAS build's APK and `adb install -r`s it (keeping data).
# Standalone PROD build — hits spotted-salamander-482. For live code edits use
# `npm run android` (Expo Go, DEV) instead.
#
set -euo pipefail

PKG="com.jabistro.wolfmod"
AVD="wolfmod"
SDK="/opt/homebrew/share/android-commandlinetools"

# Prefer tools on PATH; fall back to the Homebrew SDK absolute paths, since a
# fresh shell may not have the Android env from ~/.zshrc loaded.
ADB="$(command -v adb || echo "$SDK/platform-tools/adb")"
EMULATOR="$(command -v emulator || echo "$SDK/emulator/emulator")"

echo "==> Finding latest finished EAS Android build..."
META="$(npx eas-cli build:list --platform android --status finished --limit 1 --json --non-interactive 2>/dev/null \
  | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{const b=JSON.parse(s)[0];if(!b){console.error("no finished build found");process.exit(1)}const u=b.artifacts&&b.artifacts.applicationArchiveUrl;if(!u){console.error("build has no APK artifact");process.exit(1)}process.stdout.write(b.appVersion+"\t"+u)})')"
VERSION="${META%%$'\t'*}"
URL="${META#*$'\t'}"
echo "    v$VERSION"

APK="/tmp/wolfmod-$VERSION.apk"
if [ -f "$APK" ]; then
  echo "==> APK already downloaded: $APK"
else
  echo "==> Downloading APK..."
  curl -fL --progress-bar -o "$APK" "$URL"
fi

# Boot the emulator if no device is attached. nohup + disown so it survives
# this script exiting (otherwise it dies with the shell's process group).
if ! "$ADB" get-state >/dev/null 2>&1; then
  echo "==> Booting emulator ($AVD)..."
  nohup "$EMULATOR" -avd "$AVD" >/tmp/emulator.log 2>&1 &
  disown
  "$ADB" wait-for-device
  until [ "$("$ADB" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ]; do sleep 2; done
fi

# boot_completed can flip to 1 before the package manager is ready to install
# (see wolfmod-android-emulator notes). Wait for `pm` to resolve, then retry.
until "$ADB" shell cmd package list packages >/dev/null 2>&1; do sleep 2; done

echo "==> Installing v$VERSION..."
for attempt in 1 2 3; do
  if "$ADB" install -r "$APK"; then break; fi
  echo "    install attempt $attempt failed; retrying in 3s..."
  sleep 3
done

echo "==> Launching..."
"$ADB" shell am start -n "$PKG/.MainActivity" >/dev/null

echo "==> Done — WolfMod v$VERSION running on the emulator."
