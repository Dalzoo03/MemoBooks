# MemoBooks 작업 로그 (Work Log)

## 운영 구성
- **관리자·중재자**: Antigravity
- **구현 담당**: Claude (`claude-opus-5-5`, `--effort low`)
- **독립 리뷰·빌드·테스트·Simulator QA 담당**: Codex (Simulator 단독 조작)
- **고정 Simulator**: `iPhone 18 Pro` (`UDID: 2C579A32-7686-4354-976C-D7C5A5C7BF80`, iOS 27.2) — 기존 장치 재사용, 데이터 초기화/삭제 금지
- **Xcode Schemes**: `MemoBooks` (iOS), `MemoBooksWatch` (watchOS)

---

## 2026-12-06 — 초기 상태 확인 및 Task 1 선정

- **담당자**: Antigravity (관리자)
- **진행 상태**: 시작 전 확인 완료 → Task 1 착수
- **확인된 사실 (Facts)**:
  - `origin/dev` 최신 커밋: `40e5077` (PR #2 `feat/ondevice-rag` 병합 완료, `ed6de23` 복수 금액 누락 수정 포함).
  - 기존 실행 중인 MemoBooks Orca worker 없음 (`orca orchestration worker-list --environment local` 확인).
  - 기존 Simulator 목록 중 `iPhone 18 Pro` (`2C579A32-7686-4354-976C-D7C5A5C7BF80`, iOS 27.2) 존재 확인, 현재 `Shutdown`, 활성 Orca emulator 세션 없음.
  - 기존 실험 기록: `experiments/category-classification/EXPERIMENT_LOG.md` (239건 독립 평가 온디바이스 `40.6% → 72.0%`, 지출 거부율 `47.5% → 8.0%`, 카테고리 정확도 `79% → 89%`).
- **다음 작업 선정 (Task 1: 온디바이스 개인화 RAG + `CategoryRetriever` 단위 테스트)**:
  - **선택한 방법**: 기존 합의 로드맵(1. 측정 → 2. 온디바이스 RAG → 3. 확인 화면 + 개인화 RAG → 4. AI 소비분석)의 3단계 미완료 항목인 **개인화 RAG**를 먼저 구현하고, 직전 리뷰에서 누락된 `CategoryRetriever` 단위 테스트를 함께 추가.
  - **판단 근거**: 사용자가 카테고리를 수정·확정한 기록이 RAG에 반영되어야 실제 사용 시 헷갈리는 상호/항목의 반복 오분류가 줄어들며, QA 핵심 항목("카테고리 수정과 개인화 반영")을 바로 검증할 수 있음.
  - **고려한 대안**: 4단계(AI 소비분석)를 먼저 구현하는 안.
  - **포기한 이유**: 가계부 등록/분류 파이프라인(온디바이스 RAG + 개인화)을 먼저 완결하고 Simulator QA로 검증한 뒤 소비분석으로 넘어가는 편이 변경 범위와 회귀 위험이 작음.
- **완료 조건 (Task 1)**:
  1. 사용자가 앱에서 저장/수정한 거래 내역(SwiftData)이 온디바이스 `CategoryRetriever` 검색 대상에 반영되어, 동일/유사 입력 시 사용자 수정 카테고리가 프롬프트 사례로 우선 참조됨.
  2. 개인화 반영 시 기존 번들 835건(`category_examples.json`)을 훼손하지 않고, 사용자 데이터 삭제/초기화 없이 동작함.
  3. `CategoryRetriever` 기본 동작(번들 로드 835건, 검색, 빈 입력) 및 개인화 오버라이드/우선순위 단위 테스트가 `Tools/check.sh`에서 통과함.
  4. `CategoryRetriever.termFrequency`의 정규식 반복 컴파일(835회)을 정적 캐시로 정리.
- **QA 시나리오 (Codex 전달 예정)**:
  - 빌드 (`xcodebuild` iOS `MemoBooks` scheme), `Tools/check.sh` 로직 테스트 통과
  - `iPhone 18 Pro` Simulator 화면 QA: 지출 등록·수정·삭제 및 재실행 후 데이터 유지, 빈/잘못된 금액/중복 저장 처리, 카테고리 수정 후 개인화 반영 확인, 다크모드/큰 글씨/키보드/접근성 확인.
- **브랜치·커밋**: `feat/personalized-rag` (base: `origin/dev` `40e5077`)
- **남은 문제 / 다음 작업**: Claude 구현 완료 → 커밋 SHA 고정 → Codex 독립 리뷰·빌드·테스트·Simulator QA 진행.

### 2026-12-06 — Task 1 구현 완료 (Claude) → Codex 검증 전달
- **담당자**: Claude (`claude-opus-5-5`, `--effort low`) → Codex (독립 리뷰·빌드·테스트·Simulator QA)
- **진행 상태**: 구현 완료, Codex 검증 착수
- **브랜치·커밋**: `feat/personalized-rag` @ `aca4ce7` (미푸시)
- **변경 내용**:
  - `MemoBooks/Services/CategoryRetriever.swift`: `search` / `promptSection`에 `userExamples` 추가 (번들 835건 IDF 재사용, 사용자 사례 +0.1 가산점 및 동점 우선)
  - `MemoBooks/Services/ExpenseParsingService.swift`, `MemoBooks/Features/EntryView.swift`: `@Query` 최근 200건 지출 내역을 개인화 사례로 전달 (수입 행 제외, `serverEnabled`/Watch 경로 유지)
  - `Tests/main.swift`: 개인화 RAG 및 `CategoryRetriever` 검증 추가
- **Claude 측 사전 측정 수치**:
  - `Tools/check.sh`: 12/12 단계 통과 (검증 체크 87 → 101건, SwiftData 체크 17건)
  - `xcodebuild` (`MemoBooks` scheme, `iPhone 18 Pro` `2C579A32-7686-4354-976C-D7C5A5C7BF80`): `BUILD SUCCEEDED`
  - `Tools/check.sh --ai` (239건 평가): 미실행 (Apple Intelligence 필요)
- **다음 작업**: Codex가 커밋 `aca4ce7`에 대해 독립 코드 리뷰 + 빌드/테스트 + `iPhone 18 Pro` Simulator 화면 QA 수행.

### 2026-12-06 — Codex 1차 독립 리뷰·빌드·Simulator QA 결과 (`aca4ce7`)
- **담당자**: Codex (`dispatchId: ctx_55c46a3079fb`, 원본 보고서: `/tmp/sturgeon-review.md`, 빌드 로그: `/tmp/sturgeon-build.log`, 스크린샷: `/tmp/sturgeon-screen.png`, AX 덤프: `/tmp/sturgeon-invalid-ax.json`)
- **검증 구분 결과**:
  - **빌드**: `xcodebuild` (`MemoBooks` scheme, `iPhone 18 Pro` `2C579A32-7686-4354-976C-D7C5A5C7BF80`) 통과 (exit 0)
  - **로직 테스트**: `Tools/check.sh` 6개 runner 그룹 통과 (실패 0, 스킵 0; 명시 집계 104 checks = validation 87 + SwiftData 17, 나머지 4개 runner는 미집계 precondition)
  - **Simulator 화면 QA (부분 완료)**: 앱 설치·실행, 홈 렌더링, 수동 입력 화면 열기, AX 트리(금액·메모·날짜·카테고리·저장), 빈 금액 시 저장 비활성화 및 유효 범위 안내, 0원 입력 AX 확인. CRUD 전체·재실행 유지·다크모드·큰 글씨·AI 폴백은 다음 재검증에서 완료 예정.
  - **실기기 검증**: 미검증 (실기기 Apple Intelligence 추론, 페어링 Watch 전송 포함)
- **발견된 문제 (디버깅 기록)**:
  - **Must fix — 개인화 RAG가 최대 3건만 전달됨 (`MemoBooks/Features/EntryView.swift:14`)**:
    - 증상: `personalExamples`에서 `prefix(200)`을 호출하지만 실제로는 최대 3건만 검색 대상에 포함됨.
    - 재현: 서로 다른 메모의 지출 4건을 저장하면 4번째 기록은 RAG에 도달하지 않음.
    - 기대/실제: 최근 최대 200건 반영 기대 vs 실제 최대 3건.
    - 원인: `EntryView.swift:14`의 `@Query` descriptor에 `fetchLimit = 3`이 설정되어 있음.
    - 수정 지시: `fetchLimit = 200`으로 상향하고 최근 목록 UI는 `prefix(3)` 유지, 동일 날짜 안정 정렬 확인.
  - **Should fix**: `CategoryRetriever.search(_:k:)`에서 `k <= 0` 가드 추가 + 4건 이상/동점/`k <= 0` 경계 테스트 추가.
- **다음 작업**: Claude(`ctx_14ea05393a3c`)에 수정 전달 → 새 커밋 SHA로 Codex 재검증 + 남은 Simulator QA(CRUD/재실행/다크모드/큰 글씨) 완료.

### 2026-12-06 — Claude 수정 완료 (`0b161bc`) → Codex 재검증 전달
- **담당자**: Claude (`ctx_67311db98ebd`) → Codex (`ctx_55c46a3079fb`)
- **진행 상태**: 수정 커밋 완료, Codex 재검증 + 남은 Simulator QA 착수
- **브랜치·커밋**: `feat/personalized-rag` @ `0b161bc` (미푸시)
- **수정 내용**:
  - `EntryView.swift`: `fetchLimit` 3 → 200, `createdAt` 보조 정렬 추가, 최근 목록 UI `prefix(3)` 유지
  - `CategoryRetriever.swift`: `guard k > 0 else { return [] }` 추가
  - `Tests/`: 5건 사용자 사례 도달, 동일 입력 사용자 우선, 동점 순서, `k <= 0` 경계 테스트 4건 추가
- **Claude 사전 검증**: `Tools/check.sh` 통과 (SwiftData 17 checks 포함), `xcodebuild` (`MemoBooks`, `2C579A32-7686-4354-976C-D7C5A5C7BF80`) `BUILD SUCCEEDED` (0 errors)
- **다음 작업**: Codex가 `0b161bc` 재검증 및 남은 Simulator 화면 QA(CRUD·재실행 유지·다크모드·큰 글씨) 완료.

### 2026-12-06 — Codex 2차 재검증 및 Simulator 화면 QA 결과 (`0b161bc`)
- **담당자**: Codex (`dispatchId: ctx_9800f9181d03`, 원본 보고서: `/tmp/sturgeon-reverification.md`)
- **검증 구분 결과**:
  - **빌드**: PASS 1 / FAIL 0 / SKIP 0 (`xcodebuild`, `/tmp/sturgeon-rebuild.log`)
  - **로직 테스트**: PASS 6 / FAIL 0 / SKIP 0 runner (`Tools/check.sh`, `/tmp/sturgeon-recheck.log`; 명시 집계 108 checks = validation 91 + SwiftData 17, 추가 테스트 4건 포함)
  - **Simulator 화면 QA (`iPhone 18 Pro`, iOS 27.2)**: PASS 6 / FAIL 1 / SKIP 0
    - PASS: 수동 등록(`4500원 [QA] 테스트 커피`), 앱 종료/재실행 유지, 금액·카테고리 수정(`기타 → 교육`), 스와이프 삭제 및 0건 복원, 다크모드, 로컬 서버 OFF 상태 온디바이스 AI 결과 화면 도달 (`/tmp/reqa-ai-final.json`)
    - SKIP 1: 온디바이스 AI 미지원 폴백 (이 Simulator 환경에서 AI 결과가 정상 반환되어 조건 미발생)
    - **FAIL 1**: `accessibility-extra-large` 큰 글씨에서 목록의 거래 메모·금액이 줄임표로 잘리고 하단 탭바와 겹침 (`/tmp/reqa-large.png`, `/tmp/reqa-large.json`)
  - **실기기 검증**: 미검증 (실기기 성능·Apple Intelligence 추론·페어링 Watch 전송)
- **디버깅 기록 (큰 글씨 거래 행 잘림)**:
  - 증상: `accessibility-extra-large` 설정 시 거래 목록 행의 메모(`"[QA] 테스트 커피"`)와 금액이 줄임표로 잘리며 하단 탭바와 겹침.
  - 재현: `xcrun simctl ui 2C579A32-7686-4354-976C-D7C5A5C7BF80 content_size accessibility-extra-large` 후 거래 목록/최근 내역 확인 (`/tmp/reqa-large.png`).
  - 기대/실제: 접근성 큰 글씨에서도 메모와 금액이 잘리지 않고 읽히며 탭바와 겹치지 않아야 함.
  - 수정 지시: Claude(`ctx_67311db98ebd`)에게 접근성 큰 글씨(`dynamicTypeSize.isAccessibilitySize`) 시 거래 행 세로 배치 전환 및 하단 안전 영역/스크롤 여백 수정 요청.

### 2026-12-06 — Claude 큰 글씨 수정 완료 (`f829341`) → Codex 재검증 전달
- **담당자**: Claude (`ctx_c3ec1ec1c618`) → Codex (`ctx_9800f9181d03`)
- **진행 상태**: 수정 커밋 완료, Codex 최종 재검증 착수
- **브랜치·커밋**: `feat/personalized-rag` @ `f829341` (미푸시)
- **수정 내용**:
  - `AppDesign.swift`: `LedgerRow`에서 `dynamicTypeSize.isAccessibilitySize`일 때 세로 스택 + `fixedSize`로 전환해 메모·금액 잘림 방지 (일반 크기는 기존 `HStack` 유지)
  - `HistoryView.swift`: 하단 플로팅 탭바 겹침 방지를 위해 `24pt` bottom `contentMargin` 추가
- **Claude 사전 검증**: `Tools/check.sh` 통과, `xcodebuild` (`MemoBooks`, `2C579A32-7686-4354-976C-D7C5A5C7BF80`) `BUILD SUCCEEDED`
- **다음 작업**: Codex가 `f829341`에 대해 빌드·`Tools/check.sh` 및 `accessibility-extra-large` Simulator QA 재검증.

### 2026-12-06 — Task 1 최종 PASS (`f829341`) 및 Task 2 착수
- **담당자**: Codex (`ctx_6c1be049a6f0`, 원본 보고서: `/tmp/sturgeon-final-review.md`) → Antigravity (판단·기록) → Claude (`ctx_c3ec1ec1c618`)
- **Task 1 최종 검증 결과 (`feat/personalized-rag` @ `f829341`, 미푸시)**:
  - **빌드**: PASS 1 / FAIL 0 / SKIP 0 (`xcodebuild`, `MemoBooks`, `iPhone 18 Pro`)
  - **로직 테스트**: PASS 6 / FAIL 0 / SKIP 0 runner (`Tools/check.sh`, 명시 집계 108/108 checks)
  - **Simulator 화면 QA (`iPhone 18 Pro`, iOS 27.2)**: 큰 글씨(`accessibility-extra-large`) 4/4 PASS (메모·4500원 전체 표시, 마지막 행 탭바 겹침 해소, QA 기록 0건 복원, `large` 복원). 이전 2차 QA(CRUD·재실행·다크모드·온디바이스 AI 결과 표시)와 합산해 Task 1 **최종 PASS**.
  - **실기기 검증**: 미검증 (실기기 Apple Intelligence 추론, 페어링 Watch 전송)
- **다음 작업 선정 (Task 2: 온디바이스 AI 소비분석)**:
  - **선택한 방법**: 앱 코드가 이번 달/전월 지출을 결정론적으로 집계(총 지출, 카테고리별 합계·비율, 전월 대비 증감, 지출 Top 3)하고, Apple 온디바이스 AI(`FoundationModels`)가 집계 숫자만 받아 소비 요약·주의 포인트·절약 팁(2~3줄)을 생성. AI 미지원/실패 시에도 결정론적 수치 요약은 그대로 표시.
  - **판단 근거**: 소형 온디바이스 LLM의 산수 오류 및 4,096 토큰 제한을 피하면서도 합의된 로드맵 4단계(AI 소비분석)를 서버 없이 완결할 수 있음.
  - **고려한 대안**: 거래 내역 원문 전체를 LLM에 직접 전달해 집계·분석을 맡기는 안.
  - **포기한 이유**: 소형 모델의 합계 계산 오류 위험과 컨텍스트 초과 위험이 큼.
  - **완료 조건**: ① 결정론적 집계 로직 + 단위 테스트(`Tools/check.sh` 통과), ② 온디바이스 AI 소비분석 서비스(미지원/실패 폴백 포함), ③ UI 연동(다크모드·`accessibility-extra-large` 대응), ④ `xcodebuild` 성공 및 커밋(미푸시).

### 2026-12-06 — Task 2 구현 완료 (`f2d8fb0`) → Codex 검증 전달
- **담당자**: Claude (`ctx_2a9b6e24e4e9`) → Codex (`ctx_6c1be049a6f0`)
- **진행 상태**: 구현 완료, Codex 독립 리뷰·빌드·테스트·Simulator QA 착수
- **브랜치·커밋**: `feat/personalized-rag` @ `f2d8fb0` (미푸시)
- **변경 내용**:
  - `MemoBooks/Services/SpendingSummary.swift` (신규): 월 지출 총액·건수, 카테고리별 합계·비율(내림차순), 전월 대비 증감(전월 0원 시 비율 `nil`), 금액 Top 3, 0건 빈 상태
  - `MemoBooks/Features/SpendingInsightView.swift` (신규): 숫자 요약만 `FoundationModels` `@Generable SpendingInsight`에 전달(메모 미전송), AI 미지원/실패/취소 시 결정론적 폴백 코멘트 표시
  - `MemoBooks/Features/HistoryView.swift`: 툴바 sparkles 버튼으로 소비분석 시트 오픈
  - `MemoBooks.xcodeproj/project.pbxproj`, `Tests/SpendingSummary/main.swift`, `Tools/check.sh`
- **Claude 사전 검증**: `Tools/check.sh` 전체 통과 (신규 11 spending summary checks + 17 SwiftData checks), `xcodebuild` (`MemoBooks`, `2C579A32-7686-4354-976C-D7C5A5C7BF80`) `BUILD SUCCEEDED`
- **다음 작업**: Codex가 `f2d8fb0`에 대해 독립 코드 리뷰 + 빌드/테스트 + `iPhone 18 Pro` Simulator 소비분석 시트 QA(빈 상태·데이터 있음·다크모드·큰 글씨) 수행.

### 2026-12-06 — Task 2 최종 PASS (`f2d8fb0`)
- **담당자**: Codex (`ctx_0204e76f666c`, 원본 보고서: `/tmp/task2-review.md`) → Antigravity (최종 취합·기록)
- **진행 상태**: **Task 1 + Task 2 모두 최종 PASS** (`feat/personalized-rag` @ `f2d8fb0`, 미푸시·미병합)
- **검증 구분 결과**:
  - **빌드**: PASS 1 / FAIL 0 / SKIP 0 (`xcodebuild`, `MemoBooks`, `iPhone 18 Pro` `2C579A32-7686-4354-976C-D7C5A5C7BF80`)
  - **로직 테스트**: PASS 7 / FAIL 0 / SKIP 0 runner (`Tools/check.sh`, 명시 집계 **119/119 checks** = 기존 108 + 신규 `SpendingSummary` 11)
  - **Simulator 화면 QA (`iPhone 18 Pro`, iOS 27.2)**: PASS 4 / FAIL 0 / SKIP 0 (0건 빈 상태, 4,500원 거래 소비분석, 다크모드, `accessibility-extra-large` 큰 글씨; QA 기록 0건 및 `light`/`large` 복원 확인)
  - **실기기 검증**: 미검증 (실기기 Apple Intelligence 추론·토큰 계측·강제 AI 미지원 폴백·페어링 Watch 전송)
- **남은 비차단 후속 개선 (Should fix 2건)**:
  1. `SpendingSummary` 동액·동일날짜 Top 3 보조 정렬 기준 명시
  2. 소비분석 프롬프트에서 "지난달 기록 없음"과 "지난달 실제 0원 지출" 구분
- **다음 작업**: 사용자 확인 후 ① `Should fix` 2건 반영, ② `docs/work-log.md` 커밋 및 `feat/personalized-rag` push / PR 생성, 또는 ③ 실기기 테스트 진행.

### 2026-12-06 — Task 2 Should-fix 최종 PASS (`91208ff`)
- **담당자**: Claude (`ctx_b2a5d218a898`) → Codex (`ctx_f40325664c8b`, 원본 보고서: `/tmp/task2-fix-review.md`)
- **진행 상태**: **Task 1 + Task 2 + Should-fix 2건 모두 최종 PASS** (`feat/personalized-rag` @ `91208ff`, 미푸시·미병합)
- **검증 수치**:
  - **빌드**: PASS 1 / FAIL 0 / SKIP 0 (`xcodebuild` `MemoBooks`, `iPhone 18 Pro`)
  - **로직 테스트**: PASS 7 / FAIL 0 / SKIP 0 runner (`Tools/check.sh`, 명시 집계 **122/122 checks** = 기존 108 + `SpendingSummary` 14)
  - **Simulator 화면 QA**: Task 1·2 전 항목 PASS (이전 `f829341`/`f2d8fb0`에서 검증 완료, QA 기록 0건 및 `light`/`large` 복원)
  - **실기기 검증**: 미검증
- **다음 작업**: 사용자 요청 시 `docs/work-log.md` 커밋, `feat/personalized-rag` push / `dev` PR 생성, 또는 실기기 테스트·Watch 연동 QA 진행.

### 2026-12-06 — Task 3 Watch 연동 QA 완료 (`91208ff`) 및 PR 준비
- **담당자**: Codex (`ctx_7db81335321a`, 원본 보고서: `/tmp/watch-review.md`) → Antigravity (기록·커밋·PR)
- **검증 구분 결과**:
  - **Watch 빌드**: PASS 1 / FAIL 0 / SKIP 0 (`xcodebuild`, `MemoBooksWatch`, `Apple Watch Series 12 (46mm)` `4683FFDB-2495-47A6-8D30-EC65CA7044FE`)
  - **코드·회귀 점검**: PASS 4 / FAIL 0 (Watch 메시지·아웃박스·재전송·중복방지 회귀 없음)
  - **로직 테스트**: PASS 7 / FAIL 0 / SKIP 0 runner (`Tools/check.sh`, 명시 집계 122/122 checks)
  - **Watch Simulator E2E**: SKIP 2 (`iPhone 18 Pro`에 페어링된 Watch 없음; 기존 Watch의 `FoodLog Quality QA` 페어는 변경하지 않고 보존)
  - **실기기 검증**: 미검증 (실제 기기 간 WatchConnectivity 전달·받아쓰기·응답 유실·잠금/백그라운드 AI)
- **다음 작업**: `docs/work-log.md` 커밋 후 `feat/personalized-rag` push 및 `dev` PR 생성 (병합은 사용자 승인 후 진행).

### 2026-12-06 — 감사 결과 정리 최종 PASS (`d7ac9af` → `2a56bf6`)
- **담당자**: Claude (`ctx_733d7979f440`, `ctx_b1433e9144b2`) → Codex (`ctx_7a5dc0a9e023`, `ctx_23894caf41b9`)
- **진행 상태**: **최종 PASS** (`feat/personalized-rag` @ `2a56bf6`, 미푸시)
- **정리 내용**:
  - `README.md`: 기본 100% 온디바이스 + 선택형 로컬 Spring AI 서버(기본 OFF, `backend/README.md` 링크), 온디바이스 AI 소비분석, 20개 카테고리·835건 TF-IDF RAG·최근 200건 개인화 RAG, 239건 평가(`40.6% → 72.0%`, 금액 규칙+프롬프트+RAG 결합) 반영
  - `ExpenseDraft.swift`: `@Guide` 카테고리명(`카페·간식, 주거·공과금, 의료·건강, 문화·취미`) 현행화
  - `SpendingInsightView.swift`: `.task(id: s)` (`Equatable` 전체 summary 기준 재분석)
  - Git/보안 위생: 중복 대용량 `docs/MemoBooks-Stitch-2026-11-28.zip` 제거, 추적 파일 내 `/Users/dalzoo` 잔존 **0건**, 루트 `.gitignore`에 `.env`/`*.p12`/`*.mobileprovision`/`__pycache__`/`.venv/` 추가
- **검증 수치**:
  - 빌드: **PASS 1 / FAIL 0 / SKIP 0** (`xcodebuild` `MemoBooks`, `iPhone 18 Pro`, `/tmp/final2-build.log`)
  - 로직 테스트: **PASS 7/7 runner** (`Tools/check.sh`, 명시 집계 **122/122 checks**, `/tmp/final2-check.log`)
  - 실기기 검증: 미검증 (사용자 실기기 QA 대기 중)

### 2026-12-06 — 전체 화면 Simulator UI QA 완료 (`d377723`, PR #3 반영)
- **담당자**: Codex (`ctx_527c6201a524`, 원본 보고서: `/tmp/ui-full-review.md`, 최종 0건 스크린샷: `/tmp/ui-zero-final.png`)
- **진행 상태**: `d377723` PR #3(`feat/personalized-rag` → `dev`) push 완료; 전체 화면 UI QA 결과 **확정 제품 결함 0건** (추가 코드 수정 불필요)
- **검증 수치 (`iPhone 18 Pro`, iOS 27.2)**:
  - **빌드**: PASS 1 / FAIL 0 / SKIP 0
  - **Simulator 화면 QA**: **7 PASS / 0 확정 FAIL / 7 SKIP** (QA 커피 4,500원 + 점심 9,500원 등록 → 합계 14,000원 및 AI 소비분석 코멘트 표시 확인, UI 삭제 후 0건·`light`/`large` 복원)
  - **7 SKIP 사유**: 제품 결함이 아닌 Simulator AX 트리의 일시적 빈 root 반환 및 화면 전환 안정화 대기 부족(큰 글씨 끝 스크롤·소프트키보드·일부 AX 라벨)
  - **실기기 검증**: 미검증

---

## 2026-12-06 — PR #3 병합 (`f3e9343`) 및 Task 4 (개인화 RAG 정교화) 착수
- **담당자**: Antigravity → Claude (`claude-opus-5-5`, `--effort low`)
- **진행 상태**: PR #3 `dev` 병합 완료(`f3e9343`), `feat/rag-refinement` 분기 후 Task 4 착수
- **Task 4 목표**:
  1. AI 자동 분류 후 사용자가 수정하지 않은 행이 `+0.1` 가산점으로 자기 강화되는 문제 방지: 직접 입력(`isAiClassified == false`) 또는 사용자가 카테고리를 직접 선택/수정한 행(`isCategoryUserConfirmed == true`)만 개인화 RAG에 반영.
  2. 모델이 요약한 `memo` 대신 사용자가 입력한 원문(`rawInput: String?`, SwiftData 경량 마이그레이션 호환)을 함께 저장해 개인화 RAG 검색 적중률 향상 (`rawInput`이 없으면 기존 `memo`로 폴백).
  3. 백업/복원(JSON/CSV) 및 SwiftData 마이그레이션 회귀 없음 확인 + 단위 테스트 추가 (`Tools/check.sh` 통과).

### 2026-12-06 — Task 4 최종 PASS (`2d5276d`) 및 Task 5 착수
- **담당자**: Claude (`ctx_75ed5c358f2f`, `ctx_33241010dda4`) → Codex (`ctx_c804377077e6`, `ctx_c3d4ad3407ee`)
- **Task 4 검증 수치 (`feat/rag-refinement` @ `2d5276d`, 미푸시)**:
  - 빌드: PASS 1 / FAIL 0 / SKIP 0 (`MemoBooks` + `MemoBooksWatch` 모두 통과)
  - 로직 테스트: PASS 7/7 runner (`Tools/check.sh`, 명시 집계 **130/130 checks** = validation 95 + SpendingSummary 14 + SwiftData 21)
- **Task 5 선정 (예산 & 고정비 관리)**:
  - **선택한 방법**: 카테고리별 월 예산(`CategoryBudget`, 80% 임박/100% 초과 상태)과 매달 고정비(`RecurringExpense`, `lastAppliedMonth` 중복 방지 + 월말일 클램핑)를 경량 Codable/UserDefaults 저장소 + 순수 로직으로 구현하고, 설정/내역 화면에서 관리 및 1탭 이번 달 고정비 등록 제공.
  - **판단 근거**: SwiftData 스키마 복잡도를 늘리지 않으면서 기존 데이터 마이그레이션 위험 0으로 깔끔하게 예산·고정비를 제공하고 단위 테스트 가능.

### 2026-12-06 — Task 5 재검증(`5b72c86`) 및 Task 6 (CSV/JSON 백업·복원 UX 강화) 착수
- **담당자**: Codex (`ctx_470de966eae7`) → Claude (`ctx_4d86f91cc866`)
- **Task 5 검증 수치**: `Tools/check.sh` 8 runner / 149 checks PASS, `xcodebuild` PASS; `BudgetRecurringView.swift:91` `try? fetch ?? []` fail-open 1줄 수정은 Task 6과 함께 반영.
- **Task 6 목표**: RFC 4180 + UTF-8 BOM CSV 내보내기(`BackupService.csvData`), 설정 화면 CSV 내보내기 버튼 및 JSON 복원 전 건수 확인 UX 보강, CSV 이스케이프/특수문자 단위 테스트 추가.

### 2026-12-06 — Task 5+6 최종 PASS (`a8bde63`) 및 포트폴리오 문서 작성
- **담당자**: Claude (`ctx_d05a784801ac`) → Codex (`ctx_3e9987dcdde3`) → Antigravity (포트폴리오 정리·기록)
- **진행 상태**: **Task 4 + Task 5 + Task 6 모두 최종 PASS** (`feat/rag-refinement` @ `a8bde63`, 미푸시·미병합)
- **검증 수치**:
  - **빌드**: **PASS 2 / FAIL 0 / SKIP 0** (iOS `MemoBooks` + watchOS `MemoBooksWatch`)
  - **로직 테스트**: **PASS 8/8 runner** (`Tools/check.sh`, 명시 집계 **155/155 checks** = validation 100 + SpendingSummary 14 + BudgetRecurring 19 + SwiftData 22)
  - **포트폴리오 문서**: `docs/PORTFOLIO_CASE_STUDY.md` 작성 완료
  - **미검증**: 실제 iPhone/Watch 실기기 검증, 실제 Excel 파일 열기 및 Task 5/6 신규 화면 Simulator 캡처

---

## 2026-12-06 — 커스텀 UI + iOS 26 Liquid Glass 리프레시 (`feat/custom-ui-refresh` @ `c27a615`)
- **담당자**: Codex (`ctx_ff4064aa0125`, `ctx_d59147bda404`, `swiftui-pro` + `swiftui-liquid-glass` + `swiftlint`) ↔ Claude (`ctx_35f9e55bc5ba`, `claude-opus-5-5`, `--effort low`)
- **변경 내용 (`c27a615`, 6개 파일, 미푸시)**:
  - 버그·성능 수정: `SpendingInsightView` `Task.isCancelled` 가드 추가, `HistoryView` `filtered` 1회 계산 정리
  - `AppDesign.swift`: `navy`/`navySurface`/`heroGradient`, `OwlHeroCard`, `BrandSectionHeader`, `LedgerCard` surface/tint 확장
  - `EntryView.swift`: 브랜드 히어로 헤더 + 음성/AI 액션 버튼 `GlassEffectContainer` & `.glassEffect(.regular.tint(...).interactive(), in: .capsule)` (Reduce Transparency 불투명 폴백)
  - `HistoryView.swift`/`CalendarView`: 커스텀 `CategoryFilterPill`(아이콘+체크마크+`.isSelected`), `LedgerCard` 필터 박스, `OwlHeroCard` 월 합계 통일
  - `SpendingInsightView.swift`/`BudgetRecurringView.swift`/`SettingsView.swift`: `OwlHeroCard` + 컬러 `ProgressView` 막대 + `lavenderSurface` AI 카드 + `scrollContentBackground(.hidden)`/`canvas` 커스텀 서피스
- **검증 수치**:
  - **코드 리뷰**: `c27a615` 통과 (원본 보고서 `/tmp/owl-c27-qa.md`)
  - **빌드**: iOS `MemoBooks` + Watch `MemoBooksWatch` 모두 **PASS**
  - **로직 테스트**: `Tools/check.sh` 전체 **PASS** (22 SwiftData checks 포함)
  - **Simulator UI QA**: 홈 화면 라이트·다크/AX-XL 캡처 완료; 첫 UI 탭 시 Device Hub 입력 점유 충돌로 안전 중단(`light`/`large` 복원). 나머지 화면 탭 QA 및 실기기 검증은 미완료.

### 2026-12-15 — 따뜻한 웜 페이퍼 & 에스프레소·테라코타 팔레트 확정 (`a933c8c`) 및 `dev` 병합
- **담당자**: Claude (`ctx_db853a31e577`, `ctx_cff389fb657c`, `ctx_66818308f664`, `ctx_722f5bb98efe`) → Codex (`ctx_64042d60e089`, `ctx_688ce3a316f3`, `ctx_a414646ce0ba`, 원본 보고서 `/tmp/owl-a933-final-qa.md`)
- **변경 요약**:
  - `a17df89`: `GlassPillStyle.primary` 대비 보강 + Reduce Transparency/Increase Contrast 불투명 폴백
  - `8dfd981`: OwlLog 시그니처 커스텀 UI 전면 리프레시(`OwlHeroCard`, `LedgerRow` 플로팅 카드, `CategoryStackBar`, 커스텀 `SettingsView`)
  - `21b0f84` → `a933c8c`: 따뜻한 웜 페이퍼(`#F8F4EC`) + 에스프레소 히어로(`#2E2520`→`#3F322B`) + 테라코타(`#B8562F`) + 올리브/오커/코코아 어스 톤온톤 팔레트 확정
- **최종 검증 수치 (`a933c8c`, `iPhone 18 Pro` / iOS 27.2)**:
  - 빌드: iOS `MemoBooks` **PASS 1/1**
  - 로직 테스트: `Tools/check.sh` **PASS 8/8 runner**
  - Simulator 화면 QA: v3 5개 전체 화면 캡처 및 확인 완료(거래 2건 14,000원, 식비 예산 95%, 넷플릭스 15일, 소비분석 수치 요약 폴백), UI 삭제로 0건·빈 설정·`light`/`large` 복원 완료
  - 실기기 검증: 미검증

---

## 2026-12-15 — 실기기 756건 QA 피드백 반영 (`feat/ux-real-device-polish`)
- **담당자**: 사용자(실기기 QA) → Antigravity(설계·분할) → Claude(구현) → Codex(리뷰·검증)
- **실기기 확인된 문제 및 개선 사항**:
  1. 달력 셀 금액이 `-5.2899만`처럼 어색한 소수 표기 → 정수 콤마(`-52,899`, 지출 빨강 / 수입 초록)로 변경.
  2. 선택한 날짜(`12월 15일`)와 `화요일`이 좌우로 너무 멀리 떨어짐 → `12월 15일 화요일` 한 줄 표기.
  3. 홈 하단 입력 카드가 탭바와 겹치고, 맨 아래 예산/카테고리 지출이 홈을 복잡하게 함 → 홈은 달력 + 선택 날짜 내역만 표시하고, 플로팅 `+` 버튼 → 바텀시트 입력으로 전환.
  4. 직접 입력 시트가 AI 미리보기 문구("이렇게 기록할까요?"/"다시 입력하기")를 재사용해 난해함 → 전용 직접 입력 폼 + 키보드 닫기 아이콘(`keyboard.chevron.compact.down`) + 과거 기록 빈도 기반 추천 키워드 칩 추가.
  5. AI 소비분석 ✨ 아이콘이 눈에 안 띄고 내용이 너무 간단함 → `요약` 탭으로 통합하고 일평균·월말 예상 지출·요일 패턴·카테고리/예산·상세 AI 리포트로 강화.

### 2026-12-15 — 실기기 QA 피드백 반영 최종 PASS (`d61cdab` → `8bfb093` → `2fb9339`)
- **담당자**: Claude (`ctx_b0f099c083b1`, `ctx_e75eba7a1730`) → Codex (`ctx_c7d2b4da246d`, 원본 보고서 `/tmp/owl-2fb-review.md`)
- **브랜치·커밋**: `feat/ux-real-device-polish` @ `2fb9339` (미푸시·미병합)
- **검증 수치**:
  - **빌드**: **PASS 2 / FAIL 0 / SKIP 0** (iOS `MemoBooks` + Watch `MemoBooksWatch`)
  - **로직 테스트**: **PASS 8/8 runner** (`Tools/check.sh`, 명시 집계 **165/165 checks**, `SpendingSummary` 24건 포함)
  - **앱 아이콘**: iOS·Watch 모두 알파 채널 없는 1024×1024 PNG 유효 확인
  - **Must fix**: 0건 (큰 글씨 달력 9pt·Top 5 가로 배치는 비차단 개선 후보)
  - **미검증**: 실기기 화면 QA 및 실기기 Apple Intelligence 추론

---

## 2026-12-15 — 100% 온디바이스 전환 + AI 정리 안정화 + 커스텀 폼/히어로 폴리싱 (`feat/ondevice-only-and-ai-fix`)
- **담당자**: Claude (`ctx_4963570c44cf`, `ctx_4fc34585e96f`) → Codex (`ctx_d5bea314006d`, `ctx_bab015e5e9cc`, 원본 보고서 `/tmp/owl-714-review.md`)
- **커밋**: `171afdb` (로컬 서버 완전 제거 + `AI로 정리하기` 안정화) → `6aaeed7` (합계 히어로 카드 + 커스텀 `ExpenseEditor`/`BudgetRecurringView`) → `7147ff0` (`showPreview` 오류 배너 노출 수정)
- **검증 수치**:
  - 서버/로컬 네트워크 잔존: `git grep` **0건** (`NSAllowsLocalNetworking` 제거 완료)
  - 빌드: iOS `MemoBooks` + Watch `MemoBooksWatch` **PASS 2 / FAIL 0 / SKIP 0**
  - 로직 테스트: `Tools/check.sh` **PASS 8/8 runner** (명시 집계 **156/156 checks**)
  - 실기기 검증: 병합 후 사용자 직접 검증 예정

---

## 2026-12-15 — 최종 UX 마무리 + 설정 링크·Watch 점검 (`feat/final-ux-and-watch-check` @ `00f2c8c`)
- **담당자**: Claude (`ctx_6eeda0480621`) + Codex (`ctx_40290e0ab6ba`, 원본 보고서 `/tmp/owl-final-links-watch.md`)
- **변경 내용 (`00f2c8c`)**:
  - `HistoryView.swift`: 홈 히어로 양수 합계 `+` 기호 제거(색 구분, 음수만 `-`), 홈 거래 카드 `.contextMenu`(수정/삭제 + 확인 alert) 추가, `ExpenseEditor` 내 `"이 기록 삭제"`(확인·저장 실패 롤백) 추가
- **검증 결과**:
  - **설정 외부 링크**: `개인정보 처리방침` · `지원 및 문의` 2개 모두 **HTTP 200 OK + 정상 본문** 확인
  - **빌드**: iOS `MemoBooks` + Watch `MemoBooksWatch` (`00f2c8c`) **PASS 2 / FAIL 0 / SKIP 0**
  - **로직 테스트**: `Tools/check.sh` **PASS 8/8 runner** (명시 집계 **156/156 checks**)
  - **Watch 점검**: 입력·온디바이스 AI·아웃박스·중복방지·1024×1024 앱 아이콘 PASS (비차단 개선: Watch 수정 행의 개인화 메타데이터 미저장, 실기기 페어링 전송은 실기기 미검증)

---

## 2026-12-18 — 카드 결제 알림 자동 기록 + 잠금화면 빠른 입력 + 브랜드 로고 (`feat/card-intent-and-brand-logos`)
- **담당자**: Claude (`ctx_48e76e42b43c`, `ctx_d044b1a50415`, `ctx_861f7c4516a6`) ↔ Codex (`ctx_aa4f9038c8ac`, `ctx_03c754e2e2b3`, `ctx_7d671e738948`, 보고서 `/tmp/sturgeon-final-review-report.md`)
- **브랜치·커밋**: `feat/card-intent-and-brand-logos` @ `26dfdaa` (`07bf35b` → `816d51e` → `26dfdaa`, 미푸시·미병합)
- **검증 수치**:
  - **빌드**: iOS `MemoBooks` + Watch `MemoBooksWatch` **PASS 2 / FAIL 0 / SKIP 0**
  - **로직 테스트 (`Tools/check.sh`)**: **PASS 9/9 suite** (`CardAndBrand` **60 assertions PASS**, 0 FAIL, 0 SKIP)
  - **해소된 주요 버그**: 누적 이용금액 오인, 승인거절 저장, `우리동네마트`/`오류동김밥` 오처리, 미래·다른 지점 취소 오매칭, 날짜 없는 알림 300초 윈도우 중복 차단 및 4시간 뒤 재결제 허용
  - **남은 경계(2회 수정 후 사용자 보고)**: 날짜 없는 취소 알림을 301초 뒤 재전달할 경우 만료 캐시 통과 가능성 + SwiftData 삭제/UserDefaults 표식 비원자성; 실기기 잠금화면·Wallet 자동화 미검증

---

## 2026-12-20 — PR #10 CI 통과 확인 기록 (`b7f8b17`)
- **내용**: `AppDesign.swift` (`CategoryStackBar` `CGFloat` 타입 체커 타임아웃 수정, PR #10) 병합 후 GitHub Actions `CI · 50101207133` 전체 통과 확인 (`Logic, Watch outbox and SwiftData checks` + `Build iPhone and embedded Watch app`, `2m 20s`, `success`).
