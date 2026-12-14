import FoundationModels
import SwiftData
import SwiftUI

@Generable
struct SpendingInsight {
    @Guide(description: "주어진 수치만 근거로 이번 달 소비 패턴의 핵심을 2~3문장으로 요약. 일평균·요일·카테고리 특징을 언급하고 숫자를 새로 만들지 않는다")
    var summary: String
    @Guide(description: "가장 주의할 소비 포인트 1~2문장. 예산 초과·임박이나 비중이 큰 카테고리를 구체적으로 짚는다")
    var caution: String
    @Guide(description: "이번 주에 바로 실천할 수 있는 구체적인 절약 팁", .count(2...3))
    var tips: [String]
}

/// On-device only: the model receives aggregated numbers (no memos) and only writes prose.
@MainActor
enum SpendingInsightService {
    static var isAvailable: Bool { if case .available = SystemLanguageModel.default.availability { true } else { false } }

    static func generate(for summary: SpendingSummary, budgetNotes: [String] = []) async -> SpendingInsight? {
        guard !summary.isEmpty, isAvailable else { return nil }
        let session = LanguageModelSession(instructions: """
            가계부 앱의 소비 분석 도우미다. 제공된 집계 수치만 근거로 친절하고 구체적인 한국어로 답한다.
            수치를 다시 계산하거나 없는 숫자를 만들지 않는다. 과장하거나 훈계하지 않는다.
            """)
        do {
            let response = try await session.respond(to: "이번 달 집계:\n" + summary.promptFacts(budgetNotes: budgetNotes),
                                                     generating: SpendingInsight.self)
            return response.content
        } catch { return nil }
    }
}

/// 요약 tab: monthly report + on-device AI spending analysis hub.
struct SpendingInsightView: View {
    @Query private var expenses: [Expense]
    @State private var insight: SpendingInsight?
    @State private var loading = false
    @State private var attempted = false
    @State private var request: Task<Void, Never>?
    @State private var budgets: [ExpenseCategory: Int] = [:]

    private var summary: SpendingSummary {
        SpendingSummary(entries: expenses.map {
            .init(amount: $0.amount, category: $0.category, memo: $0.memo, date: $0.date, isExpense: $0.kind == .expense)
        }, month: .now)
    }
    private func budgetStatuses(_ s: SpendingSummary) -> [BudgetStatus] {
        BudgetStore.statuses(budgets: budgets, spent: Dictionary(uniqueKeysWithValues: s.categories.map { ($0.category, $0.total) }))
    }

    var body: some View {
        let s = summary
        let statuses = budgetStatuses(s)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        OwlMark(); Text("소비 분석").font(.title2.bold())
                        Spacer()
                        Text(Date.now, format: .dateTime.month()).font(.caption.weight(.medium))
                            .padding(.horizontal, 12).padding(.vertical, 6).background(AppStyle.mintSurface, in: Capsule())
                    }
                    hero(s)
                    aiCard(s, statuses: statuses)
                    weekdayCard(s)
                    categoryCard(s, statuses: statuses)
                    if !s.largestItems.isEmpty { largestCard(s) }
                }.padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 24)
            }
            .background(AppStyle.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { budgets = BudgetStore().budgets }
            .onChange(of: s) { _, _ in request?.cancel(); request = nil; loading = false; insight = nil; attempted = false }
            .onDisappear { request?.cancel(); request = nil; loading = false }
        }
    }

    // MARK: Hero
    private func hero(_ s: SpendingSummary) -> some View {
        OwlHeroCard {
            Text("이번 달 총 지출").font(.subheadline).opacity(0.85)
            Text(currencyText(s.total)).font(.owlAmount(.largeTitle)).monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
            Text("\(s.count)건 · " + changeText(s)).font(.caption.weight(.semibold))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(.white.opacity(0.16), in: Capsule())
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { heroStats(s) }
                VStack(alignment: .leading, spacing: 10) { heroStats(s) }
            }.padding(.top, 6)
            if !s.categories.isEmpty {
                CategoryStackBar(shares: s.categories.map { (name: $0.category, ratio: $0.ratio) }).padding(.top, 8)
            }
        }
    }
    @ViewBuilder private func heroStats(_ s: SpendingSummary) -> some View {
        stat("일평균 지출", currencyText(s.dailyAverage))
        stat("월말 예상 지출", currencyText(s.projectedMonthEnd))
    }
    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).opacity(0.8)
            Text(value).font(.owlAmount(.title3)).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }

    // MARK: AI
    private func aiCard(_ s: SpendingSummary, statuses: [BudgetStatus]) -> some View {
        HStack(spacing: 0) {
            AppStyle.accent.frame(width: 5).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    OwlMark(size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("AI 소비분석").font(.headline)
                        Text("기기 안에서만 분석해요 · 서버로 보내지 않아요").font(.caption2).foregroundStyle(.secondary)
                    }
                }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                Button { run(s, statuses: statuses) } label: {
                    Label(loading ? "분석 중…" : (insight == nil ? "AI 상세 분석 실행" : "다시 분석"), systemImage: "sparkles")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent).tint(AppStyle.primaryFill).controlSize(.large)
                .disabled(loading || s.isEmpty)
                if loading {
                    ProgressView("기기에서 분석 중…")
                } else if let insight {
                    section("소비 패턴 요약", "text.magnifyingglass") { Text(insight.summary) }
                    section("주의할 점", "exclamationmark.triangle.fill", tint: AppStyle.apricot) { Text(insight.caution) }
                    section("이번 주 실천 팁", "checklist") {
                        ForEach(Array(insight.tips.enumerated()), id: \.offset) { i, tip in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("\(i + 1)").font(.caption.bold()).foregroundStyle(.white)
                                    .frame(minWidth: 20, minHeight: 20).background(AppStyle.primaryFill, in: Circle())
                                Text(tip)
                            }
                        }
                    }
                } else {
                    fallback(s, statuses: statuses)
                    if attempted || !SpendingInsightService.isAvailable {
                        Text(s.isEmpty ? "기록을 추가하면 분석해 드릴게요."
                             : SpendingInsightService.isAvailable ? "AI 분석을 완료하지 못해 앱이 계산한 분석을 보여드려요."
                             : "온디바이스 AI를 사용할 수 없어 앱이 계산한 분석을 보여드려요.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.font(.subheadline).fixedSize(horizontal: false, vertical: true)
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(AppStyle.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(AppStyle.outline.opacity(0.5), lineWidth: 0.75))
        .shadow(color: AppStyle.cardShadow, radius: 8, y: 3)
    }

    private func section<C: View>(_ title: String, _ icon: String, tint: Color = AppStyle.accent, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon).font(.subheadline.weight(.bold)).foregroundStyle(tint)
            content()
        }
    }

    /// Deterministic analysis shown before/without the model.
    @ViewBuilder private func fallback(_ s: SpendingSummary, statuses: [BudgetStatus]) -> some View {
        section("앱이 계산한 분석", "function") {
            Text(s.fallbackComment)
            if !s.isEmpty {
                Text("하루 평균 \(currencyText(s.dailyAverage))를 쓰고 있어 이대로면 월말 \(currencyText(s.projectedMonthEnd))가 예상돼요.")
                if let peak = s.peakWeekday { Text("\(peak)에 지출이 가장 많아요.") }
            }
            ForEach(statuses.filter { $0.level != .normal }, id: \.category) { st in
                Text("\(st.category.rawValue) 예산의 \(Int((st.ratio * 100).rounded()))%를 썼어요\(st.level == .exceeded ? " (초과)" : "").")
                    .foregroundStyle(AppStyle.apricot)
            }
        }
    }

    private func run(_ s: SpendingSummary, statuses: [BudgetStatus]) {
        request?.cancel()
        loading = true
        let notes = statuses.filter { $0.level != .normal }.map {
            "\($0.category.rawValue) 예산 \(Int(($0.ratio * 100).rounded()))% 사용(\($0.level == .exceeded ? "초과" : "임박"))"
        }
        request = Task {
            let result = await SpendingInsightService.generate(for: s, budgetNotes: notes)
            guard !Task.isCancelled else { return }  // a stale run must not overwrite the newer one
            insight = result; attempted = true; loading = false; request = nil
        }
    }

    // MARK: Weekday chart
    private func weekdayCard(_ s: SpendingSummary) -> some View {
        let maxValue = max(s.weekdayTotals.max() ?? 0, 1)
        let peak = s.peakWeekday
        return LedgerCard {
            VStack(alignment: .leading, spacing: 12) {
                BrandSectionHeader(title: "요일별 소비 패턴", systemImage: "calendar")
                if let peak { Text("\(peak)에 가장 많이 썼어요").font(.caption).foregroundStyle(.secondary) }
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(0..<7, id: \.self) { i in
                        let value = s.weekdayTotals[i]
                        let name = SpendingSummary.weekdayNames[i]
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(name == peak ? AppStyle.accent : AppStyle.lavenderFill)
                                .frame(height: max(4, 110 * CGFloat(value) / CGFloat(maxValue)))
                            Text(String(name.prefix(1))).font(.caption.weight(name == peak ? .bold : .regular))
                                .foregroundStyle(name == peak ? AppStyle.accent : .secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(name).accessibilityValue(currencyText(value))
                    }
                }.frame(minHeight: 130, alignment: .bottom)
            }
        }
    }

    // MARK: Categories + budget
    private func categoryCard(_ s: SpendingSummary, statuses: [BudgetStatus]) -> some View {
        LedgerCard {
            VStack(alignment: .leading, spacing: 14) {
                BrandSectionHeader(title: "카테고리별 지출 · 예산", systemImage: "chart.bar.fill")
                if s.categories.isEmpty { Text("기록을 남기면 카테고리별 지출을 볼 수 있어요").font(.subheadline).foregroundStyle(.secondary) }
                ForEach(Array(s.categories.enumerated()), id: \.element.category) { i, c in
                    let status = statuses.first { $0.category.rawValue == c.category }
                    HStack(alignment: .top, spacing: 12) {
                        CategoryBadge(category: c.category)
                        VStack(alignment: .leading, spacing: 6) {
                            ViewThatFits(in: .horizontal) {
                                HStack { Text(c.category).font(.body.weight(.medium)); Spacer(); amountLabel(c) }
                                VStack(alignment: .leading) { Text(c.category).font(.body.weight(.medium)); amountLabel(c) }
                            }
                            ProgressView(value: min(max(c.ratio, 0), 1)).tint(CategoryStackBar.color(at: i))
                                .accessibilityHidden(true)
                            if let status { budgetRow(status) }
                        }
                    }
                }
            }
        }
    }
    private func budgetRow(_ st: BudgetStatus) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("예산 \(currencyText(st.budget))").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                if st.level != .normal {
                    Text(st.level == .exceeded ? "초과" : "임박").font(.caption2.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(st.level == .exceeded ? AppStyle.apricot : AppStyle.sky, in: Capsule())
                }
                Spacer(minLength: 0)
                Text("\(Int((st.ratio * 100).rounded()))%").font(.caption.weight(.semibold)).monospacedDigit()
            }
            ProgressView(value: min(st.ratio, 1)).tint(st.level == .exceeded ? AppStyle.apricot : AppStyle.accent)
                .accessibilityLabel("\(st.category.rawValue) 예산 사용률")
                .accessibilityValue("\(Int((st.ratio * 100).rounded()))%")
        }.padding(.top, 2)
    }

    // MARK: Largest
    private func largestCard(_ s: SpendingSummary) -> some View {
        LedgerCard {
            VStack(alignment: .leading, spacing: 12) {
                BrandSectionHeader(title: "큰 지출 Top \(s.largestItems.count)", systemImage: "list.number")
                ForEach(Array(s.largestItems.enumerated()), id: \.offset) { i, item in
                    HStack(spacing: 12) {
                        Text("\(i + 1)").font(.owlAmount(.subheadline)).foregroundStyle(AppStyle.accent).frame(minWidth: 18)
                        CategoryBadge(category: item.category)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.memo).font(.body.weight(.medium)).lineLimit(2)
                            Text(item.category).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Text(currencyText(item.amount)).font(.owlAmount(.callout)).monospacedDigit()
                    }.accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func amountLabel(_ c: SpendingSummary.CategoryShare) -> some View {
        Text("\(currencyText(c.total)) · \(Int((c.ratio * 100).rounded()))%").monospacedDigit().foregroundStyle(.secondary)
    }

    private func changeText(_ s: SpendingSummary) -> String {
        guard let r = s.changeRatio else { return s.previousMonthCount == 0 ? "지난달 지출 기록 없음" : "지난달 지출 0원" }
        let pct = Int((abs(r) * 100).rounded())
        return s.change >= 0 ? "지난달보다 \(currencyText(s.change)) (\(pct)%) 증가" : "지난달보다 \(currencyText(-s.change)) (\(pct)%) 감소"
    }
}
