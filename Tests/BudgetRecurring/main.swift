import Foundation

var checks = 0
func check(_ c: @autoclosure () -> Bool, _ label: String) { precondition(c(), label); checks += 1 }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Seoul")!
func d(_ y: Int, _ m: Int, _ day: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: day, hour: 12))! }
let defaults = UserDefaults(suiteName: "BudgetRecurringChecks.\(UUID().uuidString)")!

// Budget levels at the boundaries
func level(_ spent: Int, _ budget: Int) -> BudgetLevel { BudgetStatus(category: .food, budget: budget, spent: spent).level }
check(level(79, 100) == .normal && level(80, 100) == .warning && level(99, 100) == .warning, "79 normal, 80-99 warning")
check(level(100, 100) == .exceeded && level(150, 100) == .exceeded, "100%+ exceeded")
check(level(50, 0) == .normal && level(-10, 100) == .normal && BudgetStatus(category: .food, budget: 0, spent: 50).ratio == 0, "0 budget / negative spent are safe")
let budgets = BudgetStore(defaults: defaults)
budgets.set(300_000, for: .food); budgets.set(50_000, for: .cafe); budgets.set(-5, for: .travel)
check(budgets.budgets == [.food: 300_000, .cafe: 50_000], "store keeps positive budgets only")
budgets.set(0, for: .cafe)
check(budgets.budgets == [.food: 300_000], "0 removes a budget")
budgets.set(50_000, for: .cafe)
let statuses = BudgetStore.statuses(budgets: budgets.budgets, spent: ["식비": 120_000, "카페·간식": 55_000])
check(statuses.map(\.category) == [.cafe, .food] && statuses[0].level == .exceeded && statuses[1].level == .normal, "statuses sorted by usage")

// Recurring: month-end clamping
let rent = RecurringExpense(memo: "월세", amount: 500_000, category: .housing, dayOfMonth: 31)
check(cal.dateComponents([.month, .day], from: rent.date(in: d(2026, 2, 10), calendar: cal)) == DateComponents(month: 2, day: 28), "31 -> 2026-02-28")
check(cal.component(.day, from: rent.date(in: d(2028, 2, 1), calendar: cal)) == 29, "31 -> leap Feb 29")
check(cal.component(.day, from: rent.date(in: d(2026, 4, 1), calendar: cal)) == 30, "31 -> Apr 30")
check(cal.component(.day, from: RecurringExpense(memo: "x", amount: 1, category: .other, dayOfMonth: 15).date(in: d(2026, 4, 1), calendar: cal)) == 15, "mid-month day unchanged")

// Recurring: no double apply
let store = RecurringStore(defaults: defaults)
check(store.add(rent) && store.add(RecurringExpense(memo: "넷플릭스", amount: 17_000, category: .subscription, dayOfMonth: 5)), "valid items added")
check(!store.add(RecurringExpense(memo: " ", amount: 1, category: .other, dayOfMonth: 1))
      && !store.add(RecurringExpense(memo: "x", amount: 0, category: .other, dayOfMonth: 1))
      && !store.add(RecurringExpense(memo: "x", amount: 1, category: .other, dayOfMonth: 32)), "invalid items rejected")
let feb = d(2026, 2, 10), key = RecurringStore.monthKey(feb, calendar: cal)
check(key == "2026-02" && store.pendingForMonth(feb, calendar: cal).count == 2, "both pending this month")
store.markApplied(ids: [rent.id], monthKey: key)
check(store.pendingForMonth(feb, calendar: cal).map(\.memo) == ["넷플릭스"], "applied item not pending again this month")
check(store.pendingForMonth(d(2026, 3, 1), calendar: cal).count == 2, "both pending next month")
store.remove(id: rent.id)
check(store.items.map(\.memo) == ["넷플릭스"], "remove")
// Month boundary: half-open [start, next) — next month's midnight is excluded.
let decStart = cal.date(from: DateComponents(year: 2026, month: 12, day: 1))!
let janStart = cal.date(from: DateComponents(year: 2027, month: 1, day: 1))!
let spentRows: [(date: Date, amount: Int, category: String, isExpense: Bool)] = [
    (decStart, 100, "식비", true), (janStart.addingTimeInterval(-1), 10, "식비", true),
    (janStart, 999, "식비", true), (decStart.addingTimeInterval(-1), 888, "식비", true), (d(2026, 12, 5), 777, "식비", false)]
check(BudgetStore.monthSpent(spentRows, month: d(2026, 12, 15), calendar: cal) == ["식비": 110], "next month midnight and prior month excluded, income excluded")

// Duplicate guard: rows already saved (crash before markApplied) are skipped.
let netflix = RecurringExpense(memo: "넷플릭스", amount: 17_000, category: .subscription, dayOfMonth: 5)
let gym = RecurringExpense(memo: "헬스", amount: 60_000, category: .exercise, dayOfMonth: 31)
let saved: [(date: Date, amount: Int, memo: String, category: String)] = [(netflix.date(in: feb, calendar: cal), 17_000, "넷플릭스", "구독")]
check(RecurringStore.notYetRecorded([netflix, gym], existing: saved, month: feb, calendar: cal).map(\.memo) == ["헬스"], "already recorded item skipped")
check(RecurringStore.notYetRecorded([netflix], existing: [(netflix.date(in: feb, calendar: cal), 18_000, "넷플릭스", "구독")], month: feb, calendar: cal).count == 1, "different amount is not a duplicate")
print("Passed \(checks) budget and recurring checks")
