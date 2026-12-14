import SwiftUI
import SwiftData

struct WelcomeView: View {
    var onStart: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Image(systemName: "text.book.closed.fill").font(.system(size: 64)).foregroundStyle(AppStyle.accent)
                    Text("기록은 가볍게,\n내 정보는 내 기기에").font(.largeTitle.bold())
                    feature("한 줄이면 충분해요", detail: "“어제 점심 9000원”, “용돈 10만원 받음”처럼 입력하세요", icon: "square.and.pencil")
                    feature("말로도 남길 수 있어요", detail: "기기 내 한국어 음성인식이 준비되면 마이크로 입력할 수 있어요", icon: "mic")
                    feature("확인하고 저장해요", detail: "AI는 틀릴 수 있어요. 금액·분류·날짜를 확인한 뒤 저장하세요", icon: "checkmark.shield")
                    Button("기록 시작하기") { dismiss(); onStart() }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                }.padding(28)
            }.background(AppStyle.canvas)
            .toolbar { Button("닫기") { dismiss() } }
        }
    }
    private func feature(_ title: String, detail: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon).font(.title2).foregroundStyle(AppStyle.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
