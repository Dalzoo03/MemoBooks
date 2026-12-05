# 한국어 가계부 카테고리 분류 데이터셋 v0.2

작성일: 2026-12-01.
`v0.1`(220건 씨앗 초안)을 스냅샷으로 보존한 상태에서, 소형 LLM 기준선 평가·RAG·LoRA 파인튜닝 실험이 가능하도록 확장하고 학습/검증/독립 평가를 분리한 버전입니다.

> **주의**: 현재 포함된 1,200건은 모두 **에이전트 작성 합성 데이터**(`assistant_authored_synthetic_v0.1` 220건 + `assistant_authored_synthetic_v0.2` 980건)이며, 모든 행은 `review_status = pending_human_review` 상태입니다. 실제 사람이 확인한 행만 `human_reviewed`로 변경해야 합니다.

---

## 파일 구성

| 파일 | 설명 | 행 수 |
| --- | --- | ---: |
| `categories.json` | 고정 20개 카테고리 ID (`v0.1`과 100% 동일) | 20 |
| `guidelines.md` | 20개 카테고리·4개 `decision` 경계 기준 및 대조 사례 (프롬프트·RAG 참조 겸용) | - |
| `train_val.jsonl` / `train_val.csv` | 학습(`train`)·검증(`val`) 데이터 (`v0.1` 220건 ID 보존 포함) | 961 |
| `eval_independent.jsonl` / `eval_independent.csv` | 독립 평가(`test`) 전용 데이터 (학습/프롬프트 튜닝 금지) | 239 |
| `validate.py` | 수량·ID 보존·누수 방지·`other` 편중·CSV/JSONL 일치 검증 스크립트 | - |

> `*.csv`와 `*.jsonl`은 동일한 데이터의 두 가지 형식입니다. 합산해 2,400건으로 세지 않습니다.

---

## 분할 및 수량 요약 (총 1,200건)

| 구분 | `train` | `val` | `test` (`eval_independent`) | 합계 |
| --- | ---: | ---: | ---: | ---: |
| `classified` (20개 카테고리 균등) | 700 (각 35) | 100 (각 5) | 200 (각 10) | 1,000 (각 50) |
| `needs_review` (정보 부족·복합 지출) | 55 | 10 | 15 | 80 |
| `not_expense` (조회·계획·질문·미결제) | 40 | 8 | 12 | 60 |
| `out_of_scope` (수입·이체·환불·카드대금·원금) | 40 | 8 | 12 | 60 |
| **합계** | **835** | **126** | **239** | **1,200** |

---

## `v0.1` 대비 주요 변경 사항

1. **`v0.1` 220건 ID 100% 보존**: `food-001` ~ `edge-020` 모두 `train_val`의 `train` 분할에 원문·라벨 그대로 유지했습니다. (`eval_independent`에는 단 1건도 포함하지 않음.)
2. **현실 문체 대폭 보강**: 짧은 메모(`스벅 아아 4500`, `GS25 삼김 2800`), 음성 받아쓰기 구어체, 카드/자동이체 알림 문체, 경계 대조 사례(Minimal Pairs)를 추가해 라벨 키워드 과적합을 줄였습니다.
3. **`other(기타)` 편중 해소**: `v0.1`에서 100%(10/10건)였던 반려동물·기부 비중을 세탁·수선, 택배/우편, 복사·인쇄·증명사진, 열쇠 복사, 물품보관함 등으로 다양화해 **34.0%(17/50건)**로 낮췄습니다.
4. **`scenario_group` 정비 및 누수 차단**: 의미상 유사 변형을 `scenario_group`으로 묶고, `train`/`val`/`test` 간 `scenario_group` 중복 0건 및 금액 제거 정규화 텍스트 중복 0건을 `validate.py`로 강제합니다.
5. **출처·사용 조건 컬럼(`source_terms`) 추가**: 모든 행에 출처(`source`)와 사용 조건(`source_terms`)을 명시해 향후 외부 공개 데이터나 사람 작성 데이터를 혼합할 때 라이선스·출처를 구분할 수 있습니다.

---

## 출처 및 사용 조건

| `source` | 건수 | `source_terms` | 비고 |
| --- | ---: | --- | --- |
| `assistant_authored_synthetic_v0.1` | 220 | `internal_synthetic_no_external_restriction` | `v0.1`에서 보존된 초안 행 |
| `assistant_authored_synthetic_v0.2` | 980 | `internal_synthetic_no_external_restriction` | `v0.2` 확장 및 독립 평가 합성 행 |

- 실제 개인 거래 데이터나 외부 크롤링/번역 데이터를 사용하지 않았습니다.
- `eval_independent`는 학습 데이터와 시나리오·표현이 분리된 독립 평가 세트이지만, 여전히 합성 데이터이므로 프로덕션 배포 전 실제 사용자(또는 사람 직접 작성) 미공개 평가 문장을 추가해 교차 검증해야 합니다.

---

## 검증 실행 방법

저장소 루트에서 실행합니다:

```bash
python3 datasets/category-classification/v0.1/validate.py
python3 datasets/category-classification/v0.2/validate.py
```

관련 검토 문서: [v0.1-agent-review.md](../reviews/v0.1-agent-review.md)
