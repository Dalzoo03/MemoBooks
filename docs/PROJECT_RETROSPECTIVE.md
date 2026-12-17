# MemoBooks (OwlLog) 프로젝트 회고 · 의사결정 · 트러블슈팅 정리

> **기간**: 2026-12-01 ~ 2026-12-16  
> **최종 기준 커밋**: `dev` @ `fc54697` (PR #1 ~ PR #8 병합 완료)  
> **관련 상세 문서**: [docs/PORTFOLIO_CASE_STUDY.md](PORTFOLIO_CASE_STUDY.md) · [docs/work-log.md](work-log.md) · [experiments/category-classification/EXPERIMENT_LOG.md](../experiments/category-classification/EXPERIMENT_LOG.md)

---

## 1. 시작 배경 및 문제인식

1. **가계부 입력 피로도**: 매일 금액·날짜·카테고리를 일일이 선택하는 번거로움 때문에 가계부 작성이 중단되는 문제를 `"어제 스벅 아아 4500원"` 같은 한 줄 자연어/음성 입력으로 줄이고자 함.
2. **기존 온디바이스 AI의 실사용 한계**: Apple `FoundationModels`를 그대로 적용했을 때, 낯선 상호나 수량·숫자가 섞인 입력에서 **실제 지출의 47.5%를 거부**했고 카테고리 오분류가 잦았음. 또한 소형 LLM은 금액 합계·날짜 계산에서 산수 오류를 보임.
3. **정량적 AI 엔지니어링 검증 목표**: 프롬프트·RAG·LoRA·RAFT를 감이 아니라 **동일한 독립 평가셋(239건)** 위에서 수치로 비교 검증하고, 실제 개인 가계부 앱에 가장 적합한 아키텍처를 선택하는 것이 목표였음.

---

## 2. 핵심 판단 및 의사결정 (선택 · 근거 · 포기한 대안)

### 결정 1. 독립 평가셋 분리 (`v0.1` 220건 → `v0.2` 1,200건)
- **선택**: `v0.1` 220건 스냅샷을 보존하고, `v0.2` 1,200건을 `train`(835) / `val`(126) / `eval_independent`(239)로 분리. `validate.py`로 `scenario_group` 교차 누수 0건과 정규화 텍스트 중복 0건을 강제.
- **포기한 대안**: 소규모 초안 데이터로 학습과 평가를 겸하는 방식 → 데이터 누수로 성능 개선 착시 발생.

### 결정 2. "코드가 계산, AI가 해석" 역할 분리
- **선택**: 원화 금액 파싱(`InputHints`), 날짜 계산, 월간 소비 집계(`SpendingSummary`: 총액·전월 대비·일평균·월말 예상·요일 패턴·Top 5)는 100% Swift 결정론적 코드가 수행. AI는 카테고리 분류와 집계 숫자 기반 자연어 소비 조언만 담당.
- **포기한 대안**: 거래 내역 전체를 LLM에 던져 합계와 분석을 한 번에 맡기는 방식 → 소형 모델의 산수 오류와 4,096 토큰 컨텍스트 초과 위험.

### 결정 3. Spring AI 서버 → 100% 서버리스 온디바이스(Swift TF-IDF RAG) 전환
- **선택**: Python/Java(Spring AI + Ollama `qwen2.5:3b` + RAG k=8)에서 **84.9%** 정확도를 검증한 뒤, 동일한 80줄 TF-IDF 검색기와 835건 번들 코퍼스(64KB)를 Swift(`CategoryRetriever.swift`)로 포팅해 **서버 없이 iPhone 안에서 완결**. 앱 내 `ServerClassifier`와 `NSAllowsLocalNetworking`은 완전 제거하고, `backend/`·`experiments/`는 오프라인 정확도 비교 기준점으로만 보존.
- **포기한 대안**: 사용자가 매번 Mac에서 Spring AI + Ollama 서버를 켜서 연동하는 방식 → 일상 가계부 실사용 불가, 개인 금융 메모 외부 미전송 원칙 및 App Store 심사 깔끔함 저해.

### 결정 4. 모호한 입력은 거부 대신 확인 화면(`mustPickCategory`)
- **선택**: `needsReview`나 가드레일이 발생해도 `InputHints.amount`로 금액이 확인되면 오류로 막지 않고 미리보기 + `"카테고리를 직접 골라주세요"`로 유도.
- **포기한 대안**: 애매한 입력을 오류로 차단하거나 `기타`로 자동 저장 → 높은 거부율(47.5%) 또는 잘못된 장부 데이터 누적.

### 결정 5. 개인화 RAG 자기 강화 방지 & 원문 우선 검색
- **선택**: AI가 자동 분류한 뒤 수정되지 않은 행은 제외하고, **직접 입력 또는 사용자가 카테고리를 선택·수정한 행**만 개인화 RAG 대상에 포함. 모델 요약 `memo` 대신 **사용자 원문 `rawInput`**을 우선 검색.
- **포기한 대안**: 모든 저장 행에 `+0.1` 가산점 부여 → AI 오분류가 다음 검색 1순위로 재노출되어 오분류를 스스로 강화하는 위험.

---

## 3. 주요 트러블슈팅 기록

| # | 증상 | 원인 | 해결 및 검증 |
| --- | --- | --- | --- |
| 1 | `v0.1` `other(기타)`가 반려동물·기부만 예측 | `other` 10/10건이 반려동물(6)·기부(4)에 100% 편중 | `v0.2`에 세탁·수선·택배·인쇄·보관함 등 보강 → 반려동물·기부 비중 **100% → 34.0%** |
| 2 | 3B LoRA에서 `not_expense` 정확도 0% | `train` 중 `not_expense` 비중 4.8%(40건) + 학습 시 RAG 미포함(형식 불일치) | **RAFT**(Leave-one-group-out RAG 포함 학습 + 소수 클래스 오버샘플링) 적용 → `not_expense` **91.7%**, `decision` **96.2%** |
| 3 | `"커피 4500원 빵3000원"` 입력 시 3,000원 누락 | `withoutQuantities`의 `(?<=[A-Za-z가-힣])[0-9]+`가 붙여 쓴 두 번째 금액까지 상호명 숫자로 삭제 | 1~2자리 비금액 숫자(`이마트24`, `GS25`)로 제한 + 회귀 테스트 추가 |
| 4 | 개인화 RAG가 최대 3건만 검색됨 | `EntryView` `@Query`에 `fetchLimit = 3`이 남아 `prefix(200)`이 무력화됨 | `fetchLimit = 200` + `createdAt` 보조 정렬로 수정, 최근 목록 UI만 `prefix(3)` 유지 |
| 5 | 접근성 큰 글씨에서 거래 행 잘림·탭바 겹침 | `LedgerRow`가 가로 `HStack` 고정 | `dynamicTypeSize.isAccessibilitySize` 세로 스택 전환 + `HistoryView` 하단 24pt 여백 → Simulator 재검증 PASS |
| 6 | 백업 복원 시 개인화 메타데이터 유실 | `BackupRecord`에 `rawInput`·`isCategoryUserConfirmed` 미포함 | optional 필드로 추가해 구버전 JSON 하위 호환 + roundtrip 보존 (SwiftData 21→22 checks) |
| 7 | 고정비 등록 fetch 실패 시 중복 생성 위험 & 월 경계 오류 | `(try? fetch) ?? []` fail-open 처리 및 다음 달 자정 포함 | `do/try/catch` fail-closed + 반열린 월 경계(`[monthStart, nextMonthStart)`) 적용 |
| 8 | 실기기 756건 테스트 UX 문제 & `showPreview` 오류 누락 | `-5.2899만` 소수 표기, 홈 입력 카드와 탭바 겹침, 직접 입력 시 AI 문구 노출, `if !showPreview` 안에 오류 배너 배치 | 정수 콤마·플로팅 `+` 바텀시트·추천 칩·전용 직접 입력 폼·`요약` 탭 AI 허브·4,096 토큰 초과 시 무-RAG 1회 재시도·오류 배너 상시 노출로 해결 |

---

## 4. 최종 정량 성과 요약

- **로컬 소형 LLM(3B) 실험 (`eval_independent.jsonl`, 239건)**:
  - Minimal `30.5%` → Guidelines `61.9%` → **Spring AI + RAG `84.9%`** (Macro-F1 `0.847`, JSON `100%`)
  - MLX RAFT: `83.3%`, **`decision` 정확도 `96.2%`** (2단계 하이브리드 오프라인 시뮬레이션 **`88.3%`**)
- **온디바이스 전환 (동일 239건)**:
  - 정확도: **`40.6% → 72.0%`** (+31.4%p)
  - 실제 지출 거부율: **`47.5% → 8.0%`** (-39.5%p)
  - 수락 시 카테고리 정확도: **`79% → 89%`** (+10%p)
- **최종 검증 (`dev` @ `fc54697`)**:
  - 빌드: iOS `MemoBooks` + Watch `MemoBooksWatch` **PASS 2/2**
  - 로직 테스트(`Tools/check.sh`): **PASS 8/8 runner** (명시 집계 **156/156 checks**)
  - 설정 외부 링크(`개인정보 처리방침`·`지원 및 문의`): **HTTP 200 OK**
  - iOS 앱 내 서버/로컬 네트워크 예외(`NSAllowsLocalNetworking`): **0건**
  - 미검증: 실기기 페어링 Apple Watch 전송 및 실제 iPhone 장기간 실사용 측정
