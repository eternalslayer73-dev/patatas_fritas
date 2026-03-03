#!/bin/bash

# =====================================================
# CONFIGURADOR - Apache + HTTPS + BIND9
# Muestra contenido recomendado para pegar antes de nano
# =====================================================

# ────────────────────────────────────────────────
#   CUESTIONARIO (solo la primera vez)
# ────────────────────────────────────────────────
if [ $# -eq 0 ]; then
    clear
    echo "Dominio (ej: ejemplo.local):"
    read -r DOMAIN
    echo "Carpeta web (ej: sitio1):"
    read -r WEB_FOLDER
    echo "IP del servidor (ej: 192.168.1.50):"
    read -r SERVER_IP
    echo "Interfaz de red (ej: ens33, eth0, enp0s3):"
    read -r INTERFACE
    echo "Gateway (ej: 192.168.1.1):"
    read -r GATEWAY
    echo "Zona reverse (ej: 1.168.192.in-addr.arpa):"
    read -r REVERSE_ZONE

    echo ""
    echo "Dominio       : $DOMAIN"
    echo "Carpeta       : /var/www/$WEB_FOLDER"
    echo "IP            : $SERVER_IP"
    echo "Interfaz      : $INTERFACE"
    echo "Gateway       : $GATEWAY"
    echo "Reverse zone  : $REVERSE_ZONE"
    echo ""
    echo "Continuar? (s/n)"
    read -r CONFIRMAR
    if [[ "$CONFIRMAR" != "s" && "$CONFIRMAR" != "S" ]]; then
        echo "Cancelado."
        exit 1
    fi

    exec "$0" "$DOMAIN" "$WEB_FOLDER" "$SERVER_IP" "$INTERFACE" "$GATEWAY" "$REVERSE_ZONE"
fi

# ────────────────────────────────────────────────
#   MODO EJECUCIÓN
# ────────────────────────────────────────────────

DOMAIN="$1"
WEB_FOLDER="$2"
SERVER_IP="$3"
INTERFACE="$4"
GATEWAY="$5"
REVERSE_ZONE="$6"

WEB_ROOT="/var/www/${WEB_FOLDER}"
CONFIG_HTTP="${DOMAIN}.conf"
CONFIG_SSL="${DOMAIN}-ssl.conf"
KEY_FILE="${DOMAIN}.key"
CRT_FILE="${DOMAIN}.crt"
FORWARD_DB="db.${DOMAIN}"
REVERSE_DB="db.${REVERSE_ZONE}"

run() {
    echo ""
    echo "$1"
    read -r dummy
    eval "$1"
}

run_show_paste() {
    local file="$1"
    local content="$2"
    echo ""
    echo "→→→ Contenido RECOMENDADO para: $file"
    echo "    → Copia todo el bloque de abajo (selecciona con ratón o triple clic)"
    echo "    → Luego pégalo en nano (Ctrl+Shift+V o clic derecho → Pegar)"
    echo "──────────────────────────────────────────────────────────────"
    echo "$content"
    echo "──────────────────────────────────────────────────────────────"
    echo ""
    read -r -p "Presiona Enter cuando hayas copiado → se abrirá nano ..."
    eval "sudo nano \"$file\""
}

# ── Instalación básica ────────────────────────────────────────────────

run "sudo apt update"
run "sudo apt install apache2 -y"

run "sudo ufw allow 'Apache Full'"
run "sudo ufw --force enable"

run "sudo systemctl status apache2"

run "sudo mkdir -p ${WEB_ROOT}"
run "cd /var/www/html"
run "sudo cp index.html ${WEB_ROOT}/"
run "sudo nano ${WEB_ROOT}/index.html"

run "cd /etc/apache2/sites-available/"
run "sudo cp 000-default.conf ${CONFIG_HTTP}"
run "sudo cp default-ssl.conf ${CONFIG_SSL}"
run "sudo a2ensite ${CONFIG_HTTP}"
run "sudo systemctl restart apache2"

# ── VirtualHost HTTP ──────────────────────────────────────────────────
run_show_paste "${CONFIG_HTTP}" "<VirtualHost *:80>
    ServerName ${DOMAIN}
    ServerAlias www.${DOMAIN}

    DocumentRoot ${WEB_ROOT}

    <Directory ${WEB_ROOT}>
        Options Indexes FollowSymLinks
        AllowOverride All
        Require all granted
    </Directory>

    ErrorLog \${APACHE_LOG_DIR}/${DOMAIN}-error.log
    CustomLog \${APACHE_LOG_DIR}/${DOMAIN}-access.log combined
</VirtualHost>"

# ── HTTPS + certificado ───────────────────────────────────────────────

run "sudo a2enmod ssl"
run "sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 -keyout ${KEY_FILE} -out ${CRT_FILE} -subj \"/CN=${DOMAIN}\""
run "sudo cp ${KEY_FILE} /etc/ssl/private/"
run "sudo cp ${CRT_FILE} /etc/ssl/certs/"
run "sudo chmod 600 /etc/ssl/private/${KEY_FILE}"
run "sudo chown root:root /etc/ssl/private/${KEY_FILE}"

run_show_paste "${CONFIG_SSL}" "<IfModule mod_ssl.c>
<VirtualHost *:443>
    ServerName ${DOMAIN}
    ServerAlias www.${DOMAIN}

    DocumentRoot ${WEB_ROOT}

    <Directory ${WEB_ROOT}>
        Options Indexes FollowSymLinks
        AllowOverride All
        Require all granted
    </Directory>

    ErrorLog \${APACHE_LOG_DIR}/${DOMAIN}-error.log
    CustomLog \${APACHE_LOG_DIR}/${DOMAIN}-access.log combined

    SSLEngine on
    SSLCertificateFile /etc/ssl/certs/${CRT_FILE}
    SSLCertificateKeyFile /etc/ssl/private/${KEY_FILE}

    # Opcional: redirigir HTTP → HTTPS (descomenta si quieres)
    # <IfModule mod_rewrite.c>
    #     RewriteEngine On
    #     RewriteCond %{HTTPS} off
    #     RewriteRule ^ https://%{HTTP_HOST}%{REQUEST_URI} [L,R=301]
    # </IfModule>
</VirtualHost>
</IfModule>"

run "sudo systemctl restart apache2"

# ── BIND9 ─────────────────────────────────────────────────────────────

run "sudo apt install bind9 -y"
run "cd /etc/bind/"
run "sudo nano named.conf.options"
run "sudo nano named.conf.local"

run "sudo mkdir -p zones"
run "sudo cp db.local zones/${FORWARD_DB}"
run "sudo cp db.127 zones/${REVERSE_DB}"

# Forward zone (db.dominio)
run_show_paste "zones/${FORWARD_DB}" "\$TTL    604800
@       IN      SOA     ns.${DOMAIN}. root.${DOMAIN}. (
                              2         ; Serial
                         604800         ; Refresh
                          86400         ; Retry
                        2419200         ; Expire
                         604800 )       ; Negative Cache TTL
;
@       IN      NS      ns.${DOMAIN}.
ns      IN      A       ${SERVER_IP}
@       IN      A       ${SERVER_IP}
www     IN      A       ${SERVER_IP}"

# Reverse zone
run_show_paste "zones/${REVERSE_DB}" "\$TTL    604800
@       IN      SOA     ns.${DOMAIN}. root.${DOMAIN}. (
                              2         ; Serial
                         604800         ; Refresh
                          86400         ; Retry
                        2419200         ; Expire
                         604800 )       ; Negative Cache TTL
;
@       IN      NS      ns.${DOMAIN}.
$(echo ${SERVER_IP} | awk -F. '{print $4}')     IN      PTR     ${DOMAIN}."

run "sudo systemctl restart bind9"

# ── Revisión final ────────────────────────────────────────────────────

run "cd /etc/apache2/sites-available/"
run "sudo nano ${CONFIG_HTTP}"
run "sudo nano ${CONFIG_SSL}"
run "sudo systemctl restart apache2"

# Netplan (sigue siendo automático)
cat <<EOF | sudo tee /etc/netplan/01-netcfg.yaml >/dev/null
network:
  version: 2
  renderer: networkd
  ethernets:
    ${INTERFACE}:
      dhcp4: no
      addresses: [${SERVER_IP}/24]
      gateway4: ${GATEWAY}
      nameservers:
        addresses: [127.0.0.1]
EOF

run "sudo netplan try"
run "sudo netplan apply"

echo ""
echo "Finalizado. Revisa los logs si algo falla:"
echo "  journalctl -u apache2 -xe"
echo "  journalctl -u bind9 -xe"