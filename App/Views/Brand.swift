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

// MARK: - Welcome banknote

/// The rosette at full size: many fine ellipses around an open centre, so a figure inside stays easy to read.
/// `spread` fans the ellipses out from a single line, like the pattern being engraved.
private struct RosetteLines: Shape {
    var spread: CGFloat
    var count = 36
    var animatableData: CGFloat {
        get { spread }
        set { spread = newValue }
    }
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let w = side * 0.95, h = side * 0.47
        var path = Path()
        for i in 0..<count {
            let turn = CGAffineTransform(translationX: rect.midX, y: rect.midY)
                .rotated(by: .pi / CGFloat(count) * CGFloat(i) * spread)
            path.addEllipse(in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), transform: turn)
        }
        return path
    }
}

struct BanknoteRosette: View {
    var open: Bool

    var body: some View {
        ZStack {
            RosetteLines(spread: open ? 1 : 0).stroke(Theme.accent.opacity(0.34), lineWidth: 0.6)
            Circle().trim(from: 0, to: open ? 1 : 0).stroke(Theme.accent.opacity(0.6), lineWidth: 1)
                .rotationEffect(.degrees(-90))
            Circle().trim(from: 0, to: open ? 1 : 0).stroke(Theme.accent.opacity(0.4), lineWidth: 0.5)
                .rotationEffect(.degrees(-90))
                .padding(4)
        }
        .padding(1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The rosette with something of yours printed in the middle: a city's name, or what a week comes to.
/// The words are part of the picture (they don't grow with the text size), so whoever shows it also says
/// the same thing in ordinary text beside it. It opens when it appears, or is simply there with Reduce Motion.
struct RosetteFigure: View {
    let title: String
    let caption: String
    var side: CGFloat = 210
    var faint = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false

    var body: some View {
        BanknoteRosette(open: open)
            .opacity(faint ? 0.45 : 1)
            .overlay {
                VStack(spacing: 0) {
                    Text(title)
                        .font(.custom(BrandFont.medium, fixedSize: side * 0.15))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .contentTransition(.numericText())
                    Text(caption).font(.custom(BrandFont.regular, fixedSize: max(12, side * 0.06))).lineLimit(1).minimumScaleFactor(0.7)
                }
                .foregroundStyle(faint ? Theme.inkSoft : Theme.ink)
                .frame(width: side * 0.41)
            }
            .frame(width: side, height: side)
            .calmAnimation(title, reduce: reduceMotion)
            .accessibilityHidden(true)
            .onAppear {
                if reduceMotion { open = true } else { withAnimation(.easeOut(duration: 0.9)) { open = true } }
            }
    }
}

/// The welcome picture: an example week, printed like a banknote. It draws itself once, then stays still;
/// with Reduce Motion it's simply there. VoiceOver reads it as one described picture.
struct WelcomeBanknote: View {
    let width: CGFloat
    let height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false
    @State private var figure = 0

    var body: some View {
        // the city is as wide as the screen; the rosette takes the height that's left and sinks a little behind it
        // (on the smallest phones there's only room for the rosette)
        let hasCity = height >= 260
        let city = hasCity ? min(width * 0.365, height * 0.42) : 0
        let side = min(width * 0.76, height - city * 0.55)
        ZStack(alignment: .bottom) {
            BanknoteRosette(open: open)
                .frame(width: side, height: side)
                // fades out behind the rooftops so the two engravings don't tangle
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.66), .init(color: hasCity ? .clear : .black, location: 0.9)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay {
                    VStack(spacing: 0) {
                        Text("€\(figure)")
                            .font(.custom(BrandFont.medium, fixedSize: side * 0.165))
                            .monospacedDigit()
                            .tracking(-1)
                            .contentTransition(.numericText(value: Double(figure)))
                        Text("left this week")
                            .font(.custom(BrandFont.regular, fixedSize: max(11, side * 0.055)))
                    }
                    .foregroundStyle(Theme.ink)
                }
                .frame(maxHeight: .infinity, alignment: .top)
            if hasCity {
                InkArt(name: "cover-madrid")
                    .frame(width: width, height: city)
                    .opacity(open ? 1 : 0)
            }
        }
        .frame(width: width, height: side + city * 0.55)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example: 142 euros left to spend this week in Madrid")
        .accessibilityAddTraits(.isImage)
        .task {
            guard !open else { return }
            if reduceMotion { open = true; figure = 142; return }
            try? await Task.sleep(for: .milliseconds(150))
            withAnimation(.easeInOut(duration: 1.5)) { open = true }
            try? await Task.sleep(for: .milliseconds(500))
            withAnimation(.easeOut(duration: 0.9)) { figure = 142 }
        }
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
