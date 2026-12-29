#!/usr/bin/env bash
#
#  Installation du serveur RADIUS central Nafa (FreeRADIUS 3 + rlm_rest).
#  A lancer UNE fois sur le serveur du backend :
#
#      sudo ./radius/install.sh
#
#  Le script est idempotent : il peut etre relance apres une modification.
#  Il lit (ou genere) RADIUS_SECRET et RADIUS_API_TOKEN dans backend/.env.
#
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Ce script doit etre execute avec sudo." >&2
  exit 1
fi

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${NAFA_ENV_FILE:-$HERE/../backend/.env}"
FR_DIR="${FR_DIR:-/etc/freeradius/3.0}"
BACKEND_URL="${BACKEND_URL:-http://127.0.0.1:3000}"
SUBNET_BASE="${WIREGUARD_SUBNET_BASE:-10.99}"
SUBNET_CIDR="${SUBNET_BASE}.0.0/16"
MARK_BEGIN="# BEGIN NAFA CLIENTS (gere par radius/install.sh)"
MARK_END="# END NAFA CLIENTS"

[ -f "$ENV_FILE" ] || { echo "Fichier introuvable : $ENV_FILE" >&2; exit 1; }

get_env() {
  grep -E "^$1=" "$ENV_FILE" | tail -n1 | cut -d= -f2- | sed -E 's/^"(.*)"$/\1/; s/[[:space:]]+#.*$//; s/^"(.*)"$/\1/'
}

# Remplace ou ajoute KEY="valeur" en conservant le proprietaire du fichier .env
set_env() {
  local key="$1" value="$2" tmp
  tmp="$(mktemp)"
  if grep -qE "^${key}=" "$ENV_FILE"; then
    sed -E "s|^${key}=.*|${key}=\"${value}\"|" "$ENV_FILE" > "$tmp"
  else
    cat "$ENV_FILE" > "$tmp"
    printf '\n%s="%s"\n' "$key" "$value" >> "$tmp"
  fi
  cat "$tmp" > "$ENV_FILE"
  rm -f "$tmp"
}

RADIUS_SECRET="$(get_env RADIUS_SECRET || true)"
RADIUS_API_TOKEN="$(get_env RADIUS_API_TOKEN || true)"
if [ -z "$RADIUS_SECRET" ]; then
  RADIUS_SECRET="$(openssl rand -hex 16)"
  set_env RADIUS_SECRET "$RADIUS_SECRET"
  echo "RADIUS_SECRET genere et ecrit dans $ENV_FILE"
fi
if [ -z "$RADIUS_API_TOKEN" ]; then
  RADIUS_API_TOKEN="$(openssl rand -hex 24)"
  set_env RADIUS_API_TOKEN "$RADIUS_API_TOKEN"
  echo "RADIUS_API_TOKEN genere et ecrit dans $ENV_FILE"
fi

echo "[1/5] Installation des paquets FreeRADIUS"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y freeradius freeradius-rest freeradius-utils

[ -d "$FR_DIR" ] || { echo "Repertoire FreeRADIUS introuvable : $FR_DIR" >&2; exit 1; }

render() {
  sed -e "s|__RADIUS_SECRET__|$RADIUS_SECRET|g" \
      -e "s|__RADIUS_API_TOKEN__|$RADIUS_API_TOKEN|g" \
      -e "s|__BACKEND_URL__|$BACKEND_URL|g" \
      -e "s|__SUBNET_CIDR__|$SUBNET_CIDR|g" "$1"
}

echo "[2/5] Module rest et serveur virtuel nafa"
render "$HERE/freeradius/mods-available/nafa_rest" > "$FR_DIR/mods-available/nafa_rest"
render "$HERE/freeradius/sites-available/nafa"     > "$FR_DIR/sites-available/nafa"
chown root:freerad "$FR_DIR/mods-available/nafa_rest" "$FR_DIR/sites-available/nafa"
chmod 640 "$FR_DIR/mods-available/nafa_rest" "$FR_DIR/sites-available/nafa"
ln -sf "../mods-available/nafa_rest" "$FR_DIR/mods-enabled/nafa_rest"
ln -sf "../sites-available/nafa"     "$FR_DIR/sites-enabled/nafa"

echo "[3/5] Clients (routeurs) dans clients.conf"
CLIENTS="$FR_DIR/clients.conf"
cp -n "$CLIENTS" "$CLIENTS.nafa-backup"
# Retire un ancien bloc gere par ce script puis le reecrit
sed -i "/$MARK_BEGIN/,/$MARK_END/d" "$CLIENTS"
{
  echo "$MARK_BEGIN"
  render "$HERE/freeradius/clients-nafa.conf"
  echo "$MARK_END"
} >> "$CLIENTS"

echo "[4/5] Desactivation des serveurs par defaut (memes ports 1812/1813)"
rm -f "$FR_DIR/sites-enabled/default" "$FR_DIR/sites-enabled/inner-tunnel"

echo "[5/5] Verification de la configuration puis redemarrage"
freeradius -Cx -lstdout -d "$FR_DIR" > /tmp/nafa-radius-check.log 2>&1 || {
  tail -n 25 /tmp/nafa-radius-check.log >&2
  echo "Configuration FreeRADIUS invalide (journal complet : /tmp/nafa-radius-check.log)" >&2
  exit 1
}
systemctl enable freeradius >/dev/null 2>&1 || true
systemctl restart freeradius
sleep 1
systemctl --no-pager --lines=0 status freeradius | head -n 4 || true

set_env RADIUS_ENABLED "true"

cat <<EOF

FreeRADIUS est actif (ports UDP 1812 et 1813, serveur virtuel "nafa").

Etapes suivantes :
  1. Redemarrer le backend pour prendre RADIUS_ENABLED=true en compte.
  2. Regenerer le script d'onboarding de chaque station et l'appliquer au routeur.
  3. Tester en simulant le routeur de la station X (IP tunnel ${SUBNET_BASE}.X.2) :
       echo "User-Name=CODE,User-Password=CODE,NAS-IP-Address=${SUBNET_BASE}.X.2,Calling-Station-Id=AA-BB-CC-DD-EE-FF" \\
         | radclient -x 127.0.0.1:1812 auth $RADIUS_SECRET
  4. Diagnostic : sudo systemctl stop freeradius && sudo freeradius -X
EOF
