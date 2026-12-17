import Foundation

struct BrandInfo: Equatable, Sendable {
    let name: String
    let hexColor: String
    let monogram: String
    var assetName: String? = nil
    let defaultCategory: ExpenseCategory

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.name == rhs.name }
}

/// Built-in table of common Korean brands with nicknames ("올영" → 올리브영).
/// Pure logic: matched case-insensitively, longest keyword first.
enum BrandCatalog {
    private static func brand(_ name: String, _ hex: String, _ mono: String, _ category: ExpenseCategory, _ keys: [String]) -> (BrandInfo, [String]) {
        (BrandInfo(name: name, hexColor: hex, monogram: mono, defaultCategory: category), [name] + keys)
    }

    static let entries: [(BrandInfo, [String])] = [
        brand("올리브영", "#7FB038", "올", .beauty, ["올영", "oliveyoung"]),
        brand("스타벅스", "#00704A", "S", .cafe, ["스벅", "starbucks"]),
        brand("배달의민족", "#2AC1BC", "배", .food, ["배민", "우아한형제들"]),
        brand("쿠팡이츠", "#00A8FF", "eats", .food, ["coupang eats"]),
        brand("쿠팡", "#E31C23", "C", .shopping, ["coupang"]),
        brand("GS25", "#0BB2E8", "GS", .groceries, ["지에스25"]),
        brand("CU", "#652F8D", "CU", .groceries, ["씨유", "비지에프리테일"]),
        brand("세븐일레븐", "#008061", "7", .groceries, ["7-eleven", "seven eleven", "코리아세븐"]),
        brand("이마트24", "#FFB81C", "24", .groceries, ["emart24"]),
        brand("이마트", "#FFB81C", "e", .groceries, ["emart"]),
        brand("다이소", "#E60012", "D", .groceries, ["daiso", "아성다이소"]),
        brand("무신사", "#000000", "M", .shopping, ["musinsa"]),
        brand("유니클로", "#ED1D24", "U", .shopping, ["uniqlo"]),
        brand("맥도날드", "#DA291C", "M", .food, ["맥날", "mcdonald"]),
        brand("버거킹", "#D62300", "B", .food, ["burger king", "burgerking"]),
        brand("투썸플레이스", "#C8102E", "T", .cafe, ["투썸", "twosome"]),
        brand("메가커피", "#FFD400", "M", .cafe, ["메가MGC", "메가엠지씨", "mega coffee"]),
        brand("컴포즈커피", "#FFC20E", "C", .cafe, ["컴포즈", "compose"]),
        brand("이디야", "#1E3A8A", "E", .cafe, ["ediya"]),
        brand("빽다방", "#FFD200", "빽", .cafe, ["paik"]),
        brand("넷플릭스", "#E50914", "N", .subscription, ["netflix"]),
        brand("유튜브", "#FF0000", "Y", .subscription, ["youtube", "유튜브프리미엄"]),
        brand("멜론", "#00CD3C", "M", .subscription, ["melon"]),
        brand("스포티파이", "#1DB954", "S", .subscription, ["spotify"]),
        brand("카카오T", "#FFCD00", "T", .transport, ["카카오택시", "kakao t", "kakaot"]),
        brand("티머니", "#F26522", "T", .transport, ["tmoney"]),
        brand("네이버페이", "#03C75A", "N", .shopping, ["naverpay", "naver pay", "네이버"]),
        brand("당근", "#FF6F0F", "당", .shopping, ["당근마켓", "daangn"]),
        brand("CGV", "#E71A0F", "CGV", .culture, []),
        brand("메가박스", "#351F67", "M", .culture, ["megabox"]),
        brand("교보문고", "#4E6A3C", "교", .education, ["kyobo"]),
        brand("코스트코", "#005DAA", "C", .groceries, ["costco"]),
        brand("컬리", "#5F0080", "K", .groceries, ["마켓컬리", "kurly"]),
        brand("홈플러스", "#E2001A", "H", .groceries, ["homeplus"]),
        brand("SKT", "#EA002C", "SK", .telecom, ["sk텔레콤", "skt"]),
        brand("KT", "#ED1C24", "KT", .telecom, ["케이티"]),
        brand("LG U+", "#E6007E", "U+", .telecom, ["lgu+", "lg유플러스", "유플러스"]),
        brand("롯데리아", "#E4002B", "L", .food, ["lotteria"]),
        brand("파리바게뜨", "#00539F", "P", .cafe, ["파바", "paris baguette"]),
        brand("배스킨라빈스", "#F0047F", "B", .cafe, ["베라", "배라", "baskin"]),
    ]

    private static let index: [(key: String, info: BrandInfo)] = entries
        .flatMap { info, keys in keys.map { (key: normalize($0), info: info) } }
        .sorted { $0.key.count > $1.key.count }

    private static func normalize(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: " ", with: "")
    }

    static func match(in text: String) -> BrandInfo? {
        let target = normalize(text)
        guard !target.isEmpty else { return nil }
        for (key, info) in index where target.contains(key) {
            // Short ASCII keys ("cu", "kt", "skt") must not sit inside a longer latin word.
            if key.count <= 3, key.allSatisfy(\.isASCII), !isStandalone(key, in: target) { continue }
            return info
        }
        return nil
    }

    private static func isStandalone(_ key: String, in text: String) -> Bool {
        var searchStart = text.startIndex
        while let range = text.range(of: key, range: searchStart..<text.endIndex) {
            let before = range.lowerBound == text.startIndex ? nil : text[text.index(before: range.lowerBound)]
            let after = range.upperBound == text.endIndex ? nil : text[range.upperBound]
            let isLatin: (Character?) -> Bool = { $0.map { $0.isASCII && $0.isLetter } ?? false }
            if !isLatin(before), !isLatin(after) { return true }
            searchStart = range.upperBound
        }
        return false
    }

    /// Deterministic fallback color for unregistered shop names (stable across launches).
    static func fallbackHexColor(for name: String) -> String {
        let palette = ["#B8562F", "#4A7A58", "#C98A3E", "#6E6259", "#7C6354", "#C94A38"]
        let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        return palette[sum % palette.count]
    }
}
