#!/usr/bin/env bash
set -Eeuo pipefail

output_dir="./reports"
run_gpu_test=0
gpu_test_image="nvidia/cuda:12.4.1-base-ubuntu22.04"

usage() {
    cat <<'EOF'
Usage:
  ./scripts/phase3-docker-probe.sh [options]

Options:
  --output-dir <path>     Report output directory (default: ./reports)
  --run-gpu-test          Run the pinned Docker GPU test container
  --gpu-test-image <tag>  Override pinned test image
  -h, --help              Show this help

Description:
  Read-only Phase 3 probe for Docker Engine, Compose v2, and NVIDIA container
  runtime readiness. The GPU test container runs only when --run-gpu-test is set.
EOF
}

fail() {
    printf 'ERROR: %s\n' "$1" >&2
    exit 1
}

require_command() {
    local command_name="$1"
    if ! command -v "$command_name" >/dev/null 2>&1; then
        fail "Required command not found: $command_name"
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
    --output-dir)
        [[ $# -ge 2 ]] || fail "Missing value for --output-dir"
        output_dir="$2"
        shift 2
        ;;
    --run-gpu-test)
        run_gpu_test=1
        shift
        ;;
    --gpu-test-image)
        [[ $# -ge 2 ]] || fail "Missing value for --gpu-test-image"
        gpu_test_image="$2"
        shift 2
        ;;
    -h|--help)
        usage
        exit 0
        ;;
    *)
        fail "Unknown argument: $1"
        ;;
    esac
done

for command_name in date docker grep mkdir systemctl tee; do
    require_command "$command_name"
done

mkdir -p "$output_dir"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
report="$output_dir/phase3-docker-probe-${timestamp}.txt"

exec > >(tee "$report")
exec 2>&1

failed=0

printf '=== Phase 3 Docker probe ===\n'
printf 'Timestamp (UTC): %s\n' "$(date -u --iso-8601=seconds)"
printf 'Pinned GPU test image: %s\n' "$gpu_test_image"

printf '\n=== Docker service state ===\n'
if ! docker_state="$(systemctl is-active docker 2>&1)"; then
    printf '%s\n' "$docker_state"
    printf 'FAIL: docker service is not active\n'
    failed=1
elif [[ "$docker_state" != "active" ]]; then
    printf '%s\n' "$docker_state"
    printf 'FAIL: docker service is not active\n'
    failed=1
else
    printf '%s\n' "$docker_state"
fi

printf '\n=== docker version ===\n'
if ! docker version; then
    printf 'FAIL: docker version failed\n'
    failed=1
fi

printf '\n=== docker compose version ===\n'
if ! docker compose version; then
    printf 'FAIL: docker compose version failed\n'
    failed=1
fi

printf '\n=== Docker daemon endpoint check ===\n'
if ! docker_context_output="$(docker context inspect "$(docker context show)" 2>&1)"; then
    printf '%s\n' "$docker_context_output"
    printf 'FAIL: docker context inspect failed\n'
    failed=1
else
    printf '%s\n' "$docker_context_output"
    if printf '%s\n' "$docker_context_output" | grep -q 'tcp://'; then
        printf 'FAIL: docker context includes tcp:// endpoint\n'
        failed=1
    fi
fi

printf '\n=== Docker runtimes ===\n'
if ! runtimes_output="$(docker info --format '{{json .Runtimes}}' 2>&1)"; then
    printf '%s\n' "$runtimes_output"
    printf 'FAIL: unable to read docker runtimes\n'
    failed=1
else
    printf '%s\n' "$runtimes_output"
    if ! printf '%s\n' "$runtimes_output" | grep -q '"nvidia"'; then
        printf 'FAIL: nvidia runtime not found in docker runtimes\n'
        failed=1
    fi
fi

if [[ "$run_gpu_test" -eq 1 ]]; then
    printf '\n=== GPU container test ===\n'
    if ! docker run --rm --gpus all "$gpu_test_image" nvidia-smi; then
        printf 'FAIL: docker GPU test failed\n'
        failed=1
    fi
else
    printf '\nGPU container test skipped. To run it:\n'
    printf '  ./scripts/phase3-docker-probe.sh --run-gpu-test --output-dir %q\n' "$output_dir"
fi

if [[ "$failed" -ne 0 ]]; then
    printf '\nFAIL: Phase 3 probe checks did not pass.\n'
    printf 'Report written to %s\n' "$report"
    exit 1
fi

printf '\nPASS: Phase 3 probe checks passed.\n'
printf 'Report written to %s\n' "$report"
