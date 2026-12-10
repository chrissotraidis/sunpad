#!/usr/bin/env bash
set -euo pipefail

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT
mkdir -p "$TEMP_DIR/home"

clang++ -x objective-c++ -std=gnu++2b -fobjc-arc \
  -framework Foundation -framework CoreHaptics -framework GameController \
  -I"$ROOT/apple/shared" \
  "$ROOT/apple/shared/SunPadDiagnostics.mm" \
  "$ROOT/apple/shared/SunPadControllerRumble.mm" \
  "$ROOT/tests/SunPadControllerRumbleTests.mm" \
  -o "$TEMP_DIR/SunPadControllerRumbleTests"

CFFIXED_USER_HOME="$TEMP_DIR/home" "$TEMP_DIR/SunPadControllerRumbleTests"

clang -std=gnu11 -c \
  -I"$ROOT/apple/ios/NSOGC" \
  "$ROOT/apple/ios/NSOGC/nsogc_protocol.c" \
  -o "$TEMP_DIR/nsogc_protocol.o"

clang -fobjc-arc -c \
  -I"$ROOT/apple/ios/NSOGC" \
  "$ROOT/apple/ios/NSOGC/NSOGCController.m" \
  -o "$TEMP_DIR/NSOGCController.o"

clang -fobjc-arc -c \
  -I"$ROOT/apple/ios/NSOGC" \
  "$ROOT/apple/ios/NSOGC/NSOGCManager.m" \
  -o "$TEMP_DIR/NSOGCManager.o"

clang++ -std=gnu++2b -fobjc-arc \
  -framework Foundation -framework CoreBluetooth -framework CoreHaptics \
  -framework GameController -framework IOKit -framework IOUSBHost \
  -I"$ROOT/apple/shared" -I"$ROOT/apple/ios" \
  "$TEMP_DIR/nsogc_protocol.o" \
  "$TEMP_DIR/NSOGCController.o" \
  "$TEMP_DIR/NSOGCManager.o" \
  "$ROOT/apple/ios/SunPadNSOGCBridge.mm" \
  "$ROOT/apple/shared/SunPadDiagnostics.mm" \
  "$ROOT/apple/shared/SunPadInputMixer.mm" \
  "$ROOT/apple/shared/SunPadControllerRumble.mm" \
  "$ROOT/tests/SunPadNSOGCRumbleAndInputTests.mm" \
  -o "$TEMP_DIR/SunPadNSOGCRumbleAndInputTests"

CFFIXED_USER_HOME="$TEMP_DIR/home" "$TEMP_DIR/SunPadNSOGCRumbleAndInputTests"

# The haptics engine must be running before a pattern player is created.
rumble="$ROOT/apple/shared/SunPadControllerRumble.mm"
python3 - "$rumble" <<'PY'
import sys
source = open(sys.argv[1]).read()
assert source.index("startAndReturnError") < source.index("createPlayerWithPattern")
PY

grep -Fq 'extern "C" bool SunPadSetRumble(bool enabled)' "$rumble"
grep -Fq 'SunPadSetRumble(strength > 0)' "$ROOT/apple/ios/SunPadEngineHost.mm"
grep -Fq 'std::atomic<bool> _running;' "$ROOT/apple/ios/SunPadEngineHost.mm"
grep -Fq 'os_unfair_lock _inputStateLock;' "$ROOT/apple/ios/SunPadGameViewController.mm"
grep -Fq 'useController:playerOne' "$ROOT/apple/ios/SunPadGameViewController.mm"
echo "SunPad controller rumble wiring checks passed"
