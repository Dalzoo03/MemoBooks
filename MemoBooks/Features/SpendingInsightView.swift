import FoundationModels
import SwiftData
import SwiftUI

@Generable
struct SpendingInsight {
    @Guide(description: "주어진 수치를 바탕으로 이번 달 소비를 1~2문장으로 요약. 숫자를 새로 만들지 않는다")
    var summary: String
    @Guide(description: "주의할 점 한 문장")
    var caution: String
    @Guide(description: "실천 가능한 절약 팁", .count(1...2))
    var tips: [String]
}

/// On-device only: the model receives aggregated numbers (no memos) and only writes prose.
@MainActor
enum SpendingInsightService {
    static func generate(for summary: SpendingSummary) async -> SpendingInsight? {
        guard !summary.isEmpty, case .available = SystemLanguageModel.default.availability else { return nil }
        let session = LanguageModelSession(instructions: """
            가계부 앱의 소비 분석 도우미다. 제공된 집계 수치만 근거로 짧고 친절한 한국어로 답한다.
            수치를 다시 계산하거나 없는 숫자를 만들지 않는다. 과장하거나 훈계하지 않는다.
            """)
        do {
            let response = try await session.respond(to: "이번 달 집계:\n" + summary.promptFacts,
                                                     generating: SpendingInsight.self)
            return response.content
        } catch { return nil }
    }
}

struct SpendingInsightView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var expenses: [Expense]
    @State private var insight: SpendingInsight?
    @State private var loading = true

    private var summary: SpendingSummary {
        SpendingSummary(entries: expenses.map {
            .init(amount: $0.amount, category: $0.category, memo: $0.memo, date: $0.date, isExpense: $0.kind == .expense)
        }, month: .now)
    }

    var body: some View {
        let s = summary
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    OwlHeroCard {
                        Text("이번 달 총 지출").font(.subheadline).opacity(0.85)
                        Text(currencyText(s.total)).font(.owlAmount(.largeTitle)).monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(s.count)건 · " + changeText(s)).font(.caption.weight(.semibold))
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background((s.change > 0 ? AppStyle.apricotFill : AppStyle.mint).opacity(0.28), in: Capsule())
                            .fixedSize(horizontal: false, vertical: true)
                        if !s.categories.isEmpty {
                            CategoryStackBar(shares: s.categories.map { (name: $0.category, ratio: $0.ratio) })
                                .padding(.top, 8)
                        }
                    }
                    if !s.categories.isEmpty {
                        LedgerCard {
                            VStack(alignment: .leading, spacing: 14) {
                                BrandSectionHeader(title: "상위 카테고리", systemImage: "chart.bar.fill")
                                ForEach(Array(s.categories.prefix(3).enumerated()), id: \.element.category) { i, c in
                                    HStack(alignment: .top, spacing: 12) {
                                        CategoryBadge(category: c.category)
                                        VStack(alignment: .leading, spacing: 6) {
                                            ViewThatFits(in: .horizontal) {
                                                HStack { Text(c.category).font(.body.weight(.medium)); Spacer(); amountLabel(c) }
                                                VStack(alignment: .leading) { Text(c.category).font(.body.weight(.medium)); amountLabel(c) }
                                            }
                                            ProgressView(value: min(max(c.ratio, 0), 1))
                                                .tint(CategoryStackBar.color(at: i))
                                                .accessibilityHidden(true)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    HStack(spacing: 0) {
                        AppStyle.lavenderFill.frame(width: 5).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                OwlMark(size: 30)
                                Text("부엉이의 AI 분석").font(.headline)
                                Image(systemName: "sparkles").foregroundStyle(AppStyle.lavender).accessibilityHidden(true)
                            }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                            if loading {
                                ProgressView("기기에서 분석 중…")
                            } else if let insight {
                                Text(insight.summary)
                                Text("⚠︎ " + insight.caution).foregroundStyle(.orange)
                                ForEach(insight.tips, id: \.self) { Text("• " + $0) }
                            } else {
                                Text(s.fallbackComment)
                                Text(s.isEmpty ? "기록을 추가하면 분석해 드릴게요." : "온디바이스 AI를 사용할 수 없어 수치 요약만 보여드려요.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Text("분석은 기기 안에서만 이뤄지고 서버로 보내지 않아요.").font(.caption2).foregroundStyle(.secondary)
                        }.fixedSize(horizontal: false, vertical: true)
                            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(AppStyle.lavenderSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(AppStyle.lavender.opacity(0.3), lineWidth: 0.75))
                }.padding(16)
            }
            .background(AppStyle.canvas)
            .navigationTitle("AI 소비분석").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("닫기") { dismiss() } } }
            .task(id: s) {  // re-run when records change while the sheet is open
                loading = true
                let result = await SpendingInsightService.generate(for: s)
                guard !Task.isCancelled else { return }  // a stale run must not overwrite the newer one
                insight = result
                loading = false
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
