# CNC WearPoint - Local Deployment

## 1. Clone Repository

```bash
git clone https://github.com/Goodee-AIM/vanilla-3tier-arch.git
cd vanilla-3tier-arch
```

## 2. Environment Configuration

프로젝트 루트에 `.env` 파일을 생성합니다.

```bash
vi .env
```

다음 환경변수를 설정합니다.

```env
# MySQL(database)
MYSQL_ROOT_PASSWORD=your_mysql_root_password
DB_NAME=cnc_wearpoint
DB_USER=cnc_user
DB_PASSWORD=your_database_password
DB_HOST=mysql
DB_PORT=3306
DB_SSL_ENABLED=0

# Storage(app)
STORAGE_BACKEND=local
LOCAL_STORAGE_ROOT=/app/storage

# AI Serving(app)
SERVING_URL=http://cnc-wearpoint-serving:8001
PREDICTION_MODEL_NAME=cnc-wearpoint-multitask

# Prediction API(mlflow)
PREDICTION_API_ENABLED=1
PREDICTION_API_TOKEN=your_prediction_api_token
PREDICTION_OPERATOR_USERNAME=admin
PREDICTION_OPERATOR_PASSWORD_HASH=your_password_hash
PREDICTION_SESSION_SECRET=your_session_secret

# Automatic Prediction(mlflow)
AUTO_PREDICTION_ENABLED=1
AUTO_PREDICTION_ORIGIN=https://localhost:8443
PREDICTION_BROWSER_ORIGIN=https://localhost:8443
CORS_ORIGINS=https://localhost:8443

# Monitoring(mlflow)
MONITORING_ALERT_WORKER_ENABLED=1

# Automatic Prediction(mlflow)
AUTO_PREDICTION_ENABLED=1
AUTO_PREDICTION_ORIGIN=https://localhost:8443

# Application(serve)
CORS_ORIGINS=https://localhost:8443
MONITORING_ALERT_WORKER_ENABLED=1
MLFLOW_TRACKING_URI=http://mlflow:5000

```

`MYSQL_ROOT_PASSWORD`, `DB_PASSWORD`, 토큰 및 Secret은 안전한 값으로 변경해야 합니다.

## 3. Prepare Local Directories and TLS Certificate

```bash
mkdir -p data/storage
mkdir -p certs
```

로컬 HTTPS 통신을 위한 자체 서명 인증서를 생성합니다.

```bash
openssl req -x509 -nodes -days 365 \
  -newkey rsa:2048 \
  -keyout certs/localhost.key \
  -out certs/localhost.crt \
  -subj "/CN=localhost" \
  -addext "subjectAltName=DNS:localhost,IP:127.0.0.1"

chmod 600 certs/localhost.key
```

## 4. Create Podman Network

Compose에서 사용할 외부 네트워크를 생성합니다.

```bash
podman network create \
  --subnet 172.31.0.0/24 \
  cnc-wearpoint
```

## 5. Build and Run Containers

프로젝트 루트에서 다음 명령을 실행합니다.

```bash
podman-compose up -d --build
```

컨테이너 상태를 확인합니다.

```bash
podman ps
```

정상적으로 실행되면 다음 주소로 접속합니다.

- Frontend: https://localhost:8443
- Backend Health: https://localhost:8443/health

## 6. Stop Containers

```bash
podman-compose down
```
