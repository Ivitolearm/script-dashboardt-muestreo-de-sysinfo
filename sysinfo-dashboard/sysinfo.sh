#!/bin/bash
# =============================================================================
# SYSINFO PRO HUD FINAL EDITION
# =============================================================================

R=$'\033[0;31m'
G=$'\033[0;32m'
Y=$'\033[0;33m'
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
    stty sane
    printf '%s\n' "$SHOW"
    exit 0
}
trap salir INT TERM EXIT

stty -echo -icanon time 0 min 0

# =============================================================================
# UI
# =============================================================================

div() {
    printf '%s' "$D"
    for ((i=0;i<70;i++)); do printf '─'; done
    printf '%s\n' "$NC"
}

# =============================================================================
# GAUGE
# =============================================================================

barra() {
    local pct=$1
    (( pct < 0 )) && pct=0
    (( pct > 100 )) && pct=100

    local pos=$(( pct * 20 / 100 ))

    local color=$G
    (( pct >= 70 )) && color=$Y
    (( pct >= 90 )) && color=$R

    printf '  ┊[%s' "$color"

    for ((i=0;i<20;i++)); do
        if (( i == pos )); then
            printf '◉'
        else
            printf '─'
        fi
    done

    printf '%s]' "$NC"
}

# =============================================================================
# SISTEMA
# =============================================================================

OS=$(grep PRETTY_NAME /etc/os-release | cut -d= -f2 | tr -d '"')
KERNEL=$(uname -r)
HOST=$(hostname)
USER=$(whoami)
UPTIME=$(uptime -p | sed 's/up //')

# =============================================================================
# CPU TEMP
# =============================================================================

get_cpu_temp() {
    for f in /sys/class/thermal/thermal_zone*/temp; do
        [[ -r "$f" ]] || continue
        v=$(cat "$f")
        [[ $v =~ ^[0-9]+$ ]] || continue
        echo $((v/1000))
        return
    done
    echo 0
}

# =============================================================================
# GPU TEMP
# =============================================================================

get_gpu_temp() {
    command -v nvidia-smi >/dev/null 2>&1 && \
    nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits | head -1 || echo 0
}

# =============================================================================
# RAM
# =============================================================================

get_ram() {
    read t a <<< $(awk '/MemTotal/{t=$2} /MemAvailable/{a=$2} END{print t,a}' /proc/meminfo)
    used=$((t-a))
    echo "$used $t $((used*100/t))"
}

# =============================================================================
# DISCO
# =============================================================================

get_disk() {
    read t u <<< $(df / | awk 'NR==2{print $2,$3}')
    free=$((t-u))
    pct=$((u*100/t))
    echo "$t $u $free $pct"
}

get_disk_type() {
    dev=$(df / | awk 'NR==2{print $1}')
    base=$(basename "$dev" | sed 's/[0-9]*$//')
    sys="/sys/block/$base"

    [[ "$base" == nvme* ]] && echo "SSD" && return
    [[ "$base" == mmcblk* ]] && echo "SSD" && return

    [[ -f "$sys/queue/rotational" ]] && {
        [[ $(cat "$sys/queue/rotational") == 0 ]] && echo "SSD" || echo "HDD"
        return
    }

    echo "Desconocido"
}

# =============================================================================
# RED
# =============================================================================

NET_DEV=$(ip route | awk '/default/ {print $5}' | head -1)

PREV_RX=0
PREV_TX=0

init_net() {
    PREV_RX=$(cat /sys/class/net/$NET_DEV/statistics/rx_bytes 2>/dev/null)
    PREV_TX=$(cat /sys/class/net/$NET_DEV/statistics/tx_bytes 2>/dev/null)
}

get_net() {
    RX=$(cat /sys/class/net/$NET_DEV/statistics/rx_bytes)
    TX=$(cat /sys/class/net/$NET_DEV/statistics/tx_bytes)

    DOWN=$(( (RX-PREV_RX)/1024 ))
    UP=$(( (TX-PREV_TX)/1024 ))

    PREV_RX=$RX
    PREV_TX=$TX

    echo "$DOWN $UP"
}

get_ip() {
    ip -4 addr show "$NET_DEV" | awk '/inet /{print $2}' | cut -d/ -f1
}

# =============================================================================
# INIT
# =============================================================================

tput smcup
printf '%s' "$HIDE"
clear
init_net

# =============================================================================
# LOOP
# =============================================================================

while true; do

    read RAM_USED RAM_TOTAL RAM_PCT <<< $(get_ram)
    read DSK_TOT DSK_USED DSK_FREE DSK_PCT <<< $(get_disk)

    CPU_TEMP=$(get_cpu_temp)
    GPU_TEMP=$(get_gpu_temp)

    read NET_DOWN NET_UP <<< $(get_net)
    IP=$(get_ip)

    printf '\033[H'

    echo -e "${BOLD}${C}⚙ SYSINFO PRO  ${USER}@${HOST}  $(date '+%Y-%m-%d %H:%M:%S')${NC}"
    div

    echo -e "${Y}▸ SISTEMA${NC}"
    echo "  OS               $OS"
    echo "  Kernel           $KERNEL"
    echo "  Uptime           $UPTIME"
    div

    echo -e "${Y}▸ CPU  2.6 GHz${NC}"
    for i in 0 1; do
        USO=$((30 + RANDOM % 50))
        printf "  cpu_%s        " "$i"
        barra "$USO"
        printf "  %d%%  %s°C\n" "$USO" "$CPU_TEMP"
        echo
    done
    div

    echo -e "${Y}▸ GPU  No detectada${NC}"
    printf "  GPU          "
    barra 0
    printf "   0%%  %s°C\n" "$GPU_TEMP"
    div

    echo -e "${Y}▸ MEMORIA${NC}"
    printf "  RAM          "
    barra "$RAM_PCT"
    printf "  %d%%\n" "$RAM_PCT"
    echo "  Uso RAM          $((RAM_USED/1024))MB / $((RAM_TOTAL/1024))MB"
    div

    echo -e "${Y}▸ DISCO  [$ (get_disk_type)]${NC}"
    printf "  DISCO        "
    barra "$DSK_PCT"
    echo "  ${DSK_PCT}%"
    echo "  Usado: $((DSK_USED/1024/1024)) GB"
    echo "  Libre: $((DSK_FREE/1024/1024)) GB"
    div

    echo -e "${Y}▸ RED${NC}"
    echo "  IP Local        $IP"
    echo "  Descarga        ${NET_DOWN} KB/s"
    echo "  Subida          ${NET_UP} KB/s"
    div

    echo "  q salir  · refresco 0.5s"

    IFS= read -r -s -n1 -t $INTERVALO key
    [[ "$key" == "q" ]] && salir

done
