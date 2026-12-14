import SwiftUI
import SwiftData

private func won(_ amount: Int) -> String {
    amount.formatted(.currency(code: "KRW").precision(.fractionLength(0)))
}

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @State private var search = ""
    @State private var category = "전체"
    @State private var kindFilter = "전체"
    @State private var editing: Expense?
    @State private var deleting: Expense?
    @State private var error: String?

    private var filtered: [Expense] {
        expenses.filter {
            (kindFilter == "전체" || $0.kind.rawValue == kindFilter) &&
            (category == "전체" || $0.category == category) &&
            (search.isEmpty || $0.memo.localizedCaseInsensitiveContains(search) || $0.category.contains(search))
        }
    }

    private func dayGroups(_ records: [Expense]) -> [(day: Date, items: [Expense])] {
        let cal = Calendar.current
        var order: [Date] = [], map: [Date: [Expense]] = [:]
        for r in records {  // records are already date-descending
            let d = cal.startOfDay(for: r.date)
            if map[d] == nil { order.append(d) }
            map[d, default: []].append(r)
        }
        return order.map { ($0, map[$0]!) }
    }

    var body: some View {
        let records = filtered
        return NavigationStack {
            List {
                BudgetAlertCard(expenses: expenses)
                    .padding(16).background(AppStyle.surface, in: RoundedRectangle(cornerRadius: 20))
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                Section {
                    LedgerCard {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 10) {
                                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                                TextField("메모 또는 분류 검색", text: $search).accessibilityLabel("거래 내역 검색")
                            }.padding(12).background(AppStyle.canvas, in: Capsule())
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    CategoryFilterPill(title: "전체", systemImage: "line.3.horizontal.decrease",
                                                       isSelected: kindFilter == "전체") { kindFilter = "전체" }
                                    ForEach(TransactionKind.allCases) { kind in
                                        CategoryFilterPill(title: kind.title,
                                                           systemImage: kind == .income ? "arrow.down.circle" : "arrow.up.circle",
                                                           isSelected: kindFilter == kind.rawValue,
                                                           tint: kind == .income ? AppStyle.accent : AppStyle.apricot) {
                                            kindFilter = kind.rawValue
                                        }
                                    }
                                }
                            }.accessibilityElement(children: .contain).accessibilityLabel("유형")
                            Picker("카테고리", selection: $category) {
                                Text("전체").tag("전체")
                                ForEach(ExpenseCategory.allCases) { Text($0.rawValue).tag($0.rawValue) }
                            }
                            Divider()
                            LabeledContent("검색 결과 지출", value: won(records.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amount }))
                            LabeledContent("검색 결과 수입", value: won(records.filter { $0.kind == .income }.reduce(0) { $0 + $1.amount }))
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
                if records.isEmpty {
                    ContentUnavailableView("내역이 없어요", systemImage: "text.book.closed",
                        description: Text("기록을 추가하거나 검색 조건을 바꿔 보세요"))
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
                ForEach(dayGroups(records), id: \.day) { group in
                    Section {
                        ForEach(group.items) { expense in
                            Button { editing = expense } label: { ExpenseRow(expense: expense) }
                                .buttonStyle(.plain)
                                .swipeActions {
                                    Button("삭제", role: .destructive) { deleting = expense }
                                    Button("수정") { editing = expense }.tint(AppStyle.accent)
                                }
                                .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                                .listRowBackground(Color.clear).listRowSeparator(.hidden)
                        }
                    } header: {
                        Text(group.day, format: .dateTime.month().day().weekday(.abbreviated))
                            .font(.caption.weight(.bold)).foregroundStyle(AppStyle.accent)
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .background(AppStyle.mintSurface, in: Capsule())
                            .textCase(nil).accessibilityAddTraits(.isHeader)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden).background(AppStyle.canvas)
            .contentMargins(.top, 8, for: .scrollContent)
            .contentMargins(.bottom, 24, for: .scrollContent)  // last row clears the floating tab bar at large type
            .font(.subheadline)
            .navigationTitle("내역").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $editing) { ExpenseEditor(expense: $0) }
            .confirmationDialog("이 지출을 삭제할까요?", isPresented: Binding(
                get: { deleting != nil }, set: { if !$0 { deleting = nil } }
            ), titleVisibility: .visible) {
                Button("삭제", role: .destructive) {
                    guard let expense = deleting else { return }
                    context.delete(expense)
                    do { try context.save() } catch {
                        context.rollback()
                        self.error = "삭제하지 못했어요. 다시 시도해 주세요."
                    }
                    deleting = nil
                }
            }
            .alert("저장 오류", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("확인") { error = nil }
            } message: { Text(error ?? "") }
        }
    }
}

private struct ExpenseRow: View {
    let expense: Expense
    var body: some View { LedgerRow(expense: expense) }
}

struct ExpenseEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let expense: Expense
    @State private var amount: String
    @State private var memo: String
    @State private var kind: TransactionKind
    @State private var category: String
    @State private var date: Date
    @State private var error: String?
    @State private var confirmDelete = false

    init(expense: Expense) {
        self.expense = expense
        _amount = State(initialValue: String(expense.amount))
        _memo = State(initialValue: expense.memo)
        _category = State(initialValue: expense.category)
        _kind = State(initialValue: expense.kind)
        _date = State(initialValue: expense.date)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LedgerCard {
                    VStack(alignment: .leading, spacing: 18) {
                        KindToggle(kind: $kind)
                            .onChange(of: kind) { _, value in
                                if ExpenseCategory(rawValue: category)?.kind != value { category = ExpenseCategory.fallback(for: value).rawValue }
                            }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("금액").font(.caption).foregroundStyle(.secondary)
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                TextField("0", text: $amount).keyboardType(.numberPad)
                                    .font(.owlAmount(.largeTitle)).monospacedDigit()
                                    .foregroundStyle(kind == .income ? AppStyle.income : AppStyle.apricot)
                                    .accessibilityLabel("금액 원")
                                Text("원").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
                            }.modifier(InputDock())
                            if DraftValidation.amount(from: amount) == nil {
                                Text("0원 초과, 1조 원 이하로 입력해 주세요").font(.caption).foregroundStyle(AppStyle.apricot)
                            }
                        }
                        HStack(spacing: 12) {
                            CategoryBadge(category: category)
                            Picker("카테고리", selection: $category) {
                                ForEach(ExpenseCategory.categories(for: kind)) { Label($0.rawValue, systemImage: $0.icon).tag($0.rawValue) }
                            }.tint(AppStyle.accent)
                            Spacer(minLength: 0)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("메모").font(.caption).foregroundStyle(.secondary)
                            TextField("메모", text: $memo, axis: .vertical).lineLimit(1...3)
                                .accessibilityLabel("거래 메모").modifier(InputDock())
                        }
                        DatePicker("날짜", selection: $date, in: Date(timeIntervalSince1970: 0)...Date(timeIntervalSince1970: 32_503_680_000), displayedComponents: .date)
                            .tint(AppStyle.accent)
                        if let error {
                            Label(error, systemImage: "exclamationmark.triangle.fill").font(.subheadline).foregroundStyle(AppStyle.apricot)
                        }
                        Button("변경 저장") { save() }
                            .buttonStyle(OwlPrimaryButtonStyle())
                            .disabled(DraftValidation.amount(from: amount) == nil || memo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || memo.count > 500)
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label("이 기록 삭제", systemImage: "trash").font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(AppStyle.apricot)
                                .background(AppStyle.apricotSurface, in: Capsule())
                        }.buttonStyle(.plain)
                            .confirmationDialog("이 기록을 삭제할까요?", isPresented: $confirmDelete, titleVisibility: .visible) {
                                Button("삭제", role: .destructive) { deleteRecord() }
                            } message: { Text("삭제한 기록은 되돌릴 수 없어요.") }
                    }
                }.padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppStyle.canvas.ignoresSafeArea())
            .keyboardDismissToolbar()
            .navigationTitle("기록 수정").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
            }
        }
    }

    private func deleteRecord() {
        context.delete(expense)
        do { try context.save(); dismiss() } catch {
            context.rollback()
            self.error = "삭제하지 못했어요. 다시 시도해 주세요."
        }
    }

    private func save() {
        guard let value = DraftValidation.amount(from: amount) else { return }
        let old = (expense.amount, expense.memo, expense.category, expense.date, expense.kind)
        expense.kind = kind
        expense.amount = value
        expense.memo = memo.trimmingCharacters(in: .whitespacesAndNewlines)
        expense.category = category
        expense.date = date
        let wasConfirmed = expense.isCategoryUserConfirmed
        if category != old.2 { expense.isCategoryUserConfirmed = true }
        do { try context.save(); dismiss() } catch {
            expense.isCategoryUserConfirmed = wasConfirmed
            expense.amount = old.0; expense.memo = old.1
            expense.category = old.2; expense.date = old.3; expense.kind = old.4
            self.error = "저장하지 못했어요. 다시 시도해 주세요."
        }
    }
}

struct CalendarView: View {
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    @State private var showWelcome = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @State private var month = Calendar.current.dateInterval(of: .month, for: .now)!.start
    @State private var selected = Calendar.current.startOfDay(for: .now)
    @State private var editing: Expense?
    @State private var showEntry = false
    @State private var deleting: Expense?
    @State private var deleteError: String?
    @Environment(\.modelContext) private var context
    private let calendar = Calendar.current

    private var monthly: [Expense] {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return [] }
        return expenses.filter { $0.date >= interval.start && $0.date < interval.end }
    }
    private var total: Int { monthly.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amount } }
    private var income: Int { monthly.filter { $0.kind == .income }.reduce(0) { $0 + $1.amount } }
    private var daily: [Date: Int] {
        ExpenseCalendar.expenseTotals(expenses, month: month, calendar: calendar)
    }
    private var selectedExpenses: [Expense] {
        monthly.filter { calendar.isDate($0.date, inSameDayAs: selected) }
    }
    var body: some View {
        let dayTotals = daily
        return NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            HStack(spacing: 8) { OwlMark(); Text("OwlLog").font(.title2.bold()) }
                            Spacer()
                            Button("오늘") {
                                month = calendar.dateInterval(of: .month, for: .now)!.start
                                selected = calendar.startOfDay(for: .now)
                            }.font(.subheadline.weight(.semibold)).padding(.horizontal, 16).frame(minHeight: 44)
                                .background(AppStyle.mintSurface, in: Capsule())
                        }
                        OwlHeroCard(showsMark: false) {
                            let net = income - total
                            Text("이번 달 합계").font(.caption).opacity(0.85)
                            Text((net < 0 ? "-" : "") + won(abs(net))).font(.owlAmount(.title)).monospacedDigit()
                                .foregroundStyle(net >= 0 ? AppStyle.incomeOnDark : AppStyle.expenseOnDark)
                                .lineLimit(1).minimumScaleFactor(0.6)
                                .accessibilityLabel("이번 달 합계 \(net < 0 ? "마이너스 " : "")\(won(abs(net)))")
                            Divider().overlay(Color.white.opacity(0.3)).padding(.vertical, 6)
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 12) { monthlyTotals }
                                VStack(alignment: .leading, spacing: 8) { monthlyTotals }
                            }
                        }
                        VStack(spacing: 8) {
                            HStack {
                                Button { moveMonth(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                                    .accessibilityLabel("이전 달")
                                Spacer()
                                Text(month, format: .dateTime.year().month()).font(.headline).lineLimit(1).minimumScaleFactor(0.6)
                                Spacer()
                                Button { moveMonth(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                                    .accessibilityLabel("다음 달")
                            }.buttonStyle(.plain)
                            calendarGrid(dayTotals: dayTotals)
                        }.padding(12)
                            .background(AppStyle.surface, in: RoundedRectangle(cornerRadius: 24))
                            .overlay(RoundedRectangle(cornerRadius: 24).stroke(AppStyle.outline.opacity(0.45), lineWidth: 0.75))
                        HStack(alignment: .firstTextBaseline) {
                            Text(selected, format: .dateTime.month().day().weekday(.wide)).font(.title3.bold())
                                .accessibilityAddTraits(.isHeader)
                            Spacer(minLength: 8)
                            let dayIncome = selectedExpenses.filter { $0.kind == .income }.reduce(0) { $0 + $1.amount }
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("지출 \(won(dayTotals[calendar.startOfDay(for: selected), default: 0]))")
                                    .foregroundStyle(AppStyle.apricot)
                                if dayIncome > 0 { Text("수입 \(won(dayIncome))").foregroundStyle(AppStyle.income) }
                            }.font(.caption.weight(.semibold)).monospacedDigit()
                        }
                        VStack(spacing: 10) {
                            if selectedExpenses.isEmpty {
                                LedgerCard { Text("아직 기록이 없어요. + 버튼으로 첫 기록을 남겨 보세요").font(.subheadline).foregroundStyle(.secondary) }
                            }
                            ForEach(selectedExpenses) { expense in
                                Button { editing = expense } label: { ExpenseRow(expense: expense) }.buttonStyle(.plain)
                                    .contextMenu {
                                        Button { editing = expense } label: { Label("수정", systemImage: "pencil") }
                                        Button(role: .destructive) { deleting = expense } label: { Label("삭제", systemImage: "trash") }
                                    }
                            }
                        }
                    }.padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 96)  // clears the floating + button
                }.scrollDismissesKeyboard(.interactively)
            }
            .overlay(alignment: .bottomTrailing) {
                Button { showEntry = true } label: {
                    Image(systemName: "plus").font(.title2.weight(.bold)).foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(AppStyle.primaryFill, in: Circle())
                        .shadow(color: AppStyle.cardShadow, radius: 10, y: 5)
                }
                .accessibilityLabel("거래 추가")
                .padding(.trailing, 20).padding(.bottom, 16)
            }
            .sheet(isPresented: $showEntry) {
                EntryView(entryDate: selected, onClose: { showEntry = false })
                    .presentationDetents([.large])
            }
            .background(AppStyle.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $editing) { ExpenseEditor(expense: $0) }
            .sheet(isPresented: $showWelcome, onDismiss: { hasSeenWelcome = true }) { WelcomeView() }
            .confirmationDialog("이 기록을 삭제할까요?", isPresented: Binding(
                get: { deleting != nil }, set: { if !$0 { deleting = nil } }
            ), titleVisibility: .visible) {
                Button("삭제", role: .destructive) {
                    guard let expense = deleting else { return }
                    context.delete(expense)
                    do { try context.save() } catch {
                        context.rollback()
                        deleteError = "삭제하지 못했어요. 다시 시도해 주세요."
                    }
                    deleting = nil
                }
            }
            .alert("삭제 오류", isPresented: Binding(get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })) {
                Button("확인") { deleteError = nil }
            } message: { Text(deleteError ?? "") }
            .onAppear { if !hasSeenWelcome { showWelcome = true } }
        }
    }

    @ViewBuilder
    private var monthlyTotals: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("이번 달 지출").font(.caption).opacity(0.85)
            Text(won(total)).font(.owlAmount(.title3)).monospacedDigit().foregroundStyle(AppStyle.expenseOnDark)
                .lineLimit(1).minimumScaleFactor(0.75)
        }.frame(maxWidth: .infinity, alignment: .leading)
        VStack(alignment: .leading, spacing: 4) {
            Text("이번 달 수입").font(.caption).opacity(0.85)
            Text(won(income)).font(.owlAmount(.title3)).monospacedDigit().foregroundStyle(AppStyle.incomeOnDark)
                .lineLimit(1).minimumScaleFactor(0.75)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func calendarGrid(dayTotals: [Date: Int]) -> some View {
        let cells = ExpenseCalendar.days(in: month, calendar: calendar)
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 7), spacing: 5) {
            ForEach(0..<7, id: \.self) { offset in
                Text(symbols[(calendar.firstWeekday - 1 + offset) % 7]).font(.caption).foregroundStyle(.secondary)
            }
            ForEach(cells.indices, id: \.self) { index in
                if let day = cells[index] {
                    let isSelected = calendar.isDate(day, inSameDayAs: selected)
                    let value = dayTotals[calendar.startOfDay(for: day), default: 0]
                    let dayIncome = monthly.filter { $0.kind == .income && calendar.isDate($0.date, inSameDayAs: day) }.reduce(0) { $0 + $1.amount }
                    let hasIncome = dayIncome > 0
                    let weekday = calendar.component(.weekday, from: day)
                    Button { selected = day } label: {
                        VStack(spacing: 2) {
                            Text("\(calendar.component(.day, from: day))")
                                .font(.system(.subheadline, design: .rounded, weight: isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? AppStyle.deepNavy : weekday == 1 ? AppStyle.apricot : weekday == 7 ? AppStyle.accent : Color.primary)
                                .padding(6).frame(minWidth: 32)
                                .background {
                                    if isSelected {
                                        Circle().fill(AppStyle.mint).shadow(color: AppStyle.mint.opacity(0.5), radius: 6, y: 3)
                                    }
                                }
                            Group {
                                if value > 0 { Text("-" + value.formatted()).foregroundStyle(AppStyle.apricot) }
                                if hasIncome { Text("+" + dayIncome.formatted()).foregroundStyle(AppStyle.income) }
                                if value == 0 && !hasIncome { Text(" ").accessibilityHidden(true) }
                            }.font(.system(size: 9, weight: .semibold, design: .rounded)).monospacedDigit()
                                .lineLimit(1).minimumScaleFactor(0.55)
                        }.frame(maxWidth: .infinity, minHeight: 44)
                            .padding(.vertical, 2)
                            .background(isSelected ? AppStyle.mintSurface : .clear, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(calendar.isDateInToday(day) && !isSelected ? AppStyle.accent : .clear))
                    }.buttonStyle(.plain)
                        .accessibilityLabel("\(day.formatted(.dateTime.month().day())), 지출 \(won(value))\(hasIncome ? ", 수입 있음" : "")")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                } else { Color.clear.frame(height: 44).accessibilityHidden(true) }
            }
        }
    }

    private func moveMonth(_ offset: Int) {
        guard let next = calendar.date(byAdding: .month, value: offset, to: month) else { return }
        month = next
        selected = next
    }
}
