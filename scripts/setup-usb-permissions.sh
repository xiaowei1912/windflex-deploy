#!/usr/bin/env bash
# =============================================================================
# Windflex - USB / Serial / ADB device permission setup
# Run as root or with sudo.
# =============================================================================
set -euo pipefail

RULES_FILE="/etc/udev/rules.d/99-windflex.rules"

echo "=== Windflex USB Permission Setup ==="

# Ensure we are root
if [[ $EUID -ne 0 ]]; then
    echo "This script must be run as root (sudo $0)"
    exit 1
fi

# Write udev rules
cat > "$RULES_FILE" <<'EOF'
# Windflex USB device rules

# USB serial adapters (CP210x, FTDI, CH340, etc.)
SUBSYSTEM=="tty", ATTRS{idVendor}=="10c4", ATTRS{idProduct}=="ea60", MODE="0666", GROUP="dialout"  # CP2102
SUBSYSTEM=="tty", ATTRS{idVendor}=="0403", MODE="0666", GROUP="dialout"  # FTDI
SUBSYSTEM=="tty", ATTRS{idVendor}=="1a86", MODE="0666", GROUP="dialout"  # CH340
SUBSYSTEM=="tty", ATTRS{idVendor}=="067b", MODE="0666", GROUP="dialout"  # Prolific PL2303

# Generic USB serial fallback
KERNEL=="ttyUSB[0-9]*", MODE="0666", GROUP="dialout"
KERNEL=="ttyACM[0-9]*", MODE="0666", GROUP="dialout"

# ADB / Android devices
SUBSYSTEM=="usb", ATTR{idVendor}=="18d1", MODE="0666", GROUP="plugdev"  # Google
SUBSYSTEM=="usb", ATTR{idVendor}=="04e8", MODE="0666", GROUP="plugdev"  # Samsung
SUBSYSTEM=="usb", ATTR{idVendor}=="12d1", MODE="0666", GROUP="plugdev"  # Huawei
SUBSYSTEM=="usb", ATTR{idVendor}=="1ebf", MODE="0666", GROUP="plugdev"  # Generic ADB
EOF

echo "udev rules written to $RULES_FILE"

# Reload udev
udevadm control --reload-rules
udevadm trigger

echo "udev rules reloaded."

# Add current user to dialout and plugdev groups
CURRENT_USER="${SUDO_USER:-$USER}"
usermod -aG dialout "$CURRENT_USER" 2>/dev/null || true
usermod -aG plugdev "$CURRENT_USER" 2>/dev/null || true
echo "User '$CURRENT_USER' added to dialout and plugdev groups."
echo ""
echo "NOTE: Log out and back in for group changes to take effect."
echo "=== USB Permission Setup Complete ==="
