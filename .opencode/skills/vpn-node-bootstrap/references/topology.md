# Current inventory (update after every migration)

Last known good (edit in place when IPs/domains change).

## Chain

```text
Client → HoAss hy2:8443/udp → TR REALITY:443/tcp → gwnl REALITY:443/tcp → exit
Failover on TR: selector `exit` = to-gwnl | direct
```

## Hosts

| Role | Host | Public IP | Domain | SSH |
|------|------|-----------|--------|-----|
| entry | HoAss | 185.216.63.136 | hoass.bad.mn | :9862 |
| bridge | tr-vmpico | 82.26.94.197 | aynsel.mooo.com | :22 |
| exit | gwnl | 46.17.103.201 | gwnl.bad.mn | :22 |

LAN: HoAss `192.168.31.16`; desktop `192.168.31.37`; HomeAI `192.168.31.22`.

## Ports by role

**HoAss:** 9862/tcp (ssh), 8443/udp (hy2), 11080 (mixed/socks), 10443 (https proxy).

**TR:** 22/tcp, 80/tcp (ACME), 443/tcp (REALITY), optional 443/udp (legacy hy2). clash_api only `127.0.0.1:9090`. nginx SSL only `127.0.0.1:8443`.

**gwnl:** 22, 21, 80, 443/tcp, 3129 (squid https). x-ui panel localhost only. nginx SSL `127.0.0.1:8443`.

## Key paths

| What | Where |
|------|--------|
| TR sing-box | `/etc/sing-box/config.json` |
| TR reality summary | `/root/reality-bridge.env` |
| TR nekobox backup env | `/root/nekobox-backup.env` |
| TR failover | `/usr/local/sbin/tr-exit-failover.sh` + `tr-exit-failover.timer` |
| HoAss sing-box | `/etc/sing-box/config.json` |
| gwnl x-ui | `/etc/x-ui/x-ui.db` |
| SSH key (desktop) | Flatpak RustConn `.ssh/key` (passphrase-protected) |
| fail2ban TR | `/etc/fail2ban/jail.d/sshd.local` |

## Decoy copy

- TR: Turkish — «Site yapım aşamasında»
- gwnl: Dutch — «Website in ontwikkeling»
