# MemoBooks Backend

Spring Boot 4.2 + Spring AI 2.1. Calls local Ollama `qwen2.5:3b` directly (no Python server).

## Category classifier
Port of experiment 3-A (`experiments/category-classification/`, 84.9% on eval_independent):
system prompt = `v0.2/categories.json` + `v0.2/guidelines.md`, user prompt = top-8 TF-IDF similar
cases from `v0.2/train_val.jsonl` (`split == "train"`, 835 rows). Ollama `format: json`, temperature 0.
Invalid JSON, schema violations, or Ollama errors fall back to `needs_review` with `category_id: null`.

```bash
ollama pull qwen2.5:3b
cd backend && ./gradlew bootRun          # JDK 25, port 8080
curl localhost:8080/health
curl -X POST localhost:8080/classify -H 'Content-Type: application/json' -d '{"text":"스벅 아아 4500"}'
# {"decision":"classified","category_id":"cafe_snack","category":"카페·간식","latency_ms":732}
```

Tests: `./gradlew test`. `CategoryClassifierTest` uses a stub ChatModel; `ClassifyOllamaIT`
runs the 4 decision cases against real Ollama and is skipped when Ollama/qwen2.5:3b is not available.
