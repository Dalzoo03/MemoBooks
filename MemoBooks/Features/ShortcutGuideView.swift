import SwiftUI

/// One-time setup guide for the Shortcuts automation (card SMS → OwlLog) and the one-line quick record.
struct ShortcutGuideView: View {
    @Environment(\.openURL) private var openURL

    private let automationSteps: [(String, String)] = [
        ("자동화 만들기", "단축어 앱 › 하단 '자동화' 탭 › 오른쪽 위 + 버튼을 눌러요."),
        ("알림 트리거 고르기", "트리거에서 '알림'을 선택하고 결제 알림이 오는 앱(토스, 카카오뱅크, 신한SOL페이, 카드사 앱 등)을 골라요. 기기·iOS 버전에 따라 '알림' 트리거가 없다면 아래 문자 · Apple Pay 방법을 써요."),
        ("실행 방식 고르기", "'즉시 실행'을 선택해요(매번 확인하려면 '실행 전 묻기'). 그리고 '다음'."),
        ("OwlLog 동작 추가", "'새로운 빈 자동화' › 동작 추가에서 OwlLog를 검색해 '카드 결제 알림 기록'을 선택해요."),
        ("본문 연결하고 완료", "'알림 본문' 자리에 단축어 입력(알림 내용)을 연결하고, '발신 앱 이름'에는 알림을 보낸 앱(예: 토스, 카카오뱅크)을 적은 뒤 완료해요. 이후엔 앱을 열지 않아도 자동으로 기록돼요."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                LedgerCard(surface: AppStyle.mintSurface) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("왜 단축어 설정이 필요할까요?", systemImage: "lock.shield").font(.subheadline.weight(.semibold))
                        Text("iOS 개인정보 보호 정책상 앱이 다른 앱의 알림을 직접 읽을 수 없어요. 대신 Apple 단축어 자동화를 처음 한 번(약 30초)만 연결해 두면, 이후 결제 알림이 올 때마다 iOS가 OwlLog에 자동으로 전달해 줘요.")
                            .foregroundStyle(.secondary)
                        Text("내용이 똑같은 알림은 한 번만 저장해요(날짜·시간이 없는 알림은 5분 안에 다시 오면 건너뛰어요). 결제 취소·환불 알림은 기존 기록을 찾아 지워요.")
                            .foregroundStyle(.secondary)
                    }.font(.footnote).fixedSize(horizontal: false, vertical: true)
                }
                Button { if let url = URL(string: "shortcuts://") { openURL(url) } } label: {
                    Label("단축어 앱 바로 열기", systemImage: "arrow.up.forward.app")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(AppStyle.primaryFill, in: RoundedRectangle(cornerRadius: 14))
                }.buttonStyle(.plain)
                Text("결제 앱 알림 자동 기록").font(.headline).accessibilityAddTraits(.isHeader)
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
                        }.accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(index + 1)단계, \(step.0). \(step.1)")
                    }
                }
                Text("문자 · Apple Pay로 받는다면").font(.headline).accessibilityAddTraits(.isHeader).padding(.top, 8)
                LedgerCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("• 문자(SMS): 트리거를 '메시지'(카드사 발신 번호, '승인' 포함)로 만들고 '알림 본문'에 '메시지 내용'을 연결해요. '승인'만 거르면 취소·환불 문자는 빠지니, '취소'·'환불' 포함 메시지 자동화를 하나 더 만들어 같은 동작을 연결해요.")
                        Text("• Apple Pay(Wallet): 트리거를 'Wallet'으로 만들고 '텍스트' 동작으로 '가맹점 [금액]원'(예: 스타벅스 5000원)을 조합해 '알림 본문'에 연결해요.")
                    }.font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Text("잠금화면 · 제어센터 한 줄 빠른 입력").font(.headline).accessibilityAddTraits(.isHeader).padding(.top, 8)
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
