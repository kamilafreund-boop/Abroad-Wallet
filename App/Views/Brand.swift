import SwiftUI

// "Ink and type" brand pieces. These are additions only: they sit beside or behind things
// that already exist and never replace them.

// MARK: - Guilloche rosette

/// Twelve fine ellipses rotated in 15° steps inside two thin rings, like the pattern on a
/// banknote. Decorative only; sits behind a figure without moving it.
struct GuillocheRosette: View {
    var size: CGFloat
    var color: Color = Theme.ink

    var body: some View {
        Canvas { ctx, canvas in
            let c = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
            let w = size * 0.92, h = size * 0.34
            let stroke = StrokeStyle(lineWidth: 0.5)
            for i in 0..<12 {
                let ellipse = Path(ellipseIn: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
                let t = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: .pi / 12 * CGFloat(i))
                ctx.stroke(ellipse.applying(t), with: .color(color.opacity(0.2)), style: stroke)
            }
            for r in [size * 0.48, size * 0.5] {
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                           with: .color(color.opacity(0.2)), style: stroke)
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Week dots

/// One small dot per week of the semester: past weeks filled, future weeks outlined, this week circled.
struct WeekDots: View {
    let current: Int      // 1-based; 0 before the semester starts
    let total: Int
    @ScaledMetric(relativeTo: .caption2) private var dot: CGFloat = 5

    var body: some View {
        if total > 0 {
            // takes whatever width the line above leaves and shrinks the dots to fit, so it never
            // pushes the figures beside it
            GeometryReader { geo in
                let d = max(2, min(dot, geo.size.width / (CGFloat(total) * 1.8)))
                HStack(spacing: d * 0.8) {
                    ForEach(1...total, id: \.self) { week in
                        ZStack {
                            if week < current {
                                Circle().fill(Theme.ink)
                            } else {
                                Circle().strokeBorder(Theme.rule, lineWidth: 1)
                            }
                            if week == current {
                                Circle().fill(Theme.ink).frame(width: d * 0.6, height: d * 0.6)
                                Circle().strokeBorder(Theme.ink, lineWidth: 1).frame(width: d * 1.8, height: d * 1.8)
                            }
                        }
                        .frame(width: d, height: d)
                    }
                }
                .frame(height: geo.size.height)
            }
            .frame(height: dot * 2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(current > 0 ? "Week \(min(current, total)) of \(total)" : "\(total) weeks")
        }
    }
}

// MARK: - Stamps

/// A rubber-stamp mark: a double ring, a small capitals line on top and one italic word.
/// Tilted by a small angle that comes from `seed`, so the same item always lands the same way.
struct StampView: View {
    enum Style { case ink, red }

    let top: String
    let word: String
    var style: Style = .ink
    var seed: String = ""
    var size: CGFloat = 40

    private var color: Color { style == .ink ? Theme.accent : Theme.rose }

    /// -10°…+8°, stable for a given seed.
    private var angle: Double {
        let h = seed.unicodeScalars.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1.value) }
        return -10 + Double(h % 1801) / 100
    }

    var body: some View {
        let r = size / 2
        ZStack {
            Circle().strokeBorder(color, lineWidth: max(1, r * 0.07))
            Circle().stroke(color, lineWidth: 0.5).frame(width: size * 0.85, height: size * 0.85)
            VStack(spacing: 0) {
                Text(top.uppercased())
                    .font(.custom(BrandFont.caps, fixedSize: max(5, size * 0.13)))
                    .tracking(size * 0.02)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(word)
                    .font(.custom(BrandFont.stamp, fixedSize: max(8, size * 0.3)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            }
            .foregroundStyle(color)
            .padding(.horizontal, size * 0.14)
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(angle))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(top.capitalized) stamp: \(word)")
    }
}
