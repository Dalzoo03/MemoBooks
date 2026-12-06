import Foundation

/// On-device RAG: finds labeled examples similar to the input and formats them for the prompt.
/// Corpus = train split of datasets/category-classification/v0.2 (export_examples.py).
/// Port of SimpleTfidfRetriever in experiments/category-classification/eval_baseline.py.
struct CategoryRetriever: Sendable {
    struct Example: Decodable, Sendable, Equatable {
        let t: String   // text
        let d: String   // decision
        let c: String?  // category_id
    }

    /// Score bonus for the user's own saved/corrected cases so they beat equally similar bundled ones.
    static let userBoost = 0.1

    private let examples: [Example]
    private let idf: [String: Double]
    private let vectors: [[String: Double]]

    static let bundled: CategoryRetriever? = Bundle.main.url(forResource: "category_examples", withExtension: "json")
        .flatMap { try? CategoryRetriever(contentsOf: $0) }

    init(contentsOf url: URL) throws {
        self.init(try JSONDecoder().decode([Example].self, from: Data(contentsOf: url)))
    }

    init(_ examples: [Example]) {
        self.examples = examples
        let tfs = examples.map { Self.termFrequency($0.t) }
        var df: [String: Int] = [:]
        for tf in tfs { for term in tf.keys { df[term, default: 0] += 1 } }
        let n = Double(examples.count)
        let idf = df.mapValues { log((n + 1) / (Double($0) + 1)) + 1 }
        self.idf = idf
        self.vectors = tfs.map { Self.normalized($0, idf: idf) }
    }

    var count: Int { examples.count }

    /// Searches the bundled corpus plus `userExamples` (the user's own ledger, vectorized per call
    /// with the bundled IDF so the 835-row index is never rebuilt). User cases win ties.
    func search(_ query: String, k: Int, userExamples: [Example] = []) -> [Example] {
        guard k > 0 else { return [] }
        let q = Self.normalized(Self.termFrequency(query), idf: idf, unknown: userExamples.isEmpty ? nil : maxIDF)
        guard !q.isEmpty else { return [] }
        func score(_ d: [String: Double]) -> Double { q.reduce(0) { $0 + $1.value * (d[$1.key] ?? 0) } }
        // (score, isUser, index): user rows get a bonus only when they actually match.
        var scored = vectors.enumerated().map { (score($1), false, $0) }
        for (i, ex) in userExamples.enumerated() {
            let s = score(Self.normalized(Self.termFrequency(ex.t), idf: idf, unknown: maxIDF))
            if s > 0 { scored.append((s + Self.userBoost, true, i)) }
        }
        return scored.sorted { a, b in
            a.0 != b.0 ? a.0 > b.0 : a.1 != b.1 ? a.1 : a.2 < b.2
        }.prefix(k).map { $0.1 ? userExamples[$0.2] : examples[$0.2] }
    }

    /// A saved ledger row as a personal RAG case; nil for income or unknown categories and empty memos.
    static func userExample(memo: String, category: String) -> Example? {
        let text = memo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let id = ExpenseCategory(stored: category)?.serverID else { return nil }
        return Example(t: text, d: "classified", c: id)
    }

    /// A saved row as a personal case, only when the user stands behind its category: entered by hand
    /// or category picked/changed by the user. Uncorrected AI rows are skipped so mistakes don't
    /// reinforce themselves. Matches on the raw input when present, else the memo.
    static func personalExample(memo: String, rawInput: String?, category: String,
                                isAiClassified: Bool, isCategoryUserConfirmed: Bool) -> Example? {
        guard !isAiClassified || isCategoryUserConfirmed else { return nil }
        let raw = rawInput?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return userExample(memo: raw.isEmpty ? memo : raw, category: category)
    }

    /// Weight for terms seen only in user cases (rarest possible in the bundled corpus).
    private var maxIDF: Double { log(Double(examples.count) + 1) + 1 }

    /// Prompt section listing similar labeled cases in the app's own vocabulary.
    func promptSection(for query: String, k: Int = 8, userExamples: [Example] = []) -> String {
        let lines = search(query, k: k, userExamples: userExamples).map { ex -> String in
            let answer: String
            switch ex.d {
            case "classified":
                answer = ex.c.flatMap(ExpenseCategory.init(serverID:)).map { "지출, 카테고리 \($0.rawValue)" } ?? "지출, 카테고리 기타"
            case "needs_review": answer = "needsReview=true (가게·내역만으로 품목을 알 수 없거나 여러 품목이 섞임)"
            case "not_expense": answer = "needsReview=true (실제 거래 아님)"
            default: answer = "지출 아님 (받은 돈이면 income, 이체·환불·카드대금·상환이면 needsReview=true)"
            }
            return "- \(ex.t) → \(answer)"
        }
        return lines.isEmpty ? "" : "비슷한 입력의 정답 사례:\n" + lines.joined(separator: "\n")
    }

    private static func normalized(_ tf: [String: Int], idf: [String: Double], unknown: Double? = nil) -> [String: Double] {
        var v: [String: Double] = [:]
        for (t, c) in tf { if let w = idf[t] ?? unknown { v[t] = Double(c) * w } }
        let norm = sqrt(v.values.reduce(0) { $0 + $1 * $1 })
        return norm == 0 ? v : v.mapValues { $0 / norm }
    }

    // Compiled once; termFrequency runs for every corpus row at load and for every query.
    private static let amountRegex = try! NSRegularExpression(pattern: #"\d[\d,]*\s*(?:만\s*원|만원|천원|원|만)?"#)
    private static let wordRegex = try! NSRegularExpression(pattern: "[가-힣a-z]+")

    static func termFrequency(_ text: String) -> [String: Int] {
        let lowered = text.lowercased()
        let cleaned = amountRegex.stringByReplacingMatches(
            in: lowered, range: NSRange(location: 0, length: (lowered as NSString).length), withTemplate: " ")
        let ns = cleaned as NSString
        let words = wordRegex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
        var grams = words
        let compact = Array(words.joined())
        for n in 2...3 where compact.count >= n {
            for i in 0...(compact.count - n) { grams.append(String(compact[i..<(i + n)])) }
        }
        return grams.reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }
}
