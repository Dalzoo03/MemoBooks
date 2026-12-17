import AppIntents
import Foundation
import SwiftData

extension Expense: CardLedgerRecord {}

struct RecordCardNotificationIntent: AppIntent {
    static let title: LocalizedStringResource = "카드 결제 알림 기록"
    static let description = IntentDescription("카드 승인 문자나 알림 본문을 읽어 OwlLog에 지출로 기록해요.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "알림 본문") var notificationText: String
    @Parameter(title: "발신 앱 이름") var senderApp: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let parsed = CardNotificationParser.parse(text: notificationText, senderApp: senderApp) else {
            return .result(dialog: "결제 금액을 찾지 못해 기록하지 않았어요.")
        }
        if !parsed.hasExplicitDate, RecentUndatedNotifications.contains(text: notificationText, senderApp: senderApp) {
            return .result(dialog: "이미 기록한 결제예요.")
        }
        let context = try LedgerStore.open().mainContext
        if parsed.isCancellation {
            if ProcessedCancellations.contains(parsed.dedupeID) {
                return .result(dialog: "이미 반영한 결제 취소예요.")
            }
            let expenses = try context.fetch(FetchDescriptor<Expense>())
            guard let target = CardNotificationParser.findCancellationTarget(in: expenses, parsed: parsed) else {
                return .result(dialog: "취소할 \(parsed.merchant) \(currencyText(parsed.amount)) 기록을 찾지 못했어요.")
            }
            context.delete(target)
            try context.save()
            ProcessedCancellations.record(parsed.dedupeID)
            if !parsed.hasExplicitDate { RecentUndatedNotifications.record(text: notificationText, senderApp: senderApp) }
            return .result(dialog: "\(target.memo) \(currencyText(parsed.amount)) 결제 취소를 반영해 기록을 지웠어요.")
        }
        let id: UUID? = parsed.dedupeID
        var duplicate = FetchDescriptor<Expense>(predicate: #Predicate { $0.recordID == id })
        duplicate.fetchLimit = 1
        if try context.fetchCount(duplicate) > 0 {
            return .result(dialog: "이미 기록한 결제예요.")
        }
        let brand = BrandCatalog.match(in: parsed.merchant) ?? BrandCatalog.match(in: notificationText)
        let expense = Expense(amount: parsed.amount, category: (brand?.defaultCategory ?? .other).rawValue,
                              memo: parsed.merchant, date: parsed.date, isAiClassified: false, recordID: parsed.dedupeID)
        expense.rawInput = notificationText
        expense.isCategoryUserConfirmed = false
        context.insert(expense)
        try context.save()
        if !parsed.hasExplicitDate { RecentUndatedNotifications.record(text: notificationText, senderApp: senderApp) }
        return .result(dialog: "\(parsed.merchant) \(currencyText(parsed.amount))을 기록했어요.")
    }
}

struct QuickRecordIntent: AppIntent {
    static let title: LocalizedStringResource = "한 줄 빠른 기록"
    static let description = IntentDescription("\"김밥 4천원\"처럼 한 줄로 지출을 바로 기록해요.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "내용", requestValueDialog: IntentDialog("무엇을 기록할까요? 예: 김밥 4천원"))
    var input: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let record = QuickRecordParser.parse(input) else {
            return .result(dialog: "금액을 찾지 못했어요. \"김밥 4천원\"처럼 말해 주세요.")
        }
        let context = try LedgerStore.open().mainContext
        let expense = Expense(amount: record.amount, category: record.category.rawValue, memo: record.title,
                              date: .now, isAiClassified: false)
        expense.rawInput = input
        expense.isCategoryUserConfirmed = record.brand != nil
        context.insert(expense)
        try context.save()
        return .result(dialog: "\(record.title) \(currencyText(record.amount))을 기록했어요")
    }
}

struct OwlLogShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: QuickRecordIntent(),
                    phrases: ["\(.applicationName)에 빠르게 기록", "\(.applicationName) 한 줄 기록"],
                    shortTitle: "한 줄 빠른 기록", systemImageName: "square.and.pencil")
        AppShortcut(intent: RecordCardNotificationIntent(),
                    phrases: ["\(.applicationName)에 카드 결제 기록"],
                    shortTitle: "카드 결제 알림 기록", systemImageName: "creditcard.fill")
    }
}
