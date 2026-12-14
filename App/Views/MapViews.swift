import SwiftUI

/// Simple equirectangular projection, good enough at city scale.
struct Projection {
    let minLat: Double, maxLat: Double, minLon: Double, maxLon: Double
    let size: CGSize
    let inset: CGFloat

    init(points: [(Double, Double)], size: CGSize, inset: CGFloat = 22) {
        var a = points.map(\.0).min() ?? 0, b = points.map(\.0).max() ?? 0
        var c = points.map(\.1).min() ?? 0, d = points.map(\.1).max() ?? 0
        if b - a < 0.004 { a -= 0.004; b += 0.004 }
        if d - c < 0.004 { c -= 0.004; d += 0.004 }
        // keep the aspect ratio true to the ground
        let midLat = (a + b) / 2
        let kx = cos(midLat * .pi / 180)
        let w = (d - c) * kx, h = b - a
        let boxW = Double(size.width - inset * 2), boxH = Double(size.height - inset * 2)
        if w / h > boxW / boxH {
            let need = w * boxH / boxW
            a = midLat - need / 2; b = midLat + need / 2
        } else {
            let need = h * boxW / boxH / kx
            let midLon = (c + d) / 2
            c = midLon - need / 2; d = midLon + need / 2
        }
        minLat = a; maxLat = b; minLon = c; maxLon = d
        self.size = size
        self.inset = inset
    }

    func point(_ lat: Double, _ lon: Double) -> CGPoint {
        let x = inset + CGFloat((lon - minLon) / (maxLon - minLon)) * (size.width - inset * 2)
        let y = inset + CGFloat((maxLat - lat) / (maxLat - minLat)) * (size.height - inset * 2)
        return CGPoint(x: x, y: y)
    }
}

/// A drawn city map with numbered pins, neighbourhood names and the home base.
struct CityMapView: View {
    let city: CityData
    let places: [Place]
    let home: (lat: Double, lon: Double)
    var explored: Set<Int> = []
    var onTap: (Place) -> Void

    var body: some View {
        GeometryReader { geo in
            let pts = places.map { ($0.lat, $0.lon) } + [(home.lat, home.lon)]
            // the bottom strip is kept for the legend and the credit
            let proj = Projection(points: pts, size: CGSize(width: geo.size.width, height: max(60, geo.size.height - 20)))
            ZStack(alignment: .topLeading) {
                Canvas { ctx, size in
                    ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.paperRaised))
                    // faint street-grid hairlines
                    for i in stride(from: 0, through: size.width, by: 28) {
                        var p = Path(); p.move(to: CGPoint(x: i, y: 0)); p.addLine(to: CGPoint(x: i, y: size.height))
                        ctx.stroke(p, with: .color(Theme.rule.opacity(0.45)), lineWidth: 0.5)
                    }
                    for j in stride(from: 0, through: size.height, by: 28) {
                        var p = Path(); p.move(to: CGPoint(x: 0, y: j)); p.addLine(to: CGPoint(x: size.width, y: j))
                        ctx.stroke(p, with: .color(Theme.rule.opacity(0.45)), lineWidth: 0.5)
                    }
                    // neighbourhood names sit under the pins and never on them, on each other or on the legend
                    var taken: [CGRect] = places.map { p in
                        let q = proj.point(p.lat, p.lon)
                        return CGRect(x: q.x - 11, y: q.y - 11, width: 22, height: 22)
                    }
                    taken.append(CGRect(x: 0, y: size.height - 24, width: size.width, height: 24))
                    let hb = proj.point(home.lat, home.lon)
                    taken.append(CGRect(x: hb.x - 6, y: hb.y - 6, width: 12, height: 12))
                    let order = city.areas.indices.sorted { a, b in
                        let ea = explored.contains(a), eb = explored.contains(b)
                        return ea != eb ? ea : city.areas[a].c > city.areas[b].c
                    }
                    let bounds = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
                    for i in order {
                        let a = city.areas[i]
                        let pt = proj.point(a.y, a.x)
                        let text = ctx.resolve(Text(a.n).font(.system(size: 9, weight: .medium)).foregroundColor(explored.contains(i) ? Theme.accent : Theme.inkFaint))
                        let sz = text.measure(in: CGSize(width: 160, height: 20))
                        let box = CGRect(x: pt.x - sz.width / 2 - 2, y: pt.y - sz.height / 2 - 1, width: sz.width + 4, height: sz.height + 2)
                        guard bounds.contains(box), !taken.contains(where: { $0.intersects(box) }) else { continue }
                        taken.append(box)
                        ctx.draw(text, at: pt)
                    }
                    let h = proj.point(home.lat, home.lon)
                    ctx.fill(Path(CGRect(x: h.x - 4, y: h.y - 4, width: 8, height: 8)), with: .color(Theme.ink))
                }
                ForEach(Array(places.enumerated().reversed()), id: \.element.id) { i, p in
                    let pt = proj.point(p.lat, p.lon)
                    Button { onTap(p) } label: {
                        Text("\(i + 1)")
                            .font(.system(size: 10, weight: .bold).monospacedDigit())
                            .foregroundStyle(Theme.paper)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(p.category.color))
                            .overlay(Circle().strokeBorder(Theme.paper, lineWidth: 1))
                            .frame(width: 30, height: 30)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .position(pt)
                    .accessibilityLabel("\(i + 1). \(p.name), \(p.kind)")
                }
            }
        }
        .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 0.5))
        .overlay(alignment: .bottomLeading) {
            HStack(spacing: 4) {
                Rectangle().fill(Theme.ink).frame(width: 7, height: 7)
                Text("Home base").font(.caption2).foregroundStyle(Theme.inkSoft)
            }
            .padding(6)
            .accessibilityHidden(true)
        }
        .overlay(alignment: .bottomTrailing) {
            Text("© OpenStreetMap contributors").font(.system(size: 9)).foregroundStyle(Theme.inkSoft).padding(6)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Map of \(places.count) places. The same places are listed below in order.")
    }
}

/// The explored map: a drawn dot map of the city's neighbourhoods; visited areas fill in.
struct ExploredMapView: View {
    let city: CityData
    let explored: Set<Int>
    let home: (lat: Double, lon: Double)
    var highlight: Int?

    var body: some View {
        GeometryReader { geo in
            let pts = city.areas.map { ($0.y, $0.x) }
            let proj = Projection(points: pts.isEmpty ? [(home.lat, home.lon)] : pts, size: geo.size, inset: 30)
            Canvas { ctx, size in
                let maxC = Double(city.areas.map(\.c).max() ?? 1)
                for (i, a) in city.areas.enumerated() {
                    let pt = proj.point(a.y, a.x)
                    let r = CGFloat(5 + 9 * sqrt(Double(a.c) / maxC))
                    let rect = CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)
                    if explored.contains(i) {
                        ctx.fill(Path(ellipseIn: rect), with: .color(Theme.accentFill))
                    } else {
                        ctx.stroke(Path(ellipseIn: rect), with: .color(i == highlight ? Theme.ink : Theme.ruleStrong), style: StrokeStyle(lineWidth: i == highlight ? 1.5 : 0.8, dash: i == highlight ? [] : [2, 2]))
                    }
                }
                let h = proj.point(home.lat, home.lon)
                ctx.fill(Path(CGRect(x: h.x - 3.5, y: h.y - 3.5, width: 7, height: 7)), with: .color(Theme.ink))
                // labels last, most important first, and never on top of one another
                var taken: [CGRect] = [CGRect(x: h.x - 5, y: h.y - 5, width: 10, height: 10)]
                let order = city.areas.indices
                    .filter { explored.contains($0) || $0 == highlight || city.areas[$0].c > Int(maxC * 0.5) }
                    .sorted { a, b in
                        let pa = a == highlight ? 2 : explored.contains(a) ? 1 : 0
                        let pb = b == highlight ? 2 : explored.contains(b) ? 1 : 0
                        return pa != pb ? pa > pb : city.areas[a].c > city.areas[b].c
                    }
                for i in order {
                    let a = city.areas[i]
                    let pt = proj.point(a.y, a.x)
                    let r = CGFloat(5 + 9 * sqrt(Double(a.c) / maxC))
                    let t = ctx.resolve(Text(a.n).font(.system(size: 9, weight: explored.contains(i) || i == highlight ? .semibold : .regular))
                        .foregroundColor(explored.contains(i) || i == highlight ? Theme.ink : Theme.inkSoft))
                    let sz = t.measure(in: CGSize(width: 160, height: 20))
                    let box = CGRect(x: pt.x - sz.width / 2 - 2, y: pt.y + r + 1, width: sz.width + 4, height: sz.height + 2)
                    if taken.contains(where: { $0.intersects(box) }) || !CGRect(origin: .zero, size: size).contains(box) { continue }
                    taken.append(box)
                    ctx.draw(t, at: CGPoint(x: pt.x, y: box.midY))
                }
            }
        }
        .background(Theme.paperRaised)
        .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 0.5))
        .accessibilityElement()
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let done = explored.sorted().compactMap { city.areaName($0) }
        let notYet = city.areas.indices.filter { !explored.contains($0) }.compactMap { city.areaName($0) }
        return "Neighbourhood map. Explored \(done.count) of \(city.areas.count): \(done.joined(separator: ", ")). Not yet: \(notYet.prefix(12).joined(separator: ", "))."
    }
}
