# ==========================================================
#  Dashboard: datos del servidor en la pantalla principal
# ==========================================================

bar() {
    local p=$1 n i col out=""
    (( p > 100 )) && p=100
    (( p < 0 )) && p=0
    n=$(( p / 10 ))
    if   (( p < 60 )); then col=$G
    elif (( p < 85 )); then col=$Y
    else col=$R; fi
    for (( i = 0; i < 10; i++ )); do
        if (( i < n )); then out+="█"; else out+="░"; fi
    done
    echo -e "${col}${out}${W} ${p}%"
}

row() { printf " ${DIM}%-9s${W} %b\n" "$1" "$2"; }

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
    if [[ "$1" == "${APP_ID}-ws" ]] && declare -F sp_any_exists >/dev/null; then sp_any_exists; return; fi
    systemctl list-unit-files "$1.service" 2>/dev/null | grep -q "^$1.service"
}
ssh_unit() { if unit_exists ssh; then echo ssh; else echo sshd; fi; }

svc_dot() {
    if ! unit_exists "$1"; then
        echo -ne "${DIM}– $2${W}  "
    elif svc_on "$1"; then
        echo -ne "${G}● $2${W}  "
    else
        echo -ne "${R}● $2${W}  "
    fi
}

# ----------------------------------------------------------
# Protocolos activos/instalados con consulta única de puertos
# ----------------------------------------------------------
DASH_SOCKETS=""

dash_refresh_sockets() {
    DASH_SOCKETS=$(ss -H -lntup 2>/dev/null | awk '
        {
            addr = $5
            sub(/^.*:/, "", addr)
            if (addr ~ /^[0-9]+$/) print $1 ":" addr
        }' | sort -u)
}

dash_is_listening() {
    local port="$1" proto="$2"
    [[ "$port" =~ ^[0-9]{1,5}$ ]] || return 1
    (( port >= 1 && port <= 65535 )) || return 1
    grep -Fxq "${proto}:${port}" <<< "$DASH_SOCKETS"
}

dash_format_protocol() {
    local label="$1" installed="$2" ports="$3" proto="$4"
    local p shown="" listening=0 plain_txt rendered state=0

    # Omitir protocolos no instalados para mantener el panel limpio
    [[ "$installed" == 1 ]] || return

    for p in $ports; do
        [[ "$p" =~ ^[0-9]{1,5}$ ]] || continue
        shown+="${shown:+,}$p"
        dash_is_listening "$p" "$proto" && (( listening++ ))
    done

    if [[ -z "$shown" ]]; then
        shown=$( (( listening > 0 )) && echo "PUERTO ?" || echo "SIN ESCUCHA" )
    fi

    if (( listening > 0 )); then
        state=1
        plain_txt="● $label $shown"
        rendered="${G}● ${label}${W} ${C}${shown}${W}"
    else
        state=2
        plain_txt="● $label $shown"
        rendered="${R}● ${label}${W} ${R}${shown}${W}"
    fi

    printf '%s|%s|%s\n' "$state" "${#plain_txt}" "$rendered"
}

dash_unit_file() { [[ -f "/etc/systemd/system/$1.service" || -f "/lib/systemd/system/$1.service" || -f "/usr/lib/systemd/system/$1.service" ]]; }

dash_ports_from_unit() {
    local unit="$1" file=""
    for file in "/etc/systemd/system/$unit.service" "/lib/systemd/system/$unit.service" "/usr/lib/systemd/system/$unit.service"; do [[ -f "$file" ]] && break; done
    [[ -f "$file" ]] || return
    sed -nE 's/.*--listen(-addr)?[= ]+([^[:space:]]*):([0-9]{1,5}).*/\3/p' "$file" | sort -nu
}

dash_json_ports() {
    local file="$1"
    [[ -r "$file" ]] || return
    python3 - "$file" <<'PYJSON' 2>/dev/null
import json,sys,re
try:
 d=json.load(open(sys.argv[1]))
 def walk(x):
  if isinstance(x,dict):
   for k,v in x.items():
    if k in ('port','listen'):
     if isinstance(v,int): print(v)
     elif isinstance(v,str):
      m=re.search(r'(?:^|:)([0-9]{1,5})$',v)
      if m: print(m.group(1))
    walk(v)
  elif isinstance(x,list):
   for v in x: walk(v)
 walk(d)
except Exception: pass
PYJSON
}

dash_ssh_ports() { sshd -T 2>/dev/null | awk '$1=="port"{print $2}' | sort -nu; }
dash_dropbear_ports() { sed -nE 's/^[[:space:]]*DROPBEAR_PORT=([0-9]+).*/\1/p' /etc/default/dropbear 2>/dev/null | sort -nu; }
dash_ssl_ports() { grep -hE '^[[:space:]]*accept[[:space:]]*=' /etc/stunnel/*.conf 2>/dev/null | sed -E 's/.*=[[:space:]]*([^:[:space:]]*:)?([0-9]{1,5}).*/\2/' | sort -nu; }
dash_ws_ports() { declare -F sp_instances >/dev/null && sp_instances | awk -F'|' '$3 ~ /^[0-9]+$/ {print $3}' | sort -nu; }
dash_xray_ports() { declare -F xray_installed >/dev/null && xray_installed && dash_json_ports "$XRAY_CFG" | sort -nu; }
dash_badvpn_ports() { declare -F badvpn_ports >/dev/null && badvpn_ports | sort -nu; }
dash_hcr_ports() { [[ -f "$HCR_UNIT" && -x "$HCR_BIN" ]] && hcr_val port '' | grep -E '^[0-9]{1,5}$'; }
dash_bhttp_ports() {
    local f="$BH_UNIT"; [[ -r "$f" ]] || return
    grep -E '^ExecStart=' "$f" | grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}:[0-9]{1,5}|:[0-9]{1,5}' | sed -E 's/.*:([0-9]{1,5})$/\1/' | sort -nu
}
dash_slowdns_ports() { [[ -f "/etc/systemd/system/${APP_ID}-slowdns.service" ]] && printf '%s\n' "${SD_PORT:-}" | grep -E '^[0-9]{1,5}$'; }
dash_squid_ports() { grep -hE '^[[:space:]]*http_port[[:space:]]+' /etc/squid/squid.conf 2>/dev/null | awk '{for(i=2;i<=NF;i++){if($i~/^[0-9]+$/)print $i; else if($i~/:[0-9]+$/){sub(/^.*:/,"",$i);print $i}}}' | sort -nu; }
dash_checkuser_ports() { declare -F checkuser_port >/dev/null && checkuser_port | grep -E '^[0-9]{1,5}$'; }
dash_udp_custom_ports() { dash_json_ports "${UDP_CUSTOM_DIR:-/etc/nexora/udp-custom}/config.json" | sort -nu; }
dash_hysteria_ports() { declare -F hysteria_port >/dev/null && hysteria_port | grep -E '^[0-9]{1,5}$'; }
dash_zivpn_ports() { declare -F zivpn_port >/dev/null && zivpn_port | grep -E '^[0-9]{1,5}$'; }

dash_render_protocols() {
    local max_w w line_out="" line_len=0 sep_len=3 entry rest item_len item_html
    w=$(ui_width)
    max_w=$(( w - 2 ))
    (( max_w < 24 )) && max_w=24

    dash_refresh_sockets

    local -a raw_entries=() active_entries=() down_entries=() ordered=()
    raw_entries+=("$(dash_format_protocol SSH "$(command -v sshd >/dev/null 2>&1 && echo 1)" "$(dash_ssh_ports)" tcp)")
    raw_entries+=("$(dash_format_protocol DROPBEAR "$(dash_unit_file dropbear && echo 1)" "$(dash_dropbear_ports)" tcp)")
    raw_entries+=("$(dash_format_protocol SSL "$(dash_unit_file stunnel4 && echo 1)" "$(dash_ssl_ports)" tcp)")
    raw_entries+=("$(dash_format_protocol WS "$(declare -F sp_any_exists >/dev/null && sp_any_exists && echo 1)" "$(dash_ws_ports)" tcp)")
    raw_entries+=("$(dash_format_protocol XRAY "$(declare -F xray_installed >/dev/null && xray_installed && echo 1)" "$(dash_xray_ports)" tcp)")
    raw_entries+=("$(dash_format_protocol BADVPN "$(declare -F badvpn_units >/dev/null && [[ -n "$(badvpn_units)" ]] && echo 1)" "$(dash_badvpn_ports)" tcp)")
    raw_entries+=("$(dash_format_protocol HCR "$(declare -F hcr_installed >/dev/null && hcr_installed && echo 1)" "$(dash_hcr_ports)" tcp)")
    raw_entries+=("$(dash_format_protocol BHTTP "$(declare -F bh_installed >/dev/null && bh_installed && [[ -f "$BH_UNIT" ]] && echo 1)" "$(dash_bhttp_ports)" tcp)")
    raw_entries+=("$(dash_format_protocol SLOWDNS "$(declare -F sd_exists >/dev/null && sd_exists && echo 1)" "$(dash_slowdns_ports)" udp)")
    raw_entries+=("$(dash_format_protocol SQUID "$(dash_unit_file squid && echo 1)" "$(dash_squid_ports)" tcp)")
    raw_entries+=("$(dash_format_protocol UDP-CUSTOM "$(dash_unit_file "${APP_ID}-udp-custom" && echo 1)" "$(dash_udp_custom_ports)" udp)")
    raw_entries+=("$(dash_format_protocol HYSTERIA "$(dash_unit_file "${APP_ID}-udp-hysteria" && echo 1)" "$(dash_hysteria_ports)" udp)")
    raw_entries+=("$(dash_format_protocol ZIVPN "$(dash_unit_file "${APP_ID}-udp-zivpn" && echo 1)" "$(dash_zivpn_ports)" udp)")
    raw_entries+=("$(dash_format_protocol CHECKUSER "$(dash_unit_file "${APP_ID}-checkuser" && echo 1)" "$(dash_checkuser_ports)" tcp)")

    # Mostrar primero los activos en verde y luego los caídos en rojo
    for entry in "${raw_entries[@]}"; do
        [[ -z "$entry" ]] && continue
        if [[ "${entry%%|*}" == "1" ]]; then
            active_entries+=("${entry#*|}")
        else
            down_entries+=("${entry#*|}")
        fi
    done
    ordered=("${active_entries[@]}" "${down_entries[@]}")

    if (( ${#ordered[@]} == 0 )); then
        printf " ${DIM}Sin protocolos activos${W}\n"
        return
    fi

    for rest in "${ordered[@]}"; do
        item_len="${rest%%|*}"
        item_html="${rest#*|}"
        if (( item_len > max_w )); then
            item_html="${item_html:0:$max_w}"
            item_len="$max_w"
        fi

        if [[ -z "$line_out" ]]; then
            line_out="$item_html"
            line_len="$item_len"
        elif (( line_len + sep_len + item_len <= max_w )); then
            line_out+=" ${DIM}·${W} ${item_html}"
            line_len=$(( line_len + sep_len + item_len ))
        else
            printf " %b\n" "$line_out"
            line_out="$item_html"
            line_len="$item_len"
        fi
    done

    [[ -n "$line_out" ]] && printf " %b\n" "$line_out"
}

online_count() {
    [[ -s "$USERS_DB" ]] || { echo 0; return; }
    ps -eo user:32=,args= 2>/dev/null | awk '/sshd:|dropbear/ {print $1}' | sort -u \
        | grep -Fxf <(cut -d'|' -f1 "$USERS_DB") 2>/dev/null | wc -l
}

draw_dashboard() {
    local os mem_txt mem_pct dsk_txt dsk_pct load cores up
    local total expired soon online alerts w max_tz_len panel_domain tz tz_label local_date local_time

    w=$(ui_width)
    os=$(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-Linux}")
    mem_txt=$(free -h | awk '/Mem:/{print $3 " / " $2}' | sed 's/i//g')
    mem_pct=$(free -m | awk '/Mem:/{if ($2>0) printf "%d",$3*100/$2; else print 0}')
    dsk_txt=$(df -h / | awk 'NR==2{print $3 " / " $2}')
    dsk_pct=$(df / | awk 'NR==2{gsub("%","",$5); print $5}')
    load=$(cut -d' ' -f1 /proc/loadavg)
    cores=$(nproc)
    up=$(uptime -p 2>/dev/null | sed 's/^up //; s/,//g; s/ weeks\?/w/; s/ days\?/d/; s/ hours\?/h/; s/ minutes\?/m/')

    printf ' %bINFORMACIÓN DEL VPS%b\n' "$W$B" "$RESET"
    panel_domain=$(domain_get 2>/dev/null)
    row 'IP / DOM' "${G}$(get_ip)${RESET}"
    [[ -n "$panel_domain" ]] && row 'DOMINIO' "${C}${panel_domain}${RESET}"

    tz=$(server_timezone); tz_label=$(server_timezone_label "$tz")
    local_date=$(date '+%d/%m/%Y'); local_time=$(date '+%H:%M:%S')
    max_tz_len=$((w-22)); ((max_tz_len<8)) && max_tz_len=8
    if (( ${#tz_label} > max_tz_len )); then tz_label="${tz_label:0:$((max_tz_len-1))}…"; fi
    row 'FECHA' "$local_date"
    row 'HORA' "${G}${local_time}${RESET} ${DIM}·${RESET} ${DIM}${tz_label}${RESET}"
    row 'SISTEMA' "$os"

    printf ' %bRECURSOS%b\n' "$W$B" "$RESET"
    row 'RAM' "$mem_txt $(bar "${mem_pct:-0}")"
    row 'DISCO' "$dsk_txt $(bar "${dsk_pct:-0}")"
    row 'CPU' "carga ${load} ${DIM}·${RESET} ${cores} core(s)"
    row 'UPTIME' "${up:-n/d}"

    thin
    read -r total expired soon < <(awk -F'|' -v h="$(date +%F)" -v s="$(date -d '+3 days' +%F)" \
        'NF {t++; if ($2<h) x++; else if ($2<=s) p++} END {print t+0,x+0,p+0}' "$USERS_DB")
    online=$(online_count)
    printf ' %bUSUARIOS%b  %b%s%b total  %b·%b  %b%s%b online\n' \
        "$W$B" "$RESET" "$G" "$total" "$RESET" "$DIM" "$RESET" "$G" "$online" "$RESET"

    alerts=''
    (( expired>0 )) && alerts+="${R}${expired} vencidos${RESET}  "
    (( soon>0 )) && alerts+="${Y}${soon} por vencer${RESET}"
    [[ -n "$alerts" ]] && row 'ALERTAS' "$alerts"

    if declare -F xray_installed >/dev/null && xray_installed; then
        local xn; xn=$(grep -c . "$XRAY_DB" 2>/dev/null); xn=${xn:-0}
        row 'XRAY' "${G}${xn}${RESET} clientes"
    fi

    printf ' %bESTADO DE SERVICIOS%b\n' "$W$B" "$RESET"
    dash_render_protocols
    line
}
