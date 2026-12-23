#!/system/bin/sh
#
# Copyright (C) 2021-2022 Matt Yang
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

BASEDIR="$(dirname $(readlink -f "$0"))"
. "$BASEDIR/pathinfo.sh"

CONF_FILE="$USER_PATH/perapp_powermode.txt"
MODE_FILE="$USER_PATH/cur_powermode.txt"
LOG_PATH="$USER_PATH/perapp_watcher.log"
PID_FILE="$FLAG_PATH/perapp_watcher.pid"

MAX_LOG_BYTES=65536
SCREEN_ON_INTERVAL="1.5"
SCREEN_OFF_INTERVAL="5"

NL='
'

mkdir -p "$FLAG_PATH" "$USER_PATH"

# Single-instance PID guard
if [ -f "$PID_FILE" ]; then
    old_pid="$(cat "$PID_FILE" 2>/dev/null)"
    case "$old_pid" in
    ''|*[!0-9]*) ;;
    *)
        if [ -r "/proc/$old_pid/cmdline" ]; then
            if tr '\0' ' ' <"/proc/$old_pid/cmdline" 2>/dev/null | grep -q "perapp_watcher.sh"; then
                exit 0
            fi
        fi
        ;;
    esac
fi

echo "$$" >"$PID_FILE"
trap 'rm -f "$PID_FILE"; exit 0' EXIT INT TERM

log_msg() {
    if [ -f "$LOG_PATH" ]; then
        log_size="$(wc -c <"$LOG_PATH" 2>/dev/null || echo 0)"
        if [ "$log_size" -ge "$MAX_LOG_BYTES" ] 2>/dev/null; then
            tail -n 100 "$LOG_PATH" >"$LOG_PATH.tmp" 2>/dev/null && mv -f "$LOG_PATH.tmp" "$LOG_PATH"
        fi
    fi
    printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" >>"$LOG_PATH"
}

get_conf_sig() {
    if [ ! -f "$CONF_FILE" ]; then
        echo "missing"
        return
    fi
    stat -c '%Y:%s' "$CONF_FILE" 2>/dev/null || ls -l "$CONF_FILE" 2>/dev/null
}

OFFSCREEN_MODE="powersave"
DEFAULT_MODE="balance"
RULES=""
CONF_SIG=""

load_rules() {
    local sig="$1"
    OFFSCREEN_MODE="powersave"
    DEFAULT_MODE="balance"
    RULES=""
    CONF_SIG="$sig"

    if [ ! -f "$CONF_FILE" ]; then
        log_msg "config missing ($CONF_FILE), using defaults (- $OFFSCREEN_MODE, * $DEFAULT_MODE)"
        return
    fi

    local line key val
    while IFS= read -r line || [ -n "$line" ]; do
        # Strip CR for CRLF tolerance
        line="$(printf '%s' "$line" | tr -d '\r')"
        # Strip comments
        line="${line%%#*}"
        # Trim leading whitespace
        while [ -n "$line" ]; do
            case "$line" in
            ' '*|'	'*) line="${line#?}" ;;
            *) break ;;
            esac
        done
        # Ignore empty lines
        [ -z "$line" ] && continue

        # Split first two whitespace-delimited fields
        set -f
        set -- $line
        set +f
        key="$1"
        val="$2"
        [ -z "$key" ] || [ -z "$val" ] && continue

        case "$key" in
        '-') OFFSCREEN_MODE="$val" ;;
        '*') DEFAULT_MODE="$val" ;;
        *) RULES="${RULES}${key}=${val}${NL}" ;;
        esac
    done <"$CONF_FILE"

    if [ -n "$RULES" ]; then
        RULES="${NL}${RULES}"
    fi
    log_msg "rules loaded (- $OFFSCREEN_MODE, * $DEFAULT_MODE)"
}

lookup_mode() {
    local pkg="$1"
    if [ -z "$pkg" ] || [ -z "$RULES" ]; then
        printf '%s' "$DEFAULT_MODE"
        return
    fi
    case "$RULES" in
    *"${NL}${pkg}="*)
        local rest="${RULES#*"${NL}${pkg}="}"
        printf '%s' "${rest%%${NL}*}"
        ;;
    *)
        printf '%s' "$DEFAULT_MODE"
        ;;
    esac
}

is_screen_off() {
    local pwr
    pwr="$(/system/bin/dumpsys power 2>/dev/null)" || return 1
    case "$pwr" in
    *"Display Power: state=OFF"*|*"mWakefulness=Asleep"*|*"mWakefulness=Dozing"*)
        return 0
        ;;
    esac
    return 1
}

get_top_pkg() {
    local out pkg
    # Primary: dumpsys activity activities (topResumedActivity / mResumedActivity)
    out="$(/system/bin/dumpsys activity activities 2>/dev/null | grep -E 'topResumedActivity|mResumedActivity' | head -n 4)"
    if [ -n "$out" ]; then
        pkg="$(printf '%s\n' "$out" | sed -n 's/.*[[:space:]]\([A-Za-z0-9._-][A-Za-z0-9._-]*\)\/.*/\1/p' | head -n 1)"
        if [ -n "$pkg" ] && [ "$pkg" != "null" ]; then
            printf '%s' "$pkg"
            return 0
        fi
    fi

    # Fallback: dumpsys window displays (mCurrentFocus / mFocusedApp)
    out="$(/system/bin/dumpsys window displays 2>/dev/null | grep -E 'mCurrentFocus|mFocusedApp' | head -n 4)"
    if [ -n "$out" ]; then
        pkg="$(printf '%s\n' "$out" | sed -n 's/.*[[:space:]]\([A-Za-z0-9._-][A-Za-z0-9._-]*\)\/.*/\1/p' | head -n 1)"
        if [ -n "$pkg" ] && [ "$pkg" != "null" ]; then
            printf '%s' "$pkg"
            return 0
        fi
    fi

    return 1
}

last_state=""
last_written_mode=""
paused_logged=0
log_msg "watcher started (pid=$$)"

while true; do
    cur_mode="$(tr -d '\r\n ' <"$MODE_FILE" 2>/dev/null)"

    if [ "$cur_mode" = "auto" ]; then
        if [ "$paused_logged" -eq 1 ]; then
            log_msg "auto mode enabled, resuming per-app switching"
            paused_logged=0
        fi
        last_written_mode=""
    elif [ -z "$last_written_mode" ] || [ "$cur_mode" != "$last_written_mode" ]; then
        if [ "$paused_logged" -eq 0 ]; then
            log_msg "manual mode (${cur_mode:-<empty>}), pausing per-app switching"
            paused_logged=1
        fi
        last_written_mode=""
        sleep "$SCREEN_ON_INTERVAL" 2>/dev/null || sleep 2
        continue
    fi

    cur_sig="$(get_conf_sig)"
    if [ "$cur_sig" != "$CONF_SIG" ]; then
        load_rules "$cur_sig"
    fi

    if is_screen_off; then
        target_mode="$OFFSCREEN_MODE"
        state_label="screen_off"
        sleep_time="$SCREEN_OFF_INTERVAL"
    else
        top_pkg="$(get_top_pkg)"
        sleep_time="$SCREEN_ON_INTERVAL"
        if [ -n "$top_pkg" ]; then
            target_mode="$(lookup_mode "$top_pkg")"
            state_label="$top_pkg"
        else
            sleep "$sleep_time" 2>/dev/null || sleep 2
            continue
        fi
    fi

    if [ "$target_mode" != "$cur_mode" ]; then
        echo "$target_mode" >"$MODE_FILE"
        last_written_mode="$target_mode"
        log_msg "$state_label: ${cur_mode:-<empty>} -> $target_mode"
    elif [ "$state_label" != "$last_state" ]; then
        last_state="$state_label"
    fi

    sleep "$sleep_time" 2>/dev/null || sleep 2
done
