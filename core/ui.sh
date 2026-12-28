# ==========================================================
#  Interfaz: colores, líneas, encabezados y helpers
# ==========================================================
R='\e[1;31m'; G='\e[1;32m'; Y='\e[1;33m'; C='\e[1;36m'; M='\e[1;35m'; W='\e[0m'
B='\e[1m'; DIM='\e[2m'

# Ancho adaptable: sirve en el celular (~40-44 cols) y en la PC (máx. 56)
ui_width() {
    local c
    c=$(tput cols 2>/dev/null)
    [[ "$c" =~ ^[0-9]+$ ]] || c=56
    (( c > 56 )) && c=56
    (( c < 30 )) && c=30
    echo "$c"
}

# Repetir un carácter N veces sin problemas con caracteres especiales
rep() {
    local count="$1" ch="$2" out="" i
    [[ "$count" =~ ^[0-9]+$ ]] || count=0
    for (( i = 0; i < count; i++ )); do
        out+="$ch"
    done
    printf '%s' "$out"
}

line() { echo -e "${C}$(rep "$(ui_width)" '━')${W}"; }
thin() { echo -e "${DIM}$(rep "$(ui_width)" '─')${W}"; }

ok()     { echo -e " ${G}✔${W} $*"; }
err()    { echo -e " ${R}✘${W} $*"; }
warn()   { echo -e " ${Y}!${W} $*"; }
pause()  { echo; read -rp " ENTER para continuar..." _; }
is_num() { [[ "$1" =~ ^[0-9]+$ ]]; }

# IP pública con caché de 1 hora (así el menú abre al instante)
get_ip() {
    local f="${DB_DIR:-/tmp}/.ip" ip age now mtime
    if [[ -s "$f" ]]; then
        now=$(date +%s)
        mtime=$(stat -c %Y "$f" 2>/dev/null || echo 0)
        age=$(( now - mtime ))
        if (( age >= 0 && age < 3600 )); then
            cat "$f"
            return
        fi
    fi
    ip=$(curl -s4 --max-time 4 ifconfig.me 2>/dev/null)
    [[ -z "$ip" ]] && ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    [[ -n "$ip" && -d "${DB_DIR:-}" ]] && echo "$ip" > "$f"
    echo "$ip"
}

# Encabezado de submenús:  Nexora › USUARIOS
header() {
    clear; line
    echo -e " ${M}${B}${APP_NAME}${W} ${DIM}›${W} ${Y}$1${W}"
    line
}

# Espacios necesarios para centrar un texto:  center "<texto>" [ajuste]
center() {
    local txt="$1" adj="${2:-0}" w len pad
    w=$(ui_width)
    len=$(( $(printf '%s' "$txt" | LC_ALL=C.UTF-8 wc -m) + adj ))
    pad=$(( (w - len) / 2 ))
    (( pad < 0 )) && pad=0
    printf "%*s" "$pad" ""
}

# Banner principal: identidad Nexora, limpio y adaptable a terminales móviles.
banner() {
    local title sub w pad
    clear
    w=$(ui_width)
    title="NEXORA VPS"
    sub="v${APP_VER}  ·  by ${APP_AUTHOR}"
    line
    pad=$(( (w - ${#title} - 4) / 2 )); (( pad < 1 )) && pad=1
    printf "%*s${C}${B}◆ %s ◆${W}\n" "$pad" "" "$title"
    pad=$(( (w - ${#sub}) / 2 )); (( pad < 1 )) && pad=1
    printf "%*s${DIM}%s${W}\n" "$pad" "" "$sub"
    line
}

# Opción de menú: item <num> <texto> [descripcion]
# En pantallas angostas, la descripción baja a una segunda línea para evitar cortes.
item() {
    local num="$1" label="$2" desc="${3:-}" col w
    w=$(ui_width)
    col=$G
    [[ "$num" == "0" ]] && col=$R
    if [[ -n "$desc" ]] && (( w >= 54 )); then
        printf " ${col}[%s]${W} %-23s ${DIM}%s${W}\n" "$num" "$label" "$desc"
    else
        printf " ${col}[%s]${W} %s\n" "$num" "$label"
        [[ -n "$desc" ]] && printf "     ${DIM}› %s${W}\n" "$desc"
    fi
}

# ¿El puerto TCP está ocupado por otro programa distinto de <proceso>?
port_busy() {
    ss -tlnp 2>/dev/null | awk -v p=":$1" -v ok="${2:-@@none@@}" \
        '$4 ~ (p "$") && $0 !~ ok { f = 1 } END { exit !f }'
}

confirm_si() { read -rp " Escribe SI para confirmar: " _c; [[ "$_c" == "SI" ]]; }

# Abre un puerto solo si ufw está activo (no lo activa por ti: evita quedarte fuera)
open_port() {
    if command -v ufw &>/dev/null && ufw status 2>/dev/null | grep -q "Status: active"; then
        ufw allow "$1"/tcp &>/dev/null
    fi
    return 0
}

restart_ssh() { systemctl restart ssh 2>/dev/null || systemctl restart sshd; }
