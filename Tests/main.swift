import Foundation

// Run on the Mac without a simulator or Apple Intelligence model.
var checks = 0
func check(_ condition: @autoclosure () -> Bool, _ label: String) {
    precondition(condition(), label)
    checks += 1
}

check(DraftValidation.amount(from: "6,500") == 6500, "comma-separated KRW")
for invalid in ["", "0", "-1", "1.5", "6500원", "999999999999999999999999999", "１２３"] {
    check(DraftValidation.amount(from: invalid) == nil, "reject unsafe amount: \(invalid)")
}
let seoul = TimeZone(identifier: "Asia/Seoul")!
check(DraftValidation.date(from: "2026-02-30", timeZone: seoul) == nil, "invalid day")
check(DraftValidation.date(from: "2026-2-3", timeZone: seoul) == nil, "require exact format")
check(DraftValidation.date(from: "2026-10-15 extra", timeZone: seoul) == nil, "reject suffix")
let midnight = DraftValidation.date(from: "2026-10-15", timeZone: seoul)!
check(DraftValidation.dateText(midnight, timeZone: seoul) == "2026-10-15", "local day round trip")
check(DraftValidation.dateText(midnight, timeZone: TimeZone(secondsFromGMT: 0)!) == "2026-10-14", "time zone boundary")
check(DraftValidation.date(from: "2028-02-29", timeZone: seoul) != nil, "leap day")
print("Passed \(checks) validation checks")

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = seoul
calendar.firstWeekday = 1
let february = ExpenseCalendar.days(in: DraftValidation.date(from: "2028-02-15", timeZone: seoul)!, calendar: calendar)
check(february.compactMap { $0 }.count == 29, "calendar includes leap day")
check(february.count % 7 == 0, "calendar has whole weeks")
check(february.prefix(while: { $0 == nil }).count == 2, "Tuesday offset for Sunday-first week")
calendar.firstWeekday = 2
let mondayFirst = ExpenseCalendar.days(in: DraftValidation.date(from: "2028-02-15", timeZone: seoul)!, calendar: calendar)
check(mondayFirst.prefix(while: { $0 == nil }).count == 1, "Monday-first locale offset")
calendar.timeZone = TimeZone(identifier: "America/New_York")!
let march = ExpenseCalendar.days(in: DraftValidation.date(from: "2026-03-15", timeZone: calendar.timeZone)!, calendar: calendar).compactMap { $0 }
check(march.count == 31, "DST month day count")
check(march.allSatisfy { calendar.component(.hour, from: $0) == 0 }, "DST preserves local midnight")
let december = ExpenseCalendar.days(in: DraftValidation.date(from: "2026-12-01", timeZone: calendar.timeZone)!, calendar: calendar).compactMap { $0 }
check(december.count == 31 && calendar.component(.month, from: december.last!) == 12, "year-end stays within month")
print("Passed \(checks) total validation and calendar checks")

func rejects(_ label: String, _ action: () throws -> Void) {
    do { try action(); preconditionFailure("Expected rejection: \(label)") }
    catch { checks += 1 }
}
check(DraftValidation.amount(from: "1000000000000") == DraftValidation.maximumAmount, "upper amount boundary")
check(DraftValidation.amount(from: "1000000000001") == nil, "reject oversized amount")
check(ExpenseCategory.categories(for: .income).allSatisfy { $0.kind == .income }, "income categories separated")
check(ExpenseCategory.categories(for: .expense).count == 20, "20 expense categories")
// Expense categories must match the classification dataset (IDs and names) exactly.
let datasetCategories = try JSONDecoder().decode([[String: String]].self,
    from: Data(contentsOf: URL(fileURLWithPath: "datasets/category-classification/v0.2/categories.json")))
check(datasetCategories.map { $0["id"]! } == ExpenseCategory.categories(for: .expense).map { $0.serverID! }, "server IDs match categories.json order")
check(datasetCategories.map { $0["name"]! } == ExpenseCategory.categories(for: .expense).map(\.rawValue), "names match categories.json")
check(ExpenseCategory.categories(for: .income).allSatisfy { $0.serverID == nil }, "income has no server ID")
for (legacy, current) in [("카페", "카페·간식"), ("문화", "문화·취미"), ("의료", "의료·건강"), ("주거", "주거·공과금"), ("식비", "식비"), ("미정", "미정")] {
    check(ExpenseCategory.normalized(legacy) == current, "legacy name \(legacy) -> \(current)")
}
// On-device RAG corpus: bundled file loads, retrieval finds the right neighbours, every decision formats.
let retriever = try CategoryRetriever(contentsOf: URL(fileURLWithPath: "MemoBooks/Resources/category_examples.json"))
check(retriever.count == 835, "RAG corpus is the 835-row train split")
check(retriever.search("스벅 아이스 아메리카노 4500", k: 8).contains { $0.c == "cafe_snack" }, "cafe query retrieves cafe_snack examples")
check(retriever.search("", k: 8).isEmpty && retriever.promptSection(for: "1234").isEmpty, "empty or digits-only query adds no examples")
let section = retriever.promptSection(for: "월급 입금 이체 환불 편의점 결제", k: 40)
check(section.hasPrefix("비슷한 입력의 정답 사례:") && section.split(separator: "\n").count == 41, "prompt section lists k examples")
check(section.contains("→ 지출, 카테고리 ") && section.contains("needsReview=true") && section.contains("지출 아님"), "all decision kinds are formatted")
check(retriever.search("스벅 아아 4500", k: 8).contains { $0.c == "cafe_snack" }, "slang cafe query retrieves cafe_snack")
check(retriever.search("   ", k: 8).isEmpty, "whitespace-only query adds no examples")
// Personal RAG: the user's own correction outranks the bundled neighbours for the same input.
let personalQuery = "스벅 아아 4500"
check(retriever.search(personalQuery, k: 1).first?.c != "gift_event", "bundled top hit is not the user's category")
let correction = CategoryRetriever.userExample(memo: "스벅 아아", category: ExpenseCategory.giftEvent.rawValue)!
check(retriever.search(personalQuery, k: 1, userExamples: [correction]).first == correction, "user correction ranks first")
check(retriever.promptSection(for: personalQuery, userExamples: [correction]).contains("스벅 아아 → 지출, 카테고리 선물·경조사"), "user case reaches the prompt")
check(retriever.search("월세 이체", k: 8, userExamples: [correction]).allSatisfy { $0 != correction }, "unrelated user case is not injected")
let unseen = CategoryRetriever.userExample(memo: "뽀로로파크", category: "교육")!
check(retriever.search("뽀로로파크 15000", k: 1, userExamples: [unseen]).first == unseen, "user-only words still match")
check(CategoryRetriever.userExample(memo: "월급", category: ExpenseCategory.salary.rawValue) == nil
      && CategoryRetriever.userExample(memo: " ", category: "식비") == nil
      && CategoryRetriever.userExample(memo: "커피", category: "카페")?.c == "cafe_snack", "income/empty skipped, legacy names map")
check(retriever.search(personalQuery, k: 0).isEmpty && retriever.search(personalQuery, k: -1, userExamples: [correction]).isEmpty, "k <= 0 returns nothing")
let many = (1...5).map { CategoryRetriever.Example(t: "뽀로로파크 \($0)호점", d: "classified", c: "education") }
check(retriever.search("뽀로로파크", k: 8, userExamples: many).filter { $0.c == "education" }.count == 5, "all 5 user cases reach search")
let same = CategoryRetriever.Example(t: "스벅 아아", d: "classified", c: "cafe_snack")
check(retriever.search(personalQuery, k: 1, userExamples: [same, correction]).first == same, "equal-score user cases keep input order")
let bundledTop = retriever.search(personalQuery, k: 1)[0]
let dup = CategoryRetriever.Example(t: bundledTop.t, d: "classified", c: "gift_event")
check(retriever.search(bundledTop.t, k: 1, userExamples: [dup]).first == dup, "user case beats identical bundled case")
// Personal RAG eligibility: uncorrected AI rows are skipped; manual and user-confirmed rows count.
func personal(_ ai: Bool, _ confirmed: Bool, raw: String? = nil) -> CategoryRetriever.Example? {
    CategoryRetriever.personalExample(memo: "스타벅스", rawInput: raw, category: "선물·경조사", isAiClassified: ai, isCategoryUserConfirmed: confirmed)
}
check(personal(true, false) == nil, "uncorrected AI row is not a personal case")
check(personal(false, false)?.c == "gift_event" && personal(true, true)?.c == "gift_event", "manual and user-confirmed rows are personal cases")
check(personal(true, true, raw: "  ")?.t == "스타벅스" && personal(true, true, raw: "스벅 아아 4500")?.t == "스벅 아아 4500", "raw input preferred, blank falls back to memo")
let rawCase = personal(false, false, raw: "뽀로로 키즈카페 입장")!, memoCase = personal(false, false)!
check(retriever.search("뽀로로 키즈카페 12000", k: 1, userExamples: [memoCase, rawCase]).first == rawCase, "search matches on raw input, not the AI memo")
// CSV export: BOM, header, RFC 4180 escaping, formula guard, empty list.
func csvRecord(_ memo: String, raw: String? = nil, kind: TransactionKind = .expense) -> BackupRecord {
    BackupRecord(id: UUID(), amount: 4500, category: "카페·간식", memo: memo, date: DraftValidation.date(from: "2026-12-06", timeZone: .current)!,
                 createdAt: .now, isAiClassified: true, kind: kind, rawInput: raw)
}
let emptyCSV = BackupCodec.csv([])
check(emptyCSV.hasPrefix("\u{FEFF}") && emptyCSV == "\u{FEFF}date,kind,category,amount,memo,raw_input", "empty list is BOM + header only")
let csvText = BackupCodec.csv([csvRecord("커피", raw: "스벅 아아 4500"), csvRecord("a,b \"q\"\n줄", kind: .income), csvRecord("=SUM(A1)")])
let csvLines = csvText.components(separatedBy: "\r\n")
check(Data(csvText.utf8).prefix(3) == Data([0xEF, 0xBB, 0xBF]), "UTF-8 BOM bytes")
check(csvLines[1] == "2026-12-06,expense,카페·간식,4500,커피,스벅 아아 4500", "plain row unquoted")
check(csvText.contains("2026-12-06,income,카페·간식,4500,\"a,b \"\"q\"\"\n줄\","), "comma/quote/newline memo quoted and quotes doubled")
check(csvText.hasSuffix(",\"'=SUM(A1)\","), "formula-like memo neutralised and quoted")
let corpus = try JSONDecoder().decode([CategoryRetriever.Example].self,
    from: Data(contentsOf: URL(fileURLWithPath: "MemoBooks/Resources/category_examples.json")))
check(corpus.allSatisfy { $0.d != "classified" || ExpenseCategory(serverID: $0.c ?? "") != nil }, "every classified example maps to an app category")
check(Set(corpus.map(\.d)) == ["classified", "needs_review", "not_expense", "out_of_scope"], "corpus has the four decisions")
let evalTexts = Set(try String(contentsOfFile: "datasets/category-classification/v0.2/eval_independent.jsonl", encoding: .utf8)
    .split(separator: "\n").map { try JSONDecoder().decode([String: String?].self, from: Data($0.utf8))["text"]!! })
check(corpus.allSatisfy { !evalTexts.contains($0.t) }, "no independent-eval text leaks into the RAG corpus")

// Server /classify responses map to app decisions; anything malformed is needsReview.
func server(_ json: String) -> ServerClassification { ServerClassification.decode(Data(json.utf8)) }
check(server(#"{"decision":"classified","category_id":"cafe_snack","category":"카페·간식","latency_ms":700}"#) == .classified(.cafe), "server classified")
check(server(#"{"decision":"needs_review","category_id":null}"#) == .needsReview, "server needs_review")
check(server(#"{"decision":"not_expense","category_id":null}"#) == .notExpense, "server not_expense")
check(server(#"{"decision":"out_of_scope","category_id":null}"#) == .outOfScope, "server out_of_scope")
for bad in ["", "nope", #"{"decision":"classified","category_id":"pizza"}"#, #"{"decision":"classified"}"#, #"{"decision":"maybe"}"#] {
    check(server(bad) == .needsReview, "server fallback: \(bad)")
}
let sample = BackupRecord(id: UUID(), amount: 6500, category: "카페", memo: "커피, \"아이스\"\n두 잔",
                          date: midnight, createdAt: midnight, isAiClassified: true, kind: .expense)
let incomeRecord = BackupRecord(id: UUID(), amount: 100000, category: "용돈", memo: "용돈 받음",
                               date: midnight, createdAt: midnight, isAiClassified: false, kind: .income)
let encoded = try BackupCodec.encode([sample, incomeRecord])
let decoded = try BackupCodec.decode(encoded)
check(decoded.records == [sample, incomeRecord], "backup round trip preserves IDs, types and Korean text")
let emptyBackup = try BackupCodec.decode(BackupCodec.encode([]))
check(emptyBackup.records.isEmpty, "empty backup round trip")
rejects("duplicate UUID") { _ = try BackupCodec.encode([sample, sample]) }
rejects("unsupported version") {
    let invalid = String(data: encoded, encoding: .utf8)!.replacingOccurrences(of: "\"version\" : 1", with: "\"version\" : 99")
    _ = try BackupCodec.decode(Data(invalid.utf8))
}
rejects("oversized input") { _ = try BackupCodec.decode(Data(repeating: 0, count: BackupCodec.maximumBytes + 1)) }
rejects("malformed JSON") { _ = try BackupCodec.decode(Data("{}".utf8)) }
func record(amount: Int = 1, category: String = "기타", memo: String = "메모", date: Date = midnight,
            kind: TransactionKind = .expense) -> BackupRecord {
    BackupRecord(id: UUID(), amount: amount, category: category, memo: memo, date: date,
                 createdAt: midnight, isAiClassified: false, kind: kind)
}
rejects("negative amount") { _ = try BackupCodec.encode([record(amount: -1)]) }
rejects("zero amount") { _ = try BackupCodec.encode([record(amount: 0)]) }
rejects("huge amount") { _ = try BackupCodec.encode([record(amount: Int.max)]) }
rejects("blank memo") { _ = try BackupCodec.encode([record(memo: " \n ")]) }
rejects("long memo") { _ = try BackupCodec.encode([record(memo: String(repeating: "가", count: 501))]) }
rejects("unknown category") { _ = try BackupCodec.encode([record(category: "미정")]) }
rejects("income with expense category") { _ = try BackupCodec.encode([record(kind: .income)]) }
rejects("date out of range") { _ = try BackupCodec.encode([record(date: Date(timeIntervalSince1970: -1))]) }
rejects("too many records") { try BackupCodec.validate(Array(repeating: sample, count: 50_001)) }
let csv = BackupCodec.csv([sample, incomeRecord])
check(csv.hasPrefix("\u{FEFF}"), "CSV BOM for Korean spreadsheet compatibility")
check(csv.contains("\"커피, \"\"아이스\"\"\n두 잔\""), "CSV quotes, commas and embedded newlines")
for dangerous in ["=1+1", "+SUM(A1)", "-10", "@SUM(A1)", "  =1+1", "\t=1+1"] {
    check(BackupCodec.csv([record(memo: dangerous)]).contains("\"'" + dangerous), "CSV formula injection protection")
}
print("Passed \(checks) total validation, calendar and backup checks")
let largeBackup = (0..<14_000).map { _ in record(memo: String(repeating: "가", count: 500)) }
rejects("export refuses a backup that its importer cannot read") { _ = try BackupCodec.encode(largeBackup) }
print("Passed \(checks) total checks including backup size symmetry")

let watchSentAt = Date(timeIntervalSince1970: 1_790_000_000)
let voiceEditedAt = watchSentAt.addingTimeInterval(86400 * 2)
let watchReference = DraftValidation.entryReferenceDate(watchNoteID: "watch-note", timestamp: watchSentAt.timeIntervalSince1970, now: voiceEditedAt)
check(watchReference == watchSentAt, "voice edits preserve Watch note date reference")
check(DraftValidation.entryReferenceDate(watchNoteID: "", timestamp: watchSentAt.timeIntervalSince1970, now: voiceEditedAt) == voiceEditedAt, "new phone entries use current date")

let selectedCalendarDay = watchSentAt.addingTimeInterval(-86400)
check(DraftValidation.entryReferenceDate(watchNoteID: "", timestamp: watchSentAt.timeIntervalSince1970, selectedDate: selectedCalendarDay, now: voiceEditedAt) == selectedCalendarDay, "calendar entry uses selected day")
check(DraftValidation.entryReferenceDate(watchNoteID: "watch-note", timestamp: watchSentAt.timeIntervalSince1970, selectedDate: selectedCalendarDay, now: voiceEditedAt) == watchSentAt, "Watch origin takes priority over calendar selection")

print("Passed \(checks) checks including calendar and Watch draft reference preservation")
