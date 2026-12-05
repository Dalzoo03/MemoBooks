"""Export train-split rows (835) as the app's bundled RAG corpus: MemoBooks/Resources/category_examples.json.

Usage: python3 experiments/category-classification/ondevice/export_examples.py
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
V02 = ROOT / "datasets" / "category-classification" / "v0.2"
OUT = ROOT / "MemoBooks" / "Resources" / "category_examples.json"

rows = [json.loads(l) for l in (V02 / "train_val.jsonl").read_text(encoding="utf-8").splitlines() if l.strip()]
train = [{"t": r["text"], "d": r["decision"], "c": r["category_id"]} for r in rows if r["split"] == "train"]
OUT.write_text(json.dumps(train, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
print(f"wrote {len(train)} examples to {OUT.relative_to(ROOT)} ({OUT.stat().st_size} bytes)")
