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
                    LedgerCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("이번 달 총 지출").font(.subheadline).foregroundStyle(.secondary)
                            Text(currencyText(s.total)).font(.title.bold()).monospacedDigit()
                            Text("\(s.count)건 · " + changeText(s)).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    if !s.categories.isEmpty {
                        LedgerCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("상위 카테고리").font(.headline)
                                ForEach(s.categories.prefix(3), id: \.category) { c in
                                    ViewThatFits(in: .horizontal) {
                                        HStack { Text(c.category); Spacer(); amountLabel(c) }
                                        VStack(alignment: .leading) { Text(c.category); amountLabel(c) }
                                    }
                                }
                            }
                        }
                    }
                    LedgerCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("AI 분석", systemImage: "sparkles").font(.headline)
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
                    }
                }.padding(16)
            }
            .background(AppStyle.canvas)
            .navigationTitle("AI 소비분석").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("닫기") { dismiss() } } }
            .task(id: s.total) {  // re-run when records change while the sheet is open
                loading = true
                insight = await SpendingInsightService.generate(for: s)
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
