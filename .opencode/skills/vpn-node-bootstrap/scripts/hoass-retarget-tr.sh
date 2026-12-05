#!/usr/bin/env bash
# Patch HoAss /etc/sing-box/config.json outbound to new TR REALITY params.
# Run ON HoAss as root.
#
#   export TR_SERVER=x.x.x.x
#   export TR_UUID=...
#   export TR_PBK=...
#   export TR_SID=...
#   export TR_SNI=aynsel.mooo.com
#   export OUTBOUND_TAG=tr-reality-out   # optional
#   ./hoass-retarget-tr.sh
set -euo pipefail

TR_SERVER="${TR_SERVER:?}"
TR_UUID="${TR_UUID:?}"
TR_PBK="${TR_PBK:?}"
TR_SID="${TR_SID:?}"
TR_SNI="${TR_SNI:?}"
OUTBOUND_TAG="${OUTBOUND_TAG:-tr-reality-out}"
CFG="${CFG:-/etc/sing-box/config.json}"
SB="${SING_BOX_BIN:-/usr/local/bin/sing-box}"

if [[ $(id -u) -ne 0 ]]; then
  echo "run as root" >&2
  exit 1
fi
[[ -f "$CFG" ]] || { echo "missing $CFG" >&2; exit 1; }

cp -a "$CFG" "${CFG}.bak-$(date +%Y%m%d%H%M%S)"

python3 - "$CFG" "$OUTBOUND_TAG" "$TR_SERVER" "$TR_UUID" "$TR_PBK" "$TR_SID" "$TR_SNI" <<'PY'
import json, sys
path, tag, server, uuid, pbk, sid, sni = sys.argv[1:]
with open(path, encoding="utf-8") as f:
    cfg = json.load(f)
outs = cfg.setdefault("outbounds", [])
target = None
for o in outs:
    if o.get("tag") == tag:
        target = o
        break
if target is None:
    target = {"type": "vless", "tag": tag}
    outs.append(target)
target.update({
    "type": "vless",
    "tag": tag,
    "server": server,
    "server_port": 443,
    "uuid": uuid,
    "flow": "xtls-rprx-vision",
    "tls": {
        "enabled": True,
        "server_name": sni,
        "utls": {"enabled": True, "fingerprint": "chrome"},
        "reality": {"enabled": True, "public_key": pbk, "short_id": sid},
    },
})
with open(path, "w", encoding="utf-8") as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)
    f.write("\n")
print(f"updated outbound {tag} -> {server}")
PY

"$SB" check -c "$CFG"
systemctl restart sing-box
systemctl is-active sing-box
echo "probe exit IP via socks 11080:"
curl -m 25 -s --socks5-hostname 127.0.0.1:11080 https://api.ipify.org || true
echo
