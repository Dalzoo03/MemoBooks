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
let rows = [Row(amount: 45000, memo: "쿠팡", date: at(12, 18, 18, 0)), Row(amount: 45000, memo: "쿠팡", date: at(12, 10, 10, 0)), Row(amount: 45000, memo: "쿠팡", date: at(12, 16, 19, 30)),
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
// Review regressions.
check(CardNotificationParser.parse(text: "신한카드 누적 이용금액 300,000원 승인 5,000원 스타벅스", senderApp: nil, now: now, calendar: cal)?.amount == 5000, "labeled total ignored")
for text in ["신한카드 승인거절 5,000원 스타벅스", "KB국민카드 결제실패 5,000원 이디야", "현대카드 한도초과 12,000원 쿠팡", "삼성카드 잔액부족 3,000원 CU"] {
    check(CardNotificationParser.parse(text: text, senderApp: nil, now: now, calendar: cal) == nil, "declined rejected: \(text)")
}
check(CardNotificationParser.parse(text: "신한카드 승인 5,000원 우리동네마트", senderApp: nil, now: now, calendar: cal)?.merchant == "우리동네마트", "merchant keeps 우리")
check(CardNotificationParser.parse(text: "우리카드 승인 5,000원 동네마트", senderApp: nil, now: now, calendar: cal)?.merchant == "동네마트", "issuer header removed")
let undatedA = CardNotificationParser.parse(text: "신한카드 승인 3,000원 이디야", senderApp: "SMS", now: now, calendar: cal)!
let undatedB = CardNotificationParser.parse(text: "신한카드 승인 3,000원 이디야", senderApp: "SMS", now: now.addingTimeInterval(60), calendar: cal)!
check(!undatedA.hasExplicitDate && undatedA.dedupeID != undatedB.dedupeID, "undated IDs are per invocation")
let undatedSuite = "CardAndBrandUndated.\(UUID().uuidString)"
let undatedDefaults = UserDefaults(suiteName: undatedSuite)!
let undatedText = "신한카드 승인 3,000원 이디야"
check(!RecentUndatedNotifications.contains(text: undatedText, senderApp: "SMS", now: now, defaults: undatedDefaults), "first undated is new")
RecentUndatedNotifications.record(text: undatedText, senderApp: "SMS", now: now, defaults: undatedDefaults)
check(RecentUndatedNotifications.contains(text: undatedText, senderApp: "SMS", now: now.addingTimeInterval(60), defaults: undatedDefaults), "redelivery after 1 min blocked")
check(!RecentUndatedNotifications.contains(text: undatedText, senderApp: "KakaoTalk", now: now.addingTimeInterval(60), defaults: undatedDefaults), "other sender not blocked")
check(!RecentUndatedNotifications.contains(text: undatedText, senderApp: "SMS", now: now.addingTimeInterval(4 * 3600), defaults: undatedDefaults), "same payment hours later is new")
undatedDefaults.removePersistentDomain(forName: undatedSuite)
check(CardNotificationParser.parse(text: "신한카드 승인 5,000원 오류동김밥", senderApp: nil, now: now, calendar: cal)?.merchant == "오류동김밥", "오류동 merchant parsed")
check(CardNotificationParser.parse(text: "신한카드 거래거절 5,000원 이디야", senderApp: nil, now: now, calendar: cal) == nil, "거래거절 rejected")
let qualifiedRows = [Row(amount: 5000, memo: "스타벅스 강남", date: at(12, 17, 9, 0))]
let hongdae = CardNotificationParser.parse(text: "신한카드 승인취소 5,000원 12/18 10:00 스타벅스 홍대", senderApp: nil, now: now, calendar: cal)!
check(CardNotificationParser.findCancellationTarget(in: qualifiedRows, parsed: hongdae) == nil, "different qualifiers not matched")
let gangnam = CardNotificationParser.parse(text: "신한카드 승인취소 5,000원 12/18 10:00 스타벅스 강남", senderApp: nil, now: now, calendar: cal)!
check(CardNotificationParser.findCancellationTarget(in: qualifiedRows, parsed: gangnam)?.memo == "스타벅스 강남", "same qualifier matched")
let branchRows = [Row(amount: 5000, memo: "스타벅스강남점", date: at(12, 17, 9, 0))]
let otherBranch = CardNotificationParser.parse(text: "신한카드 승인취소 5,000원 12/18 10:00 스타벅스홍대점", senderApp: nil, now: now, calendar: cal)!
check(CardNotificationParser.findCancellationTarget(in: branchRows, parsed: otherBranch) == nil, "different branch not matched")
let ambiguousRows = [Row(amount: 5000, memo: "스타벅스 라떼", date: at(12, 15, 9, 0)), Row(amount: 5000, memo: "스벅 커피", date: at(12, 16, 9, 0))]
let brandOnly = CardNotificationParser.parse(text: "신한카드 승인취소 5,000원 12/18 10:00 스타벅스", senderApp: nil, now: now, calendar: cal)!
check(CardNotificationParser.findCancellationTarget(in: ambiguousRows, parsed: brandOnly) == nil, "ambiguous loose matches refused")
check(CardNotificationParser.findCancellationTarget(in: [ambiguousRows[0]], parsed: brandOnly)?.memo == "스타벅스 라떼", "single loose match accepted")
let suite = "CardAndBrandTests.\(UUID().uuidString)"
let defaults = UserDefaults(suiteName: suite)!
check(!ProcessedCancellations.contains(cancel.dedupeID, defaults: defaults), "not yet processed")
ProcessedCancellations.record(cancel.dedupeID, defaults: defaults)
check(ProcessedCancellations.contains(cancel.dedupeID, defaults: defaults), "processed recorded")
for _ in 0..<250 { ProcessedCancellations.record(UUID(), defaults: defaults) }
check((defaults.stringArray(forKey: ProcessedCancellations.key) ?? []).count == ProcessedCancellations.limit, "bounded to 200")
check(!ProcessedCancellations.contains(cancel.dedupeID, defaults: defaults), "oldest evicted")
defaults.removePersistentDomain(forName: suite)


// Fintech app push notifications
let fintech: [(String, Int, String, String, Bool)] = [
    ("[토스페이] 올리브영에서 6,200원 결제했어요", 6200, "올리브영", "토스뱅크", false),
    ("토스뱅크 체크카드 4,500원 결제 스타벅스", 4500, "스타벅스", "토스뱅크", false),
    ("카카오뱅크 8,900원 출금 · 배달의민족", 8900, "배달의민족", "카카오뱅크", false),
    ("신한SOL페이 12,000원 결제 완료 GS25", 12000, "GS25", "신한카드", false),
    ("KB Pay 7,500원 승인 메가커피", 7500, "메가커피", "KB국민카드", false),
    ("토스뱅크 체크카드 6,200원 결제취소 올리브영", 6200, "올리브영", "토스뱅크", true),
]
for (text, amount, merchant, company, cancel) in fintech {
    let p = CardNotificationParser.parse(text: text, senderApp: nil, now: now, calendar: cal)!
    check(p.amount == amount && p.merchant == merchant && p.isCancellation == cancel, "fintech \(text): \(p)")
    check(p.cardCompany == company, "fintech company \(text): \(String(describing: p.cardCompany))")
    check(BrandCatalog.match(in: p.merchant)?.name == merchant, "fintech brand \(text)")
}

// Non-payment notifications from bank/pay apps are not expenses
for text in ["이번 주 쿠폰! 5,000원 할인", "토스뱅크 50,000원 출금 · 내 계좌 이체", "30,000원 입금되었어요",
             "친구 초대하고 5,000원 받기", "포인트가 쌓였어요 1,000원"] {
    check(CardNotificationParser.parse(text: text, senderApp: nil, now: now, calendar: cal) == nil, "non-payment rejected: \(text)")
}
let wallet = CardNotificationParser.parse(text: "스타벅스 5000원", senderApp: "Wallet", now: now, calendar: cal)
check(wallet?.amount == 5000 && wallet?.merchant == "스타벅스", "wallet short format: \(String(describing: wallet))")
check(CardNotificationParser.parse(text: "신한카드 승인 5,000원 출금동김밥", senderApp: nil, now: now, calendar: cal)?.merchant == "출금동김밥", "출금동김밥 kept")
// Sender-aware payment keyword requirement and header anchoring
for (text, app) in [("이번 달 카드대금 50,000원", "토스"), ("토스뱅크 50,000원 출금 · ATM", "토스"), ("이번 주 쿠폰! 5,000원 할인", "토스")] {
    check(CardNotificationParser.parse(text: text, senderApp: app, now: now, calendar: cal) == nil, "app non-payment rejected: \(text)")
}
for text in ["신한카드 5,000원 승인 할인마트", "할인마트 5000원"] {
    let p = CardNotificationParser.parse(text: text, senderApp: nil, now: now, calendar: cal)
    check(p?.amount == 5000 && p?.merchant == "할인마트", "할인마트 kept: \(String(describing: p))")
}
check(CardNotificationParser.parse(text: "신한카드 승인 5,000원 네이버페이 가맹점", senderApp: nil, now: now, calendar: cal)?.merchant == "네이버페이 가맹점", "mid-text pay name kept")
check(CardNotificationParser.parse(text: "이번 달 결제 예정 금액 50,000원", senderApp: "토스", now: now, calendar: cal) == nil, "billing notice rejected")
check(CardNotificationParser.parse(text: "이번 달 카드 이용금액 50,000원", senderApp: nil, now: now, calendar: cal) == nil, "usage summary rejected")
check(CardNotificationParser.parse(text: "스타벅스 강남점 5000원", senderApp: "Wallet", now: now, calendar: cal)?.merchant == "스타벅스 강남점", "wallet with branch")
let walletMulti = CardNotificationParser.parse(text: "스타벅스 강남 대로점 5000원", senderApp: "Wallet", now: now, calendar: cal)
check(walletMulti?.amount == 5000 && walletMulti?.merchant == "스타벅스 강남 대로점", "wallet multi-word: \(String(describing: walletMulti))")
let dueDate = CardNotificationParser.parse(text: "신한카드 승인 12,000원 스타벅스 (결제 예정일 01/15)", senderApp: nil, now: now, calendar: cal)
check(dueDate?.amount == 12000 && dueDate?.merchant == "스타벅스", "approval with 예정일: \(String(describing: dueDate))")
for text in ["이번 달 결제 예정금액 50,000원", "내일 50,000원이 결제될 예정입니다", "결제 예정일 01/15 금액 50,000원"] {
    check(CardNotificationParser.parse(text: text, senderApp: "토스", now: now, calendar: cal) == nil, "scheduled notice rejected: \(text)")
}
print("Passed card notification, quick record, and brand catalog checks")
