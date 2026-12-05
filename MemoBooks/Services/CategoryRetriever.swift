import Foundation

/// On-device RAG: finds labeled examples similar to the input and formats them for the prompt.
/// Corpus = train split of datasets/category-classification/v0.2 (export_examples.py).
/// Port of SimpleTfidfRetriever in experiments/category-classification/eval_baseline.py.
struct CategoryRetriever: Sendable {
    struct Example: Decodable, Sendable {
        let t: String   // text
        let d: String   // decision
        let c: String?  // category_id
    }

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

    func search(_ query: String, k: Int) -> [Example] {
        let q = Self.normalized(Self.termFrequency(query), idf: idf)
        guard !q.isEmpty else { return [] }
        let scored = vectors.enumerated().map { i, d in (q.reduce(0) { $0 + $1.value * (d[$1.key] ?? 0) }, i) }
        return scored.sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 < $1.1 }.prefix(k).map { examples[$0.1] }
    }

    /// Prompt section listing similar labeled cases in the app's own vocabulary.
    func promptSection(for query: String, k: Int = 8) -> String {
        let lines = search(query, k: k).map { ex -> String in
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

    private static func normalized(_ tf: [String: Int], idf: [String: Double]) -> [String: Double] {
        var v: [String: Double] = [:]
        for (t, c) in tf { if let w = idf[t] { v[t] = Double(c) * w } }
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
