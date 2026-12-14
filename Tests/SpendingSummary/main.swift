import Foundation

var checks = 0
func check(_ c: @autoclosure () -> Bool, _ label: String) { precondition(c(), label); checks += 1 }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Seoul")!
func d(_ m: Int, _ day: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: m, day: day, hour: 12))! }
func e(_ a: Int, _ c: String, _ date: Date, expense: Bool = true, memo: String = "m") -> SpendingSummary.Entry {
    .init(amount: a, category: c, memo: memo, date: date, isExpense: expense)
}
let month = d(12, 15)

let empty = SpendingSummary(entries: [], month: month, calendar: cal)
check(empty.isEmpty && empty.total == 0 && empty.categories.isEmpty && empty.topItems.isEmpty, "empty data")
check(empty.changeRatio == nil && empty.change == 0 && !empty.fallbackComment.isEmpty, "empty: no division, fallback text")

let single = SpendingSummary(entries: [e(5000, "식비", d(12, 1)), e(3000, "식비", d(12, 2))], month: month, calendar: cal)
check(single.total == 8000 && single.count == 2 && single.categories == [.init(category: "식비", total: 8000, ratio: 1)], "single category")

let entries = [
    e(1000, "카페·간식", d(12, 1), memo: "커피"), e(6000, "식비", d(12, 2), memo: "점심"),
    e(3000, "교통", d(12, 3), memo: "택시"), e(10000, "식비", d(12, 31), memo: "회식"),
    e(500_000, "급여", d(12, 25), expense: false), e(20000, "쇼핑", d(11, 30)),
    e(99999, "쇼핑", d(1, 5)),   // outside both months
]
let s = SpendingSummary(entries: entries, month: month, calendar: cal)
check(s.total == 20000 && s.count == 4, "income and other months excluded")
check(s.categories.map(\.category) == ["식비", "교통", "카페·간식"] && s.categories[0].total == 16000, "categories descending")
check(abs(s.categories.reduce(0) { $0 + $1.ratio } - 1) < 1e-9 && s.categories[0].ratio == 0.8, "ratios sum to 1")
check(s.topItems.map(\.amount) == [10000, 6000, 3000] && s.topItems[0].memo == "회식", "top 3 by amount")
check(s.previousTotal == 20000 && s.change == 0 && s.changeRatio == 0, "month-over-month equal")
let noPrev = SpendingSummary(entries: entries.filter { cal.component(.month, from: $0.date) == 12 }, month: month, calendar: cal)
check(noPrev.previousTotal == 0 && noPrev.changeRatio == nil && noPrev.change == 20000, "previous 0 is safe")
let drop = SpendingSummary(entries: [e(5000, "식비", d(12, 1)), e(10000, "식비", d(11, 1))], month: month, calendar: cal)
check(drop.changeRatio == -0.5 && drop.fallbackComment.contains("50% 줄었어요"), "decrease ratio")
check(s.promptFacts.contains("20000원 (4건)") && !s.promptFacts.contains("회식"), "prompt facts carry numbers, not memos")
let tie = SpendingSummary(entries: [e(5000, "식비", d(12, 3), memo: "다"), e(5000, "식비", d(12, 3), memo: "가"),
                                   e(5000, "교통", d(12, 3), memo: "가"), e(5000, "식비", d(12, 3), memo: "나")], month: month, calendar: cal)
let tieRev = SpendingSummary(entries: [e(5000, "식비", d(12, 3), memo: "나"), e(5000, "교통", d(12, 3), memo: "가"),
                                      e(5000, "식비", d(12, 3), memo: "가"), e(5000, "식비", d(12, 3), memo: "다")], month: month, calendar: cal)
check(tie.topItems.map(\.memo) == ["가", "가", "나"] && tie.topItems[0].category == "교통" && tie.topItems == tieRev.topItems, "equal amount/date top 3 is input-order independent")
check(noPrev.previousMonthCount == 0 && noPrev.promptFacts.contains("지난달 지출 기록 없음") && !noPrev.promptFacts.contains("지난달 총 지출")
      && noPrev.fallbackComment.contains("지난달 지출 기록이 없어"), "no records last month is not reported as 0원 spent")
check(s.previousMonthCount == 1 && s.promptFacts.contains("지난달 총 지출: 20000원 (1건)"), "previous month count carried")

// Daily average / projection / weekday pattern (2026-12-01 is a Tuesday).
let now = d(12, 10)
check(SpendingSummary(entries: [], month: month, calendar: cal, now: now).dailyAverage == 0, "0 records: daily average 0")
let zero = SpendingSummary(entries: [], month: month, calendar: cal, now: now)
check(zero.projectedMonthEnd == 0 && zero.peakWeekday == nil && zero.weekdayTotals == [0, 0, 0, 0, 0, 0, 0], "0 records: no peak")
let cur = SpendingSummary(entries: [e(10000, "식비", d(12, 1)), e(10000, "식비", d(12, 5))], month: month, calendar: cal, now: now)
check(cur.dailyAverage == 2000 && cur.projectedMonthEnd == 62000, "current month divides by elapsed days, projects ×31")
let first = SpendingSummary(entries: [e(9000, "식비", d(12, 1))], month: month, calendar: cal, now: d(12, 1))
check(first.dailyAverage == 9000 && first.projectedMonthEnd == 279000, "day 1 divides by 1")
let past = SpendingSummary(entries: [e(30000, "식비", d(11, 3))], month: d(11, 15), calendar: cal, now: now)
check(past.dailyAverage == 1000 && past.projectedMonthEnd == 30000, "past month divides by its 30 days; projection = total")
check(cur.weekdayTotals == [0, 10000, 0, 0, 0, 10000, 0], "Tue 12/1 and Sat 12/5 land Monday-first")
let peak = SpendingSummary(entries: [e(1000, "식비", d(12, 1)), e(7000, "식비", d(12, 5)), e(2000, "식비", d(12, 6))], month: month, calendar: cal, now: now)
check(peak.peakWeekday == "토요일", "peak weekday")
let tiePeak = SpendingSummary(entries: [e(5000, "식비", d(12, 6)), e(5000, "식비", d(12, 7))], month: month, calendar: cal, now: now)
check(tiePeak.peakWeekday == "월요일", "weekday tie picks Monday-first")
check(peak.promptFacts(budgetNotes: ["식비 예산 92% 사용(임박)"]).contains("토요일") && peak.promptFacts(budgetNotes: ["식비 예산 92%"]).contains("예산: 식비"), "prompt carries weekday and budget")
check(s.largestItems.count == 4 && Array(s.largestItems.prefix(3)) == s.topItems, "largest up to 5")
print("Passed \(checks) spending summary checks")
