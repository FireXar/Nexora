# ==========================================================
#  Dashboard: datos del servidor en la pantalla principal
# ==========================================================

# Barra de 10 bloques con color según el uso:  bar <porcentaje>
bar() {
    local p=$1 n i col out=""
    (( p > 100 )) && p=100
    n=$(( p / 10 ))
    if   (( p < 60 )); then col=$G
    elif (( p < 85 )); then col=$Y
    else col=$R; fi
    for (( i = 0; i < 10; i++ )); do
        if (( i < n )); then out+="█"; else out+="░"; fi
    done
    echo -e "${col}${out}${W} ${p}%"
}

row() { printf " ${DIM}%-9s${W} %b\\n" "$1" "$2"; }

# Zona horaria y ubicación aproximada a partir de la configuración local de Linux.
# No consulta Internet ni cambia la zona horaria del servidor.
server_timezone() {
    local tz=""
    if command -v timedatectl >/dev/null 2>&1; then
        tz=$(timedatectl show -p Timezone --value 2>/dev/null)
    fi
    if [[ -z "$tz" && -r /etc/timezone ]]; then
        IFS= read -r tz < /etc/timezone
    fi
    if [[ -z "$tz" ]]; then
        tz=$(readlink -f /etc/localtime 2>/dev/null | sed 's#^.*/zoneinfo/##')
    fi
    printf '%s' "${tz:-UTC}"
}

server_timezone_label() {
    local tz="$1" city
    city=${tz##*/}
    city=${city//_/ }
    case "$tz" in
        America/Argentina/*) printf 'Argentina · %s' "$city" ;;
        America/Bogota) printf 'Colombia · Bogotá' ;;
        America/Lima) printf 'Perú · Lima' ;;
        America/Guayaquil) printf 'Ecuador · Guayaquil' ;;
        America/Sao_Paulo|America/Fortaleza|America/Recife|America/Bahia|America/Belem|America/Araguaina|America/Maceio) printf 'Brasil · %s' "$city" ;;
        America/Manaus|America/Boa_Vista|America/Porto_Velho|America/Rio_Branco|America/Cuiaba|America/Campo_Grande) printf 'Brasil · %s' "$city" ;;
        America/Santiago) printf 'Chile · Santiago' ;;
        America/Punta_Arenas) printf 'Chile · Punta Arenas' ;;
        America/Montevideo) printf 'Uruguay · Montevideo' ;;
        America/Asuncion) printf 'Paraguay · Asunción' ;;
        America/Caracas) printf 'Venezuela · Caracas' ;;
        America/Mexico_City|America/Cancun|America/Merida|America/Monterrey|America/Chihuahua|America/Hermosillo|America/Tijuana) printf 'México · %s' "$city" ;;
        Europe/Madrid|Atlantic/Canary) printf 'España · %s' "$city" ;;
        Europe/London) printf 'Reino Unido · Londres' ;;
        Europe/Paris) printf 'Francia · París' ;;
        Asia/Tokyo) printf 'Japón · Tokio' ;;
        Asia/Shanghai) printf 'China · Shanghái' ;;
        Australia/Sydney|Australia/Melbourne|Australia/Perth|Australia/Brisbane) printf 'Australia · %s' "$city" ;;
        *) printf '%s' "${tz//_/ }" ;;
    esac
}

unit_exists() {
    # "<app>-ws" es el servicio de SOCKS PYTHON: existe si hay al menos un puerto instalado
    if [[ "$1" == "${APP_ID}-ws" ]] && declare -F sp_any_exists >/dev/null; then sp_any_exists; return; fi
    systemctl list-unit-files "$1.service" 2>/dev/null | grep -q "^$1.service"
}
ssh_unit()    { if unit_exists ssh; then echo ssh; else echo sshd; fi; }

# Punto de estado de un servicio:  verde = activo · rojo = detenido · gris = no instalado
svc_dot() {
    if ! unit_exists "$1"; then
        echo -ne "${DIM}– $2${W}  "
    elif svc_on "$1"; then
        echo -ne "${G}● $2${W}  "
    else
        echo -ne "${R}● $2${W}  "
    fi
}

# BadVPN crea sockets UDP adicionales por cliente. Mostrar únicamente
# los puertos definidos por las unidades systemd de Nexora.
dash_badvpn_units() {
    local f
    shopt -s nullglob
    for f in /etc/systemd/system/"${APP_ID}"-badvpn-*.service \
             /etc/systemd/system/badvpn.*.service; do
        basename "$f" .service
    done
    shopt -u nullglob
    [[ -f "/etc/systemd/system/${APP_ID}-badvpn.service" ]] && echo "${APP_ID}-badvpn"
    [[ -f /etc/systemd/system/badvpn.service ]] && echo badvpn
}

dash_badvpn_port_from_unit() {
    local unit="$1" file="/etc/systemd/system/${1}.service" port=""
    port=$(sed -nE 's/.*--listen-addr[= ]+[^:[:space:]]+:([0-9]{1,5}).*/\1/p' "$file" 2>/dev/null | head -n1)
    if [[ -z "$port" ]]; then
        case "$unit" in
            "${APP_ID}"-badvpn-*) port="${unit#${APP_ID}-badvpn-}" ;;
            badvpn.*) port="${unit#badvpn.}" ;;
        esac
    fi
    [[ "$port" =~ ^[0-9]{1,5}$ ]] && (( port >= 1 && port <= 65535 )) && printf '%s' "$port"
}

dash_badvpn_status() {
    local unit port state found=0
    while IFS= read -r unit; do
        [[ -n "$unit" ]] || continue
        found=1
        port=$(dash_badvpn_port_from_unit "$unit")
        state="DETENIDO"
        if systemctl is-active --quiet "$unit" 2>/dev/null; then
            if [[ -n "$port" ]] && ss -H -lun 2>/dev/null | awk -v p="127.0.0.1:""$port" '$5 == p {ok=1} END{exit !ok}'; then
                state="ACTIVO"
            else
                state="SIN ESCUCHA"
            fi
        fi
        if [[ "$state" == "ACTIVO" ]]; then
            printf ' %b● BADVPN-UDPGW%b %b%s/UDP%b\n' "$G" "$W" "$C" "$port" "$W"
        else
            printf ' %b● BADVPN-UDPGW%b %b%s%b\n' "$R" "$W" "$R" "${port:-?} · $state" "$W"
        fi
    done < <(dash_badvpn_units | sort -u)
    (( found )) || printf ' %b– BADVPN-UDPGW  NO INSTALADO%b\n' "$DIM" "$W"
}

# Cantidad de usuarios de la base con al menos una conexión activa
online_count() {
    [[ -s "$USERS_DB" ]] || { echo 0; return; }
    ps -eo user:32=,args= 2>/dev/null | awk '/sshd:|dropbear/ {print $1}' | sort -u \
        | grep -Fxf <(cut -d'|' -f1 "$USERS_DB") 2>/dev/null | wc -l
}

draw_dashboard() {
    local os mem_txt mem_pct dsk_txt dsk_pct load cores up
    local total expired soon online alerts

    os=$(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-Linux}")
    mem_txt=$(free -h | awk '/Mem:/{print $3 " / " $2}' | sed 's/i//g')
    mem_pct=$(free -m | awk '/Mem:/{ if ($2 > 0) printf "%d", $3 * 100 / $2; else print 0 }')
    dsk_txt=$(df -h / | awk 'NR==2{print $3 " / " $2}')
    dsk_pct=$(df / | awk 'NR==2{gsub("%", "", $5); print $5}')
    load=$(cut -d' ' -f1 /proc/loadavg)
    cores=$(nproc)
    up=$(uptime -p 2>/dev/null | sed 's/^up //; s/,//g; s/ weeks\?/w/; s/ days\?/d/; s/ hours\?/h/; s/ minutes\?/m/')

    row "IP/DOM"  "${G}$(get_ip)${W}"
    local panel_domain; panel_domain=$(domain_get 2>/dev/null)
    [[ -n "$panel_domain" ]] && row "DOM" "${C}${panel_domain}${W}"

    # Fecha y hora local del VPS: sigue la zona horaria configurada en Linux.
    local tz tz_label local_date local_time
    tz=$(server_timezone)
    tz_label=$(server_timezone_label "$tz")
    local_date=$(date '+%d/%m/%Y')
    local_time=$(date '+%H:%M:%S')
    row "Fecha" "$local_date"
    row "Hora"  "${G}${local_time}${W} ${DIM}·${W} ${tz_label} ${DIM}(${tz})${W}"

    row "SO"     "$os"
    row "RAM"    "$mem_txt $(bar "${mem_pct:-0}")"
    row "Disco"  "$dsk_txt $(bar "${dsk_pct:-0}")"
    row "CPU"    "carga ${load} ${DIM}·${W} ${cores} CPU"
    row "Uptime" "${up:-n/d}"

    thin

    read -r total expired soon < <(awk -F'|' \
        -v h="$(date +%F)" -v s="$(date -d '+3 days' +%F)" \
        'NF { t++; if ($2 < h) x++; else if ($2 <= s) p++ } END { print t+0, x+0, p+0 }' "$USERS_DB")
    online=$(online_count)

    row "Usuarios" "${G}${total}${W} total ${DIM}·${W} ${G}${online}${W} online"
    alerts=""
    (( expired > 0 )) && alerts+="${R}vencidos: ${expired}${W}  "
    (( soon > 0 ))    && alerts+="${Y}por vencer: ${soon}${W}"
    [[ -n "$alerts" ]] && row "Alertas" "$alerts"

    if declare -F xray_installed >/dev/null && xray_installed; then
        local xn; xn=$(grep -c . "$XRAY_DB" 2>/dev/null); xn=${xn:-0}
        row "Xray" "${G}${xn}${W} clientes"
    fi

    thin
    dash_badvpn_status
    echo -n " "
    svc_dot "$(ssh_unit)" "SSH"
    svc_dot dropbear "Dropbear"
    svc_dot stunnel4 "SSL"
    svc_dot "${APP_ID}-ws" "WS"
    svc_dot "${APP_ID}-xray" "Xray"
    echo
    line
}
