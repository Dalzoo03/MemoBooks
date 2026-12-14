import Foundation

/// Deterministic monthly spending aggregation. All numbers shown to the user (and given to the
/// on-device model) come from here; the model only phrases them.
struct SpendingSummary: Equatable, Sendable {
    struct Entry: Sendable {
        let amount: Int
        let category: String
        let memo: String
        let date: Date
        let isExpense: Bool
    }
    struct CategoryShare: Equatable, Sendable {
        let category: String
        let total: Int
        let ratio: Double   // 0...1 of this month's total
    }
    struct Item: Equatable, Sendable {
        let memo: String
        let category: String
        let amount: Int
    }

    let total: Int
    let count: Int
    let categories: [CategoryShare]   // total descending, then name
    let previousTotal: Int
    let previousMonthCount: Int       // 0 = no records last month (not "spent 0원")
    let topItems: [Item]              // up to 3, amount descending
    let largestItems: [Item]          // up to 5, same order as topItems
    /// Expense per elapsed day: current month ÷ max(1, today's day), past month ÷ its length; 0 when empty.
    let dailyAverage: Int
    /// Current month: dailyAverage × days in month; past month: equals total.
    let projectedMonthEnd: Int
    /// Spending per weekday, Monday first (index 0 = 월 … 6 = 일).
    let weekdayTotals: [Int]
    static let weekdayNames = ["월요일", "화요일", "수요일", "목요일", "금요일", "토요일", "일요일"]
    /// Weekday with the highest spending (earliest Mon→Sun on ties); nil when nothing was spent.
    var peakWeekday: String? {
        guard let peak = weekdayTotals.max(), peak > 0, let i = weekdayTotals.firstIndex(of: peak) else { return nil }
        return Self.weekdayNames[i]
    }

    var change: Int { total - previousTotal }
    /// nil when last month had no spending (no meaningful percentage).
    var changeRatio: Double? { previousMonthCount == 0 || previousTotal == 0 ? nil : Double(change) / Double(previousTotal) }
    var isEmpty: Bool { count == 0 }

    init(entries: [Entry], month: Date, calendar: Calendar = .current, now: Date = .now) {
        let start = calendar.dateInterval(of: .month, for: month)!.start
        let previousStart = calendar.date(byAdding: .month, value: -1, to: start)!
        let nextStart = calendar.date(byAdding: .month, value: 1, to: start)!
        let expenses = entries.filter(\.isExpense)
        let current = expenses.filter { $0.date >= start && $0.date < nextStart }
        total = current.reduce(0) { $0 + $1.amount }
        count = current.count
        let previous = expenses.filter { $0.date >= previousStart && $0.date < start }
        previousTotal = previous.reduce(0) { $0 + $1.amount }
        previousMonthCount = previous.count
        let sums = Dictionary(grouping: current, by: \.category).mapValues { $0.reduce(0) { $0 + $1.amount } }
        let total = total
        categories = sums.map { CategoryShare(category: $0.key, total: $0.value, ratio: total == 0 ? 0 : Double($0.value) / Double(total)) }
            .sorted { $0.total != $1.total ? $0.total > $1.total : $0.category < $1.category }
        let ranked = current.sorted { a, b in
            // amount desc, date desc, then memo/category asc so ties never reorder.
            if a.amount != b.amount { return a.amount > b.amount }
            if a.date != b.date { return a.date > b.date }
            return a.memo != b.memo ? a.memo < b.memo : a.category < b.category
        }
        topItems = ranked.prefix(3).map { Item(memo: $0.memo, category: $0.category, amount: $0.amount) }
        largestItems = ranked.prefix(5).map { Item(memo: $0.memo, category: $0.category, amount: $0.amount) }
        let daysInMonth = calendar.range(of: .day, in: .month, for: start)?.count ?? 30
        let isCurrent = now >= start && now < nextStart
        let elapsed = isCurrent ? max(1, calendar.component(.day, from: now)) : daysInMonth
        dailyAverage = total == 0 ? 0 : total / elapsed
        projectedMonthEnd = isCurrent ? dailyAverage * daysInMonth : total
        var weekdays = Array(repeating: 0, count: 7)
        for e in current {   // Calendar weekday: 1 = Sunday … 7 = Saturday → Monday-first index
            weekdays[(calendar.component(.weekday, from: e.date) + 5) % 7] += e.amount
        }
        weekdayTotals = weekdays
    }

    /// Compact numeric facts for the model prompt (well under the context limit).
    var promptFacts: String { promptFacts(budgetNotes: []) }

    /// `budgetNotes`: short lines such as "식비 예산 92% 사용(임박)" computed by the app.
    func promptFacts(budgetNotes: [String]) -> String {
        var lines = ["이번 달 총 지출: \(total)원 (\(count)건)",
                     previousMonthCount == 0 ? "지난달 지출 기록 없음 (전월 비교하지 말 것)" : "지난달 총 지출: \(previousTotal)원 (\(previousMonthCount)건)"]
        if let r = changeRatio { lines.append("전월 대비: \(change >= 0 ? "+" : "")\(change)원 (\(Int((r * 100).rounded()))%)") }
        lines.append("카테고리: " + categories.prefix(5).map { "\($0.category) \($0.total)원(\(Int(($0.ratio * 100).rounded()))%)" }.joined(separator: ", "))
        lines.append("큰 지출: " + topItems.map { "\($0.category) \($0.amount)원" }.joined(separator: ", "))
        lines.append("일평균 지출: \(dailyAverage)원, 월말 예상 지출: \(projectedMonthEnd)원")
        if let peakWeekday { lines.append("지출이 가장 많은 요일: \(peakWeekday)") }
        if !budgetNotes.isEmpty { lines.append("예산: " + budgetNotes.prefix(5).joined(separator: ", ")) }
        return lines.joined(separator: "\n")
    }

    /// Deterministic one-line comment used when the model is unavailable or fails.
    var fallbackComment: String {
        guard let top = categories.first else { return "이번 달 지출 기록이 아직 없어요." }
        let trend: String
        if let r = changeRatio { trend = change >= 0 ? "지난달보다 \(Int((r * 100).rounded()))% 늘었어요." : "지난달보다 \(Int((-r * 100).rounded()))% 줄었어요." }
        else { trend = "지난달 지출 기록이 없어 비교할 수 없어요." }
        return "\(top.category)에 가장 많이 썼어요(\(Int((top.ratio * 100).rounded()))%). " + trend
    }
}
