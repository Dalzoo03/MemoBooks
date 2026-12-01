# Antigravity 데이터 작업 인계

2026-12-01. 시작 기준은 데이터 초안이 포함된 최신 `origin/dev`다.

## 브랜치 역할

- `main`: 검증한 앱 코드. 기능 브랜치는 `dev`로 PR을 만들고 통합 검증 후 `dev`에서 `main`으로 반영한다.
- `dev`: 공통 기준과 통합 브랜치. 두 에이전트는 각자 Orca 작업 공간의 기능 브랜치를 사용한다.
- `feat/category-data-v1`: Antigravity의 데이터·분류 기준 검토와 확장.
- `feat/spending-backend-v1`: Codex의 향후 백엔드 실험. 아직 구현하지 않았다.
- `gh-pages`: 기존 개인정보/지원 페이지 게시용으로 유지한다.

각 작업 공간에서 `git status`와 현재 브랜치를 확인한다. 작업 공간 생성 시점이 데이터 커밋보다 이전이면 변경사항을 보존한 후 최신 `origin/dev`를 병합하거나 cherry-pick한다. 기존 브랜치를 강제로 reset하지 않는다. 다른 Orca 작업 공간과 원본 앱의 미커밋 파일은 수정하지 않는다.

## 먼저 읽을 자료

- `datasets/category-classification/v0.1/README.md`: 분류 기준, 예외 상태와 검수 절차.
- `datasets/category-classification/v0.1/categories.json`: 카테고리 20개 ID.
- `datasets/category-classification/v0.1/draft.csv`, `draft.jsonl`: 동일한 220건의 두 가지 형식.
- `docs/superpowers/plans/2026-12-01-spending-ai-lab.md`: 백엔드부터 평가/학습까지의 단계별 계획.

## 이번 담당 작업

1. 카테고리 경계와 문장 정답을 검토하고, 문제 있는 행과 수정 근거를 기록한다. 반려동물·기부가 기타에 편중된 점을 검토한다.
2. 에이전트 검토 결과는 별도 리뷰 문서에 기록한다. `human_reviewed`는 실제 사람이 검수한 행에만 사용한다.
3. 기존 ID를 보존하고 새 예시는 새 ID로 추가한다. 합성/외부 자료의 출처와 사용 조건을 구분한다.
4. 의미가 같은 변형을 scenario_group으로 묶는다. 독립 평가 문장은 학습 데이터 확장과 분리하고 재사용하지 않는다.
5. v0.1은 220건 초안 스냅샷으로 유지한다. 데이터 확장은 v0.2 폴더에서 수행하고 버전별 검사 수량을 갱신한다.

초기 검사: 저장소 루트에서 `python3 datasets/category-classification/v0.1/validate.py`.
이 검사는 형식 일치만 확인하며 의미상 정답이나 성능은 보장하지 않는다.

완료 산출물: 수정/미해결 사항 목록, 버전별 데이터와 출처, 검증 결과. 담당 범위는 `datasets/`와 관련 문서다. iOS/Watch 소스·백엔드·공통 카테고리 ID 변경은 담당자와 계약을 먼저 맞춘다. 모델 다운로드·학습·유료 GPU 생성은 아직 요청된 데이터 검토 범위에 포함하지 않는다.
