# TorSetup

Sets up a Tor middle relay on Ubuntu. Handles system updates, installs Tor from the official Tor Project repo, configures the relay, and enables unattended-upgrades so the node stays current automatically.

## What it does

- Updates and upgrades system packages
- Installs Tor from the [Tor Project's official Debian/Ubuntu repo](https://deb.torproject.org/)
- Installs `nyx` for relay monitoring
- Configures `unattended-upgrades` to keep Tor updated automatically
- Configures the relay as a non-exit middle node
- Sets a monthly bandwidth cap (default: 1000 GB)
- Opens `ControlPort 9051` with cookie auth for `nyx`

## Requirements

- Ubuntu 20.04 (Focal) — see [Known Limitations](#known-limitations)
- `sudo` access
- Port 443 open on your firewall/router (used as the ORPort)

## Usage

```bash
sudo bash TorSetup.sh
```

You'll be prompted for:

| Input | Description | Tor requirement |
|---|---|---|
| Nickname | Public relay name | 1–19 alphanumeric characters |
| Contact email | Listed in the relay descriptor | Any valid email |
| Monthly bandwidth | GB cap per month | Defaults to 1000 GB if blank |

## Files

| File | Purpose |
|---|---|
| `TorSetup.sh` | Main setup script |
| `test.sh` | Structural checks + simplified setup for test environments |

## Running tests

`test.sh` validates that `TorSetup.sh` is structurally correct (GPG key order, sudo usage) before running. On a real Ubuntu host with `sudo`:

```bash
sudo bash test.sh
```

To run only the structural checks (no root needed, no packages installed):

```bash
bash -c '
SCRIPT="./TorSetup.sh"
gpg_line=$(grep -n "tor-archive-keyring.gpg >/dev/null" "$SCRIPT" | head -1 | cut -d: -f1)
sources_line=$(grep -n "tee -a /etc/apt/sources.list.d/tor.list" "$SCRIPT" | head -1 | cut -d: -f1)
[ "$gpg_line" -lt "$sources_line" ] && echo PASS || echo FAIL
'
```

## Known limitations

- Hardcoded to Ubuntu 20.04 (`focal`) in the Tor Project sources entry. Will fail on 22.04+. Fix: replace `focal` in `TorSetup.sh` line 47 with `$(lsb_release -cs)`.
- No validation on the relay nickname — Tor will reject names outside `[A-Za-z0-9]{1,19}` at startup without a clear error.

## After setup

Monitor the relay with:

```bash
sudo nyx
```

Check Tor logs:

```bash
sudo journalctl -u tor --follow
```

The relay typically takes 1–8 hours to appear in the consensus and start carrying traffic.
