#!/usr/bin/env bash
# =============================================================================
# Phase 2: Application Containerization
# Builds all images and brings up the full multi-container stack.
# Run from the project root (where docker-compose.yml lives).
# =============================================================================
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"   #/home/vagrant
cd "$PROJECT_ROOT"

# ---------------------------------------------------------------------------
# 1. Validate required secret files are present before building
# ---------------------------------------------------------------------------
echo "==> Checking secret files..."
SECRETS_DIR="$PROJECT_ROOT/secrets"
for secret in DB_ROOT_PASS.txt APP_DB_PASS.txt rabbitmq_password.txt; do
    if [[ ! -f "$SECRETS_DIR/$secret" ]]; then
        echo "ERROR: Missing secret file: $SECRETS_DIR/$secret"
        echo "       Create it with the appropriate password and re-run."
        exit 1
    fi
done
echo "    All secrets present."

# ---------------------------------------------------------------------------
# 2. (Optional) Pull base images to warm the local cache
# ---------------------------------------------------------------------------
echo "==> Pulling base images..."
sudo docker pull nginx:1.27-alpine
sudo docker pull tomcat:9-jdk11-temurin
sudo docker pull mariadb:10.11
sudo docker pull memcached:1.6-alpine
sudo docker pull rabbitmq:3.13-management-alpine

# ---------------------------------------------------------------------------
# 3. Validate the Compose file
# ---------------------------------------------------------------------------
echo "==> Validating docker-compose.yml..."
sudo docker compose config --quiet
echo "    docker-compose.yml is valid."

# ---------------------------------------------------------------------------
# 4. Build all custom images
# ---------------------------------------------------------------------------
echo "==> Building all service images..."
sudo docker compose build --pull --no-cache

# ---------------------------------------------------------------------------
# 5. Start the stack in detached mode
# ---------------------------------------------------------------------------
echo "==> Starting the stack..."
docker compose up -d

# ---------------------------------------------------------------------------
# 6. Wait for all containers to become healthy
# ---------------------------------------------------------------------------
echo "==> Waiting for all services to become healthy (up to 3 minutes)..."
TIMEOUT=180
ELAPSED=0
while true; do
    UNHEALTHY=$(docker compose ps --format json \
        | python3 -c "
import sys, json
data = sys.stdin.read().strip()
# docker compose ps --format json may output one JSON object per line
lines = [l for l in data.splitlines() if l.strip()]
unhealthy = []
for line in lines:
    svc = json.loads(line)
    state = svc.get('Health', svc.get('State', ''))
    if state not in ('healthy', 'running', ''):
        unhealthy.append(svc.get('Service', 'unknown'))
print('\n'.join(unhealthy))
" 2>/dev/null || echo "")

    if [[ -z "$UNHEALTHY" ]]; then
        echo "    All services are healthy."
        break
    fi

    if (( ELAPSED >= TIMEOUT )); then
        echo "ERROR: Timed out waiting for healthy services. Unhealthy: $UNHEALTHY"
        docker compose ps
        exit 1
    fi

    echo "    Still waiting... ($ELAPSED s elapsed) Pending: $UNHEALTHY"
    sleep 10
    ELAPSED=$((ELAPSED + 10))
done

# ---------------------------------------------------------------------------
# 7. Print a final status summary
# ---------------------------------------------------------------------------
echo ""
echo "==> Stack status:"
docker compose ps

echo ""
echo "==> Application is accessible at: http://localhost"
echo "==> Done."
