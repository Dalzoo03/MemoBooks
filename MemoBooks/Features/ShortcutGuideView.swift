import SwiftUI

/// One-time setup guide for the Shortcuts automation (card SMS → OwlLog) and the one-line quick record.
struct ShortcutGuideView: View {
    private let automationSteps: [(String, String)] = [
        ("트리거 고르기", "단축어 앱 › 자동화 › 새로운 자동화에서 '메시지'(카드 승인 문자 발신 번호, '승인' 포함) 또는 'Wallet'(Apple Pay 결제 시)을 선택해요."),
        ("OwlLog 찾기", "'새로운 빈 자동화'를 만들고 동작 추가에서 OwlLog를 검색해요."),
        ("동작 추가", "'카드 결제 알림 기록' 동작을 추가해요."),
        ("본문 연결", "'알림 본문' 자리에 단축어 입력의 '메시지 내용'(Wallet은 '가맹점'과 '금액')을 연결해요."),
        ("실행 방식 고르기", "'즉시 실행'을 고르면 앱을 열지 않고 바로 기록돼요. 확인하고 싶다면 '실행 전 묻기'를 고르세요."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("처음 한 번만 설정하면 카드 결제가 자동으로 기록돼요. 같은 알림이 두 번 와도 한 번만 저장하고, 승인 취소 문자는 기존 기록을 찾아 지워요.")
                    .font(.subheadline).foregroundStyle(.secondary)
                Text("카드 결제 알림 자동 기록").font(.headline)
                ForEach(Array(automationSteps.enumerated()), id: \.offset) { index, step in
                    LedgerCard {
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(index + 1)").font(.owlAmount(.callout)).foregroundStyle(.white)
                                .frame(width: 30, height: 30).background(AppStyle.primaryFill, in: Circle())
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(step.0).font(.subheadline.weight(.semibold))
                                Text(step.1).font(.footnote).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }.accessibilityElement(children: .combine)
                    }
                }
                Text("잠금화면 · 제어센터 한 줄 빠른 입력").font(.headline).padding(.top, 8)
                LedgerCard(surface: AppStyle.mintSurface) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("'한 줄 빠른 기록' 단축어", systemImage: "square.and.pencil").font(.subheadline.weight(.semibold))
                        Text("• 잠금화면: 잠금화면을 길게 눌러 사용자화 › 하단 버튼 또는 위젯에서 '단축어'를 고른 뒤 'OwlLog 한 줄 빠른 기록'을 선택해요.")
                        Text("• 제어센터: 제어센터 편집 › 제어 항목 추가 › 단축어 › '한 줄 빠른 기록'.")
                        Text("• 액션 버튼·Siri: 설정 › 동작 버튼 › 단축어에서 고르거나 \"OwlLog 한 줄 기록\"이라고 말해요.")
                        Text("실행하면 \"무엇을 기록할까요?\"라고 물어요. \"김밥 4천원\", \"올영 립밤 6200원\"처럼 입력하면 바로 저장돼요.")
                            .foregroundStyle(.secondary)
                    }.font(.footnote).fixedSize(horizontal: false, vertical: true)
                }
            }.padding(.horizontal, 16).padding(.vertical, 12)
        }
        .background(AppStyle.canvas.ignoresSafeArea())
        .navigationTitle("자동 기록 설정").navigationBarTitleDisplayMode(.inline)
    }
}
