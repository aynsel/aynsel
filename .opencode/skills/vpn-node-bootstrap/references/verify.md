# Verification checklist

Run after every cutover. Replace placeholders.

## On new node

```bash
systemctl is-active sing-box nginx sshd fail2ban
systemctl is-active tr-exit-failover.timer   # TR only
sing-box check -c /etc/sing-box/config.json
ss -luntp | egrep ':22|:80|:443|:8443|:9090'
curl -sm10 -I "http://DECOY_DOMAIN/"
# REALITY owns public 443 — HTTPS to public IP may fail handshake in curl; that is OK
curl -sk --resolve "DECOY_DOMAIN:8443:127.0.0.1" "https://DECOY_DOMAIN:8443/" | head
fail2ban-client status sshd
fail2ban-client get sshd ignoreip
```

## TR failover

```bash
curl -s -H "Authorization: Bearer ${CLASH_SECRET}" http://127.0.0.1:9090/proxies/exit
cat /run/tr-exit-failover.state   # expect ok
tail -n 20 /var/log/tr-exit-failover.log
```

## E2E from HoAss (expect gwnl exit IP)

```bash
curl -m 25 -s --socks5-hostname 127.0.0.1:11080 https://api.ipify.org; echo
# HTTPS proxy needs user/pass from HoAss config — skip if unknown
getent hosts gwnl.bad.mn
timeout 5 bash -c 'echo >/dev/tcp/gwnl.bad.mn/443' && echo gwnl443_ok
```

## DNS

```bash
dig +short hoass.bad.mn A    # public entry IP from WAN
dig +short aynsel.mooo.com A # TR IP
dig +short gwnl.bad.mn A     # exit IP
```

## Pass criteria

- HoAss proxy exit IP == gwnl public IP (while gwnl up)
- TR `tr-exit-failover.state` == `ok`
- SSH key login works; password auth off
- Home WAN not in fail2ban ban list
- Decoy HTTP on :80 answers (ACME/redirect)
