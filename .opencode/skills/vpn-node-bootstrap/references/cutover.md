# Zero-downtime cutover

## Replace TR (bridge)

1. Build new TR fully (decoy + LE + REALITY inbound + to-gwnl + failover).
2. Keep **old TR** serving HoAss until step 5 passes.
3. Update HoAss `tr-reality-out` → new TR params; `sing-box check`; restart sing-box on HoAss.
4. Verify exit IP via HoAss proxies = gwnl public IP.
5. Spot-check NekoBox / phone if used.
6. Update DNS if domain moved (often same domain, new A).
7. Decommission old TR listeners; revoke old inbound UUID only after no clients left.
8. Patch fail2ban `ignoreip` with current home WAN.

## Replace gwnl (exit)

1. New gwnl REALITY + decoy ready **before** touching TR.
2. On TR: change outbound `to-gwnl` only (server/pbk/sid/sni/uuid); keep selector + timer.
3. Confirm `/run/tr-exit-failover.state` = `ok` and Clash `exit` = `to-gwnl`.
4. Verify exit IP from HoAss.
5. Then shut old gwnl.

Wrong order (kill old exit before TR retarget) → traffic falls to Turkey `direct` or breaks.

## Replace HoAss (entry)

1. New HoAss with outbound already pointing at **current** TR.
2. MikroTik DNAT / public DNS cutover.
3. Clients: update hy2 host if IP/domain changed.
4. Do **not** put LAN IP into WAN DNS for `hoass.bad.mn`.

## SNI / decoy changes

Changing REALITY handshake SNI or destination invalidates client configs. Order:

1. New decoy listening on loopback `:8443`
2. Server REALITY `handshake` + `server_name` updated
3. All clients / upstream outbounds updated
4. Only then remove old handshake target

## SSH pubkey cutover

1. Install pubkey in `authorized_keys`
2. Test **second** session with key before disabling password
3. Drop-ins: `PermitRootLogin prohibit-password`, `PasswordAuthentication no`, `AuthenticationMethods publickey`
4. fail2ban `ignoreip` for home WAN
