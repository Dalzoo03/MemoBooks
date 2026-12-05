"""Prepare chat-format train.jsonl / valid.jsonl for mlx_lm.lora from v0.2/train_val.jsonl."""
import json
from pathlib import Path

from eval_baseline import DATA_DIR, build_system_prompt

OUT_DIR = Path(__file__).resolve().parent / "mlx_data"


def main() -> None:
    categories = json.loads((DATA_DIR / "categories.json").read_text(encoding="utf-8"))
    system_prompt = build_system_prompt(categories, mode="minimal")

    rows = [
        json.loads(line)
        for line in (DATA_DIR / "train_val.jsonl").read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]

    splits = {"train": [], "val": []}
    for r in rows:
        ans = json.dumps(
            {"decision": r["decision"], "category_id": r["category_id"]},
            ensure_ascii=False,
        )
        splits[r["split"]].append(
            {
                "messages": [
                    {"role": "system", "content": system_prompt},
                    {"role": "user", "content": r["text"]},
                    {"role": "assistant", "content": ans},
                ]
            }
        )

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for src_split, dst_name in (("train", "train.jsonl"), ("val", "valid.jsonl")):
        path = OUT_DIR / dst_name
        with path.open("w", encoding="utf-8", newline="\n") as f:
            for item in splits[src_split]:
                f.write(json.dumps(item, ensure_ascii=False) + "\n")
        print(f"Wrote {path}: {len(splits[src_split])} rows")


if __name__ == "__main__":
    main()
