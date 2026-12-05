"""Local inference API: Ollama qwen2.5:3b + guidelines + TF-IDF RAG (k=8), i.e. experiment 3-A.

Run:
  .venv/bin/uvicorn server:app --port 8000   (from this directory)
"""
import json
import os
import time
from pathlib import Path

from fastapi import FastAPI
from pydantic import BaseModel

from eval_baseline import (
    DATA_DIR,
    SimpleTfidfRetriever,
    build_system_prompt,
    format_rag_user_prompt,
    parse_prediction,
    query_ollama,
)

MODEL = os.environ.get("MODEL", "qwen2.5:3b")
OLLAMA_HOST = os.environ.get("OLLAMA_HOST_URL", "http://localhost:11434")
RAG_K = 8

CATEGORIES = json.loads((DATA_DIR / "categories.json").read_text(encoding="utf-8"))
CAT_NAMES = {c["id"]: c["name"] for c in CATEGORIES}
SYSTEM_PROMPT = build_system_prompt(CATEGORIES, "guidelines")
_corpus = [
    json.loads(line)
    for line in (DATA_DIR / "train_val.jsonl").read_text(encoding="utf-8").splitlines()
    if line.strip()
]
RETRIEVER = SimpleTfidfRetriever([r for r in _corpus if r.get("split") == "train"])

app = FastAPI(title="MemoBooks category classifier")


class ClassifyRequest(BaseModel):
    text: str


@app.get("/health")
def health():
    return {"status": "ok", "model": MODEL, "rag_docs": len(RETRIEVER.rows)}


@app.post("/classify")
def classify(req: ClassifyRequest):
    t0 = time.perf_counter()
    decision, category_id = "needs_review", None
    try:
        user_prompt = format_rag_user_prompt(req.text, RETRIEVER.search(req.text, RAG_K))
        raw, _ = query_ollama(OLLAMA_HOST, MODEL, SYSTEM_PROMPT, user_prompt, timeout=30)
        d, c, valid = parse_prediction(raw, set(CAT_NAMES))
        if valid:
            decision, category_id = d, c
    except Exception:
        pass  # Ollama down / timeout / bad output -> safe fallback to needs_review
    return {
        "decision": decision,
        "category_id": category_id,
        "category": CAT_NAMES.get(category_id) if category_id else None,
        "latency_ms": round((time.perf_counter() - t0) * 1000),
    }
