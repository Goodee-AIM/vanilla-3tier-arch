#!/usr/bin/env bash

# ==========================
# 공통 함수 및 환경변수 처리 
# ==========================
 
set -euo pipefail
umask 077
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
cd "$ROOT"

SERVICES=(mysql mlflow serving fastapi nginx)
VOLUMES=(aim-dev-mysql-data aim-dev-mlflow-data aim-dev-storage aim-dev-manual-inputs)
LABEL=io.aim.project

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
info() { printf '[AIM] %s\n' "$*"; }
require() { command -v "$1" >/dev/null || die "Missing command: $1"; }

# Parse literal values, never execute .env as shell code. Only known keys allowed.
read_config() {
    local line key value
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%$'\r'}
        [[ -z $line || $line == \#* ]] && continue
        [[ $line == *=* ]] || die "Invalid environment file: $1"
        key=${line%%=*}; value=${line#*=}
        case "$key" in
            IMAGE_PREFIX|IMAGE_TAG|NETWORK_NAME|NETWORK_SUBNET|NETWORK_GATEWAY|REUSE_EXISTING_VOLUMES|BIND_ADDRESS|NGINX_PORT|FASTAPI_PORT|SERVING_PORT|MLFLOW_PORT|DB_HOST|DB_PORT|DB_NAME|DB_USER|DB_PASSWORD|MYSQL_ROOT_PASSWORD|DB_SSL_ENABLED|DB_SSL_CA|STORAGE_BACKEND|LOCAL_STORAGE_ROOT|MANUAL_INPUT_ROOT|MANUAL_INPUT_QUOTA_MB|MLFLOW_TRACKING_URI|MODEL_NAME|MODEL_ALIAS|MODEL_BUNDLE_DIR|AUTO_REGISTER_MODEL|SERVING_URL|PREDICTION_MODEL_NAME|PREDICTION_API_ENABLED|PREDICTION_API_TOKEN|AUTO_PREDICTION_ENABLED|AUTO_PREDICTION_ORIGIN|MONITORING_INFERENCE_ENABLED|MONITORING_ALERT_WORKER_ENABLED|HISTORICAL_REINFER_ENABLED)
                printf -v "$key" '%s' "$value"
                ;;
            *) die "Unknown setting: $key (in $1)" ;;
        esac
    done < "$1"
}

load_config() {
    [[ -f .env.example && -f .env ]] || die 'Run bash scripts/init.sh first.'
    read_config .env.example
    read_config .env
    AUTO_PREDICTION_ORIGIN=${AUTO_PREDICTION_ORIGIN:-https://localhost:$NGINX_PORT}
    [[ $BIND_ADDRESS == 127.0.0.1 ]] || die 'This local demo only supports loopback binding.'
    [[ $DB_HOST == mysql && $DB_PORT == 3306 && $DB_SSL_ENABLED == 1 && $DB_SSL_CA == /etc/mysql/certs/ca.pem ]] || die 'Invalid standalone MySQL settings.'
    [[ $STORAGE_BACKEND == local && $LOCAL_STORAGE_ROOT == /data && $MANUAL_INPUT_ROOT == /manual-inputs ]] || die 'This installer supports local storage only.'
    [[ $MLFLOW_TRACKING_URI == http://mlflow:5000 && $SERVING_URL == http://serving:8001 ]] || die 'Use local container service addresses.'
    [[ $PREDICTION_MODEL_NAME == "$MODEL_NAME" ]] || die 'MODEL_NAME and PREDICTION_MODEL_NAME must match.'
    [[ $AUTO_PREDICTION_ORIGIN == "https://localhost:$NGINX_PORT" ]] || die 'AUTO_PREDICTION_ORIGIN must match the local HTTPS port.'
    [[ -n $DB_PASSWORD && -n $MYSQL_ROOT_PASSWORD && ${#PREDICTION_API_TOKEN} -ge 32 ]] || die 'Missing credentials; run init.sh or correct .env.'
    [[ $REUSE_EXISTING_VOLUMES =~ ^[01]$ && $AUTO_REGISTER_MODEL =~ ^[01]$ ]] || die 'Expected 0 or 1 for flags.'
    [[ $DB_NAME =~ ^[a-zA-Z0-9_]+$ && $DB_USER =~ ^[a-zA-Z0-9_]+$ && $DB_USER != root ]] || die 'Invalid database name/user.'
    local p ports=()
    for p in "$NGINX_PORT" "$FASTAPI_PORT" "$SERVING_PORT" "$MLFLOW_PORT"; do
        [[ $p =~ ^[1-9][0-9]{0,4}$ ]] && (( p >= 1024 && p <= 65535 )) || die 'Ports must be integers between 1024 and 65535.'
        local other
        for other in "${ports[@]}"; do [[ $p != "$other" ]] || die 'Service ports must be distinct.'; done
        ports+=("$p")
    done
    require podman
}

image() { printf '%s/%s:%s' "$IMAGE_PREFIX" "$1" "$IMAGE_TAG"; }

owned_container() {
    [[ $(podman container inspect --format '{{ index .Config.Labels "io.aim.project" }}' "$1") == "$ROOT" ]]
}

check_containers() {
    local name
    for name in "${SERVICES[@]}"; do
        if podman container exists "$name"; then
            owned_container "$name" || die "Container '$name' already exists outside this installer. Preserve it and follow the migration guide."
        fi
    done
}

run_service() {
    local name=$1; shift
    if podman container exists "$name"; then
        owned_container "$name" || die "Unmanaged container: $name"
        local actual expected
        actual=$(podman container inspect --format '{{.Image}}' "$name")
        expected=$(podman image inspect --format '{{.Id}}' "$(image "$name")")
        [[ ${actual#sha256:} == "${expected#sha256:}" ]] || die "Image changed for $name. Run stop.sh --remove before start.sh."
        podman start "$name" >/dev/null
    else
        podman run -d --name "$name" --label "$LABEL=$ROOT" --network "$NETWORK_NAME" --restart unless-stopped "$@" >/dev/null
    fi
    info "$name started"
}

wait_for() {
    local name=$1; shift
    local i
    for ((i=0; i<120; i++)); do
        if "$@" >/dev/null 2>&1; then info "$name ready"; return; fi
        sleep 2
    done
    die "$name did not become ready. Check podman logs $name."
}

mysql_check() {
    podman exec mysql sh -ec 'MYSQL_PWD="$MYSQL_PASSWORD" mysql --protocol=TCP -h 127.0.0.1 -u "$MYSQL_USER" "$MYSQL_DATABASE" -e "SELECT 1 FROM measurements LIMIT 1"'
}

mlflow_check() { curl --noproxy '*' -fsS --max-time 5 "http://127.0.0.1:$MLFLOW_PORT/health"; }
serving_check() { curl --noproxy '*' -fsS --max-time 5 "http://127.0.0.1:$SERVING_PORT/health" | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d.get("model_loaded") is True else 1)'; }
fastapi_check() { curl --noproxy '*' -fsS --max-time 5 "http://127.0.0.1:$FASTAPI_PORT/api/sets"; }
nginx_check() { curl --noproxy '*' -fsS --max-time 10 --cacert .local/web-tls/server.crt --resolve "localhost:$NGINX_PORT:127.0.0.1" "https://localhost:$NGINX_PORT/api/sets"; }
check_model_bundle() {
    local filename

    for filename in \
        image_encoder.onnx \
        sensor_fusion.onnx \
        metadata.json
    do
        [[ -s "$MODEL_BUNDLE_DIR/$filename" ]] || \
            die "Missing model file: $MODEL_BUNDLE_DIR/$filename"
    done
}
