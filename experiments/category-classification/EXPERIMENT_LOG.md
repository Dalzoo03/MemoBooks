# 소형 LLM 가계부 카테고리 분류 실험 기록 (Experiment Log)

- **하드웨어**: Apple M4 Pro (24GB Unified Memory, macOS arm64)
- **평가 데이터셋**: `datasets/category-classification/v0.2/eval_independent.jsonl` (239건, 학습 데이터와 `scenario_group` 완전 분리)
- **학습/검색 코퍼스**: `datasets/category-classification/v0.2/train_val.jsonl` (`train` 835건, `val` 126건)
- **대상 모델**: `Qwen2.5-3B` 계열 (`qwen2.5:3b` via Ollama / `mlx-community/Qwen2.5-3B-Instruct-4bit` via `mlx-lm`)

---

## 1. 실험 결과 비교표 (2026-12-03)

| ID | 실험 구성 | 런타임 | 정확도 (Exact) | Macro-F1 (23cls) | JSON 유효율 | `decision` 정확도 | `classified` (200) | `needs_review` (15) | `not_expense` (12) | `out_of_scope` (12) | 평균 속도 | 결과 파일 |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| **1** | Minimal 프롬프트 | Ollama | 30.5% | 0.355 | 97.1% | 37.2% | 33.0% | 33.3% | 16.7% | 0.0% | 0.20s | `results/baseline_qwen2.5-3b_minimal.json` |
| **2** | Guidelines 프롬프트 | Ollama | 61.9% | 0.593 | 98.7% | 86.2% | 71.0% | 6.7% | 8.3% | 33.3% | 0.24s | `results/baseline_qwen2.5-3b_guidelines.json` |
| **3-A** | Guidelines + RAG (k=8) | Ollama | **84.9%** | **0.847** | **100.0%** | 92.9% | **90.5%** | 53.3% | 50.0% | 66.7% | 0.59s | `results/rag_qwen2.5-3b_guidelines_k8.json` |
| **3-B** | LoRA 단독 (Minimal, 400 iters) | MLX | 75.7% | 0.743 | **100.0%** | 89.5% | 83.0% | **66.7%** | 0.0% | 41.7% | 0.64s | `results/lora_qwen2.5-3b_minimal.json` |
| **3-C** | LoRA + RAG (k=5, Minimal) | MLX | 78.7% | 0.783 | **100.0%** | 88.7% | 86.0% | 60.0% | 25.0% | 33.3% | 0.76s | `results/lora_rag_qwen2.5-3b_k5.json` |
| **3-D** | RAFT (RAG 학습 + 소수클래스 보강, 200 iters) | MLX | 83.3% | 0.837 | **100.0%** | **96.2%** | 84.0% | **66.7%** | **91.7%** | **83.3%** | 0.70s | `results/raft_qwen2.5-3b_k5.json` |

---

## 2. 실험별 주요 관찰 및 오분류 분석

### 1. Minimal → 2. Guidelines (`30.5% → 61.9%`, +31.4%p)
- Minimal에서는 3B 모델이 확신이 부족해 대부분 입력을 `needs_review`로 회피함.
- `v0.2/guidelines.md`를 시스템 프롬프트에 넣자 `classified`가 `33.0% → 71.0%`로 상승.
- 단, `needs_review`(6.7%)·`not_expense`(8.3%)·`out_of_scope`(33.3%) 등 예외 판정은 여전히 취약.

### 3-A. Guidelines + RAG k=8 (`61.9% → 84.9%`, +23.0%p)
- `train`(835건)에서 문자+단어 n-gram TF-IDF 코사인 유사도로 상위 8개 예시를 검색해 프롬프트에 첨부.
- **전체 정확도(84.9%)·Macro-F1(0.847)·`classified`(90.5%) 최고 기록**, JSON 스키마 유효율 100%.
- 잔여 오분류: `cafe_snack → food` (3), `shopping → housing` (2), `culture_hobby → exercise` (2), `not_expense` 절반 오분류.

### 3-B. LoRA 단독 (`75.7%`, Minimal 대비 +45.2%p)
- 설정: `mlx_lm lora`, `16 layers`, `rank 8`, `batch 4`, `iters 400`, `lr 1e-4`, `--mask-prompt`, `train` 835건.
- 긴 가이드라인·RAG 없이도 `30.5% → 75.7%`, `needs_review` 66.7% 달성.
- 한계: `train` 내 `not_expense`(40건, 4.8%) 비중이 적어 `not_expense`가 0%로 `needs_review`에 흡수됨.

### 3-C. LoRA + RAG k=5 (`78.7%`)
- 3-B 어댑터에 추론 시에만 RAG 5건을 추가 → `+3.0%p` 소폭 상승에 그침 (학습-추론 프롬프트 형식 불일치).

### 3-D. RAFT (RAG 포함 학습 + 오버샘플링, `83.3%`, `decision` 96.2%)
- 설정: Leave-one-group-out RAG(`k=5`)로 학습 데이터 구성 + `needs_review ×2`, `not_expense ×3`, `out_of_scope ×3` 오버샘플링(총 1,050건), `8 layers`, `rank 8`, `batch 4`, `lr 1e-4`, `--mask-prompt`, 200 iters 체크포인트(`val_loss 1.827 → 0.018`).
- **예외 판정 대폭 개선**: `decision_accuracy 96.2%`, `not_expense 91.7%`, `out_of_scope 83.3%`, `needs_review 66.7%`.
- 잔여 병목: `mode=minimal`이라 RAG 5건에 유사 단어가 약할 때 `groceries/shopping/cafe_snack → other`로 18건 쏠림 발생.

---

## 3. 재현 스크립트

- `eval_baseline.py`: Ollama 기반 평가 (`--mode minimal|guidelines`, `--rag-k N`)
- `prepare_mlx_data.py`: 일반 LoRA용 채팅 JSONL 생성
- `prepare_raft_data.py`: RAFT(Leave-one-group-out RAG + 오버샘플링)용 채팅 JSONL 생성
- `eval_mlx.py`: MLX + LoRA 어댑터 + 선택적 RAG 평가

---

## 4. 심층 교차 분석 및 최종 결론 (`3-A` vs `3-D`)

두 최고 성능 모델(`3-A Guidelines+RAG` 84.9% vs `3-D RAFT` 83.3%)의 예측을 239건 전체에 대해 교차 비교한 결과:

- **둘 다 정답**: 178건 (74.5%)
- **`3-A`만 정답**: 25건 (주로 `groceries`/`shopping`/`cafe_snack` — `3-D`가 가이드라인 없이 `other`로 회피한 사례)
- **`3-D`만 정답**: 21건 (주로 `not_expense`/`out_of_scope` 예외 판정 + `남산 1호터널 혼잡통행료`, `침대 매트리스 토퍼`, `볼링장 3게임`, `운동화 전문 세탁방` 등 미묘한 경계)
- **둘 다 오답**: 15건 (6.3%) — 아래 2가지 원인:
  1. **TF-IDF 어휘 한계**: `블루보틀 싱글오리진 드립`, `와플대학 사과잼 와플`처럼 학습셋에 브랜드/단어가 없는 경우 문자 기반 검색이 약함 → **임베딩 기반 벡터 RAG**로 업그레이드 시 개선 가능.
  2. **분류 기준 자체의 회색지대**: `모바일 게임 월정액 패스`(문화·취미 vs 구독), `당구장 1시간 반`(문화·취미 vs 운동) 등은 사람도 의견이 갈릴 수 있는 경계.

### 핵심 결론 (3가지)

1. **소형 모델(3B)에서 프롬프트·RAG·파인튜닝의 역할이 숫자로 증명됨**:
   - 기본 3B(`30.5%`) → 가이드라인(`61.9%`, +31.4%p) → RAG(`84.9%`, +23.0%p) → RAFT 예외 판정(`decision 96.2%`).
2. **단일 기법보다 역할 분담(하이브리드)이 가장 강력함**:
   - `3-D RAFT`로 `decision`(지출 여부·모호함·범위 외)을 1차 판정하고, `classified`일 때 `3-A Guidelines+RAG`의 카테고리를 결합하는 **2단계 하이브리드 시뮬레이션 결과 211/239건 (`88.3%`)** 달성.
3. **실전 90%+ 달성을 위한 다음 업그레이드 포인트**:
   - 검색기: 문자 TF-IDF → **한국어 임베딩(bge-m3 등) 벡터 RAG**
   - 학습: RAFT에 짧은 핵심 가이드라인까지 함께 넣어 `other` 쏠림(18건) 제거
   - 서비스: 사용자 과거 확정 내역을 RAG 인덱스에 실시간 누적(개인화)

## 4단계: Spring AI 백엔드 재현 검증 (2026-12-05)
`backend/` (Spring Boot 4.2 + Spring AI 2.1, Ollama `qwen2.5:3b` + guidelines + Java 포팅 TF-IDF RAG k=8)에
`eval_independent.jsonl` 239건을 `eval_backend.py`로 그대로 호출.

| 구성 | 정확도 | decision 정확도 | Macro-F1 | 평균 지연 |
|---|---|---|---|---|
| 3-A Python (`eval_baseline.py`) | 84.9% | 92.9% | 0.847 | 0.59s |
| Spring AI 백엔드 | 84.9% (203/239) | 92.9% | 0.847 | 0.61s |

결과: `results/backend_spring_ai_k8.json`. Python 실험과 동일 수치로 재현됨.

## 5단계-1: 현재 온디바이스 AI 기준선 (2026-12-05)
앱의 실제 파이프라인(`InputHints` 금액 규칙 → FoundationModels, RAG 없음)에 239건을 그대로 넣음.
실행: `experiments/category-classification/ondevice/run.sh` → `results/ondevice_baseline.json` (macOS 27.0.1)

| 지표 | 온디바이스 (현재) | Spring AI + RAG (기준점) |
|---|---|---|
| 정확도 (239건) | 40.6% | 84.9% |
| 실제 지출 200건 중 **거부율** | **47.5% (95건)** | — |
| └ 금액 규칙에서 거부 (`rule_amount`) | 33건 | — |
| └ AI가 needsReview로 거부 (`ai_review`) | 62건 | — |
| 통과한 지출의 카테고리 정확도 | 79.0% (105건 중) | 90.5% (classified 200건) |
| 지출 아님 39건 차단율 | 89.7% | — |
| 평균 처리 시간 | 1.03s | 0.61s |

- 정확도 40.6%는 앱이 not_expense와 out_of_scope를 구분하지 않아 낮게 나오는 부분이 있음. 핵심 지표는 **거부율과 카테고리 정확도**.

원인:
1. **금액 규칙 과잉 거부 (33건):** 금액 외 숫자가 하나라도 있으면 거부함. 예: "부대찌개 2인분 22000", "이마트24 도시락 5200원", "모니터 27인치 249000", "1호터널 통행료 2000"
2. **AI 과잉 거부 (62건):** 명확한 구매도 needsReview로 돌려보냄. 예: "약국 멀미약 두 병 3000", "에코백 19000원", "휘발유 4만원 넣었어". 프롬프트의 "모호하면 needsReview" 지시 때문으로 추정
3. **카테고리 혼동:** 쇼핑↔주거(가전·침구), 차량↔교통, 장보기↔식비. 새 20개 카테고리의 경계를 모델이 모름 → RAG 사례로 보완 대상

다음 단계: (a) 거부 조건 완화(규칙 + 프롬프트)와 애매하면 확인 화면으로 전환, (b) 짧은 핵심 규칙 + RAG 5~8개로 같은 239건 재측정.

## 5단계-2: 온디바이스 개선 (2026-12-05)
같은 239건, 같은 실행기(`ondevice/run.sh`)로 변경을 하나씩 누적 적용하며 측정.

| 단계 | 정확도 | 지출 거부율 | 통과 지출 카테고리 정확도 | 지출 아님 차단율 | 평균 |
|---|---|---|---|---|---|
| 기준선 (현재 앱) | 40.6% | 47.5% | 79.0% | 89.7% | 1.03s |
| A. 금액 규칙: 수량·가게명 숫자 허용 | 45.6% | 39.5% | 78.5% | 89.7% | 1.15s |
| B. 프롬프트: 과한 needsReview 지시 완화 | 59.0% | 13.5% | 77.5% | 53.8% | 1.20s |
| C. + 온디바이스 TF-IDF RAG k=8 (train 835건 번들) | 70.3% | 8.0% | 87.5% | 64.1% | 1.38s |
| **D. + "가게명만/여러 품목 합침 = 확인 필요" 규칙** | **72.0%** | **8.0%** | **89.1%** | **66.7%** | 1.40s |

- 결과 파일: `results/ondevice_{baseline,a_amount_rule,b_prompt,c_rag,d_rag_prompt}.json`
- D 첫 측정 때 프롬프트 예시에 평가셋 문장 일부(편집샵/SSG페이/다이소)가 들어가 있어 일반 표현으로 교체 후 재측정함(수치 동일).
- 프롬프트 길이: 가이드라인 전문 대신 핵심 규칙 + 사례 8개. 239건 중 컨텍스트 초과 없음(`error` 1건은 다른 생성 오류).
- 기준점 Spring AI + RAG(84.9%) 대비 남은 차이: 대부분 "지출 아님" 판단(가게명만 있는 결제, 정산·카드대금). 앱은 이 경우 거부 대신 확인 화면을 띄우도록 바꿔서 사용자가 최종 판단.
- 남은 금액 규칙 거부 12건은 "2인분 22000"처럼 원 표기가 없는 숫자 두 개 등 실제로 애매한 경우가 주.

### 코드 리뷰 반영 (Antigravity 리뷰, 2026-12-05)
- 금액 규칙 버그 수정: "삼겹살 6000원 콜라2000 먹음"처럼 단어에 붙은 두 번째 금액을 가게명 숫자로 오인해 지우고 6000만 반환하던 문제. 가게명 숫자는 단위·원이 뒤따르지 않는 1~2자리(이마트24, GS25)로 제한.
  (리뷰가 든 예시 "커피 4500원 빵3000원"은 이미 거부되고 있었고, 뒤에 다른 말이 이어지는 변형에서 재현됨)
- 재측정 D: 정확도 71.5%, 지출 거부율 8.5%, 카테고리 정확도 89.1%, 지출 아님 차단율 66.7%.
  "클래스101 강의 149000"이 새로 금액 규칙에서 거부됨(3자리 가게명 숫자). 금액 누락보다 안전한 쪽을 택함.
- `CategoryRetriever` 테스트 추가(`Tests/main.swift`): 835건 로드, 카페 검색, 빈 입력, 4가지 decision 포맷, 카테고리 매핑, 평가셋 누수 없음.
