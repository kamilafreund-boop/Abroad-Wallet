import Foundation

// "Plan my day": a whole day, morning to night, built from the same scoring the rest of the
// app uses. Each stop is picked for its slot (breakfast, lunch, drinks…), stays a short walk
// from the stop before, is open at that time when hours are known, and the day as a whole
// fits the day's money. What the user finishes, swaps or removes is kept as PlanFeedback and
// flows back into LearnedTaste (what they like) and LearnedHabits (when they do things),
// so the next plan is a little more theirs.

enum DaySlot: String, Codable, CaseIterable, Identifiable {
    case breakfast, morning, lunch, afternoon, pause, sunset, dinner, night, late
    var id: String { rawValue }

    var title: String {
        switch self {
        case .breakfast: return "Breakfast"
        case .morning: return "Morning"
        case .lunch: return "Lunch"
        case .afternoon: return "Afternoon"
        case .pause: return "A pause"
        case .sunset: return "Sunset"
        case .dinner: return "Dinner"
        case .night: return "Drinks"
        case .late: return "Late"
        }
    }

    /// Where a learned time for this slot may sensibly fall.
    var window: ClosedRange<Int> {
        switch self {
        case .breakfast: return (7 * 60)...(12 * 60)
        case .morning: return (8 * 60)...(13 * 60)
        case .lunch: return (11 * 60 + 30)...(16 * 60)
        case .afternoon: return (13 * 60)...(18 * 60)
        case .pause: return (15 * 60)...(19 * 60)
        case .sunset: return (16 * 60)...(22 * 60)
        case .dinner: return (18 * 60)...(23 * 60)
        case .night: return (19 * 60 + 30)...(24 * 60)
        case .late: return (22 * 60 + 30)...(26 * 60)
        }
    }
}

enum DayPace: String, CaseIterable, Identifiable {
    case easy, full
    var id: String { rawValue }
    var title: String { self == .easy ? "Easy pace" : "Full day" }
}

enum FeedbackOutcome: String, Codable {
    case done, swapped, removed
}

/// One thing the user did with a planned stop. Stored on the phone with the rest of their data.
struct PlanFeedback: Codable, Hashable {
    var placeId: String
    var cityId: String
    var category: PlaceCategory
    var kind: String
    var area: Int
    var slot: String?
    var minute: Int
    var outcome: FeedbackOutcome
    var date: Date
}

// MARK: - Habits: when the user actually does things

struct LearnedHabits {
    /// Learned start time per slot, in minutes after midnight.
    var typical: [DaySlot: Int] = [:]
    /// How many timed things this is learned from.
    var samples = 0

    init() {}

    init(data: AppData, cityId: String, tz: TimeZone) {
        var times: [DaySlot: [Int]] = [:]
        func slot(for category: PlaceCategory, kind: String, minute m: Int) -> DaySlot? {
            switch category {
            case .coffee, .sweet: return m < 12 * 60 ? .breakfast : .pause
            case .food:
                if ["brunch", "breakfast"].contains(kind) || m < 11 * 60 { return .breakfast }
                return m < 17 * 60 ? .lunch : .dinner
            case .bars: return m >= 17 * 60 ? .night : nil
            case .clubs: return m >= 21 * 60 || m < 5 * 60 ? .late : nil
            case .culture, .shops: return m < 13 * 60 ? .morning : .afternoon
            case .outdoors: return kind == "viewpoint" && m >= 16 * 60 ? .sunset : (m < 13 * 60 ? .morning : .afternoon)
            }
        }
        for v in data.visits where v.cityId == cityId && !v.sample {
            var m = CityClock(tz: tz, now: v.date).minuteOfDay
            if m < 5 * 60 { m += 1440 }   // a club at 01:00 belongs to the night before
            if let s = slot(for: v.category, kind: v.kind, minute: m) { times[s, default: []].append(m) }
        }
        for d in data.detectedVisits ?? [] where d.cityId == cityId && d.notMe != true {
            guard let c = d.category, let k = d.kind else { continue }
            var m = CityClock(tz: tz, now: d.arrival).minuteOfDay
            if m < 5 * 60 { m += 1440 }
            if let s = slot(for: c, kind: k, minute: m) { times[s, default: []].append(m) }
        }
        for f in data.planFeedback ?? [] where f.cityId == cityId && f.outcome == .done {
            let s = f.slot.flatMap(DaySlot.init(rawValue:)) ?? slot(for: f.category, kind: f.kind, minute: f.minute)
            if let s { times[s, default: []].append(f.minute) }
        }
        for (s, list) in times where list.count >= 3 {
            let sorted = list.sorted()
            let median = sorted[sorted.count / 2]
            let rounded = Int((Double(median) / 15).rounded()) * 15
            typical[s] = min(s.window.upperBound, max(s.window.lowerBound, rounded))
        }
        samples = times.values.reduce(0) { $0 + $1.count }
    }

    /// e.g. "Dinner around 21:00 · drinks from 23:00"
    var summary: String? {
        var bits: [String] = []
        if let b = typical[.breakfast] { bits.append("breakfast around \(hhmm(b))") }
        if let l = typical[.lunch] { bits.append("lunch around \(hhmm(l))") }
        if let d = typical[.dinner] { bits.append("dinner around \(hhmm(d))") }
        if let n = typical[.night] { bits.append("drinks from \(hhmm(n))") }
        guard !bits.isEmpty else { return nil }
        return bits.prefix(3).joined(separator: ", ")
    }
}

// MARK: - The planner

struct DayPlanner {
    let city: CityData
    let data: AppData
    let rec: Recommender
    let clock: CityClock
    let home: (lat: Double, lon: Double)
    /// The most the day should cost, per person. nil when no budget is set.
    let cap: Double?
    let habits: LearnedHabits

    struct Stop: Identifiable {
        let slot: DaySlot
        let place: Place
        let start: Int
        let end: Int
        let reason: String
        var id: String { slot.rawValue + place.id }
    }

    /// Places (and names) to leave out, e.g. ones already used on earlier days of a trip.
    var alreadyUsed: Set<String> = []
    var alreadyNames: Set<String> = []

    init(city: CityData, data: AppData, rec: Recommender, clock: CityClock, home: (lat: Double, lon: Double), cap: Double?) {
        self.city = city
        self.data = data
        self.rec = rec
        self.clock = clock
        self.home = home
        self.cap = cap
        self.habits = LearnedHabits(data: data, cityId: city.id, tz: city.timeZone)
    }

    private var profile: TasteProfile? { data.profile }

    // MARK: times

    /// Lunch and dinner run later in some countries; learned times win once there are enough of them.
    private var localMeals: (lunch: Int, dinner: Int) {
        switch city.country {
        case "Spain": return (14 * 60 + 30, 21 * 60 + 15)
        case "Italy", "Greece", "Portugal": return (13 * 60 + 30, 20 * 60 + 30)
        case "France", "Belgium": return (13 * 60, 20 * 60)
        default: return (12 * 60 + 30, 19 * 60 + 30)
        }
    }

    func sunsetMinute(day: String) -> Int? {
        guard let date = clock.date(fromKey: day)?.addingTimeInterval(12 * 3600),
              case .time(let t) = Sun.sunset(on: date, lat: city.centerLat, lon: city.centerLon, tz: city.timeZone) else { return nil }
        return CityClock(tz: city.timeZone, now: t).minuteOfDay
    }

    private func weekday(_ day: String) -> Int {
        clock.weekdayIndex(clock.date(fromKey: day) ?? clock.now)
    }

    typealias Slot = (slot: DaySlot, start: Int, end: Int)

    /// The day's slots with start and end times, before any place is chosen.
    func schedule(day: String, pace: DayPace, nightOut: Bool) -> [Slot] {
        let morning = profile?.morning ?? .coffee
        let meals = localMeals
        let wd = weekday(day)
        let weekend = wd >= 5
        var out: [Slot] = []

        let noMorning = morning == .none
        let breakfastDefault = noMorning ? 11 * 60 : (morning == .active ? 8 * 60 + 30 : (weekend ? 10 * 60 : 9 * 60 + 15))
        let breakfast = habits.typical[.breakfast] ?? profile?.wake?.breakfastMinute ?? breakfastDefault
        out.append((.breakfast, breakfast, breakfast + (noMorning ? 75 : 60)))

        let lunch = habits.typical[.lunch] ?? (noMorning ? max(meals.lunch, 14 * 60 + 30) : meals.lunch)
        if !noMorning && lunch - (breakfast + 60) >= 100 {
            let s = breakfast + 75
            out.append((.morning, s, min(s + 120, lunch - 15)))
        }
        out.append((.lunch, lunch, lunch + 75))

        let dinner = habits.typical[.dinner] ?? meals.dinner
        let afternoonStart = lunch + 90
        var afternoonEnd = min(afternoonStart + 120, dinner - 60)
        let sunset = sunsetMinute(day: day)
        var sunsetSlot: (Int, Int)?
        if let sunset {
            let s = sunset - 30
            if s >= afternoonStart + 60 && s + 50 <= dinner - 15 {
                sunsetSlot = (s, s + 50)
                afternoonEnd = min(afternoonEnd, s - 15)
            }
        }
        if afternoonEnd - afternoonStart >= 60 {
            out.append((.afternoon, afternoonStart, afternoonEnd))
        }
        if pace == .full {
            let p = afternoonEnd + 15
            let limit = sunsetSlot?.0 ?? dinner
            if limit - p >= 55 { out.append((.pause, p, p + 45)) }
        }
        if let ss = sunsetSlot { out.append((.sunset, ss.0, ss.1)) }
        out.append((.dinner, dinner, dinner + 90))

        if nightOut {
            let night = max(habits.typical[.night] ?? 0, dinner + 105)
            out.append((.night, night, night + 105))
            let likesClubs = (rec.quiz.category[.clubs] ?? 0) >= 0.45 || (profile?.nightsOut ?? 1) >= 2 || (rec.learned.category[.clubs] ?? 0) > 0.2
            let clubNight = wd == 3 || wd == 4 || wd == 5
            if pace == .full && likesClubs && clubNight {
                let late = max(habits.typical[.late] ?? 0, night + 120)
                out.append((.late, late, late + 150))
            }
        }
        return out
    }

    // MARK: choosing places

    private static let morningFoodKinds: Set<String> = ["brunch", "breakfast"]

    private func fits(_ p: Place, _ slot: DaySlot) -> Bool {
        switch slot {
        case .breakfast:
            let m = profile?.morning ?? .coffee
            switch m {
            case .pastries: return (p.category == .sweet && ["bakery", "pastry & dessert"].contains(p.kind)) || p.category == .coffee
            case .none, .brunch: return (p.category == .food && Self.morningFoodKinds.contains(p.kind)) || p.kind == "brunch café"
            default: return p.category == .coffee || (p.category == .food && Self.morningFoodKinds.contains(p.kind))
            }
        case .morning:
            if profile?.allMornings.contains(.active) == true { return p.category == .outdoors && p.kind != "viewpoint" }
            return [.culture, .outdoors, .shops].contains(p.category) && p.kind != "cinema" && p.kind != "theatre"
        case .lunch:
            return p.category == .food && !Self.morningFoodKinds.contains(p.kind) && p.kind != "fine dining"
        case .afternoon:
            return [.culture, .outdoors, .shops].contains(p.category) && p.kind != "viewpoint"
        case .pause:
            return p.category == .coffee || (p.category == .sweet && p.kind != "chocolate")
        case .sunset:
            return p.kind == "viewpoint" || ((p.kind == "beach" || p.kind == "park") && p.percentile >= 85) || (p.kind == "rooftop")
        case .dinner:
            return p.category == .food && !Self.morningFoodKinds.contains(p.kind) && !["quick bite", "sandwiches", "kebab"].contains(p.kind)
        case .night:
            return p.category == .bars
        case .late:
            return p.category == .clubs
        }
    }

    /// Is it open at `minute` on `weekday`? nil when the map has no hours for it.
    static func isOpen(_ p: Place, weekday: Int, minute: Int) -> Bool? {
        guard let week = p.week, !week.isEmpty else { return nil }
        let prev = (weekday + 6) % 7
        for iv in week where iv.count == 3 {
            if iv[0] == weekday && iv[1] <= minute && minute < iv[2] { return true }
            if iv[0] == prev && iv[2] > 1440 && minute < iv[2] - 1440 { return true }
            if minute >= 1440 && iv[0] == (weekday + 1) % 7 && iv[1] <= minute - 1440 && minute - 1440 < iv[2] { return true }
        }
        return false
    }

    /// Places the planner leaves out: skipped, rated meh, recently removed or swapped, or visited this week.
    private var blocked: Set<String> {
        var s = Set(data.skipped.keys)
        let weekAgo = clock.now.addingTimeInterval(-7 * 86400)
        let monthAgo = clock.now.addingTimeInterval(-30 * 86400)
        for v in data.visits where v.cityId == city.id {
            if v.rating == .meh || v.date > weekAgo { s.insert(v.placeId) }
        }
        for f in data.planFeedback ?? [] where f.cityId == city.id && f.outcome != .done && f.date > monthAgo {
            s.insert(f.placeId)
        }
        return s
    }

    private func walkMinutes(_ p: Place, from: (lat: Double, lon: Double)) -> Int {
        Geo.walkMinutes(Geo.metres(from.lat, from.lon, p.lat, p.lon))
    }

    /// Ranked candidates for one slot, best first.
    func candidates(for slot: DaySlot, day: String, minute: Int, from: (lat: Double, lon: Double),
                    avoid: Set<String>, avoidCategories: Set<PlaceCategory> = [], avoidNames: Set<String> = [], vary: Bool = false) -> [(Place, Double)] {
        let wd = weekday(day)
        let saved = Set(data.saved.filter { $0.cityId == city.id }.map(\.placeId))
        // places the phone noticed you going back to: your regular café, your usual bar
        var noticed: [String: Int] = [:]
        for d in data.detectedVisits ?? [] where d.cityId == city.id && d.notMe != true {
            if let id = d.placeId { noticed[id, default: 0] += 1 }
        }
        let skip = blocked.union(avoid)
        let reach = slot == .late || slot == .sunset ? 45 : (slot == .night ? 30 : 25)
        var pool: [Place] = []
        var wider: [Place] = []
        for p in city.places where fits(p, slot) && !skip.contains(p.id) && !avoidCategories.contains(p.category) && !avoidNames.contains(p.foldedName) {
            if Self.isOpen(p, weekday: wd, minute: minute + 15) == false { continue }
            if walkMinutes(p, from: from) <= reach { pool.append(p) } else { wider.append(p) }
        }
        if pool.count < 3 { pool += wider }
        return pool.map { p -> (Place, Double) in
            var s = rec.score(p, mode: .everyday, minute: minute)
            let walk = Double(walkMinutes(p, from: from))
            s -= 0.012 * max(0, walk - 8)
            if saved.contains(p.id) { s += 0.12 }
            if (slot == .breakfast || slot == .pause) && rec.data.visits.contains(where: { $0.placeId == p.id && $0.rating == .loved }) { s += 0.05 }
            if slot == .lunch && p.price >= 3 { s -= 0.08 }
            if let n = noticed[p.id], n >= 2, slot == .breakfast || slot == .pause || slot == .night { s += min(0.1, 0.03 * Double(n)) }
            if Self.isOpen(p, weekday: wd, minute: minute + 15) == true { s += 0.03 }
            if let date = clock.date(fromKey: day), Deals.freeAt(p, city: city, date: date, minute: minute + 15, clock: clock, young: false) != nil { s += 0.15 }
            if vary { s += Double.random(in: 0...0.07) }
            return (p, s)
        }
        .sorted { $0.1 > $1.1 }
    }

    /// What a stop costs at that time: nothing during a free slot, the token price during a €1 one.
    func spend(_ p: Place, day: String, minute: Int) -> Double {
        if p.free { return 0 }
        if let date = clock.date(fromKey: day), let deal = Deals.freeAt(p, city: city, date: date, minute: minute + 15, clock: clock, young: false) {
            return deal.price ?? 0
        }
        return p.spend
    }

    private func reason(_ p: Place, slot: DaySlot, day: String? = nil, minute: Int? = nil) -> String {
        if let day, let minute, let date = clock.date(fromKey: day),
           let deal = Deals.freeAt(p, city: city, date: date, minute: minute + 15, clock: clock, young: false) {
            return deal.price == nil ? "It's free at this time: \(deal.title.lowercased())." : "Only \(MoneyFormat.string(deal.price ?? 0, code: city.currency)) at this time."
        }
        if data.saved.contains(where: { $0.placeId == p.id }) { return "It's on your Want list." }
        let times = (data.detectedVisits ?? []).filter { $0.placeId == p.id && $0.notMe != true }.count
        if times >= 2 { return "You keep going back here." }
        return rec.reason(p, mode: .everyday, context: .forYou)
    }

    /// Plans the day. `from` is the earliest minute to plan from (now, for today); `busy` are
    /// times the user already has plans, which the planner works around.
    func plan(day: String, pace: DayPace, nightOut: Bool, from: Int?, busy: [(Int, Int)], vary: Bool) -> [Stop] {
        var slots = schedule(day: day, pace: pace, nightOut: nightOut)
        if let from {
            let start = ((from + 29) / 30) * 30
            slots = slots.compactMap { s -> Slot? in
                if s.end <= start + 20 { return nil }
                if s.start < start { return (s.slot, start, max(s.end, start + 45)) }
                return s
            }
        }
        // leave the user's own plans alone
        slots = slots.filter { s in !busy.contains { b in min(s.end, b.1) - max(s.start, b.0) > 30 } }

        var stops: [Stop] = []
        var used = alreadyUsed
        var usedNames = alreadyNames    // two branches of the same chain still count as a repeat
        var here = home
        var dayCategories: [DaySlot: PlaceCategory] = [:]
        for s in slots {
            var avoidCats: Set<PlaceCategory> = []
            if s.slot == .afternoon, let c = dayCategories[.morning] { avoidCats.insert(c) }
            let ranked = candidates(for: s.slot, day: day, minute: s.start, from: here, avoid: used, avoidCategories: avoidCats, avoidNames: usedNames, vary: vary)
            guard let best = (vary ? ranked.prefix(4).randomElement() : ranked.first)?.0 else { continue }
            stops.append(Stop(slot: s.slot, place: best, start: s.start, end: s.end, reason: reason(best, slot: s.slot, day: day, minute: s.start)))
            used.insert(best.id)
            usedNames.insert(best.foldedName)
            dayCategories[s.slot] = best.category
            here = (lat: best.lat, lon: best.lon)
        }
        return fitToBudget(stops, day: day)
    }

    /// Swaps the dearest stops for cheaper ones nearby until the day fits the money; drops
    /// the optional extras last.
    private func fitToBudget(_ input: [Stop], day: String) -> [Stop] {
        guard let cap else { return input }
        var stops = input
        func total() -> Double { stops.reduce(0) { $0 + spend($1.place, day: day, minute: $1.start) } }
        var tries = 0
        while total() > cap * 1.05 && tries < 8 {
            tries += 1
            guard let i = stops.indices.max(by: { spend(stops[$0].place, day: day, minute: stops[$0].start) < spend(stops[$1].place, day: day, minute: stops[$1].start) }) else { break }
            let s = stops[i]
            let prev: (lat: Double, lon: Double) = i > 0 ? (lat: stops[i - 1].place.lat, lon: stops[i - 1].place.lon) : home
            let used = Set(stops.map(\.place.id)).union(alreadyUsed)
            let names = Set(stops.map(\.place.foldedName)).union(alreadyNames)
            let cheaper = candidates(for: s.slot, day: day, minute: s.start, from: prev, avoid: used, avoidNames: names)
                .prefix(25)
                .first { spend($0.0, day: day, minute: s.start) < spend(s.place, day: day, minute: s.start) * 0.75 }
            if let c = cheaper?.0 {
                stops[i] = Stop(slot: s.slot, place: c, start: s.start, end: s.end, reason: reason(c, slot: s.slot, day: day, minute: s.start))
            } else {
                break
            }
        }
        for extra in [DaySlot.late, .pause, .night] where total() > cap * 1.05 {
            stops.removeAll { $0.slot == extra }
        }
        return stops
    }

    /// The next-best place for one slot, for "Swap".
    func alternative(slot: DaySlot, day: String, minute: Int, from: (lat: Double, lon: Double), avoid: Set<String>, avoidNames: Set<String> = [], budgetLeft: Double?) -> Place? {
        let ranked = candidates(for: slot, day: day, minute: minute, from: from, avoid: avoid, avoidNames: avoidNames)
        let affordable = ranked.filter { budgetLeft == nil || $0.0.free || $0.0.spend <= max(budgetLeft ?? 0, 0) * 1.1 }
        return (affordable.isEmpty ? ranked : affordable).prefix(3).randomElement()?.0
    }
}

// MARK: - Recording what the user does with a plan

extension AppStore {
    func recordPlanFeedback(_ item: PlanItem, place: Place, outcome: FeedbackOutcome) {
        var list = data.planFeedback ?? []
        list.append(PlanFeedback(placeId: place.id, cityId: cityId, category: place.category, kind: place.kind, area: place.area,
                                 slot: item.slot, minute: item.start, outcome: outcome, date: Date()))
        if list.count > 400 { list.removeFirst(list.count - 400) }
        data.planFeedback = list
    }

    /// Undoing "Mark done" takes back what it taught.
    func undoDoneFeedback(_ item: PlanItem) {
        guard let pid = item.placeId, var list = data.planFeedback,
              let i = list.lastIndex(where: { $0.placeId == pid && $0.outcome == .done && $0.minute == item.start }) else { return }
        list.remove(at: i)
        data.planFeedback = list
    }
}
