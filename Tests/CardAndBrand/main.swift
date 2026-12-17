import Foundation

var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "Asia/Seoul")!
let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 20, minute: 0))!
func at(_ m: Int, _ d: Int, _ h: Int, _ mi: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: m, day: d, hour: h, minute: mi))! }
func check(_ ok: Bool, _ message: String) { precondition(ok, message) }

// Card approvals: amount, merchant, date, company; 누적/잔액 ignored.
let samples: [(String, String?, Int, String, Date, String)] = [
    ("[Web발신]\n신한카드(1234)승인 홍*동 12,500원(일시불)12/18 13:45 스타벅스강남 누적1,234,567원", nil, 12500, "스타벅스강남", at(12, 18, 13, 45), "신한카드"),
    ("KB국민카드1234승인\n홍*동님\n8,900원 일시불\n12/17 09:12\nGS25역삼점\n누적 345,000원", nil, 8900, "GS25역삼점", at(12, 17, 9, 12), "KB국민카드"),
    ("[현대카드] 홍길동님 45,000원 승인 12.16 19:30 쿠팡 잔액 1,000,000원", nil, 45000, "쿠팡", at(12, 16, 19, 30), "현대카드"),
    ("승인 1234 15,000원 일시불 2026-12-15 12:00 맥도날드 강남점 한도 500,000원", "삼성카드", 15000, "맥도날드 강남점", at(12, 15, 12, 0), "삼성카드"),
]
for (text, app, amount, merchant, date, company) in samples {
    guard let p = CardNotificationParser.parse(text: text, senderApp: app, now: now, calendar: cal) else { preconditionFailure("parse failed: \(text)") }
    check(p.amount == amount, "amount \(p.amount) for \(text)")
    check(p.merchant == merchant, "merchant '\(p.merchant)' for \(text)")
    check(p.date == date, "date \(p.date) for \(text)")
    check(p.cardCompany == company, "company \(p.cardCompany ?? "nil") for \(text)")
    check(!p.isCancellation, "not cancel")
}
let noDate = CardNotificationParser.parse(text: "신한카드 승인 3,000원 이디야", senderApp: nil, now: now, calendar: cal)!
check(noDate.date == now, "fallback date is now")

// Cancellation detection + matching.
struct Row: CardLedgerRecord { let amount: Int; let memo: String; let date: Date; var kind: TransactionKind = .expense }
let rows = [Row(amount: 45000, memo: "쿠팡", date: at(12, 10, 10, 0)), Row(amount: 45000, memo: "쿠팡", date: at(12, 16, 19, 30)),
            Row(amount: 45000, memo: "무신사", date: at(12, 17, 9, 0)), Row(amount: 45000, memo: "쿠팡", date: at(11, 20, 9, 0))]
let cancel = CardNotificationParser.parse(text: "[현대카드] 홍길동님 45,000원 승인취소 12.18 10:00 쿠팡", senderApp: nil, now: now, calendar: cal)!
check(cancel.isCancellation && cancel.merchant == "쿠팡", "cancel parsed: \(cancel.merchant)")
check(CardNotificationParser.findCancellationTarget(in: rows, parsed: cancel)?.date == at(12, 16, 19, 30), "most recent match")
let unknown = CardNotificationParser.parse(text: "신한카드 결제취소 9,999원 12/18 10:00 다른가게", senderApp: nil, now: now, calendar: cal)!
check(CardNotificationParser.findCancellationTarget(in: rows, parsed: unknown) == nil, "no match → nil")
let approval = CardNotificationParser.parse(text: samples[2].0, senderApp: nil, now: now, calendar: cal)!
check(CardNotificationParser.findCancellationTarget(in: rows, parsed: approval) == nil, "non-cancel → nil")

// Dedupe ID is deterministic.
let a = CardNotificationParser.parse(text: samples[0].0, senderApp: "신한SOL", now: now, calendar: cal)!
let b = CardNotificationParser.parse(text: samples[0].0, senderApp: "신한SOL", now: now.addingTimeInterval(500), calendar: cal)!
let c = CardNotificationParser.parse(text: samples[1].0, senderApp: "신한SOL", now: now, calendar: cal)!
check(a.dedupeID == b.dedupeID && a.dedupeID != c.dedupeID, "dedupe IDs")

// Quick record.
let q1 = QuickRecordParser.parse("올영 립밤 6200원")!
check(q1.title == "올리브영 립밤" && q1.amount == 6200 && q1.brand?.name == "올리브영" && q1.category == .beauty, "quick 1: \(q1)")
let q2 = QuickRecordParser.parse("김밥 4천원")!
check(q2.title == "김밥" && q2.amount == 4000 && q2.brand == nil, "quick 2: \(q2)")
let q3 = QuickRecordParser.parse("점심 1만2천원")!
check(q3.title == "점심" && q3.amount == 12000, "quick 3: \(q3)")

// Brand nicknames.
check(BrandCatalog.match(in: "올영")?.name == "올리브영", "올영")
check(BrandCatalog.match(in: "스벅 라떼")?.name == "스타벅스", "스벅")
check(BrandCatalog.match(in: "배민 치킨")?.name == "배달의민족", "배민")
check(BrandCatalog.match(in: "쿠팡이츠 떡볶이")?.name == "쿠팡이츠", "longest first")
check(BrandCatalog.match(in: "cu 삼각김밥")?.name == "CU", "case-insensitive")
check(BrandCatalog.match(in: "동네분식") == nil, "unregistered → nil")
check(BrandCatalog.match(in: "Accurate") == nil, "no partial latin match")
check(BrandCatalog.entries.count >= 35, "catalog size")
print("Passed card notification, quick record, and brand catalog checks")
