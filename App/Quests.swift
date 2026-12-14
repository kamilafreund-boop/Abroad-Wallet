import Foundation

// Side quests: three small challenges a week, a 5×5 bingo card for the city, streaks and
// badges. Almost everything is worked out from what the user already does in the app
// (visits, plans, journal, firsts, spending), so there's nothing extra to log. A bingo
// square can also be ticked by hand for things the app can't see.

struct QuestState: Codable, Hashable {
    /// Bingo squares ticked by hand, keyed "cityId:squareId".
    var manual: [String: Date] = [:]
    /// Quest, bingo and badge ids already celebrated, so each gets one banner.
    var celebrated: [String] = []
}

struct Quest: Identifiable {
    let id: String
    let title: String
    let detail: String
    let icon: String
    var done: Bool
    var progress: String?
}

struct BingoSquare: Identifiable {
    let id: String
    let title: String
    let icon: String
    var done: Bool
    var manual: Bool
}

struct QuestBadge: Identifiable {
    let id: String
    let title: String
    let detail: String
    let icon: String
    let earned: Bool
}

struct Streaks {
    var exploreDays = 0      // days in a row with something done (visit, finished plan, memory)
    var budgetWeeks = 0      // finished weeks in a row at or under the weekly figure
    var questWeeks = 0       // weeks in a row with all three quests done
    /// Weeks in a row you got out at least once. Forgiving: a quiet week can be skipped without losing it.
    var exploreWeeks = 0
    /// Free skips still in hand (one to start, one more for every four weeks of streak, up to three).
    var skipsLeft = 1
    /// Whether this week already counts.
    var thisWeekActive = false
}

@MainActor
struct QuestEngine {
    let store: AppStore
    let city: CityData
    let clock: CityClock
    let places: [String: Place]

    private var data: AppData { store.data }
    private var visits: [Visit] { data.visits.filter { $0.cityId == city.id } }

    // MARK: what happened in a stretch of time

    private struct Activity {
        var visits: [Visit] = []
        var donePlans: [PlanItem] = []
        var journal: [JournalEntry] = []
        var firsts: [String] = []
    }

    private func activity(from a: Date, to b: Date) -> Activity {
        var out = Activity()
        out.visits = visits.filter { $0.date >= a && $0.date < b }
        let aKey = clock.dayKey(a), bKey = clock.dayKey(b)
        out.donePlans = data.plan.filter { $0.done && $0.day >= aKey && $0.day < bKey }
        out.journal = data.journal.filter { $0.date >= a && $0.date < b }
        out.firsts = data.firsts.filter { $0.value >= a && $0.value < b }.map(\.key)
        return out
    }

    private func place(_ v: Visit) -> Place? { places[v.placeId] }

    /// Cuisine words that count as eating local in this country.
    private var localKinds: Set<String> {
        var s: Set<String> = ["local", "tapas"]
        let byCountry: [String: [String]] = [
            "Spain": ["Spanish", "tapas", "Basque", "Catalan", "Andalusian", "Galician"],
            "Italy": ["Italian", "pizza", "trattoria", "osteria"],
            "France": ["French", "crêpes", "bistro", "brasserie"],
            "Portugal": ["Portuguese"],
            "Greece": ["Greek"],
            "Germany": ["German", "beer garden"],
            "Austria": ["Austrian", "German"],
            "Czechia": ["Czech"],
            "Hungary": ["Hungarian"],
            "Poland": ["Polish"],
            "United Kingdom": ["British", "pub"],
            "Ireland": ["Irish", "pub"],
            "Netherlands": ["Dutch"],
            "Belgium": ["Belgian"],
            "Denmark": ["Danish"],
            "Sweden": ["Swedish"],
            "Japan": ["Japanese", "ramen", "sushi", "izakaya"],
            "Australia": ["Australian"],
        ]
        s.formUnion(byCountry[city.country] ?? [])
        return s
    }

    private func isLocalFood(_ v: Visit) -> Bool {
        (v.category == .food || v.kind == "pub") && localKinds.contains(v.kind)
    }

    // MARK: weekly quests

    private struct QuestTemplate {
        let id: String
        let title: String
        let detail: String
        let icon: String
        let check: (Activity, [Visit]) -> (Bool, String?)   // this week's activity, everything before it
    }

    private var templates: [QuestTemplate] {
        [
            QuestTemplate(id: "newArea", title: "Somewhere new", detail: "Spend time in a neighbourhood you haven't been to yet.", icon: "map") { a, before in
                let seen = Set(before.map(\.area))
                return (a.visits.contains { $0.area >= 0 && !seen.contains($0.area) } || a.donePlans.contains { $0.kind == .wander }, nil)
            },
            QuestTemplate(id: "culture", title: "Culture hit", detail: "A museum, gallery or show, ideally on a free day.", icon: "building.columns") { a, _ in
                (a.visits.contains { $0.category == .culture }, nil)
            },
            QuestTemplate(id: "local", title: "Eat like a local", detail: "Have a meal at a place serving the local food.", icon: "fork.knife") { a, _ in
                (a.visits.contains { isLocalFood($0) }, nil)
            },
            QuestTemplate(id: "sunset", title: "Catch a sunset", detail: "Be at a viewpoint or rooftop when the sun goes down.", icon: "sun.horizon") { a, _ in
                (a.visits.contains { $0.kind == "viewpoint" || $0.kind == "rooftop" } || a.donePlans.contains { $0.slot == DaySlot.sunset.rawValue } || a.firsts.contains("sunset"), nil)
            },
            QuestTemplate(id: "newCafe", title: "New café", detail: "Coffee somewhere you've never been.", icon: "cup.and.saucer") { a, before in
                let been = Set(before.map(\.placeId))
                return (a.visits.contains { $0.category == .coffee && !been.contains($0.placeId) }, nil)
            },
            QuestTemplate(id: "nightNew", title: "New night out", detail: "A bar or club you haven't tried.", icon: "moon.stars") { a, before in
                let been = Set(before.map(\.placeId))
                return (a.visits.contains { ($0.category == .bars || $0.category == .clubs) && !been.contains($0.placeId) }, nil)
            },
            QuestTemplate(id: "memory", title: "Keep a memory", detail: "Write a line, or add a photo, to your journal.", icon: "book") { a, _ in
                (!a.journal.isEmpty, nil)
            },
            QuestTemplate(id: "outside", title: "Touch grass", detail: "A park, garden, beach or long walk.", icon: "leaf") { a, _ in
                (a.visits.contains { $0.category == .outdoors } || a.donePlans.contains { $0.kind == .wander }, nil)
            },
            QuestTemplate(id: "three", title: "Three new places", detail: "Try three places you haven't been before.", icon: "sparkles") { a, before in
                let been = Set(before.map(\.placeId))
                let n = Set(a.visits.map(\.placeId)).subtracting(been).count
                return (n >= 3, "\(min(n, 3)) of 3")
            },
            QuestTemplate(id: "fullDay", title: "Live a planned day", detail: "Finish four stops from one Plan my day.", icon: "calendar.day.timeline.left") { a, _ in
                let byDay = Dictionary(grouping: a.donePlans.filter { $0.fullDay == true }, by: \.day)
                let best = byDay.values.map(\.count).max() ?? 0
                return (best >= 4, "\(min(best, 4)) of 4")
            },
            QuestTemplate(id: "first", title: "A new first", detail: "Tick off one of your firsts.", icon: "checkmark.seal") { a, _ in
                (!a.firsts.isEmpty, nil)
            },
            QuestTemplate(id: "market", title: "Market run", detail: "Browse a market or a vintage shop.", icon: "bag") { a, _ in
                (a.visits.contains { ["market", "vintage", "flea market", "food hall"].contains($0.kind) } || a.firsts.contains("market"), nil)
            },
        ]
    }

    /// Stable within a week and a city, different from week to week.
    private func pick(_ count: Int, weekStart: Date) -> [QuestTemplate] {
        var h: UInt64 = 1469598103934665603
        for b in (city.id + clock.dayKey(weekStart)).utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        var pool = templates
        var out: [QuestTemplate] = []
        while out.count < count && !pool.isEmpty {
            h = h &* 6364136223846793005 &+ 1442695040888963407
            out.append(pool.remove(at: Int(h >> 33) % pool.count))
        }
        return out
    }

    func quests(weekOf date: Date) -> [Quest] {
        let ws = clock.weekStart(date)
        let we = clock.addDays(7, to: ws)
        let a = activity(from: ws, to: we)
        let before = visits.filter { $0.date < ws }
        return pick(3, weekStart: ws).map { t in
            let (done, progress) = t.check(a, before)
            return Quest(id: "\(clock.dayKey(ws)):\(t.id)", title: t.title, detail: t.detail, icon: t.icon, done: done, progress: done ? nil : progress)
        }
    }

    var thisWeek: [Quest] { quests(weekOf: clock.now) }

    // MARK: bingo

    private struct SquareTemplate {
        let id: String
        let title: String
        let icon: String
        let available: (CityData) -> Bool
        let check: () -> Bool
    }

    private func visited(_ test: (Visit) -> Bool) -> Bool { visits.contains(where: test) }
    private func hasKind(_ kinds: Set<String>) -> (CityData) -> Bool { { c in c.places.contains { kinds.contains($0.kind) } } }

    private var squareTemplates: [SquareTemplate] {
        let explored = store.exploredAreas(cityId: city.id).count
        return [
            SquareTemplate(id: "rooftop", title: "A rooftop", icon: "building.2", available: hasKind(["rooftop"])) { visited { $0.kind == "rooftop" } },
            SquareTemplate(id: "market", title: "A market", icon: "basket", available: hasKind(["market", "food hall"])) { visited { $0.kind == "market" || $0.kind == "food hall" } || data.firsts["market"] != nil },
            SquareTemplate(id: "museum", title: "A museum", icon: "building.columns", available: hasKind(["museum"])) { visited { $0.kind == "museum" } },
            SquareTemplate(id: "gallery", title: "A gallery", icon: "photo.artframe", available: hasKind(["gallery", "arts centre"])) { visited { $0.kind == "gallery" || $0.kind == "arts centre" } },
            SquareTemplate(id: "viewpoint", title: "A viewpoint", icon: "binoculars", available: hasKind(["viewpoint"])) { visited { $0.kind == "viewpoint" } },
            SquareTemplate(id: "sunset", title: "Sunset spot", icon: "sun.horizon", available: { _ in true }) { data.firsts["sunset"] != nil || data.plan.contains { $0.done && $0.slot == DaySlot.sunset.rawValue } },
            SquareTemplate(id: "park", title: "A park or garden", icon: "leaf", available: hasKind(["park", "garden"])) { visited { $0.kind == "park" || $0.kind == "garden" } },
            SquareTemplate(id: "beach", title: "The beach", icon: "beach.umbrella", available: hasKind(["beach", "beach club"])) { visited { $0.kind == "beach" || $0.kind == "beach club" } },
            SquareTemplate(id: "live", title: "Live music", icon: "music.mic", available: hasKind(["live music", "jazz"])) { visited { $0.kind == "live music" || $0.kind == "jazz" } || data.firsts["live"] != nil },
            SquareTemplate(id: "club", title: "A club night", icon: "music.note", available: { c in c.places.contains { $0.category == .clubs } }) { visited { $0.category == .clubs } },
            SquareTemplate(id: "wine", title: "A wine bar", icon: "wineglass", available: hasKind(["wine bar"])) { visited { $0.kind == "wine bar" } },
            SquareTemplate(id: "cocktail", title: "A cocktail bar", icon: "takeoutbag.and.cup.and.straw", available: hasKind(["cocktail bar"])) { visited { $0.kind == "cocktail bar" } },
            SquareTemplate(id: "local", title: "The local dish", icon: "fork.knife", available: { _ in true }) { visited { isLocalFood($0) } || data.firsts["dish"] != nil },
            SquareTemplate(id: "bakery", title: "A bakery", icon: "birthday.cake", available: hasKind(["bakery", "pastry & dessert"])) { visited { $0.kind == "bakery" || $0.kind == "pastry & dessert" } },
            SquareTemplate(id: "icecream", title: "Ice cream", icon: "snowflake", available: hasKind(["ice cream"])) { visited { $0.kind == "ice cream" } },
            SquareTemplate(id: "coffee", title: "Specialty coffee", icon: "cup.and.saucer", available: hasKind(["specialty coffee"])) { visited { $0.kind == "specialty coffee" } },
            SquareTemplate(id: "books", title: "A bookshop", icon: "books.vertical", available: hasKind(["bookshop"])) { visited { $0.kind == "bookshop" } },
            SquareTemplate(id: "vintage", title: "Vintage find", icon: "tshirt", available: hasKind(["vintage", "records", "antiques"])) { visited { ["vintage", "records", "antiques"].contains($0.kind) } },
            SquareTemplate(id: "theatre", title: "A show", icon: "theatermasks", available: hasKind(["theatre", "cinema"])) { visited { $0.kind == "theatre" || $0.kind == "cinema" } },
            SquareTemplate(id: "free", title: "A free day out", icon: "gift", available: { _ in true }) { visited { v in places[v.placeId]?.free == true } },
            SquareTemplate(id: "areas5", title: "5 neighbourhoods", icon: "map", available: { c in c.areas.count >= 5 }) { explored >= 5 },
            SquareTemplate(id: "spot", title: "Your spot", icon: "star", available: { _ in true }) { visits.contains { store.isYourSpot($0.placeId) } },
            SquareTemplate(id: "trip", title: "A day trip", icon: "train.side.front.car", available: { _ in true }) { !data.trips.isEmpty || data.firsts["daytrip"] != nil },
            SquareTemplate(id: "words", title: "Order in the language", icon: "character.bubble", available: { _ in true }) { data.firsts["words"] != nil },
            SquareTemplate(id: "cook", title: "Cook from the market", icon: "frying.pan", available: { _ in true }) { data.firsts["cooked"] != nil },
            SquareTemplate(id: "solo", title: "A night out solo", icon: "person", available: { _ in true }) { data.firsts["solo"] != nil },
            SquareTemplate(id: "wander", title: "Wander, no plan", icon: "figure.walk", available: { _ in true }) { data.firsts["wander"] != nil || data.plan.contains { $0.kind == .wander && $0.done } },
            SquareTemplate(id: "photo", title: "A photo memory", icon: "camera", available: { _ in true }) { data.journal.contains { $0.photo != nil && !$0.sample } },
        ]
    }

    /// 25 squares: the centre is free ("You made it"), the rest are the city's first 24 that apply.
    var bingo: [BingoSquare] {
        let manual = data.quests?.manual ?? [:]
        var list = squareTemplates.filter { $0.available(city) }.prefix(24).map { t -> BingoSquare in
            let isManual = manual["\(city.id):\(t.id)"] != nil
            return BingoSquare(id: t.id, title: t.title, icon: t.icon, done: isManual || t.check(), manual: isManual)
        }
        list.insert(BingoSquare(id: "centre", title: "You made it", icon: "airplane.arrival", done: true, manual: false), at: min(12, list.count))
        return Array(list)
    }

    /// Completed rows, columns and diagonals.
    func lines(_ squares: [BingoSquare]) -> Int {
        guard squares.count == 25 else { return 0 }
        var n = 0
        for i in 0..<5 {
            if (0..<5).allSatisfy({ squares[i * 5 + $0].done }) { n += 1 }
            if (0..<5).allSatisfy({ squares[$0 * 5 + i].done }) { n += 1 }
        }
        if (0..<5).allSatisfy({ squares[$0 * 6].done }) { n += 1 }
        if (0..<5).allSatisfy({ squares[$0 * 4 + 4].done }) { n += 1 }
        return n
    }

    // MARK: streaks

    var streaks: Streaks {
        var s = Streaks()
        // days in a row (today or ending yesterday) with something done
        var active = Set<String>()
        for v in visits where !v.sample { active.insert(clock.dayKey(v.date)) }
        for p in data.plan where p.done && !p.sample { active.insert(p.day) }
        for j in data.journal where !j.sample { active.insert(clock.dayKey(j.date)) }
        // forgiving weekly streak: this week counts once you do something; until then it's still open
        var weeks = Set<String>()
        for key in active {
            if let d = clock.date(fromKey: key) { weeks.insert(clock.dayKey(clock.weekStart(d))) }
        }
        func allowed(_ n: Int) -> Int { min(3, 1 + n / 4) }
        let thisWeek = clock.weekStart(clock.now)
        s.thisWeekActive = weeks.contains(clock.dayKey(thisWeek))
        var w = s.thisWeekActive ? thisWeek : clock.addDays(-7, to: thisWeek)
        var counted = 0, used = 0, gap = 0
        for _ in 0..<60 {
            if weeks.contains(clock.dayKey(w)) {
                counted += 1; gap = 0
            } else if used < allowed(counted) {
                used += 1; gap += 1          // a quiet week, forgiven
            } else {
                break
            }
            w = clock.addDays(-7, to: w)
        }
        used -= gap                          // skips past the start of the run weren't really used
        s.exploreWeeks = counted
        s.skipsLeft = max(0, allowed(counted) - used)

        var day = clock.todayKey
        if !active.contains(day) { day = clock.addDays(-1, toKey: day) }
        while active.contains(day) && s.exploreDays < 400 {
            s.exploreDays += 1
            day = clock.addDays(-1, toKey: day)
        }
        // finished weeks in a row at or under the weekly figure
        let engine = BudgetEngine(settings: data.settings, expenses: data.expenses, jar: data.jar, clock: clock)
        for w in engine.weeks.filter({ $0.end <= clock.now }).reversed() {
            guard engine.spent(from: w.start, to: w.end) <= engine.allowance(for: w) + 0.5 else { break }
            s.budgetWeeks += 1
        }
        // weeks in a row with all three quests done (this week counts once it's done)
        var ws = clock.weekStart(clock.now)
        if !quests(weekOf: ws).allSatisfy(\.done) { ws = clock.addDays(-7, to: ws) }
        while s.questWeeks < 52 && quests(weekOf: ws).allSatisfy(\.done) && visits.contains(where: { $0.date < clock.addDays(7, to: ws) }) {
            s.questWeeks += 1
            ws = clock.addDays(-7, to: ws)
        }
        return s
    }

    // MARK: badges

    func badges(squares: [BingoSquare], streaks: Streaks) -> [QuestBadge] {
        let placesTried = Set(visits.filter { !$0.sample }.map(\.placeId)).count
        let areas = store.exploredAreas(cityId: city.id).count
        let firstsDone = Firsts.all.filter { data.firsts[$0.id] != nil }.count
        let lineCount = lines(squares)
        return [
            QuestBadge(id: "bingo1", title: "Bingo", detail: "A full line on your city bingo", icon: "square.grid.3x3.fill", earned: lineCount >= 1),
            QuestBadge(id: "blackout", title: "Blackout", detail: "Every square on the card", icon: "checkerboard.rectangle", earned: squares.count == 25 && squares.allSatisfy(\.done)),
            QuestBadge(id: "places10", title: "Regular explorer", detail: "10 different places", icon: "mappin.and.ellipse", earned: placesTried >= 10),
            QuestBadge(id: "places50", title: "Knows the city", detail: "50 different places", icon: "map.fill", earned: placesTried >= 50),
            QuestBadge(id: "areas10", title: "Neighbourhood hopper", detail: "10 neighbourhoods explored", icon: "figure.walk", earned: areas >= 10),
            QuestBadge(id: "streak7", title: "On a roll", detail: "Out and about 4 weeks in a row", icon: "flame", earned: streaks.exploreWeeks >= 4),
            QuestBadge(id: "streak12", title: "Here for it", detail: "A 12-week streak", icon: "flame.fill", earned: streaks.exploreWeeks >= 12),
            QuestBadge(id: "picks7", title: "Curious", detail: "7 daily picks revealed", icon: "sparkles.rectangle.stack", earned: (data.dailyPicks?.count ?? 0) >= 7),
            QuestBadge(id: "picks30", title: "Pick collector", detail: "30 daily picks revealed", icon: "rectangle.stack.fill", earned: (data.dailyPicks?.count ?? 0) >= 30),
            QuestBadge(id: "budget3", title: "Money smart", detail: "3 weeks in a row on budget", icon: "banknote", earned: streaks.budgetWeeks >= 3),
            QuestBadge(id: "quests3", title: "Quest streak", detail: "All quests done 3 weeks running", icon: "sparkles", earned: streaks.questWeeks >= 3),
            QuestBadge(id: "firsts", title: "All the firsts", detail: "Every first ticked off", icon: "checkmark.seal.fill", earned: firstsDone == Firsts.all.count),
        ]
    }
}

extension AppStore {
    func toggleBingo(cityId: String, squareId: String) {
        var q = data.quests ?? QuestState()
        let key = "\(cityId):\(squareId)"
        if q.manual[key] != nil { q.manual[key] = nil } else { q.manual[key] = Date() }
        data.quests = q
    }

    /// Returns true the first time an id is celebrated.
    func celebrateOnce(_ id: String) -> Bool {
        var q = data.quests ?? QuestState()
        guard !q.celebrated.contains(id) else { return false }
        q.celebrated.append(id)
        data.quests = q
        return true
    }
}
