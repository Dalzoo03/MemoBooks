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
    static let accent = color(0x005644, 0x8AD5BD)
    static let primaryFill = Color(red: 0, green: 0.337, blue: 0.267)
    static let hero = primaryFill
    static let income = accent
    static let expense = Color.primary
    static let apricot = color(0x934A29, 0xFFB598)
    static let lavender = color(0x4E4185, 0xCBBEFF)
    static let mintSurface = color(0xE1F5EE, 0x00382C)
    static let apricotSurface = color(0xFFEDE6, 0x581D01)
    static let lavenderSurface = color(0xF2EFFF, 0x322568)
    static let canvas = color(0xFEFCF8, 0x0E1511)
    static let surface = color(0xFFFFFF, 0x1A211D)
    static let inset = color(0xF2F0ED, 0x252B28)
    static let outline = color(0xBEC9C3, 0x3F4945)
    static let navy = color(0x1B2A4A, 0xC9D6F2)
    static let navySurface = color(0x1B2A4A, 0x16213A)
    /// Opaque brand gradient for hero cards; white text keeps ≥4.5:1 contrast in both modes.
    static let heroGradient = LinearGradient(colors: [deepNavy, indigo],
                                             startPoint: .topLeading, endPoint: .bottomTrailing)
    // Signature fills (used as fills/badges, not body text on white).
    static let deepNavy = Color(red: 0x14/255, green: 0x21/255, blue: 0x3D/255)
    static let indigo = Color(red: 0x2B/255, green: 0x2A/255, blue: 0x6E/255)
    static let mint = Color(red: 0x2E/255, green: 0xC4/255, blue: 0xB6/255)
    static let apricotFill = Color(red: 0xFF/255, green: 0x9F/255, blue: 0x68/255)
    static let lavenderFill = Color(red: 0x9B/255, green: 0x8A/255, blue: 0xFB/255)
    static let sky = Color(red: 0x5A/255, green: 0xA9/255, blue: 0xE6/255)
    static let cardShadow = color(0x14213D, 0x000000).opacity(0.08)
    static let radius: CGFloat = 24
    static func categoryFill(_ category: String) -> Color {
        switch ExpenseCategory(stored: category) {
        case .food, .cafe, .groceries, .shopping, .beauty, .giftEvent: apricotFill
        case .culture, .exercise, .medical, .education, .travel, .dues: lavenderFill
        case .transport, .vehicle, .housing, .telecom, .insurance, .subscription: sky
        default: mint
        }
    }
    static func categoryColor(_ category: String) -> Color {
        switch ExpenseCategory(stored: category) {
        case .food, .cafe, .groceries, .shopping, .beauty, .giftEvent: apricot
        case .culture, .exercise, .medical, .education, .travel, .dues: lavender
        default: accent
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
                    Circle().fill(AppStyle.mint.opacity(0.35)).frame(width: 160).blur(radius: 50)
                        .offset(x: -90, y: -60)
                    Circle().fill(AppStyle.apricotFill.opacity(0.25)).frame(width: 140).blur(radius: 50)
                        .offset(x: 120, y: 50)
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
    private let palette = [AppStyle.mint, AppStyle.apricotFill, AppStyle.lavenderFill, AppStyle.sky]
    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(Array(shares.enumerated()), id: \.offset) { i, item in
                    palette[i % palette.count]
                        .frame(width: max(4, (geo.size.width - CGFloat(shares.count - 1) * 2) * max(item.ratio, 0)))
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
        [AppStyle.mint, AppStyle.apricotFill, AppStyle.lavenderFill, AppStyle.sky][index % 4]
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

func currencyText(_ amount: Int) -> String {
    amount.formatted(.currency(code: "KRW").precision(.fractionLength(0)))
}

struct LedgerRow: View {
    let expense: Expense
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        // Accessibility sizes stack vertically so memo and amount wrap instead of truncating.
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                CategoryBadge(category: expense.category)
                memoText.fixedSize(horizontal: false, vertical: true)
                detailText
                amountText.fixedSize(horizontal: false, vertical: true)
                kindText
            }.frame(maxWidth: .infinity, alignment: .leading).modifier(RowCard())
        } else {
            HStack(spacing: 12) {
                CategoryBadge(category: expense.category)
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
                .background(LinearGradient(colors: [AppStyle.deepNavy, Color(red: 0.03, green: 0.37, blue: 0.34)],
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
