import Foundation

// The taste quiz (15 questions, about three minutes) and what the answers mean.
// Answers set category weights, kinds of place to favour, a price level per category, a
// walking radius, a usual wake-up time and "scene" nudges. Behaviour (ratings, saves,
// skips, spending, finished plans) is blended in on top by the recommender, so the quiz is
// only the starting point. Many questions take up to three answers, because most people
// are more than one thing.

enum BestWeek: String, Codable, CaseIterable, Identifiable {
    case goingOut, culture, wellness, sideQuests, food, slowCozy, scene, music, beach, trips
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
        case .music: return "Live music and gigs"
        case .beach: return "Beaches and water"
        case .trips: return "Day trips and weekends away"
        }
    }
    var detail: String? {
        switch self {
        case .scene: return "The places everyone's talking about"
        case .sideQuests: return "Odd little detours"
        case .wellness: return "Runs, yoga, parks, early nights"
        default: return nil
        }
    }
}

enum Company: String, Codable, CaseIterable, Identifiable {
    case solo, closeFriends, bigGroup, locals, partner, roommates, depends
    var id: String { rawValue }
    var title: String {
        switch self {
        case .solo: return "Mostly on my own"
        case .closeFriends: return "One or two close friends"
        case .bigGroup: return "A big group from the program"
        case .locals: return "Locals and other internationals"
        case .partner: return "My partner"
        case .roommates: return "My flatmates"
        case .depends: return "Depends on the day"
        }
    }
    var short: String {
        switch self {
        case .solo: return "Solo"
        case .closeFriends: return "Close friends"
        case .bigGroup: return "Big group"
        case .locals: return "Locals"
        case .partner: return "With my partner"
        case .roommates: return "Flatmates"
        case .depends: return "Mixed company"
        }
    }
}

enum Morning: String, Codable, CaseIterable, Identifiable {
    case coffee, active, pastries, brunch, explore, study, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .coffee: return "Coffee somewhere good"
        case .active: return "A run, a swim or the gym"
        case .pastries: return "Pastries"
        case .brunch: return "A long brunch"
        case .explore: return "Exploring early, before the crowds"
        case .study: return "Studying or getting work done"
        case .none: return "There is no morning"
        }
    }
}

enum Afternoon: String, Codable, CaseIterable, Identifiable {
    case museum, wander, markets, green, cafe, beach, sights, sport
    var id: String { rawValue }
    var title: String {
        switch self {
        case .museum: return "A museum or gallery"
        case .wander: return "Wandering somewhere new"
        case .markets: return "Markets and vintage"
        case .green: return "Somewhere green with a view"
        case .cafe: return "A café with a book"
        case .beach: return "The beach or the water"
        case .sights: return "Ticking off the big sights"
        case .sport: return "A class, a match or a workout"
        }
    }
}

enum Eating: String, Codable, CaseIterable, Identifiable {
    case local, cheapQuick, veg, newEveryTime, street, sitDown, healthy, comfort
    var id: String { rawValue }
    var title: String {
        switch self {
        case .local: return "What locals eat"
        case .cheapQuick: return "Cheap and quick"
        case .veg: return "Vegetarian or vegan"
        case .newEveryTime: return "Something new every time"
        case .street: return "Street food and food markets"
        case .sitDown: return "A proper sit-down meal"
        case .healthy: return "Fresh and healthy"
        case .comfort: return "Comfort food I know I'll like"
        }
    }
}

enum WantMore: String, Codable, CaseIterable, Identifiable {
    case neighbourhoods, nightsOut, art, outside, newFood, locals, saving, music, fitness, trips, coffee, photos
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
        case .music: return "Live music"
        case .fitness: return "Staying active"
        case .trips: return "Day trips"
        case .coffee: return "Great coffee"
        case .photos: return "Photo spots and views"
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
        case .music: return "more live music"
        case .fitness: return "to stay active"
        case .trips: return "more day trips"
        case .coffee: return "great coffee"
        case .photos: return "more views"
        }
    }
}

enum Diet: String, Codable, CaseIterable, Identifiable {
    case none, vegetarian, vegan, pescatarian, halal, glutenFree
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "No dietary needs"
        case .vegetarian: return "Vegetarian"
        case .vegan: return "Vegan"
        case .pescatarian: return "Pescatarian"
        case .halal: return "Halal"
        case .glutenFree: return "Gluten-free"
        }
    }
    /// Diets that favour vegetarian places.
    var meatFree: Bool { self == .vegetarian || self == .vegan || self == .pescatarian }
}

/// How the user gets around; sets how far a suggestion can be.
enum Getting: String, Codable, CaseIterable, Identifiable {
    case walk, walkMetro, bike, taxi
    var id: String { rawValue }
    var title: String {
        switch self {
        case .walk: return "On foot, as much as possible"
        case .walkMetro: return "Walking and the metro"
        case .bike: return "Bikes and scooters"
        case .taxi: return "Taxis and rides, mostly"
        }
    }
    var extraMinutes: Int {
        switch self {
        case .walk: return 0
        case .walkMetro: return 8
        case .bike: return 12
        case .taxi: return 10
        }
    }
}

/// When the user gets going on a free day; sets the day planner's breakfast.
enum WakeTime: String, Codable, CaseIterable, Identifiable {
    case early, normal, late, veryLate
    var id: String { rawValue }
    var title: String {
        switch self {
        case .early: return "Before 8"
        case .normal: return "Between 8 and 10"
        case .late: return "Between 10 and noon"
        case .veryLate: return "After noon, honestly"
        }
    }
    var breakfastMinute: Int {
        switch self {
        case .early: return 8 * 60
        case .normal: return 9 * 60 + 15
        case .late: return 10 * 60 + 45
        case .veryLate: return 12 * 60 + 15
        }
    }
}

enum BarVibe: String, Codable, CaseIterable, Identifiable {
    case cocktails, wine, beer, dancing, live, rooftops, cheap, karaoke
    var id: String { rawValue }
    var title: String {
        switch self {
        case .cocktails: return "Cocktails"
        case .wine: return "A glass of wine"
        case .beer: return "Beer, pubs and beer gardens"
        case .dancing: return "Dancing until late"
        case .live: return "Live music or jazz"
        case .rooftops: return "Rooftops with a view"
        case .cheap: return "Cheap drinks, good company"
        case .karaoke: return "Karaoke"
        }
    }
    var kinds: [String] {
        switch self {
        case .cocktails: return ["cocktail bar"]
        case .wine: return ["wine bar"]
        case .beer: return ["pub", "craft beer", "beer garden"]
        case .dancing: return ["club", "techno club"]
        case .live: return ["live music", "jazz", "live music bar"]
        case .rooftops: return ["rooftop"]
        case .cheap: return ["bar"]
        case .karaoke: return ["karaoke"]
        }
    }
}

enum Cuisine: String, Codable, CaseIterable, Identifiable {
    case local, italian, japanese, asian, latin, middleEastern, indian, burgers, brunch, sweets, plantBased
    var id: String { rawValue }
    var title: String {
        switch self {
        case .local: return "The local classics"
        case .italian: return "Pizza and pasta"
        case .japanese: return "Sushi and ramen"
        case .asian: return "Thai, Chinese, Korean, Vietnamese"
        case .latin: return "Mexican and Latin American"
        case .middleEastern: return "Middle Eastern"
        case .indian: return "Indian"
        case .burgers: return "Burgers"
        case .brunch: return "Brunch"
        case .sweets: return "Pastries, ice cream, sweet things"
        case .plantBased: return "Plant-based"
        }
    }
    var kinds: [String] {
        switch self {
        case .local: return ["local", "tapas", "Spanish", "Italian", "French", "Portuguese", "Greek", "German", "Czech", "Hungarian", "Polish", "British", "Irish", "Danish", "Swedish", "Dutch", "Belgian", "Austrian", "pub"]
        case .italian: return ["Italian", "pizza"]
        case .japanese: return ["Japanese", "sushi", "ramen"]
        case .asian: return ["Asian", "Thai", "Chinese", "Korean", "Vietnamese", "fusion"]
        case .latin: return ["Mexican", "Peruvian", "Argentinian", "Venezuelan", "Cuban", "Colombian", "Brazilian"]
        case .middleEastern: return ["Middle Eastern", "Lebanese", "Israeli", "Turkish", "Moroccan", "Georgian", "kebab"]
        case .indian: return ["Indian", "Nepalese"]
        case .burgers: return ["burgers", "American"]
        case .brunch: return ["brunch", "breakfast", "brunch café"]
        case .sweets: return ["pastry & dessert", "bakery", "ice cream", "chocolate", "crêpes"]
        case .plantBased: return ["salads", "vegan", "vegetarian"]
        }
    }
}

enum Touristy: String, Codable, CaseIterable, Identifiable {
    case avoid, mix, classics
    var id: String { rawValue }
    var title: String {
        switch self {
        case .avoid: return "Keep me off the tourist trail"
        case .mix: return "A mix of both"
        case .classics: return "Show me the classics"
        }
    }
}

struct TasteProfile: Codable, Hashable {
    var bestWeeks: [BestWeek] = []
    var company: Company = .depends
    var nightsOut: Int = 1          // 0, 1, 2, 3, 4 (= 4 or more)
    var morning: Morning = .coffee
    var afternoon: Afternoon = .wander
    var eating: Eating = .local
    var dinnerLevel: Int = 2        // 1–4
    var nightLevel: Int = 2         // 1–4
    var wantMore: [WantMore] = []
    var diet: Diet = .none
    var stepFree = false
    // Added with the longer quiz. Optional so profiles saved before still load.
    var mornings: [Morning]?
    var afternoons: [Afternoon]?
    var eatings: [Eating]?
    var getting: Getting?
    var wake: WakeTime?
    var barVibes: [BarVibe]?
    var cuisines: [Cuisine]?
    var touristy: Touristy?

    var allMornings: [Morning] { mornings?.isEmpty == false ? mornings! : [morning] }
    var allAfternoons: [Afternoon] { afternoons?.isEmpty == false ? afternoons! : [afternoon] }
    var allEatings: [Eating] { eatings?.isEmpty == false ? eatings! : [eating] }

    /// e.g. "Going out + Food + Live music · Big group · €€ dinners"
    func summary(currency: String) -> String {
        let weeks = bestWeeks.isEmpty ? "A bit of everything" : bestWeeks.map(\.title).joined(separator: " + ")
        let dinners = "\(MoneyFormat.tierTitle(dinnerLevel, code: currency)) dinners"
        return [weeks, company.short, dinners].joined(separator: " · ")
    }
}

/// Weights derived from the quiz. All values are 0…1 unless noted.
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
    /// Kinds of place picked in the quiz (bar vibes, cuisines), added to interest. 0…0.3.
    var kindBoost: [String: Double]

    static let neutral = QuizTaste(profile: nil)

    init(profile p: TasteProfile?) {
        var w: [PlaceCategory: Double] = [.coffee: 0.45, .food: 0.5, .sweet: 0.3, .bars: 0.45, .clubs: 0.3,
                                          .culture: 0.4, .outdoors: 0.4, .shops: 0.3]
        var scene = 0.15, locals = 0.0, group = 0.0, solo = 0.0, explore = 0.2, novelty = 0.1, saving = 0.0, lateB = 0.0
        var walk = 25
        var price: [PlaceCategory: Int] = [.coffee: 1, .food: 2, .sweet: 1, .bars: 2, .clubs: 2, .culture: 2, .outdoors: 0, .shops: 2]
        var kinds: [String: Double] = [:]
        func boost(_ list: [String], _ amount: Double) {
            for k in list { kinds[k] = min(0.3, (kinds[k] ?? 0) + amount) }
        }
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
                case .music: w[.clubs]! += 0.25; boost(["live music", "jazz", "live music bar"], 0.2)
                case .beach: w[.outdoors]! += 0.3; boost(["beach", "beach club"], 0.25)
                case .trips: explore += 0.2
                }
            }
            switch p.nightsOut {
            case 0: w[.bars]! -= 0.2; w[.clubs]! -= 0.3
            case 1: break
            case 2: w[.bars]! += 0.1; w[.clubs]! += 0.05
            case 3: w[.bars]! += 0.15; w[.clubs]! += 0.25; lateB += 0.3
            default: w[.bars]! += 0.2; w[.clubs]! += 0.35; lateB += 0.45
            }
            for m in p.allMornings {
                switch m {
                case .coffee: w[.coffee]! += 0.2
                case .active: w[.outdoors]! += 0.2; walk += 5
                case .pastries: w[.sweet]! += 0.25
                case .brunch: w[.food]! += 0.1; boost(["brunch", "breakfast", "brunch café"], 0.2)
                case .explore: explore += 0.2; w[.outdoors]! += 0.1
                case .study: w[.coffee]! += 0.15; boost(["café", "specialty coffee", "tea room", "bookshop"], 0.1)
                case .none: w[.coffee]! -= 0.1; lateB += 0.2; walk -= 5
                }
            }
            for a in p.allAfternoons {
                switch a {
                case .museum: w[.culture]! += 0.2
                case .wander: explore += 0.3; w[.outdoors]! += 0.05; walk += 5
                case .markets: w[.shops]! += 0.25
                case .green: w[.outdoors]! += 0.25
                case .cafe: w[.coffee]! += 0.15; boost(["bookshop", "tea room"], 0.1)
                case .beach: w[.outdoors]! += 0.2; boost(["beach"], 0.2)
                case .sights: scene += 0.25; w[.culture]! += 0.1
                case .sport: w[.outdoors]! += 0.15
                }
            }
            let eatings = p.allEatings
            for e in eatings {
                switch e {
                case .local: locals += 0.25
                case .cheapQuick: saving += 0.2; boost(["quick bite", "sandwiches", "kebab", "pizza"], 0.08)
                case .veg: boost(["vegan", "vegetarian", "salads"], 0.15)
                case .newEveryTime: novelty += 0.35
                case .street: boost(["food hall", "market", "quick bite"], 0.15); saving += 0.1
                case .sitDown: w[.food]! += 0.1
                case .healthy: boost(["salads", "vegan", "brunch"], 0.12)
                case .comfort: novelty -= 0.05; boost(["burgers", "pizza", "Italian"], 0.08)
                }
            }
            for v in p.barVibes ?? [] { boost(v.kinds, 0.22) }
            if p.barVibes?.contains(.dancing) == true { w[.clubs]! += 0.15; lateB += 0.15 }
            for c in p.cuisines ?? [] { boost(c.kinds, 0.18) }
            if p.diet == .halal { boost(Cuisine.middleEastern.kinds, 0.1) }
            for m in p.wantMore {
                switch m {
                case .neighbourhoods: explore += 0.35
                case .nightsOut: w[.bars]! += 0.15; w[.clubs]! += 0.1
                case .art: w[.culture]! += 0.2
                case .outside: w[.outdoors]! += 0.2
                case .newFood: w[.food]! += 0.15; novelty += 0.25
                case .locals: locals += 0.3
                case .saving: saving += 0.45
                case .music: boost(["live music", "jazz", "live music bar"], 0.15)
                case .fitness: w[.outdoors]! += 0.15
                case .trips: explore += 0.15
                case .coffee: w[.coffee]! += 0.15; boost(["specialty coffee"], 0.15)
                case .photos: boost(["viewpoint", "rooftop", "garden"], 0.15)
                }
            }
            switch p.company {
            case .solo: solo = 0.6
            case .bigGroup: group = 0.6
            case .roommates: group = 0.3
            case .locals: locals += 0.3
            case .closeFriends, .partner, .depends: break
            }
            switch p.touristy {
            case .avoid?: locals += 0.35; scene -= 0.1
            case .classics?: scene += 0.3
            case .mix?, nil: break
            }
            walk += p.getting?.extraMinutes ?? 0
            if !eatings.contains(.cheapQuick) || eatings.count > 1 { price[.food] = p.dinnerLevel }
            else { price[.food] = 1 }
            price[.bars] = p.nightLevel
            price[.clubs] = max(2, p.nightLevel)
            price[.coffee] = p.dinnerLevel >= 3 ? 2 : 1
        }
        category = w.mapValues { min(1, max(0.05, $0)) }
        priceLevel = price
        walkMinutes = max(10, walk)
        sceneNudge = min(1, max(0, scene))
        localsNudge = min(1, locals)
        groupBias = group
        soloBias = solo
        exploreBias = min(1, explore)
        noveltyBias = min(1, max(0, novelty))
        savingBias = min(1, saving)
        lateBias = min(1, lateB)
        kindBoost = kinds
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

extension TasteProfile {
    enum CodingKeys: String, CodingKey {
        case bestWeeks, company, nightsOut, morning, afternoon, eating, dinnerLevel, nightLevel, wantMore, diet, stepFree,
             mornings, afternoons, eatings, getting, wake, barVibes, cuisines, touristy
    }

    /// Answer by answer, so an option this version doesn't know (from a newer quiz) is skipped
    /// instead of losing the whole profile.
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bestWeeks = c.list(BestWeek.self, .bestWeeks) ?? []
        company = c.soft(Company.self, .company) ?? .depends
        nightsOut = c.soft(Int.self, .nightsOut) ?? 1
        morning = c.soft(Morning.self, .morning) ?? .coffee
        afternoon = c.soft(Afternoon.self, .afternoon) ?? .wander
        eating = c.soft(Eating.self, .eating) ?? .local
        dinnerLevel = c.soft(Int.self, .dinnerLevel) ?? 2
        nightLevel = c.soft(Int.self, .nightLevel) ?? 2
        wantMore = c.list(WantMore.self, .wantMore) ?? []
        diet = c.soft(Diet.self, .diet) ?? Diet.none
        stepFree = c.soft(Bool.self, .stepFree) ?? false
        mornings = c.list(Morning.self, .mornings)
        afternoons = c.list(Afternoon.self, .afternoons)
        eatings = c.list(Eating.self, .eatings)
        getting = c.soft(Getting.self, .getting)
        wake = c.soft(WakeTime.self, .wake)
        barVibes = c.list(BarVibe.self, .barVibes)
        cuisines = c.list(Cuisine.self, .cuisines)
        touristy = c.soft(Touristy.self, .touristy)
    }
}
