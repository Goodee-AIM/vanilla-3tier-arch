# AIM v0.5 — Podman 기반 독립 실행 가이드

## 1. 사전 준비 사항

- Linux 환경과 Podman, Bash, Git, OpenSSL, curl, Python 3, `flock`(util-linux), coreutils가 필요합니다.
- 모든 명령어는 동일한 Linux 사용자 계정에서 실행합니다. Rootless Podman도 설정된 환경에서 사용할 수 있으며, root와 일반 사용자의 이미지 및 볼륨 저장소를 혼용하지 않습니다.
- 최초 이미지 빌드 시 공개 이미지 레지스트리와 패키지 저장소에 접근할 수 있어야 합니다. CPU용 PyTorch 이미지와 빌드 과정에 필요한 디스크 여유 공간을 확보합니다. 설치 전 `df -h /` 및 `podman system df`로 확인합니다.
- `models/model.pth`에 신뢰할 수 있고 재배포가 허용된 호환 모델 가중치 파일이 있어야 합니다. 모델 가중치는 컨테이너 이미지에 포함되지 않습니다.

## 2. 신규 설치 및 실행

저장소의 최상위 디렉토리에서 다음 명령어를 실행합니다.

```bash
bash scripts/setup.sh
```

설치 스크립트는 다음 작업을 순차적으로 수행합니다.

1. `.env.example`을 기반으로 `.env`를 생성하고 MySQL 비밀번호와 API 토큰을 자동 생성합니다.
2. 로컬 HTTPS 통신에 필요한 자체 서명 인증서를 생성합니다.
3. 5개의 OCI 컨테이너 이미지를 빌드합니다.
4. DNS를 지원하는 Podman 네트워크와 데이터 볼륨을 구성합니다.
5. MySQL을 실행하고 DB 연결에 필요한 CA 인증서를 추출합니다.
6. MLflow를 실행하고, 지정된 모델 alias가 없는 경우 제공된 모델 가중치를 로컬 Model Registry에 등록합니다.
7. Serving, FastAPI, Nginx를 순차적으로 실행합니다.
8. 각 서비스의 정상 동작 여부를 확인합니다.

각 서비스의 준비 상태가 확인된 후 다음 서비스가 실행됩니다.

## 3. 서비스 접속 및 동작 확인

| 서비스 | 기본 접속 주소 |
| --- | --- |
| AIM Web | `https://localhost:9443` |
| MLflow UI | `http://localhost:5000` |
| FastAPI | `http://localhost:8000` |
| Model Serving | `http://localhost:8001` |
| MySQL | 컨테이너 내부 네트워크 전용 |

Web 서비스에는 자체 서명 인증서가 적용됩니다. 격리된 개발 및 테스트 환경에서 생성한 인증서인지 확인한 후 신뢰 설정을 적용하거나 해당 테스트 접속을 허용합니다.

원격 VM에서 실행하는 경우 로컬 PC의 터미널에서 SSH 터널링을 사용합니다.

```bash
ssh -N -L 9443:127.0.0.1:9443 -L 5000:127.0.0.1:5000 -p <SSH_PORT> <SSH_USER>@<SSH_HOST>
```

각 자리 표시자를 실제 SSH 접속 정보로 변경합니다. `.env`에서 서비스 포트를 변경한 경우 터널링 포트도 일치하도록 설정합니다.

호스트에 공개하는 포트는 루프백 주소에만 바인딩되며, MySQL은 호스트 포트를 공개하지 않습니다. 이 구성은 인증을 갖춘 공개 운영 서비스용 배포 구성이 아닙니다.

### 서비스 상태 확인

```bash
bash scripts/healthcheck.sh
podman ps
podman logs --tail 100 serving
```

상태 점검 스크립트는 MySQL 연결, MLflow HTTP 응답, Serving의 모델 로딩 여부, FastAPI의 DB 연동 API(`/api/sets`), Nginx의 HTTPS 프록시 응답을 확인합니다.

실제 추론 기능은 브라우저의 Set Test에서 호환되는 이미지와 센서 CSV 파일을 업로드하여 검증합니다. 상태 점검 자체는 AI 추론을 실행하지 않습니다. 신규 데이터베이스의 Set 1~8에는 기본 데이터셋이 포함되지 않습니다.

## 4. 서비스 관리 명령어

```bash
bash scripts/stop.sh          # 설치 스크립트가 관리하는 컨테이너 중지
bash scripts/start.sh         # 기존 컨테이너 및 볼륨을 활용하여 실행
bash scripts/build.sh         # 전체 OCI 이미지 재빌드
bash scripts/build.sh fastapi # FastAPI 이미지만 재빌드
bash scripts/stop.sh --remove # 관리 대상 컨테이너만 삭제, 데이터 유지
bash scripts/start.sh         # 기존 볼륨으로 컨테이너 재생성
```

환경변수 또는 이미지가 변경된 경우 `stop.sh --remove` 실행 후 `start.sh`로 컨테이너를 재생성합니다. 이미지 재빌드만으로는 실행 중인 컨테이너에 변경사항이 반영되지 않습니다.

기존 MySQL 데이터베이스의 스키마 변경은 버전별 마이그레이션을 별도로 수행해야 합니다. 스키마 변경을 위해 데이터 볼륨을 삭제하지 않습니다.

컨테이너를 제거하더라도 `.env`, `.local/`, 데이터베이스, Model Registry 및 기타 데이터 볼륨은 유지됩니다. 중요한 데이터와 인증 정보는 안전하게 백업합니다.

## 5. 환경설정 변경

### 5.1 네트워크 및 포트

자동 서브넷 할당에 실패하는 경우 `ip route`, `podman network ls`, `podman network inspect`로 기존 네트워크 대역을 확인합니다. 사용 중인 대역과 겹치지 않는 `NETWORK_SUBNET`을 `.env`에 설정하고, 필요한 경우 `NETWORK_GATEWAY`도 지정한 후 `bash scripts/start.sh`를 다시 실행합니다.

기존 네트워크가 있으면 재사용합니다. 기존 네트워크의 서브넷을 변경하려면 새로운 네트워크 이름을 지정하거나 별도의 네트워크 이전 절차를 수행해야 합니다.

컨테이너 내부 서비스 이름과 통신 포트는 고정되어 있지만, 호스트에 공개하는 포트는 `.env`에서 변경할 수 있습니다. `AUTO_PREDICTION_ORIGIN`을 빈 값으로 유지하면 `NGINX_PORT`에 맞추어 자동 설정됩니다.

### 5.2 모델 등록 및 관리

`MODEL_CHECKPOINT=./models/model.pth` 및 `AUTO_REGISTER_MODEL=1` 설정으로 기본 모델 자동 등록을 활성화합니다.

`scripts/register-model.sh`는 기존 Serving 이미지와 모델 등록 로직을 활용하여 로컬 MLflow에 모델을 등록하며, 가중치 파일은 읽기 전용으로 마운트합니다.

- 지정된 모델과 alias가 이미 존재하고 준비된 상태라면 기존 모델을 재사용합니다.
- 서버 또는 네트워크 오류를 모델이 존재하지 않는 상태로 처리하지 않습니다.
- `AUTO_REGISTER_MODEL=0`으로 설정하면 준비된 모델 alias가 사전에 등록되어 있어야 합니다.
- 모델 가중치 파일을 교체하는 것만으로 기존 alias가 변경되지는 않습니다. 모델 버전 등록 및 배포 alias 변경은 개발자가 명시적으로 수행합니다.
- Alias 변경 후에는 Serving을 재시작하거나 재생성하여 새로운 모델 버전을 로딩합니다.

## 부록:  기존 수동 배포 환경에서 자동화 배포로 전환

**기존 수동 배포 서비스가 실행 중인 상태에서 바로 `setup.sh`를 실행하지 않습니다.** 설치 스크립트는 동일한 이름의 관리 대상이 아닌 컨테이너를 임의로 교체하지 않습니다.

전환 전 MySQL, MLflow 및 스토리지 볼륨의 실제 구성과 백업 상태를 확인합니다. 또한 기존 `.local/mysql.env`에 저장된 인증 정보가 현재 MySQL 계정과 일치하는지 확인합니다.

```bash
bash scripts/init.sh --reuse-existing
```

이 옵션은 기존 `.local/mysql.env`의 MySQL 인증 정보를 가져오고 기존 API 토큰이 있으면 재사용합니다. TLS 파일을 보존하며 4개의 `aim-dev-*` 데이터 볼륨 재사용을 허용합니다.

이미 `.env` 파일이 존재하면 해당 파일은 유지됩니다. 기존 DB 볼륨을 사용하는 경우 비밀번호를 새로 생성하지 않고 기존 인증 정보를 사용해야 합니다. `--reuse-existing` 옵션 자체는 컨테이너를 중지하거나 삭제하지 않습니다.

스크립트에서 사용하는 볼륨 이름은 `scripts/common.sh`에서 확인할 수 있습니다. 실제 마운트 상태는 `podman inspect`를 이용해 확인합니다.

백업과 설정 검증이 완료되면 서비스 점검 시간에 기존 AIM 컨테이너만 중지하고 제거합니다. 이전 이름인 `api`, `web` 컨테이너도 포함될 수 있습니다. 이때 `-v` 옵션을 사용하거나 데이터 볼륨을 삭제하거나 무분별하게 정리하지 않도록 주의합니다.

이후 다음 명령어를 실행합니다.

```bash
bash scripts/build.sh
bash scripts/start.sh
bash scripts/healthcheck.sh
```

이 문서는 독립 컨테이너 기반 Podman 배포를 대상으로 합니다. 기존 단일 Pod 및 Kubernetes 매니페스트는 별도의 배포 방식이며 위 스크립트에서는 적용하지 않습니다.
