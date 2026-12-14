import Foundation

// The taste quiz (about 10 questions, under two minutes) and what the answers mean.
// Answers set category weights, a price level per category, a walking radius and
// "scene" nudges. Behaviour (ratings, saves, skips, spending) is blended in on top by
// the recommender, so the quiz is only the starting point.

enum BestWeek: String, Codable, CaseIterable, Identifiable {
    case goingOut, culture, wellness, sideQuests, food, slowCozy, scene
    var id: String { rawValue }
    var title: String {
        switch self {
        case .goingOut: return "Going out"
        case .culture: return "Arts and culture"
        case .wellness: return "Wellness"
        case .sideQuests: return "Side quests"
        case .food: return "Food"
        case .slowCozy: return "Slow and cozy"
        case .scene: return "The scene"
        }
    }
    var detail: String? {
        switch self {
        case .scene: return "The places everyone's talking about"
        case .sideQuests: return "Odd little detours"
        default: return nil
        }
    }
}

enum Company: String, Codable, CaseIterable, Identifiable {
    case solo, closeFriends, bigGroup, locals, depends
    var id: String { rawValue }
    var title: String {
        switch self {
        case .solo: return "Mostly on my own"
        case .closeFriends: return "One or two close friends"
        case .bigGroup: return "A big group from the program"
        case .locals: return "Locals and other internationals"
        case .depends: return "Depends on the day"
        }
    }
    var short: String {
        switch self {
        case .solo: return "Solo"
        case .closeFriends: return "Close friends"
        case .bigGroup: return "Big group"
        case .locals: return "Locals"
        case .depends: return "Mixed company"
        }
    }
}

enum Morning: String, Codable, CaseIterable, Identifiable {
    case coffee, active, pastries, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .coffee: return "Coffee somewhere good"
        case .active: return "A run or a swim"
        case .pastries: return "Pastries"
        case .none: return "There is no morning"
        }
    }
}

enum Afternoon: String, Codable, CaseIterable, Identifiable {
    case museum, wander, markets, green
    var id: String { rawValue }
    var title: String {
        switch self {
        case .museum: return "A museum"
        case .wander: return "Wandering somewhere new"
        case .markets: return "Markets and vintage"
        case .green: return "Somewhere green with a view"
        }
    }
}

enum Eating: String, Codable, CaseIterable, Identifiable {
    case local, cheapQuick, veg, newEveryTime
    var id: String { rawValue }
    var title: String {
        switch self {
        case .local: return "What locals eat"
        case .cheapQuick: return "Cheap and quick"
        case .veg: return "Vegetarian or vegan"
        case .newEveryTime: return "Something new every time"
        }
    }
}

enum WantMore: String, Codable, CaseIterable, Identifiable {
    case neighbourhoods, nightsOut, art, outside, newFood, locals, saving
    var id: String { rawValue }
    var title: String {
        switch self {
        case .neighbourhoods: return "Neighbourhoods I haven't seen"
        case .nightsOut: return "Nights out"
        case .art: return "Art"
        case .outside: return "Time outside"
        case .newFood: return "New food"
        case .locals: return "Meeting locals"
        case .saving: return "Saving money"
        }
    }
    var phrase: String {
        switch self {
        case .neighbourhoods: return "new neighbourhoods"
        case .nightsOut: return "more nights out"
        case .art: return "more art"
        case .outside: return "more time outside"
        case .newFood: return "new food"
        case .locals: return "to meet locals"
        case .saving: return "to save money"
        }
    }
}

enum Diet: String, Codable, CaseIterable, Identifiable {
    case none, vegetarian, vegan
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "No dietary needs"
        case .vegetarian: return "Vegetarian"
        case .vegan: return "Vegan"
        }
    }
}

struct TasteProfile: Codable, Hashable {
    var bestWeeks: [BestWeek] = []
    var company: Company = .depends
    var nightsOut: Int = 1          // 0, 1, 2, 3 (= 3 or more)
    var morning: Morning = .coffee
    var afternoon: Afternoon = .wander
    var eating: Eating = .local
    var dinnerLevel: Int = 2        // 1–4
    var nightLevel: Int = 2         // 1–4
    var wantMore: [WantMore] = []
    var diet: Diet = .none
    var stepFree = false

    /// e.g. "Going out + Food · Big group · €€ dinners"
    func summary(currency: String) -> String {
        let weeks = bestWeeks.isEmpty ? "A bit of everything" : bestWeeks.map(\.title).joined(separator: " + ")
        let dinners = "\(MoneyFormat.tierTitle(dinnerLevel, code: currency)) dinners"
        return [weeks, company.short, dinners].joined(separator: " · ")
    }
}

/// Weights derived from the quiz. All values are 0…1.
struct QuizTaste {
    var category: [PlaceCategory: Double]
    var priceLevel: [PlaceCategory: Int]
    var walkMinutes: Int
    var sceneNudge: Double      // lifts well-known spots
    var localsNudge: Double     // pushes down chains and tourist strips
    var groupBias: Double
    var soloBias: Double
    var exploreBias: Double
    var noveltyBias: Double
    var savingBias: Double
    var lateBias: Double

    static let neutral = QuizTaste(profile: nil)

    init(profile p: TasteProfile?) {
        var w: [PlaceCategory: Double] = [.coffee: 0.45, .food: 0.5, .sweet: 0.3, .bars: 0.45, .clubs: 0.3,
                                          .culture: 0.4, .outdoors: 0.4, .shops: 0.3]
        var scene = 0.15, locals = 0.0, group = 0.0, solo = 0.0, explore = 0.2, novelty = 0.1, saving = 0.0, lateB = 0.0
        var walk = 25
        var price: [PlaceCategory: Int] = [.coffee: 1, .food: 2, .sweet: 1, .bars: 2, .clubs: 2, .culture: 2, .outdoors: 0, .shops: 2]
        if let p {
            for b in p.bestWeeks {
                switch b {
                case .goingOut: w[.bars]! += 0.35; w[.clubs]! += 0.35; lateB += 0.3
                case .culture: w[.culture]! += 0.45
                case .wellness: w[.outdoors]! += 0.35; w[.coffee]! += 0.1
                case .sideQuests: w[.shops]! += 0.3; w[.outdoors]! += 0.15; w[.culture]! += 0.1; explore += 0.3
                case .food: w[.food]! += 0.4; w[.sweet]! += 0.2
                case .slowCozy: w[.coffee]! += 0.35; w[.sweet]! += 0.2; w[.shops]! += 0.1; w[.outdoors]! += 0.1
                case .scene: scene += 0.55; w[.bars]! += 0.15; w[.food]! += 0.15
                }
            }
            switch p.nightsOut {
            case 0: w[.bars]! -= 0.2; w[.clubs]! -= 0.3
            case 1: break
            case 2: w[.bars]! += 0.1; w[.clubs]! += 0.05
            default: w[.bars]! += 0.15; w[.clubs]! += 0.25; lateB += 0.3
            }
            switch p.morning {
            case .coffee: w[.coffee]! += 0.2
            case .active: w[.outdoors]! += 0.2; walk += 5
            case .pastries: w[.sweet]! += 0.25
            case .none: w[.coffee]! -= 0.1; lateB += 0.2; walk -= 5
            }
            switch p.afternoon {
            case .museum: w[.culture]! += 0.2
            case .wander: explore += 0.3; w[.outdoors]! += 0.05; walk += 5
            case .markets: w[.shops]! += 0.25
            case .green: w[.outdoors]! += 0.25
            }
            switch p.eating {
            case .local: locals += 0.25
            case .cheapQuick: price[.food] = 1; saving += 0.2
            case .veg: break
            case .newEveryTime: novelty += 0.35
            }
            for m in p.wantMore {
                switch m {
                case .neighbourhoods: explore += 0.35
                case .nightsOut: w[.bars]! += 0.15; w[.clubs]! += 0.1
                case .art: w[.culture]! += 0.2
                case .outside: w[.outdoors]! += 0.2
                case .newFood: w[.food]! += 0.15; novelty += 0.25
                case .locals: locals += 0.3
                case .saving: saving += 0.45
                }
            }
            switch p.company {
            case .solo: solo = 0.6
            case .bigGroup: group = 0.6
            case .locals: locals += 0.3
            case .closeFriends, .depends: break
            }
            if p.eating != .cheapQuick { price[.food] = p.dinnerLevel }
            price[.bars] = p.nightLevel
            price[.clubs] = max(2, p.nightLevel)
            price[.coffee] = p.dinnerLevel >= 3 ? 2 : 1
        }
        category = w.mapValues { min(1, max(0.05, $0)) }
        priceLevel = price
        walkMinutes = walk
        sceneNudge = min(1, scene)
        localsNudge = min(1, locals)
        groupBias = group
        soloBias = solo
        exploreBias = min(1, explore)
        noveltyBias = min(1, novelty)
        savingBias = min(1, saving)
        lateBias = min(1, lateB)
    }
}

/// What the user's behaviour says, derived on the fly from ratings, saves, skips and spending.
struct LearnedTaste {
    var category: [PlaceCategory: Double] = [:]   // -1…1
    var kind: [String: Double] = [:]              // -1…1
    var area: [Int: Double] = [:]                 // -1…1
    var lovedKinds: [String: String] = [:]        // kind → a loved place's name
    var levelSum: [PlaceCategory: (Double, Double)] = [:] // weighted price-level sum and weight
    var signal = 0

    init() {}

    init(data: AppData, cityId: String, places: [String: Place]) {
        var cat: [PlaceCategory: Double] = [:]
        var kinds: [String: Double] = [:]
        var areas: [Int: Double] = [:]
        var levels: [PlaceCategory: (Double, Double)] = [:]
        for v in data.visits where v.cityId == cityId {
            let w: Double = v.rating == .loved ? 2 : v.rating == .fine ? 1 : -1.5
            cat[v.category, default: 0] += w
            kinds[v.kind, default: 0] += w
            if v.area >= 0 { areas[v.area, default: 0] += w * 0.8 }
            if v.rating == .loved { lovedKinds[v.kind] = v.placeName }
            if v.rating != .meh, let p = places[v.placeId] {
                let cur = levels[p.category] ?? (0, 0)
                levels[p.category] = (cur.0 + Double(p.price), cur.1 + 1)
            }
            signal += 1
        }
        for s in data.saved where s.cityId == cityId {
            if let p = places[s.placeId] {
                cat[p.category, default: 0] += 1
                kinds[p.kind, default: 0] += 0.8
                if p.area >= 0 { areas[p.area, default: 0] += 0.3 }
            }
            signal += 1
        }
        for (id, _) in data.skipped {
            if let p = places[id] {
                cat[p.category, default: 0] -= 0.5
                kinds[p.kind, default: 0] -= 0.6
            }
            signal += 1
        }
        // planned days: a finished stop counts for it, a swapped or removed one against it
        for f in data.planFeedback ?? [] where f.cityId == cityId {
            let w: Double = f.outcome == .done ? 1.2 : (f.outcome == .swapped ? -0.5 : -0.8)
            cat[f.category, default: 0] += w * 0.6
            kinds[f.kind, default: 0] += w
            if f.area >= 0 { areas[f.area, default: 0] += w * 0.4 }
            signal += 1
        }
        // places the phone noticed you spending time at (only if "Learn from where I go" is on);
        // a longer stay counts for more, and a stop you also rated by hand isn't counted twice
        for d in data.detectedVisits ?? [] where d.cityId == cityId && d.notMe != true {
            guard let pid = d.placeId, let c = d.category, let k = d.kind else { continue }
            if data.visits.contains(where: { $0.placeId == pid && abs($0.date.timeIntervalSince(d.arrival)) < 12 * 3600 }) { continue }
            let w = d.minutes >= 45 ? 1.0 : 0.6
            cat[c, default: 0] += w * 0.8
            kinds[k, default: 0] += w
            if let a = d.area, a >= 0 { areas[a, default: 0] += w * 0.5 }
            signal += 1
        }
        for e in data.expenses where e.placeId != nil {
            if let id = e.placeId, let p = places[id] { cat[p.category, default: 0] += 0.5 }
        }
        category = cat.mapValues { tanh($0 / 4) }
        kind = kinds.mapValues { tanh($0 / 3) }
        area = areas.mapValues { tanh($0 / 3) }
        levelSum = levels
    }

    func preferredLevel(_ c: PlaceCategory) -> Double? {
        guard let (sum, n) = levelSum[c], n >= 2 else { return nil }
        return sum / n
    }
}
