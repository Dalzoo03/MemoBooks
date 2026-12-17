import SwiftUI

// Stitch OwlLog palette, with native semantic behavior for contrast and appearance.
enum AppStyle {
    static func color(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 255) / 255,
                           green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
    // Warm paper & espresso/terracotta palette: one terracotta accent, olive for income, vermilion warnings.
    static let accent = color(0xB8562F, 0xE68A5C)
    static let primaryFill = color(0xB8562F, 0xB8562F)   // white text ≥4.5:1 in both modes
    static let hero = primaryFill
    static let income = color(0x4A7A58, 0x7FB08C)
    static let expense = Color.primary
    static let apricot = color(0xC94A38, 0xF07167)        // warning / over-budget
    static let lavender = color(0x6E6259, 0xB5A89D)       // warm stone (secondary tint)
    static let mintSurface = color(0xF2EAE0, 0x2D2622)    // soft sand
    static let apricotSurface = color(0xFBE9E4, 0x3A221E)
    static let lavenderSurface = color(0xEFE8DE, 0x2B2521)
    static let canvas = color(0xF8F4EC, 0x171412)
    static let surface = color(0xFFFDF9, 0x221E1B)
    static let inset = color(0xF2EAE0, 0x2B2521)
    static let outline = color(0xE2D8CB, 0x3A322C)
    static let navy = color(0x2E2520, 0xEFE8DE)
    static let navySurface = color(0x2E2520, 0x2D2622)
    /// Opaque espresso hero gradient; white text keeps ≥4.5:1 contrast in both modes.
    static let heroGradient = LinearGradient(colors: [color(0x2E2520, 0x2D2622), color(0x3F322B, 0x3A2F29)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing)
    // Earth-tone fills (badges/bars/icon squares); espresso icons sit on them.
    static let deepNavy = Color(red: 0x2E/255, green: 0x25/255, blue: 0x20/255)   // espresso
    static let indigo = Color(red: 0x3F/255, green: 0x32/255, blue: 0x2B/255)
    static let mint = color(0xF0B996, 0xE68A5C)            // soft terracotta fill
    static let apricotFill = color(0xF0A493, 0xF07167)     // vermilion tint (recording/warning)
    static let lavenderFill = color(0xD8CCBE, 0xB5A89D)    // warm stone fill
    static let sky = color(0xC98A3E, 0xC98A3E)             // warm ochre
    static let softGray = color(0x7C6354, 0x9C8374)        // cocoa
    static let cardShadow = color(0x2E2520, 0x000000).opacity(0.07)
    static let radius: CGFloat = 24
    static func categoryFill(_ category: String) -> Color {
        switch ExpenseCategory(stored: category) {
        case .food, .cafe, .groceries, .shopping, .beauty, .giftEvent: accent
        case .culture, .exercise, .medical, .education, .travel, .dues: income
        case .transport, .vehicle, .housing, .telecom, .insurance, .subscription: sky
        default: softGray
        }
    }
    static func categoryColor(_ category: String) -> Color {
        switch ExpenseCategory(stored: category) {
        case .food, .cafe, .groceries, .shopping, .beauty, .giftEvent: accent
        case .culture, .exercise, .medical, .education, .travel, .dues: income
        default: lavender
        }
    }
}

struct LedgerCard<Content: View>: View {
    var surface: Color = AppStyle.surface
    var tint: Color = AppStyle.outline
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(surface, in: RoundedRectangle(cornerRadius: AppStyle.radius))
            .overlay(RoundedRectangle(cornerRadius: AppStyle.radius).stroke(tint.opacity(0.45), lineWidth: 0.75))
    }
}

extension Font {
    /// Signature amount type: bold rounded; pair with `.monospacedDigit()`. Scales with Dynamic Type.
    static func owlAmount(_ style: Font.TextStyle = .title) -> Font { .system(style, design: .rounded, weight: .bold) }
}

/// Opaque deep-navy→indigo hero card with mint/apricot glow, owl watermark and soft highlight.
struct OwlHeroCard<Content: View>: View {
    var showsMark = true
    @ViewBuilder var content: Content
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AppStyle.radius)
        VStack(alignment: .leading, spacing: 6) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
            .padding(20)
            .background {
                ZStack {
                    AppStyle.heroGradient
                    if showsMark {
                        OwlMark(size: 64).opacity(0.16)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                            .padding(10)
                    }
                }.accessibilityHidden(true)
            }
            .clipShape(shape)
            .overlay(shape.stroke(.white.opacity(0.14), lineWidth: 1))
            .shadow(color: AppStyle.deepNavy.opacity(0.25), radius: 14, y: 8)
    }
}

/// Multi-colour capsule bar of category shares (mint · apricot · lavender · sky, cycling).
struct CategoryStackBar: View {
    let shares: [(name: String, ratio: Double)]
    private let palette = [AppStyle.accent, AppStyle.income, AppStyle.sky, AppStyle.softGray]
    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(Array(shares.enumerated()), id: \.offset) { i, item in
                    let available = max(0, geo.size.width - CGFloat(max(shares.count - 1, 0)) * 2)
                    let width = max(4, available * CGFloat(max(item.ratio, 0)))
                    palette[i % palette.count].frame(width: width)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(height: 12)
        .background(.white.opacity(0.15))
        .clipShape(Capsule())
        .accessibilityElement()
        .accessibilityLabel("카테고리 비율")
        .accessibilityValue(shares.map { "\($0.name) \(Int(($0.ratio * 100).rounded()))%" }.joined(separator: ", "))
    }
    static func color(at index: Int) -> Color {
        [AppStyle.accent, AppStyle.income, AppStyle.sky, AppStyle.softGray][index % 4]
    }
}

struct BrandSectionHeader: View {
    let title: String
    let systemImage: String
    var tint: Color = AppStyle.accent
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage).foregroundStyle(tint).accessibilityHidden(true)
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Selectable filter chip: icon + text + checkmark; exposes `.isSelected` to VoiceOver.
struct CategoryFilterPill: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    var tint: Color = AppStyle.accent
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: isSelected ? "checkmark" : systemImage).accessibilityHidden(true)
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14).frame(minHeight: 44)
            .foregroundStyle(isSelected ? Color.white : tint)
            .background(isSelected ? AppStyle.navySurface : AppStyle.inset, in: Capsule())
            .overlay(Capsule().stroke(isSelected ? .clear : AppStyle.outline.opacity(0.6), lineWidth: 0.75))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct OwlMark: View {
    var size: CGFloat = 32
    var body: some View {
        Image("OwlMascot").resizable().scaledToFill()
            .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.35))
            .accessibilityHidden(true)
    }
}

struct OwlPillStyle: ButtonStyle {
    var foreground: Color = AppStyle.accent
    var background: Color = AppStyle.mintSurface
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(foreground).background(background, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// iOS 26 Liquid Glass capsule for floating action buttons; opaque pill when Reduce Transparency is on.
struct GlassPillStyle: ButtonStyle {
    var foreground: Color = AppStyle.accent
    var tint: Color = AppStyle.accent
    var fallback: Color = AppStyle.mintSurface
    var tintOpacity: Double = 0.35
    /// Primary action: white text on a near-opaque navy glass (navySurface stays dark in both modes).
    static let primary = GlassPillStyle(foreground: .white, tint: AppStyle.navySurface,
                                        fallback: AppStyle.navySurface, tintOpacity: 0.85)
    func makeBody(configuration: Configuration) -> some View { GlassPill(configuration: configuration, style: self) }

    private struct GlassPill: View {
        let configuration: Configuration
        let style: GlassPillStyle
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.colorSchemeContrast) private var contrast
        var body: some View {
            let label = configuration.label.font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(style.foreground)
                .opacity(configuration.isPressed ? 0.7 : isEnabled ? 1 : 0.5)
            if reduceTransparency || contrast == .increased {
                label.background(style.fallback, in: Capsule())
            } else {
                label.glassEffect(.regular.tint(style.tint.opacity(style.tintOpacity)).interactive(), in: .capsule)
            }
        }
    }
}

struct CategoryBadge: View {
    let category: String
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        let item = ExpenseCategory(stored: category) ?? .other
        Image(systemName: item.icon)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(contrast == .increased ? Color.primary : AppStyle.categoryColor(category))
            .frame(width: 38, height: 38)
            .background(AppStyle.categoryFill(category).opacity(0.22), in: Circle())
            .overlay(Circle().stroke(AppStyle.categoryFill(category).opacity(0.5), lineWidth: 1))
            .accessibilityHidden(true)
    }
}

/// Round brand logo: bundled image when present, else signature color + white monogram.
struct BrandBadge: View {
    let brand: BrandInfo
    var body: some View {
        Group {
            if let asset = brand.assetName, UIImage(named: asset) != nil {
                Image(asset).resizable().scaledToFill()
            } else {
                Text(brand.monogram).font(.system(size: brand.monogram.count > 2 ? 11 : 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white).minimumScaleFactor(0.6).lineLimit(1).padding(4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(hex: brand.hexColor))
            }
        }
        .frame(width: 38, height: 38).clipShape(Circle())
        .overlay(Circle().stroke(AppStyle.outline.opacity(0.5), lineWidth: 1))
        .accessibilityHidden(true)
    }
}

extension Color {
    init(hex: String) {
        let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x7C6354
        self.init(red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }
}

func currencyText(_ amount: Int) -> String {
    amount.formatted(.currency(code: "KRW").precision(.fractionLength(0)))
}

struct LedgerRow: View {
    let expense: Expense
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("showBrandLogos") private var showBrandLogos = true
    @ViewBuilder private var badge: some View {
        if showBrandLogos, let brand = BrandCatalog.match(in: expense.memo) ?? expense.rawInput.flatMap(BrandCatalog.match(in:)) {
            BrandBadge(brand: brand)
        } else {
            CategoryBadge(category: expense.category)
        }
    }
    var body: some View {
        // Accessibility sizes stack vertically so memo and amount wrap instead of truncating.
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                badge
                memoText.fixedSize(horizontal: false, vertical: true)
                detailText
                amountText.fixedSize(horizontal: false, vertical: true)
                kindText
            }.frame(maxWidth: .infinity, alignment: .leading).modifier(RowCard())
        } else {
            HStack(spacing: 12) {
                badge
                VStack(alignment: .leading, spacing: 5) { memoText.lineLimit(2); detailText }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 5) {
                    amountText.lineLimit(1).minimumScaleFactor(0.7)
                    kindText
                }
            }.modifier(RowCard())
        }
    }
    private var memoText: Text { Text(expense.memo).font(.body.weight(.medium)) }
    private var detailText: some View {
        Text("\(expense.category) · \(expense.date.formatted(.dateTime.month().day()))")
            .font(.caption).foregroundStyle(.secondary)
    }
    private var amountText: some View {
        Text((expense.kind == .income ? "+" : "−") + currencyText(expense.amount))
            .font(.owlAmount(.callout)).monospacedDigit()
            .foregroundStyle(expense.kind == .income ? AppStyle.income : AppStyle.expense)
    }
    private var kindText: some View { Text(expense.kind.title).font(.caption2).foregroundStyle(.secondary) }
}

/// Rounded-rect Liquid Glass background with an opaque fallback for Reduce Transparency.
struct GlassSurface: ViewModifier {
    var tint: Color
    var fallback: Color
    var cornerRadius: CGFloat = 18
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content: Content) -> some View {
        if reduceTransparency || contrast == .increased {
            content.background(fallback, in: RoundedRectangle(cornerRadius: cornerRadius))
        } else {
            content.glassEffect(.regular.tint(tint.opacity(0.2)).interactive(), in: .rect(cornerRadius: cornerRadius))
        }
    }
}

/// 18pt rounded transaction card with a soft border and shadow.
private struct RowCard: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.horizontal, 14).padding(.vertical, 12)
            .background(AppStyle.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(AppStyle.outline.opacity(0.35), lineWidth: 0.75))
            .shadow(color: AppStyle.cardShadow, radius: 6, y: 3)
    }
}

/// Signature AI capsule: deep navy → dark teal gradient with white text (≥4.5:1 across the gradient).
struct OwlGradientButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { GradientPill(configuration: configuration) }
    private struct GradientPill: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        var body: some View {
            configuration.label.font(.subheadline.weight(.bold))
                .padding(.horizontal, 18).frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(.white)
                .background(LinearGradient(colors: [AppStyle.deepNavy, AppStyle.indigo],
                                           startPoint: .leading, endPoint: .trailing), in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 1))
                .shadow(color: AppStyle.deepNavy.opacity(isEnabled ? 0.25 : 0), radius: 8, y: 4)
                .opacity(configuration.isPressed ? 0.8 : isEnabled ? 1 : 0.45)
        }
    }
}

/// 22pt input dock with a soft mint highlight border.
struct InputDock: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(14)
            .background(AppStyle.canvas, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(AppStyle.mint.opacity(0.55), lineWidth: 1.25))
            .shadow(color: AppStyle.mint.opacity(0.12), radius: 8, y: 2)
    }
}

extension AppStyle {
    /// Calendar expense/income hues, in their readable variant on the dark espresso hero.
    static let expenseOnDark = Color(red: 0xF0/255, green: 0x71/255, blue: 0x67/255)
    static let incomeOnDark = Color(red: 0x7F/255, green: 0xB0/255, blue: 0x8C/255)
}

/// Full-width terracotta capsule CTA (white text ≥4.5:1 on primaryFill).
struct OwlPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { PrimaryPill(configuration: configuration) }
    private struct PrimaryPill: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        var body: some View {
            configuration.label.font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(.white)
                .background(AppStyle.primaryFill, in: Capsule())
                .opacity(configuration.isPressed ? 0.8 : isEnabled ? 1 : 0.45)
        }
    }
}

/// 지출/수입 toggle pills: expense in vermilion, income in olive.
struct KindToggle: View {
    @Binding var kind: TransactionKind
    var body: some View {
        HStack(spacing: 8) {
            ForEach(TransactionKind.allCases) { item in
                let selected = kind == item
                let tint = item == .income ? AppStyle.income : AppStyle.apricot
                Button { kind = item } label: {
                    Text(item.title).font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(selected ? Color.white : tint)
                        .background(selected ? tint : AppStyle.inset, in: Capsule())
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

extension View {
    /// Keyboard toolbar with an icon button that dismisses the keyboard.
    func keyboardDismissToolbar() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                } label: { Image(systemName: "keyboard.chevron.compact.down") }
                    .accessibilityLabel("키보드 닫기")
            }
        }
    }
}
