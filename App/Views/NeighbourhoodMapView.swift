import SwiftUI
import MapKit
import CoreLocation

/// Explore › Map: the city on a real street map, each neighbourhood shaded by its vibe. Tap one to see what it's
/// like and its best places. The streets come from Apple Maps; the shapes, vibes and places are worked out on the
/// phone from the bundled place data (see Neighbourhoods.swift).
struct NeighbourhoodMapView: View {
    let city: CityData
    let home: (lat: Double, lon: Double)
    let explored: Set<Int>
    /// Shows a neighbourhood's places in Browse.
    var onBrowse: (Int) -> Void

    @Environment(\.openPlace) private var openPlace
    @State private var whereabouts = Whereabouts.shared
    @State private var position: MapCameraPosition = .automatic
    @State private var selected: Int?
    @State private var vibe: Vibe?
    @State private var distance: Double = 20_000
    @State private var showList = false
    @State private var here: Int?
    @State private var asked = false
    @State private var note: String?

    private var map: NeighbourhoodMap { NeighbourhoodMap.of(city) }

    var body: some View {
        let map = self.map
        VStack(spacing: 0) {
            vibeBar(map)
            Hairline()
            if showList {
                list(map)
            } else {
                ZStack(alignment: .bottom) {
                    mapView(map)
                    if let n = map.neighbourhoods.first(where: { $0.id == selected }) {
                        card(n)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        hint
                    }
                }
            }
        }
        .task(id: city.id) {
            selected = nil
            vibe = nil
            here = nil
            position = .region(startRegion(map))
            // already allowed (for example by "Learn from where I go"): find which neighbourhood they're in, quietly
            if whereabouts.allowed { whereabouts.locate() }
        }
        .onChange(of: whereabouts.location) { _, loc in arrived(loc, map) }
        .onChange(of: whereabouts.status) { _, s in
            if asked && (s == .denied || s == .restricted) { note = "Location is off for Semester Wallet. You can turn it on in Settings." }
        }
    }

    // MARK: the map

    private func mapView(_ map: NeighbourhoodMap) -> some View {
        MapReader { proxy in
            Map(position: $position, bounds: bounds(map), interactionModes: [.pan, .zoom]) {
                ForEach(map.neighbourhoods) { n in
                    let lit = vibe == nil || n.vibe == vibe || n.id == selected
                    MapPolygon(coordinates: n.outline)
                        .foregroundStyle(n.vibe.color.opacity(n.id == selected ? 0.42 : lit ? 0.27 : 0.04))
                        .stroke(n.vibe.color.opacity(n.id == selected ? 1 : lit ? 0.85 : 0.2), lineWidth: n.id == selected ? 2.5 : 1)
                }
                ForEach(labelled(map)) { n in
                    Annotation(n.name, coordinate: n.label, anchor: .center) {
                        Text(n.name)
                            .font(.system(size: 11, weight: n.id == selected || n.id == here ? .bold : .semibold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.paper.opacity(0.86)))
                            .allowsHitTesting(false)
                    }
                    .annotationTitles(.hidden)
                }
                if let n = map.neighbourhoods.first(where: { $0.id == selected }) {
                    ForEach(n.places.prefix(6)) { p in
                        Annotation(p.name, coordinate: CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon), anchor: .center) {
                            Button { openPlace(p) } label: {
                                Image(systemName: p.category.icon)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Theme.paper)
                                    .frame(width: 24, height: 24)
                                    .background(Circle().fill(p.category.color))
                                    .overlay(Circle().strokeBorder(Theme.paper, lineWidth: 1.5))
                                    .frame(width: 36, height: 36)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(p.name), \(p.kind)")
                        }
                        .annotationTitles(.hidden)
                    }
                }
                Annotation("Home base", coordinate: CLLocationCoordinate2D(latitude: home.lat, longitude: home.lon), anchor: .center) {
                    Rectangle().fill(Theme.ink).frame(width: 9, height: 9)
                        .overlay(Rectangle().strokeBorder(Theme.paper, lineWidth: 1.5))
                        .allowsHitTesting(false)
                }
                .annotationTitles(.hidden)
                if whereabouts.allowed { UserAnnotation() }
            }
            .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
            .mapControls { }
            .safeAreaPadding(.bottom, selected == nil ? 70 : 218)
            .onMapCameraChange(frequency: .onEnd) { c in distance = c.camera.distance }
            .onTapGesture(coordinateSpace: .local) { point in
                guard let c = proxy.convert(point, from: .local) else { return }
                withAnimation(.calm) { select(map.at(c)?.id, map) }
            }
            .overlay(alignment: .topTrailing) { locateButton.padding(.top, 8).padding(.trailing, 8) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Map of \(city.name)'s neighbourhoods by vibe. The List button shows the same neighbourhoods as a list.")
        }
    }

    /// Names that fit at this zoom: bigger and busier neighbourhoods first, plus the chosen one and the one you're in.
    private func labelled(_ map: NeighbourhoodMap) -> [Neighbourhood] {
        map.neighbourhoods.filter { n in
            if n.id == selected { return false }
            if n.id == here { return true }
            if let vibe, n.vibe != vibe { return false }
            return n.radius >= distance * 0.045
        }
    }

    private func bounds(_ map: NeighbourhoodMap) -> MapCameraBounds {
        let r = map.region
        let span = max((r.maxLat - r.minLat) * 110_540, (r.maxLon - r.minLon) * 111_320 * cos((r.minLat + r.maxLat) / 2 * .pi / 180))
        let region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: (r.minLat + r.maxLat) / 2, longitude: (r.minLon + r.maxLon) / 2),
                                        span: MKCoordinateSpan(latitudeDelta: (r.maxLat - r.minLat) * 1.6, longitudeDelta: (r.maxLon - r.minLon) * 1.6))
        return MapCameraBounds(centerCoordinateBounds: region, minimumDistance: 350, maximumDistance: max(12_000, span * 3.2))
    }

    private func startRegion(_ map: NeighbourhoodMap) -> MKCoordinateRegion {
        if let s = map.start {
            return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: s.lat, longitude: s.lon),
                                      latitudinalMeters: s.radius * 2.1, longitudinalMeters: s.radius * 2.1)
        }
        let r = map.region
        return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: (r.minLat + r.maxLat) / 2, longitude: (r.minLon + r.maxLon) / 2),
                                  span: MKCoordinateSpan(latitudeDelta: (r.maxLat - r.minLat) * 1.05, longitudeDelta: (r.maxLon - r.minLon) * 1.05))
    }

    private func select(_ id: Int?, _ map: NeighbourhoodMap) {
        selected = id
        note = nil
        guard let id, let n = map.neighbourhoods.first(where: { $0.id == id }) else { return }
        // frame it in the part of the map the card leaves free
        let lats = n.outline.map(\.latitude), lons = n.outline.map(\.longitude)
        let center = CLLocationCoordinate2D(latitude: (lats.min()! + lats.max()!) / 2, longitude: (lons.min()! + lons.max()!) / 2)
        position = .region(MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: (lats.max()! - lats.min()!) * 1.9,
                                                                                    longitudeDelta: (lons.max()! - lons.min()!) * 1.9)))
    }

    private func arrived(_ loc: CLLocation?, _ map: NeighbourhoodMap) {
        guard let loc else { return }
        let c = loc.coordinate
        guard map.covers(c) else {
            here = nil
            if asked { note = "You're not in \(city.name) right now, so the map stays here." }
            return
        }
        here = map.at(c)?.id
        withAnimation(.calm) {
            if let here {
                select(here, map)
            } else {
                position = .camera(MapCamera(centerCoordinate: c, distance: 3000))
            }
        }
        if here == nil && asked { note = "You're between neighbourhoods. Tap one nearby to see what it's like." }
    }

    private var locateButton: some View {
        Button {
            asked = true
            note = nil
            whereabouts.locate()
        } label: {
            Group {
                if whereabouts.waiting {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: whereabouts.allowed ? "location.fill" : "location")
                        .font(.system(size: 15, weight: .semibold))
                }
            }
            .foregroundStyle(Theme.ink)
            .frame(width: 40, height: 40)
            .background(Circle().fill(Theme.paper.opacity(0.94)))
            .overlay(Circle().strokeBorder(Theme.rule, lineWidth: 0.75))
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Show where I am")
    }

    // MARK: vibes

    private func vibeBar(_ map: NeighbourhoodMap) -> some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(map.vibes) { v in
                        let on = vibe == v
                        Button {
                            withAnimation(.calm) {
                                vibe = on ? nil : v
                                if let s = selected, let n = map.neighbourhoods.first(where: { $0.id == s }), vibe != nil, n.vibe != vibe { selected = nil }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Circle().fill(on ? Theme.paper : v.color).frame(width: 8, height: 8)
                                Text(v.title).font(.system(.footnote, weight: on ? .semibold : .regular))
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .foregroundStyle(on ? Theme.paper : Theme.ink)
                            .background {
                                Capsule().fill(on ? v.color : Color.clear)
                                Capsule().strokeBorder(on ? v.color : Theme.ruleStrong, lineWidth: 0.75)
                            }
                            .padding(.vertical, 5)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .accessibilityHint(on ? "Shows every neighbourhood again" : "Highlights the \(v.title.lowercased()) neighbourhoods")
                    }
                }
                .padding(.leading, 20)
                .padding(.trailing, 16)
            }
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.9), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
            Button { withAnimation(.calm) { showList.toggle() } } label: {
                Label(showList ? "Map" : "List", systemImage: showList ? "map" : "list.bullet").font(.footnote.weight(.medium))
            }
            .buttonStyle(QuietButtonStyle(tint: Theme.ink))
            .padding(.trailing, 20)
            .padding(.leading, 4)
        }
        .padding(.vertical, 4)
    }

    // MARK: the card

    private func card(_ n: Neighbourhood) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(n.name).font(.system(.title3, design: .serif, weight: .medium)).foregroundStyle(Theme.ink)
                    .lineLimit(1).minimumScaleFactor(0.8)
                if n.id == here { Badge(text: "You're here", tint: Theme.accent) }
            }
            .padding(.trailing, 34)
            HStack(spacing: 6) {
                VibeTag(vibe: n.vibe, strong: true)
                if let also = n.also { VibeTag(vibe: also, strong: false) }
                if explored.contains(n.id) { Badge(text: "Explored", icon: "checkmark", tint: Theme.positive) }
            }
            Text(sentence(n, tagline: false)).font(.footnote).foregroundStyle(Theme.inkSoft).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            MixBar(mix: n.mix)
            if !n.places.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button { onBrowse(n.id) } label: {
                            HStack(spacing: 4) {
                                Text(n.places.count == 1 ? "Its place" : "All \(n.places.count) places")
                                Image(systemName: "arrow.right").font(.caption2.weight(.bold))
                            }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .background(Capsule().fill(Theme.accent))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("See all \(n.places.count) places in \(n.name)")
                        ForEach(n.places.prefix(6)) { p in
                            Button { openPlace(p) } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: p.category.icon).font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(Theme.paper).frame(width: 20, height: 20).background(Circle().fill(p.category.color))
                                    Text(p.name).font(.footnote.weight(.medium)).foregroundStyle(Theme.ink).lineLimit(1)
                                }
                                .padding(.leading, 5).padding(.trailing, 10)
                                .frame(minHeight: 34)
                                .background(Capsule().fill(Theme.paperRaised))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(p.name), \(p.kind)")
                        }
                    }
                }
                .padding(.horizontal, -16)
                .contentMargins(.horizontal, 16, for: .scrollContent)
            }
            // in the card and the hint rather than on the map, where it would cover a neighbourhood's name
            Self.credit.frame(maxWidth: .infinity, alignment: .trailing).padding(.top, -2)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.paper))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.rule, lineWidth: 0.75))
        .overlay(alignment: .topTrailing) {
            Button { withAnimation(.calm) { selected = nil } } label: {
                Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .shadow(color: .black.opacity(0.12), radius: 10, y: 3)
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
    }

    private func sentence(_ n: Neighbourhood, tagline: Bool = true) -> String {
        var parts = tagline ? [n.vibe.tagline] : []
        // the kinds of place that make its vibe first, then whatever else there's most of
        let mine = n.mix.filter { n.vibe.categories.contains($0.category) }
        let rest = n.mix.filter { !n.vibe.categories.contains($0.category) }
        let top = (mine + rest).prefix(3).map { "\($0.count) \(Self.noun($0.category, $0.count))" }
        var line = top.count > 1 ? top.dropLast().joined(separator: ", ") + " and " + top.last! : top.first ?? ""
        if !n.notes.isEmpty { line += (line.isEmpty ? "" : ", ") + n.notes.joined(separator: ", ") }
        if !line.isEmpty { parts.append(line.prefix(1).uppercased() + line.dropFirst() + ".") }
        return parts.joined(separator: " ")
    }

    static func noun(_ c: PlaceCategory, _ n: Int) -> String {
        switch c {
        case .coffee: return n == 1 ? "café" : "cafés"
        case .food: return n == 1 ? "place to eat" : "places to eat"
        case .sweet: return n == 1 ? "sweet spot" : "sweet spots"
        case .bars: return n == 1 ? "bar" : "bars"
        case .clubs: return n == 1 ? "club or music venue" : "clubs and music venues"
        case .culture: return n == 1 ? "museum or sight" : "museums and sights"
        case .outdoors: return n == 1 ? "park or view" : "parks and views"
        case .shops: return n == 1 ? "market or shop" : "markets and shops"
        }
    }

    private static var credit: some View {
        Text("Places © OpenStreetMap contributors").font(.system(size: 9)).foregroundStyle(Theme.inkSoft)
    }

    private var hint: some View {
        VStack(spacing: 3) {
            HStack(spacing: 8) {
                Image(systemName: note == nil ? "hand.tap" : "info.circle").font(.footnote)
                Text(note ?? "Tap a neighbourhood to see what it's like.").font(.footnote).lineLimit(2)
            }
            .foregroundStyle(Theme.ink)
            Self.credit
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.paper.opacity(0.95)))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.rule, lineWidth: 0.75))
        .padding(.bottom, 12)
        .padding(.horizontal, 20)
        .allowsHitTesting(false)
    }

    // MARK: list

    private func list(_ map: NeighbourhoodMap) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(map.vibes.filter { vibe == nil || $0 == vibe }) { v in
                    let hoods = map.neighbourhoods.filter { $0.vibe == v }.sorted { $0.places.count > $1.places.count }
                    HStack(spacing: 6) {
                        Image(systemName: v.icon).font(.caption).foregroundStyle(v.color)
                        Kicker(v.title)
                    }
                    .padding(.top, 18).padding(.bottom, 4)
                    .accessibilityAddTraits(.isHeader)
                    ForEach(hoods) { n in
                        Button {
                            withAnimation(.calm) { showList = false }
                            select(n.id, map)
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                RoundedRectangle(cornerRadius: 3).fill(v.color.opacity(0.75)).frame(width: 6).frame(minHeight: 36)
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(n.name).font(.system(.body, design: .serif, weight: .medium)).foregroundStyle(Theme.ink)
                                        if n.id == here { Badge(text: "You're here", tint: Theme.accent) }
                                        if explored.contains(n.id) { Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(Theme.positive) }
                                    }
                                    Text(sentence(n)).font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.inkFaint).padding(.top, 4)
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Shows it on the map")
                        Hairline()
                    }
                }
                OSMCredit().padding(.vertical, 16)
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
    }
}

/// "Nightlife" in its colour; the strong one filled.
private struct VibeTag: View {
    let vibe: Vibe
    let strong: Bool
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: vibe.icon).font(.system(size: 10, weight: .semibold))
            Text(strong ? vibe.title : "also \(vibe.title.lowercased())").font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(strong ? Theme.paper : vibe.color)
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(Capsule().fill(strong ? vibe.color : Color.clear))
        .overlay(Capsule().strokeBorder(vibe.color.opacity(strong ? 0 : 0.7), lineWidth: 0.75))
    }
}

/// A thin bar showing how a neighbourhood's places split by kind.
private struct MixBar: View {
    let mix: [(category: PlaceCategory, count: Int)]
    var body: some View {
        let total = max(1, mix.reduce(0) { $0 + $1.count })
        GeometryReader { geo in
            HStack(spacing: 1.5) {
                ForEach(mix, id: \.category) { m in
                    Rectangle().fill(m.category.color)
                        .frame(width: max(2, (geo.size.width - CGFloat(mix.count) * 1.5) * CGFloat(m.count) / CGFloat(total)))
                }
            }
        }
        .frame(height: 5)
        .clipShape(Capsule())
        .accessibilityElement()
        .accessibilityLabel(mix.map { "\($0.count) \(NeighbourhoodMapView.noun($0.category, $0.count))" }.joined(separator: ", "))
    }
}

// MARK: - Where am I

/// The phone's location, asked for only when someone taps "Show where I am" (or already allowed). It stays on the phone.
@MainActor
@Observable
final class Whereabouts: NSObject, CLLocationManagerDelegate {
    static let shared = Whereabouts()

    private let manager = CLLocationManager()
    private(set) var status: CLAuthorizationStatus
    private(set) var location: CLLocation?
    private(set) var waiting = false

    override init() {
        status = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    var allowed: Bool { status == .authorizedWhenInUse || status == .authorizedAlways }

    func locate() {
        switch status {
        case .notDetermined:
            waiting = true
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            waiting = true
            manager.requestLocation()
        default:
            waiting = false
            status = manager.authorizationStatus
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        let s = m.authorizationStatus
        Task { @MainActor in
            self.status = s
            guard self.waiting else { return }
            if self.allowed { self.manager.requestLocation() } else if s != .notDetermined { self.waiting = false }
        }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let l = locations.last
        Task { @MainActor in
            self.location = l
            self.waiting = false
        }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.waiting = false }
    }
}
