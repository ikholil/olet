#!/usr/bin/env bash
set -euo pipefail

# Live reload script for Olet (Android / Jetpack Compose)
# Usage:
#   ./live-reload.sh              # Auto-detects first AVD (or uses already running device/emulator)
#   ./live-reload.sh pixel_35     # Uses a specific AVD name
#
# Environment overrides:
#   AVD_NAME         AVD to launch if no device is running
#   POLL_INTERVAL    Watch interval in seconds (default: 1)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_ID="com.hikmahlab.olet"
MAIN_ACTIVITY="com.hikmahlab.olet/.MainActivity"
POLL_INTERVAL="${POLL_INTERVAL:-1}"
AVD_NAME="${1:-${AVD_NAME:-}}"
EMULATOR_LOG="/tmp/olet-emulator.log"

# Colors
if [[ -t 1 ]]; then
    GREEN=$'\033[0;32m'
    YELLOW=$'\033[1;33m'
    RED=$'\033[0;31m'
    CYAN=$'\033[0;36m'
    DIM=$'\033[2m'
    RESET=$'\033[0m'
else
    GREEN="" YELLOW="" RED="" CYAN="" DIM="" RESET=""
fi

log()   { printf "%s[%s]%s %s\n" "$CYAN" "$(date +%H:%M:%S)" "$RESET" "$*"; }
ok()    { printf "%s[%s]%s %s%s%s\n" "$CYAN" "$(date +%H:%M:%S)" "$RESET" "$GREEN" "$*" "$RESET"; }
warn()  { printf "%s[%s]%s %s%s%s\n" "$CYAN" "$(date +%H:%M:%S)" "$RESET" "$YELLOW" "$*" "$RESET"; }
err()   { printf "%s[%s]%s %s%s%s\n" "$CYAN" "$(date +%H:%M:%S)" "$RESET" "$RED" "$*" "$RESET" >&2; }

# Resolve Android SDK tools
SDK_DIR="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}"
ADB="$(command -v adb || echo "$SDK_DIR/platform-tools/adb")"
EMULATOR="$(command -v emulator || echo "$SDK_DIR/emulator/emulator")"

if [[ ! -x "$ADB" ]]; then
    err "adb not found. Set ANDROID_HOME or add Android platform-tools to PATH."
    exit 1
fi

if [[ ! -x "$EMULATOR" ]]; then
    err "emulator not found. Set ANDROID_HOME or add Android emulator to PATH."
    exit 1
fi

cleanup() {
    echo ""
    log "Stopping live reload watcher (emulator left running for fast restarts)."
    exit 0
}
trap cleanup INT TERM

get_online_device() {
    "$ADB" devices | awk 'NR>1 && $2=="device" { print $1; exit }'
}

ensure_emulator() {
    local device
    device="$(get_online_device)"

    if [[ -n "$device" ]]; then
        ok "Using running device: $device"
        DEVICE_SERIAL="$device"
        return 0
    fi

    if [[ -z "$AVD_NAME" ]]; then
        AVD_NAME="$("$EMULATOR" -list-avds | head -n 1 || true)"
    fi

    if [[ -z "$AVD_NAME" ]]; then
        err "No Android Virtual Devices (AVDs) found. Create one in Android Studio Device Manager first."
        exit 1
    fi

    log "Starting emulator: $AVD_NAME (logs: $EMULATOR_LOG)"
    nohup "$EMULATOR" -avd "$AVD_NAME" -no-boot-anim >"$EMULATOR_LOG" 2>&1 &
    local emu_pid=$!

    log "Waiting for emulator to come online..."
    local waited=0
    while true; do
        if ! kill -0 "$emu_pid" 2>/dev/null; then
            err "Emulator process exited unexpectedly. Check $EMULATOR_LOG"
            exit 1
        fi
        device="$(get_online_device)"
        if [[ -n "$device" ]]; then
            DEVICE_SERIAL="$device"
            break
        fi
        sleep 1
        waited=$((waited + 1))
        if (( waited >= 120 )); then
            err "Timed out waiting for emulator to connect. Check $EMULATOR_LOG"
            exit 1
        fi
    done

    log "Waiting for Android to finish booting on $DEVICE_SERIAL..."
    waited=0
    while [[ "$("$ADB" -s "$DEVICE_SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" != "1" ]]; do
        sleep 1
        waited=$((waited + 1))
        if (( waited >= 180 )); then
            err "Timed out waiting for Android boot completion."
            exit 1
        fi
    done

    # Wait briefly for package manager and unlock screen
    sleep 2
    "$ADB" -s "$DEVICE_SERIAL" shell wm dismiss-keyguard >/dev/null 2>&1 || true
    "$ADB" -s "$DEVICE_SERIAL" shell input keyevent 82 >/dev/null 2>&1 || true
    ok "Emulator ready: $DEVICE_SERIAL"
}

build_and_reload() {
    local start_ts end_ts elapsed
    start_ts=$(date +%s)

    # Verify device is still connected
    if ! "$ADB" -s "$DEVICE_SERIAL" get-state >/dev/null 2>&1; then
        warn "Device $DEVICE_SERIAL disconnected. Reconnecting..."
        ensure_emulator
    fi

    log "Building and installing debug APK..."
    if ANDROID_SERIAL="$DEVICE_SERIAL" "$ROOT_DIR/gradlew" -p "$ROOT_DIR" installDebug --daemon --console=plain; then
        "$ADB" -s "$DEVICE_SERIAL" shell am start -W -n "$MAIN_ACTIVITY" -a android.intent.action.MAIN -c android.intent.category.LAUNCHER >/dev/null 2>&1 || \
            "$ADB" -s "$DEVICE_SERIAL" shell am start -n "$MAIN_ACTIVITY" >/dev/null
        end_ts=$(date +%s)
        elapsed=$((end_ts - start_ts))
        ok "Live reload complete in ${elapsed}s — $APP_ID is updated on $DEVICE_SERIAL"
        return 0
    else
        err "Build failed. Fix the error and save a file to retry."
        return 1
    fi
}

watch_snapshot() {
    local paths=()
    [[ -d "$ROOT_DIR/app/src/main" ]] && paths+=("$ROOT_DIR/app/src/main")
    [[ -d "$ROOT_DIR/app/src/debug" ]] && paths+=("$ROOT_DIR/app/src/debug")
    [[ -f "$ROOT_DIR/app/build.gradle.kts" ]] && paths+=("$ROOT_DIR/app/build.gradle.kts")
    [[ -f "$ROOT_DIR/build.gradle.kts" ]] && paths+=("$ROOT_DIR/build.gradle.kts")
    [[ -f "$ROOT_DIR/settings.gradle.kts" ]] && paths+=("$ROOT_DIR/settings.gradle.kts")
    [[ -f "$ROOT_DIR/gradle/libs.versions.toml" ]] && paths+=("$ROOT_DIR/gradle/libs.versions.toml")

    find "${paths[@]}" -type f \
        ! -name '*.swp' \
        ! -name '*.swo' \
        ! -name '*~' \
        ! -name '.DS_Store' \
        -printf '%p %T@\n' 2>/dev/null | sort
}

snapshot_hash() {
    printf "%s" "$1" | sha256sum | awk '{print $1}'
}

main() {
    cd "$ROOT_DIR"
    "$ADB" start-server >/dev/null 2>&1 || true

    ensure_emulator
    build_and_reload || true

    local prev_snap prev_hash curr_snap curr_hash changed_files
    prev_snap="$(watch_snapshot)"
    prev_hash="$(snapshot_hash "$prev_snap")"

    echo ""
    log "Watching for changes in app/src/main & Gradle files..."
    printf "%sPress [r] to force reload, [q] or Ctrl+C to quit.%s\n" "$DIM" "$RESET"

    while true; do
        # Non-blocking key check also acts as the poll sleep
        local key=""
        if [[ -t 0 ]]; then
            read -r -t "$POLL_INTERVAL" -n 1 key || true
        else
            sleep "$POLL_INTERVAL"
        fi

        if [[ "$key" == "q" || "$key" == "Q" ]]; then
            cleanup
        elif [[ "$key" == "r" || "$key" == "R" ]]; then
            echo ""
            log "Manual reload triggered..."
            build_and_reload || true
            prev_snap="$(watch_snapshot)"
            prev_hash="$(snapshot_hash "$prev_snap")"
            continue
        fi

        curr_snap="$(watch_snapshot)"
        curr_hash="$(snapshot_hash "$curr_snap")"

        if [[ "$curr_hash" != "$prev_hash" ]]; then
            # Small debounce window for multi-file IDE saves
            sleep 0.4
            curr_snap="$(watch_snapshot)"
            curr_hash="$(snapshot_hash "$curr_snap")"

            changed_files="$(comm -13 <(printf "%s\n" "$prev_snap") <(printf "%s\n" "$curr_snap") | awk '{print $1}' | sed "s|$ROOT_DIR/||g" | head -n 5)"
            echo ""
            log "Changes detected:"
            if [[ -n "$changed_files" ]]; then
                while IFS= read -r f; do
                    printf "  %s• %s%s\n" "$DIM" "$f" "$RESET"
                done <<< "$changed_files"
            fi

            build_and_reload || true

            # Refresh snapshot after build completes
            prev_snap="$(watch_snapshot)"
            prev_hash="$(snapshot_hash "$prev_snap")"
        fi
    done
}

main "$@"
