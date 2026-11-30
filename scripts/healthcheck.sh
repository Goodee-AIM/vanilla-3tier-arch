#!/usr/bin/env bash

# ================================
# 서비스 정상 동작 검증
# ================================

source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
load_config
require curl
require python3
check_containers
failed=0
for name in "${SERVICES[@]}"; do
    if "${name}_check" >/dev/null 2>&1; then
        info "$name: OK"
    else
        printf '[AIM] %s: FAILED (podman logs %s)\n' "$name" "$name" >&2
        failed=1
    fi
done
exit "$failed"
