import SwiftUI

// MARK: - Top bar: city, week line, money left this week (always visible)

struct TopBar: View {
    let ctx: Ctx
    var onMoney: () -> Void
    var onYou: () -> Void
    var onMenu: () -> Void
    /// On Plan: week dots under the week line and a rosette behind the weekly figure.
    var planMarks: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(ctx.city?.name ?? ctx.cities.entry(ctx.store.cityId)?.name ?? "Semester Wallet")
                    .font(.serif(.title2, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                // a wide amount ("HUF 12,568") leaves less room: break at the dot rather than cut a word
                ViewThatFits(in: .horizontal) {
                    Text(ctx.budget.weekLine).lineLimit(1)
                    Text(ctx.budget.weekLine.replacingOccurrences(of: " · ", with: "\n")).lineLimit(2)
                }
                .font(.caption)
                .foregroundStyle(Theme.inkSoft)
                if planMarks {
                    WeekDots(current: ctx.budget.weekNumber, total: ctx.budget.weekCount)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 4)
            Button(action: onMoney) {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(ctx.leftLabel)
                        .font(.serif(.title3, weight: .medium))
                        .monospacedDigit()
                        .fixedSize()
                        .foregroundStyle(ctx.budget.left < 0 ? Theme.rose : Theme.ink)
                    Text(ctx.budget.left < 0 ? "over this week" : "left this week")
                        .font(.caption2)
                        .foregroundStyle(Theme.inkSoft)
                        .fixedSize()
                }
                .frame(minHeight: 44)
                .background { if planMarks { GuillocheRosette(size: 64) } }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(ctx.leftLabel) \(ctx.budget.left < 0 ? "over" : "left") this week. Opens Money.")
            Button(action: onMenu) {
                VStack(spacing: 3) {
                    Image(systemName: "square.grid.2x2").font(.system(size: 17))
                    Text("Menu").font(.caption2).fixedSize()
                }
                .foregroundStyle(Theme.ink)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Menu: every feature")
            Button(action: onYou) {
                let me = ctx.store.data.me
                Avatar(name: me?.name ?? "", photo: me?.photo, size: 30)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("You: profile and settings")
        }
        .padding(.leading, 22)
        .padding(.trailing, 8)
        .padding(.vertical, 10)
        // the bar is chrome, like iOS's own bars: it grows a step with the text, then holds
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .background(Theme.paper)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

// MARK: - Tab bar, in thumb reach

enum AppTab: String, CaseIterable, Identifiable {
    case plan, discover, groups, money
    var id: String { rawValue }
    var title: String {
        switch self {
        case .plan: return "Plan"
        case .discover: return "Explore"
        case .groups: return "Groups"
        case .money: return "Money"
        }
    }
    /// Line icons drawn for the app (Assets › TabIcons), vector and tinted like text.
    var icon: String { "tab-\(rawValue)" }
}

struct TabBar: View {
    @Binding var tab: AppTab
    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 0) {
                ForEach(AppTab.allCases) { t in
                    let on = t == tab
                    let news = t == .groups && Groups.shared.unseen > 0
                    Button {
                        tab = t
                    } label: {
                        VStack(spacing: 4) {
                            Rectangle().fill(on ? Theme.accentFill : Color.clear).frame(width: 18, height: 1.5)
                            Image(t.icon)
                                .resizable()
                                .renderingMode(.template)
                                .scaledToFit()
                                .frame(width: 22, height: 22)
                                .overlay(alignment: .topTrailing) {
                                    if news { Circle().fill(Theme.rose).frame(width: 8, height: 8).offset(x: 5, y: -2) }
                                }
                                .accessibilityHidden(true)
                            Text(t.title).font(.system(.caption, weight: on ? .semibold : .regular)).tracking(0.3)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(on ? Theme.ink : Theme.inkSoft)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t.title)
                    .accessibilityValue(news ? "New from friends" : "")
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                }
            }
            .padding(.bottom, 2)
        }
        .background(Theme.paper.ignoresSafeArea(edges: .bottom))
    }
}

// MARK: - Place row

struct PlaceRow: View {
    let place: Place
    let ctx: Ctx
    var number: Int? = nil
    var reason: String? = nil
    var match: Int? = nil
    var extra: String? = nil
    var extraTint: Color = Theme.accent
    var group = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack(alignment: .topLeading) {
                CategoryTile(category: place.category, size: 44)
                if let number {
                    Text("\(number)")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(Theme.paper)
                        .frame(minWidth: 17, minHeight: 17)
                        .background(Circle().fill(place.category.color))
                        .offset(x: -6, y: -6)
                        .accessibilityHidden(true)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(place.name)
                        .font(.serif(.headline, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    if let match {
                        Text("\(match)%")
                            .font(.serif(.caption).monospacedDigit())
                            .foregroundStyle(Theme.accent)
                            .accessibilityLabel("\(match) percent match")
                    }
                }
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
                if let label = place.buzzLabel {
                    Label(label, systemImage: place.viral ? "sparkles" : "graduationcap")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.accent)
                }
                if let reason {
                    Text(reason)
                        .font(.footnote.italic())
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 1)
                }
                badges
            }
        }
        .padding(.vertical, 15)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        var bits = [place.kind.prefix(1).uppercased() + place.kind.dropFirst()]
        if let a = ctx.areaName(place) { bits.append(a) }
        bits.append(Geo.walkLabel(ctx.walk(place)))
        return bits.joined(separator: " · ")
    }

    private var detail: String {
        var bits: [String] = []
        bits.append(place.free ? "Free" : "\(ctx.spendText(place, group: group)) · \(ctx.tier(place))")
        let s = ctx.openState(place)
        if case .unknown = s {} else { bits.append(Hours.label(s, short: true)) }
        return bits.joined(separator: " · ")
    }

    @ViewBuilder private var badges: some View {
        let spot = ctx.store.isYourSpot(place.id)
        let saved = ctx.store.isSaved(place.id)
        if place.wellKnown || spot || saved || extra != nil {
            HStack(spacing: 6) {
                if spot { Badge(text: "Your spot", icon: "star.fill", tint: Theme.accent) }
                if place.wellKnown { Badge(text: "Well known", tint: Theme.inkSoft) }
                if saved { Badge(text: "Saved", icon: "bookmark.fill", tint: Theme.inkSoft) }
                if let extra { Badge(text: extra, tint: extraTint) }
            }
            .padding(.top, 3)
        }
    }
}

// MARK: - Bits

struct ProgressDots: View {
    let filled: Int
    var total = 3
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<total, id: \.self) { i in
                Circle()
                    .fill(i < filled ? Theme.accentFill : Color.clear)
                    .overlay(Circle().strokeBorder(i < filled ? Theme.accentFill : Theme.ruleStrong, lineWidth: 1))
                    .frame(width: 8, height: 8)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(min(filled, total)) of \(total) visits towards Your spot")
    }
}

/// A pen-and-ink drawing from the asset catalogue (Assets › Art), drawn in the current ink colour
/// so it suits the paper and the dark theme alike. Purely decorative, so VoiceOver skips it.
struct InkArt: View {
    let name: String
    var opacity: Double = 1
    var body: some View {
        Image(name)
            .resizable()
            .renderingMode(.template)
            .interpolation(.high)
            .scaledToFit()
            .foregroundStyle(Theme.ink.opacity(opacity))
            .accessibilityHidden(true)
    }
    static func exists(_ name: String) -> Bool { UIImage(named: name) != nil }
}

struct EmptyNote: View {
    let title: String
    var detail: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.serif(.body)).foregroundStyle(Theme.ink)
            if let detail { Text(detail).font(.footnote).foregroundStyle(Theme.inkSoft) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
    }
}

struct OSMCredit: View {
    var body: some View {
        Link(destination: URL(string: "https://www.openstreetmap.org/copyright")!) {
            Text("Places © OpenStreetMap contributors")
                .font(.caption2)
                .foregroundStyle(Theme.inkSoft)
                .underline(false)
                .frame(minHeight: 32)
        }
        .accessibilityLabel("Place data copyright OpenStreetMap contributors. Opens the licence.")
    }
}

struct MomentBanner: View {
    let moment: Moment
    var body: some View {
        HStack(spacing: 12) {
            Rectangle().fill(Theme.accentFill).frame(width: 2)
            VStack(alignment: .leading, spacing: 2) {
                Kicker(moment.kicker, color: Theme.accent)
                Text(moment.title).font(.serif(.body)).foregroundStyle(Theme.ink)
            }
            Spacer()
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .background(Theme.paperRaised)
        .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 0.5))
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
    }
}

struct SampleBanner: View {
    var onClear: () -> Void
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Kicker("Sample semester", color: Theme.rose)
                Text("Make-believe, to show how it fits together")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            Button(action: onClear) {
                Text("Start with my own")
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(Theme.rose)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 44)
                    .overlay(Rectangle().strokeBorder(Theme.rose, lineWidth: 0.75).padding(.vertical, 6))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 4)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .background(Theme.roseWash)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

// MARK: - Drawn, muted placeholder art for sample memories (no stock photos)

struct PlaceholderArt: View {
    let variant: Int
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let paper = Theme.paperRaised
            let ink = Theme.inkSoft
            let sun = Theme.roseWash
            let soft = Theme.paperSunk
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(paper))
            switch variant % 4 {
            case 0: // sun going down over rooftops
                let horizon = h * 0.68
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.56, y: horizon - h * 0.30, width: h * 0.34, height: h * 0.34)), with: .color(sun.opacity(0.85)))
                var roofs = Path()
                roofs.move(to: CGPoint(x: 0, y: h))
                let xs: [CGFloat] = [0, 0.08, 0.16, 0.22, 0.3, 0.38, 0.46, 0.52, 0.6, 0.7, 0.78, 0.86, 0.94, 1]
                let ys: [CGFloat] = [0.70, 0.62, 0.66, 0.55, 0.60, 0.50, 0.58, 0.64, 0.57, 0.63, 0.53, 0.60, 0.66, 0.62]
                for (x, y) in zip(xs, ys) { roofs.addLine(to: CGPoint(x: x * w, y: y * h)); roofs.addLine(to: CGPoint(x: x * w + w * 0.06, y: y * h)) }
                roofs.addLine(to: CGPoint(x: w, y: h))
                roofs.closeSubpath()
                ctx.fill(roofs, with: .color(soft))
                ctx.stroke(roofs, with: .color(ink.opacity(0.6)), lineWidth: 0.8)
                var dome = Path()
                dome.addArc(center: CGPoint(x: w * 0.34, y: h * 0.5), radius: h * 0.07, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                ctx.stroke(dome, with: .color(ink.opacity(0.7)), lineWidth: 0.8)
            case 1: // a table for a few, seen from above
                for (i, r) in [0.30, 0.22].enumerated() {
                    let rr = h * r
                    let rect = CGRect(x: w / 2 - rr, y: h / 2 - rr, width: rr * 2, height: rr * 2)
                    if i == 0 { ctx.fill(Path(ellipseIn: rect), with: .color(soft)) }
                    ctx.stroke(Path(ellipseIn: rect), with: .color(ink.opacity(0.55)), lineWidth: 0.8)
                }
                for k in 0..<4 {
                    let a = Double(k) * .pi / 2 + .pi / 4
                    let c = CGPoint(x: w / 2 + cos(a) * h * 0.2, y: h / 2 + sin(a) * h * 0.2)
                    ctx.stroke(Path(ellipseIn: CGRect(x: c.x - 9, y: c.y - 9, width: 18, height: 18)), with: .color(ink.opacity(0.7)), lineWidth: 0.8)
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10)), with: .color(sun.opacity(0.8)))
                }
            case 2: // arches
                let n = 5
                for i in 0..<n {
                    let x = w * (0.1 + 0.8 * CGFloat(i) / CGFloat(n))
                    let aw = w * 0.8 / CGFloat(n) * 0.72
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: h * 0.85))
                    p.addLine(to: CGPoint(x: x, y: h * 0.45))
                    p.addArc(center: CGPoint(x: x + aw / 2, y: h * 0.45), radius: aw / 2, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                    p.addLine(to: CGPoint(x: x + aw, y: h * 0.85))
                    ctx.fill(p, with: .color(i == 2 ? sun.opacity(0.5) : soft))
                    ctx.stroke(p, with: .color(ink.opacity(0.6)), lineWidth: 0.8)
                }
            default: // sea and a low sun
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.4, y: h * 0.22, width: h * 0.26, height: h * 0.26)), with: .color(sun.opacity(0.85)))
                for i in 0..<6 {
                    var line = Path()
                    let y = h * (0.55 + CGFloat(i) * 0.07)
                    line.move(to: CGPoint(x: w * 0.08, y: y))
                    line.addLine(to: CGPoint(x: w * 0.92, y: y))
                    ctx.stroke(line, with: .color(ink.opacity(0.5 - Double(i) * 0.06)), lineWidth: 0.8)
                }
            }
        }
        .accessibilityLabel("Drawn illustration")
    }
}

struct PhotoOrArt: View {
    let entry: JournalEntry
    var body: some View {
        Group {
            if let name = entry.photo, let img = PhotoStore.image(name) {
                Image(uiImage: img).resizable().scaledToFill()
                    .accessibilityLabel("Photo for this memory")
            } else {
                PlaceholderArt(variant: entry.art ?? abs(entry.id.hashValue) % 4)
            }
        }
        .clipped()
    }
}

// MARK: - Simple flow layout for chips

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > width && x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
        return CGSize(width: width, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX && x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}

struct SheetHeader: View {
    let kicker: String
    let title: String
    var onClose: () -> Void
    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Kicker(kicker)
                Text(title).font(.serif(.title2)).foregroundStyle(Theme.ink)
            }
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.inkSoft)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .padding(.top, 14)
    }
}
