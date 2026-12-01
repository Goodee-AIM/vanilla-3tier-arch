# CNC WearPoint - Podman Deployment Guide

## 1. 프로젝트 개요

본 프로젝트는 Podman을 이용하여 Database, MLflow, AI Serving, Backend, Frontend를 컨테이너화하고 하나의 Pod에서 실행합니다.

### 1.1 시스템 구성

| Container | 역할 | 내부 포트 |
|---|---|---:|
| app-database | MySQL 데이터베이스 | 3306 |
| app-mlflow | MLflow Tracking 및 Model Registry | 5000 |
| app-serve | AI 모델 추론 API | 8001 |
| app-app | Backend API | 8000 |
| app-frontend | Frontend 웹 서비스 | 80 |

모든 컨테이너는 `pod-vanilla` Pod에 배치합니다.

Pod 내부 컨테이너는 네트워크 네임스페이스를 공유하므로 서비스 간 통신에 `localhost`를 사용합니다.

### 1.2 서비스 통신 구조

```text
                 Browser
                    |
                    | HTTP :80
                    v
              app-frontend
                    |
                    v
                app-app
                    |
          +---------+---------+
          |         |         |
          v         v         v
      Database   AI Serving  MLflow
       :3306       :8001      :5000
```

---

## 2. 사전 준비

- Linux 환경
- Git
- Podman

Podman 설치 여부를 확인합니다.

```bash
podman --version
```

## 3. 프로젝트 다운로드

GitHub 저장소를 Clone합니다.

```bash
git clone <GITHUB_REPOSITORY_URL>
cd vanilla-3tier-arch
```

이후 모든 빌드 명령은 프로젝트 루트 디렉터리에서 실행합니다.

## 4. 데이터 저장소 준비

컨테이너를 삭제하거나 재생성해도 데이터가 유지되도록 Podman Volume과 호스트 디렉터리를 준비합니다.

```bash
# MySQL 데이터 저장
podman volume create data-database

# Backend 업로드 파일 저장
podman volume create data-app

# MLflow 데이터 저장
mkdir -p ./data/mlflow
```

| 저장소 | 용도 |
|---|---|
| data-database | MySQL 데이터 및 테이블 |
| data-app | Backend 로컬 업로드 파일 |
| ./data/mlflow | MLflow SQLite DB 및 Artifact |

## 5. Pod 생성

5개 컨테이너가 함께 사용할 Pod를 생성합니다.

```bash
podman pod create \
  --name pod-vanilla \
  --publish 80:80 \
  --publish 5000:5000
```

- 80번 포트: Frontend 외부 접속
- 5000번 포트: MLflow UI 및 API 외부 접속

Pod 생성 여부를 확인합니다.

```bash
podman pod ps
```

> MySQL과 AI Serving은 Pod 내부에서만 사용하므로 외부 포트를 공개하지 않습니다.

## 6. 이미지 빌드

각 서비스의 Containerfile을 이용하여 이미지를 빌드합니다.

```bash
# Database
podman build \
  -f ./database/Containerfile.db \
  -t localhost/aim/database:v0.5 .

# MLflow
podman build \
  -f ./mlflow/Containerfile.mlflow \
  -t localhost/aim/mlflow:v0.5 .

# AI Serving
podman build \
  -f ./backend/ml/serving/Containerfile.serving \
  -t localhost/aim/serve:v0.5 .

# Backend
podman build \
  -f ./backend/Containerfile.app \
  -t localhost/aim/app:v0.5 .

# Frontend
podman build \
  -f ./frontend/Containerfile.frontend \
  -t localhost/aim/frontend:v0.5 .
```

빌드된 이미지를 확인합니다.

```bash
podman images
```

## 7. 컨테이너 생성

각 컨테이너를 `pod-vanilla` Pod에 생성합니다.

환경 변수는 `-e` 옵션으로 전달합니다.

### 7.1 Database

```bash
podman create \
  --pod pod-vanilla \
  --name app-database \
  -e MYSQL_ROOT_PASSWORD=CHANGE_ME_ROOT_PASSWORD \
  -e MYSQL_DATABASE=cnc_wearpoint \
  -e MYSQL_USER=cnc_user \
  -e MYSQL_PASSWORD=CHANGE_ME_DB_PASSWORD \
  -v data-database:/var/lib/mysql:Z \
  localhost/aim/database:v0.5
```

MySQL 공식 이미지의 초기화 환경 변수입니다.

| 환경 변수 | 설명 |
|---|---|
| MYSQL_ROOT_PASSWORD | root 계정 비밀번호 |
| MYSQL_DATABASE | 최초 생성할 데이터베이스 |
| MYSQL_USER | 애플리케이션 사용자 |
| MYSQL_PASSWORD | 애플리케이션 사용자 비밀번호 |

`database/Containerfile.db`에는 MySQL 8.4 이미지와 다음 초기화 SQL이 포함되어 있습니다.

```dockerfile
COPY init/01-schema.sql /docker-entrypoint-initdb.d/01-schema.sql
```

따라서 데이터 볼륨이 비어 있는 최초 실행 시 MySQL이 데이터베이스와 사용자를 생성하고 초기화 SQL을 실행합니다.

### 7.2 MLflow

```bash
podman create \
  --pod pod-vanilla \
  --name app-mlflow \
  -v "$(pwd)/data/mlflow:/mlflow:Z" \
  localhost/aim/mlflow:v0.5
```

MLflow는 SQLite Backend Store와 로컬 Artifact 저장소를 사용합니다.

- Backend Store: `/mlflow/mlflow.db`
- Artifact 저장소: `/mlflow/artifacts`

### 7.3 AI Serving

```bash
podman create \
  --pod pod-vanilla \
  --name app-serve \
  -e MLFLOW_TRACKING_URI=http://localhost:5000 \
  -e MODEL_NAME=cnc-wearpoint-multitask \
  -e MODEL_VERSION=1 \
  -e INFERENCE_BATCH_SIZE=32 \
  localhost/aim/serve:v0.5
```

AI Serving은 MLflow Registry에 등록된 모델을 불러와 추론 API를 제공합니다.

`MODEL_VERSION`은 모델 등록 이후 확인한 실제 버전으로 설정합니다.

### 7.4 Backend

```bash
podman create \
  --pod pod-vanilla \
  --name app-app \
  -v data-app:/app/storage:Z \
  -e DB_HOST=localhost \
  -e DB_PORT=3306 \
  -e DB_SSL_ENABLED=0 \
  -e DB_NAME=cnc_wearpoint \
  -e DB_USER=cnc_user \
  -e DB_PASSWORD=CHANGE_ME_DB_PASSWORD \
  -e STORAGE_BACKEND=local \
  -e LOCAL_STORAGE_ROOT=/app/storage \
  -e SERVING_URL=http://localhost:8001 \
  -e MLFLOW_TRACKING_URI=http://localhost:5000 \
  -e PREDICTION_MODEL_NAME=cnc-wearpoint-multitask \
  localhost/aim/app:v0.5
```

Backend는 다음 서비스와 통신합니다.

| 대상 | 접속 주소 |
|---|---|
| MySQL | localhost:3306 |
| AI Serving | localhost:8001 |
| MLflow | localhost:5000 |

### 7.5 Frontend

```bash
podman create \
  --pod pod-vanilla \
  --name app-frontend \
  localhost/aim/frontend:v0.5
```

## 8. 컨테이너 실행 및 DB 초기화

Database와 MLflow를 먼저 실행합니다.

```bash
podman start app-database
podman start app-mlflow
```

실행 상태를 확인합니다.

```bash
podman ps -a --pod
```

로그를 확인합니다.

```bash
podman logs app-database
podman logs app-mlflow
```

MySQL 초기화가 완료되었는지 확인한 다음 MLflow 모델 등록 단계로 진행합니다.

> MySQL 초기화 환경 변수와 초기화 SQL은 데이터 볼륨이 비어 있는 최초 실행 시에만 적용됩니다. 기존 데이터 볼륨을 재사용하면 초기화가 다시 실행되지 않습니다.

## 9. MLflow 모델 등록

각 팀원은 자신의 MLflow 서버에 모델을 등록해야 합니다.

### 9.1 모델 파일 확인

프로젝트에 포함된 체크포인트 파일을 사용합니다.

```text
ai/model/model.pth
```

모델 등록 스크립트는 다음 경로에 있습니다.

```text
backend/ml/serving/register_candidate.py
```

등록 과정에서는 다음 파일들이 모델 패키지에 포함됩니다.

- mlflow_model.py
- inference.py
- preprocessing.py
- requirements.txt
- model.pth 체크포인트

### 9.2 모델 등록 실행

Serving 이미지에 포함된 Python 및 MLflow 환경을 사용하여 모델을 등록합니다.

```bash
podman run --rm \
  --pod pod-vanilla \
  -v "$(pwd)/backend/ml/serving:/app:Z" \
  -v "$(pwd)/ai/model/model.pth:/models/model.pth:ro,Z" \
  -w /app \
  --entrypoint python \
  localhost/aim/serve:v0.5 \
  register_candidate.py \
  --checkpoint /models/model.pth \
  --tracking-uri http://localhost:5000 \
  --model-name cnc-wearpoint-multitask \
  --batch-size 32
```

### 9.3 모델 등록 결과 확인

등록 스크립트는 실행이 완료되면 다음 정보를 출력합니다.

```text
MLflow registration complete
run_id=<RUN_ID>
model_name=cnc-wearpoint-multitask
version=<MODEL_VERSION>
model_uri=models:/cnc-wearpoint-multitask/<MODEL_VERSION>
```

각 팀원은 출력된 `version` 값을 확인합니다.

MLflow UI에서도 등록된 모델을 확인할 수 있습니다.

```text
http://<SERVER_HOST>:5000
```

> 새로운 MLflow Registry에 최초 등록하면 Version 1이 생성됩니다. 같은 모델을 다시 등록하면 버전이 증가하므로 항상 등록 결과를 확인해야 합니다.

### 9.4 모델 등록 시 주의 사항

`register_candidate.py`는 모델을 Registry에 등록하는 역할을 합니다.

코드에서 `--alias`를 지정하지 않으면 모델 Alias는 변경하지 않습니다.

따라서 Serving에서 사용할 모델 버전을 직접 지정해야 합니다.

## 10. AI Serving 실행

모델 등록 결과에서 확인한 버전을 사용하여 Serving 컨테이너를 생성합니다.

예를 들어 등록된 모델 버전이 1인 경우:

```bash
podman create \
  --pod pod-vanilla \
  --name app-serve \
  -e MLFLOW_TRACKING_URI=http://localhost:5000 \
  -e MODEL_NAME=cnc-wearpoint-multitask \
  -e MODEL_VERSION=1 \
  -e INFERENCE_BATCH_SIZE=32 \
  localhost/aim/serve:v0.5
```

이미 `app-serve` 컨테이너를 생성한 상태라면 다음과 같이 재생성합니다.

```bash
podman rm app-serve

podman create \
  --pod pod-vanilla \
  --name app-serve \
  -e MLFLOW_TRACKING_URI=http://localhost:5000 \
  -e MODEL_NAME=cnc-wearpoint-multitask \
  -e MODEL_VERSION=1 \
  -e INFERENCE_BATCH_SIZE=32 \
  localhost/aim/serve:v0.5
```

Serving을 실행합니다.

```bash
podman start app-serve
```

로그를 확인합니다.

```bash
podman logs app-serve
```

정상적으로 모델이 로드되었는지 확인합니다.

```bash
curl http://localhost:8001/health
```

응답에서 다음 항목을 확인합니다.

- `status`: `ok`
- `model_name`: `cnc-wearpoint-multitask`
- `model_version`: 지정한 버전
- `model_loaded`: `true`

## 11. Backend 및 Frontend 실행

AI Serving이 정상적으로 실행된 다음 Backend와 Frontend를 실행합니다.

```bash
podman start app-app
podman start app-frontend
```

전체 컨테이너 상태를 확인합니다.

```bash
podman ps --pod
```

로그를 확인합니다.

```bash
podman logs app-app
podman logs app-frontend
```

## 12. 서비스 접속

브라우저에서 다음 주소로 접속합니다.

| 서비스 | 접속 주소 |
|---|---|
| Frontend | `http://<SERVER_HOST>` |
| MLflow UI | `http://<SERVER_HOST>:5000` |

AI Serving Health API는 서버 내부에서 확인합니다.

```bash
curl http://localhost:8001/health
```

## 13. 컨테이너 관리

### 전체 컨테이너 확인

```bash
podman ps -a --pod
```

### Pod 확인

```bash
podman pod ps
```

### 이미지 확인

```bash
podman images
```

### 볼륨 확인

```bash
podman volume ls
```

### 컨테이너 로그 확인

```bash
podman logs <CONTAINER_NAME>
```

### 컨테이너 재시작

```bash
podman restart <CONTAINER_NAME>
```

### 컨테이너 중지

```bash
podman stop <CONTAINER_NAME>
```

## 14. 주의 사항

1. 실제 비밀번호와 API Token은 GitHub에 업로드하지 않습니다.
2. 팀원별 독립 배포 환경에서는 각자의 MySQL과 MLflow를 사용합니다.
3. 각 팀원은 자신의 MLflow Registry에 모델을 등록해야 합니다.
4. 모델 재등록 시 Registry 버전이 증가하므로 Serving의 `MODEL_VERSION`을 확인해야 합니다.
5. MySQL 초기화 SQL은 데이터 볼륨이 비어 있는 최초 실행 시에만 실행됩니다.
6. MySQL 및 MLflow 데이터 볼륨을 삭제하면 기존 데이터가 손실될 수 있습니다.
7. Pod 내부 서비스 간 통신에는 `localhost`를 사용합니다.
8. 컨테이너를 재생성할 때는 기존 데이터 볼륨을 유지해야 합니다.
