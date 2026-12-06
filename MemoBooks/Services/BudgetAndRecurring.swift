import Foundation

// Category budgets and monthly fixed costs. Pure logic + small UserDefaults JSON stores
// (settings-like data, not ledger rows, so they stay out of SwiftData and backups).

extension ExpenseCategory: Codable {}

enum BudgetLevel: Equatable, Sendable { case normal, warning, exceeded }

struct BudgetStatus: Equatable, Sendable {
    let category: ExpenseCategory
    let budget: Int
    let spent: Int
    var ratio: Double { budget > 0 ? Double(max(spent, 0)) / Double(budget) : 0 }
    var level: BudgetLevel { ratio >= 1 ? .exceeded : ratio >= 0.8 ? .warning : .normal }
}

struct BudgetStore {
    static let key = "categoryBudgets.v1"
    let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var budgets: [ExpenseCategory: Int] {
        guard let data = defaults.data(forKey: Self.key),
              let raw = try? JSONDecoder().decode([String: Int].self, from: data) else { return [:] }
        return raw.reduce(into: [:]) { if let c = ExpenseCategory(rawValue: $1.key), $1.value > 0 { $0[c] = $1.value } }
    }
    /// Non-positive amounts remove the budget.
    func set(_ amount: Int, for category: ExpenseCategory) {
        var raw = Dictionary(uniqueKeysWithValues: budgets.map { ($0.key.rawValue, $0.value) })
        raw[category.rawValue] = amount > 0 ? amount : nil
        defaults.set(try? JSONEncoder().encode(raw), forKey: Self.key)
    }
    func remove(_ category: ExpenseCategory) { set(0, for: category) }

    /// This month's expense totals by category, using the half-open range [monthStart, nextMonthStart).
    static func monthSpent(_ rows: [(date: Date, amount: Int, category: String, isExpense: Bool)],
                           month: Date, calendar: Calendar = .current) -> [String: Int] {
        let start = calendar.dateInterval(of: .month, for: month)!.start
        let next = calendar.date(byAdding: .month, value: 1, to: start)!
        return rows.reduce(into: [:]) { totals, r in
            if r.isExpense, r.date >= start, r.date < next { totals[r.category, default: 0] += r.amount }
        }
    }

    /// Status per budgeted category, most used first. `spent` = this month's expense totals by category name.
    static func statuses(budgets: [ExpenseCategory: Int], spent: [String: Int]) -> [BudgetStatus] {
        budgets.filter { $0.value > 0 }
            .map { BudgetStatus(category: $0.key, budget: $0.value, spent: spent[$0.key.rawValue] ?? 0) }
            .sorted { $0.ratio != $1.ratio ? $0.ratio > $1.ratio : $0.category.rawValue < $1.category.rawValue }
    }
}

struct RecurringExpense: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var memo: String
    var amount: Int
    var category: ExpenseCategory
    var dayOfMonth: Int            // 1...31; clamped to the month's last day
    var lastAppliedMonth: String?  // "yyyy-MM"

    /// The charge date in `month`'s month, clamping e.g. day 31 to Feb 28/29 or Apr 30.
    func date(in month: Date, calendar: Calendar = .current) -> Date {
        let start = calendar.dateInterval(of: .month, for: month)!.start
        let days = calendar.range(of: .day, in: .month, for: start)!.count
        return calendar.date(byAdding: .day, value: min(max(dayOfMonth, 1), days) - 1, to: start)!
    }
}

struct RecurringStore {
    static let key = "recurringExpenses.v1"
    let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    static func monthKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year!, c.month!)
    }

    var items: [RecurringExpense] {
        guard let data = defaults.data(forKey: Self.key) else { return [] }
        return (try? JSONDecoder().decode([RecurringExpense].self, from: data)) ?? []
    }
    private func save(_ items: [RecurringExpense]) { defaults.set(try? JSONEncoder().encode(items), forKey: Self.key) }

    /// Rejects empty memo, non-positive amount and days outside 1...31.
    @discardableResult
    func add(_ item: RecurringExpense) -> Bool {
        guard !item.memo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, item.amount > 0,
              (1...31).contains(item.dayOfMonth) else { return false }
        save(items + [item]); return true
    }
    func remove(id: UUID) { save(items.filter { $0.id != id }) }

    func pendingForMonth(_ date: Date, calendar: Calendar = .current) -> [RecurringExpense] {
        let key = Self.monthKey(date, calendar: calendar)
        return items.filter { $0.lastAppliedMonth != key }
    }
    /// Drops items already recorded this month with the same day, amount, memo and category, so a crash
    /// between saving the rows and `markApplied` can't create duplicates on the next tap.
    static func notYetRecorded(_ items: [RecurringExpense], existing: [(date: Date, amount: Int, memo: String, category: String)],
                               month: Date, calendar: Calendar = .current) -> [RecurringExpense] {
        items.filter { item in
            let day = item.date(in: month, calendar: calendar)
            return !existing.contains {
                calendar.isDate($0.date, inSameDayAs: day) && $0.amount == item.amount
                    && $0.memo == item.memo && $0.category == item.category.rawValue
            }
        }
    }

    func markApplied(ids: Set<UUID>, monthKey: String) {
        save(items.map { var i = $0; if ids.contains(i.id) { i.lastAppliedMonth = monthKey }; return i })
    }
}
