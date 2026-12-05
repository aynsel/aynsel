---
name: vpn-node-bootstrap
description: >-
  Provision or replace a node in the HoAss→TR→gwnl anti-censorship chain
  (sing-box REALITY/hy2, nginx decoy, fail2ban, SSH pubkey-only, TR exit failover).
  Use when the user asks to set up a new VPS, migrate TR/gwnl/HoAss, rebuild a bridge,
  cut over domains, or quickly configure a replacement server after IP/host change.
---

# VPN node bootstrap (HoAss → TR → gwnl)

Local OpenCode skill. Goal: on a **fresh or replacement** host, bring up the correct role fast, then retarget neighbors with **zero-downtime order**.

## When to use

- New VPS / IP change for **TR** (most common), **gwnl**, or **HoAss**
- «подними как было», «переезд сервера», «настрой bridge/exit/entry»
- Re-issue REALITY params and update client/NekoBox links

## Hard rules

1. **Never invent** REALITY private keys, UUIDs, shortIds, hy2 passwords, clash secrets, SSH keys. Read from the **old live node** or ask the user for an env file path.
2. **Do not paste secrets** into chat logs if avoidable — write them only into remote files with `0600`.
3. Prefer **scripts in `scripts/`** over ad-hoc shell. Dry-run mentally: packages → DNS → cert → decoy → sing-box → firewall → SSH harden → failover → neighbor retarget → verify exit IP.
4. **Do not** reintroduce: plaintext VLESS `:18030`, public x-ui panel, wide firewall `1024-65535`, nginx on public `:443` when REALITY owns it.
5. Close RustConn / GUI SSH clients before rewriting their configs (they overwrite open DBs).
6. After pubkey-only SSH: add home WAN IP to fail2ban `ignoreip` **before** stress-testing logins.

## Role picker

Ask once if unclear: which role is the new host?

| Role | Job | Primary stack |
|------|-----|----------------|
| **tr** | Bridge: REALITY in → gwnl REALITY out + failover to direct | sing-box, nginx decoy, fail2ban, `tr-exit-failover` |
| **gwnl** | Exit: REALITY + decoy; optional squid | x-ui/xray or sing-box, nginx decoy |
| **hoass** | Entry: hy2/mixed → TR REALITY | sing-box (x-ui disabled) |

Default if user says «новый сервер» without role: **tr**.

Read `references/topology.md` for current inventory (IPs/domains/ports). Update that file after a successful migration.

## Preconditions (collect before touching the new host)

From user or old server:

- New host: IP, SSH user/port, temporary password or key
- Role domain (TR: `aynsel.mooo.com`, gwnl: `gwnl.bad.mn`, HoAss: `hoass.bad.mn`)
- For **tr**: copy from old TR `/etc/sing-box/config.json` outbound `to-gwnl` (uuid/pbk/sid/sni) and from `/root/reality-bridge.env` if present
- For neighbors: SSH path to HoAss (and gwnl if changing exit)
- Home WAN IP(s) for fail2ban `ignoreip`

Generate **new** TR inbound REALITY keypair on the new host (`sing-box generate reality-keypair`); do not reuse old private_key across hosts unless explicitly migrating the same identity.

## Fast path: replace TR

1. SSH to new host (password OK only for bootstrap).
2. Run `scripts/bootstrap-tr.sh` with env file (see script header). It:
   - swap (if RAM < 1.5G), packages, firewalld ports
   - nginx decoy on `127.0.0.1:8443` + ACME on `:80`
   - sing-box REALITY inbound `:443` + `to-gwnl` + selector `exit` + clash_api `127.0.0.1:9090`
   - failover timer 20s
   - fail2ban + SSH pubkey-only + `ignoreip`
3. Point DNS A record of decoy domain → new IP; wait until public resolution matches; certbot if script deferred LE.
4. Write `/root/reality-bridge.env` (pbk, sid, uuid, sni, server IP) `0600`.
5. Retarget HoAss outbound `tr-reality-out` → new IP/pbk/sid/uuid/sni (`scripts/hoass-retarget-tr.sh` or manual edit + `sing-box check` + restart).
6. Verify: from HoAss, SOCKS/HTTPS exit IP must be gwnl (`46.17.103.201` while gwnl healthy). See `references/verify.md`.
7. Re-issue NekoBox direct-TR REALITY URI from `/root/nekobox-backup.env`.
8. Only then decommission old TR (keep old host up until verify passes).
9. Update `references/topology.md`.

Cutover details: `references/cutover.md`.

## Fast path: replace gwnl (exit)

1. Provision decoy + LE for `gwnl.bad.mn` (locale: Dutch under-construction).
2. Create REALITY inbound (x-ui or sing-box) handshake → `127.0.0.1:8443`, public `:443`.
3. **First** update TR outbound `to-gwnl` (server/pbk/sid/sni/uuid), keep failover timer on.
4. Verify exit IP via HoAss proxies.
5. Then stop old gwnl listeners / release old VPS.
6. Do not share gwnl direct client URI widely.

## Fast path: replace HoAss (entry)

1. sing-box: hy2 `:8443/udp` + mixed `:11080` + HTTPS proxy `:10443`; LE for `hoass.bad.mn`.
2. Outbound `tr-reality-out` to current TR REALITY params.
3. Route: LAN / `.ru` / geoip-ru → direct; else → TR.
4. Disable x-ui if present; keep MikroTik DNAT `8443/udp` → HoAss LAN IP.
5. Client DNS: WAN must resolve `hoass.bad.mn` to **public** IP, not LAN.

## Templates & scripts

| Path | Purpose |
|------|---------|
| `scripts/bootstrap-tr.sh` | Idempotent TR host bootstrap |
| `scripts/hoass-retarget-tr.sh` | Patch HoAss sing-box outbound to new TR |
| `scripts/verify-chain.sh` | Post-cutover checks |
| `scripts/gen-reality.sh` | Print new reality-keypair + uuid + short_id |
| `templates/*` | nginx, decoy HTML, fail2ban, failover units, sing-box TR skeleton |

Paths in this skill are relative to the skill directory (folder containing this `SKILL.md`).

## Install for OpenCode

Project (this repo):

```text
.opencode/skills/vpn-node-bootstrap/
```

Global (local model machine):

```bash
mkdir -p ~/.config/opencode/skills
cp -a .opencode/skills/vpn-node-bootstrap ~/.config/opencode/skills/
```

OpenCode also discovers `~/.agents/skills` and `.agents/skills`.

## Agent communication style

Match the user: short Russian, no fluff, concrete commands, no secret dumps in the final summary — only «где лежит» paths and verify results (exit IP, service active).
