"""Run eval_independent.jsonl through the Spring AI backend (POST /classify) and compare with experiment 3-A.

Usage: python3 experiments/category-classification/eval_backend.py [--url http://localhost:8080] [--output results/backend_spring_ai_k8.json]
"""
import argparse
import json
import urllib.request
from pathlib import Path

from eval_baseline import DATA_DIR, compute_macro_f1, label_key


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--url", default="http://localhost:8080")
    p.add_argument("--output", default=str(Path(__file__).parent / "results" / "backend_spring_ai_k8.json"))
    args = p.parse_args()
    rows = [json.loads(l) for l in (DATA_DIR / "eval_independent.jsonl").read_text(encoding="utf-8").splitlines() if l.strip()]
    preds, latencies = [], []
    for r in rows:
        req = urllib.request.Request(f"{args.url}/classify", data=json.dumps({"text": r["text"]}).encode(),
                                     headers={"Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=60) as resp:
            out = json.loads(resp.read())
        preds.append({"id": r.get("id"), "text": r["text"], "gold": label_key(r["decision"], r["category_id"]),
                      "pred": label_key(out["decision"], out["category_id"]), "latency_ms": out["latency_ms"]})
        latencies.append(out["latency_ms"])
    y_true = [x["gold"] for x in preds]
    y_pred = [x["pred"] for x in preds]
    summary = {
        "backend": "spring-ai ollama qwen2.5:3b guidelines + tfidf rag k=8",
        "n": len(rows),
        "accuracy": sum(t == q for t, q in zip(y_true, y_pred)) / len(rows),
        "decision_accuracy": sum(t.split(":")[0] == q.split(":")[0] for t, q in zip(y_true, y_pred)) / len(rows),
        "macro_f1": compute_macro_f1(y_true, y_pred, sorted(set(y_true))),
        "avg_latency_ms": sum(latencies) / len(latencies),
    }
    Path(args.output).write_text(json.dumps({"summary": summary, "predictions": preds}, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(summary, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
