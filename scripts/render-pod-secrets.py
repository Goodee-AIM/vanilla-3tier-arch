import base64
import json
import os
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
LOCAL = ROOT / ".local"


def read_env(filename):
    values = {}

    with open(LOCAL / filename) as f:
        for line in f:
            line = line.rstrip("\r\n")

            if not line.strip() or line.lstrip().startswith("#"):
                continue

            key, value = line.split("=", 1)
            key = key.strip()

            if key in values:
                raise ValueError(f"Duplicate variable: {key}")

            values[key] = value

    return values


def required(env, key):
    value = env.get(key)

    if not value:
        raise ValueError(f"Missing required variable: {key}")

    return value


def make_secret(name, values):
    return {
        "apiVersion": "v1",
        "kind": "Secret",
        "metadata": {
            "name": name,
        },
        "type": "Opaque",
        "data": {
            key: base64.b64encode(
                value.encode("utf-8")
            ).decode("ascii")
            for key, value in values.items()
        },
    }


def main():
    mysql = read_env("mysql.env")
    api = read_env("api.env")
    mlflow = read_env("mlflow.env")

    if required(mysql, "MYSQL_PASSWORD") != required(
        api, "DB_PASSWORD"
    ):
        raise ValueError("MySQL and FastAPI passwords do not match.")

    secrets = [
        make_secret("aim-secret", {
            "db-password": required(mysql, "MYSQL_PASSWORD"),
            "mysql-root-password": required(
                mysql, "MYSQL_ROOT_PASSWORD"
            ),
            "prediction-token": required(
                api, "PREDICTION_API_TOKEN"
            ),
        }),

        make_secret("aim-storage-secret", {
            "OBJECT_STORAGE_ENDPOINT": required(
                api, "OBJECT_STORAGE_ENDPOINT"
            ),
            "AWS_ACCESS_KEY_ID": required(
                api, "AWS_ACCESS_KEY_ID"
            ),
            "AWS_SECRET_ACCESS_KEY": required(
                api, "AWS_SECRET_ACCESS_KEY"
            ),
        }),

        make_secret("aim-mlflow-secret", {
            "MLFLOW_BACKEND_STORE_URI": required(
                mlflow, "MLFLOW_BACKEND_STORE_URI"
            ),
            "MLFLOW_S3_ENDPOINT_URL": required(
                mlflow, "MLFLOW_S3_ENDPOINT_URL"
            ),
            "AWS_ACCESS_KEY_ID": required(
                mlflow, "AWS_ACCESS_KEY_ID"
            ),
            "AWS_SECRET_ACCESS_KEY": required(
                mlflow, "AWS_SECRET_ACCESS_KEY"
            ),
            "AWS_DEFAULT_REGION": required(
                mlflow, "AWS_DEFAULT_REGION"
            ),
        }),
    ]

    output = LOCAL / "pod-secrets.yaml"

    with tempfile.NamedTemporaryFile(
        mode="w",
        dir=LOCAL,
        delete=False,
    ) as f:
        f.write(
            "\n---\n".join(
                json.dumps(secret, indent=2)
                for secret in secrets
            )
        )
        f.write("\n")
        temp_path = f.name

    os.chmod(temp_path, 0o600)
    os.replace(temp_path, output)

    print(f"Created: {output}")

    for secret in secrets:
        print(f"Secret: {secret['metadata']['name']}")


if __name__ == "__main__":
    main()
