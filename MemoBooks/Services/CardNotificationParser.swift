import CryptoKit
import Foundation

struct ParsedCardNotification: Equatable, Sendable {
    let amount: Int
    let merchant: String
    let date: Date
    let cardCompany: String?
    let isCancellation: Bool
    let dedupeID: UUID
    /// False when the notification carried no date/time; duplicates are then caught by `RecentUndatedNotifications`.
    var hasExplicitDate = true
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
    /// Coupons, transfers, deposits and rewards from bank/pay apps: carry "원" but are not card spending.
    static let nonPaymentWords = ["쿠폰", "할인쿠폰", "이벤트", "광고", "입금", "이체", "송금", "보냈어요", "받았어요", "받기", "이자", "캐시백", "카드대금", "청구", "ATM", "현금인출", "명세서"]
    private static let paymentWords = ["승인", "결제", "사용", "출금", "취소", "환불"]
    static let rejectionWords = ["승인거절", "거래거절", "결제실패", "승인실패", "한도초과", "잔액부족"]
    /// Labeled non-payment amount fields ("누적 이용금액 300,000원") removed before reading the payment amount.
    private static let labeledAmountPattern = #"(?:월누적|누적|잔액|한도|합계|잔여|가능|포인트|적립)[^\n\d]{0,12}[0-9,]+(?:\s*원)?"#
    private static let issuerNames = "KB국민|NH농협|IBK|BC|비씨|국민|신한|현대|삼성|롯데|하나|우리|농협|씨티|기업|카카오뱅크|토스뱅크|케이뱅크"
    private static let cardCompanies: [(keys: [String], name: String)] = [
        (["KB국민", "국민", "KB Pay", "KB페이"], "KB국민카드"), (["신한"], "신한카드"), (["현대"], "현대카드"), (["삼성"], "삼성카드"),
        (["롯데"], "롯데카드"), (["하나"], "하나카드"), (["우리"], "우리카드"), (["NH농협", "농협"], "NH농협카드"),
        (["BC", "비씨"], "BC카드"), (["카카오뱅크"], "카카오뱅크"), (["토스뱅크", "토스"], "토스뱅크"),
        (["씨티"], "씨티카드"), (["IBK", "기업"], "IBK기업은행"), (["케이뱅크"], "케이뱅크"),
    ]

    static func parse(text: String, senderApp: String?, now: Date = .now, calendar: Calendar = .current) -> ParsedCardNotification? {
        guard !rejectionWords.contains(where: text.contains), !nonPaymentWords.contains(where: text.uppercased().contains),
              !isProseWithoutPayment(text), !isScheduledNotice(text),
              !lacksPaymentWordFromApp(text, senderApp: senderApp), let amount = amount(in: text) else { return nil }
        let explicitDate = date(in: text, now: now, calendar: calendar)
        let date = explicitDate ?? now
        let company = cardCompany(in: text) ?? senderApp.flatMap(cardCompany(in:))
        let isCancellation = cancellationWords.contains(where: text.contains)
        return ParsedCardNotification(amount: amount, merchant: merchant(in: text), date: date, cardCompany: company,
                                      isCancellation: isCancellation,
                                      dedupeID: dedupeID(text: text, senderApp: senderApp, explicitDate: explicitDate, now: now, calendar: calendar),
                                      hasExplicitDate: explicitDate != nil)
    }

    /// "스타벅스 5000원" (Wallet) passes; a sentence like "포인트가 쌓였어요 1,000원" with no payment word does not.
    private static func isProseWithoutPayment(_ text: String) -> Bool {
        guard !paymentWords.contains(where: text.contains) else { return false }
        return text.range(of: #"[요다!?](?:\s|$)"#, options: .regularExpression) != nil
            || ["이용금액", "안내", "알림"].contains(where: text.contains)
    }

    /// Bank/pay/card apps must say 승인·결제 etc.; only Wallet (or no sender) may send the bare "가맹점 금액원" form.
    private static func lacksPaymentWordFromApp(_ text: String, senderApp: String?) -> Bool {
        let app = (senderApp ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        return !app.isEmpty && app != "wallet" && app != "지갑" && !paymentWords.contains(where: text.contains)
    }

    /// Rejects scheduled/upcoming billing notices ("결제 예정금액", "결제될 예정입니다", "결제 예정일 안내")
    /// while allowing a real approval SMS that merely notes "(결제 예정일 01/15)".
    private static func isScheduledNotice(_ text: String) -> Bool {
        text.replacingOccurrences(of: "예정일", with: "").contains("예정")
            || (text.contains("예정일") && !text.contains("승인"))
    }

    // MARK: Amount

    private static let amountPattern = #"([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)\s*원"#

    static func amount(in text: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: amountPattern) else { return nil }
        let cleaned = text.replacingOccurrences(of: labeledAmountPattern, with: " ", options: .regularExpression)
        let ns = cleaned as NSString
        for match in regex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length)) {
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
            labeledAmountPattern,
            #"[0-9]{4}[-./][0-9]{1,2}[-./][0-9]{1,2}"#,
            #"[0-9]{1,2}[/.][0-9]{1,2}"#,
            #"[0-9]{1,2}:[0-9]{2}(?::[0-9]{2})?"#,
            #"[0-9,]+\s*원"#,
            #"\([^)]*\)"#,
            // Fintech pay/bank app headers and push boilerplate ("토스페이", "결제했어요").
            #"^\s*(?:토스페이|신한\s*SOL\s*페이|신한\s*SOL|KB\s*Pay|KB\s*페이|카카오페이|네이버페이)(?=\s|$)"#,
            #"(?:결제|승인|취소|출금)?(?:했어요|되었습니다|됐어요)(?![가-힣])"#,
            #"(?<![A-Za-z가-힣0-9])(?:완료|출금)(?![A-Za-z가-힣0-9])"#,
            // Issuer names only with a card/bank suffix or as the leading header, so "우리동네마트" survives.
            "(?:\(issuerNames))\\s*(?:체크|신용)?\\s*(?:카드|은행|BC)",
            "^\\s*(?:\(issuerNames))(?=\\s|[0-9(]|$)",
            #"\S*님"#,
            #"\S*\*\S*"#,
            #"승인취소|결제취소|취소|환불|승인|결제|사용|일시불|할부\s*[0-9]*\s*(?:개월)?|체크|신용|카드|해외|국내"#,
            #"(?<![A-Za-z가-힣0-9])[0-9]+(?![A-Za-z가-힣0-9])"#,
        ]
        for pattern in removals {
            t = t.replacingOccurrences(of: pattern, with: " ", options: [.regularExpression, .caseInsensitive])
        }
        let tokens = t.components(separatedBy: .whitespacesAndNewlines)
            .map { $0.trimmingCharacters(in: .punctuationCharacters.union(.symbols)) }
            .map { $0.count > 2 && $0.hasSuffix("에서") ? String($0.dropLast(2)) : $0 }   // "올리브영에서"
            .filter { $0.rangeOfCharacter(from: .letters) != nil }
        return tokens.isEmpty ? "카드 결제" : tokens.joined(separator: " ")
    }

    // MARK: Dedupe

    /// Dated notifications hash their own minute. Undated ones get a per-invocation ID (two real payments
    /// on the same day both save); retries are blocked by the 5-minute `RecentUndatedNotifications` window.
    static func dedupeID(text: String, senderApp: String?, explicitDate: Date?, now: Date, calendar: Calendar = .current) -> UUID {
        let normalizedText = text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        let bucket = explicitDate.map { "m\(Int($0.timeIntervalSince1970 / 60))" } ?? "t\(now.timeIntervalSince1970)"
        let source = "\(normalizedText)|\(senderApp ?? "")|\(bucket)"
        var bytes = Array(SHA256.hash(data: Data(source.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50   // name-based UUID layout
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    // MARK: Cancellation

    /// Expense the cancellation refers to, or nil when unsure (never deletes on a guess).
    /// Only same-amount expenses in the 14 days up to the cancellation count. An exact merchant match wins
    /// (most recent); otherwise a looser match is accepted only when it is the single candidate and the
    /// two names don't name different branches ("강남점" vs "홍대점").
    static func findCancellationTarget<R: CardLedgerRecord>(in records: [R], parsed: ParsedCardNotification) -> R? {
        guard parsed.isCancellation else { return nil }
        let key = normalize(parsed.merchant)
        let brand = BrandCatalog.match(in: parsed.merchant)
        let earliest = parsed.date.addingTimeInterval(-14 * 86_400)
        let window = records.filter {
            $0.kind == .expense && $0.amount == parsed.amount && $0.date >= earliest && $0.date <= parsed.date
        }
        if let exact = window.filter({ !key.isEmpty && normalize($0.memo) == key }).max(by: { $0.date < $1.date }) {
            return exact
        }
        let loose = window.filter { record in
            let memo = normalize(record.memo)
            guard !memo.isEmpty, !key.isEmpty, !namesDifferentBranches(memo, key),
                  !differentBrandQualifiers(memo, key, brand: brand) else { return false }
            if memo.contains(key) || key.contains(memo) { return true }
            if let brand, BrandCatalog.match(in: record.memo) == brand { return true }
            return false
        }
        return loose.count == 1 ? loose[0] : nil
    }

    /// "스타벅스 강남" vs "스타벅스 홍대": both carry extra tokens beyond the brand and they differ.
    private static func differentBrandQualifiers(_ a: String, _ b: String, brand: BrandInfo?) -> Bool {
        guard let brand, let keys = BrandCatalog.entries.first(where: { $0.0 == brand })?.1 else { return false }
        func rest(_ text: String) -> String {
            keys.map(normalize).sorted { $0.count > $1.count }
                .reduce(text) { $0.replacingOccurrences(of: $1, with: "") }
        }
        let (ra, rb) = (rest(a), rest(b))
        return !ra.isEmpty && !rb.isEmpty && ra != rb
    }

    private static func namesDifferentBranches(_ a: String, _ b: String) -> Bool {
        a != b && a.hasSuffix("점") && b.hasSuffix("점")
    }

    private static func normalize(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: " ", with: "")
    }
}

/// Bounded, persisted list of cancellation event IDs already applied, so a replayed
/// cancellation never deletes a second, unrelated expense.
enum ProcessedCancellations {
    static let key = "processedCancellations"
    static let limit = 200

    static func contains(_ id: UUID, defaults: UserDefaults = .standard) -> Bool {
        (defaults.stringArray(forKey: key) ?? []).contains(id.uuidString)
    }

    static func record(_ id: UUID, defaults: UserDefaults = .standard) {
        var ids = (defaults.stringArray(forKey: key) ?? []).filter { $0 != id.uuidString }
        ids.append(id.uuidString)
        defaults.set(Array(ids.suffix(limit)), forKey: key)
    }
}

/// Undated notifications seen in the last 5 minutes (text + sender app), persisted so a
/// re-delivered notification is skipped while a later identical payment still saves.
enum RecentUndatedNotifications {
    static let key = "recentUndatedCardNotifications"
    static let window: TimeInterval = 300

    private static func signature(_ text: String, _ senderApp: String?) -> String {
        let normalized = text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        return "\(senderApp ?? "")|\(normalized)"
    }

    private static func recent(now: Date, defaults: UserDefaults) -> [String: Double] {
        let all = defaults.dictionary(forKey: key) as? [String: Double] ?? [:]
        return all.filter { now.timeIntervalSince1970 - $0.value < window }
    }

    static func contains(text: String, senderApp: String?, now: Date = .now, defaults: UserDefaults = .standard) -> Bool {
        recent(now: now, defaults: defaults)[signature(text, senderApp)] != nil
    }

    static func record(text: String, senderApp: String?, now: Date = .now, defaults: UserDefaults = .standard) {
        var entries = recent(now: now, defaults: defaults)
        entries[signature(text, senderApp)] = now.timeIntervalSince1970
        defaults.set(entries, forKey: key)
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
