import Foundation

/// A believable sample semester so every screen looks alive on first launch:
/// a few rated places, two journal memories with drawn placeholder art, small treat-jar
/// deposits, a partly done Firsts list and a couple of weeks of ordinary spending.
/// Everything is flagged `sample` and "Start with my own" removes it in one tap.
enum SampleData {
    @MainActor
    static func load(into store: AppStore, city: CityData, clock: CityClock, perEur: [String: Double]) {
        var d = store.data
        guard !d.hasSample else { return }
        let scale = city.cost * (perEur[city.currency] ?? 1)
        func amt(_ eur: Double) -> Double {
            let v = eur * scale
            if v >= 1000 { return (v / 100).rounded() * 100 }
            if v >= 100 { return (v / 10).rounded() * 10 }
            return (v * 2).rounded() / 2
        }
        let now = clock.now
        func daysAgo(_ n: Int, hour: Int = 13) -> Date {
            let base = clock.addDays(-n, to: clock.startOfDay(now))
            return base.addingTimeInterval(Double(hour) * 3600)
        }

        var used = Set<String>()
        func pick(_ test: (Place) -> Bool) -> Place? {
            let pool = city.places.filter { !used.contains($0.id) && test($0) }
                .sorted { ($0.wellKnown ? 1 : 0, $0.percentile) > ($1.wellKnown ? 1 : 0, $1.percentile) }
            guard let p = pool.prefix(6).randomElement() ?? pool.first else { return nil }
            used.insert(p.id)
            return p
        }

        let coffee = pick { $0.category == .coffee && !$0.chain && $0.area >= 0 }
        let bar = pick { $0.category == .bars && ($0.kind == "wine bar" || $0.kind == "cocktail bar" || $0.kind == "bar") && $0.area >= 0 }
        let food = pick { $0.category == .food && !$0.chain && $0.price <= 2 && $0.area >= 0 }
        let culture = pick { $0.category == .culture && $0.kind == "museum" }
        let club = pick { $0.category == .clubs && $0.wellKnown } ?? pick { $0.category == .clubs }
        let sweet = pick { $0.category == .sweet && !$0.chain }
        let view = pick { $0.kind == "viewpoint" } ?? pick { $0.category == .outdoors }

        func visit(_ p: Place?, _ r: Rating, _ ago: Int, hour: Int = 13) {
            guard let p else { return }
            d.visits.append(Visit(placeId: p.id, cityId: city.id, placeName: p.name, category: p.category, kind: p.kind, area: p.area, date: daysAgo(ago, hour: hour), rating: r, sample: true))
        }
        visit(coffee, .loved, 19, hour: 10); visit(coffee, .loved, 11, hour: 10); visit(coffee, .loved, 4, hour: 10)
        visit(bar, .loved, 15, hour: 21); visit(bar, .loved, 6, hour: 21)
        visit(food, .fine, 9, hour: 14)
        visit(culture, .loved, 12, hour: 12)
        visit(club, .fine, 7, hour: 23)
        visit(sweet, .meh, 3, hour: 17)
        visit(view, .loved, 13, hour: 18)

        for p in [pick { $0.kind == "rooftop" && $0.wellKnown } ?? pick { $0.kind == "rooftop" },
                  pick { $0.category == .food && $0.wellKnown },
                  pick { $0.category == .clubs && $0.wellKnown }].compactMap({ $0 }) {
            d.saved.append(SavedPlace(placeId: p.id, cityId: city.id, name: p.name, savedAt: daysAgo(10), sample: true))
        }

        if let view {
            d.journal.append(JournalEntry(date: daysAgo(13, hour: 19), placeId: view.id, placeName: view.name, with: "Maya and Jonas",
                                          line: "Watched the light go gold from up here. Nobody wanted to be the first to leave.", art: 0, firstId: "sunset", favourite: true, sample: true))
        }
        if let bar {
            d.journal.append(JournalEntry(date: daysAgo(6, hour: 22), placeId: bar.id, placeName: bar.name, with: "The program crowd",
                                          line: "Ordered for the whole table in the local language and nobody switched to English.", art: 1, firstId: "words", favourite: true, sample: true))
        }

        d.jar.deposits.append(JarDeposit(date: daysAgo(14), amount: amt(14), note: "Leftover from a quiet week", sample: true))
        d.jar.deposits.append(JarDeposit(date: daysAgo(7), amount: amt(9.5), note: "Leftover", sample: true))
        if d.jar.goal <= 0 {
            d.jar.goal = amt(80)
            d.jar.goalLabel = "A proper dinner somewhere special"
        }

        for f in ["market", "night", "sunset", "words"] where d.firsts[f] == nil {
            d.firsts[f] = daysAgo(Int.random(in: 6...18))
            d.sampleFirsts.append(f)
        }

        // two weeks of ordinary spending
        let pattern: [(Int, SpendCategory, Double, Place?)] = [
            (13, .groceries, 31, nil), (12, .coffee, 3.2, coffee), (12, .culture, 12, culture), (11, .coffee, 3.2, coffee),
            (10, .transport, 21, nil), (9, .eatingOut, 16, food), (8, .groceries, 26, nil), (7, .goingOut, 24, club),
            (6, .goingOut, 17, bar), (5, .home, 9, nil), (4, .coffee, 3.4, coffee), (3, .coffee, 4.5, sweet),
            (2, .groceries, 28.5, nil), (1, .eatingOut, 13, nil), (0, .coffee, 2.8, nil),
        ]
        for (ago, cat, eur, place) in pattern {
            d.expenses.append(Expense(date: daysAgo(ago, hour: ago == 0 ? max(9, min(clock.minuteOfDay / 60, 11)) : 14), amount: amt(eur), category: cat,
                                      note: "", placeId: place?.id, placeName: place?.name, sample: true))
        }

        // something already on today's plan
        let dinnerPlace: (Place) -> Bool = { $0.category == .food && !["brunch", "breakfast", "food hall"].contains($0.kind) && !$0.chain }
        if let dinner = d.saved.compactMap({ s in city.places.first { $0.id == s.placeId && dinnerPlace($0) } }).first
            ?? pick({ dinnerPlace($0) && $0.price == 2 && $0.area >= 0 }) ?? food {
            d.plan.append(PlanItem(day: clock.todayKey, start: 20 * 60 + 30, end: 22 * 60, kind: .place, title: dinner.name, placeId: dinner.id,
                                   areaName: city.areaName(dinner.area), note: "Booked for four", sample: true))
        }

        d.hasSample = true
        store.data = d
    }
}
