import Foundation
import Darwin

// Runs eval_independent.jsonl (239) through the app's real on-device pipeline
// (InputHints + FoundationModels via ExpenseParsingService) and records where each input is rejected.
// App outcome → dataset label: expense draft = classified:<serverID>, income draft = out_of_scope,
// any rejection = needs_review (the app cannot tell not_expense / out_of_scope apart).

private struct Row: Decodable { let id: String; let text: String; let decision: String; let category_id: String? }
private struct Result: Encodable {
    let id: String; let text: String; let gold: String; let pred: String
    let stage: String   // ok | rule_amount | invalid_date | ai_review | error
    let category: String?; let seconds: Double
}

@main struct Eval239 {
    @MainActor static func main() async throws {
        let args = CommandLine.arguments
        guard args.count == 3 else { print("Usage: eval239 eval_independent.jsonl report.json"); exit(64) }
        let rows = try String(contentsOfFile: args[1], encoding: .utf8).split(separator: "\n")
            .map { try JSONDecoder().decode(Row.self, from: Data($0.utf8)) }
        // RAG on unless EVAL_RAG=0; corpus is the same file the app bundles.
        let useRAG = ProcessInfo.processInfo.environment["EVAL_RAG"] != "0"
        let retriever = useRAG ? try CategoryRetriever(contentsOf: URL(fileURLWithPath: "MemoBooks/Resources/category_examples.json")) : nil
        let service = ExpenseParsingService(retriever: retriever)
        guard service.status.isAvailable else { print("Model unavailable: \(service.status.message)"); exit(1) }
        let today = DraftValidation.date(from: "2026-12-05")!
        var results: [Result] = []
        for row in rows {
            let gold = row.decision == "classified" ? "classified:\(row.category_id!)" : row.decision
            let start = Date()
            var pred = "needs_review", stage = "ok", category: String? = nil
            if InputHints.amount(in: row.text) == nil {
                stage = "rule_amount"
            } else {
                do {
                    let parsed = try await service.parse(row.text, today: today)
                    category = parsed.category.rawValue
                    pred = parsed.kind == .income ? "out_of_scope" : "classified:\(parsed.category.serverID ?? "?")"
                } catch ParsingError.needsReview { stage = "ai_review" }
                catch ParsingError.invalidDate { stage = "invalid_date" }
                catch { stage = "error" }
            }
            let r = Result(id: row.id, text: row.text, gold: gold, pred: pred, stage: stage,
                           category: category, seconds: Date().timeIntervalSince(start))
            results.append(r)
            print("\(gold == pred ? "OK  " : "MISS") [\(stage)] \(row.text) → \(pred) (gold \(gold))")
        }

        func decision(_ s: String) -> String { String(s.split(separator: ":")[0]) }
        let n = Double(results.count)
        let gc = results.filter { $0.gold.hasPrefix("classified") }
        let gn = results.filter { !$0.gold.hasPrefix("classified") }
        let accepted = gc.filter { $0.pred.hasPrefix("classified") }
        var stages: [String: Int] = [:]; for r in gc { stages[r.stage, default: 0] += 1 }
        let summary: [String: Any] = [
            "pipeline": useRAG ? "on-device FoundationModels + TF-IDF RAG k=8" : "on-device FoundationModels (no RAG)",
            "os": ProcessInfo.processInfo.operatingSystemVersionString,
            "n": results.count,
            "exact_accuracy": Double(results.filter { $0.gold == $0.pred }.count) / n,
            "decision_accuracy": Double(results.filter { decision($0.gold) == decision($0.pred) }.count) / n,
            "expense_rows": gc.count,
            "expense_reject_rate": Double(gc.count - accepted.count) / Double(gc.count),
            "expense_reject_by_stage": stages,
            "category_accuracy_when_accepted": accepted.isEmpty ? 0 : Double(accepted.filter { $0.gold == $0.pred }.count) / Double(accepted.count),
            "non_expense_rows": gn.count,
            "non_expense_blocked_rate": Double(gn.filter { !$0.pred.hasPrefix("classified") }.count) / Double(gn.count),
            "avg_seconds": results.map(\.seconds).reduce(0, +) / n,
        ]
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let preds = try JSONSerialization.jsonObject(with: enc.encode(results))
        let out = try JSONSerialization.data(withJSONObject: ["summary": summary, "predictions": preds], options: [.prettyPrinted, .sortedKeys])
        try out.write(to: URL(fileURLWithPath: args[2]))
        print(String(data: try JSONSerialization.data(withJSONObject: summary, options: [.prettyPrinted, .sortedKeys]), encoding: .utf8)!)
    }
}
