#!/bin/bash
# =============================================================================
#  sysinfo.sh — Dashboard tiempo real | Termux/Android + Linux
#  Mejorado con GPU + SSD/HDD + refresco 0.5s
# =============================================================================

R=$'\033[0;31m'
G=$'\033[0;32m'
Y=$'\033[0;33m'
M=$'\033[0;35m'
C=$'\033[0;36m'
W=$'\033[1;37m'
D=$'\033[2;37m'
NC=$'\033[0m'
BOLD=$'\033[1m'
HIDE=$'\033[?25l'
SHOW=$'\033[?25h'

INTERVALO=0.5

salir() {
    tput rmcup 2>/dev/null
    printf '%s\n' "$SHOW"
    stty echo 2>/dev/null
    echo "Dashboard cerrado."
    exit 0
}
trap salir INT TERM EXIT

COLS=$(tput cols 2>/dev/null || echo 60)
BAR_W=$(( COLS - 38 ))
(( BAR_W < 10 )) && BAR_W=10
(( BAR_W > 30 )) && BAR_W=30

declare -a CPU_CORES_PREV
declare -a CPU_CORES_CURR

OS=$(grep '^PRETTY_NAME' /etc/os-release 2>/dev/null | cut -d= -f2 | tr -d '"')
[[ -z "$OS" ]] && OS="$(uname -o 2>/dev/null || uname -s)"

KERNEL=$(uname -r)
HOST=$(hostname 2>/dev/null || echo "localhost")
USER_NAME=$(whoami 2>/dev/null || echo "${USER:-?}")

CPU_MODEL=$(grep 'model name' /proc/cpuinfo 2>/dev/null | head -1 | cut -d: -f2 | sed 's/^ *//')
[[ -z "$CPU_MODEL" ]] && CPU_MODEL="$(uname -m)"

CPU_STAT_OK=false
[[ -r /proc/stat ]] && CPU_STAT_OK=true

if [ "$CPU_STAT_OK" = true ]; then
    mapfile -t CPU_CORES_PREV < <(grep '^cpu[0-9]' /proc/stat)
fi

barra() {
    local pct=$1 ancho=$2
    (( pct < 0 )) && pct=0
    (( pct > 100 )) && pct=100

    local relleno=$(( pct * ancho / 100 ))
    local vacio=$(( ancho - relleno ))

    local color
    if (( pct >= 90 )); then
        color=$R
    elif (( pct >= 70 )); then
        color=$Y
    else
        color=$G
    fi

    printf '%s ' "$D"
    printf '%s%s' "$NC" "$color"

    local i
    for (( i=0; i<relleno; i++ )); do printf '┃'; done

    printf '%s' "$D"

    for (( i=0; i<vacio; i++ )); do printf ' '; done

    printf '%s│%s' "$D" "$NC"
}

div() {
    printf '%s' "$D"
    local i
    for (( i=0; i<COLS && i<70; i++ )); do printf '─'; done
    printf '%s\n' "$NC"
}

campo() {
    printf '  %s%-16s%s %s\n' "$C" "$1" "$NC" "$2"
}

fila_barra() {
    local label="$1"
    local pct="$2"

    printf '  %s%-12s%s ┊' "$C" "$label" "$NC"
    barra "$pct" "$BAR_W"
    printf ' %s%3d%%%s\n' "$W" "$pct" "$NC"
}

calc_cpu() {
    local uso=$(awk -v prev="$1" -v curr="$2" 'BEGIN {
        split(prev, p)
        split(curr, c)
        for(i=1; i<=7; i++) { dt += (c[i]-p[i]) }
        di = (c[4]+c[5]) - (p[4]+p[5])
        if (dt <= 0) printf "0"
        else printf "%d", 100*(dt-di)/dt
    }')
    echo "$uso"
}

get_temp() {
    for f in /sys/class/thermal/thermal_zone*/temp; do
        [[ -r "$f" ]] || continue

        local v
        v=$(cat "$f" 2>/dev/null)

        [[ "$v" =~ ^[0-9]+$ ]] || continue

        local g=$(( v/1000 ))

        if (( g>=80 )); then
            printf '%s%d°C%s' "$R" "$g" "$NC"
        elif (( g>=60 )); then
            printf '%s%d°C%s' "$Y" "$g" "$NC"
        else
            printf '%s%d°C%s' "$G" "$g" "$NC"
        fi
        return
    done

    printf 'N/A'
}

get_uptime() {
    local s
    s=$(awk '{print int($1)}' /proc/uptime)

    local d=$(( s/86400 ))
    local h=$(( (s%86400)/3600 ))
    local m=$(( (s%3600)/60 ))

    local r=""
    (( d>0 )) && r="${d}d "
    (( h>0 )) && r+="${h}h "
    r+="${m}m"

    echo "$r"
}

get_disco() {
    local info
    info=$(df -k / 2>/dev/null | awk 'NR==2{print $2,$3}')

    local tot_k uso_k

    tot_k=$(echo "$info" | awk '{print $1}')
    uso_k=$(echo "$info" | awk '{print $2}')

    local tot_mb uso_mb pct

    tot_mb=$(awk "BEGIN{printf \"%d\", $tot_k/1024}")
    uso_mb=$(awk "BEGIN{printf \"%d\", $uso_k/1024}")
    pct=$(awk "BEGIN{printf \"%d\", $uso_k*100/$tot_k}")

    echo "$tot_mb $uso_mb $pct"
}

get_disk_type() {

    ROOT_DEV=$(df / | tail -1 | awk '{print $1}')
    BASE_DEV=$(basename "$ROOT_DEV" | sed 's/[0-9]*$//')

    if [[ -f "/sys/block/$BASE_DEV/queue/rotational" ]]; then
        ROT=$(cat /sys/block/$BASE_DEV/queue/rotational)

        if [[ "$ROT" == "0" ]]; then
            echo "SSD"
        else
            echo "HDD"
        fi
    else
        echo "N/A"
    fi
}

get_gpu() {

    if command -v nvidia-smi >/dev/null 2>&1; then

        GPU_INFO=$(nvidia-smi \
        --query-gpu=utilization.gpu,memory.used,memory.total,name \
        --format=csv,noheader,nounits 2>/dev/null | head -1)

        GPU_USO=$(echo "$GPU_INFO" | cut -d',' -f1 | tr -d ' ')
        GPU_MEM_USA=$(echo "$GPU_INFO" | cut -d',' -f2 | tr -d ' ')
        GPU_MEM_TOT=$(echo "$GPU_INFO" | cut -d',' -f3 | tr -d ' ')
        GPU_NAME=$(echo "$GPU_INFO" | cut -d',' -f4-)

        echo "$GPU_USO|$GPU_MEM_USA|$GPU_MEM_TOT|$GPU_NAME"
        return
    fi

    if [[ -f /sys/class/drm/card0/device/gpu_busy_percent ]]; then
        GPU_USO=$(cat /sys/class/drm/card0/device/gpu_busy_percent)
        echo "$GPU_USO|0|0|Integrated GPU"
        return
    fi

    echo "0|0|0|No detectada"
}

tput smcup 2>/dev/null
printf '%s' "$HIDE"
stty -echo 2>/dev/null
clear

while true; do

    COLS=$(tput cols 2>/dev/null || echo 60)

    BAR_W=$(( COLS - 38 ))
    (( BAR_W < 10 )) && BAR_W=10
    (( BAR_W > 30 )) && BAR_W=30

    mapfile -t CPU_CORES_CURR < <(grep '^cpu[0-9]' /proc/stat)

    CPU_FREQ_STR=$(awk '{sum+=$1} END {if (NR>0) printf "%.1f GHz", sum/NR/1000000; else printf "N/A"}' \
    /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq 2>/dev/null)

    UPTIME=$(get_uptime)

    RAM_TOT=$(awk '/MemTotal/{print $2}' /proc/meminfo)
    RAM_LIB=$(awk '/MemAvailable/{print $2}' /proc/meminfo)

    RAM_USA=$(( RAM_TOT - RAM_LIB ))
    RAM_PCT=$(( RAM_USA * 100 / RAM_TOT ))

    RAM_USA_MB=$(( RAM_USA / 1024 ))
    RAM_TOT_MB=$(( RAM_TOT / 1024 ))

    read -r DSK_TOT DSK_USA DSK_PCT <<< "$(get_disco)"

    DISK_TYPE=$(get_disk_type)

    read -r GPU_PCT GPU_MEM_USA GPU_MEM_TOT GPU_NAME <<< \
    $(get_gpu | tr "|" " ")

    NOW=$(date '+%Y-%m-%d %H:%M:%S')

    printf '\033[H'

    printf '%s ⚙ SYSINFO PRO%s  %s%s@%s%s  %s%s%s\n' \
    "$BOLD$M" "$NC" "$W" "$USER_NAME" "$C$HOST" "$NC" "$D" "$NOW" "$NC"

    div

    printf '%s▸ SISTEMA%s\n' "$BOLD$Y" "$NC"

    campo "OS" "$OS"
    campo "Kernel" "$KERNEL"
    campo "Uptime" "$UPTIME"

    div

    printf '%s▸ CPU%s  %s%s%s\n' \
    "$BOLD$Y" "$NC" "$G" "$CPU_FREQ_STR" "$NC"

    for i in "${!CPU_CORES_CURR[@]}"; do

        curr_data=$(echo "${CPU_CORES_CURR[$i]}" | cut -d' ' -f2-)
        prev_data=$(echo "${CPU_CORES_PREV[$i]}" | cut -d' ' -f2-)

        CORE_USO=$(calc_cpu "$prev_data" "$curr_data")

        fila_barra "cpu_$i" "$CORE_USO"

        CPU_CORES_PREV[$i]="${CPU_CORES_CURR[$i]}"
    done

    div

    printf '%s▸ GPU%s  %s%s%s\n' \
    "$BOLD$Y" "$NC" "$W" "$GPU_NAME" "$NC"

    fila_barra "GPU" "${GPU_PCT:-0}"

    if [[ "$GPU_MEM_TOT" != "0" ]]; then

        GPU_MEM_PCT=$(( GPU_MEM_USA * 100 / GPU_MEM_TOT ))

        fila_barra "VRAM" "$GPU_MEM_PCT"
    fi

    div

    printf '%s▸ MEMORIA%s\n' "$BOLD$Y" "$NC"

    fila_barra "RAM" "$RAM_PCT"

    campo "Uso RAM" "${RAM_USA_MB}MB / ${RAM_TOT_MB}MB"

    div

    printf '%s▸ DISCO%s  [%s]\n' "$BOLD$Y" "$NC" "$DISK_TYPE"

    fila_barra "DISCO" "$DSK_PCT"

    DISK_GB=$(awk "BEGIN {printf \"%.1f\", $DSK_TOT/1024}")

    campo "Capacidad" "${DISK_GB} GB"

    div

    printf '  %sq%s salir  %s·%s refresco %s0.5s%s\n' \
    "$W" "$NC" "$D" "$NC" "$W" "$NC"

    printf '\033[J'

    IFS= read -r -s -n1 -t "$INTERVALO" key 2>/dev/null

    [[ "$key" == "q" || "$key" == "Q" ]] && salir

done
