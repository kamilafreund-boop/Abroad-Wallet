import SwiftUI
import CoreLocation
import simd

// MARK: - Neighbourhoods and their vibes
//
// Each city file names 20–40 neighbourhoods (from OpenStreetMap place nodes), and every place belongs to the nearest
// one. Here, on the phone, each neighbourhood gets a shape and a vibe:
//  • Shape: the part of the city closer to its centre than to any other (so it holds exactly its own places),
//    cut down to a circle around where those places actually are, so it doesn't spill into empty streets or water.
//  • Vibe: what kind of place stands out there compared with the rest of the city, counting well-known places and
//    student favourites for more. Nightlife also counts the city's own nightlife areas from the place data.

enum Vibe: String, CaseIterable, Identifiable {
    case nightlife, food, cafes, culture, green, shopping, mixed, local
    var id: String { rawValue }

    var title: String {
        switch self {
        case .nightlife: return "Nightlife"
        case .food: return "Food"
        case .cafes: return "Cafés & sweets"
        case .culture: return "Culture & history"
        case .green: return "Parks & views"
        case .shopping: return "Markets & shops"
        case .mixed: return "A bit of everything"
        case .local: return "Quiet & local"
        }
    }

    var tagline: String {
        switch self {
        case .nightlife: return "Bars, music and late nights."
        case .food: return "Come hungry: lots of places to eat."
        case .cafes: return "Coffee, pastries and slow mornings."
        case .culture: return "Museums, landmarks and old streets."
        case .green: return "Parks, viewpoints and fresh air."
        case .shopping: return "Markets, shops and browsing."
        case .mixed: return "A bit of everything, close together."
        case .local: return "Quieter streets where people live."
        }
    }

    var icon: String {
        switch self {
        case .nightlife: return "moon.stars"
        case .food: return "fork.knife"
        case .cafes: return "cup.and.saucer"
        case .culture: return "building.columns"
        case .green: return "leaf"
        case .shopping: return "bag"
        case .mixed: return "square.grid.2x2"
        case .local: return "house"
        }
    }

    var color: Color {
        switch self {
        case .nightlife: return PlaceCategory.clubs.color
        case .food: return PlaceCategory.food.color
        case .cafes: return PlaceCategory.coffee.color
        case .culture: return PlaceCategory.culture.color
        case .green: return PlaceCategory.outdoors.color
        case .shopping: return PlaceCategory.shops.color
        case .mixed: return Theme.accentFill
        case .local: return Theme.inkFaint
        }
    }

    /// The kinds of place that make the vibe.
    var categories: [PlaceCategory] {
        switch self {
        case .nightlife: return [.bars, .clubs]
        case .food: return [.food]
        case .cafes: return [.coffee, .sweet]
        case .culture: return [.culture]
        case .green: return [.outdoors]
        case .shopping: return [.shops]
        case .mixed, .local: return []
        }
    }

    static let scored: [Vibe] = [.nightlife, .food, .cafes, .culture, .green, .shopping]
}

struct Neighbourhood: Identifiable {
    /// The area's index in the city file, as `Place.area`.
    let id: Int
    let name: String
    let vibe: Vibe
    /// A second thing it's known for, when it's nearly as strong.
    let also: Vibe?
    /// Corners of its shape, in order.
    let outline: [CLLocationCoordinate2D]
    /// Where its name goes.
    let label: CLLocationCoordinate2D
    /// Roughly how far it reaches from the middle, in metres: bigger ones get their names shown sooner.
    let radius: Double
    /// Its places, best known first.
    let places: [Place]
    /// How its places split by kind, biggest first.
    let mix: [(category: PlaceCategory, count: Int)]
    /// "3 student favourites · cheaper than most of Lisbon"
    let notes: [String]

    func contains(_ c: CLLocationCoordinate2D) -> Bool {
        // ray casting; the shapes are small enough to treat latitude and longitude as flat
        var inside = false
        var j = outline.count - 1
        for i in outline.indices {
            let a = outline[i], b = outline[j]
            if (a.latitude > c.latitude) != (b.latitude > c.latitude),
               c.longitude < (b.longitude - a.longitude) * (c.latitude - a.latitude) / (b.latitude - a.latitude) + a.longitude {
                inside.toggle()
            }
            j = i
        }
        return inside
    }
}

struct NeighbourhoodMap {
    let cityId: String
    let neighbourhoods: [Neighbourhood]
    /// Covers every shape.
    let region: (minLat: Double, maxLat: Double, minLon: Double, maxLon: Double)
    /// Where the map opens: the busy middle of the city, or nil for spread-out places (Bali, the Amalfi Coast),
    /// which open on everything.
    let start: (lat: Double, lon: Double, radius: Double)?

    var vibes: [Vibe] {
        let present = Set(neighbourhoods.map(\.vibe))
        return Vibe.allCases.filter { present.contains($0) }
    }

    func at(_ c: CLLocationCoordinate2D) -> Neighbourhood? {
        neighbourhoods.first { $0.contains(c) }
    }

    /// Whether a point is in or near the mapped part of the city.
    func covers(_ c: CLLocationCoordinate2D) -> Bool {
        let padLat = (region.maxLat - region.minLat) * 0.15, padLon = (region.maxLon - region.minLon) * 0.15
        return c.latitude >= region.minLat - padLat && c.latitude <= region.maxLat + padLat
            && c.longitude >= region.minLon - padLon && c.longitude <= region.maxLon + padLon
    }

    // MARK: building

    @MainActor private static var cache: [String: NeighbourhoodMap] = [:]

    @MainActor
    static func of(_ city: CityData) -> NeighbourhoodMap {
        if let m = cache[city.id] { return m }
        let m = NeighbourhoodMap(city: city)
        cache[city.id] = m
        return m
    }

    private init(city: CityData) {
        cityId = city.id
        // a flat frame in metres around the city centre
        let lat0 = city.centerLat, lon0 = city.centerLon
        let kx = cos(lat0 * .pi / 180) * 111_320, ky = 110_540.0
        func xy(_ lat: Double, _ lon: Double) -> SIMD2<Double> { SIMD2((lon - lon0) * kx, (lat - lat0) * ky) }
        func coord(_ p: SIMD2<Double>) -> CLLocationCoordinate2D {
            CLLocationCoordinate2D(latitude: lat0 + p.y / ky, longitude: lon0 + p.x / kx)
        }

        var byArea = [[Place]](repeating: [], count: city.areas.count)
        for p in city.places where byArea.indices.contains(p.area) { byArea[p.area].append(p) }
        let centres = city.areas.map { xy($0.y, $0.x) }

        // how much each kind of place weighs across the whole city
        func weight(_ p: Place) -> Double { 1 + (p.wellKnown ? 1.5 : 0) + (p.loved ? 1 : 0) }
        let cityWeight = max(1, city.places.reduce(0) { $0 + weight($1) })
        var cityShare: [Vibe: Double] = [:]
        for v in Vibe.scored {
            cityShare[v] = city.places.filter { v.categories.contains($0.category) }.reduce(0) { $0 + weight($1) } / cityWeight
        }
        let cityPrice = city.places.isEmpty ? 2 : Double(city.places.reduce(0) { $0 + $1.price }) / Double(city.places.count)

        var list: [Neighbourhood] = []
        var minLat = Double.infinity, maxLat = -Double.infinity, minLon = Double.infinity, maxLon = -Double.infinity
        for (i, area) in city.areas.enumerated() {
            let places = byArea[i].sorted { ($0.wellKnown || $0.loved ? 0 : 1, $0.rank) < ($1.wellKnown || $1.loved ? 0 : 1, $1.rank) }

            // shape: a circle around its places, cut back wherever another neighbourhood's centre is closer
            let pts = places.map { xy($0.lat, $0.lon) }
            let middle = pts.isEmpty ? centres[i] : pts.reduce(SIMD2<Double>(0, 0), +) / Double(pts.count)
            var radius = 320.0
            if pts.count >= 3 {
                let d = pts.map { simd_length($0 - middle) }.sorted()
                radius = min(1900, max(260, d[Int(Double(d.count - 1) * 0.85)] * 1.2))
            }
            var shape = (0..<48).map { k -> SIMD2<Double> in
                let t = Double(k) / 48 * 2 * .pi
                return middle + SIMD2(cos(t), sin(t)) * radius
            }
            for (j, other) in centres.enumerated() where j != i {
                let n = other - centres[i]
                let b = (simd_length_squared(other) - simd_length_squared(centres[i])) / 2
                shape = Self.clip(shape, normal: n, offset: b)
                if shape.count < 3 { break }
            }
            guard shape.count >= 3 else { continue }
            let outline = shape.map(coord)
            for c in outline {
                minLat = min(minLat, c.latitude); maxLat = max(maxLat, c.latitude)
                minLon = min(minLon, c.longitude); maxLon = max(maxLon, c.longitude)
            }
            let centroid = shape.reduce(SIMD2<Double>(0, 0), +) / Double(shape.count)

            // vibe: which kind of place stands out here compared with the city as a whole
            var vibe: Vibe = .local
            var also: Vibe?
            if places.count >= 6 {
                let total = places.reduce(0) { $0 + weight($1) }
                var scores: [(Vibe, Double, Double)] = []
                for v in Vibe.scored {
                    let mine = places.filter { v.categories.contains($0.category) }
                    let lift = (mine.reduce(0) { $0 + weight($1) } / total) / max(cityShare[v] ?? 0, 0.01)
                    let needed = v == .shopping ? 6 : 3
                    var score = mine.count >= needed ? lift * min(1, Double(mine.count) / 8) : 0
                    if v == .nightlife && city.nightlife.contains(i) { score *= 1.5 }
                    scores.append((v, score, lift))
                }
                scores.sort { $0.1 > $1.1 }
                let best = scores[0]
                if best.1 < 1.2 && places.count >= 20 {
                    vibe = .mixed
                } else if best.1 < 1 {
                    vibe = places.count < 15 ? .local : .mixed
                } else {
                    vibe = best.0
                    if let second = scores.dropFirst().first, second.1 >= best.1 * 0.8, second.2 > 1.1 { also = second.0 }
                }
            }

            var counts: [PlaceCategory: Int] = [:]
            for p in places { counts[p.category, default: 0] += 1 }
            let mix = counts.map { (category: $0.key, count: $0.value) }.sorted { $0.count > $1.count }

            var notes: [String] = []
            let loved = places.filter(\.loved).count
            if loved >= 2 { notes.append("\(loved) student favourites") } else if loved == 1 { notes.append("1 student favourite") }
            if places.count >= 8 {
                let price = Double(places.reduce(0) { $0 + $1.price }) / Double(places.count)
                if price <= cityPrice - 0.3 { notes.append("cheaper than most of \(city.name)") }
                if price >= cityPrice + 0.3 { notes.append("pricier than most of \(city.name)") }
                if Double(places.filter(\.touristy).count) / Double(places.count) > 0.3 { notes.append("busy with visitors") }
            }

            list.append(Neighbourhood(id: i, name: area.n, vibe: vibe, also: also, outline: outline, label: coord(centroid),
                                      radius: radius, places: places, mix: mix, notes: notes))
        }
        neighbourhoods = list
        if minLat.isFinite {
            region = (minLat, maxLat, minLon, maxLon)
        } else {
            region = (lat0 - 0.03, lat0 + 0.03, lon0 - 0.04, lon0 + 0.04)
        }
        // the main circle, when it holds most of the places: open on where three in four of those are
        var opening: (lat: Double, lon: Double, radius: Double)?
        if let main = city.circles.first, main.count >= 3 {
            let mc = xy(main[0], main[1])
            let near = city.places.map { simd_length(xy($0.lat, $0.lon) - mc) }.filter { $0 <= main[2] }.sorted()
            if near.count > 20 && Double(near.count) >= Double(city.places.count) * 0.55 {
                opening = (main[0], main[1], max(1100, near[Int(Double(near.count - 1) * 0.75)]))
            }
        }
        start = opening
    }

    /// Keeps the part of a convex shape where normal · p ≤ offset (Sutherland–Hodgman against one edge).
    private static func clip(_ poly: [SIMD2<Double>], normal n: SIMD2<Double>, offset b: Double) -> [SIMD2<Double>] {
        guard !poly.isEmpty else { return [] }
        var out: [SIMD2<Double>] = []
        for k in poly.indices {
            let p = poly[k], q = poly[(k + 1) % poly.count]
            let dp = simd_dot(n, p) - b, dq = simd_dot(n, q) - b
            if dp <= 0 { out.append(p) }
            if (dp < 0) != (dq < 0), dp != dq {
                out.append(p + (q - p) * (dp / (dp - dq)))
            }
        }
        return out
    }
}

// MARK: - Neighbourhood lists from before

/// A city's neighbourhoods as they were before the app saved where a home base is (14 Dec 2026), for
/// cities whose list has changed since. Older saved data points at these by number (the home base) or by
/// name (wanders), so this is how it finds the neighbourhood that's there now.
enum AreasBefore {
    static func list(_ cityId: String) -> [(n: String, y: Double, x: Double)]? { byCity[cityId] }

    private static let byCity: [String: [(n: String, y: Double, x: Double)]] = [
        // Lisbon before it took the names students use (Bairro Alto, Chiado, Baixa…)
        "lisbon": [
            ("Encarnação", 38.71058, -9.14366), ("Anjos", 38.72451, -9.13492), ("Areeiro", 38.74138, -9.13218),
            ("Saldanha", 38.73392, -9.14484), ("Restelo", 38.70195, -9.21310), ("Santa Maria Maior", 38.71224, -9.13574),
            ("Campo Pequeno", 38.74085, -9.14717), ("Mercês", 38.71340, -9.15079), ("Santa Justa", 38.71472, -9.14029),
            ("São Paulo", 38.70687, -9.14675), ("Cais do Sodré", 38.70568, -9.14355), ("Santos-o-Velho", 38.70732, -9.15738),
            ("Santo Amaro", 38.70245, -9.18296), ("São José", 38.71863, -9.14310), ("Alfama", 38.71177, -9.12838),
            ("Santa Catarina", 38.71174, -9.14759), ("São Bento", 38.71103, -9.15316),
            ("São Sebastião da Pedreira", 38.73015, -9.15214), ("Mártires", 38.70895, -9.14007), ("Graça", 38.71827, -9.12949),
            ("Sé", 38.70954, -9.13286), ("Almada Velha", 38.68290, -9.15849), ("Campolide", 38.72789, -9.16461),
            ("Socorro", 38.71688, -9.13397), ("Rato", 38.72011, -9.15484), ("Santo Condestável", 38.71880, -9.16978),
            ("Coração de Jesus", 38.72358, -9.14621), ("Prazeres", 38.70632, -9.16845),
            ("São Vicente de Fora", 38.71617, -9.12602), ("Santo António", 38.72206, -9.15143),
            ("Santa Isabel", 38.71919, -9.16104), ("Lapa", 38.71307, -9.16012), ("Pedrouços", 38.69565, -9.22098),
            ("São João", 38.72759, -9.11769), ("Cacilhas", 38.68726, -9.14820), ("Pena", 38.72178, -9.13995)
        ],
    ]
}
