#!/usr/bin/env bash
# Bootstrap / replace TR bridge host (Rocky/Alma 9 family).
#
# Usage (on the NEW host as root):
#   export DECOY_DOMAIN=aynsel.mooo.com
#   export HOME_WAN_IPS='185.216.63.136'
#   export GWNL_HOST=gwnl.bad.mn
#   export GWNL_UUID=... GWNL_PBK=... GWNL_SID=... GWNL_SNI=gwnl.bad.mn
#   export SSH_PUBKEY='ssh-rsa AAAA... comment'
#   # optional:
#   # export CLASH_SECRET=...          # auto-generated if empty
#   # export INBOUND_UUID=...          # auto if empty
#   # export REALITY_PRIVATE_KEY=...   # auto if empty
#   # export REALITY_PUBLIC_KEY=...    # required in env summary if auto-gen
#   # export REALITY_SHORT_ID=...      # auto if empty
#   # export SKIP_CERT=1               # DNS not ready yet
#   # export SING_BOX_VERSION=1.12.12
#   ./bootstrap-tr.sh /path/to/skill/templates
#
# Templates dir = first arg or ../templates relative to this script.
set -euo pipefail

TEMPLATES="${1:-$(cd "$(dirname "$0")/../templates" && pwd)}"
DECOY_DOMAIN="${DECOY_DOMAIN:?set DECOY_DOMAIN}"
HOME_WAN_IPS="${HOME_WAN_IPS:?set HOME_WAN_IPS (space-separated)}"
GWNL_HOST="${GWNL_HOST:?set GWNL_HOST}"
GWNL_UUID="${GWNL_UUID:?set GWNL_UUID}"
GWNL_PBK="${GWNL_PBK:?set GWNL_PBK}"
GWNL_SID="${GWNL_SID:?set GWNL_SID}"
GWNL_SNI="${GWNL_SNI:-$GWNL_HOST}"
SSH_PUBKEY="${SSH_PUBKEY:?set SSH_PUBKEY}"
SING_BOX_VERSION="${SING_BOX_VERSION:-1.12.12}"
SKIP_CERT="${SKIP_CERT:-0}"

if [[ $(id -u) -ne 0 ]]; then
  echo "run as root" >&2
  exit 1
fi

render() {
  local src="$1" dst="$2"
  local tmp
  tmp="$(mktemp)"
  sed \
    -e "s|__DOMAIN__|${DECOY_DOMAIN}|g" \
    -e "s|__DECOY_DOMAIN__|${DECOY_DOMAIN}|g" \
    -e "s|__HOME_WAN_IPS__|${HOME_WAN_IPS}|g" \
    -e "s|__CLASH_SECRET__|${CLASH_SECRET}|g" \
    -e "s|__INBOUND_UUID__|${INBOUND_UUID}|g" \
    -e "s|__REALITY_PRIVATE_KEY__|${REALITY_PRIVATE_KEY}|g" \
    -e "s|__REALITY_SHORT_ID__|${REALITY_SHORT_ID}|g" \
    -e "s|__GWNL_HOST__|${GWNL_HOST}|g" \
    -e "s|__GWNL_UUID__|${GWNL_UUID}|g" \
    -e "s|__GWNL_PBK__|${GWNL_PBK}|g" \
    -e "s|__GWNL_SID__|${GWNL_SID}|g" \
    -e "s|__GWNL_SNI__|${GWNL_SNI}|g" \
    "$src" >"$tmp"
  install -m "$3" "$tmp" "$dst"
  rm -f "$tmp"
}

echo "==> packages"
dnf -y install epel-release || true
dnf -y install nginx certbot python3-certbot-nginx fail2ban fail2ban-firewalld \
  firewalld curl tar jq python3 policycoreutils-python-utils

systemctl enable --now firewalld
firewall-cmd --permanent --add-service=ssh
firewall-cmd --permanent --add-service=http
firewall-cmd --permanent --add-service=https
firewall-cmd --permanent --add-port=443/udp || true
firewall-cmd --reload

echo "==> swap if needed"
mem_kb=$(awk '/MemTotal/ {print $2}' /proc/meminfo)
if [[ "$mem_kb" -lt 1500000 && ! -f /swapfile ]]; then
  fallocate -l 2G /swapfile || dd if=/dev/zero of=/swapfile bs=1M count=2048
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  grep -q '/swapfile' /etc/fstab || echo '/swapfile swap swap defaults 0 0' >>/etc/fstab
  sysctl -w vm.swappiness=20
  grep -q 'vm.swappiness' /etc/sysctl.conf || echo 'vm.swappiness=20' >>/etc/sysctl.conf
fi

echo "==> sing-box ${SING_BOX_VERSION}"
if [[ ! -x /usr/local/bin/sing-box ]] || ! /usr/local/bin/sing-box version 2>/dev/null | grep -q "$SING_BOX_VERSION"; then
  arch=$(uname -m)
  case "$arch" in
    x86_64) sb_arch=amd64 ;;
    aarch64) sb_arch=arm64 ;;
    *) echo "unsupported arch $arch" >&2; exit 1 ;;
  esac
  tmpd=$(mktemp -d)
  curl -fsSL -o "$tmpd/sb.tar.gz" \
    "https://github.com/SagerNet/sing-box/releases/download/v${SING_BOX_VERSION}/sing-box-${SING_BOX_VERSION}-linux-${sb_arch}.tar.gz"
  tar -C "$tmpd" -xzf "$tmpd/sb.tar.gz"
  install -m 755 "$tmpd"/sing-box-*/sing-box /usr/local/bin/sing-box
  rm -rf "$tmpd"
fi

if [[ ! -f /etc/systemd/system/sing-box.service ]]; then
  cat >/etc/systemd/system/sing-box.service <<'UNIT'
[Unit]
Description=sing-box service
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=/usr/local/bin/sing-box -D /var/lib/sing-box -C /etc/sing-box run
Restart=on-failure
RestartSec=3
LimitNOFILE=1048576
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=true

[Install]
WantedBy=multi-user.target
UNIT
fi
mkdir -p /etc/sing-box /var/lib/sing-box

echo "==> crypto material"
CLASH_SECRET="${CLASH_SECRET:-$(/usr/local/bin/sing-box generate rand 16 --hex)}"
INBOUND_UUID="${INBOUND_UUID:-$(/usr/local/bin/sing-box generate uuid)}"
REALITY_SHORT_ID="${REALITY_SHORT_ID:-$(/usr/local/bin/sing-box generate rand 8 --hex)}"
if [[ -z "${REALITY_PRIVATE_KEY:-}" || -z "${REALITY_PUBLIC_KEY:-}" ]]; then
  mapfile -t kp < <(/usr/local/bin/sing-box generate reality-keypair | awk '{print $2}')
  REALITY_PRIVATE_KEY="${kp[0]}"
  REALITY_PUBLIC_KEY="${kp[1]}"
fi
export CLASH_SECRET INBOUND_UUID REALITY_SHORT_ID REALITY_PRIVATE_KEY REALITY_PUBLIC_KEY

echo "==> decoy site"
mkdir -p /var/www/decoy
install -m 644 "$TEMPLATES/decoy-tr.html" /var/www/decoy/index.html
render "$TEMPLATES/nginx-decoy.conf.tmpl" /etc/nginx/conf.d/decoy.conf 644
# temporary self-signed so nginx can start before LE
if [[ ! -f /etc/letsencrypt/live/${DECOY_DOMAIN}/fullchain.pem ]]; then
  mkdir -p "/etc/letsencrypt/live/${DECOY_DOMAIN}"
  openssl req -x509 -nodes -newkey rsa:2048 -days 3 \
    -keyout "/etc/letsencrypt/live/${DECOY_DOMAIN}/privkey.pem" \
    -out "/etc/letsencrypt/live/${DECOY_DOMAIN}/fullchain.pem" \
    -subj "/CN=${DECOY_DOMAIN}" 2>/dev/null
fi
nginx -t
systemctl enable --now nginx

if [[ "$SKIP_CERT" != "1" ]]; then
  echo "==> certbot (requires public DNS A → this host)"
  certbot --nginx -d "$DECOY_DOMAIN" --non-interactive --agree-tos \
    --register-unsafely-without-email --redirect || {
      echo "WARN: certbot failed — fix DNS and rerun certbot; continuing with temp cert" >&2
    }
  # restore loopback-only SSL server after certbot may rewrite listen
  render "$TEMPLATES/nginx-decoy.conf.tmpl" /etc/nginx/conf.d/decoy.conf 644
  nginx -t && systemctl reload nginx
fi

echo "==> sing-box config"
if [[ -f /etc/sing-box/config.json ]]; then
  cp -a /etc/sing-box/config.json "/etc/sing-box/config.json.bak-$(date +%Y%m%d%H%M%S)"
fi
render "$TEMPLATES/sing-box-tr.json.tmpl" /etc/sing-box/config.json 600
/usr/local/bin/sing-box check -c /etc/sing-box/config.json
systemctl daemon-reload
systemctl enable --now sing-box
systemctl restart sing-box

echo "==> failover watchdog"
render "$TEMPLATES/tr-exit-failover.sh.tmpl" /usr/local/sbin/tr-exit-failover.sh 755
install -m 644 "$TEMPLATES/tr-exit-failover.service" /etc/systemd/system/tr-exit-failover.service
install -m 644 "$TEMPLATES/tr-exit-failover.timer" /etc/systemd/system/tr-exit-failover.timer
touch /var/log/tr-exit-failover.log
systemctl daemon-reload
systemctl enable --now tr-exit-failover.timer

echo "==> ssh pubkey + harden"
mkdir -p /root/.ssh
chmod 700 /root/.ssh
touch /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys
grep -qxF "$SSH_PUBKEY" /root/.ssh/authorized_keys || echo "$SSH_PUBKEY" >>/root/.ssh/authorized_keys
install -m 644 "$TEMPLATES/99-pubkey-only.conf" /etc/ssh/sshd_config.d/99-pubkey-only.conf
# keep a second session open before this if you are on password auth
sshd -t
systemctl reload sshd

echo "==> fail2ban"
mkdir -p /etc/fail2ban/jail.d
render "$TEMPLATES/fail2ban-sshd.local.tmpl" /etc/fail2ban/jail.d/sshd.local 644
systemctl enable --now fail2ban
systemctl restart fail2ban

echo "==> env summaries"
umask 077
cat >/root/reality-bridge.env <<EOF
DECOY_DOMAIN=${DECOY_DOMAIN}
SERVER_IP=$(curl -4 -fsS --max-time 5 https://api.ipify.org || hostname -I | awk '{print $1}')
INBOUND_UUID=${INBOUND_UUID}
REALITY_PUBLIC_KEY=${REALITY_PUBLIC_KEY}
REALITY_SHORT_ID=${REALITY_SHORT_ID}
SNI=${DECOY_DOMAIN}
CLASH_SECRET=${CLASH_SECRET}
GWNL_HOST=${GWNL_HOST}
GWNL_SNI=${GWNL_SNI}
EOF
cat >/root/nekobox-backup.env <<EOF
# Direct TR entry (backup). Keep private.
vless://${INBOUND_UUID}@[SERVER_IP]:443?encryption=none&flow=xtls-rprx-vision&security=reality&sni=${DECOY_DOMAIN}&fp=chrome&pbk=${REALITY_PUBLIC_KEY}&sid=${REALITY_SHORT_ID}&type=tcp#TR-backup
EOF
chmod 600 /root/reality-bridge.env /root/nekobox-backup.env

echo "==> done"
systemctl is-active sing-box nginx fail2ban tr-exit-failover.timer
echo "Client params: /root/reality-bridge.env"
echo "Next: retarget HoAss with scripts/hoass-retarget-tr.sh using these values"
