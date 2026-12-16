import SwiftUI
import UIKit

// "Ink and type": Klein Blue ink on warm bone paper in light mode, pale blue ink on deep navy
// in dark mode, like an engraved banknote or a passport page. A soft postmark tint and
// postmark red for warm highlights and warnings, hairline rules in pale blue instead of
// borders. Type is Jost (a geometric sans) for headings, numbers and body text, Marcellus in
// wide capitals for small labels, and Cormorant Garamond Italic only inside stamps. Both
// palettes are designed, not inverted, and every text colour below meets WCAG AA (4.5:1) on
// paper, raised and sunk paper and the rose wash.

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

extension Color {
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

enum Theme {
    static let paper = Color.dynamic(0xF3EFE7, 0x0A1238)          // background (bone / deep navy)
    static let paperRaised = Color.dynamic(0xEAE4D8, 0x121A3A)    // sections
    static let paperSunk = Color.dynamic(0xE4DDCF, 0x070B26)
    static let ink = Color.dynamic(0x002FA7, 0xC8D3F5)            // text (Klein Blue ink)
    static let inkSoft = Color.dynamic(0x485DA4, 0xA9B8EE)        // secondary text (brief: 4A5FA8, darkened for AA on paperSunk)
    static let inkFaint = Color.dynamic(0x4C5D9F, 0x8E9CD0)       // brief: 6B7BB8, darkened for AA
    static let rule = Color.dynamic(0xC8D3F5, 0x2A3566)           // lines
    static let ruleStrong = Color.dynamic(0x9FB0E6, 0x3A4680)
    static let accent = Color.dynamic(0x002FA7, 0x8EA6FF)         // Klein Blue
    static let accentFill = Color.dynamic(0x002FA7, 0x5B7CFF)
    static let roseWash = Color.dynamic(0xF1E3DF, 0x3A2226)       // soft postmark tint
    static let rose = Color.dynamic(0xAE3528, 0xF0A9A0)           // postmark red; also warnings (brief: B8382A, darkened for AA)
    static let positive = Color.dynamic(0x3B6532, 0x93C287)       // muted green, passes AA on the new paper
    static let onAccent = Color.dynamic(0xF3EFE7, 0x0A1238)
}

// MARK: - Type

/// The bundled typefaces (App/Fonts, all SIL Open Font License).
enum BrandFont {
    static let light = "Jost-Light"
    static let regular = "Jost-Regular"
    static let medium = "Jost-Medium"
    static let caps = "Marcellus-Regular"
    static let stamp = "CormorantGaramond-Italic"

    /// Apple's default point size for each text style; Dynamic Type scales from here.
    static func size(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 34
        case .title: return 28
        case .title2: return 22
        case .title3: return 20
        case .headline, .body: return 17
        case .callout: return 16
        case .subheadline: return 15
        case .footnote: return 13
        case .caption: return 12
        case .caption2: return 11
        @unknown default: return 17
        }
    }
}

extension Font {
    /// Headings and place names. Was New York; now Jost: Medium for titles and medium-or-heavier
    /// weights, Regular otherwise. The name stays so every call site picks up the new look.
    static func serif(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        let titles: [Font.TextStyle] = [.largeTitle, .title, .title2, .title3]
        let heavy: [Font.Weight] = [.medium, .semibold, .bold, .heavy, .black]
        let name = titles.contains(style) || heavy.contains(weight) ? BrandFont.medium : BrandFont.regular
        return .custom(name, size: BrandFont.size(style), relativeTo: style)
    }
    /// Jost at a text style: .light for regular body text, .regular for emphasis, .medium for strong.
    static func jost(_ style: Font.TextStyle, _ weight: Font.Weight = .light) -> Font {
        let name: String
        switch weight {
        case .ultraLight, .thin, .light: name = BrandFont.light
        case .regular: name = BrandFont.regular
        default: name = BrandFont.medium
        }
        return .custom(name, size: BrandFont.size(style), relativeTo: style)
    }
    /// Small labels: Marcellus, set in wide capitals by Kicker.
    static let kicker = Font.custom(BrandFont.caps, size: 11, relativeTo: .caption2)
    /// Big figures: Jost Medium with tabular digits (pair with `.tracking(Font.numeralTracking)`).
    static let numeral = Font.custom(BrandFont.medium, size: 34, relativeTo: .largeTitle).monospacedDigit()
    /// About -0.02em at the numeral size.
    static let numeralTracking: CGFloat = -0.7
}

struct Kicker: View {
    let text: String
    var color: Color = Theme.inkSoft
    init(_ text: String, color: Color = Theme.inkSoft) {
        self.text = text
        self.color = color
    }
    var body: some View {
        Text(text.uppercased())
            .font(.kicker)
            .tracking(3.3)   // about 0.3em
            .foregroundStyle(color)
            .accessibilityAddTraits(.isHeader)
    }
}

struct Hairline: View {
    @Environment(\.displayScale) private var scale
    var color: Color = Theme.rule
    var body: some View {
        Rectangle().fill(color).frame(height: 1 / max(scale, 1))
            .accessibilityHidden(true)
    }
}

struct VHairline: View {
    @Environment(\.displayScale) private var scale
    var color: Color = Theme.rule
    var body: some View {
        Rectangle().fill(color).frame(width: 1 / max(scale, 1))
            .accessibilityHidden(true)
    }
}

// MARK: - Place categories: each has its own colour AND icon, so nothing relies on colour alone.

enum PlaceCategory: String, CaseIterable, Codable, Identifiable, Hashable {
    case coffee, food, sweet, bars, clubs, culture, outdoors, shops
    var id: String { rawValue }

    var title: String {
        switch self {
        case .coffee: return "Coffee"
        case .food: return "Food"
        case .sweet: return "Sweet"
        case .bars: return "Bars"
        case .clubs: return "Clubs & music"
        case .culture: return "Culture"
        case .outdoors: return "Outdoors"
        case .shops: return "Markets & shops"
        }
    }

    var icon: String {
        switch self {
        case .coffee: return "cup.and.saucer"
        case .food: return "fork.knife"
        case .sweet: return "birthday.cake"
        case .bars: return "wineglass"
        case .clubs: return "music.note"
        case .culture: return "building.columns"
        case .outdoors: return "leaf"
        case .shops: return "bag"
        }
    }

    var color: Color {
        switch self {
        case .coffee: return .dynamic(0x6E4A2C, 0xCFA884)
        case .food: return .dynamic(0x9A4329, 0xE39274)
        case .sweet: return .dynamic(0x8E4462, 0xDE9DB9)
        case .bars: return .dynamic(0x285F58, 0x7CC2B7)
        case .clubs: return .dynamic(0x523A7C, 0xB7A0E2)
        case .culture: return .dynamic(0x2B4D70, 0x92B4D8)
        case .outdoors: return .dynamic(0x3B6532, 0x98C68B)
        case .shops: return .dynamic(0x7A5914, 0xD9B467)
        }
    }

    var wash: Color {
        switch self {
        case .coffee: return .dynamic(0xEBDFD2, 0x2A2420)
        case .food: return .dynamic(0xF0DCD2, 0x2E2220)
        case .sweet: return .dynamic(0xEFDCE3, 0x2D2228)
        case .bars: return .dynamic(0xD8E6E2, 0x1C2A29)
        case .clubs: return .dynamic(0xE2DCEC, 0x25222F)
        case .culture: return .dynamic(0xDAE2EB, 0x1E2530)
        case .outdoors: return .dynamic(0xDDE7D6, 0x1F2A1F)
        case .shops: return .dynamic(0xEDE2C8, 0x2B2619)
        }
    }

    /// The spending category a visit to this kind of place usually belongs to.
    var spendCategory: SpendCategory {
        switch self {
        case .coffee, .sweet: return .coffee
        case .food: return .eatingOut
        case .bars, .clubs: return .goingOut
        case .culture: return .culture
        case .outdoors: return .other
        case .shops: return .shopping
        }
    }
}

struct CategoryTile: View {
    let category: PlaceCategory
    var size: CGFloat = 44
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3, style: .continuous).fill(category.wash)
            RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(category.color.opacity(0.35), lineWidth: 0.5)
            Image(systemName: category.icon)
                .font(.system(size: size * 0.42, weight: .regular))
                .foregroundStyle(category.color)
        }
        .frame(width: size, height: size)
        .accessibilityLabel(category.title)
    }
}

// MARK: - Buttons

struct InkButtonStyle: ButtonStyle {
    var filled = true
    var tint: Color = Theme.ink
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.jost(.subheadline, .medium))
            .padding(.horizontal, 18)
            .frame(minHeight: 46)
            .foregroundStyle(filled ? Theme.paper : tint)
            .background {
                if filled {
                    RoundedRectangle(cornerRadius: 2, style: .continuous).fill(tint)
                } else {
                    RoundedRectangle(cornerRadius: 2, style: .continuous).strokeBorder(tint.opacity(0.85), lineWidth: 1)
                }
            }
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.75 : 1)
            .contentShape(Rectangle())
    }
}

struct QuietButtonStyle: ButtonStyle {
    var tint: Color = Theme.accent
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.jost(.subheadline, .regular))
            .foregroundStyle(tint)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct Chip: View {
    let title: String
    var icon: String? = nil
    var selected: Bool
    var tint: Color = Theme.ink
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.caption) }
                Text(title).font(.jost(.footnote, selected ? .medium : .regular))
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .foregroundStyle(selected ? Theme.paper : Theme.ink)
            .background {
                Capsule().fill(selected ? tint : Color.clear)
                Capsule().strokeBorder(selected ? tint : Theme.ruleStrong, lineWidth: 0.75)
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct Badge: View {
    let text: String
    var icon: String? = nil
    var tint: Color = Theme.accent
    var body: some View {
        HStack(spacing: 3) {
            if let icon { Image(systemName: icon).font(.system(size: 9, weight: .semibold)) }
            Text(text.uppercased()).font(.custom(BrandFont.medium, size: 10, relativeTo: .caption2)).tracking(0.8)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(tint.opacity(0.6), lineWidth: 0.75))
    }
}

// MARK: - Section scaffolding

struct SectionBlock<Content: View>: View {
    let kicker: String
    var title: String? = nil
    var trailing: AnyView? = nil
    @ViewBuilder let content: Content
    // room to breathe, and it grows a little with the text size so big text never feels cramped
    @ScaledMetric(relativeTo: .body) private var gap: CGFloat = 16
    @ScaledMetric(relativeTo: .body) private var edge: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 6) {
                    Kicker(kicker)
                    if let title {
                        Text(title).font(.serif(.title2)).foregroundStyle(Theme.ink)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
                Spacer(minLength: 8)
                if let trailing { trailing }
            }
            content
        }
        .padding(.horizontal, 22)
        .padding(.vertical, edge)
    }
}

extension View {
    func paperBackground() -> some View {
        background(Theme.paper.ignoresSafeArea())
    }

    /// Restrained motion that turns itself off when Reduce Motion is on.
    func calmAnimation<V: Equatable>(_ value: V, reduce: Bool) -> some View {
        animation(reduce ? nil : .easeOut(duration: 0.22), value: value)
    }
}

extension Animation {
    /// The app's one motion curve: short and quiet.
    static let calm = Animation.easeOut(duration: 0.22)
}
