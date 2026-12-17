import CryptoKit
import Foundation

struct ParsedCardNotification: Equatable, Sendable {
    let amount: Int
    let merchant: String
    let date: Date
    let cardCompany: String?
    let isCancellation: Bool
    let dedupeID: UUID
}

/// Minimal shape needed to match a cancellation against stored records (`Expense` conforms in the app).
protocol CardLedgerRecord {
    var amount: Int { get }
    var memo: String { get }
    var date: Date { get }
    var kind: TransactionKind { get }
}

/// Pure parser for Korean card approval SMS / push notifications.
enum CardNotificationParser {
    static let cancellationWords = ["승인취소", "결제취소", "취소", "환불"]
    private static let ignoredAmountPrefixes = ["누적", "잔액", "한도", "잔여", "가능", "포인트", "적립"]
    private static let cardCompanies: [(keys: [String], name: String)] = [
        (["KB국민", "국민"], "KB국민카드"), (["신한"], "신한카드"), (["현대"], "현대카드"), (["삼성"], "삼성카드"),
        (["롯데"], "롯데카드"), (["하나"], "하나카드"), (["우리"], "우리카드"), (["NH농협", "농협"], "NH농협카드"),
        (["BC", "비씨"], "BC카드"), (["카카오뱅크"], "카카오뱅크"), (["토스뱅크", "토스"], "토스뱅크"),
        (["씨티"], "씨티카드"), (["IBK", "기업"], "IBK기업은행"), (["케이뱅크"], "케이뱅크"),
    ]

    static func parse(text: String, senderApp: String?, now: Date = .now, calendar: Calendar = .current) -> ParsedCardNotification? {
        guard let amount = amount(in: text) else { return nil }
        let date = date(in: text, now: now, calendar: calendar) ?? now
        let company = cardCompany(in: text) ?? senderApp.flatMap(cardCompany(in:))
        let isCancellation = cancellationWords.contains(where: text.contains)
        return ParsedCardNotification(amount: amount, merchant: merchant(in: text), date: date, cardCompany: company,
                                      isCancellation: isCancellation,
                                      dedupeID: dedupeID(text: text, senderApp: senderApp, date: date, calendar: calendar))
    }

    // MARK: Amount

    private static let amountPattern = #"([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)\s*원"#

    static func amount(in text: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: amountPattern) else { return nil }
        let ns = text as NSString
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let before = ns.substring(to: match.range.location)
            let window = String(before.suffix(6)).replacingOccurrences(of: " ", with: "")
            if ignoredAmountPrefixes.contains(where: window.contains) { continue }
            let digits = ns.substring(with: match.range(at: 1)).replacingOccurrences(of: ",", with: "")
            if let value = Int(digits), value > 0, value <= DraftValidation.maximumAmount { return value }
        }
        return nil
    }

    // MARK: Date

    private static let datePatterns: [(pattern: String, hasYear: Bool)] = [
        (#"([0-9]{4})[-./]([0-9]{1,2})[-./]([0-9]{1,2})\s+([0-9]{1,2}):([0-9]{2})"#, true),
        (#"(?<![0-9])([0-9]{1,2})[/.]([0-9]{1,2})\s*([0-9]{1,2}):([0-9]{2})"#, false),
    ]

    static func date(in text: String, now: Date, calendar: Calendar = .current) -> Date? {
        for (pattern, hasYear) in datePatterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { continue }
            let numbers = (1..<match.numberOfRanges).compactMap { Int((text as NSString).substring(with: match.range(at: $0))) }
            var parts = DateComponents()
            if hasYear {
                (parts.year, parts.month, parts.day, parts.hour, parts.minute) = (numbers[0], numbers[1], numbers[2], numbers[3], numbers[4])
            } else {
                (parts.year, parts.month, parts.day, parts.hour, parts.minute) = (calendar.component(.year, from: now), numbers[0], numbers[1], numbers[2], numbers[3])
            }
            guard (1...12).contains(parts.month ?? 0), (1...31).contains(parts.day ?? 0),
                  (0...23).contains(parts.hour ?? -1), (0...59).contains(parts.minute ?? -1),
                  var date = calendar.date(from: parts) else { continue }
            // "12/31 23:50" received on Jan 1 belongs to last year.
            if !hasYear, date > now.addingTimeInterval(86_400), let previous = calendar.date(byAdding: .year, value: -1, to: date) {
                date = previous
            }
            return date
        }
        return nil
    }

    // MARK: Card company

    static func cardCompany(in text: String) -> String? {
        let upper = text.uppercased()
        return cardCompanies.first { $0.keys.contains { upper.contains($0.uppercased()) } }?.name
    }

    // MARK: Merchant

    static func merchant(in text: String) -> String {
        var t = text
        let removals = [
            #"\[[^\]]*\]"#,                                                       // [Web발신], [현대카드]
            #"(?:누적|잔액|한도|잔여|가능|포인트|적립)\s*(?:금액)?\s*:?\s*[0-9,]+\s*원?"#,
            #"[0-9]{4}[-./][0-9]{1,2}[-./][0-9]{1,2}"#,
            #"[0-9]{1,2}[/.][0-9]{1,2}"#,
            #"[0-9]{1,2}:[0-9]{2}(?::[0-9]{2})?"#,
            #"[0-9,]+\s*원"#,
            #"\([^)]*\)"#,
            #"(?:KB국민|NH농협|IBK|BC|비씨|국민|신한|현대|삼성|롯데|하나|우리|농협|씨티|기업|카카오뱅크|토스뱅크|케이뱅크)\s*(?:체크|신용)?\s*(?:카드|은행)?"#,
            #"\S*님"#,
            #"\S*\*\S*"#,
            #"승인취소|결제취소|취소|환불|승인|결제|사용|일시불|할부\s*[0-9]*\s*(?:개월)?|체크|신용|카드|해외|국내"#,
            #"(?<![A-Za-z가-힣])[0-9]+(?![A-Za-z가-힣])"#,
        ]
        for pattern in removals {
            t = t.replacingOccurrences(of: pattern, with: " ", options: [.regularExpression, .caseInsensitive])
        }
        let tokens = t.components(separatedBy: .whitespacesAndNewlines)
            .map { $0.trimmingCharacters(in: .punctuationCharacters.union(.symbols)) }
            .filter { $0.rangeOfCharacter(from: .letters) != nil }
        return tokens.isEmpty ? "카드 결제" : tokens.joined(separator: " ")
    }

    // MARK: Dedupe

    static func dedupeID(text: String, senderApp: String?, date: Date, calendar: Calendar = .current) -> UUID {
        let minute = Int(date.timeIntervalSince1970 / 60)
        let source = "\(text)|\(senderApp ?? "")|\(minute)"
        var bytes = Array(SHA256.hash(data: Data(source.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50   // name-based UUID layout
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    // MARK: Cancellation

    /// Most recent expense within 14 days with the same amount and a matching merchant; nil when unsure.
    static func findCancellationTarget<R: CardLedgerRecord>(in records: [R], parsed: ParsedCardNotification) -> R? {
        guard parsed.isCancellation else { return nil }
        let key = normalize(parsed.merchant)
        let brand = BrandCatalog.match(in: parsed.merchant)
        let earliest = parsed.date.addingTimeInterval(-14 * 86_400)
        return records
            .filter { record in
                guard record.kind == .expense, record.amount == parsed.amount,
                      record.date >= earliest, record.date <= parsed.date.addingTimeInterval(86_400) else { return false }
                let memo = normalize(record.memo)
                if !key.isEmpty, !memo.isEmpty, memo.contains(key) || key.contains(memo) { return true }
                if let brand, BrandCatalog.match(in: record.memo) == brand { return true }
                return false
            }
            .max { $0.date < $1.date }
    }

    private static func normalize(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: " ", with: "")
    }
}

/// "올영 립밤 6200원" → title, amount, brand.
struct QuickRecord: Equatable {
    let title: String
    let amount: Int
    let brand: BrandInfo?
    var category: ExpenseCategory { brand?.defaultCategory ?? .other }
}

enum QuickRecordParser {
    static func parse(_ input: String) -> QuickRecord? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let amount = InputHints.amount(in: text) else { return nil }
        var title = text.replacingOccurrences(
            of: #"(?<![A-Za-z가-힣0-9.,])[0-9][0-9,]*(?:\.[0-9]+)?(?:\s*(?:억|만|천|백|십)\s*[0-9,]*)*\s*원?(?![A-Za-z가-힣0-9])"#,
            with: " ", options: .regularExpression)
        title = title.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        let brand = BrandCatalog.match(in: text)
        if let brand, !title.contains(brand.name),
           let keys = BrandCatalog.entries.first(where: { $0.0 == brand })?.1 {
            for key in keys.sorted(by: { $0.count > $1.count }) {
                if let range = title.range(of: key, options: .caseInsensitive) {
                    title.replaceSubrange(range, with: brand.name)
                    break
                }
            }
        }
        if title.isEmpty { title = brand?.name ?? "빠른 기록" }
        return QuickRecord(title: title, amount: amount, brand: brand)
    }
}
