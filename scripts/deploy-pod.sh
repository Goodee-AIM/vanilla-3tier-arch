#!/usr/bin/env bash

set -euo pipefail
umask 077

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

cd "$ROOT"

echo "[AIM] Generating Secrets"

python3 scripts/render-pod-secrets.py

echo "[AIM] Checking deployment volumes"

podman volume exists aim-dev-mysql-data
podman volume exists aim-dev-manual-inputs

echo "[AIM] Preparing MySQL CA certificate"

chmod 644 .local/dev-mysql-ca.pem
if command -v selinuxenabled >/dev/null && selinuxenabled; then
    chcon -t container_file_t -l s0 .local/dev-mysql-ca.pem
fi

echo "[AIM] Rendering deployment manifest"

python3 - <<'PY'
import json
import os
import runpy
from pathlib import Path

root = Path.cwd()
local = root / ".local"

helpers = runpy.run_path(
    "scripts/render-pod-secrets.py"
)

api = helpers["read_env"]("api.env")

origin = helpers["required"](
    api, "AUTO_PREDICTION_ORIGIN"
)

ca = (local / "dev-mysql-ca.pem").resolve(
    strict=True
)

config = (root / "base/config.yaml").read_text()
deploy = (root / "base/deploy.yaml").read_text()
secrets = (local / "pod-secrets.yaml").read_text()

if '"__APP_ORIGIN__"' not in config:
    raise ValueError("Missing APP_ORIGIN placeholder")

if '"__MYSQL_CA_PATH__"' not in deploy:
    raise ValueError("Missing MYSQL_CA_PATH placeholder")

config = config.replace(
    '"__APP_ORIGIN__"',
    json.dumps(origin)
)

deploy = deploy.replace(
    '"__MYSQL_CA_PATH__"',
    json.dumps(str(ca))
)

output = local / "deploy.yaml"

with open(output, "w") as f:
    os.chmod(output, 0o600)

    f.write(
        "\n---\n".join([
            secrets.strip(),
            config.strip(),
            deploy.strip(),
        ])
    )
    f.write("\n")

print(f"Created: {output}")
PY

echo "[AIM] Deployment manifest ready"
