#!/usr/bin/env bash
# =============================================================================
# Windflex - Post-deployment Verification
# Run after deploy.sh to confirm all services are healthy.
# =============================================================================
set -euo pipefail

HARDWARE_PORT="${HARDWARE_SERVICE_PORT:-8000}"
JENKINS_PORT="${JENKINS_HTTP_PORT:-8080}"

GREEN='\033[0;32m'; RED='\033[0;31m'; YELLOW='\033[1;33m'; NC='\033[0m'
PASS=0; FAIL=0

pass() { echo -e "  ${GREEN}[PASS]${NC} $*"; PASS=$((PASS+1)); }
fail() { echo -e "  ${RED}[FAIL]${NC} $*"; FAIL=$((FAIL+1)); }

echo "=== Windflex Deployment Verification ==="
echo ""

# 1. Hardware service health
echo "[1/4] Hardware Service health endpoint"
if curl -sf "http://localhost:${HARDWARE_PORT}/api/v1/health" | grep -q '"ok"'; then
    pass "Hardware Service is healthy"
else
    fail "Hardware Service is not responding at http://localhost:${HARDWARE_PORT}/api/v1/health"
fi

# 2. Power capability
echo "[2/4] Power capability"
POWER=$(curl -sf "http://localhost:${HARDWARE_PORT}/api/v1/power/capability" 2>/dev/null || echo "{}")
if echo "$POWER" | grep -q '"model"'; then
    MODEL=$(echo "$POWER" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('model','unknown'))" 2>/dev/null || echo "unknown")
    pass "Power model: ${MODEL}"
else
    fail "Power capability endpoint did not return expected data"
fi

# 3. Jenkins
echo "[3/4] Jenkins availability"
if curl -sf "http://localhost:${JENKINS_PORT}/login" | grep -qi 'jenkins'; then
    pass "Jenkins is reachable at http://localhost:${JENKINS_PORT}"
else
    fail "Jenkins is not responding at http://localhost:${JENKINS_PORT}"
fi

# 4. Containers running
echo "[4/4] Docker containers"
RUNNING=$(docker ps --filter "name=windflex" --format "{{.Names}}" 2>/dev/null | wc -l)
if [[ $RUNNING -ge 3 ]]; then
    pass "${RUNNING} Windflex containers running"
    docker ps --filter "name=windflex" --format "  {{.Names}}\t{{.Status}}"
else
    fail "Expected ≥3 Windflex containers, found ${RUNNING}"
    docker ps -a --filter "name=windflex" --format "  {{.Names}}\t{{.Status}}"
fi

echo ""
echo "=== Summary: PASS=${PASS}  FAIL=${FAIL} ==="

[[ $FAIL -eq 0 ]] && echo -e "${GREEN}Deployment verified successfully!${NC}" || \
    echo -e "${RED}Some checks failed. Review above and re-run deploy.sh.${NC}"
exit $FAIL
