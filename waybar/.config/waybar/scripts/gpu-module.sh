#!/bin/bash

shopt -s nullglob
GPU=""
MAX_VRAM=0
for device in /sys/class/drm/card*/device; do
    if [[ -r "$device/vendor" && "$(<"$device/vendor")" == "0x1002" && -r "$device/mem_info_vram_total" ]]; then
        VRAM_TOTAL=$(<"$device/mem_info_vram_total")
        if (( VRAM_TOTAL > MAX_VRAM )); then
            GPU="$device"
            MAX_VRAM=$VRAM_TOTAL
        fi
    fi
done

if [[ -z "$GPU" ]]; then
    echo '{"text": ""}'
    exit 0
fi

read_value() {
    local file="$1"
    if [[ -r "$file" ]]; then
        cat "$file"
    else
        printf 'N/A'
    fi
}

USAGE=$(read_value "$GPU/gpu_busy_percent")
VRAM_USED=$(read_value "$GPU/mem_info_vram_used")
VRAM_TOTAL=$(read_value "$GPU/mem_info_vram_total")
VRAM=$(awk -v used="$VRAM_USED" -v total="$VRAM_TOTAL" 'BEGIN {
    if (used == "N/A" || total == "N/A") print "N/A"
    else printf "%.1f/%.1f", used/1073741824, total/1073741824
}')

TEMP="N/A"
POWER="N/A"
CLOCK="N/A"
for hwmon in "$GPU"/hwmon/hwmon*; do
    for file in "$hwmon"/temp*_label; do
        if [[ "$(<"$file")" == "edge" || "$(<"$file")" == "junction" ]]; then
            value="${file%_label}_input"
            if [[ -r "$value" ]]; then
                TEMP=$(awk '{printf "%.0f", $1/1000}' "$value")
                break
            fi
        fi
    done
    for file in "$hwmon"/temp*_input; do
        if [[ "$TEMP" == "N/A" ]]; then
            TEMP=$(awk '{printf "%.0f", $1/1000}' "$file")
        fi
    done
    for file in "$hwmon"/power*_average; do
        if [[ -r "$file" ]]; then
            POWER=$(awk '{printf "%.1f", $1/1000000}' "$file")
            break
        fi
    done
done

for file in "$GPU"/pp_dpm_sclk; do
    if [[ -r "$file" ]]; then
        CLOCK=$(awk '/\*/ {gsub(/[[:space:]]/, "", $2); print $2; exit}' "$file")
        [[ -n "$CLOCK" ]] || CLOCK="N/A"
    fi
done

NAME=$(basename "$(dirname "$GPU")")
if command -v lspci >/dev/null 2>&1; then
    PCI_ADDRESS=$(basename "$(readlink -f "$GPU")")
    DESCRIPTION=$(lspci -s "$PCI_ADDRESS" 2>/dev/null | sed -E 's/^[^:]*: //; s/ \(rev [^)]+\)$//')
    MODEL=$(sed -nE 's/.*\[(Radeon RX [0-9]+)\/[^]]* XT[^]]*\].*/\1 XT/p' <<< "$DESCRIPTION")
    if [[ -z "$MODEL" ]]; then
        MODEL=$(sed -nE 's/.*\[(Radeon RX [^]]+)\].*/\1/p' <<< "$DESCRIPTION")
    fi
    if [[ -n "$MODEL" ]]; then
        NAME="$MODEL"
    elif [[ -n "$DESCRIPTION" ]]; then
        NAME="$DESCRIPTION"
    fi
fi
TOOLTIP=$(printf "%s\n\nUsage: %s%%\nTemperature: %s°C\nVRAM: %sGB\nPower: %sW\nClock: %s" "$NAME" "$USAGE" "$TEMP" "$VRAM" "$POWER" "$CLOCK")

jq -n -c \
    --arg text "${USAGE}% ${TEMP}°C ${VRAM}GB" \
    --arg tooltip "$TOOLTIP" \
    '{text: $text, tooltip: $tooltip}'
