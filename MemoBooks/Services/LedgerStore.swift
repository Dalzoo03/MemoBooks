import Foundation
import SwiftData

@MainActor enum LedgerStore {
    private static var container: ModelContainer?
    static func open() throws -> ModelContainer {
        if let container { return container }
        let opened = try ModelContainer(for: Expense.self, configurations: ModelConfiguration(cloudKitDatabase: .none))
        try migrateCategoryNames(opened.mainContext)
        container = opened
        return opened
    }

    // Renames pre-expansion categories (카페 → 카페·간식 etc.). Idempotent; runs once per launch.
    static func migrateCategoryNames(_ context: ModelContext) throws {
        let legacy = Array(ExpenseCategory.legacyNames.keys)
        let rows = try context.fetch(FetchDescriptor<Expense>(predicate: #Predicate { legacy.contains($0.category) }))
        guard !rows.isEmpty else { return }
        for row in rows { row.category = ExpenseCategory.normalized(row.category) }
        try context.save()
    }
}
