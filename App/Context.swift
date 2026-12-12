import SwiftUI

/// Per-render bundle of what nearly every screen needs: the city, its clock, the money
/// formatter, this week's budget snapshot and a recommender. Cheap to build.
@MainActor
struct Ctx {
    let store: AppStore
    let cities: CityStore
    let city: CityData?
    let clock: CityClock
    let money: MoneyFormat
    let budget: BudgetSnapshot

    init(_ store: AppStore, _ cities: CityStore, now: Date = Date()) {
        self.store = store
        self.cities = cities
        self.city = cities.city
        let tz = cities.city?.timeZone ?? TimeZone(identifier: cities.entry(store.cityId)?.tz ?? "") ?? .current
        self.clock = CityClock(tz: tz, now: now)
        let local = cities.city?.currency ?? cities.entry(store.cityId)?.currency ?? "EUR"
        let s = store.data.settings
        let rate = cities.fxRate(local: local, home: s.homeCurrency, custom: s.customRate)
        self.money = MoneyFormat(local: local, home: s.homeCurrency, showHome: s.showHome && local != s.homeCurrency, rate: rate)
        self.budget = BudgetEngine(settings: s, expenses: store.data.expenses, jar: store.data.jar, clock: clock).snapshot()
    }

    var currency: String { money.local }

    func recommender(group: Bool? = nil) -> Recommender? {
        guard let city else { return nil }
        return Recommender(city: city, data: store.data, budget: budget, clock: clock, money: money, places: cities.places, groupOverride: group)
    }

    var home: (lat: Double, lon: Double) {
        guard let city else { return (0, 0) }
        if let h = store.data.settings.homeArea, city.areas.indices.contains(h) { return (city.areas[h].y, city.areas[h].x) }
        return (city.centerLat, city.centerLon)
    }

    var homeName: String {
        guard let city, let h = store.data.settings.homeArea, let n = city.areaName(h) else { return "the centre" }
        return n
    }

    func walk(_ p: Place) -> Int { Geo.walkMinutes(Geo.metres(home.lat, home.lon, p.lat, p.lon)) }

    func areaName(_ p: Place) -> String? { city?.areaName(p.area) }

    func spendText(_ p: Place, group: Bool = false) -> String {
        if p.free || p.spend <= 0 { return "Free" }
        if group { return "≈ \(money(p.spend)) each · \(money(p.spend * 6)) for six" }
        return "≈ \(money(p.spend)) a head"
    }

    func tier(_ p: Place) -> String { MoneyFormat.tier(p.price, code: currency) }

    /// "€€ ≈ €15–30 a head (estimate)"
    func bandText(_ p: Place) -> String? {
        guard let city, let (lo, hi) = city.band(p.category, level: p.price) else { return nil }
        return "\(tier(p)) ≈ \(money(lo))–\(money(hi)) a head"
    }

    func openState(_ p: Place) -> OpenState { Hours.state(for: p, clock: clock) }

    var sunset: Sun.Event? {
        guard let city else { return nil }
        return Sun.sunset(on: clock.now, lat: city.centerLat, lon: city.centerLon, tz: city.timeZone)
    }

    var sunsetMinute: Int? {
        if case .time(let t)? = sunset { return CityClock(tz: clock.tz, now: t).minuteOfDay }
        return nil
    }

    var leftLabel: String {
        guard budget.isSet else { return "—" }
        return money(budget.left)
    }
}

struct PlaceRef: Identifiable, Hashable {
    let place: Place
    var id: String { place.id }
}
