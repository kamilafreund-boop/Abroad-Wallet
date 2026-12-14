import Foundation

// On-device recommendations. Score = weighted mix of interest (quiz blended with
// behaviour), price fit against this week's pace, distance, time-of-day fit, scene nudges,
// popularity for going-out and scene places, and a small daily variation. Never recommends
// anything already saved, skipped or visited. Every result carries one plain-English reason.

struct Recommendation: Identifiable, Hashable {
    let place: Place
    let score: Double
    let match: Int
    let reason: String
    let daysOfBudget: Double?
    let jarCovers: Bool
    var id: String { place.id }
}

enum RecMode: String, CaseIterable, Identifiable {
    case everyday, treat
    var id: String { rawValue }
    var title: String { self == .everyday ? "Everyday" : "Treat yourself" }
}

enum RecContext: Equatable { case forYou, tonight, area(Int), trip }

struct Recommender {
    let city: CityData
    let data: AppData
    let quiz: QuizTaste
    let learned: LearnedTaste
    let budget: BudgetSnapshot
    let clock: CityClock
    let home: (lat: Double, lon: Double)
    let group: Bool
    let money: MoneyFormat

    init(city: CityData, data: AppData, budget: BudgetSnapshot, clock: CityClock, money: MoneyFormat, places: [String: Place], groupOverride: Bool? = nil) {
        self.city = city
        self.data = data
        self.quiz = QuizTaste(profile: data.profile)
        self.learned = LearnedTaste(data: data, cityId: city.id, places: places)
        self.budget = budget
        self.clock = clock
        if let h = data.settings.homeArea, city.areas.indices.contains(h), data.settings.cityId == city.id {
            home = (city.areas[h].y, city.areas[h].x)
        } else {
            home = (city.centerLat, city.centerLon)
        }
        self.group = groupOverride ?? data.settings.groupMode
        self.money = money
    }

    // MARK: excluded places

    var excluded: Set<String> {
        var s = Set(data.saved.map(\.placeId))
        s.formUnion(data.skipped.keys)
        s.formUnion(data.visits.filter { $0.cityId == city.id }.map(\.placeId))
        return s
    }

    var visitedAreas: Set<Int> {
        Set(data.visits.filter { $0.cityId == city.id && $0.area >= 0 }.map(\.area))
    }

    func walkMinutes(_ p: Place) -> Int {
        Geo.walkMinutes(Geo.metres(home.lat, home.lon, p.lat, p.lon))
    }

    // MARK: components (each 0…1)

    private func interest(_ p: Place) -> Double {
        let q = quiz.category[p.category] ?? 0.4
        let alpha = min(0.7, Double(learned.signal) / 20)
        let l = ((learned.category[p.category] ?? 0) + 1) / 2
        var v = (1 - alpha) * q + alpha * l
        if let k = learned.kind[p.kind] { v += 0.25 * k * (learned.signal >= 8 ? 1.4 : 1) }
        if p.area >= 0, let a = learned.area[p.area] { v += 0.12 * a * (learned.signal >= 8 ? 1.4 : 1) }
        if quiz.noveltyBias > 0, learned.kind[p.kind] == nil, p.category == .food { v += 0.1 * quiz.noveltyBias }
        if let k = quiz.kindBoost[p.kind] { v += k }
        return min(1, max(0, v))
    }

    private func preferredLevel(_ c: PlaceCategory) -> Double {
        let q = Double(quiz.priceLevel[c] ?? 2)
        if let l = learned.preferredLevel(c) { return 0.5 * q + 0.5 * l }
        return q
    }

    private func priceFit(_ p: Place, mode: RecMode) -> Double {
        if mode == .treat { return p.price >= 3 || p.wellKnown ? 1 : 0.4 }
        let pref = preferredLevel(p.category)
        let level = Double(p.price)
        var fit = 1 - 0.32 * max(0, level - pref) - 0.08 * max(0, pref - level)
        let cost = group ? p.spend : p.spend
        if budget.isSet {
            let daily = max(budget.daily, 0)
            if cost > daily * 1.05 { fit *= daily > 0 ? max(0.25, daily / max(cost, 1)) : 0.3 }
            if budget.pace == .fast || budget.pace == .over { fit *= p.free ? 1.15 : (p.price >= 3 ? 0.6 : 0.85) }
        }
        if quiz.savingBias > 0 && p.free { fit += 0.15 * quiz.savingBias }
        return min(1, max(0, fit))
    }

    private func distanceFit(_ p: Place) -> Double {
        let m = Double(walkMinutes(p))
        let r = Double(quiz.walkMinutes)
        if m <= r / 2 { return 1 }
        if m >= r * 2.5 { return 0.15 }
        return 1 - 0.85 * (m - r / 2) / (r * 2)
    }

    private func timeFit(_ p: Place, minute: Int) -> Double {
        let h = Double(minute) / 60
        func bump(_ centre: Double, _ width: Double) -> Double {
            var d = abs(h - centre)
            d = min(d, 24 - d)
            return max(0, 1 - d / width)
        }
        var v: Double
        switch p.category {
        case .coffee: v = max(bump(9.5, 3), bump(16, 2) * 0.6)
        case .sweet: v = max(bump(11, 3), bump(17, 3))
        case .food:
            // brunch and breakfast places are morning places, whatever their category
            v = ["brunch", "breakfast"].contains(p.kind) ? bump(11, 3) : max(bump(13.8, 2.2), bump(21, 2.5))
        case .bars: v = max(bump(21.5, 4), bump(18.5, 2) * 0.8)
        case .clubs: v = p.kind == "live music" || p.kind == "jazz" ? bump(22, 3) : bump(1, 3)
        case .culture: v = bump(13.5, 4.5)
        case .outdoors: v = max(bump(11, 5), p.kind == "viewpoint" ? sunsetBump(minute) : 0)
        case .shops: v = bump(13, 4)
        }
        v = 0.25 + 0.75 * v
        if quiz.lateBias > 0, p.isGoingOut { v += 0.1 * quiz.lateBias }
        return min(1, v)
    }

    private func sunsetBump(_ minute: Int) -> Double {
        guard case .time(let t) = Sun.sunset(on: clock.now, lat: city.centerLat, lon: city.centerLon, tz: city.timeZone) else { return 0 }
        let sm = CityClock(tz: city.timeZone, now: t).minuteOfDay
        let d = abs(Double(minute - sm)) / 60
        return max(0, 1 - d / 2)
    }

    private func sceneFit(_ p: Place) -> Double {
        var v = 0.5
        if p.wellKnown { v += 0.3 * quiz.sceneNudge + 0.1 }
        if quiz.localsNudge > 0 {
            if p.chain { v -= 0.5 * quiz.localsNudge }
            if p.touristy { v -= 0.35 * quiz.localsNudge }
        }
        if p.chain { v -= 0.15 }
        return min(1, max(0, v))
    }

    private func popularityFit(_ p: Place) -> Double {
        let base = Double(p.percentile) / 100
        return p.isGoingOut || p.scene ? base : 0.5 + base * 0.5
    }

    /// A small daily variation so the list doesn't feel frozen, stable within a day.
    private func variation(_ p: Place) -> Double {
        var h: UInt64 = 1469598103934665603
        for b in (p.id + clock.todayKey).utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return Double(h % 1000) / 1000
    }

    private func adjustments(_ p: Place) -> Double {
        var a = 0.0
        if p.loved { a += 0.1 + (p.viral ? 0.04 * quiz.sceneNudge : 0.04 * quiz.localsNudge) }
        if group { a += p.groupFriendly ? 0.08 : -0.06 }
        a += quiz.groupBias * (p.groupFriendly ? 0.05 : 0)
        a += quiz.soloBias * (p.soloFriendly ? 0.05 : 0)
        if let diet = data.profile?.diet, diet.meatFree, p.category == .food {
            if p.vegOnly { a += 0.12 } else if p.vegetarian { a += 0.07 }
            let meaty = diet == .pescatarian ? ["steakhouse", "barbecue", "burgers"] : ["steakhouse", "barbecue", "burgers", "seafood"]
            if meaty.contains(p.kind) { a -= diet == .vegan ? 0.15 : 0.08 }
        }
        if data.profile?.stepFree == true {
            if p.stepFree { a += 0.06 }
            if p.notStepFree { a -= 0.3 }
        }
        if quiz.exploreBias > 0, p.area >= 0, !visitedAreas.contains(p.area) { a += 0.05 * quiz.exploreBias }
        return a
    }

    func score(_ p: Place, mode: RecMode, minute: Int) -> Double {
        let s = 0.30 * interest(p)
            + 0.20 * priceFit(p, mode: mode)
            + 0.12 * distanceFit(p)
            + 0.12 * timeFit(p, minute: minute)
            + 0.08 * sceneFit(p)
            + 0.12 * popularityFit(p) * (mode == .treat ? 1.4 : 1)
            + 0.06 * variation(p)
        return s + adjustments(p)
    }

    // MARK: ranking

    func recommend(from pool: [Place], mode: RecMode = .everyday, context: RecContext = .forYou, limit: Int = 20) -> [Recommendation] {
        let ex = excluded
        let minute = clock.minuteOfDay
        var candidates = pool.filter { !ex.contains($0.id) }
        switch context {
        case .tonight:
            // tonight means close by: a short walk, or a known club or bar worth a metro ride
            let nearLimit = max(25, Int(Double(quiz.walkMinutes) * 1.5))
            candidates = candidates.filter { p in
                guard p.category != .outdoors || p.kind == "viewpoint" || minute < 18 * 60 else { return false }
                let known = p.wellKnown && (p.category == .clubs || p.category == .bars)
                guard walkMinutes(p) <= (known ? 45 : nearLimit) else { return false }
                if let open = Hours.openSoon(p, clock: clock, withinMinutes: 120) { return open }
                // with no hours on the map, only suggest what is plausibly open at this time of day
                return timeFit(p, minute: minute) > 0.7
            }
        case .area(let a): candidates = candidates.filter { $0.area == a }
        case .forYou, .trip: break
        }
        if mode == .treat {
            candidates = candidates.filter { ($0.price >= 3 || ($0.wellKnown && $0.price >= 2)) && $0.category != .outdoors }
        }
        var scored = candidates.map { ($0, score($0, mode: mode, minute: minute)) }
        scored.sort { $0.1 > $1.1 }

        // spread results across categories so the top ten isn't ten bars
        var picked: [(Place, Double)] = []
        var perCat: [PlaceCategory: Int] = [:]
        var perKind: [String: Int] = [:]
        let catCap = context == .tonight ? 2 : 3
        var rest: [(Place, Double)] = []
        for item in scored {
            if picked.count >= limit { break }
            let c = item.0.category, k = item.0.kind
            if picked.count < 10 && (perCat[c, default: 0] >= catCap || perKind[k, default: 0] >= 2) {
                rest.append(item)
                continue
            }
            picked.append(item)
            perCat[c, default: 0] += 1
            perKind[k, default: 0] += 1
        }
        if picked.count < limit { picked.append(contentsOf: rest.prefix(limit - picked.count)) }

        let top = picked.first?.1 ?? 1
        return picked.map { p, s in
            let match = Int(min(98, max(40, (s / max(top, 0.01)) * 94)).rounded())
            let perDay = budget.explanation?.perDay ?? 0
            let days = mode == .treat && perDay > 0 ? p.spend * (group ? 1 : 1) / perDay : nil
            return Recommendation(place: p, score: s, match: match, reason: reason(p, mode: mode, context: context),
                                  daysOfBudget: days, jarCovers: budget.jarBalance >= p.spend && p.spend > 0)
        }
    }

    // MARK: reasons — one plain sentence

    func reason(_ p: Place, mode: RecMode, context: RecContext) -> String {
        var parts: [(Double, String)] = []
        if let name = learned.lovedKinds[p.kind] {
            parts.append((3, name == p.name ? "it's your kind of \(p.kind)" : "you loved another \(p.kind)"))
        }
        if p.area >= 0, let a = learned.area[p.area], a > 0.25, let n = city.areaName(p.area) {
            parts.append((2.5, "it's in \(n), which you like"))
        }
        if mode == .everyday, budget.isSet, p.spend > 0, p.spend <= max(budget.daily, 0) {
            // "€€ fits your €40 a day"; without a one-character sign, the estimate itself reads better
            let price = MoneyFormat.sign(city.currency) != nil ? MoneyFormat.tier(p.price, code: city.currency) : "about \(money(p.spend)) a head"
            parts.append((2, "\(price) fits your \(money(budget.daily)) a day"))
        }
        if p.loved { parts.append((2.2, p.viral ? "it's all over TikTok and Instagram" : "students abroad keep recommending it")) }
        if p.free { parts.append((2.1, "it's free")) }
        if p.wellKnown {
            parts.append((quiz.sceneNudge > 0.3 ? 2.6 : 1.6, "it's one of \(city.name)'s best-known \(plural(p.kind))"))
        }
        if case .tonight = context {
            switch Hours.state(for: p, clock: clock) {
            case .open(let until): if let until { parts.append((2.2, "it's open until \(hhmm(until))")) }
            case .opensLater(let at): parts.append((1.9, "it opens at \(hhmm(at))"))
            default: break
            }
        }
        if group && p.groupFriendly { parts.append((1.9, "it works for a group of six")) }
        if let k = quiz.kindBoost[p.kind], k >= 0.15 {
            parts.append((2.4, p.category == .bars || p.category == .clubs ? "it's your kind of night out" : "you said you'd go out of your way for \(plural(p.kind))"))
        }
        if let diet = data.profile?.diet, diet.meatFree, p.category == .food {
            if p.vegOnly { parts.append((2.3, "it's fully vegetarian")) }
            else if p.vegetarian { parts.append((1.8, "it has vegetarian options")) }
        }
        if data.profile?.stepFree == true && p.stepFree { parts.append((1.7, "it has step-free access")) }
        if quiz.exploreBias > 0.3, p.area >= 0, !visitedAreas.contains(p.area), let n = city.areaName(p.area) {
            parts.append((1.9, "it's in \(n), somewhere you haven't been yet"))
        }
        let walk = walkMinutes(p)
        if walk <= 12 { parts.append((1.4, "it's a \(walk)-minute walk from home")) }
        if let prof = data.profile {
            if let m = prof.wantMore.first(where: { want in
                switch want {
                case .art: return p.category == .culture
                case .outside: return p.category == .outdoors
                case .nightsOut: return p.isGoingOut
                case .newFood: return p.category == .food
                case .locals: return p.groupFriendly && !p.touristy && p.isGoingOut
                case .music: return p.kind == "live music" || p.kind == "jazz"
                case .coffee: return p.kind == "specialty coffee"
                case .photos: return p.kind == "viewpoint" || p.kind == "rooftop"
                case .fitness: return p.category == .outdoors && p.kind != "viewpoint"
                default: return false
                }
            }) { parts.append((1.5, "you said you want \(m.phrase)")) }
            if let b = prof.bestWeeks.first(where: { bw in
                switch bw {
                case .goingOut: return p.isGoingOut
                case .culture: return p.category == .culture
                case .food: return p.category == .food || p.category == .sweet
                case .slowCozy: return p.category == .coffee || p.category == .sweet
                case .wellness: return p.category == .outdoors
                case .sideQuests: return p.category == .shops
                case .music: return p.kind == "live music" || p.kind == "jazz"
                case .beach: return p.kind == "beach" || p.kind == "beach club"
                case .trips: return false
                case .scene: return p.scene
                }
            }) { parts.append((1.3, "your best weeks have a lot of \(b.title.lowercased())")) }
        }
        if case .tonight = context, p.kind == "viewpoint" {
            parts.append((2.0, "it's a good place for sunset"))
        }
        parts.sort { $0.0 > $1.0 }
        var chosen: [String] = []
        for (_, s) in parts where !chosen.contains(s) {
            chosen.append(s)
            if chosen.count == 3 { break }
        }
        if chosen.isEmpty { chosen = ["it suits this time of day", "it's \(Geo.walkLabel(walk))"] }
        let sentence: String
        switch chosen.count {
        case 1: sentence = chosen[0]
        case 2: sentence = "\(chosen[0]) and \(chosen[1])"
        default: sentence = "\(chosen[0]), \(chosen[1]), and \(chosen[2])"
        }
        return "Because \(sentence)."
    }
}

func plural(_ kind: String) -> String {
    switch kind {
    case "club", "techno club": return "clubs"
    case "bar", "wine bar", "cocktail bar", "rooftop", "pub", "beach club", "museum", "gallery", "park", "garden", "market", "bookshop", "theatre", "viewpoint", "beer garden", "tea room", "food hall":
        return kind + "s"
    case "café", "specialty coffee", "brunch café": return "cafés"
    case "live music", "jazz": return "music venues"
    case "craft beer": return "craft beer bars"
    case "vintage": return "vintage shops"
    case "ice cream": return "ice cream shops"
    case "pastry & dessert", "bakery": return "bakeries"
    default:
        if kind.first?.isUppercase == true { return "\(kind) restaurants" }
        return "\(kind) spots"
    }
}
