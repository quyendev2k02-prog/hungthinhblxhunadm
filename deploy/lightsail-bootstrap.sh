#!/bin/bash
set -euo pipefail
exec > >(tee -a /var/log/htblx-bootstrap.log) 2>&1
umask 077
: "${HTBLX_RELEASE_URL:?Set a temporary private S3 release URL}"
: "${HTBLX_PUBLIC_HOST:?Set the instance public IP}"
: "${HTBLX_SETUP_TOKEN:?Set a random one-time setup code}"
mkdir -p /opt/htblx /var/lib/htblx /etc/htblx
chmod 755 /opt/htblx
curl -fLsS --retry 5 "$HTBLX_RELEASE_URL" -o /opt/htblx/app.tgz
tar -xzf /opt/htblx/app.tgz -C /opt/htblx
rm /opt/htblx/app.tgz
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y nginx python3-venv xz-utils ca-certificates curl
cd /tmp
curl -fLsS https://nodejs.org/dist/latest-v24.x/SHASUMS256.txt -o node-sha.txt
NODEFILE=$(awk '/ node-v24.*-linux-x64.tar.xz$/ {print $2; exit}' node-sha.txt)
test -n "$NODEFILE"
curl -fLsS "https://nodejs.org/dist/latest-v24.x/$NODEFILE" -o "$NODEFILE"
grep " $NODEFILE$" node-sha.txt | sha256sum -c -
tar -xJf "$NODEFILE" --strip-components=1 -C /usr/local
id htblx >/dev/null 2>&1 || useradd --system --home-dir /var/lib/htblx --shell /usr/sbin/nologin htblx
chown -R htblx:htblx /opt/htblx/app /var/lib/htblx
cd /opt/htblx/app
runuser -u htblx -- env PATH=/usr/local/bin:/usr/bin:/bin npm ci --omit=dev --ignore-scripts --no-audit --no-fund
cat >/etc/htblx/app.env <<ENV
NODE_ENV=production
PORT=3000
DATA_DIR=/var/lib/htblx
HTBLX_PUBLIC_HOST=$HTBLX_PUBLIC_HOST
HTBLX_SETUP_TOKEN=$HTBLX_SETUP_TOKEN
ENV
chmod 600 /etc/htblx/app.env
cat >/etc/systemd/system/htblx.service <<'UNIT'
[Unit]
Description=Hung Thinh BLX
After=network-online.target
[Service]
Type=simple
User=htblx
Group=htblx
WorkingDirectory=/opt/htblx/app
EnvironmentFile=/etc/htblx/app.env
ExecStart=/usr/local/bin/node server.mjs
Restart=on-failure
RestartSec=5
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ReadWritePaths=/var/lib/htblx
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now htblx
mkdir -p /var/www/acme
chmod 755 /var/www/acme
chmod 755 /var/www
rm -f /etc/nginx/sites-enabled/default
cat >/etc/nginx/sites-available/htblx <<NGINX
server {
 listen 80 default_server;
 server_name $HTBLX_PUBLIC_HOST;
 location /.well-known/acme-challenge/ { root /var/www/acme; }
 location / { return 301 https://\$host\$request_uri; }
}
NGINX
ln -sf /etc/nginx/sites-available/htblx /etc/nginx/sites-enabled/htblx
nginx -t
systemctl enable --now nginx
systemctl reload nginx
python3 -m venv /opt/certbot
/opt/certbot/bin/pip install 'certbot>=5.4,<7'
for attempt in $(seq 1 12); do
 if /opt/certbot/bin/certbot certonly --non-interactive --agree-tos --register-unsafely-without-email --preferred-profile shortlived --webroot --webroot-path /var/www/acme --ip-address $HTBLX_PUBLIC_HOST --cert-name htblx-ip; then break; fi
 sleep 30
done
test -s /etc/letsencrypt/live/htblx-ip/fullchain.pem
cat >>/etc/nginx/sites-available/htblx <<NGINX
server {
 listen 443 ssl default_server;
 server_name $HTBLX_PUBLIC_HOST;
 ssl_certificate /etc/letsencrypt/live/htblx-ip/fullchain.pem;
 ssl_certificate_key /etc/letsencrypt/live/htblx-ip/privkey.pem;
 ssl_protocols TLSv1.2 TLSv1.3;
 client_max_body_size 205m;
 add_header Strict-Transport-Security "max-age=86400" always;
 location / {
  proxy_pass http://127.0.0.1:3000;
  proxy_http_version 1.1;
  proxy_set_header Host \$http_host;
  proxy_set_header X-Real-IP \$remote_addr;
  proxy_set_header X-Forwarded-Proto https;
  proxy_read_timeout 180s;
 }
}
NGINX
nginx -t && systemctl reload nginx
cat >/etc/systemd/system/htblx-cert-renew.service <<'UNIT'
[Unit]
Description=Renew HTBLX IP TLS certificate
[Service]
Type=oneshot
ExecStart=/opt/certbot/bin/certbot renew --quiet --deploy-hook "systemctl reload nginx"
UNIT
cat >/etc/systemd/system/htblx-cert-renew.timer <<'UNIT'
[Unit]
Description=Renew short lived IP certificate
[Timer]
OnBootSec=10min
OnUnitActiveSec=6h
Persistent=true
[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now htblx-cert-renew.timer
curl -fsS http://127.0.0.1:3000/api/status
echo HTBLX_READY
