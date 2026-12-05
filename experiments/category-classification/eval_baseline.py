"""Baseline evaluator for MemoBooks category classification via Ollama API.

Usage:
  python3 experiments/category-classification/eval_baseline.py \
      --model qwen2.5:3b \
      --mode minimal \
      --output experiments/category-classification/results/baseline_qwen2.5-3b_minimal.json
"""
import argparse
import collections
import json
import math
import re
import time
import urllib.request
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
DATA_DIR = REPO_ROOT / "datasets" / "category-classification" / "v0.2"

VALID_DECISIONS = {"classified", "needs_review", "not_expense", "out_of_scope"}


def build_system_prompt(categories: list[dict], mode: str) -> str:
    cat_lines = "\n".join(f"- {c['id']}: {c['name']}" for c in categories)
    base = (
        "너는 한국어 가계부 입력을 분류하는 AI다.\n"
        "사용자 입력을 보고 반드시 아래 JSON 객체 하나만 출력하라. 설명이나 마크다운은 쓰지 마라.\n"
        '{"decision": "<classified|needs_review|not_expense|out_of_scope>", '
        '"category_id": "<20개 카테고리 ID 중 하나 또는 null>"}\n\n'
        "규칙:\n"
        "- decision이 classified이면 category_id는 반드시 아래 20개 중 하나다.\n"
        "- decision이 needs_review, not_expense, out_of_scope이면 category_id는 반드시 null이다.\n\n"
        f"카테고리 목록:\n{cat_lines}"
    )
    if mode == "guidelines":
        guidelines = (DATA_DIR / "guidelines.md").read_text(encoding="utf-8")
        return f"{base}\n\n상세 분류 가이드라인:\n{guidelines}"
    return base


def query_ollama(
    host: str, model: str, system_prompt: str, user_text: str, timeout: int
) -> tuple[str, float]:
    payload = json.dumps(
        {
            "model": model,
            "messages": [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_text},
            ],
            "format": "json",
            "stream": False,
            "options": {"temperature": 0, "num_predict": 64},
        }
    ).encode("utf-8")
    req = urllib.request.Request(
        f"{host.rstrip('/')}/api/chat",
        data=payload,
        headers={"Content-Type": "application/json"},
    )
    t0 = time.perf_counter()
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    elapsed = time.perf_counter() - t0
    return data["message"]["content"], elapsed


def parse_prediction(raw: str, valid_cat_ids: set[str]) -> tuple[str | None, str | None, bool]:
    try:
        obj = json.loads(raw)
    except json.JSONDecodeError:
        return None, None, False
    if not isinstance(obj, dict):
        return None, None, False
    decision = obj.get("decision")
    category_id = obj.get("category_id")
    if decision not in VALID_DECISIONS:
        return None, None, False
    if decision == "classified":
        if category_id not in valid_cat_ids:
            return decision, category_id, False
        return decision, category_id, True
    if category_id not in (None, "", "null"):
        return decision, category_id, False
    return decision, None, True


def label_key(decision: str | None, category_id: str | None) -> str:
    if decision == "classified":
        return f"classified:{category_id}"
    return str(decision)


def compute_macro_f1(y_true: list[str], y_pred: list[str], labels: list[str]) -> float:
    f1s = []
    for lb in labels:
        tp = sum(1 for t, p in zip(y_true, y_pred) if t == lb and p == lb)
        fp = sum(1 for t, p in zip(y_true, y_pred) if t != lb and p == lb)
        fn = sum(1 for t, p in zip(y_true, y_pred) if t == lb and p != lb)
        denom = 2 * tp + fp + fn
        f1s.append((2 * tp / denom) if denom else 0.0)
    return sum(f1s) / len(f1s) if f1s else 0.0


def tokenize_korean(text: str) -> list[str]:
    cleaned = re.sub(r"\d[\d,]*\s*(?:만\s*원|만원|천원|원|만)?", " ", text.lower())
    words = [w for w in re.findall(r"[가-힣a-z]+", cleaned) if len(w) >= 1]
    ngrams = list(words)
    compact = "".join(words)
    for n in (2, 3):
        ngrams.extend(compact[i : i + n] for i in range(max(0, len(compact) - n + 1)))
    return ngrams


class SimpleTfidfRetriever:
    """Zero-dependency char+word n-gram TF-IDF retriever over labeled train rows."""

    def __init__(self, rows: list[dict]) -> None:
        self.rows = rows
        df = collections.Counter()
        doc_tfs = []
        for r in rows:
            tf = collections.Counter(tokenize_korean(r["text"]))
            doc_tfs.append(tf)
            for tok in tf:
                df[tok] += 1
        n_docs = len(rows)
        self.idf = {tok: math.log((n_docs + 1) / (c + 1)) + 1.0 for tok, c in df.items()}
        self.doc_vecs = []
        for tf in doc_tfs:
            vec = {t: c * self.idf[t] for t, c in tf.items()}
            norm = math.sqrt(sum(v * v for v in vec.values())) or 1.0
            self.doc_vecs.append({t: v / norm for t, v in vec.items()})

    def search(self, query: str, k: int) -> list[dict]:
        tf = collections.Counter(tokenize_korean(query))
        qvec = {t: c * self.idf[t] for t, c in tf.items() if t in self.idf}
        norm = math.sqrt(sum(v * v for v in qvec.values())) or 1.0
        qvec = {t: v / norm for t, v in qvec.items()}
        scored = []
        for idx, dvec in enumerate(self.doc_vecs):
            score = sum(v * dvec.get(t, 0.0) for t, v in qvec.items())
            scored.append((score, idx))
        scored.sort(reverse=True)
        return [self.rows[idx] for _, idx in scored[:k]]


def format_rag_user_prompt(user_text: str, examples: list[dict]) -> str:
    if not examples:
        return user_text
    lines = ["참고할 유사 분류 사례:"]
    for ex in examples:
        ans = json.dumps(
            {"decision": ex["decision"], "category_id": ex["category_id"]},
            ensure_ascii=False,
        )
        lines.append(f"- 입력: {ex['text']} -> {ans}")
    lines.append(f"\n분류할 입력: {user_text}")
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--model", default="qwen2.5:3b")
    parser.add_argument("--mode", choices=["minimal", "guidelines"], default="minimal")
    parser.add_argument("--rag-k", type=int, default=0, help="Number of retrieved train examples")
    parser.add_argument("--rag-corpus", default=str(DATA_DIR / "train_val.jsonl"))
    parser.add_argument("--host", default="http://127.0.0.1:11434")
    parser.add_argument("--dataset", default=str(DATA_DIR / "eval_independent.jsonl"))
    parser.add_argument("--limit", type=int, default=0, help="0 = all rows")
    parser.add_argument("--timeout", type=int, default=60)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()

    categories = json.loads((DATA_DIR / "categories.json").read_text(encoding="utf-8"))
    valid_cat_ids = {c["id"] for c in categories}
    system_prompt = build_system_prompt(categories, args.mode)

    retriever = None
    if args.rag_k > 0:
        corpus = [
            json.loads(line)
            for line in Path(args.rag_corpus).read_text(encoding="utf-8").splitlines()
            if line.strip()
        ]
        train_only = [r for r in corpus if r.get("split") == "train"]
        retriever = SimpleTfidfRetriever(train_only)

    rows = [
        json.loads(line)
        for line in Path(args.dataset).read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]
    if args.limit > 0:
        rows = rows[: args.limit]

    # Warm up model once so first-item latency doesn't skew timings
    query_ollama(args.host, args.model, system_prompt, "테스트", args.timeout)

    results = []
    y_true, y_pred = [], []
    parse_ok_count = 0
    decision_ok_count = 0
    exact_ok_count = 0
    latencies = []
    confusions = collections.Counter()

    for idx, row in enumerate(rows, start=1):
        examples = retriever.search(row["text"], args.rag_k) if retriever else []
        user_prompt = format_rag_user_prompt(row["text"], examples)
        raw, elapsed = query_ollama(
            args.host, args.model, system_prompt, user_prompt, args.timeout
        )
        pred_dec, pred_cat, valid = parse_prediction(raw, valid_cat_ids)
        latencies.append(elapsed)

        t_key = label_key(row["decision"], row["category_id"])
        p_key = label_key(pred_dec, pred_cat) if valid else "INVALID"
        y_true.append(t_key)
        y_pred.append(p_key)

        if valid:
            parse_ok_count += 1
        if pred_dec == row["decision"]:
            decision_ok_count += 1
        exact = valid and (t_key == p_key)
        if exact:
            exact_ok_count += 1
        else:
            confusions[(t_key, p_key)] += 1

        results.append(
            {
                "id": row["id"],
                "text": row["text"],
                "true_decision": row["decision"],
                "true_category_id": row["category_id"],
                "pred_decision": pred_dec,
                "pred_category_id": pred_cat,
                "valid_schema": valid,
                "exact_match": exact,
                "latency_sec": round(elapsed, 3),
                "raw": raw,
            }
        )
        if idx % 50 == 0 or idx == len(rows):
            print(f"[{idx}/{len(rows)}] exact={exact_ok_count/idx:.1%} avg={sum(latencies)/idx:.2f}s", flush=True)

    all_labels = sorted(set(y_true))
    macro_f1 = compute_macro_f1(y_true, y_pred, all_labels)

    # Per-decision breakdown
    by_decision = {}
    for dec in ("classified", "needs_review", "not_expense", "out_of_scope"):
        sub = [r for r in results if r["true_decision"] == dec]
        by_decision[dec] = {
            "total": len(sub),
            "exact": sum(r["exact_match"] for r in sub),
            "accuracy": round(sum(r["exact_match"] for r in sub) / len(sub), 4) if sub else 0.0,
        }

    summary = {
        "model": args.model,
        "mode": args.mode,
        "rag_k": args.rag_k,
        "dataset": str(args.dataset),
        "total": len(rows),
        "schema_valid_rate": round(parse_ok_count / len(rows), 4),
        "decision_accuracy": round(decision_ok_count / len(rows), 4),
        "exact_accuracy": round(exact_ok_count / len(rows), 4),
        "macro_f1_23class": round(macro_f1, 4),
        "avg_latency_sec": round(sum(latencies) / len(latencies), 3),
        "total_time_sec": round(sum(latencies), 1),
        "by_decision": by_decision,
        "top_confusions": [
            {"true": t, "pred": p, "count": c} for (t, p), c in confusions.most_common(15)
        ],
    }

    out_path = Path(args.output)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(
        json.dumps({"summary": summary, "predictions": results}, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    print("\n=== SUMMARY ===")
    print(json.dumps(summary, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
