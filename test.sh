#!/usr/bin/env bash
# Structural checks: verify TorSetup.sh has GPG key fetch in correct order before running.
SCRIPT="$(dirname "$0")/TorSetup.sh"

pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1" >&2; exit 1; }

if [ ! -f "$SCRIPT" ]; then
    fail "TorSetup.sh not found at $SCRIPT"
fi

gpg_line=$(grep -n "tor-archive-keyring.gpg >/dev/null" "$SCRIPT" | head -1 | cut -d: -f1)
sources_line=$(grep -n "tee -a /etc/apt/sources.list.d/tor.list" "$SCRIPT" | head -1 | cut -d: -f1)

if [ -z "$gpg_line" ]; then
    fail "GPG key fetch not found in TorSetup.sh"
fi
if [ -z "$sources_line" ]; then
    fail "tor.list entry not found in TorSetup.sh"
fi
if [ "$gpg_line" -lt "$sources_line" ]; then
    pass "GPG key fetched (line $gpg_line) before sources added (line $sources_line)"
else
    fail "GPG key fetched (line $gpg_line) AFTER sources added (line $sources_line) — apt update will fail with NO_PUBKEY"
fi

gpg_cmd=$(grep "tor-archive-keyring.gpg >/dev/null" "$SCRIPT")
if echo "$gpg_cmd" | grep -q "sudo tee"; then
    pass "GPG keyring write uses sudo tee"
else
    fail "GPG keyring write missing sudo — write to /usr/share/keyrings/ will fail without root"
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
sudo sed -i 's/#SOCKSPort 9050/SOCKSPort 0.0.0.0:9050/' /etc/tor/torrc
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

