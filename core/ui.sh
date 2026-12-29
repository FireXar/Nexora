# ==========================================================
#  Nexora UI: tema, banner, líneas y helpers de terminal
#  Compatible con Bash y terminales SSH (Termius incluido).
# ==========================================================
# Paleta RGB: turquesa, azul y tonos neutros.
R=$'\033[38;2;248;113;113m'
G=$'\033[38;2;45;212;191m'
Y=$'\033[38;2;250;204;21m'
C=$'\033[38;2;96;165;250m'
M=$'\033[38;2;45;212;191m'
W=$'\033[38;2;226;232;240m'
B=$'\033[1m'
DIM=$'\033[38;2;148;163;184m'
BG=$'\033[48;2;15;23;42m'
RESET=$'\033[0m'

# Ancho real del terminal. COLUMNS suele ser lo más fiable en sesiones SSH.
ui_width() {
    local c="${COLUMNS:-}"
    if [[ ! "$c" =~ ^[0-9]+$ ]] || (( c < 20 )); then
        c=$(tput cols 2>/dev/null)
    fi
    if [[ ! "$c" =~ ^[0-9]+$ ]] || (( c < 20 )); then
        c=$(stty size 2>/dev/null | awk '{print $2}')
    fi
    [[ "$c" =~ ^[0-9]+$ ]] || c=40
    (( c < 24 )) && c=24
    (( c > 100 )) && c=100
    printf '%s' "$c"
}

rep() {
    local count="${1:-0}" ch="${2:-─}" out="" i
    [[ "$count" =~ ^[0-9]+$ ]] || count=0
    for ((i=0; i<count; i++)); do out+="$ch"; done
    printf '%s' "$out"
}

line() { printf '%b%s%b\n' $'\033[38;2;232;93;63m' "$(rep "$(ui_width)" '━')" "$RESET"; }
thin() { printf '%b%s%b\n' "$DIM" "$(rep "$(ui_width)" '─')" "$RESET"; }

ok()    { printf ' %b✓%b %s\n' "$G" "$RESET" "$*"; }

err()   { printf ' %b✗%b %s\n' "$R" "$RESET" "$*"; }
warn()  { printf ' %b!%b %s\n' "$Y" "$RESET" "$*"; }
pause() { echo; read -rp ' Presiona ENTER para continuar...' _; }
is_num(){ [[ "${1:-}" =~ ^[0-9]+$ ]]; }

get_ip() {
    local f="${DB_DIR:-/tmp}/.ip" ip age now mtime
    if [[ -s "$f" ]]; then
        now=$(date +%s); mtime=$(stat -c %Y "$f" 2>/dev/null || echo 0)
        age=$((now-mtime))
        if (( age >= 0 && age < 3600 )); then cat "$f"; return; fi
    fi
    ip=$(curl -s4 --max-time 4 ifconfig.me 2>/dev/null)
    [[ -z "$ip" ]] && ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    [[ -n "$ip" && -d "${DB_DIR:-}" ]] && printf '%s\n' "$ip" > "$f"
    printf '%s\n' "$ip"
}

header() {
    clear; line
    printf ' %b%s%b  %b›%b  %b%s%b\n' "$M" "$APP_NAME" "$RESET" "$DIM" "$RESET" "$Y" "$1" "$RESET"
    line
}

center() {
    local txt="$1" adj="${2:-0}" w len pad
    w=$(ui_width)
    len=$(( $(printf '%s' "$txt" | LC_ALL=C.UTF-8 wc -m) + adj ))
    pad=$(( (w-len)/2 )); ((pad<0)) && pad=0
    printf '%*s' "$pad" ''
}

banner() {
    local title sub
    clear
    title=">>> ⚙️ Bienvenido a Nexora VPS ⚡ <<<"
    sub="v${APP_VER}  ·  @FireXar"
    line
    printf '%s%b%s%b\n' "$(center "$title")" "$M$B" "$title" "$RESET"
    printf '%s%b%s%b\n' "$(center "$sub")" "$DIM" "$sub" "$RESET"
    line
}

# item <numero> <titulo> [descripcion]
# En móviles usa filas verticales; en terminales anchas, dos columnas.
item() {
    local num="$1" title="$2" desc="${3:-}" color="$G" w num_display
    local indent wrap_w word current="" pad
    [[ "$num" == 0 ]] && color="$R"
    if [[ "$num" =~ ^[0-9]+$ ]]; then
        printf -v num_display '%02d' "$num"
    else
        num_display="$num"
    fi

    w=$(ui_width)
    if [[ -z "$desc" ]]; then
        printf ' %b%s%b  %b%s%b\n' "$color" "$num_display" "$RESET" "$W" "$title" "$RESET"
        return
    fi

    if (( w >= 72 )) && (( ${#title} <= 18 )); then
        indent=25
        wrap_w=$((w-indent-1))
        printf ' %b%s%b  %b%-18s%b ' "$color" "$num_display" "$RESET" "$W" "$title" "$RESET"
    else
        indent=6
        wrap_w=$((w-indent-1))
        printf ' %b%s%b  %b%s%b\n' "$color" "$num_display" "$RESET" "$W" "$title" "$RESET"
        printf '%*s' "$indent" ''
    fi
    (( wrap_w < 12 )) && wrap_w=12

    # Construye líneas por palabras completas; nunca corta una palabra.
    local -a words=()
    read -r -a words <<< "$desc"
    for word in "${words[@]}"; do
        if [[ -z "$current" ]]; then
            current="$word"
        elif (( ${#current} + 1 + ${#word} <= wrap_w )); then
            current+=" $word"
        else
            printf '%b%s%b\n' "$DIM" "$current" "$RESET"
            printf '%*s' "$indent" ''
            current="$word"
        fi
    done
    [[ -n "$current" ]] && printf '%b%s%b\n' "$DIM" "$current" "$RESET"
}

port_busy() {
    ss -tlnp 2>/dev/null | awk -v p=":$1" -v ok="${2:-@@none@@}" '$4 ~ (p "$") && $0 !~ ok { f=1 } END { exit !f }'
}
confirm_si() { read -rp ' Escribe SI para confirmar: ' _c; [[ "$_c" == 'SI' ]]; }
open_port() {
    if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q 'Status: active'; then ufw allow "$1"/tcp >/dev/null 2>&1; fi
    return 0
}
restart_ssh() { systemctl restart ssh 2>/dev/null || systemctl restart sshd; }
