# TorSetup

Sets up a Tor middle relay on Ubuntu or Debian. Handles system updates, installs Tor from the official Tor Project repo, configures the relay, and enables unattended-upgrades so the node stays current automatically.

## What it does

- Updates and upgrades system packages
- Installs Tor from the [Tor Project's official Debian/Ubuntu repo](https://deb.torproject.org/)
- Installs `nyx` for relay monitoring
- Configures `unattended-upgrades` to keep Tor updated automatically
- Configures the relay as a non-exit middle node
- Sets a monthly bandwidth cap (default: 1000 GB)
- Opens `ControlPort 9051` with cookie auth for `nyx`

## Requirements

- Ubuntu 20.04+ or Debian (uses `lsb_release` to detect your codename automatically)
- `sudo` access
- Port 443 open on your firewall/router (used as the ORPort)

## Usage

```bash
sudo bash TorSetup.sh
```

You'll be prompted for:

| Input | Description | Tor requirement |
|---|---|---|
| Nickname | Public relay name | 1–19 alphanumeric characters — script exits immediately if invalid |
| Contact email | Listed in the relay descriptor | Any valid email |
| Monthly bandwidth | GB cap per month | Defaults to 1000 GB if blank |

## Files

| File | Purpose |
|---|---|
| `TorSetup.sh` | Main setup script |
| `test.sh` | Structural checks + simplified setup for test environments |

## Running tests

`test.sh` runs structural checks against `TorSetup.sh` before any packages are installed. The checks require no root and no packages:

```bash
bash test.sh
```

To run only the structural checks and skip the live setup section, exit after the `---` separator line or stop at the first `sudo apt update`.

Example output:

```
PASS: GPG key fetched (line 44) before sources added (line 47)
PASS: GPG keyring write uses sudo tee
PASS: Distro codename uses lsb_release (not hardcoded)
PASS: No conflicting SOCKSPort 0.0.0.0 sed line found
PASS: Nickname validation regex present
PASS: Valid nickname accepted: 'MyRelay'
...
Results: 14 passed, 0 failed.
All structural checks passed.
```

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
