import FoundationModels

// Date is deliberately represented as a guided string in the generated schema.
// Convert and strictly validate it in app code before presenting the draft.
// https://developer.apple.com/documentation/foundationmodels/generating-swift-data-structures-with-guided-generation
@Generable
struct ExpenseDraft {
    @Guide(description: "질문·계획·부정(안 샀음)·예시·여러 건·계좌 이체·환불처럼 실제 단일 거래가 아니면 true. 물건이나 서비스를 실제로 결제했다면 품목이 낯설어도 false")
    var needsReview: Bool

    @Guide(description: "돈을 쓴 경우 expense, 급여·용돈 등 받은 경우 income. 계좌 간 이동은 수입이 아님",
           .anyOf(["expense", "income"]))
    var kind: String

    @Guide(description: "가게명 또는 거래 목적. 짧은 한국어 메모")
    var memo: String

    @Guide(description: "지출 날짜를 yyyy-MM-dd 형식으로 반환. 상대 날짜는 제공된 오늘 날짜 기준으로 변환. 날짜 언급이 없으면 오늘")
    var dateText: String

    @Guide(description: "거래 유형에 맞는 카테고리. 삼겹살·식사=식비, 커피=카페·간식, 월세=주거·공과금, 옷=쇼핑, 병원=의료·건강, 영화=문화·취미",
           .anyOf(ExpenseCategory.allCases.map(\.rawValue)))
    var category: String

}
