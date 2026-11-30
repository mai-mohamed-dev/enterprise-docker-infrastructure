#!/usr/bin/env bash
# =============================================================================
# DevSecOps Security Scanning with Trivy (Aqua Security)
#
# Low-footprint, multi-folder scanner:
#   1. IaC & Misconfiguration Scan (all Dockerfiles & Compose files dynamically)
#   2. Secret Leak Scan (filesystem & codebase)
#   3. Filesystem & Dependency Scan (Java WAR / libraries in tomcat/)
#   4. Container Image Vulnerability Scan (CVE check on all 5 images)
# =============================================================================
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_ROOT"

# Keep REPORTS_DIR relative so it resolves identically on the VM and inside /workspace
REPORTS_DIR="security-reports"
TRIVY_CACHE_DIR="${TRIVY_CACHE_DIR:-$HOME/.cache/trivy}"

# Reset old reports so disk usage does not grow across runs
rm -rf "$REPORTS_DIR"
mkdir -p "$REPORTS_DIR" "$TRIVY_CACHE_DIR"

# Colors for terminal output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

info() {
    echo -e "\n${BLUE}${BOLD}==>${NC} ${BOLD}$1${NC}"
}

# Wrapper function avoids unbound-variable / word-splitting issues and fixes UID/HOME permissions
run_trivy() {
    if command -v trivy &>/dev/null; then
        trivy "$@" --cache-dir "$TRIVY_CACHE_DIR"
    else
        local docker_gid
        docker_gid=$(stat -c '%g' /var/run/docker.sock)
        docker run --rm \
            --user "$(id -u):$(id -g)" \
            --group-add "$docker_gid" \
            -e HOME=/tmp \
            -v /var/run/docker.sock:/var/run/docker.sock \
            -v "$PROJECT_ROOT:/workspace" \
            -v "$TRIVY_CACHE_DIR:/tmp/.cache/trivy" \
            -w /workspace \
            aquasec/trivy:latest "$@" --cache-dir /tmp/.cache/trivy
    fi
}

echo "============================================================================="
echo "   DevSecOps Pipeline: Vulnerability & Misconfiguration Scan (Trivy)         "
echo "============================================================================="

# -----------------------------------------------------------------------------
# Stage 1: IaC & Misconfiguration Scan (Dynamic across all subfolders)
# Finds every Dockerfile, Dockerfile.*, and docker-compose*.yml/yaml
# -----------------------------------------------------------------------------
info "Stage 1: Scanning IaC & Docker Configurations (All Dockerfiles + Compose)..."
# -----------------------------------------------------------------------------
# Stage 1: IaC & Misconfiguration Scan (Dynamic across all subfolders)
# Finds every Dockerfile, Dockerfile.*, and docker-compose*.yml/yaml
# -----------------------------------------------------------------------------
info "Stage 1: Scanning IaC & Docker Configurations (All Dockerfiles + Compose)..."

IAC_COMBINED="$REPORTS_DIR/iac-misconfig-report.txt"
: > "$IAC_COMBINED"
IAC_FOUND=0

while IFS= read -r -d '' cfg; do
    IAC_FOUND=$((IAC_FOUND + 1))
    clean_path="${cfg#./}"
    safe_name="$(echo "$clean_path" | tr '/.' '__')"
    per_file_report="$REPORTS_DIR/iac-${safe_name}.txt"

    echo -e "${BLUE}--- Scanning Config: ${clean_path} ---${NC}"
    run_trivy config \
        --severity HIGH,CRITICAL \
        --format table \
        --output "$per_file_report" \
        "$clean_path"

    cat "$per_file_report"
    {
        echo "=== $clean_path ==="
        cat "$per_file_report"
        echo ""
    } >> "$IAC_COMBINED"
done < <(find . -maxdepth 4 \( -name "Dockerfile" -o -name "Dockerfile.*" -o -name "docker-compose*.yml" -o -name "docker-compose*.yaml" \) -print0)

if [[ "$IAC_FOUND" -eq 0 ]]; then
    echo -e "${YELLOW}Warning: No Dockerfiles or Compose files found under $PROJECT_ROOT${NC}"
else
    echo -e "${GREEN}✓ IaC scan complete ($IAC_FOUND files). Combined report: $IAC_COMBINED${NC}"
fi

# -----------------------------------------------------------------------------
# Stage 2: Secret & Sensitive Credential Detection
# -----------------------------------------------------------------------------
info "Stage 2: Scanning Filesystem & Codebase for Exposed Secrets..."
SECRET_REPORT="$REPORTS_DIR/secret-scan-report.txt"

run_trivy fs \
    --scanners secret \
    --format table \
    --output "$SECRET_REPORT" \
    .

cat "$SECRET_REPORT"
echo -e "${GREEN}✓ Secret scan complete. Report saved to: $SECRET_REPORT${NC}"

# -----------------------------------------------------------------------------
# Stage 3: Java Application Dependencies & WAR Vulnerabilities (SCA)
# -----------------------------------------------------------------------------
info "Stage 3: Scanning Application Artifacts & Dependencies (SCA)..."
APP_REPORT="$REPORTS_DIR/app-dependency-report.txt"

if [[ -d "tomcat" ]]; then
    run_trivy fs \
        --scanners vuln \
        --severity HIGH,CRITICAL \
        --format table \
        --output "$APP_REPORT" \
        ./tomcat/

    cat "$APP_REPORT"
    echo -e "${GREEN}✓ Dependency SCA scan complete. Report saved to: $APP_REPORT${NC}"
else
    echo -e "${YELLOW}Skipping Stage 3: 'tomcat/' directory not found.${NC}"
fi

# -----------------------------------------------------------------------------
# Stage 4: Container Image Scanning (All 5 Microservices)
# -----------------------------------------------------------------------------
info "Stage 4: Scanning Built Container Images for Operating System CVEs..."

IMAGES=(
    "vprofile/nginx:latest"
    "vprofile/tomcat:latest"
    "vprofile/mariadb:latest"
    "vprofile/memcached:latest"
    "vprofile/rabbitmq:latest"
)

for IMG in "${IMAGES[@]}"; do
    echo -e "\n${BLUE}--- Scanning Image: ${IMG} ---${NC}"
    SAFE_IMG_NAME="$(echo "$IMG" | tr '/:' '_')"
    IMG_REPORT="$REPORTS_DIR/image-${SAFE_IMG_NAME}.txt"

    if run_trivy image \
        --severity HIGH,CRITICAL \
        --ignore-unfixed \
        --format table \
        --output "$IMG_REPORT" \
        "$IMG"; then
        cat "$IMG_REPORT"
    else
        echo -e "${YELLOW}Warning: Image $IMG could not be scanned (build it first with 'docker compose build').${NC}"
    fi
done

echo ""
echo "============================================================================="
echo -e "${GREEN}==> DevSecOps Security Scan Completed Successfully!${NC}"
echo "    All audit reports are available in: ${REPORTS_DIR}/"
echo "============================================================================="