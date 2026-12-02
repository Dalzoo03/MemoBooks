"""Validate v0.2 dataset structure, split isolation, provenance, and CSV/JSONL parity.

Note: This script validates structural integrity and leakage prevention only;
it does not replace human semantic review.
"""
import collections
import csv
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent
V01_ROOT = ROOT.parent / "v0.1"

REQUIRED_FIELDS = [
    "id",
    "text",
    "category_id",
    "category",
    "decision",
    "scenario_group",
    "source",
    "source_terms",
    "review_status",
    "split",
]

ALLOWED_SOURCES = {
    "assistant_authored_synthetic_v0.1",
    "assistant_authored_synthetic_v0.2",
    "human_authored_internal",
    "external_licensed",
}

ALLOWED_TERMS = {
    "internal_synthetic_no_external_restriction",
    "internal_human_cleared",
}


def load_jsonl(path: Path) -> list[dict]:
    return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines()]


def normalize_no_amount(text: str) -> str:
    cleaned = re.sub(r"\d[\d,]*\s*(?:만\s*원|만원|천원|원|만)?", "", text)
    return re.sub(r"\s+", " ", cleaned).strip()


def validate_csv_parity(stem: str, rows: list[dict]) -> None:
    csv_path = ROOT / f"{stem}.csv"
    with csv_path.open(encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f)
        assert reader.fieldnames == REQUIRED_FIELDS, f"{stem}.csv header mismatch: {reader.fieldnames}"
        csv_rows = list(reader)
    expected = [{k: "" if r[k] is None else str(r[k]) for k in REQUIRED_FIELDS} for r in rows]
    assert csv_rows == expected, f"{stem}.csv and {stem}.jsonl do not match"


def main() -> None:
    # 1. Fixed 20-category contract matches v0.1 identically
    v01_cats = json.loads((V01_ROOT / "categories.json").read_text(encoding="utf-8"))
    v02_cats = json.loads((ROOT / "categories.json").read_text(encoding="utf-8"))
    assert v02_cats == v01_cats, "v0.2/categories.json must match v0.1/categories.json"
    names = {c["id"]: c["name"] for c in v02_cats}
    assert len(names) == 20

    # 2. Load datasets
    train_val = load_jsonl(ROOT / "train_val.jsonl")
    eval_ind = load_jsonl(ROOT / "eval_independent.jsonl")
    all_rows = train_val + eval_ind

    assert len(train_val) == 961, f"Expected 961 train_val rows, got {len(train_val)}"
    assert len(eval_ind) == 239, f"Expected 239 eval_independent rows, got {len(eval_ind)}"
    assert len(all_rows) == 1200

    # 3. Verify all 220 v0.1 IDs are preserved in train_val and excluded from eval_independent
    v01_rows = load_jsonl(V01_ROOT / "draft.jsonl")
    v01_by_id = {r["id"]: r for r in v01_rows}
    tv_by_id = {r["id"]: r for r in train_val}
    ev_ids = {r["id"] for r in eval_ind}

    assert set(v01_by_id).issubset(tv_by_id), "All 220 v0.1 IDs must be preserved in train_val"
    assert not (set(v01_by_id) & ev_ids), "v0.1 IDs must not appear in eval_independent"
    for v01_id, v01_row in v01_by_id.items():
        r = tv_by_id[v01_id]
        assert r["text"] == v01_row["text"], f"Preserved v0.1 text changed for {v01_id}"
        assert r["decision"] == v01_row["decision"], f"Preserved v0.1 decision changed for {v01_id}"
        assert r["category_id"] == v01_row["category_id"], f"Preserved v0.1 category changed for {v01_id}"
        assert r["source"] == "assistant_authored_synthetic_v0.1"
        assert r["split"] == "train"

    # 4. Schema, uniqueness, label integrity, provenance
    assert len({r["id"] for r in all_rows}) == len(all_rows), "Duplicate IDs found"
    assert len({r["text"].strip() for r in all_rows}) == len(all_rows), "Duplicate texts found"

    for r in train_val:
        assert r["split"] in {"train", "val"}, f"Unexpected split in train_val: {r['split']}"
    for r in eval_ind:
        assert r["split"] == "test", f"Unexpected split in eval_independent: {r['split']}"
        assert r["id"].startswith("eval-"), f"eval_independent ID must start with eval-: {r['id']}"

    sg_splits: dict[str, set[str]] = collections.defaultdict(set)
    sg_labels: dict[str, set[tuple[str, str | None]]] = collections.defaultdict(set)
    split_norm_texts: dict[str, set[str]] = collections.defaultdict(set)
    split_dec_counts = collections.Counter()
    split_cat_counts: dict[str, collections.Counter] = {
        "train": collections.Counter(),
        "val": collections.Counter(),
        "test": collections.Counter(),
    }
    source_counts = collections.Counter()

    for r in all_rows:
        assert list(r.keys()) == REQUIRED_FIELDS, f"Field mismatch in {r['id']}"
        assert r["text"].strip() and r["scenario_group"].strip()
        assert r["source"] in ALLOWED_SOURCES, f"Invalid source: {r['source']}"
        assert r["source_terms"] in ALLOWED_TERMS, f"Invalid source_terms: {r['source_terms']}"
        assert r["review_status"] in {"pending_human_review", "human_reviewed"}

        if r["decision"] == "classified":
            assert r["category_id"] in names, f"Unknown category_id: {r['category_id']}"
            assert names[r["category_id"]] == r["category"]
            split_cat_counts[r["split"]][r["category_id"]] += 1
        else:
            assert r["decision"] in {"needs_review", "not_expense", "out_of_scope"}
            assert r["category_id"] is None and r["category"] is None

        split_dec_counts[(r["split"], r["decision"])] += 1
        source_counts[r["source"]] += 1
        sg_splits[r["scenario_group"]].add(r["split"])
        sg_labels[r["scenario_group"]].add((r["decision"], r["category_id"]))
        split_norm_texts[r["split"]].add(normalize_no_amount(r["text"]))

    # 5. Zero scenario_group leakage across splits & consistent labels per scenario_group
    leaked_groups = {sg: sp for sg, sp in sg_splits.items() if len(sp) > 1}
    assert not leaked_groups, f"scenario_group leakage across splits: {leaked_groups}"

    conflicting_groups = {sg: lb for sg, lb in sg_labels.items() if len(lb) > 1}
    assert not conflicting_groups, f"Conflicting labels in scenario_group: {conflicting_groups}"

    # 6. Zero amount-stripped text overlap across splits
    for a, b in (("train", "val"), ("train", "test"), ("val", "test")):
        overlap = split_norm_texts[a] & split_norm_texts[b]
        assert not overlap, f"Amount-stripped text overlap between {a} and {b}: {overlap}"

    # 7. Exact target counts per split & category
    expected_dec = {
        ("train", "classified"): 700,
        ("train", "needs_review"): 55,
        ("train", "not_expense"): 40,
        ("train", "out_of_scope"): 40,
        ("val", "classified"): 100,
        ("val", "needs_review"): 10,
        ("val", "not_expense"): 8,
        ("val", "out_of_scope"): 8,
        ("test", "classified"): 200,
        ("test", "needs_review"): 15,
        ("test", "not_expense"): 12,
        ("test", "out_of_scope"): 12,
    }
    assert dict(split_dec_counts) == expected_dec, f"Decision split counts mismatch: {dict(split_dec_counts)}"

    for split_name, expected_per_cat in (("train", 35), ("val", 5), ("test", 10)):
        c = split_cat_counts[split_name]
        assert set(c) == set(names), f"Missing categories in {split_name}"
        assert set(c.values()) == {expected_per_cat}, f"Unbalanced {split_name} categories: {dict(c)}"

    assert source_counts["assistant_authored_synthetic_v0.1"] == 220
    assert source_counts["assistant_authored_synthetic_v0.2"] == 980

    # 8. Check 'other' category balance (pet + donation share <= 40%)
    other_rows = [r for r in all_rows if r["category_id"] == "other"]
    pet_or_donation_kw = ("반려", "강아지", "고양이", "유기", "기부", "후원", "자선", "애견", "적십자", "유니세프", "구세군", "동물병원", "캣타워")
    pet_don_count = sum(1 for r in other_rows if any(k in r["text"] for k in pet_or_donation_kw))
    pet_don_ratio = pet_don_count / len(other_rows)
    assert pet_don_ratio <= 0.40, f"'other' still biased toward pet/donation: {pet_don_count}/{len(other_rows)}"

    # 9. Exact CSV <-> JSONL parity
    validate_csv_parity("train_val", train_val)
    validate_csv_parity("eval_independent", eval_ind)

    human_reviewed = sum(r["review_status"] == "human_reviewed" for r in all_rows)
    print(
        "PASS: 1200 unique rows (train=835, val=126, test=239); "
        "20 categories preserved; 220 v0.1 IDs preserved; "
        "0 scenario_group/text leakage; CSV/JSONL match."
    )
    print(f"Scenario groups: {len(sg_splits)} total")
    print(f"'other' pet/donation share: {pet_don_count}/{len(other_rows)} ({pet_don_ratio:.1%})")
    print(f"Human-reviewed: {human_reviewed}")
    print("Note: Semantic labels still require human review before marking 'human_reviewed'.")


if __name__ == "__main__":
    main()
