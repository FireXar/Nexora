#!/bin/bash
# Instalador. Uso:  bash install.sh   (como root, desde la carpeta del proyecto)
set -e

[[ $EUID -ne 0 ]] && { echo "Ejecuta como root (sudo -i)."; exit 1; }

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SRC/core/config.sh"
source "$SRC/core/domain.sh"

. /etc/os-release
case "$ID" in
    ubuntu|debian) ;;
    *) echo "Solo Debian/Ubuntu. Detectado: $ID"; exit 1;;
esac

# Activación comercial: se ejecuta antes de instalar servicios o modificar el sistema.
API_BASE="https://api.firexsvpar.store"
LICENSE_DIR="/etc/${APP_ID}/db"
LICENSE_FILE="$LICENSE_DIR/license.json"
mkdir -p "$LICENSE_DIR"
chmod 700 "/etc/${APP_ID}" "$LICENSE_DIR"

if [[ -s "$LICENSE_FILE" ]]; then
    if ! python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert isinstance(d.get("installation_id"),str) and len(d["installation_id"])>=16; assert isinstance(d.get("installation_token"),str) and len(d["installation_token"])>=40' "$LICENSE_FILE"; then
        echo "ERROR: la autorización local está dañada o incompleta. No se continúa por seguridad."
        exit 1
    fi
    echo "✔ Esta instalación ya tiene una autorización local válida. No se consume otra KEY."
else
    if ! command -v curl >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1 || ! command -v openssl >/dev/null 2>&1; then
        echo ">> Preparando herramientas mínimas para validar la licencia..."
        export DEBIAN_FRONTEND=noninteractive
        apt-get update -y
        apt-get install -y curl ca-certificates python3 openssl
    fi

    if [[ ! -s "$LICENSE_DIR/installation.id" ]]; then
        umask 077
        openssl rand -hex 24 > "$LICENSE_DIR/installation.id"
        chmod 600 "$LICENSE_DIR/installation.id"
    fi
    INSTALLATION_ID="$(cat "$LICENSE_DIR/installation.id")"

    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "             ACTIVACIÓN DE NEXORA"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "Ingresá la KEY recibida desde FireXar Store."
    read -r -s -p " KEY: " NEXORA_KEY
    echo
    [[ -n "$NEXORA_KEY" ]] || { echo "ERROR: no ingresaste una KEY."; exit 1; }

    PAYLOAD="$(KEY_VALUE="$NEXORA_KEY" INSTALL_ID="$INSTALLATION_ID" HOST_VALUE="$(hostname 2>/dev/null || echo VPS)" OS_VALUE="${PRETTY_NAME:-$ID}" APP_VERSION="$APP_VER" python3 - <<'PYJSON'
import json, os, socket
print(json.dumps({
  'key': os.environ['KEY_VALUE'],
  'installation_id': os.environ['INSTALL_ID'],
  'hostname': os.environ.get('HOST_VALUE','VPS')[:255],
  'ip_address': '',
  'os_info': os.environ.get('OS_VALUE','Linux')[:255],
  'nexora_version': os.environ.get('APP_VERSION','unknown')[:64],
}))
PYJSON
)"
    unset NEXORA_KEY
    RESPONSE="$(printf '%s' "$PAYLOAD" | curl --silent --show-error --fail-with-body --connect-timeout 8 --max-time 20 \
        -H 'Content-Type: application/json' --data-binary @- "$API_BASE/v1/licenses/consume" 2>&1)" || {
        echo "ERROR: no se pudo validar la KEY con FireXar Store."
        echo "$RESPONSE" | head -c 500; echo
        unset PAYLOAD
        exit 1
    }
    unset PAYLOAD
    if ! printf '%s' "$RESPONSE" | INSTALL_ID="$INSTALLATION_ID" python3 -c 'import json,os,sys; d=json.load(sys.stdin); assert d.get("valid") is True; assert d.get("installation_id")==os.environ["INSTALL_ID"]; assert isinstance(d.get("installation_token"),str) and len(d["installation_token"])>=40; print(json.dumps({"installation_id":d["installation_id"],"installation_token":d["installation_token"]}))' > "$LICENSE_FILE.tmp"; then
        rm -f "$LICENSE_FILE.tmp"
        echo "ERROR: FireXar Store no autorizó esta instalación. Revisá la KEY y volvé a intentarlo."
        exit 1
    fi
    chmod 600 "$LICENSE_FILE.tmp"
    mv -f "$LICENSE_FILE.tmp" "$LICENSE_FILE"
    echo "✔ KEY validada. Nexora puede continuar con la instalación."
fi

echo ">> Instalando dependencias..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y curl wget git unzip net-tools iproute2 procps cron openssl python3 figlet ca-certificates cmake build-essential

echo ">> Copiando $APP_NAME a $APP_DIR ..."
mkdir -p "$APP_DIR/core" "$APP_DIR/modules" "$DB_DIR"
cp -f "$SRC"/core/*.sh "$APP_DIR/core/"
cp -f "$SRC"/modules/* "$APP_DIR/modules/"
chmod +x "$APP_DIR"/core/*.sh "$APP_DIR"/modules/*
touch "$USERS_DB"

grep -qx "/bin/false" /etc/shells || echo "/bin/false" >> /etc/shells
ln -sf "$APP_DIR/core/menu.sh" "$BIN_LINK"

# Perfil de autoinicio: queda instalado pero DESACTIVADO por defecto.
# El usuario lo activa desde Nexora > Sistema > Autoiniciar Nexora.
install -m 644 "$SRC/core/autostart-profile.sh" "/etc/profile.d/${APP_ID}-autostart.sh"

# Limpieza diaria de expirados + tarea por minuto (temporales y limitador)
cat > "/etc/cron.d/${APP_ID}" <<CRON
0 0 * * * root $BIN_LINK --clean >/dev/null 2>&1
* * * * * root $BIN_LINK --tick >/dev/null 2>&1
CRON

echo
echo "✔ $APP_NAME instalado. Escribe:  $APP_ID"

# Dominio opcional. Si DNS todavía no apunta a este VPS, la instalación sigue
# normalmente y el dominio se podrá configurar más tarde desde Herramientas extra.
if [[ -t 0 ]]; then
    echo
    read -r -p "¿Quieres configurar un dominio ahora? [s/N]: " add_domain
    case "${add_domain,,}" in
        s|si|sí|y|yes)
            domain_configure_prompt || true
            ;;
        *)
            echo "Puedes configurarlo luego desde Nexora > Herramientas extra."
            ;;
    esac
fi
