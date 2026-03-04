#!/usr/bin/env bash
# =============================================================================
# Windflex - One-Click Deployment Script
# Usage: sudo ./scripts/deploy.sh [--force]
#        --force: Skip all prompts and deploy (useful for automation)
# =============================================================================
set -euo pipefail

# Record start timestamp for deployment duration reporting
START_TS="$(date +%s)"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

RED='\033[0;31m';  GREEN='\033[0;32m'
YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'

info()    { echo -e "${CYAN}[INFO]${NC} $*"; }
success() { echo -e "${GREEN}[OK]${NC}   $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC} $*"; }
die()     { echo -e "${RED}[ERR]${NC}  $*" >&2; exit 1; }
prompt()  { echo -ne "${CYAN}[?]${NC}   $* "; }

format_duration() {
    local total_seconds=$1
    local hours=$((total_seconds/3600))
    local mins=$(((total_seconds%3600)/60))
    local secs=$((total_seconds%60))
    printf "%02d:%02d:%02d" "$hours" "$mins" "$secs"
}

FORCE_MODE="${1:-}"
if [[ "${FORCE_MODE}" == "-h" ]] || [[ "${FORCE_MODE}" == "--help" ]]; then
    echo "Usage: sudo ./scripts/deploy.sh [--force]"
    echo "  --force: Skip checks and user prompts, deploy directly"
    exit 0
fi

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
WINDFLEX_HOME="${WINDFLEX_HOME:-/opt/windflex}"
SYSTEM_REPO="${SYSTEM_REPO:-https://github.com/xiaowei1912/windflex-system.git}"
SYSTEM_BRANCH="${SYSTEM_BRANCH:-main}"
ENV_FILE="${WINDFLEX_HOME}/.env"

# Determine compose command
if docker compose version &>/dev/null 2>&1; then
    COMPOSE="docker compose"
elif command -v docker-compose &>/dev/null; then
    COMPOSE="docker-compose"
else
    die "Docker Compose not found."
fi

# ---------------------------------------------------------------------------
# Pre-check: Detect if deployment is already running
# ---------------------------------------------------------------------------
echo ""
echo "========================================================"
echo "   Windflex Prototype System - Deployment"
echo "========================================================"
echo ""

info "Checking for concurrent deployments..."
LOCK_FILE="/tmp/windflex_deploy.lock"
if [[ -f "${LOCK_FILE}" ]]; then
    LOCK_PID=$(cat "${LOCK_FILE}" 2>/dev/null || true)
    if kill -0 "${LOCK_PID}" 2>/dev/null; then
        die "Deployment already in progress (PID: ${LOCK_PID}). Please wait or kill that process first."
    else
        rm -f "${LOCK_FILE}"
    fi
fi
echo "$$" > "${LOCK_FILE}"
trap "rm -f '${LOCK_FILE}'" EXIT INT TERM

# Pre-check: Check if containers are already running
WINDFLEX_HOME="${WINDFLEX_HOME:-/opt/windflex}"
COMPOSE_FILE="${WINDFLEX_HOME}/docker-compose.yml"
info "Checking for existing containers..."

if [[ -f "${COMPOSE_FILE}" ]]; then
    # Check if any windflex container is running
    RUNNING=$(docker ps --format '{{.Names}}' 2>/dev/null | grep -c '^windflex-' || true)
    if [[ ${RUNNING} -gt 0 ]]; then
        echo ""
        warn "Found ${RUNNING} existing Windflex container(s) running."
        echo ""
        if [[ "${FORCE_MODE}" != "--force" ]]; then
            echo "Options:"
            echo "  1) Skip deployment and exit"
            echo "  2) Delete containers and redeploy (preserves .env and volumes)"
            echo "  3) Restart existing containers without redeployment"
            echo ""
            prompt "Choose option [1-3]: "
            read -r CHOICE
            case "${CHOICE}" in
                1)
                    info "Skipping deployment."
                    exit 0
                    ;;
                2)
                    info "Removing existing containers..."
                    docker compose -f "${COMPOSE_FILE}" down 2>/dev/null || true
                    success "Containers removed."
                    ;;
                3)
                    info "Restarting existing containers..."
                    docker compose -f "${COMPOSE_FILE}" up -d
                    success "Containers restarted."
                    exit 0
                    ;;
                *)
                    die "Invalid option."
                    ;;
            esac
        else
            info "Force mode: proceeding with fresh deployment (existing containers will be replaced)."
            docker compose -f "${COMPOSE_FILE}" down 2>/dev/null || true
        fi
    fi
fi

success "No conflicts detected. Proceeding with deployment."

# ---------------------------------------------------------------------------
# Step 1: Prerequisites
# ---------------------------------------------------------------------------
info "Step 1/7: Checking prerequisites..."
bash "${SCRIPT_DIR}/check-prerequisites.sh" || die "Prerequisites check failed."
success "Prerequisites OK"

# ---------------------------------------------------------------------------
# Step 2: USB permissions
# ---------------------------------------------------------------------------
info "Step 2/7: Setting up USB permissions..."
if [[ $EUID -eq 0 ]]; then
    bash "${SCRIPT_DIR}/setup-usb-permissions.sh"
else
    warn "Not running as root - skipping USB permission setup. Run manually: sudo ${SCRIPT_DIR}/setup-usb-permissions.sh"
fi
success "USB permissions configured"

# ---------------------------------------------------------------------------
# Step 3: Clone / update windflex-system
# ---------------------------------------------------------------------------
info "Step 3/7: Cloning/updating windflex-system to ${WINDFLEX_HOME}..."
if [[ -d "${WINDFLEX_HOME}/.git" ]]; then
    cd "${WINDFLEX_HOME}"
    git fetch origin
    git checkout "${SYSTEM_BRANCH}"
    git pull origin "${SYSTEM_BRANCH}"
    success "windflex-system updated"
else
    # If a local workspace copy exists (next to this deploy repo), prefer copying it
    LOCAL_WS="$(cd "${REPO_ROOT}/.." && pwd)/windflex-system"
    if [[ -d "${LOCAL_WS}/.git" ]]; then
        info "Found local workspace at ${LOCAL_WS}; copying to ${WINDFLEX_HOME} (preserves local edits)"
        rm -rf "${WINDFLEX_HOME}" || true
        mkdir -p "$(dirname "${WINDFLEX_HOME}")"
        rsync -a --delete "${LOCAL_WS}/" "${WINDFLEX_HOME}/"
        success "Copied local windflex-system to ${WINDFLEX_HOME}"
    else
        mkdir -p "$(dirname "${WINDFLEX_HOME}")"
        git clone --branch "${SYSTEM_BRANCH}" "${SYSTEM_REPO}" "${WINDFLEX_HOME}"
        success "windflex-system cloned to ${WINDFLEX_HOME}"
    fi
fi

cd "${WINDFLEX_HOME}"

# If this deploy package includes helper scripts, copy them into the target
# deployment directory so operators can run them on the server.
if [[ -f "${REPO_ROOT}/scripts/start-services.sh" ]]; then
    mkdir -p "${WINDFLEX_HOME}/scripts"
    cp "${REPO_ROOT}/scripts/start-services.sh" "${WINDFLEX_HOME}/scripts/start-services.sh"
    chmod +x "${WINDFLEX_HOME}/scripts/start-services.sh"
    success "Copied start-services.sh to ${WINDFLEX_HOME}/scripts"
fi

# ---------------------------------------------------------------------------
# Step 4: Configure environment
# ---------------------------------------------------------------------------
info "Step 4/7: Configuring environment..."
if [[ ! -f "${ENV_FILE}" ]]; then
    cp .env.example "${ENV_FILE}"
    echo ""
    warn "Environment file created at ${ENV_FILE}"
    warn "IMPORTANT: Edit this file with your actual settings before continuing!"
    warn "  Required: BOARD_IP, GIT_URL, GIT_USER, GIT_TOKEN"
    echo ""
    read -rp "Press ENTER after editing ${ENV_FILE} to continue, or Ctrl+C to abort... "
else
    success "Existing ${ENV_FILE} found, using it."
fi

# Source env file for validation
set -o allexport
source "${ENV_FILE}"
set +o allexport

# Validate required variables
[[ -n "${BOARD_IP:-}" ]]  || die "BOARD_IP is required in ${ENV_FILE}"
success "Environment configured (BOARD_IP=${BOARD_IP}, POWER_MODEL=${POWER_MODEL:-Non-programmable})"

# ---------------------------------------------------------------------------
# Step 5: Generate SSH key if not present
# ---------------------------------------------------------------------------
info "Step 5/7: Checking SSH key..."
SSH_KEY_PATH="${BOARD_SSH_KEY_PATH:-/root/.ssh/id_rsa}"
if [[ ! -f "${SSH_KEY_PATH}" ]]; then
    info "Generating SSH key at ${SSH_KEY_PATH}..."
    mkdir -p "$(dirname "${SSH_KEY_PATH}")"
    ssh-keygen -t rsa -b 4096 -f "${SSH_KEY_PATH}" -N '' -C "windflex@$(hostname)"
    success "SSH key generated: ${SSH_KEY_PATH}"
    echo ""
    info "Public key to push to the board:"
    cat "${SSH_KEY_PATH}.pub"
    echo ""
    warn "Push this key to the board before running tests!"
    warn "You can use: ssh-copy-id -i ${SSH_KEY_PATH}.pub ${BOARD_SSH_USER:-root}@${BOARD_IP}"
    warn "Or use ADB key push after deployment via the hardware service API."
else
    success "SSH key found: ${SSH_KEY_PATH}"
fi

# ---------------------------------------------------------------------------
# Step 6: Build and start services
# ---------------------------------------------------------------------------
info "Step 6/7: Building Docker images..."
# ${COMPOSE} --env-file "${ENV_FILE}" build --no-cache
${COMPOSE} --env-file "${ENV_FILE}" build

info "Starting services..."
${COMPOSE} --env-file "${ENV_FILE}" up -d

success "All services started"

# ---------------------------------------------------------------------------
# Step 7: Health check
# ---------------------------------------------------------------------------
info "Step 7/7: Verifying deployment..."
sleep 10

HARDWARE_PORT="${HARDWARE_SERVICE_PORT:-8000}"
JENKINS_PORT="${JENKINS_HTTP_PORT:-8080}"

check_service() {
    local name=$1 url=$2
    local retries=12 delay=5
    for ((i=1; i<=retries; i++)); do
        if curl -sf "$url" &>/dev/null; then
            success "$name is reachable at $url"
            return 0
        fi
        echo -e "  Waiting for $name ($i/${retries})..."
        sleep $delay
    done
    warn "$name did not become healthy at $url within timeout"
    return 1
}

check_service "hardware-service" "http://localhost:${HARDWARE_PORT}/api/v1/health"
check_service "Jenkins"          "http://localhost:${JENKINS_PORT}/login"

# ---------------------------------------------------------------------------
echo ""
echo "========================================================"
echo -e "${GREEN}  Windflex deployment complete!${NC}"
echo "========================================================"
echo ""
echo "  Hardware Service API:   http://localhost:${HARDWARE_PORT}/docs"
echo "  Jenkins:                http://localhost:${JENKINS_PORT}"
echo "  Jenkins admin password: check JENKINS_ADMIN_PASSWORD in ${ENV_FILE}"
echo ""
echo "Next steps:"
echo "  1. Push SSH key to the board (see above)"
echo "  2. Open Jenkins and create a pipeline using:"
echo "     ${WINDFLEX_HOME}/jenkins/Jenkinsfile"
echo "  3. Configure GIT_URL to point to your board-test-cases repo"
echo "  4. Run the pipeline!"
echo ""
# Report deployment duration
END_TS="$(date +%s)"
ELAPSED=$((END_TS-START_TS))
ELAPSED_FMT=$(format_duration "$ELAPSED")
echo -e "${GREEN}  Deployment duration:${NC} ${ELAPSED_FMT} (HH:MM:SS)"
echo ""
