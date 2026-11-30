#!/usr/bin/env bash

# ========================
# OCI 이미지 빌드 
# ========================

source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
load_config
missing=0
if [[ ${1:-} == --missing ]]; then missing=1; shift; fi
targets=("${SERVICES[@]}")
if (( $# )); then targets=("$@"); fi
for name in "${targets[@]}"; do
    case "$name" in mysql|mlflow|serving|fastapi|nginx) ;; *) die "Unknown service: $name" ;; esac
    [[ -f Containerfile.$name ]] || die "Missing Containerfile.$name"
done
for name in "${targets[@]}"; do
    if [[ $missing == 1 ]] && podman image exists "$(image "$name")"; then
        info "Reusing $(image "$name")"
    else
        info "Building $(image "$name")"
        podman build -f "Containerfile.$name" -t "$(image "$name")" .
    fi
done
