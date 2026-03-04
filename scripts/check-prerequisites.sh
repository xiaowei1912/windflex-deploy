#!/usr/bin/env bash
# =============================================================================
# Windflex - Environment Prerequisites Check
# =============================================================================
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

PASS=0
FAIL=0
WARN=0

pass()  { echo -e "  ${GREEN}[PASS]${NC} $*"; PASS=$((PASS+1)); }
fail()  { echo -e "  ${RED}[FAIL]${NC} $*"; FAIL=$((FAIL+1)); }
warn()  { echo -e "  ${YELLOW}[WARN]${NC} $*"; WARN=$((WARN+1)); }

# -------------------------------------------
echo "=== Windflex Prerequisites Check ==="
echo ""

# OS
echo "[1/8] OS version"
if [[ -f /etc/os-release ]]; then
    source /etc/os-release
    if [[ "$ID" == "ubuntu" ]]; then
        pass "Ubuntu ${VERSION_ID}"
    else
        warn "Non-Ubuntu OS detected (${PRETTY_NAME}). Deployment may still work."
    fi
else
    warn "Cannot determine OS version."
fi

# Docker
echo "[2/8] Docker"
if command -v docker &>/dev/null; then
    VER=$(docker --version)
    pass "${VER}"
else
    fail "Docker not found. Install with: curl -fsSL https://get.docker.com | sh"
fi

# Docker Compose (v2 plugin or standalone)
echo "[3/8] Docker Compose"
if docker compose version &>/dev/null 2>&1; then
    VER=$(docker compose version)
    pass "docker compose (v2): ${VER}"
elif command -v docker-compose &>/dev/null; then
    VER=$(docker-compose --version)
    pass "docker-compose (v1): ${VER}"
else
    fail "Docker Compose not found. Install with: apt-get install docker-compose-plugin"
fi

# Git
echo "[4/8] Git"
if command -v git &>/dev/null; then
    pass "$(git --version)"
else
    fail "Git not found. Install with: apt-get install git"
fi

# curl
echo "[5/8] curl"
if command -v curl &>/dev/null; then
    pass "curl found"
else
    warn "curl not found. Install with: apt-get install curl"
fi

# Serial device
echo "[6/8] Serial device (optional: ${SERIAL_DEVICE:-/dev/ttyUSB0})"
SERIAL=${SERIAL_DEVICE:-/dev/ttyUSB0}
if [[ -e "$SERIAL" ]]; then
    pass "Serial device $SERIAL exists"
else
    warn "Serial device $SERIAL not found. If using serial communication, connect the device."
fi

# ADB (optional)
echo "[7/8] ADB (optional)"
if command -v adb &>/dev/null; then
    pass "adb found: $(adb --version | head -1)"
else
    warn "adb not found. ADB features will be unavailable. Install: apt-get install android-tools-adb"
fi

# SSH keys
echo "[8/8] SSH key"
SSH_KEY=${BOARD_SSH_KEY_PATH:-/root/.ssh/id_rsa}
if [[ -f "$SSH_KEY" ]]; then
    pass "SSH private key found: $SSH_KEY"
else
    warn "SSH key $SSH_KEY not found. Generate with: ssh-keygen -t rsa -b 4096 -f $SSH_KEY -N ''"
fi

# -------------------------------------------
echo ""
echo "=== Summary ==="
echo -e "  ${GREEN}PASS: ${PASS}${NC}  ${YELLOW}WARN: ${WARN}${NC}  ${RED}FAIL: ${FAIL}${NC}"
echo ""

if [[ $FAIL -gt 0 ]]; then
    echo -e "${RED}Prerequisites check FAILED. Fix the above issues before deploying.${NC}"
    exit 1
else
    echo -e "${GREEN}All required prerequisites are satisfied.${NC}"
    exit 0
fi
