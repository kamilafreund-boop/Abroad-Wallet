import SwiftUI
import UIKit

// Crisp and editorial: white paper and navy-black ink in light mode, deep navy in dark mode,
// Klein Blue for accents, a rose wash with rose text for warm highlights, hairline rules
// instead of borders, a serif for headings and numbers (New York) and a grotesk for body
// text (SF Pro). Both palettes are designed, not inverted, and every text colour below
// meets WCAG AA on its background.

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
    static let paper = Color.dynamic(0xFFFFFF, 0x0A0F1E)          // background
    static let paperRaised = Color.dynamic(0xF4F5F7, 0x121A2E)    // sections
    static let paperSunk = Color.dynamic(0xECEEF2, 0x070B16)
    static let ink = Color.dynamic(0x0B1533, 0xEEF0F6)            // text (navy-black)
    static let inkSoft = Color.dynamic(0x5B6275, 0xA3AABC)        // secondary text
    static let inkFaint = Color.dynamic(0x656C80, 0x8D94A8)
    static let rule = Color.dynamic(0xE3E6EC, 0x222A40)           // lines
    static let ruleStrong = Color.dynamic(0xC5CBD6, 0x39425C)
    static let accent = Color.dynamic(0x002FA7, 0x8EA6FF)         // Klein Blue
    static let accentFill = Color.dynamic(0x002FA7, 0x5B7CFF)
    static let roseWash = Color.dynamic(0xF6E3E1, 0x3A2229)
    static let rose = Color.dynamic(0x8A3446, 0xF0A9B6)           // rose text; also warnings
    static let positive = Color.dynamic(0x3B6532, 0x93C287)
    static let onAccent = Color.dynamic(0xFFFFFF, 0x0A0F1E)
}

// MARK: - Type

extension Font {
    static func serif(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif, weight: weight)
    }
    static let kicker = Font.system(.caption2, design: .default, weight: .semibold)
    static let numeral = Font.system(.largeTitle, design: .serif, weight: .regular)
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
            .tracking(1.6)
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
            .font(.system(.subheadline, weight: .semibold))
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
            .font(.system(.subheadline, weight: .medium))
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
                Text(title).font(.system(.footnote, weight: selected ? .semibold : .regular))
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
            Text(text.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.8)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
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
        .padding(.horizontal, 20)
        .padding(.vertical, 22)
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
