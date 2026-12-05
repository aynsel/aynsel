#!/usr/bin/env bash
# Quick health checks. Run pieces on the appropriate host.
#   ROLE=tr|hoass|dns EXPECT_EXIT=46.17.103.201 ./verify-chain.sh
set -euo pipefail
ROLE="${ROLE:-tr}"
EXPECT_EXIT="${EXPECT_EXIT:-46.17.103.201}"
DECOY_DOMAIN="${DECOY_DOMAIN:-aynsel.mooo.com}"

ok=0
fail=0
check() {
  local name="$1"; shift
  if "$@"; then
    echo "OK  $name"
    ok=$((ok + 1))
  else
    echo "FAIL $name"
    fail=$((fail + 1))
  fi
}

case "$ROLE" in
  tr)
    check sing-box systemctl is-active --quiet sing-box
    check nginx systemctl is-active --quiet nginx
    check fail2ban systemctl is-active --quiet fail2ban
    check failover-timer systemctl is-active --quiet tr-exit-failover.timer
    check sing-box-config /usr/local/bin/sing-box check -c /etc/sing-box/config.json
    check state-ok bash -c '[[ "$(cat /run/tr-exit-failover.state 2>/dev/null)" == ok ]]'
    check decoy-http bash -c "curl -sm10 -o /dev/null -w '%{http_code}' http://${DECOY_DOMAIN}/ | grep -Eq '200|301|302'"
    ;;
  hoass)
    check sing-box systemctl is-active --quiet sing-box
    ip=$(curl -m 25 -s --socks5-hostname 127.0.0.1:11080 https://api.ipify.org || true)
    echo "exit_ip=${ip}"
    check exit-ip bash -c "[[ \"$ip\" == \"$EXPECT_EXIT\" ]]"
    ;;
  dns)
    check hoass-dns bash -c '[[ -n "$(dig +short hoass.bad.mn A)" ]]'
    check tr-dns bash -c "[[ -n \"\$(dig +short ${DECOY_DOMAIN} A)\" ]]"
    check gwnl-dns bash -c '[[ -n "$(dig +short gwnl.bad.mn A)" ]]'
    ;;
  *)
    echo "ROLE=tr|hoass|dns" >&2
    exit 2
    ;;
esac

echo "summary ok=$ok fail=$fail"
[[ "$fail" -eq 0 ]]
