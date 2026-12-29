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

# Ancho adaptable: celular y escritorio.
ui_width() {
    local c
    c=$(tput cols 2>/dev/null)
    [[ "$c" =~ ^[0-9]+$ ]] || c=56
    (( c > 56 )) && c=56
    (( c < 30 )) && c=30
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
item() {
    local num="$1" title="$2" desc="${3:-}" color="$G" w num_display
    [[ "$num" == 0 ]] && color="$R"
    # Admite opciones numéricas (01, 02...) y letras (a, b...) de módulos.
    if [[ "$num" =~ ^[0-9]+$ ]]; then
        printf -v num_display '%02d' "$num"
    else
        num_display="$num"
    fi
    w=$(ui_width)
    if [[ -n "$desc" && $w -ge 54 && ${#title} -le 18 ]]; then
        local desc_w=$((w-25))
        (( desc_w < 12 )) && desc_w=12
        if (( ${#desc} <= desc_w )); then
            printf ' %b%s%b  %b%-18s%b %b%s%b\n' "$color" "$num_display" "$RESET" "$W" "$title" "$RESET" "$DIM" "$desc" "$RESET"
        else
            printf ' %b%s%b  %b%-18s%b\n' "$color" "$num_display" "$RESET" "$W" "$title" "$RESET"
            local rem="$desc" chunk pad_indent
            pad_indent=$(rep 25 ' ')
            while [[ -n "$rem" ]]; do
                chunk="${rem:0:$((w-25))}"
                rem="${rem:$((w-25))}"
                printf '%s%b%s%b\n' "$pad_indent" "$DIM" "$chunk" "$RESET"
            done
        fi
    elif [[ -n "$desc" && $w -ge 38 ]]; then
        printf ' %b%s%b  %b%s%b\n' "$color" "$num_display" "$RESET" "$W" "$title" "$RESET"
        local wrap_w=$((w-7)) rem="$desc" chunk
        (( wrap_w < 16 )) && wrap_w=16
        while [[ -n "$rem" ]]; do
            chunk="${rem:0:$wrap_w}"
            rem="${rem:$wrap_w}"
            printf '      %b%s%b\n' "$DIM" "$chunk" "$RESET"
        done
    else
        printf ' %b%s%b  %b%s%b\n' "$color" "$num_display" "$RESET" "$W" "$title" "$RESET"
    fi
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
