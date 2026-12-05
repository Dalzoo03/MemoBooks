# Category Classification Experiments

실험 기록은 [EXPERIMENT_LOG.md](EXPERIMENT_LOG.md) 참고.

## 로컬 추론 API 서버 (`server.py`)

실험 3-A 구성(독립 평가 239건 정확도 84.9%): Ollama `qwen2.5:3b` + `v0.2/guidelines.md` + train 835건 TF-IDF RAG(k=8).

### 실행
```bash
ollama pull qwen2.5:3b            # Ollama가 localhost:11434에서 실행 중이어야 함
cd experiments/category-classification
uv venv .venv && uv pip install -p .venv/bin/python fastapi uvicorn   # 최초 1회
.venv/bin/uvicorn server:app --port 8000
```
환경 변수: `MODEL`(기본 `qwen2.5:3b`), `OLLAMA_HOST_URL`(기본 `http://localhost:11434`).

### API
`GET /health` → `{"status": "ok", "model": "qwen2.5:3b", "rag_docs": 835}`

`POST /classify` `{"text": "스벅 아아 4500"}` →
```json
{"decision": "classified", "category_id": "cafe_snack", "category": "카페·간식", "latency_ms": 748}
```
- `decision`: `classified` | `needs_review` | `not_expense` | `out_of_scope`
- `classified`가 아니면 `category_id`, `category`는 `null`
- LLM 출력이 스키마를 위반하거나 Ollama 호출이 실패하면 `needs_review` + `null`로 폴백
