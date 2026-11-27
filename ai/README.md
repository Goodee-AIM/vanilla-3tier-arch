# AIM: AI-driven Maintenance

> 멀티모달 AI 기반 CNC 공구 마모 진단 및 유지보수 의사결정 지원

![Python](https://img.shields.io/badge/Python-3776AB?logo=python&logoColor=white) ![PyTorch](https://img.shields.io/badge/PyTorch-EE4C2C?logo=pytorch&logoColor=white) ![MLflow](https://img.shields.io/badge/MLflow-0194E2?logo=mlflow&logoColor=white)

## 1. 프로젝트 소개

AIM은 CNC 밀링 공정에서 수집한 공구 이미지와 센서 데이터를 활용하여 공구의 마모량 및 마모 유형을 예측하는 AI 기반 유지보수 지원 서비스입니다.

본 레포지토리는 데이터 전처리, 모델 학습 및 성능 평가, MLflow 기반 실험 관리와 모델 등록을 담당합니다.

### 주요 기능

- 이미지 및 센서 데이터 전처리
- 단일 모달 기반 마모량 예측 및 마모 유형 분류
- 멀티모달·멀티태스크 기반 통합 진단
- MLflow 기반 실험 추적 및 모델 버전 관리

## 2. 기술 스택

| 구분 | 기술 |
|---|---|
| 언어 | Python |
| 딥러닝 | PyTorch, Torchvision |
| 데이터 처리 | NumPy, Pandas, SciPy, Pillow |
| 모델 평가 | Scikit-learn |
| 실험 관리 | MLflow |
| 모델 구조 | ResNet18, 1D CNN, MLP |

## 3. 레포지토리 구조

```text
cnc-wearpoint-AI/
├── data_preprocessing/
│   ├── main.py
│   ├── image_preprocessing.py
│   └── sensor_preprocessing.py
├── model/
│   ├── runner.py
│   ├── image_resnet_regression_classification.py
│   ├── sensor_1DCNN_regression_classification.py
│   └── multimodal_multitask.py
└── README.md
```

| 파일 | 역할 |
|---|---|
| `data_preprocessing/main.py` | 이미지·센서 전처리 통합 실행 |
| `image_preprocessing.py` | 이미지 정제, ROI 추출 및 데이터 분할 |
| `sensor_preprocessing.py` | 절삭 구간 추출, 필터링, 윈도우 분할 및 표준화 |
| `image_resnet_regression_classification.py` | 이미지 기반 회귀·분류 모델 |
| `sensor_1DCNN_regression_classification.py` | 센서 기반 회귀·분류 모델 |
| `multimodal_multitask.py` | 멀티모달 멀티태스크 모델 |
| `runner.py` | 모델 학습 실행, 기존 실험 결과 등록 및 MLflow 연동 |

## 4. 데이터셋

MATWI 데이터셋을 활용합니다.

| 데이터 | 설명 |
|---|---|
| Image | 절삭 공구 마모 상태 이미지 |
| Sensor | 가속도, 음향, 절삭력 등 시계열 데이터 |
| Wear | 공구 마모량 (µm) |
| Type | 공구 마모 유형 |

### 데이터 분할

동일 Set이 학습·검증·테스트 데이터셋에 중복되지 않도록 Set 단위로 분할합니다.

| 구분 | Set |
|---|---|
| Train | 1, 5, 7, 8, 10, 12 |
| Validation | 6, 13, 15 |
| Test | 4, 9, 11, 16 |

원본 데이터는 별도로 준비해야 합니다.

## 5. 데이터 전처리

### 이미지 데이터

1. Set별 관심 영역(ROI) 추출
2. 유효하지 않은 이미지 제외
3. Set 단위 데이터 분할 및 메타데이터 생성
4. 모델 입력 단계에서 224 × 224 크기 조정 및 ImageNet 정규화

### 센서 데이터

1. 절삭 구간 추출
2. Force Y 채널 선택
3. Hampel 필터 적용
4. Moving RMS 적용
5. 윈도우 분할
6. 학습 데이터 통계 기반 표준화

| 전처리 항목 | 기본 설정값 |
|---|---|
| 절삭 구간 추출 윈도우 | 50 ms |
| 최소 절삭 구간 길이 | 100 ms |
| Hampel Window Size | 21 |
| Hampel Sigma | 4 |
| Moving RMS Window | 100 ms |
| Window Size | 512 |
| Overlap | 0% |

## 6. 모델 아키텍처

![멀티모달 모델 아키텍처](./assets/model_architecture.png)

### 학습 태스크

| Task | 출력 | 손실 함수 |
|---|---|---|
| Regression | 마모량 (µm) | Huber Loss |
| Classification | 마모 유형 | BCEWithLogitsLoss |
| Multi-task | 마모량 및 마모 유형 | 가중 결합 Huber + BCE Loss |

### 마모 유형 분류 기준

클래스 불균형 완화와 응착 마모 여부 판단을 위해 기존 세 가지 마모 유형을 두 클래스로 재구성합니다.

| 기존 유형 | 분류 클래스 | Label |
|---|---|---:|
| Flank Wear | Flank Wear | 1 |
| Adhesion | Non-Flank Wear | 0 |
| Combined (Flank Wear + Adhesion) | Non-Flank Wear | 0 |

## 7. 설치 및 실행

### 7.1. 환경 구성

```bash
git clone https://github.com/Goodee-AIM/cnc-wearpoint-AI.git
cd cnc-wearpoint-AI

conda create -n aim python=3.11 -y
conda activate aim

python -m pip install torch torchvision numpy pandas scipy pillow scikit-learn mlflow
```

PyTorch 및 Torchvision은 실행 환경의 CPU 또는 CUDA 버전에 맞는 호환 버전을 설치합니다. MLflow는 실험 추적 기능 사용 시 필요합니다.

### 7.2. 데이터셋 준비

```text
datasets/
├── labels.csv
├── sets.csv
└── set/
    ├── Set1/
    │   ├── images/
    │   └── sensordata/
    ├── Set4/
    └── ...
```

- 각 스크립트의 `ROOT` 또는 `ROOT_DIR`을 실제 데이터셋 경로로 변경합니다.
- `sets.csv`에는 Set별 `crop` 정보가 필요합니다.
- `labels.csv`에는 `Set`, `ImageName`, `ImageFile`, `SensorName`, `SensorFile`, `wear`, `type` 컬럼이 필요합니다.

### 7.3. 데이터 전처리 실행

```bash
python data_preprocessing/main.py
```

이미지 전처리 후 센서 전처리가 순차 실행됩니다. 기존 이미지 전처리 출력 폴더가 존재하면 해당 결과를 보존하기 위해 실행이 중단되므로 별도의 출력 폴더를 지정하거나 기존 결과를 확인한 후 재실행합니다.

### 7.4. 단일 모달 모델 학습

```bash
# 이미지 기반 마모량 예측
python model/runner.py train --model image --task regression

# 이미지 기반 마모 유형 분류
python model/runner.py train --model image --task classification

# 센서 기반 마모량 예측
python model/runner.py train --model sensor --task regression

# 센서 기반 마모 유형 분류
python model/runner.py train --model sensor --task classification
```

### 7.5. 멀티모달 멀티태스크 학습

```bash
python model/runner.py train --model multimodal --task multitask
```

기본 설정은 단일 모달 회귀 모델의 사전학습 가중치를 활용하므로 이미지 및 센서 회귀 모델을 먼저 학습합니다. 초기화 및 인코더 미세조정 방식은 `model/multimodal_multitask.py`에서 설정할 수 있습니다.

## 8. MLflow 실험 관리

MLflow를 활용해 모델별 학습 결과를 기록하고 비교하며, 학습된 모델을 Model Registry에 등록합니다.

```bash
python model/runner.py train \
    --model multimodal \
    --task multitask \
    --mlflow \
    --run-name multimodal-multitask
```

기본 서버 외의 서버를 사용하려면 `--tracking-uri`로 HTTPS 주소를 지정합니다. 실행 시 MLflow 사용자 인증 정보를 입력합니다.

### 주요 관리 항목

- 학습 파라미터 및 데이터셋 정보
- 학습·검증·테스트 성능 지표
- 모델 체크포인트 및 소스 코드
- 예측 결과 및 평가 지표
- Model Registry 기반 모델 관리

### 주요 CLI 옵션

| 옵션 | 설명 |
|---|---|
| `--model` | `image`, `sensor`, `multimodal` |
| `--task` | `regression`, `classification`, `multitask` (멀티모달 전용) |
| `--mlflow` | 신규 학습 결과를 MLflow에 기록 |
| `--experiment` | 실험 이름 지정 |
| `--run-name` | Run 이름 지정 |
| `--tracking-uri` | MLflow Tracking 서버 주소 |
| `--no-registry` | 모델 등록 생략 |

## 9. 모델 평가 및 결과 저장

| Task | 주요 평가 지표 |
|---|---|
| Regression | MAE, RMSE, R² |
| Classification | Accuracy, Macro F1, Balanced Accuracy |

주요 결과 파일은 다음과 같습니다.

| 파일 | 설명 |
|---|---|
| `history.csv` | Epoch별 학습 이력 |
| `test_metrics.csv` | 테스트 성능 지표 |
| `test_predictions.csv` | 실제값 및 예측 결과 |
| `best_mm.pth` | 멀티모달 최적 모델 체크포인트 |
| `pareto_candidates.csv` | 멀티모달 모델 후보 평가 결과 |

## 10. 향후 개선 계획

- 멀티모달 모델의 예측 성능 및 일반화 성능 개선
- MLflow 기반 신규 모델 자동 평가
- ONNX Runtime 기반 CPU 추론 최적화 및 INT8 양자화 비교
- 모델 경량화를 통한 클라우드 자원 사용량 및 운영 비용 절감

## 11. References

### Dataset
- MATWI (Milling A Tool Wear Investigation) — https://iiw.kuleuven.be/onderzoek/eavise/MATWI/MATWI

### Papers
- Ahangar, M. N., Farhat, Z. A., Sivanathan, A., Farhat, M. A., & Hashemi, E. (2026).
  **Trustworthy Multimodal Tool-Wear Prediction: Bias Auditing, Lifecycle Mitigation, and the Data-Adequacy Limits of Algorithmic Correction.**
  *AI*, 7(10), 400.
  [Paper](https://doi.org/10.3390/ai7100400)