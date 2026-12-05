"""Evaluate an MLX model (with optional LoRA adapter and RAG) on eval_independent.jsonl."""
import argparse
import collections
import json
import time
from pathlib import Path

from mlx_lm import generate, load
from mlx_lm.sample_utils import make_sampler

from eval_baseline import (
    DATA_DIR,
    SimpleTfidfRetriever,
    build_system_prompt,
    compute_macro_f1,
    format_rag_user_prompt,
    label_key,
    parse_prediction,
)


def extract_json_object(raw: str) -> str:
    s = raw.strip()
    start = s.find("{")
    end = s.rfind("}")
    if start != -1 and end != -1 and end > start:
        return s[start : end + 1]
    return s


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--model", default="mlx-community/Qwen2.5-3B-Instruct-4bit")
    parser.add_argument("--adapter-path", default=None)
    parser.add_argument("--mode", choices=["minimal", "guidelines"], default="minimal")
    parser.add_argument("--rag-k", type=int, default=0)
    parser.add_argument("--rag-corpus", default=str(DATA_DIR / "train_val.jsonl"))
    parser.add_argument("--dataset", default=str(DATA_DIR / "eval_independent.jsonl"))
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

    model, tokenizer = load(args.model, adapter_path=args.adapter_path)
    sampler = make_sampler(temp=0.0)

    def infer(user_text: str) -> tuple[str, float]:
        prompt = tokenizer.apply_chat_template(
            [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_text},
            ],
            tokenize=False,
            add_generation_prompt=True,
        )
        t0 = time.perf_counter()
        out = generate(model, tokenizer, prompt=prompt, max_tokens=64, sampler=sampler, verbose=False)
        return out, time.perf_counter() - t0

    infer("테스트")  # warm up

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
        raw, elapsed = infer(user_prompt)
        pred_dec, pred_cat, valid = parse_prediction(extract_json_object(raw), valid_cat_ids)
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
        "adapter_path": args.adapter_path,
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
