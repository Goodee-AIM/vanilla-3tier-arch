-- MySQL dump 10.13  Distrib 8.4.13, for Linux (x86_64)
--
-- Host: localhost    Database: cnc_wearpoint
-- ------------------------------------------------------
-- Server version	8.4.13

/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!50503 SET NAMES utf8mb4 */;
/*!40103 SET @OLD_TIME_ZONE=@@TIME_ZONE */;
/*!40103 SET TIME_ZONE='+00:00' */;
/*!40014 SET @OLD_UNIQUE_CHECKS=@@UNIQUE_CHECKS, UNIQUE_CHECKS=0 */;
/*!40014 SET @OLD_FOREIGN_KEY_CHECKS=@@FOREIGN_KEY_CHECKS, FOREIGN_KEY_CHECKS=0 */;
/*!40101 SET @OLD_SQL_MODE=@@SQL_MODE, SQL_MODE='NO_AUTO_VALUE_ON_ZERO' */;
/*!40111 SET @OLD_SQL_NOTES=@@SQL_NOTES, SQL_NOTES=0 */;

--
-- Table structure for table `alerts`
--

DROP TABLE IF EXISTS `alerts`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `alerts` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT '알림 기록을 구분하는 내부 기본키(PK)',
  `prediction_id` bigint unsigned NOT NULL COMMENT '알림 발생의 원인이 된 AI 예측 결과 ID(predictions.id)',
  `level` enum('warning','danger') NOT NULL COMMENT '알림의 위험 수준(warning, danger)',
  `message` varchar(255) NOT NULL COMMENT '사용자에게 표시할 경고 또는 위험 알림 메시지',
  `detail_confirmed_at` datetime(6) DEFAULT NULL COMMENT '알림 상세 내용을 검토한 후 확인 버튼을 누른 시각(NULL이면 미확인)',
  `created_at` datetime(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) COMMENT '알림이 DB에 생성된 시각',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_alerts_prediction` (`prediction_id`),
  CONSTRAINT `fk_alerts_prediction` FOREIGN KEY (`prediction_id`) REFERENCES `predictions` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='AI 예측 결과에 따라 발생한 공통 경고·위험 알림과 상세 확인 이력을 관리하는 테이블';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `alerts`
--

LOCK TABLES `alerts` WRITE;
/*!40000 ALTER TABLE `alerts` DISABLE KEYS */;
/*!40000 ALTER TABLE `alerts` ENABLE KEYS */;
UNLOCK TABLES;

--
-- Table structure for table `measurements`
--

DROP TABLE IF EXISTS `measurements`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `measurements` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT '측정 기록을 구분하는 내부 기본키(PK)',
  `set_id` bigint unsigned NOT NULL COMMENT '측정 기록이 속한 공구 Set의 ID',
  `measurement_key` varchar(191) NOT NULL COMMENT '이미지와 센서 자료를 하나의 측정 기록으로 관리하기 위한 고유 식별값',
  `image_name` varchar(255) DEFAULT NULL COMMENT '원본 이미지 파일명',
  `image_path` text COMMENT '원본 이미지 파일의 상대경로',
  `processed_image_path` text COMMENT '전처리된 이미지 파일의 상대경로',
  `sensor_name` varchar(255) DEFAULT NULL COMMENT '원본 센서 파일명',
  `sensor_path` text COMMENT '원본 센서 파일의 상대경로(CSV 등)',
  `processed_sensor_path` text COMMENT '전처리된 센서 파일의 상대경로',
  `image_id` int unsigned DEFAULT NULL COMMENT 'MATWI labels.csv의 ImageID',
  `sensor_id` int unsigned DEFAULT NULL COMMENT 'MATWI labels.csv의 SensorID',
  `image_captured_at` datetime(6) DEFAULT NULL COMMENT '원본 이미지 촬영 시각',
  `sensor_started_at` datetime(6) DEFAULT NULL COMMENT '원본 센서 측정 시작 시각',
  `sensor_ended_at` datetime(6) DEFAULT NULL COMMENT '원본 센서 측정 종료 시각',
  `status` enum('waiting_input','ready','predicting','completed','failed') NOT NULL DEFAULT 'waiting_input' COMMENT '측정 자료의 처리 상태',
  `error_message` text COMMENT '측정 자료 처리 중 발생한 오류 메시지',
  `created_at` datetime(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) COMMENT '측정 기록이 DB에 생성된 시각',
  `updated_at` datetime(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) ON UPDATE CURRENT_TIMESTAMP(6) COMMENT '측정 기록이 DB에서 마지막으로 수정된 시각',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_measurements_key` (`set_id`,`measurement_key`),
  KEY `idx_measurements_set_time` (`set_id`,`created_at`),
  CONSTRAINT `fk_measurements_set` FOREIGN KEY (`set_id`) REFERENCES `tool_sets` (`set_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='공구 Set별 이미지와 센서 데이터를 하나의 측정 기록으로 연결하고 원본 및 전처리 파일 정보를 관리하는 테이블';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `measurements`
--

LOCK TABLES `measurements` WRITE;
/*!40000 ALTER TABLE `measurements` DISABLE KEYS */;
/*!40000 ALTER TABLE `measurements` ENABLE KEYS */;
UNLOCK TABLES;

--
-- Table structure for table `monitoring_alert_events`
--

DROP TABLE IF EXISTS `monitoring_alert_events`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `monitoring_alert_events` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `session_id` char(36) NOT NULL,
  `playback_generation` bigint unsigned NOT NULL DEFAULT '0' COMMENT '재시작 구분값',
  `cycle_number` bigint unsigned NOT NULL DEFAULT '1' COMMENT '공통 재생 반복 회차(1부터 시작)',
  `set_number` int unsigned NOT NULL,
  `position` int unsigned NOT NULL,
  `measurement_id` bigint unsigned NOT NULL,
  `prediction_id` bigint unsigned DEFAULT NULL,
  `inference_run_id` char(36) DEFAULT NULL,
  `image_name` varchar(255) NOT NULL,
  `sensor_name` varchar(255) DEFAULT NULL,
  `source` enum('label','prediction') NOT NULL,
  `level` enum('warning','danger') NOT NULL,
  `judged_wear_um` decimal(12,5) NOT NULL,
  `predicted_wear_um` decimal(12,5) DEFAULT NULL,
  `original_type` varchar(100) DEFAULT NULL,
  `warning_threshold_um` decimal(12,5) NOT NULL,
  `danger_threshold_um` decimal(12,5) NOT NULL,
  `message` varchar(255) NOT NULL,
  `created_at` datetime(6) NOT NULL,
  `recorded_at` datetime(6) NOT NULL,
  `detail_confirmed_at` datetime(6) DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_monitoring_alert_occurrence` (`session_id`,`playback_generation`,`cycle_number`,`set_number`,`position`),
  KEY `idx_monitoring_alert_inference_run` (`inference_run_id`),
  KEY `idx_monitoring_alert_time` (`created_at`,`id`),
  KEY `fk_monitoring_alert_measurement` (`measurement_id`),
  KEY `fk_monitoring_alert_prediction` (`prediction_id`),
  CONSTRAINT `fk_monitoring_alert_measurement` FOREIGN KEY (`measurement_id`) REFERENCES `measurements` (`id`),
  CONSTRAINT `fk_monitoring_alert_prediction` FOREIGN KEY (`prediction_id`) REFERENCES `predictions` (`id`),
  CONSTRAINT `chk_monitoring_alert_confirmation` CHECK (((`detail_confirmed_at` is null) or (`prediction_id` is not null) or (`inference_run_id` is not null))),
  CONSTRAINT `chk_monitoring_alert_cycle` CHECK ((`cycle_number` >= 1)),
  CONSTRAINT `chk_monitoring_alert_thresholds` CHECK (((`warning_threshold_um` >= 0) and (`danger_threshold_um` > `warning_threshold_um`))),
  CONSTRAINT `chk_monitoring_alert_wear` CHECK ((`judged_wear_um` >= 0))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `monitoring_alert_events`
--

LOCK TABLES `monitoring_alert_events` WRITE;
/*!40000 ALTER TABLE `monitoring_alert_events` DISABLE KEYS */;
/*!40000 ALTER TABLE `monitoring_alert_events` ENABLE KEYS */;
UNLOCK TABLES;

--
-- Table structure for table `monitoring_inference_runs`
--

DROP TABLE IF EXISTS `monitoring_inference_runs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `monitoring_inference_runs` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `run_id` char(36) NOT NULL COMMENT '각 추론 실행의 고유 ID(UUID)',
  `session_id` char(36) NOT NULL,
  `playback_generation` bigint unsigned NOT NULL COMMENT '재시작 구분값',
  `cycle_number` bigint unsigned NOT NULL COMMENT '반복 회차, 1부터 시작',
  `set_number` int unsigned NOT NULL COMMENT '4~11; 화면에는 Set1~8로 표시',
  `position` int unsigned NOT NULL COMMENT 'monitoring_items 내 재생 순번',
  `measurement_id` bigint unsigned NOT NULL COMMENT '해당 이미지+센서의 measurements.id',
  `image_name` varchar(255) NOT NULL COMMENT '대상 이미지명 스냅샷',
  `sensor_name` varchar(255) DEFAULT NULL COMMENT '대상 센서 파일명 스냅샷',
  `status` enum('queued','running','completed','failed','cancelled') NOT NULL DEFAULT 'queued',
  `attempt_count` int unsigned NOT NULL DEFAULT '0',
  `model_name` varchar(100) DEFAULT NULL,
  `model_version` varchar(100) DEFAULT NULL,
  `predicted_wear_um` decimal(12,5) DEFAULT NULL,
  `predicted_type` varchar(100) DEFAULT NULL,
  `wear_status` enum('normal','warning','danger') DEFAULT NULL,
  `error_code` varchar(64) DEFAULT NULL,
  `error_message` varchar(255) DEFAULT NULL COMMENT '비밀정보 없는 짧은 오류 설명',
  `queued_at` datetime(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  `started_at` datetime(6) DEFAULT NULL,
  `finished_at` datetime(6) DEFAULT NULL,
  `updated_at` datetime(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) ON UPDATE CURRENT_TIMESTAMP(6),
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_monitoring_inference_run_id` (`run_id`),
  UNIQUE KEY `uq_monitoring_inference_occurrence` (`session_id`,`playback_generation`,`cycle_number`,`set_number`,`position`),
  KEY `idx_monitoring_inference_queue` (`status`,`queued_at`,`id`),
  KEY `idx_monitoring_inference_measurement` (`measurement_id`,`queued_at`),
  CONSTRAINT `fk_monitoring_inference_measurement` FOREIGN KEY (`measurement_id`) REFERENCES `measurements` (`id`),
  CONSTRAINT `chk_monitoring_inference_completed` CHECK ((((`status` = _utf8mb4'completed') and (`predicted_wear_um` is not null) and (`predicted_type` is not null) and (`wear_status` is not null) and (`model_name` is not null) and (`model_version` is not null) and (`finished_at` is not null)) or ((`status` <> _utf8mb4'completed') and (`predicted_wear_um` is null) and (`predicted_type` is null) and (`wear_status` is null)))),
  CONSTRAINT `chk_monitoring_inference_identity` CHECK (((`cycle_number` >= 1) and (`set_number` between 4 and 11))),
  CONSTRAINT `chk_monitoring_inference_wear` CHECK (((`predicted_wear_um` is null) or (`predicted_wear_um` >= 0)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='공통 재생의 세션/재시작/회차/Set/측정별 실제 AI 추론 대기·결과';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `monitoring_inference_runs`
--

LOCK TABLES `monitoring_inference_runs` WRITE;
/*!40000 ALTER TABLE `monitoring_inference_runs` DISABLE KEYS */;
/*!40000 ALTER TABLE `monitoring_inference_runs` ENABLE KEYS */;
UNLOCK TABLES;

--
-- Table structure for table `monitoring_items`
--

DROP TABLE IF EXISTS `monitoring_items`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `monitoring_items` (
  `set_number` int unsigned NOT NULL,
  `position` int unsigned NOT NULL,
  `measurement_id` bigint unsigned NOT NULL,
  `image_name` varchar(255) NOT NULL,
  `sensor_name` varchar(255) DEFAULT NULL,
  `start_ms` bigint unsigned NOT NULL,
  `duration_ms` bigint unsigned NOT NULL,
  `playback_mode` enum('sensor','image_only') NOT NULL,
  `message` varchar(255) DEFAULT NULL,
  PRIMARY KEY (`set_number`,`position`),
  KEY `fk_monitoring_measurement` (`measurement_id`),
  CONSTRAINT `fk_monitoring_measurement` FOREIGN KEY (`measurement_id`) REFERENCES `measurements` (`id`),
  CONSTRAINT `chk_monitoring_duration` CHECK ((`duration_ms` > 0)),
  CONSTRAINT `chk_monitoring_set` CHECK ((`set_number` between 4 and 11))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `monitoring_items`
--

LOCK TABLES `monitoring_items` WRITE;
/*!40000 ALTER TABLE `monitoring_items` DISABLE KEYS */;
/*!40000 ALTER TABLE `monitoring_items` ENABLE KEYS */;
UNLOCK TABLES;

--
-- Table structure for table `monitoring_playback_gates`
--

DROP TABLE IF EXISTS `monitoring_playback_gates`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `monitoring_playback_gates` (
  `set_number` int unsigned NOT NULL,
  `session_id` char(36) NOT NULL,
  `playback_generation` bigint unsigned NOT NULL,
  `cycle_number` bigint unsigned NOT NULL DEFAULT '1',
  `position` int unsigned NOT NULL,
  `measurement_id` bigint unsigned NOT NULL,
  `phase` enum('playing','waiting','showing') NOT NULL DEFAULT 'playing',
  `phase_elapsed_ms` bigint unsigned NOT NULL DEFAULT '0',
  `phase_started_at` datetime(6) DEFAULT NULL,
  `updated_at` datetime(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) ON UPDATE CURRENT_TIMESTAMP(6),
  PRIMARY KEY (`set_number`),
  KEY `idx_gate_occurrence` (`session_id`,`playback_generation`,`cycle_number`,`set_number`,`position`),
  KEY `fk_gate_measurement` (`measurement_id`),
  CONSTRAINT `fk_gate_measurement` FOREIGN KEY (`measurement_id`) REFERENCES `measurements` (`id`),
  CONSTRAINT `chk_gate_cycle` CHECK ((`cycle_number` >= 1)),
  CONSTRAINT `chk_gate_set` CHECK ((`set_number` between 4 and 11))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='공통 재생에서 Set별 센서 재생·AI 결과 대기·3초 표시 단계';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `monitoring_playback_gates`
--

LOCK TABLES `monitoring_playback_gates` WRITE;
/*!40000 ALTER TABLE `monitoring_playback_gates` DISABLE KEYS */;
/*!40000 ALTER TABLE `monitoring_playback_gates` ENABLE KEYS */;
UNLOCK TABLES;

--
-- Table structure for table `monitoring_state`
--

DROP TABLE IF EXISTS `monitoring_state`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `monitoring_state` (
  `id` tinyint unsigned NOT NULL,
  `session_id` char(36) DEFAULT NULL,
  `status` enum('idle','running','paused') NOT NULL DEFAULT 'idle',
  `elapsed_ms` bigint unsigned NOT NULL DEFAULT '0',
  `resumed_at` datetime(6) DEFAULT NULL,
  `revision` bigint unsigned NOT NULL DEFAULT '0',
  `playback_generation` bigint unsigned NOT NULL DEFAULT '0' COMMENT '동일 세션 재시작 구분값',
  PRIMARY KEY (`id`),
  CONSTRAINT `chk_monitoring_clock` CHECK ((((`status` = _utf8mb4'running') and (`resumed_at` is not null)) or ((`status` <> _utf8mb4'running') and (`resumed_at` is null)))),
  CONSTRAINT `chk_monitoring_singleton` CHECK ((`id` = 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `monitoring_state`
--

LOCK TABLES `monitoring_state` WRITE;
/*!40000 ALTER TABLE `monitoring_state` DISABLE KEYS */;
/*!40000 ALTER TABLE `monitoring_state` ENABLE KEYS */;
UNLOCK TABLES;

--
-- Table structure for table `predictions`
--

DROP TABLE IF EXISTS `predictions`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `predictions` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT 'AI 예측 결과를 구분하는 내부 기본키(PK)',
  `measurement_id` bigint unsigned NOT NULL COMMENT '예측 대상 측정 기록의 ID(measurements.id)',
  `predicted_wear_um` decimal(12,5) NOT NULL COMMENT 'AI 모델이 예측한 공구 마모량(단위 µm)',
  `predicted_type` varchar(100) DEFAULT NULL COMMENT 'AI 모델이 예측한 공구 마모 유형',
  `model_name` varchar(100) NOT NULL COMMENT '예측에 사용한 AI 모델의 이름(MLflow 등록 모델명)',
  `model_version` varchar(100) NOT NULL COMMENT '예측에 사용한 AI 모델의 버전(MLflow 등록 모델의 고정 버전 번호)',
  `warning_threshold_um` decimal(12,5) NOT NULL DEFAULT '50.00000' COMMENT '경고 상태 판정에 사용한 마모량 임계값(단위 µm)',
  `danger_threshold_um` decimal(12,5) NOT NULL DEFAULT '90.00000' COMMENT '위험 상태 판정에 사용한 마모량 임계값(단위 µm)',
  `status` enum('normal','warning','danger') NOT NULL COMMENT '예측 마모량과 임계값을 기준으로 판정한 상태(normal, warning, danger)',
  `predicted_at` datetime(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) COMMENT 'AI 모델의 예측 결과가 DB에 기록된 시각',
  PRIMARY KEY (`id`),
  KEY `idx_predictions_measurement_time` (`measurement_id`,`predicted_at`),
  CONSTRAINT `fk_predictions_measurement` FOREIGN KEY (`measurement_id`) REFERENCES `measurements` (`id`),
  CONSTRAINT `chk_predicted_wear` CHECK ((`predicted_wear_um` >= 0)),
  CONSTRAINT `chk_prediction_status` CHECK ((((`status` = _utf8mb4'normal') and (`predicted_wear_um` < `warning_threshold_um`)) or ((`status` = _utf8mb4'warning') and (`predicted_wear_um` >= `warning_threshold_um`) and (`predicted_wear_um` < `danger_threshold_um`)) or ((`status` = _utf8mb4'danger') and (`predicted_wear_um` >= `danger_threshold_um`)))),
  CONSTRAINT `chk_prediction_thresholds` CHECK (((`warning_threshold_um` >= 0) and (`danger_threshold_um` > `warning_threshold_um`)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='측정 기록별 AI 모델 예측 결과와 사용 모델 정보 및 예측 당시 위험도 판정 이력을 관리하는 테이블';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `predictions`
--

LOCK TABLES `predictions` WRITE;
/*!40000 ALTER TABLE `predictions` DISABLE KEYS */;
/*!40000 ALTER TABLE `predictions` ENABLE KEYS */;
UNLOCK TABLES;

--
-- Table structure for table `tool_sets`
--

DROP TABLE IF EXISTS `tool_sets`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `tool_sets` (
  `set_id` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT '공구 Set 정보를 구분하는 내부 기본키(PK)',
  `set_number` int unsigned NOT NULL COMMENT 'MATWI 데이터셋의 공구 Set 번호',
  `set_name` varchar(50) NOT NULL COMMENT '공구 Set 이름(예: Set 5)',
  `vc` varchar(50) DEFAULT NULL COMMENT '절삭 속도(원본 sets.csv의 Vc)',
  `n` varchar(50) DEFAULT NULL COMMENT '주축 회전 속도(원본 sets.csv의 n)',
  `fz` varchar(50) DEFAULT NULL COMMENT '날당 이송량(원본 sets.csv의 fz)',
  `vf` varchar(50) DEFAULT NULL COMMENT '분당 이송 속도(원본 sets.csv의 Vf)',
  `ae` varchar(50) DEFAULT NULL COMMENT '반경 방향 절삭 깊이(원본 sets.csv의 Ae)',
  `ap` varchar(50) DEFAULT NULL COMMENT '축 방향 절삭 깊이(원본 sets.csv의 Ap)',
  `material` varchar(100) DEFAULT NULL COMMENT '가공 대상 소재명',
  `crop` varchar(100) DEFAULT NULL COMMENT '이미지 전처리에 사용하는 원본 크롭 좌표',
  `coating` varchar(100) DEFAULT NULL COMMENT '공구의 코팅 정보',
  `z` int unsigned DEFAULT NULL COMMENT '공구의 절삭날 개수(원본 sets.csv의 z)',
  `created_at` datetime(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) COMMENT '공구 Set 정보가 DB에 등록된 시각',
  PRIMARY KEY (`set_id`),
  UNIQUE KEY `uq_tool_sets_number` (`set_number`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='MATWI 공구 Set별 가공 조건 및 이미지 전처리 기준 정보를 관리하는 테이블';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `tool_sets`
--

LOCK TABLES `tool_sets` WRITE;
/*!40000 ALTER TABLE `tool_sets` DISABLE KEYS */;
/*!40000 ALTER TABLE `tool_sets` ENABLE KEYS */;
UNLOCK TABLES;

--
-- Table structure for table `wear_labels`
--

DROP TABLE IF EXISTS `wear_labels`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `wear_labels` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT '마모 정답 라벨을 구분하는 내부 기본키(PK)',
  `measurement_id` bigint unsigned NOT NULL COMMENT '정답 라벨이 속한 측정 기록의 ID(measurements.id)',
  `original_wear_um` decimal(12,5) DEFAULT NULL COMMENT '전문가가 판정한 실제 마모량(원본 labels.csv의 wear, 단위 µm)',
  `original_type` varchar(100) DEFAULT NULL COMMENT '실제 마모 유형(원본 labels.csv의 type)',
  `created_at` datetime(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) COMMENT '마모 정답 라벨이 DB에 등록된 시각',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_wear_labels_measurement` (`measurement_id`),
  CONSTRAINT `fk_wear_labels_measurement` FOREIGN KEY (`measurement_id`) REFERENCES `measurements` (`id`),
  CONSTRAINT `chk_original_wear_nonnegative` CHECK (((`original_wear_um` is null) or (`original_wear_um` >= 0)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='측정 기록에 대응하는 전문가 판정 실제 마모량(µm)과 마모 유형을 관리하는 정답 라벨 테이블';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `wear_labels`
--

LOCK TABLES `wear_labels` WRITE;
/*!40000 ALTER TABLE `wear_labels` DISABLE KEYS */;
/*!40000 ALTER TABLE `wear_labels` ENABLE KEYS */;
UNLOCK TABLES;
/*!40103 SET TIME_ZONE=@OLD_TIME_ZONE */;

/*!40101 SET SQL_MODE=@OLD_SQL_MODE */;
/*!40014 SET FOREIGN_KEY_CHECKS=@OLD_FOREIGN_KEY_CHECKS */;
/*!40014 SET UNIQUE_CHECKS=@OLD_UNIQUE_CHECKS */;
/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
/*!40111 SET SQL_NOTES=@OLD_SQL_NOTES */;

-- Dump completed on 2026-11-30  3:16:31
