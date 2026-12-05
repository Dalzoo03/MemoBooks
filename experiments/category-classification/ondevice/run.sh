#!/bin/bash
# Usage: experiments/category-classification/ondevice/run.sh [report.json]  (run from repo root, macOS 26+ with Apple Intelligence)
set -euo pipefail
cd "$(dirname "$0")/../../.."
work=$(mktemp -d "${TMPDIR:-/tmp}/eval239.XXXXXX"); trap 'rm -rf "$work"' EXIT
xcrun swiftc -parse-as-library -target "$(uname -m)-apple-macos26.0" -module-cache-path "$work/mc" \
  MemoBooks/Services/DraftValidation.swift MemoBooks/Models/LedgerTypes.swift \
  MemoBooks/Models/ExpenseDraft.swift MemoBooks/Services/CategoryRetriever.swift MemoBooks/Services/ExpenseParsingService.swift \
  experiments/category-classification/ondevice/Eval239.swift -o "$work/eval239"
"$work/eval239" datasets/category-classification/v0.2/eval_independent.jsonl \
  "${1:-experiments/category-classification/results/ondevice_baseline.json}"
