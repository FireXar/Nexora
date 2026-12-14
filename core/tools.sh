# ==========================================================
# Herramientas extra: espacio para funciones auxiliares futuras
# ==========================================================

tools_domain() {
    local o current
    while true; do
        header "CONFIGURAR DOMINIO"
        current=$(domain_get)
        if [[ -n "$current" ]]; then
            echo -e " Dominio actual: ${G}${current}${W}"
        else
            warn "No hay un dominio configurado."
        fi
        echo
        echo -e " ${G}1)${W} Agregar / cambiar dominio"
        echo -e " ${G}2)${W} Comprobar dominio"
        echo -e " ${G}3)${W} Eliminar dominio"
        echo -e " ${G}0)${W} Volver"; line
        read -r -p " Opción: " o
        case "$o" in
            1) domain_configure_prompt; pause;;
            2)
                if [[ -n "$current" ]]; then
                    domain_check "$current" && ok "El dominio apunta a este VPS." || warn "La comprobación no fue satisfactoria."
                else
                    warn "Primero configura un dominio."
                fi
                pause;;
            3)
                if [[ -n "$current" ]]; then
                    read -r -p "¿Eliminar $current? Escribe SI para confirmar: " confirm
                    if [[ "$confirm" == "SI" ]]; then domain_remove; ok "Dominio eliminado."; else warn "Cancelado."; fi
                else
                    warn "No hay dominio para eliminar."
                fi
                pause;;
            0) return;;
            *) warn "Opción inválida"; sleep 1;;
        esac
    done
}


# ==========================================================
# Fecha y hora del sistema (zona horaria, NTP y ajuste manual)
# ==========================================================

timezone_current() {
    local tz=""
    if command -v timedatectl >/dev/null 2>&1; then
        tz=$(timedatectl show -p Timezone --value 2>/dev/null)
    fi
    if [[ -z "$tz" && -r /etc/timezone ]]; then IFS= read -r tz < /etc/timezone; fi
    if [[ -z "$tz" ]]; then tz=$(readlink -f /etc/localtime 2>/dev/null | sed 's#^.*/zoneinfo/##'); fi
    printf '%s' "${tz:-UTC}"
}

time_ntp_state() {
    local state=""
    if command -v timedatectl >/dev/null 2>&1; then
        state=$(timedatectl show -p NTP --value 2>/dev/null)
    fi
    case "${state,,}" in yes|true|1) printf 'ACTIVADA';; no|false|0) printf 'DESACTIVADA';; *) printf 'NO DISPONIBLE';; esac
}

time_show_status() {
    header "CONFIGURACIÓN DE FECHA Y HORA"
    echo -e " Fecha actual : ${G}$(date '+%d/%m/%Y')${W}"
    echo -e " Hora actual  : ${G}$(date '+%H:%M:%S')${W}"
    echo -e " Zona horaria : ${C}$(timezone_current)${W}"
    echo -e " Sincronización NTP: ${Y}$(time_ntp_state)${W}"
    if command -v timedatectl >/dev/null 2>&1; then
        timedatectl status 2>/dev/null | sed 's/^/ /'
    else
        warn "timedatectl no está disponible en este sistema."
    fi
}

time_set_timezone() {
    local o tz custom
    while true; do
        header "SELECCIONAR ZONA HORARIA"
        echo " Zona actual: $(timezone_current)"
        echo
        echo -e " ${G}1)${W} Argentina - Buenos Aires"
        echo -e " ${G}2)${W} Brasil - São Paulo"
        echo -e " ${G}3)${W} Brasil - Manaus"
        echo -e " ${G}4)${W} Colombia - Bogotá"
        echo -e " ${G}5)${W} Chile - Santiago"
        echo -e " ${G}6)${W} México - Ciudad de México"
        echo -e " ${G}7)${W} Uruguay - Montevideo"
        echo -e " ${G}8)${W} UTC"
        echo -e " ${G}9)${W} Introducir zona horaria manualmente"
        echo -e " ${G}0)${W} Volver"; line
        read -r -p " Opción: " o
        case "$o" in
            1) tz="America/Argentina/Buenos_Aires";;
            2) tz="America/Sao_Paulo";;
            3) tz="America/Manaus";;
            4) tz="America/Bogota";;
            5) tz="America/Santiago";;
            6) tz="America/Mexico_City";;
            7) tz="America/Montevideo";;
            8) tz="Etc/UTC";;
            9)
                echo " Ejemplo: America/Argentina/Cordoba o Europe/Madrid"
                read -r -p " Zona horaria: " custom
                tz="$custom";;
            0) return;;
            *) warn "Opción inválida"; sleep 1; continue;;
        esac
        [[ -n "$tz" ]] || continue
        if [[ ! -e "/usr/share/zoneinfo/$tz" || "$tz" == *".."* ]]; then
            err "Zona horaria no válida o no instalada: $tz"; pause; continue
        fi
        if timedatectl set-timezone "$tz"; then
            ok "Zona horaria configurada: $tz"
            echo " La fecha y hora del panel se actualizarán automáticamente."
        else
            err "No se pudo cambiar la zona horaria. Comprueba que systemd/timedatectl esté disponible."
        fi
        pause
        return
    done
}

time_toggle_ntp() {
    local state
    state=$(time_ntp_state)
    header "SINCRONIZACIÓN AUTOMÁTICA (NTP)"
    echo " Estado actual: $state"
    echo
    echo "NTP permite que Linux mantenga el reloj sincronizado automáticamente."
    echo
    echo -e " ${G}1)${W} Activar sincronización automática"
    echo -e " ${G}2)${W} Desactivar sincronización automática"
    echo -e " ${G}0)${W} Volver"; line
    read -r -p " Opción: " o
    case "$o" in
        1|2)
            if ! command -v timedatectl >/dev/null 2>&1; then
                err "timedatectl no está disponible."; pause; return
            fi
            if [[ "$o" == 1 ]]; then
                timedatectl set-ntp true && ok "Sincronización NTP activada." || err "No se pudo activar NTP."
            else
                warn "Al desactivar NTP, el reloj dejará de corregirse automáticamente."
                read -r -p "¿Continuar? Escribe SI: " confirm
                [[ "$confirm" == "SI" ]] || { warn "Cancelado."; pause; return; }
                timedatectl set-ntp false && ok "Sincronización NTP desactivada." || err "No se pudo desactivar NTP."
            fi
            ;;
        0) return;;
        *) warn "Opción inválida";;
    esac
    pause
}

time_set_manual() {
    local value
    header "CONFIGURAR FECHA Y HORA MANUALMENTE"
    warn "Este ajuste cambia el reloj del servidor y puede afectar registros, vencimientos y conexiones."
    if [[ "$(time_ntp_state)" == "ACTIVADA" ]]; then
        warn "NTP está activado. Desactívalo primero para evitar que vuelva a corregir el reloj."
        pause
        return
    fi
    echo " Formato requerido: AAAA-MM-DD HH:MM:SS"
    echo " Ejemplo: 2026-11-19 15:30:00"
    read -r -p " Nueva fecha y hora (ENTER para cancelar): " value
    [[ -n "$value" ]] || { warn "Cancelado."; return; }
    if [[ ! "$value" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}:[0-9]{2}:[0-9]{2}$ ]] || ! date -d "$value" >/dev/null 2>&1 || [[ "$(date -d "$value" '+%F %T' 2>/dev/null)" != "$value" ]]; then
        err "Formato o fecha inválida."; pause; return
    fi
    echo " Se establecerá: $value"
    read -r -p "¿Confirmas el cambio? Escribe SI: " confirm
    [[ "$confirm" == "SI" ]] || { warn "Cancelado."; pause; return; }
    if timedatectl set-time "$value"; then
        ok "Fecha y hora actualizadas."
    else
        err "No se pudo cambiar el reloj. Comprueba permisos y el servicio de hora del sistema."
    fi
    pause
}

tools_time() {
    local o
    while true; do
        time_show_status
        echo
        echo -e " ${G}1)${W} Seleccionar país / zona horaria"
        echo -e " ${G}2)${W} Activar / desactivar sincronización automática (NTP)"
        echo -e " ${G}3)${W} Configurar fecha y hora manualmente"
        echo -e " ${G}4)${W} Consultar configuración actual"
        echo -e " ${G}0)${W} Volver"; line
        read -r -p " Opción: " o
        case "$o" in
            1) time_set_timezone;;
            2) time_toggle_ntp;;
            3) time_set_manual;;
            4) time_show_status; pause;;
            0) return;;
            *) warn "Opción inválida"; sleep 1;;
        esac
    done
}


# ==========================================================
# CERTIFICADOS SSL PUBLICOS (Let's Encrypt / Certbot)
# ==========================================================
ssl_certbot_install() {
    if ! command -v certbot >/dev/null 2>&1; then
        warn "Se instalará Certbot desde los repositorios de Ubuntu/Debian."
        apt-get update -y && apt-get install -y certbot || { err "No se pudo instalar Certbot."; return 1; }
    fi
    command -v certbot >/dev/null 2>&1
}

ssl_certificates() {
    header "CERTIFICADOS SSL INSTALADOS"
    if ! command -v certbot >/dev/null 2>&1; then
        warn "Certbot todavía no está instalado."; return
    fi
    certbot certificates 2>&1 || true
}

ssl_issue() {
    local domain email port
    header "SOLICITAR CERTIFICADO LET'S ENCRYPT"
    domain=$(domain_get)
    read -r -p " Dominio (ENTER para usar ${domain:-ninguno}): " entered
    domain=${entered:-$domain}
    domain=$(domain_normalize "$domain")
    domain_valid "$domain" || { err "Dominio inválido. Configura primero un dominio válido."; return 1; }
    read -r -p " Correo para avisos de renovación: " email
    [[ "$email" == *@*.* ]] || { err "Debes indicar un correo válido."; return 1; }
    echo
    warn "Let's Encrypt necesita que el dominio resuelva a este VPS y que el puerto TCP 80 sea accesible desde Internet."
    warn "El modo independiente de Certbot necesita ocupar temporalmente el puerto 80. No detendremos servicios automáticamente."
    if ! domain_check "$domain"; then err "El DNS A del dominio no coincide con la IP pública del VPS."; return 1; fi
    if port_busy 80; then
        err "El puerto 80 está ocupado. Para no interrumpir WebSocket/SSH, no se solicitará el certificado." 
        echo " Detén o reconfigura manualmente el servicio que usa el puerto 80 y vuelve a intentarlo."; return 1
    fi
    read -r -p " ¿Continuar con la validación HTTP-01? Escribe SI: " confirm
    [[ "$confirm" == SI ]] || { warn "Cancelado."; return 0; }
    ssl_certbot_install || return 1
    certbot certonly --standalone --preferred-challenges http -d "$domain" --email "$email" --agree-tos --no-eff-email
    if [[ $? -eq 0 ]]; then
        ok "Certificado emitido: /etc/letsencrypt/live/$domain/"
        systemctl enable --now certbot.timer >/dev/null 2>&1 || true
        ok "Se habilitó el temporizador de renovación automática (si está disponible)."
    else
        err "Certbot no pudo emitir el certificado. Revisa DNS, firewall y acceso al puerto 80."
        return 1
    fi
}

ssl_renew() {
    header "RENOVACIÓN DE CERTIFICADOS"
    command -v certbot >/dev/null 2>&1 || { err "Certbot no está instalado."; return; }
    echo "Se ejecutará una prueba de renovación sin modificar certificados válidos."
    certbot renew --dry-run
}

ssl_delete() {
    local name
    header "ELIMINAR CERTIFICADO"
    command -v certbot >/dev/null 2>&1 || { err "Certbot no está instalado."; return; }
    certbot certificates
    echo
    read -r -p " Nombre exacto del certificado (ENTER cancela): " name
    [[ -n "$name" ]] || return 0
    warn "Se eliminará el certificado '$name' y sus configuraciones de Certbot."
    read -r -p " Escribe SI para confirmar: " confirm
    [[ "$confirm" == SI ]] || { warn "Cancelado."; return 0; }
    certbot delete --cert-name "$name"
}

tools_ssl() {
    local o
    while true; do
        header "ADMINISTRADOR DE CERTIFICADOS SSL"
        if command -v certbot >/dev/null 2>&1; then
            echo -e " Estado: ${G}Certbot instalado${W}"
        else
            echo -e " Estado: ${Y}Certbot no instalado${W}"
        fi
        echo
        item 1 "Solicitar certificado Let's Encrypt" "requiere DNS correcto y puerto 80 libre"
        item 2 "Ver certificados instalados"
        item 3 "Probar renovación automática"
        item 4 "Eliminar certificado"
        item 0 "Volver"; line
        read -r -p " Opción: " o
        case "$o" in
            1) ssl_issue; pause;;
            2) ssl_certificates; pause;;
            3) ssl_renew; pause;;
            4) ssl_delete; pause;;
            0) return;;
            *) warn "Opción inválida"; sleep 1;;
        esac
    done
}

# ==========================================================
# BANNER SSH / DROPBEAR
# ==========================================================
tools_banner_status() {
    local ssh_banner db_banner
    ssh_banner=$(sshd -T 2>/dev/null | awk '$1=="banner" {print $2; exit}')
    db_banner=$(sed -n 's/^DROPBEAR_BANNER=//p' /etc/default/dropbear 2>/dev/null | tail -n1 | tr -d '"')
    echo " Banner SSH: ${ssh_banner:-ninguno}"
    echo " Banner Dropbear: ${db_banner:-ninguno}"
}

tools_banner_apply_ssh() {
    local textfile="$APP_DIR/banner.txt" tmp backup
    [[ -s "$textfile" ]] || { err "Primero crea el mensaje."; return 1; }
    tools_banner_enforce_sig "$textfile" || return 1
    backup="/etc/ssh/sshd_config.nexora-bak-$(date +%Y%m%d%H%M%S)"
    cp -a /etc/ssh/sshd_config "$backup"
    tmp=$(mktemp)
    awk '!/^[[:space:]]*#?[[:space:]]*Banner[[:space:]]+/' /etc/ssh/sshd_config > "$tmp"
    # Mantiene Banner fuera de bloques Match.
    awk 'BEGIN{done=0} /^[[:space:]]*Match[[:space:]]/ && !done {print "Banner " ENVIRON["NEXORA_BANNER_FILE"]; done=1} {print} END{if(!done) print "Banner " ENVIRON["NEXORA_BANNER_FILE"]}' "$tmp" > "${tmp}.new"
    cat "${tmp}.new" > /etc/ssh/sshd_config
    rm -f "$tmp" "${tmp}.new"
    if sshd -t 2>/dev/null; then
        restart_ssh && ok "Banner SSH aplicado."
    else
        cp -a "$backup" /etc/ssh/sshd_config
        err "Configuración SSH inválida; se restauró la copia de seguridad."; return 1
    fi
}

tools_banner_html_escape() {
    local value="$1"
    value=${value//&/\&amp;}
    value=${value//</\&lt;}
    value=${value//>/\&gt;}
    value=${value//\"/\&quot;}
    printf '%s' "$value"
}

tools_banner_html_editor() {
    local textfile="$APP_DIR/banner.txt" tmp preview line color align bold html_color align_css escaped
    local -a colors=(
        "Celeste:#00CED1" "Blanco:#FFFFFF" "Amarillo:#FFD700"
        "Verde:#32CD32" "Rojo:#FF5555" "Azul:#4488FF"
        "Rosa:#FF69B4" "Naranja:#FFA500" "Violeta:#BA55D3"
    )
    mkdir -p "$APP_DIR" || return 1
    tmp=$(mktemp "${APP_DIR}/.banner.XXXXXX") || return 1
    preview=$(mktemp) || { rm -f "$tmp"; return 1; }

    header "EDITOR HTML DE BANNER"
    echo "Escribe cada línea del banner. Configura color, alineación y negrita."
    echo "Deja una línea vacía para terminar o escribe CANCELAR para salir."
    echo

    while true; do
        read -r -p " Texto: " line
        if [[ "${line^^}" == "CANCELAR" ]]; then
            rm -f "$tmp" "$preview"
            warn "Edición cancelada; el banner anterior no fue modificado."
            return 1
        fi
        [[ -n "$line" ]] || break

        echo
        echo " Colores disponibles:"
        local i
        for i in "${!colors[@]}"; do
            printf '  %d) %s\n' "$((i+1))" "${colors[$i]%%:*}"
        done
        read -r -p " Color [1-9, por defecto 1]: " color
        [[ "$color" =~ ^[1-9]$ ]] || color=1
        html_color="${colors[$((color-1))]#*:}"

        echo " Alineación: 1) Izquierda  2) Centro  3) Derecha"
        read -r -p " Alineación [1-3, por defecto 2]: " align
        case "$align" in
            1) align_css="left";;
            3) align_css="right";;
            *) align_css="center";;
        esac

        read -r -p " ¿Negrita? [S/n]: " bold
        escaped=$(tools_banner_html_escape "$line")
        if [[ "${bold,,}" == "n" ]]; then
            printf '<p style="text-align:%s; color:%s;">%s</p>\n' "$align_css" "$html_color" "$escaped" >> "$tmp"
        else
            printf '<p style="text-align:%s; color:%s;"><strong>%s</strong></p>\n' "$align_css" "$html_color" "$escaped" >> "$tmp"
        fi

        case "$html_color" in
            "#00CED1") printf '\033[36m%s\033[0m\n' "$line" >> "$preview";;
            "#FFFFFF") printf '\033[37m%s\033[0m\n' "$line" >> "$preview";;
            "#FFD700") printf '\033[33m%s\033[0m\n' "$line" >> "$preview";;
            "#32CD32") printf '\033[32m%s\033[0m\n' "$line" >> "$preview";;
            "#FF5555") printf '\033[31m%s\033[0m\n' "$line" >> "$preview";;
            "#4488FF") printf '\033[34m%s\033[0m\n' "$line" >> "$preview";;
            "#FF69B4") printf '\033[35m%s\033[0m\n' "$line" >> "$preview";;
            "#FFA500") printf '\033[33m%s\033[0m\n' "$line" >> "$preview";;
            "#BA55D3") printf '\033[35m%s\033[0m\n' "$line" >> "$preview";;
        esac
        echo
    done

    # Firma fija de Nexora: se añade fuera del contenido editable.
    printf '<p style="text-align:center; color:#00CED1;"><strong>Powered by Nexora</strong></p>\n' >> "$tmp"

    header "VISTA PREVIA DEL BANNER"
    echo " (Vista previa aproximada en la terminal; el archivo guardado contiene HTML.)"
    echo
    cat "$preview"
    printf '\n\033[36mPowered by Nexora\033[0m\n\n'

    read -r -p " ¿Guardar este banner? [S/n]: " bold
    if [[ "${bold,,}" == "n" ]]; then
        rm -f "$tmp" "$preview"
        warn "No se guardaron cambios."
        return 1
    fi

    [[ -f "$textfile" ]] && cp -a "$textfile" "${textfile}.bak-$(date +%Y%m%d%H%M%S)"
    install -m 0644 "$tmp" "$textfile"
    rm -f "$tmp" "$preview"
    ok "Banner HTML guardado. La firma Powered by Nexora se añadió automáticamente."
    NEXORA_BANNER_FILE="$textfile" tools_banner_apply_ssh
}


tools_banner_ssh() {
    tools_banner_html_editor
}

tools_banner_sig_line() {
    local is_html="$1"
    if [[ "$is_html" == "1" ]]; then
        printf '<p style="text-align:center; color:#00CED1;"><strong>Powered by Nexora</strong></p>\n'
    else
        printf '\nPowered by Nexora\n'
    fi
}

tools_banner_enforce_sig() {
    local file="$1" is_html=0 clean_tmp
    [[ -s "$file" ]] || return 0
    grep -qiE '<[a-zA-Z/][^>]*>' "$file" && is_html=1
    grep -q "Powered by Nexora" "$file" && return 0
    clean_tmp=$(mktemp "${APP_DIR}/.banner-sig.XXXXXX") || return 1
    cat "$file" > "$clean_tmp"
    tools_banner_sig_line "$is_html" >> "$clean_tmp"
    install -m 0644 "$clean_tmp" "$file"
    rm -f "$clean_tmp"
}

tools_banner_custom() {
    local textfile="$APP_DIR/banner.txt" tmp line apply_choice is_html=0
    mkdir -p "$APP_DIR" || return 1
    tmp=$(mktemp "${APP_DIR}/.banner.XXXXXX") || return 1

    header "PEGAR BANNER PROPIO"
    echo " Pega tu banner listo (texto plano o HTML) línea por línea."
    echo " Escribe FIN en una línea sola para terminar, o CANCELAR para abortar."
    echo

    while true; do
        IFS= read -r line || break
        if [[ "${line^^}" == "CANCELAR" ]]; then
            rm -f "$tmp"
            warn "Operación cancelada; el banner anterior no fue modificado."
            return 1
        fi
        [[ "${line^^}" == "FIN" ]] && break
        printf '%s\n' "$line" >> "$tmp"
    done

    if [[ ! -s "$tmp" ]]; then
        rm -f "$tmp"
        warn "No pegaste contenido; el banner anterior no fue modificado."
        return 1
    fi

    grep -qiE '<[a-zA-Z/][^>]*>' "$tmp" && is_html=1
    if ! grep -q "Powered by Nexora" "$tmp"; then
        tools_banner_sig_line "$is_html" >> "$tmp"
    fi

    header "VISTA PREVIA DEL BANNER PROPIO"
    cat "$tmp"
    echo
    line

    read -r -p " ¿Guardar este banner en $textfile? [S/n]: " apply_choice
    if [[ "${apply_choice,,}" == "n" ]]; then
        rm -f "$tmp"
        warn "No se guardaron cambios."
        return 1
    fi

    [[ -f "$textfile" ]] && cp -a "$textfile" "${textfile}.bak-$(date +%Y%m%d%H%M%S)"
    install -m 0644 "$tmp" "$textfile"
    rm -f "$tmp"
    tools_banner_enforce_sig "$textfile"
    ok "Banner propio guardado con la firma obligatoria de Nexora."

    read -r -p " ¿Aplicar ahora a SSH? [S/n]: " apply_choice
    if [[ "${apply_choice,,}" != "n" ]]; then
        NEXORA_BANNER_FILE="$textfile" tools_banner_apply_ssh || true
    fi

    if command -v dropbear >/dev/null 2>&1; then
        read -r -p " ¿Aplicar también a Dropbear? [s/N]: " apply_choice
        if [[ "${apply_choice,,}" == "s" ]]; the
