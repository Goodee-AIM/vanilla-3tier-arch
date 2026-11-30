#!/usr/bin/env bash

# ====================================
# 네트워크, 볼륨, 컨테이너 구성 
# ====================================

source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
load_config
require curl
require openssl
require python3
require flock
[[ -f .local/web-tls/server.crt && -f .local/web-tls/server.key ]] || die 'Run init.sh first.'
check_containers
for name in "${SERVICES[@]}"; do
    podman image exists "$(image "$name")" || die "Missing image: $(image "$name"). Run build.sh."
done
if [[ $AUTO_REGISTER_MODEL == 1 ]]; then
    [[ -s $MODEL_CHECKPOINT ]] || die "Missing bundled model: $MODEL_CHECKPOINT"
fi

# Never remove networks/volumes or silently adopt another deployment's data.
for vol in "${VOLUMES[@]}"; do
    if podman volume exists "$vol"; then
        owner=$(podman volume inspect --format '{{ index .Labels "io.aim.project" }}' "$vol")
        [[ $owner == "$ROOT" || $REUSE_EXISTING_VOLUMES == 1 ]] || die "Existing volume $vol is not owned by this installer. Review before reuse."
    fi
done

if ! podman network exists "$NETWORK_NAME"; then
    net_args=()
    [[ -z $NETWORK_SUBNET ]] || net_args+=(--subnet "$NETWORK_SUBNET")
    if [[ -n $NETWORK_GATEWAY ]]; then
        [[ -n $NETWORK_SUBNET ]] || die 'NETWORK_GATEWAY requires NETWORK_SUBNET.'
        net_args+=(--gateway "$NETWORK_GATEWAY")
    fi
    podman network create "${net_args[@]}" "$NETWORK_NAME" || die 'Network creation failed. Inspect ip route and podman network ls; set a free NETWORK_SUBNET in .env.'
fi
[[ $(podman network inspect --format '{{.DNSEnabled}}' "$NETWORK_NAME") == true ]] || die 'A DNS-enabled Podman bridge network is required.'
for vol in "${VOLUMES[@]}"; do
    if ! podman volume exists "$vol"; then
        podman volume create --label "$LABEL=$ROOT" "$vol" >/dev/null
    fi
done

# 1. MySQL: only its own credentials are passed to the container.
MYSQL_DATABASE=$DB_NAME MYSQL_USER=$DB_USER MYSQL_PASSWORD=$DB_PASSWORD
export MYSQL_DATABASE MYSQL_USER MYSQL_PASSWORD MYSQL_ROOT_PASSWORD
run_service mysql --env MYSQL_DATABASE --env MYSQL_USER --env MYSQL_PASSWORD --env MYSQL_ROOT_PASSWORD \
    -v aim-dev-mysql-data:/var/lib/mysql "$(image mysql)"
wait_for mysql mysql_check

# Extract the CA from the actual database volume (never copy its private key).
ca=.local/dev-mysql-ca.pem
tmp=$(mktemp .local/mysql-ca.XXXXXX)
trap 'rm -f -- "$tmp"' EXIT
podman exec mysql cat /var/lib/mysql/ca.pem > "$tmp"
openssl x509 -in "$tmp" -noout -checkend 0 >/dev/null || die 'Invalid MySQL CA certificate.'
if ! cmp -s "$tmp" "$ca"; then
    mv -- "$tmp" "$ca"
fi
chmod 644 "$ca"

# 2. MLflow: host port may change; the private container port remains 5000.
run_service mlflow -p "$BIND_ADDRESS:$MLFLOW_PORT:5000" \
    -v aim-dev-mlflow-data:/mlflow "$(image mlflow)" \
    mlflow server --host 0.0.0.0 --port 5000 \
    --backend-store-uri sqlite:////mlflow/mlflow.db --serve-artifacts \
    --artifacts-destination /mlflow/artifacts \
    --allowed-hosts "mlflow:5000,localhost:$MLFLOW_PORT,127.0.0.1:$MLFLOW_PORT"
wait_for mlflow mlflow_check

# 3. Register default model only when the requested alias does not exist.
bash scripts/register-model.sh

# 4. Serving: load the Registry version into memory.
export MLFLOW_TRACKING_URI MODEL_NAME MODEL_ALIAS
run_service serving --env MLFLOW_TRACKING_URI --env MODEL_NAME --env MODEL_ALIAS \
    -p "$BIND_ADDRESS:$SERVING_PORT:8001" "$(image serving)"
wait_for serving serving_check

# 5. FastAPI: do not pass the MySQL root password or unrelated settings.
api_keys=(DB_HOST DB_PORT DB_NAME DB_USER DB_PASSWORD DB_SSL_ENABLED DB_SSL_CA
    STORAGE_BACKEND LOCAL_STORAGE_ROOT MANUAL_INPUT_ROOT MANUAL_INPUT_QUOTA_MB
    SERVING_URL PREDICTION_MODEL_NAME PREDICTION_API_ENABLED PREDICTION_API_TOKEN
    AUTO_PREDICTION_ENABLED AUTO_PREDICTION_ORIGIN MONITORING_INFERENCE_ENABLED
    MONITORING_ALERT_WORKER_ENABLED HISTORICAL_REINFER_ENABLED)
api_args=()
for key in "${api_keys[@]}"; do export "$key"; api_args+=(--env "$key"); done
run_service fastapi "${api_args[@]}" -p "$BIND_ADDRESS:$FASTAPI_PORT:8000" \
    -v aim-dev-storage:/data -v aim-dev-manual-inputs:/manual-inputs \
    -v "$ROOT/$ca:/etc/mysql/certs/ca.pem:ro,Z" "$(image fastapi)"
wait_for fastapi fastapi_check

# 6. Nginx: the baked configuration proxies to fastapi:8000.
run_service nginx -p "$BIND_ADDRESS:$NGINX_PORT:443" \
    -v "$ROOT/.local/web-tls:/etc/nginx/certs:ro,Z" "$(image nginx)"
wait_for nginx nginx_check
info "AIM: https://localhost:$NGINX_PORT"
