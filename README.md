# aynsel

OpenCode skill for fast rebuild of the HoAss → TR → gwnl chain when a VPS changes.

## OpenCode skill

Path: [`.opencode/skills/vpn-node-bootstrap/`](.opencode/skills/vpn-node-bootstrap/)

Install globally on the machine with OpenCode:

```bash
mkdir -p ~/.config/opencode/skills
cp -a .opencode/skills/vpn-node-bootstrap ~/.config/opencode/skills/
```

Typical prompt to the local model: «новый TR, вот IP/SSH — подними как в skill vpn-node-bootstrap».

Main script on a fresh Rocky/Alma 9 bridge host: `scripts/bootstrap-tr.sh` (see header for required env). Then `scripts/hoass-retarget-tr.sh` on HoAss and `scripts/verify-chain.sh`.

Secrets are not stored in the repo — pull `to-gwnl` / client params from the live old node or `/root/reality-bridge.env`.
