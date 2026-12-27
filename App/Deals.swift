import Foundation

// Student deals and free days, from PlaceData/deals.json (bundled, checked against official
// sources on its "verified" date, each with its source link). Country rules are tips for the
// whole city; place rules attach to named places and carry free time slots that the place
// card, Discover and the day planner all use.

struct DealSlot: Decodable, Hashable {
    let days: [Int]          // 0 = Monday … 6 = Sunday
    let start: Int           // minutes after midnight
    let end: Int
    let nth: Int?            // 1 = first, 3 = third, -1 = last of the month
    let months: [Int]?       // 1–12; nil = every month
    let youth: Bool?         // free only for the young (e.g. EEA under 26)
}

struct PlaceDeal: Decodable, Identifiable, Hashable {
    let id: String
    let city: String?
    let country: String?
    let match: [String]
    let title: String
    let detail: String
    let student: Bool?
    let price: Double?       // e.g. €1 Sundays; nil = free
    let free: [DealSlot]?
    let source: String
}

struct CountryDeal: Decodable, Hashable, Identifiable {
    let country: String
    let title: String
    let detail: String
    let source: String
    var id: String { country + title }
}

struct DealsFile: Decodable {
    let verified: String
    let countries: [CountryDeal]
    let places: [PlaceDeal]
}

enum Deals {
    /// The newest list the app has: the one downloaded most recently, or the one built into the app,
    /// whichever was checked later.
    static var file: DealsFile? {
        if loaded == nil { loaded = newestLocal() }
        return loaded ?? nil
    }
    nonisolated(unsafe) private static var loaded: DealsFile??

    /// Updated daily in the app's GitHub repo; the app checks once a day and keeps the last copy.
    static let remoteURL = URL(string: "https://raw.githubusercontent.com/kamilafreund-boop/Abroad-Wallet/main/PlaceData/deals.json")!

    private static var cacheURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SemesterWallet", isDirectory: true)
            .appendingPathComponent("deals.json")
    }

    private static func newestLocal() -> DealsFile? {
        let bundled = Bundle.main.resourceURL.flatMap { try? Data(contentsOf: $0.appendingPathComponent("PlaceData/deals.json")) }
            .flatMap { try? JSONDecoder().decode(DealsFile.self, from: $0) }
        let cached = (try? Data(contentsOf: cacheURL)).flatMap { try? JSONDecoder().decode(DealsFile.self, from: $0) }
        guard let cached else { return bundled }
        guard let bundled else { return cached }
        return cached.verified >= bundled.verified ? cached : bundled
    }

    /// Fetches the latest list at most once a day. Keeps what it has if anything goes wrong.
    static func refreshIfNeeded() async {
        let key = "deals.lastFetch"
        if let last = UserDefaults.standard.object(forKey: key) as? Date, Date().timeIntervalSince(last) < 20 * 3600 { return }
        var request = URLRequest(url: remoteURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let result = try? await URLSession.shared.data(for: request),
              (result.1 as? HTTPURLResponse)?.statusCode == 200,
              let fresh = try? JSONDecoder().decode(DealsFile.self, from: result.0),
              !fresh.places.isEmpty else { return }
        UserDefaults.standard.set(Date(), forKey: key)
        if let current = await MainActor.run(body: { file }), fresh.verified < current.verified { return }
        try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? result.0.write(to: cacheURL, options: [.atomic])
        await MainActor.run {
            loaded = fresh
            cache = [:]
        }
    }

    static var verified: String { file?.verified ?? "" }

    /// Lowercase, accents off, punctuation to spaces, padded so matches land on whole words.
    static func normalise(_ s: String) -> String {
        let folded = s.folded.lowercased()
        var out = ""
        for ch in folded {
            if ch.isLetter || ch.isNumber { out.append(ch) } else { out.append(" ") }
        }
        return " " + out.split(separator: " ").joined(separator: " ") + " "
    }

    private static func matches(_ pattern: String, _ name: String) -> Bool {
        if pattern.hasPrefix("=") { return normalise(String(pattern.dropFirst())) == normalise(name) }
        return normalise(name).contains(normalise(pattern))
    }

    private static let skipCategories: Set<PlaceCategory> = [.food, .bars, .clubs, .coffee, .sweet, .shops]

    nonisolated(unsafe) private static var cache: [String: [PlaceDeal]] = [:]

    /// Deals for a place in a city (cached per place).
    static func forPlace(_ p: Place, city: CityData) -> [PlaceDeal] {
        let key = city.id + ":" + p.id
        if let hit = cache[key] { return hit }
        var out: [PlaceDeal] = []
        if !skipCategories.contains(p.category), let file {
            let names = [p.name] + (p.localName.map { [$0] } ?? [])
            for d in file.places where d.city == city.id || (d.city == nil && d.country == city.country) {
                if d.match.contains(where: { m in names.contains { matches(m, $0) } }) { out.append(d) }
            }
        }
        cache[key] = out
        return out
    }

    static func forCountry(_ country: String) -> [CountryDeal] {
        file?.countries.filter { $0.country == country } ?? []
    }

    // MARK: time

    /// Does `slot` apply on this calendar day?
    static func applies(_ slot: DealSlot, on date: Date, clock: CityClock) -> Bool {
        let cal = clock.calendar
        let wd = clock.weekdayIndex(date)
        guard slot.days.contains(wd) else { return false }
        let comps = cal.dateComponents([.day, .month], from: date)
        let day = comps.day ?? 1
        if let months = slot.months, let m = comps.month, !months.contains(m) { return false }
        if let nth = slot.nth {
            if nth == -1 {
                let range = cal.range(of: .day, in: .month, for: date)?.count ?? 31
                if day + 7 <= range { return false }
            } else if (day - 1) / 7 + 1 != nth {
                return false
            }
        }
        return true
    }

    /// The free (or token-price) deal running at `minute` on `date`, if any. Youth-only slots
    /// count only when `young` is true.
    static func freeAt(_ p: Place, city: CityData, date: Date, minute: Int, clock: CityClock, young: Bool = true) -> PlaceDeal? {
        for d in forPlace(p, city: city) {
            for s in d.free ?? [] where (s.youth != true || young) && s.start <= minute && minute < s.end {
                if applies(s, on: date, clock: clock) { return d }
            }
        }
        return nil
    }

    /// The next free stretch from now, within two months: e.g. ("Sunday 17:00–19:00", date).
    static func nextFree(_ p: Place, city: CityData, clock: CityClock) -> (label: String, date: Date)? {
        let deals = forPlace(p, city: city).filter { $0.free != nil && $0.price == nil }
        guard !deals.isEmpty else { return nil }
        let today = clock.startOfDay(clock.now)
        for offset in 0..<62 {
            let day = clock.addDays(offset, to: today)
            var best: DealSlot?
            for d in deals {
                for s in d.free ?? [] where applies(s, on: day, clock: clock) {
                    if offset == 0 && s.end <= clock.minuteOfDay { continue }
                    if best == nil || s.start < best!.start { best = s }
                }
            }
            if let s = best {
                if s.start == 0 && s.end >= 1440 && s.days.count == 7 { return ("Every day", day) }
                let dayWord = offset == 0 ? "Today" : (offset == 1 ? "Tomorrow" : clock.format(day, "EEEEdMMM"))
                let time = s.start == 0 && s.end >= 1440 ? "all day" : "\(hhmm(s.start))–\(hhmm(s.end))"
                return ("\(dayWord), \(time)", day)
            }
        }
        return nil
    }
}
