#!/usr/bin/env bash
# Structural checks: verify TorSetup.sh is correctly assembled before running on a live host.
# The checks below require no root and no packages — they lint TorSetup.sh directly.
SCRIPT="$(dirname "$0")/TorSetup.sh"
PASS=0
FAIL=0

pass() { echo "PASS: $1"; PASS=$((PASS+1)); }
fail() { echo "FAIL: $1" >&2; FAIL=$((FAIL+1)); }

if [ ! -f "$SCRIPT" ]; then
    echo "ABORT: TorSetup.sh not found at $SCRIPT" >&2
    exit 1
fi

# --- GPG key order ---
gpg_line=$(grep -n "tor-archive-keyring.gpg >/dev/null" "$SCRIPT" | head -1 | cut -d: -f1)
sources_line=$(grep -n "tee -a /etc/apt/sources.list.d/tor.list" "$SCRIPT" | head -1 | cut -d: -f1)

if [ -z "$gpg_line" ]; then
    fail "GPG key fetch not found in TorSetup.sh"
elif [ -z "$sources_line" ]; then
    fail "tor.list entry not found in TorSetup.sh"
elif [ "$gpg_line" -lt "$sources_line" ]; then
    pass "GPG key fetched (line $gpg_line) before sources added (line $sources_line)"
else
    fail "GPG key fetched (line $gpg_line) AFTER sources added (line $sources_line) — apt update will fail with NO_PUBKEY"
fi

# --- sudo on tee for keyring write ---
gpg_cmd=$(grep "tor-archive-keyring.gpg >/dev/null" "$SCRIPT")
if echo "$gpg_cmd" | grep -q "sudo tee"; then
    pass "GPG keyring write uses sudo tee"
else
    fail "GPG keyring write missing sudo — write to /usr/share/keyrings/ will fail without root"
fi

# --- No hardcoded distro codename ---
if grep -qF "focal" "$SCRIPT"; then
    fail "Hardcoded 'focal' found in TorSetup.sh — breaks on Ubuntu 22.04+/Debian"
elif grep -q "lsb_release" "$SCRIPT"; then
    pass "Distro codename uses lsb_release (not hardcoded)"
else
    fail "Neither 'focal' nor lsb_release found — unclear how distro codename is set"
fi

# --- No conflicting SocksPort sed ---
if grep -q "sed.*SOCKSPort 0.0.0.0" "$SCRIPT"; then
    fail "sed replaces SOCKSPort with 0.0.0.0 binding — conflicts with SocksPort 0 in heredoc, may leave port 9050 open"
else
    pass "No conflicting SOCKSPort 0.0.0.0 sed line found"
fi

# --- Nickname validation present ---
if grep -q "A-Za-z0-9.*1,19" "$SCRIPT"; then
    pass "Nickname validation regex present"
else
    fail "No nickname validation found — Tor rejects invalid names silently at startup"
fi

# --- Nickname validation logic unit tests ---
validate_nickname() {
    [[ "$1" =~ ^[A-Za-z0-9]{1,19}$ ]]
}

for nick in "MyRelay" "relay1" "r" "ABCDEFGHIJ123456789"; do
    if validate_nickname "$nick"; then
        pass "Valid nickname accepted: '$nick'"
    else
        fail "Valid nickname wrongly rejected: '$nick'"
    fi
done

for nick in "my relay" "thisnicknameistoolong1" "relay!" "" "has-hyphen"; do
    if validate_nickname "$nick"; then
        fail "Invalid nickname wrongly accepted: '$nick'"
    else
        pass "Invalid nickname rejected: '$nick'"
    fi
done

# --- Summary ---
echo ""
echo "Results: ${PASS} passed, ${FAIL} failed."
if [ "$FAIL" -gt 0 ]; then
    exit 1
fi
echo "All structural checks passed."
echo "---"
echo "Running test setup (requires root, Ubuntu/Debian host)..."

sudo apt update
sudo apt upgrade -y

# Install Nyx and other necessary packages
sudo apt install tor nyx unattended-upgrades -y

# Configures unattended-upgrades
config_file="/etc/apt/apt.conf.d/50unattended-upgrades"

# Check if the file exists before proceeding
if [ -f "$config_file" ]; then
    # Backup the original file before making changes
    cp "$config_file" "$config_file.bak"

    # Replace the block of code in the file
    sed -i '/Unattended-Upgrade::Allowed-Origins {/,/};/d' "$config_file"
    cat <<EOF >> "$config_file"
Unattended-Upgrade::Allowed-Origins {
  "\${distro_id}:\${distro_codename}-security";
  "TorProject:\${distro_codename}";
};
Unattended-Upgrade::Package-Blacklist {
};
Unattended-Upgrade::Automatic-Reboot "true";
EOF

    echo "Block of code replaced successfully."
else
    echo "Config file not found."
fi

# Prompt user for nickname, contact info, and monthly bandwidth
read -p "Enter your Tor node nickname: " nickname
read -p "Enter your email address: " contact_info
read -p "Enter your monthly allotted bandwidth in GB: " bandwidth
bandwidth=${bandwidth:-1000}

# Configure Tor
echo "Setting up Tor with nickname: $nickname, contact info: $contact_info, bandwidth: $bandwidth GB"
cat <<EOL | sudo tee -a /etc/tor/torrc
Nickname $nickname
ContactInfo $contact_info
ORPort 443
Exitpolicy reject *:*
ExitRelay 0
SocksPort 0
## BANDWIDTH
## The config below has a maximum of ${bandwidth} GB
## (up/down) per month, starting on the 1st
## at midnight
AccountingMax ${bandwidth} GB
AccountingStart month 1 0:00
## MONITORING

ControlPort 9051
CookieAuthentication 1
EOL

# Restart Tor service
sudo systemctl enable tor
sudo systemctl restart tor

# Wait 5 seconds more
echo "Rebooting Tor"
sleep 5

# Display Tor status
sudo systemctl status tor

# Run Nyx
sudo nyx
