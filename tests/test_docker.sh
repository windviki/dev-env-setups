#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
LOG_DIR="${PROJECT_DIR}/logs"
IMAGE_NAME="dev-env-test:$(date +%Y%m%d%H%M%S)"

mkdir -p "$LOG_DIR"
cd "$PROJECT_DIR"

echo "=== dev-env-setups Docker Integration Test ==="
echo "[1/3] Generating Dockerfile..."
bash setup.sh --cn --cn-github-proxy "${GITHUB_PROXY:-direct}" --docker --base-image ubuntu:22.04 > "${LOG_DIR}/Dockerfile.generated"

echo "[2/3] Building ${IMAGE_NAME}..."
docker build --progress=plain -t "${IMAGE_NAME}" -f "${LOG_DIR}/Dockerfile.generated" "$PROJECT_DIR" 2>&1 | tee "${LOG_DIR}/docker-build-$(date +%Y%m%d).log"

echo "[3/3] Verifying every module as devuser..."
TEST_DIR="${SCRIPT_DIR}"
if command -v cygpath >/dev/null 2>&1; then
    TEST_DIR=$(cygpath -w "$TEST_DIR")
fi
MSYS_NO_PATHCONV=1 docker run --rm -v "${TEST_DIR}:/tests:ro" "${IMAGE_NAME}" bash /tests/verify_linux.sh

echo "Docker integration test passed: ${IMAGE_NAME}"
echo "Cleanup: docker rmi ${IMAGE_NAME}"
