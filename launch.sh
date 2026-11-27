#!/usr/bin/env bash
# Launch the rooted "RootedPixel" Android 15 emulator (Google Play + Magisk),
# wait for it to boot, and confirm root is working.
#
# Usage:
#   ./launch.sh              start with a window (always a clean cold boot)
#   ./launch.sh --headless   run without a window
#   ./launch.sh --wipe       factory-reset user data first (removes apps AND the
#                            Magisk app; reinstall Magisk-v31.1.apk afterwards)
#   ./launch.sh --stop       shut the emulator down cleanly
#   ./launch.sh --status     show whether it is running and rooted
#   ./launch.sh --shell      open a root shell on the running device
# Flags can be combined, e.g. ./launch.sh --headless --wipe

set -euo pipefail

AVD_NAME="RootedPixel"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export JAVA_HOME="${JAVA_HOME:-/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home}"
EMULATOR="$ANDROID_HOME/emulator/emulator"
ADB="$ANDROID_HOME/platform-tools/adb"
LOG_FILE="$(cd "$(dirname "$0")" && pwd)/emulator.log"
BOOT_TIMEOUT=300   # seconds

c_green=$'\033[32m'; c_red=$'\033[31m'; c_yellow=$'\033[33m'; c_reset=$'\033[0m'
info() { echo "${c_green}==>${c_reset} $*"; }
warn() { echo "${c_yellow}!!${c_reset} $*"; }
die()  { echo "${c_red}xx${c_reset} $*" >&2; exit 1; }

# Matches both the emulator launcher and the qemu process it spawns.
is_running() { pgrep -f "(emulator|qemu-system)[^ ]* .*-avd $AVD_NAME" >/dev/null 2>&1; }

check_root() {
  local out
  out="$("$ADB" shell 'su -c id' 2>&1 | tr -d '\r' || true)"
  if [[ "$out" == *"uid=0(root)"* ]]; then
    info "Root OK: $out"
    return 0
  fi
  warn "Root check failed: ${out:-no output}"
  warn "Open the Magisk app > Superuser tab and make sure 'Shell' is granted."
  return 1
}

wait_for_boot() {
  info "Waiting for device..."
  local start=$SECONDS
  until [[ "$("$ADB" get-state 2>/dev/null)" == "device" ]] \
     && [[ "$("$ADB" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]]; do
    is_running || die "Emulator exited during boot (see $LOG_FILE)"
    (( SECONDS - start > BOOT_TIMEOUT )) && die "Boot timed out after ${BOOT_TIMEOUT}s (see $LOG_FILE). Try: ./launch.sh --stop && ./launch.sh --cold"
    sleep 2
  done
  info "Booted in $((SECONDS - start))s — Android $("$ADB" shell getprop ro.build.version.release | tr -d '\r')"
  sleep 5   # give magiskd a moment to come up
}

stop_emulator() {
  if ! is_running; then info "$AVD_NAME is not running."; return; fi
  info "Shutting down $AVD_NAME cleanly..."
  "$ADB" shell sync || true
  "$ADB" shell 'su -c "setprop sys.powerctl shutdown"' >/dev/null 2>&1 \
    || "$ADB" shell reboot -p >/dev/null 2>&1 || true
  for _ in $(seq 1 60); do is_running || { info "Stopped."; return; }; sleep 1; done
  warn "Still running after 60s; forcing it off."
  "$ADB" emu kill >/dev/null 2>&1 || true
}

# ---- sanity checks ----
[[ -x "$EMULATOR" ]] || die "Emulator not found at $EMULATOR"
[[ -x "$ADB" ]]      || die "adb not found at $ADB"
"$EMULATOR" -list-avds 2>/dev/null | grep -qx "$AVD_NAME" || die "AVD '$AVD_NAME' does not exist"

# ---- parse args ----
# Always cold boot and never save quick-boot snapshots: a snapshot saved while
# Android is powering off (or by the windowed GPU mode, then loaded headless)
# leaves adb stuck "offline". A cold boot only takes ~10-20s here anyway.
EMU_ARGS=(-no-metrics -no-snapshot)
ACTION="start"
for arg in "$@"; do
  case "$arg" in
    --cold)     ;;  # kept for compatibility; every boot is a cold boot now
    --wipe)     EMU_ARGS+=(-wipe-data) ;;
    --headless) EMU_ARGS+=(-no-window -no-audio -gpu swiftshader_indirect) ;;
    --stop)     ACTION="stop" ;;
    --status)   ACTION="status" ;;
    --shell)    ACTION="shell" ;;
    -h|--help)  sed -n '2,13p' "$0"; exit 0 ;;
    *)          die "Unknown option: $arg (try --help)" ;;
  esac
done

case "$ACTION" in
  stop)   stop_emulator; exit 0 ;;
  status)
    if is_running; then info "$AVD_NAME is running."; "$ADB" devices | sed 1d; check_root || true
    else info "$AVD_NAME is not running."; fi
    exit 0 ;;
  shell)
    is_running || die "$AVD_NAME is not running. Start it first with ./launch.sh"
    exec "$ADB" shell -t su ;;
esac

# ---- start ----
if is_running; then
  info "$AVD_NAME is already running."
else
  info "Starting $AVD_NAME ${EMU_ARGS[*]+${EMU_ARGS[*]}}"
  "$ADB" start-server >/dev/null 2>&1
  nohup "$EMULATOR" -avd "$AVD_NAME" ${EMU_ARGS[@]+"${EMU_ARGS[@]}"} >"$LOG_FILE" 2>&1 &
  disown
fi

wait_for_boot
check_root || true
info "Ready. Root shell: ./launch.sh --shell   |   Stop: ./launch.sh --stop"
