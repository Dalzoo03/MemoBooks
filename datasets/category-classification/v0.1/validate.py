"""Validate the draft's structure; this does not validate semantic labels."""
import collections
import csv
import json
from pathlib import Path

root = Path(__file__).resolve().parent
categories = json.loads((root / "categories.json").read_text())
names = {c["id"]: c["name"] for c in categories}
assert len(names) == 20
rows = [json.loads(line) for line in (root / "draft.jsonl").read_text().splitlines()]
assert len(rows) == 220
assert len({r["id"] for r in rows}) == len(rows)
assert len({r["text"].strip() for r in rows}) == len(rows)
assert collections.Counter(r["decision"] for r in rows) == {
    "classified": 200, "needs_review": 10, "not_expense": 5, "out_of_scope": 5}
counts = collections.Counter()
for row in rows:
    assert row["text"].strip() and row["scenario_group"]
    assert row["review_status"] in {"pending_human_review", "human_reviewed"}
    assert row["split"] == "unassigned", "This draft has not been split for training"
    assert row["source"] == "assistant_authored_synthetic"
    if row["decision"] == "classified":
        assert names[row["category_id"]] == row["category"]
        counts[row["category_id"]] += 1
    else:
        assert row["category_id"] is None and row["category"] is None
assert set(counts) == set(names) and set(counts.values()) == {10}
with (root / "draft.csv").open(encoding="utf-8-sig", newline="") as file:
    csv_rows = list(csv.DictReader(file))
assert csv_rows == [{k: "" if v is None else str(v) for k, v in r.items()} for r in rows]
print("PASS: 220 unique rows; 20 categories × 10; 20 edge cases; CSV/JSONL match.")
print("Human-reviewed:", sum(r["review_status"] == "human_reviewed" for r in rows))
print("Semantic correctness and independent evaluation readiness are not verified.")
