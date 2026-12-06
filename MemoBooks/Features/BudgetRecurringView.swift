import SwiftData
import SwiftUI

/// Settings sheet: per-category monthly budgets and monthly fixed costs.
struct BudgetRecurringView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    private let budgetStore = BudgetStore()
    private let recurringStore = RecurringStore()
    @State private var budgets: [ExpenseCategory: Int] = [:]
    @State private var recurring: [RecurringExpense] = []
    @State private var budgetCategory = ExpenseCategory.food
    @State private var budgetAmount = ""
    @State private var memo = ""
    @State private var amount = ""
    @State private var category = ExpenseCategory.housing
    @State private var day = 1
    @State private var message: String?

    private var pending: [RecurringExpense] { recurring.filter { $0.lastAppliedMonth != RecurringStore.monthKey(.now) } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(budgets.sorted { $0.key.rawValue < $1.key.rawValue }, id: \.key) { item in
                        LabeledContent(item.key.rawValue, value: currencyText(item.value))
                    }.onDelete { offsets in
                        let keys = budgets.sorted { $0.key.rawValue < $1.key.rawValue }.map(\.key)
                        for i in offsets { budgetStore.remove(keys[i]) }
                        reload()
                    }
                    Picker("카테고리", selection: $budgetCategory) {
                        ForEach(ExpenseCategory.categories(for: .expense)) { Text($0.rawValue).tag($0) }
                    }
                    TextField("월 예산 (원)", text: $budgetAmount).keyboardType(.numberPad)
                    Button("예산 저장") {
                        guard let value = DraftValidation.amount(from: budgetAmount) else { message = "금액을 숫자로 입력해 주세요."; return }
                        budgetStore.set(value, for: budgetCategory); budgetAmount = ""; reload()
                    }
                } header: { BrandSectionHeader(title: "카테고리별 월 예산", systemImage: "chart.pie.fill") } footer: { Text("80% 이상 쓰면 내역 화면에 알려 드려요. 밀어서 삭제할 수 있어요.") }

                Section {
                    ForEach(recurring) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.memo).font(.body.weight(.medium))
                            Text("매달 \(item.dayOfMonth)일 · \(item.category.rawValue) · \(currencyText(item.amount))")
                                .font(.caption).foregroundStyle(.secondary)
                            if item.lastAppliedMonth == RecurringStore.monthKey(.now) {
                                Text("이번 달 등록됨").font(.caption2).foregroundStyle(AppStyle.accent)
                            }
                        }.fixedSize(horizontal: false, vertical: true)
                    }.onDelete { offsets in
                        for i in offsets { recurringStore.remove(id: recurring[i].id) }
                        reload()
                    }
                    TextField("메모 (예: 월세)", text: $memo)
                    TextField("금액 (원)", text: $amount).keyboardType(.numberPad)
                    Picker("카테고리", selection: $category) {
                        ForEach(ExpenseCategory.categories(for: .expense)) { Text($0.rawValue).tag($0) }
                    }
                    Stepper("매달 \(day)일", value: $day, in: 1...31)
                    Button("고정비 추가") {
                        guard let value = DraftValidation.amount(from: amount),
                              recurringStore.add(RecurringExpense(memo: memo.trimmingCharacters(in: .whitespacesAndNewlines),
                                                                  amount: value, category: category, dayOfMonth: day)) else {
                            message = "메모와 금액을 확인해 주세요."; return
                        }
                        memo = ""; amount = ""; reload()
                    }
                    if !pending.isEmpty {
                        Button("이번 달 미등록 고정비 \(pending.count)건 등록") { applyPending() }.bold()
                    }
                } header: { BrandSectionHeader(title: "매달 고정비", systemImage: "calendar.badge.clock", tint: AppStyle.lavender) } footer: { Text("31일처럼 없는 날짜는 그 달 마지막 날로 등록해요. 같은 달에는 한 번만 등록돼요.") }
            }
            .scrollContentBackground(.hidden).background(AppStyle.canvas)
            .listRowBackground(AppStyle.surface)
            .navigationTitle("예산 · 고정비").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("닫기") { dismiss() } } }
            .alert("확인", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("확인") { message = nil }
            } message: { Text(message ?? "") }
            .onAppear(perform: reload)
        }
    }

    private func reload() { budgets = budgetStore.budgets; recurring = recurringStore.items }

    private func applyPending() {
        let now = Date.now, items = pending
        let start = Calendar.current.dateInterval(of: .month, for: now)!.start
        let next = Calendar.current.date(byAdding: .month, value: 1, to: start)!
        // Fail closed: if this month's rows can't be read, don't insert or mark anything.
        let existing: [Expense]
        do { existing = try context.fetch(FetchDescriptor<Expense>(predicate: #Predicate { $0.date >= start && $0.date < next })) }
        catch { message = "기존 기록을 확인하지 못해 등록하지 않았어요. 다시 시도해 주세요."; return }
        let toInsert = RecurringStore.notYetRecorded(items, existing: existing.map { ($0.date, $0.amount, $0.memo, $0.category) }, month: now)
        let rows = toInsert.map { item -> Expense in
            let row = Expense(amount: item.amount, category: item.category.rawValue, memo: item.memo,
                              date: item.date(in: now), isAiClassified: false)
            row.isCategoryUserConfirmed = true
            context.insert(row)
            return row
        }
        do {
            try context.save()
            recurringStore.markApplied(ids: Set(items.map(\.id)), monthKey: RecurringStore.monthKey(now))
            message = "고정비 \(rows.count)건을 등록했어요."
        } catch {
            for row in rows { context.delete(row) }
            message = "등록하지 못했어요. 다시 시도해 주세요."
        }
        reload()
    }
}

/// Compact warning shown in History when a category budget is at 80% or more this month.
struct BudgetAlertCard: View {
    let expenses: [Expense]
    var body: some View {
        let spent = BudgetStore.monthSpent(expenses.map { ($0.date, $0.amount, $0.category, $0.kind == .expense) }, month: .now)
        let alerts = BudgetStore.statuses(budgets: BudgetStore().budgets, spent: spent).filter { $0.level != .normal }
        if !alerts.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label("예산 알림", systemImage: "exclamationmark.triangle.fill").font(.headline).foregroundStyle(.orange)
                ForEach(alerts, id: \.category) { s in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(s.category.rawValue) \(Int((s.ratio * 100).rounded()))% \(s.level == .exceeded ? "초과" : "임박")")
                            .font(.subheadline.weight(.semibold))
                        Text("\(currencyText(s.spent)) / \(currencyText(s.budget))").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        // Actual spend ratio this month (capped at 100% for the bar; label shows the real %).
                        ProgressView(value: min(max(s.ratio, 0), 1))
                            .tint(s.level == .exceeded ? .red : AppStyle.apricot)
                            .accessibilityLabel("\(s.category.rawValue) 예산 사용률")
                            .accessibilityValue("\(Int((s.ratio * 100).rounded()))%")
                    }.fixedSize(horizontal: false, vertical: true)
                }
            }.padding(.vertical, 4)
        }
    }
}
