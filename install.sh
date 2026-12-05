#!/bin/bash
# Installa e configura paroliadri come sito Apache dedicato (Debian/Ubuntu).
# Automatizza i passi della sezione "Installazione su un server Apache" del README.
#
# Uso:
#   sudo ./install.sh [opzioni]
#
# Opzioni:
#   --dir DIR       cartella di installazione (default: /var/www/paroliadri)
#   --port PORTA    porta del virtual host (default: 8080)
#   --repo URL      repository da clonare se DIR non esiste
#                   (default: https://github.com/adipi71/paroliadri.git)
#   --update        se DIR e' gia' un clone, esegue git pull
#   --no-firewall   non apre la porta su ufw
#   -h, --help      mostra questo aiuto
#
# Lo script si puo' rieseguire: i passi gia' fatti vengono saltati o ripetuti
# senza effetti collaterali. Le partite salvate non vengono toccate.

set -euo pipefail

DIR=/var/www/paroliadri
PORT=8080
REPO=https://github.com/adipi71/paroliadri.git
UPDATE=0
FIREWALL=1
JQUERY_DIR=/usr/share/javascript/jquery
APACHE_USER=www-data
SITE_CONF=/etc/apache2/sites-available/paroliadri.conf

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '  \033[32mOK\033[0m   %s\n' "$*"; }
fail() { printf '  \033[31mERR\033[0m  %s\n' "$*"; }
die()  { printf '\033[1;31mErrore:\033[0m %s\n' "$*" >&2; exit 1; }
usage() { sed -n '2,/^$/{s/^# \{0,1\}//;p}' "$0"; exit "${1:-0}"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --dir)         DIR=${2:?--dir richiede un valore}; shift 2 ;;
        --port)        PORT=${2:?--port richiede un valore}; shift 2 ;;
        --repo)        REPO=${2:?--repo richiede un valore}; shift 2 ;;
        --update)      UPDATE=1; shift ;;
        --no-firewall) FIREWALL=0; shift ;;
        -h|--help)     usage 0 ;;
        *)             echo "Opzione sconosciuta: $1" >&2; usage 1 ;;
    esac
done

[ "$(id -u)" -eq 0 ] || die "va eseguito come root (sudo $0)"
command -v apt-get >/dev/null || die "serve una distribuzione Debian/Ubuntu (apt-get); per RHEL vedi il README"
[[ "$PORT" =~ ^[0-9]+$ ]] && [ "$PORT" -ge 1 ] && [ "$PORT" -le 65535 ] || die "porta non valida: $PORT"
DIR=$(realpath -m "$DIR")

# 1. Pacchetti -----------------------------------------------------------------
info "Installazione dei pacchetti"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get install -y -q apache2 libcgi-pm-perl libjs-jquery git curl
a2enmod -q cgid >/dev/null

# 2. Codice e dizionario -------------------------------------------------------
info "Codice in $DIR"
if [ -d "$DIR/.git" ]; then
    if [ "$UPDATE" -eq 1 ]; then
        git -C "$DIR" pull --ff-only
    else
        echo "  clone gia' presente (usa --update per aggiornarlo)"
    fi
elif [ -e "$DIR" ] && [ -n "$(ls -A "$DIR" 2>/dev/null)" ]; then
    die "$DIR esiste, non e' vuota e non e' un clone git"
else
    git clone "$REPO" "$DIR"
fi
[ -f "$DIR/cgi-bin/paroliadri/startgame.pl" ] || die "$DIR non contiene paroliadri"

if [ -d "$DIR/cgi-bin/words" ]; then
    echo "  dizionario gia' estratto"
else
    info "Estrazione del dizionario"
    tar xzf "$DIR/cgi-bin/words.tgz" -C "$DIR/cgi-bin"
fi

# 3. Permessi ------------------------------------------------------------------
info "Permessi"
chmod 755 "$DIR"/cgi-bin/paroliadri/*.pl
mkdir -p "$DIR/games/paroliadri/status"
chgrp "$APACHE_USER" "$DIR/games/paroliadri/status"
chmod 2775 "$DIR/games/paroliadri/status"
# Apache deve poter attraversare tutte le cartelle che contengono il progetto
d=$DIR
while [ "$d" != / ]; do
    if ! sudo -u "$APACHE_USER" test -x "$d"; then
        echo "  chmod o+x $d"
        chmod o+x "$d"
    fi
    d=$(dirname "$d")
done

# 4. Configurazione di Apache --------------------------------------------------
info "Configurazione di Apache ($SITE_CONF)"
sed -e "s|^Define PAROLIADRI_DIR .*|Define PAROLIADRI_DIR $DIR|" \
    -e "s|^Define PAROLIADRI_JQUERY .*|Define PAROLIADRI_JQUERY $JQUERY_DIR|" \
    -e "s|^Listen 8080$|Listen $PORT|" \
    -e "s|<VirtualHost \*:8080>|<VirtualHost *:$PORT>|" \
    -e "s|:8080/|:$PORT/|" \
    "$DIR/apache/paroliadri.conf" > "$SITE_CONF.new"

# Evita un secondo "Listen" se la porta e' gia' in ascolto altrove (es. ports.conf)
if grep -RqsE "^\s*Listen\s+([0-9.:\[\]]*:)?$PORT\s*$" /etc/apache2/ports.conf /etc/apache2/conf-enabled; then
    sed -i "s|^Listen $PORT$|# Listen $PORT  (gia' definito altrove)|" "$SITE_CONF.new"
fi
mv "$SITE_CONF.new" "$SITE_CONF"

a2ensite -q paroliadri >/dev/null
if ! apache2ctl configtest; then
    die "configurazione di Apache non valida: controlla $SITE_CONF"
fi
systemctl enable -q apache2
systemctl restart apache2   # restart e non reload: cgid e Listen nuovi

# Firewall ---------------------------------------------------------------------
if [ "$FIREWALL" -eq 1 ] && command -v ufw >/dev/null && ufw status | grep -q '^Status: active'; then
    info "Apertura della porta $PORT su ufw"
    ufw allow "$PORT/tcp" >/dev/null
fi

# 5. Verifica ------------------------------------------------------------------
info "Verifica"
BASE="http://localhost:$PORT"
errors=0
check() {  # descrizione, atteso, ottenuto
    if [ "$2" = "$3" ]; then ok "$1"; else fail "$1 (atteso $2, ottenuto $3)"; errors=$((errors+1)); fi
}

sleep 1
check "/ reindirizza alla pagina iniziale" 302 \
    "$(curl -s -o /dev/null -w '%{http_code}' "$BASE/")"

check "pagina iniziale" 200 \
    "$(curl -s -o /dev/null -w '%{http_code}' "$BASE/games/paroliadri/")"

M=$(curl -s -o /dev/null -w '%{redirect_url}' -d u=verifica "$BASE/cgi-bin/paroliadri/startgame.pl" | sed -n 's/.*[?&]m=\([^&]*\).*/\1/p')
if [ -n "$M" ]; then
    ok "creata la partita di prova $M"
    body=$(curl -s "$BASE/cgi-bin/paroliadri/update-status.pl?action=status&m=$M")
    case "$body" in
        '{"status":'*) ok "API update-status.pl" ;;
        *) fail "API update-status.pl: $body"; errors=$((errors+1)) ;;
    esac
    check "state.json non accessibile dal web" 403 \
        "$(curl -s -o /dev/null -w '%{http_code}' "$BASE/games/paroliadri/status/$M/state.json")"
    rm -rf "${DIR:?}/games/paroliadri/status/$M"
else
    fail "startgame.pl non ha creato una partita"; errors=$((errors+1))
fi
check "jQuery servito" 200 \
    "$(curl -s -o /dev/null -w '%{http_code}' "$BASE/jq/jquery/jquery.min.js")"

echo
if [ "$errors" -eq 0 ]; then
    info "Installazione completata: http://$(hostname -f 2>/dev/null || hostname):$PORT/"
else
    echo "Installazione completata con $errors errori."
    echo "Controlla /var/log/apache2/paroliadri-error.log e la sezione 'Problemi comuni' del README."
    exit 1
fi
