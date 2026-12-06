import Foundation
import SwiftData

@MainActor func verifyStore() throws {
    let url = URL(fileURLWithPath: CommandLine.arguments[1])
    let container = try ModelContainer(for: Expense.self, configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
    let context = ModelContext(container)
    var checks = 0
    func check(_ value: Bool, _ title: String) { precondition(value, title); checks += 1 }
    let records = try context.fetch(FetchDescriptor<Expense>())
    check(records.count == 1, "migration preserves row count")
    let old = records[0]
    check(old.amount == 6500 && old.memo == "이전 버전 기록" && old.isAiClassified, "migration preserves original fields")
    check(old.kind == .expense, "missing kind defaults to expense")
    let first = try BackupService.snapshot(records, context: context)
    let second = try BackupService.snapshot(records, context: context)
    check(first[0].id == second[0].id, "legacy ID assignment persists")
    let income = Expense(amount: 100000, category: "용돈", memo: "복원 검증용 수입", date: .now, isAiClassified: false, kind: .income)
    context.insert(income); try context.save()
    let all = try context.fetch(FetchDescriptor<Expense>())
    let backup = try BackupCodec.decode(BackupCodec.encode(BackupService.snapshot(all, context: context)))
    context.delete(income); try context.save()
    let count = try BackupService.restore(backup, context: context)
    check(count == 1, "restore adds missing record")
    let again = try BackupService.restore(backup, context: context)
    check(again == 0, "second restore is idempotent")
    let restored = try context.fetch(FetchDescriptor<Expense>())
    check(restored.count == 2, "restore keeps existing record")
    check(restored.filter { $0.kind == .income }.first?.amount == 100000, "income survives restore")
    // Personal-RAG metadata survives a JSON round trip; old backups fall back to !isAiClassified.
    let aiFixed = Expense(amount: 4500, category: "선물·경조사", memo: "스타벅스", date: .now, isAiClassified: true)
    aiFixed.rawInput = "스벅 아아 4500"; aiFixed.isCategoryUserConfirmed = true
    let aiPlain = Expense(amount: 3000, category: "식비", memo: "김밥", date: .now, isAiClassified: true)
    aiPlain.rawInput = "김밥 3000"
    context.insert(aiFixed); context.insert(aiPlain); try context.save()
    let meta = try BackupCodec.decode(BackupCodec.encode(BackupService.snapshot([aiFixed, aiPlain], context: context)))
    let metaIDs = Set(meta.records.map(\.id))
    context.delete(aiFixed); context.delete(aiPlain); try context.save()
    check(try BackupService.restore(meta, context: context) == 2, "restore adds metadata rows")
    let back = try context.fetch(FetchDescriptor<Expense>()).filter { $0.recordID.map(metaIDs.contains) ?? false }
    let fixedBack = back.first { $0.memo == "스타벅스" }, plainBack = back.first { $0.memo == "김밥" }
    check(fixedBack?.rawInput == "스벅 아아 4500" && fixedBack?.isCategoryUserConfirmed == true
          && plainBack?.rawInput == "김밥 3000" && plainBack?.isCategoryUserConfirmed == false, "rawInput and confirmation survive restore")
    let legacyJSON = #"{"version":1,"exportedAt":"2026-01-01T00:00:00Z","records":[{"id":"\#(UUID().uuidString)","amount":1000,"category":"기타","memo":"old","date":"2026-01-01T00:00:00Z","createdAt":"2026-01-01T00:00:00Z","isAiClassified":false,"kind":"expense"}]}"#
    if let legacy = try? BackupCodec.decode(Data(legacyJSON.utf8)) {
        check(legacy.records[0].rawInput == nil && legacy.records[0].isCategoryUserConfirmed == nil, "old backup without new keys decodes")
        _ = try BackupService.restore(legacy, context: context)
        check(try context.fetch(FetchDescriptor<Expense>()).first { $0.memo == "old" }?.isCategoryUserConfirmed == true, "missing flag falls back to !isAiClassified")
    } else { check(false, "old backup without new keys decodes") }
    // Leave the store as later checks expect (the two original rows only).
    for e in try context.fetch(FetchDescriptor<Expense>()) where e.memo == "old" || (e.recordID.map(metaIDs.contains) ?? false) { context.delete(e) }
    try context.save()
    let csvOut = String(decoding: BackupService.csvData(from: try context.fetch(FetchDescriptor<Expense>())), as: UTF8.self)
    check(csvOut.hasPrefix("\u{FEFF}date,kind,category,amount,memo,raw_input") && csvOut.components(separatedBy: "\r\n").count == 3, "csvData exports BOM, header and every row")
    old.memo = "복원 후 기기에서 수정"; try context.save()
    _ = try BackupService.restore(backup, context: context)
    check(old.memo == "복원 후 기기에서 수정", "restore does not overwrite local edits")
    let bad = BackupRecord(id: UUID(), amount: -1, category: "기타", memo: "invalid", date: .now, createdAt: .now, isAiClassified: false, kind: .expense)
    do {
        _ = try BackupService.restore(LedgerBackup(version: 1, exportedAt: .now, records: [bad]), context: context)
        preconditionFailure("invalid backup should fail")
    } catch { checks += 1 }
    check(try context.fetchCount(FetchDescriptor<Expense>()) == 2, "invalid restore leaves store untouched")
    let reopened = ModelContext(container)
    let persisted = try reopened.fetch(FetchDescriptor<Expense>())
    check(persisted.count == 2 && persisted.contains { $0.memo == "복원 후 기기에서 수정" }, "changes persist into a fresh context")
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
    let start = DraftValidation.date(from: "2026-11-01", timeZone: calendar.timeZone)!
    let next = DraftValidation.date(from: "2026-12-01", timeZone: calendar.timeZone)!
    let rows = [
        Expense(amount: 100, category: "기타", memo: "month start", date: start, isAiClassified: false),
        Expense(amount: 200, category: "기타", memo: "same day", date: start.addingTimeInterval(60), isAiClassified: false),
        Expense(amount: 999, category: "용돈", memo: "exclude income", date: start, isAiClassified: false, kind: .income),
        Expense(amount: 888, category: "기타", memo: "exclude previous", date: start.addingTimeInterval(-1), isAiClassified: false),
        Expense(amount: 777, category: "기타", memo: "exclude next", date: next, isAiClassified: false)
    ]
    let totals = ExpenseCalendar.expenseTotals(rows, month: start, calendar: calendar)
    check(totals == [start: 300], "day totals exclude income and records outside month")
    let watchID = UUID()
    let watchDraft = WatchLedgerDraft(id: watchID, amount: 4500, memo: "워치 커피", category: "카페", kind: .expense, date: start, createdAt: start)
    let saved = try WatchLedgerService.save(watchDraft, context: ModelContext(container))
    check(saved == watchDraft, "Watch save preserves confirmed draft")
    var changedRetry = watchDraft
    changedRetry.amount = 9000
    let repeated = try WatchLedgerService.save(changedRetry, context: ModelContext(container))
    check(repeated.amount == 4500, "lost acknowledgement retry returns original saved record")
    check(try context.fetchCount(FetchDescriptor<Expense>()) == 3, "Watch retry never adds a duplicate")
    var badWatch = watchDraft
    badWatch.amount = -1
    do { _ = try WatchLedgerService.save(badWatch, context: context); preconditionFailure("invalid Watch save accepted") } catch { checks += 1 }
    print("Passed \(checks) real SwiftData migration and restore checks")
}
try MainActor.assumeIsolated { try verifyStore() }
