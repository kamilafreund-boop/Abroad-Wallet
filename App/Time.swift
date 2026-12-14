import Foundation

/// Everything about "now" is measured in the semester city's own time zone, so "today",
/// "this week", opening hours and sunset are right even if the phone is set to home time.
struct CityClock {
    let tz: TimeZone
    let now: Date

    init(tz: TimeZone, now: Date = Date()) {
        self.tz = tz
        self.now = now
    }

    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = tz
        c.firstWeekday = 2 // weeks start on Monday
        c.locale = Locale(identifier: "en_GB")
        return c
    }

    func dayKey(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    var todayKey: String { dayKey(now) }

    func date(fromKey key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(timeZone: tz, year: parts[0], month: parts[1], day: parts[2]))
    }

    func startOfDay(_ date: Date) -> Date { calendar.startOfDay(for: date) }

    func addDays(_ n: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: n, to: date) ?? date
    }

    func addDays(_ n: Int, toKey key: String) -> String {
        guard let d = date(fromKey: key) else { return key }
        return dayKey(addDays(n, to: d))
    }

    /// Monday 00:00 of the week containing `date`.
    func weekStart(_ date: Date) -> Date {
        let sod = startOfDay(date)
        let wd = weekdayIndex(sod)
        return addDays(-wd, to: sod)
    }

    /// 0 = Monday … 6 = Sunday
    func weekdayIndex(_ date: Date) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7
    }

    var minuteOfDay: Int {
        let c = calendar.dateComponents([.hour, .minute], from: now)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    func days(from a: Date, to b: Date) -> Int {
        calendar.dateComponents([.day], from: startOfDay(a), to: startOfDay(b)).day ?? 0
    }

    func format(_ date: Date, _ template: String) -> String {
        let f = DateFormatter()
        f.timeZone = tz
        f.locale = Locale(identifier: "en_GB")
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: date)
    }

    func dayTitle(_ key: String) -> String {
        guard let d = date(fromKey: key) else { return key }
        return format(d, "EEEEdMMMM")
    }
}

func hhmm(_ minutes: Int) -> String {
    let m = ((minutes % 1440) + 1440) % 1440
    return String(format: "%02d:%02d", m / 60, m % 60)
}

// MARK: - Opening hours (parsed by the pipeline into weekly intervals, evaluated in city time)

enum OpenState: Equatable {
    case open(until: Int?)        // minutes after midnight (may be > 1440)
    case opensLater(at: Int)      // today
    case opensOn(weekday: Int, at: Int)
    case closedToday
    case unknown(raw: String?)

    var isOpen: Bool { if case .open = self { return true }; return false }
}

enum Hours {
    static let weekdayNames = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    static func state(for place: Place, clock: CityClock) -> OpenState {
        guard let week = place.week, !week.isEmpty else { return .unknown(raw: place.hours) }
        let today = clock.weekdayIndex(clock.now)
        let yesterday = (today + 6) % 7
        let m = clock.minuteOfDay
        // still open from yesterday's late session?
        for iv in week where iv.count == 3 && iv[0] == yesterday && iv[2] > 1440 && m < iv[2] - 1440 {
            return .open(until: iv[2] - 1440)
        }
        for iv in week where iv.count == 3 && iv[0] == today && iv[1] <= m && m < iv[2] {
            return .open(until: iv[2] >= 1440 && iv[1] == 0 && iv[2] == 1440 ? nil : iv[2])
        }
        if let next = week.filter({ $0.count == 3 && $0[0] == today && $0[1] > m }).map({ $0[1] }).min() {
            return .opensLater(at: next)
        }
        for offset in 1...7 {
            let d = (today + offset) % 7
            if let next = week.filter({ $0.count == 3 && $0[0] == d }).map({ $0[1] }).min() {
                return .opensOn(weekday: d, at: next)
            }
        }
        return .closedToday
    }

    /// Will it be open at some point between now and `withinMinutes` from now?
    static func openSoon(_ place: Place, clock: CityClock, withinMinutes: Int) -> Bool? {
        switch state(for: place, clock: clock) {
        case .open: return true
        case .opensLater(let at): return at - clock.minuteOfDay <= withinMinutes
        case .opensOn: return false
        case .closedToday: return false
        case .unknown: return nil
        }
    }

    static func label(_ s: OpenState, short: Bool = false) -> String {
        switch s {
        case .open(let until):
            guard let until else { return "Open 24 hours" }
            return short ? "Open · until \(hhmm(until))" : "Open now · until \(hhmm(until))"
        case .opensLater(let at): return "Opens at \(hhmm(at))"
        case .opensOn(let wd, let at): return "Opens \(weekdayNames[wd]) \(hhmm(at))"
        case .closedToday: return "Closed today"
        case .unknown(let raw): return raw == nil ? "Hours not listed" : "Hours: see below"
        }
    }

    /// Human-readable weekly summary for the place sheet.
    static func weekSummary(_ week: [[Int]]) -> [(String, String)] {
        (0..<7).map { d in
            let ivs = week.filter { $0.count == 3 && $0[0] == d }.sorted { $0[1] < $1[1] }
            if ivs.isEmpty { return (weekdayNames[d], "Closed") }
            let text = ivs.map { $0[1] == 0 && $0[2] == 1440 ? "24 hours" : "\(hhmm($0[1]))–\(hhmm($0[2]))" }.joined(separator: ", ")
            return (weekdayNames[d], text)
        }
    }
}

// MARK: - Sunset (NOAA solar position algorithm, accurate to about a minute)

enum Sun {
    enum Event { case time(Date), alwaysUp, alwaysDown }

    static func sunset(on day: Date, lat: Double, lon: Double, tz: TimeZone) -> Event {
        event(on: day, lat: lat, lon: lon, tz: tz, rising: false)
    }

    static func sunrise(on day: Date, lat: Double, lon: Double, tz: TimeZone) -> Event {
        event(on: day, lat: lat, lon: lon, tz: tz, rising: true)
    }

    private static func event(on day: Date, lat: Double, lon: Double, tz: TimeZone, rising: Bool) -> Event {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let comps = cal.dateComponents([.year, .month, .day], from: day)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        guard let noonUTC = utc.date(from: DateComponents(year: comps.year, month: comps.month, day: comps.day, hour: 12)) else { return .alwaysDown }
        let jd = noonUTC.timeIntervalSince1970 / 86400 + 2440587.5
        let n = jd - 2451545.0 + 0.0008
        let jStar = n - lon / 360
        let m = fmod(357.5291 + 0.98560028 * jStar, 360) * .pi / 180
        let c = 1.9148 * sin(m) + 0.02 * sin(2 * m) + 0.0003 * sin(3 * m)
        let lambda = fmod((m * 180 / .pi) + c + 180 + 102.9372, 360) * .pi / 180
        let jTransit = 2451545.0 + jStar + 0.0053 * sin(m) - 0.0069 * sin(2 * lambda)
        let decl = asin(sin(lambda) * sin(23.4397 * .pi / 180))
        let phi = lat * .pi / 180
        let cosH = (sin(-0.833 * .pi / 180) - sin(phi) * sin(decl)) / (cos(phi) * cos(decl))
        if cosH < -1 { return .alwaysUp }
        if cosH > 1 { return .alwaysDown }
        let h = acos(cosH) * 180 / .pi
        let jEvent = rising ? jTransit - h / 360 : jTransit + h / 360
        return .time(Date(timeIntervalSince1970: (jEvent - 2440587.5) * 86400))
    }
}

// MARK: - Distance and walking

enum Geo {
    static func metres(_ aLat: Double, _ aLon: Double, _ bLat: Double, _ bLon: Double) -> Double {
        let r = 6_371_000.0
        let dLat = (bLat - aLat) * .pi / 180
        let dLon = (bLon - aLon) * .pi / 180
        let s = pow(sin(dLat / 2), 2) + cos(aLat * .pi / 180) * cos(bLat * .pi / 180) * pow(sin(dLon / 2), 2)
        return 2 * r * asin(min(1, sqrt(s)))
    }

    /// Straight-line distance × 1.3 for real streets, at 80 m a minute.
    static func walkMinutes(_ metres: Double) -> Int {
        max(1, Int((metres * 1.3 / 80).rounded()))
    }

    static func walkLabel(_ minutes: Int) -> String {
        if minutes <= 50 { return "\(minutes) min walk" }
        // regions and islands (Thailand, Sicily) span hundreds of kilometres: past about 18 km a
        // distance reads better than "≈ 3332 min by transit"
        if minutes > 300 {
            let km = Double(minutes) * 80 / 1.3 / 1000
            let shown = km >= 100 ? Int((km / 10).rounded()) * 10 : Int(km.rounded())
            return "≈ \(shown) km away"
        }
        let transit = max(10, Int((Double(minutes) * 0.35).rounded()))
        return "≈ \(transit) min by transit"
    }
}
