"""Prepare RAFT (RAG-Aware Fine-Tuning) chat data with leave-one-group-out retrieval
and minority edge-class oversampling.
"""
import json
import random
from pathlib import Path

from eval_baseline import (
    DATA_DIR,
    SimpleTfidfRetriever,
    build_system_prompt,
    format_rag_user_prompt,
)

OUT_DIR = Path(__file__).resolve().parent / "mlx_data_raft"
RAG_K = 5
OVERSAMPLE = {
    "classified": 1,
    "needs_review": 2,
    "not_expense": 3,
    "out_of_scope": 3,
}


def retrieve_excluding_group(
    retriever: SimpleTfidfRetriever, query: str, exclude_group: str, k: int
) -> list[dict]:
    # Fetch extra candidates so filtering out the same scenario_group still leaves k items
    candidates = retriever.search(query, k + 15)
    filtered = [c for c in candidates if c["scenario_group"] != exclude_group]
    return filtered[:k]


def main() -> None:
    categories = json.loads((DATA_DIR / "categories.json").read_text(encoding="utf-8"))
    system_prompt = build_system_prompt(categories, mode="minimal")

    rows = [
        json.loads(line)
        for line in (DATA_DIR / "train_val.jsonl").read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]
    train_rows = [r for r in rows if r["split"] == "train"]
    val_rows = [r for r in rows if r["split"] == "val"]

    retriever = SimpleTfidfRetriever(train_rows)

    def make_item(r: dict) -> dict:
        examples = retrieve_excluding_group(retriever, r["text"], r["scenario_group"], RAG_K)
        user_prompt = format_rag_user_prompt(r["text"], examples)
        ans = json.dumps(
            {"decision": r["decision"], "category_id": r["category_id"]},
            ensure_ascii=False,
        )
        return {
            "messages": [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
                {"role": "assistant", "content": ans},
            ]
        }

    raft_train = []
    for r in train_rows:
        item = make_item(r)
        for _ in range(OVERSAMPLE[r["decision"]]):
            raft_train.append(item)

    rng = random.Random(42)
    rng.shuffle(raft_train)
    raft_val = [make_item(r) for r in val_rows]

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for name, items in (("train.jsonl", raft_train), ("valid.jsonl", raft_val)):
        path = OUT_DIR / name
        with path.open("w", encoding="utf-8", newline="\n") as f:
            for item in items:
                f.write(json.dumps(item, ensure_ascii=False) + "\n")
        print(f"Wrote {path}: {len(items)} rows")


if __name__ == "__main__":
    main()
