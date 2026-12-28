#!/bin/bash
# Menú principal Nexora.
CORE_DIR="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
for f in config ui users services system dashboard domain tools; do
    # shellcheck source=/dev/null
    source "$CORE_DIR/$f.sh"
done

for m in "$MOD_DIR"/*.sh; do
    [[ -f "$m" ]] || continue
    [[ "$(basename "$m")" == "badvpn-run.sh" ]] && continue
    source "$m"
done

[[ $EUID -ne 0 ]] && { echo 'Ejecuta como root (sudo -i).'; exit 1; }
mkdir -p "$DB_DIR"; touch "$USERS_DB" "$XRAY_DB"

case "$1" in
    --clean) user_cleanup; declare -F xray_cleanup >/dev/null && xray_cleanup; exit 0;;
    --tick) user_tick; exit 0;;
    --nexguard-auto) declare -F nexguard_run_auto >/dev/null && nexguard_run_auto; exit 0;;
    --nexguard-trafico) declare -F nexguard_run_trafico >/dev/null && nexguard_run_trafico; exit 0;;
esac

ensure_cron

main_menu() {
    local o
    while true; do
        banner
        draw_dashboard
        echo
        printf ' %bPANEL PRINCIPAL%b\n' "$W$B" "$RESET"
        thin
        item 1 'USUARIOS' "$(user_mode | tr '[:lower:]' '[:upper:]') · SSH · HWID · TOKEN"
        item 2 'SERVICIOS' 'Dropbear · SSL · WebSocket'
        item 3 'XRAY / VLESS' 'Clientes · enlaces · configuración'
        item 4 'SISTEMA' 'Información · BBR · SWAP · updates'
        item 5 'HERRAMIENTAS' 'Dominio · utilidades · extras'
        item 0 'SALIR'
        line
        printf ' %b›%b %bSelecciona una opción:%b ' "$Y" "$RESET" "$W" "$RESET"
        read -r o
        case "$o" in
            1) menu_users;;
            2) menu_services;;
            3) menu_xray;;
            4) menu_system;;
            5) menu_tools;;
            0) clear; exit 0;;
        esac
    done
}

main_menu
