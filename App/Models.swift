import Foundation
import SwiftUI

// MARK: - Static place data (built by pipeline/build.mjs from OpenStreetMap, © OpenStreetMap contributors)

struct Place: Identifiable, Hashable, Decodable {
    let id: String
    let name: String
    /// The name as written locally when it's in another script ("Μαύρο Πρόβατο" for "Mavro Provato").
    let localName: String?
    let category: PlaceCategory
    let kind: String
    let area: Int
    let lat: Double
    let lon: Double
    let distance: Int
    let price: Int
    let spend: Double
    let rank: Int
    let percentile: Int
    let hours: String?
    let week: [[Int]]?
    let flags: String
    let group: String?
    let tokens: String?
    /// Why students and young travellers love it, when it's one of their favourites.
    let buzz: String?
    /// "s": students abroad keep recommending it; "v": big on TikTok and Instagram.
    let buzzTag: String?
    /// Accent- and case-folded name + kind + tokens, for search.
    let searchKey: String
    let foldedName: String

    private enum K: String, CodingKey { case i, n, l, c, k, a, y, x, d, p, e, r, q, h, w, f, g, t, b, z }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        id = try c.decode(String.self, forKey: .i)
        name = try c.decode(String.self, forKey: .n)
        localName = try c.decodeIfPresent(String.self, forKey: .l)
        category = PlaceCategory(rawValue: try c.decode(String.self, forKey: .c)) ?? .food
        kind = try c.decode(String.self, forKey: .k)
        area = try c.decodeIfPresent(Int.self, forKey: .a) ?? -1
        lat = try c.decode(Double.self, forKey: .y)
        lon = try c.decode(Double.self, forKey: .x)
        distance = try c.decodeIfPresent(Int.self, forKey: .d) ?? 0
        price = try c.decodeIfPresent(Int.self, forKey: .p) ?? 2
        spend = try c.decodeIfPresent(Double.self, forKey: .e) ?? 0
        rank = try c.decodeIfPresent(Int.self, forKey: .r) ?? 9999
        percentile = try c.decodeIfPresent(Int.self, forKey: .q) ?? 50
        hours = try c.decodeIfPresent(String.self, forKey: .h)
        week = try c.decodeIfPresent([[Int]].self, forKey: .w)
        flags = try c.decodeIfPresent(String.self, forKey: .f) ?? ""
        group = try c.decodeIfPresent(String.self, forKey: .g)
        tokens = try c.decodeIfPresent(String.self, forKey: .t)
        buzz = try c.decodeIfPresent(String.self, forKey: .b)
        buzzTag = try c.decodeIfPresent(String.self, forKey: .z)
        foldedName = name.folded
        searchKey = [name, localName ?? "", kind, tokens ?? ""].joined(separator: " ").folded
    }

    static func == (a: Place, b: Place) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }

    var wellKnown: Bool { flags.contains("W") }
    var loved: Bool { buzz != nil }
    var viral: Bool { buzzTag == "v" }
    /// "Big on TikTok & Instagram" or "Students love it".
    var buzzLabel: String? { buzz == nil ? nil : (viral ? "Big on TikTok & Instagram" : "Students love it") }
    var scene: Bool { flags.contains("S") }
    var groupFriendly: Bool { flags.contains("G") }
    var soloFriendly: Bool { flags.contains("O") }
    var vegetarian: Bool { flags.contains("V") }
    var vegOnly: Bool { flags.contains("X") }
    var stepFree: Bool { flags.contains("A") }
    var notStepFree: Bool { flags.contains("N") }
    var lateNight: Bool { flags.contains("L") }
    var outdoorSeating: Bool { flags.contains("T") }
    var chain: Bool { flags.contains("C") }
    var touristy: Bool { flags.contains("U") }
    var free: Bool { price == 0 }
    var isGoingOut: Bool { category == .bars || category == .clubs }
    /// OpenStreetMap element path, e.g. "node/123".
    var osmPath: String {
        let type: String
        switch id.first {
        case "w": type = "way"
        case "r": type = "relation"
        default: type = "node"
        }
        return "\(type)/\(id.dropFirst())"
    }
}

struct Area: Decodable, Hashable {
    let n: String
    let y: Double
    let x: Double
    let c: Int
    var name: String { n }
}

/// A place to sleep, for the trip planner. Kept apart from the places to go, so it never turns up in
/// suggestions or day plans. From OpenStreetMap: names and where they are, never prices or availability.
struct Stay: Identifiable, Hashable, Decodable {
    let i: String
    let n: String
    /// "hostel", "guesthouse", "apartment", "motel" or "hotel".
    let k: String
    /// The trip style it suits: 0 shoestring, 1 comfortable, 2 treat.
    let s: Int
    let a: Int?
    let y: Double
    let x: Double
    let r: Int?
    /// Hotel stars, when mapped.
    let st: Int?
    /// Its own website (https only), when mapped.
    let w: String?
    var id: String { i }
    var name: String { n }
    var kind: String { k }

    /// "Hostel · Lavapiés", "Hotel · ★★★ · Chueca".
    func line(in city: CityData) -> String {
        var parts: [String] = [k.prefix(1).uppercased() + String(k.dropFirst())]
        if let st, st > 0 { parts.append(String(repeating: "★", count: st)) }
        if let a, let area = city.areaName(a) { parts.append(area) }
        return parts.joined(separator: " · ")
    }
}

struct CityData: Decodable {
    let id: String
    let name: String
    let country: String
    let region: String
    let tz: String
    let currency: String
    let cost: Double
    let center: [Double]
    let circles: [[Double]]
    let built: String
    let fetched: String?
    let bands: [String: [[Double]]]
    let areas: [Area]
    let nightlife: [Int]
    let places: [Place]
    /// Hostels, guesthouses and hotels. Missing from cities built before stays were added.
    let stays: [Stay]?

    var timeZone: TimeZone { TimeZone(identifier: tz) ?? .current }
    var centerLat: Double { center.first ?? 0 }
    var centerLon: Double { center.count > 1 ? center[1] : 0 }

    func areaName(_ index: Int) -> String? {
        areas.indices.contains(index) ? areas[index].n : nil
    }

    func band(_ cat: PlaceCategory, level: Int) -> (Double, Double)? {
        guard let b = bands[cat.rawValue], b.indices.contains(level), b[level].count == 2, level > 0 else { return nil }
        return (b[level][0], b[level][1])
    }
}

struct CityEntry: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let country: String
    let region: String
    let tz: String
    let currency: String
    let cost: Double
    let center: [Double]
    let places: Int
    let areas: Int
    let wellKnown: Int
}

struct PendingCity: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let country: String
    let region: String
}

struct CityIndex: Decodable {
    let built: String
    let fxPerEur: [String: Double]
    let fxDate: String
    let cities: [CityEntry]
    let pending: [PendingCity]?
}

// MARK: - User data (lives only on this phone)

enum SpendCategory: String, CaseIterable, Codable, Identifiable {
    case groceries, eatingOut, coffee, goingOut, culture, transport, trips, home, shopping, cash, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .groceries: return "Groceries"
        case .eatingOut: return "Eating out"
        case .coffee: return "Coffee & snacks"
        case .goingOut: return "Going out"
        case .culture: return "Culture"
        case .transport: return "Transport"
        case .trips: return "Trips"
        case .home: return "Home"
        case .shopping: return "Shopping"
        case .cash: return "Cash"
        case .other: return "Other"
        }
    }
    var icon: String {
        switch self {
        case .groceries: return "basket"
        case .eatingOut: return "fork.knife"
        case .coffee: return "cup.and.saucer"
        case .goingOut: return "wineglass"
        case .culture: return "building.columns"
        case .transport: return "tram"
        case .trips: return "suitcase"
        case .home: return "house"
        case .shopping: return "bag"
        case .cash: return "banknote"
        case .other: return "ellipsis"
        }
    }
}

struct Expense: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var amount: Double
    var category: SpendCategory
    var note: String = ""
    var placeId: String?
    var placeName: String?
    var fromJar = false
    var sample = false
}

enum Rating: String, Codable, CaseIterable {
    case loved, fine, meh
    var title: String {
        switch self {
        case .loved: return "Loved"
        case .fine: return "Fine"
        case .meh: return "Meh"
        }
    }
    var icon: String {
        switch self {
        case .loved: return "heart"
        case .fine: return "hand.thumbsup"
        case .meh: return "minus.circle"
        }
    }
}

struct Visit: Codable, Identifiable, Hashable {
    var id = UUID()
    var placeId: String
    var cityId: String
    var placeName: String
    var category: PlaceCategory
    var kind: String
    var area: Int
    var date: Date
    var rating: Rating
    var sample = false
}

struct SavedPlace: Codable, Identifiable, Hashable {
    var id: String { placeId }
    var placeId: String
    var cityId: String
    var name: String
    var savedAt: Date
    var reminded = false
    var sample = false
}

enum PlanKind: String, Codable {
    case place, wander, custom, event
}

struct PlanItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var day: String           // yyyy-MM-dd in the city's time zone
    var start: Int            // minutes after midnight
    var end: Int
    var kind: PlanKind
    var title: String
    var placeId: String?
    var areaName: String?
    var note: String = ""
    var slowDay = false
    var done = false
    var sample = false
    /// Set on stops made by "Plan my day". Optional so older saved data still loads.
    var fullDay: Bool?
    /// The DaySlot a "Plan my day" stop fills (breakfast, lunch, drinks…).
    var slot: String?
}

struct JournalEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var placeId: String?
    var placeName: String?
    var with: String = ""
    var line: String
    var photo: String?        // file name in the on-device photo folder
    var art: Int?             // drawn placeholder art for sample memories
    var firstId: String?
    var favourite = false
    var sample = false
}

struct JarDeposit: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var amount: Double
    var weekIndex: Int?
    var note: String = ""
    var sample = false
}

struct TreatJar: Codable, Hashable {
    var deposits: [JarDeposit] = []
    var goal: Double = 0
    var goalLabel: String = "Something memorable"
}

struct ProgramEvent: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var day: String
    var start: Int
    var end: Int?
    var location: String = ""
    var cost: Double?
}

enum Mood: String, Codable, CaseIterable {
    case great, fine, flat
    var title: String {
        switch self {
        case .great: return "Really good"
        case .fine: return "Fine"
        case .flat: return "A bit flat"
        }
    }
}

struct CheckIn: Codable, Hashable {
    var day: String
    var mood: Mood
    var note: String = ""
}

enum FixKind: String, Codable {
    case closed, wrongInfo
    var title: String { self == .closed ? "This place closed" : "Wrong info" }
}

struct FixNote: Codable, Identifiable, Hashable {
    var id = UUID()
    var placeId: String
    var osmPath: String
    var placeName: String
    var cityId: String
    var kind: FixKind
    var note: String
    var date: Date
}

struct Trip: Codable, Identifiable, Hashable {
    var id = UUID()
    var cityId: String
    var cityName: String
    var startDay: String
    var endDay: String
    var transport: Double
    // Added with the trip planner. Optional so older saved trips still load.
    /// The whole-trip budget, in the currency of the city you live in (the app's local currency).
    var budget: Double?
    /// Where to sleep: "shoestring", "comfortable" or "treat".
    var style: String?
    /// The day-by-day plan.
    var stops: [TripStop]?
    /// Estimated total, in the same currency as the budget.
    var estimate: Double?
    /// The neighbourhood suggested to stay in, closest to most of the plan.
    var stayArea: String?
}

struct TripStop: Codable, Identifiable, Hashable {
    var id = UUID()
    var day: String
    var start: Int
    var end: Int
    var slot: String
    var placeId: String
    var name: String
    var kind: String
    var area: String?
    var reason: String
    /// Estimated spend here, in the budget's currency.
    var cost: Double
}

enum Appearance: String, Codable, CaseIterable {
    case system, light, dark
    var title: String { rawValue.capitalized }
}

/// The app's own text size. Every font scales from it (they all use Dynamic Type), and the
/// biggest step is the largest size the layouts are designed for, so nothing clips or piles up.
enum TextSize: String, Codable, CaseIterable {
    case phone, standard, large, larger, largest
    var title: String {
        switch self {
        case .phone: return "Match my iPhone"
        case .standard: return "Standard"
        case .large: return "Large"
        case .larger: return "Larger"
        case .largest: return "Largest"
        }
    }
    var short: String {
        switch self {
        case .phone: return "iPhone"
        case .standard: return "A"
        case .large: return "A+"
        case .larger: return "A++"
        case .largest: return "A+++"
        }
    }
    /// What the screens get: a fixed size, or the phone's own setting kept within the range that lays out well.
    var range: ClosedRange<DynamicTypeSize> {
        switch self {
        case .phone: return .xSmall ... .accessibility1
        case .standard: return .large ... .large
        case .large: return .xLarge ... .xLarge
        case .larger: return .xxLarge ... .xxLarge
        case .largest: return .xxxLarge ... .xxxLarge
        }
    }
}

struct Settings: Codable, Hashable {
    var cityId: String?
    var startDay: String = ""
    var endDay: String = ""
    var totalBudget: Double = 0
    var homeCurrency: String = "USD"
    var customRate: Double?          // home-currency units per one unit of local currency
    var showHome = false
    var homeArea: Int?
    var groupMode = false
    var reminders = false
    var appearance: Appearance = .system
    var onboarded = false
    /// Opt-in: learn from places the phone notices you spend time at. Optional so older data loads.
    var learnFromPlaces: Bool?
    /// Opt-in: plan days around the events in the phone's calendar.
    var useCalendar: Bool?
    /// Where the home base is (lat, lon), so it stays put if a data update renumbers the city's neighbourhoods.
    var homeAt: [Double]?
    /// Text size inside the app. Optional so older data loads; nil means match the iPhone.
    var textSize: TextSize?
}

struct AppData: Codable {
    var version = 1
    var settings = Settings()
    var profile: TasteProfile?
    var expenses: [Expense] = []
    var visits: [Visit] = []
    var saved: [SavedPlace] = []
    var skipped: [String: Date] = [:]
    var plan: [PlanItem] = []
    var journal: [JournalEntry] = []
    var jar = TreatJar()
    var firsts: [String: Date] = [:]
    var sampleFirsts: [String] = []
    var events: [ProgramEvent] = []
    var checkins: [CheckIn] = []
    var dismissed: [String: Date] = [:]
    var fixes: [FixNote] = []
    var trips: [Trip] = []
    var cityRequests: [String] = []
    var hasSample = false
    /// What the user finished, swapped or removed from planned days; the recommender learns from it.
    var planFeedback: [PlanFeedback]?
    /// Stops the phone noticed (only when "Learn from where I go" is on).
    var detectedVisits: [DetectedVisit]?
    /// Side quests: bingo squares ticked by hand and what's been celebrated.
    var quests: QuestState?
    /// Today's pick, once revealed: day key (yyyy-MM-dd) → place id. Optional so older saved data still loads.
    var dailyPicks: [String: String]?
    /// Your profile: what people in your groups see. Optional so older saved data still loads.
    var me: MyProfile?
}

// MARK: - Firsts

struct First: Identifiable, Hashable {
    let id: String
    let title: String
    let prompt: String
}

enum Firsts {
    static let all: [First] = [
        First(id: "market", title: "First market", prompt: "What did you bring home?"),
        First(id: "dish", title: "First local dish", prompt: "What was it, and where?"),
        First(id: "night", title: "First night out", prompt: "Who were you with, and how late did it go?"),
        First(id: "daytrip", title: "First day trip", prompt: "Where did the train take you?"),
        First(id: "regular", title: "First café that knows your order", prompt: "What do you order?"),
        First(id: "sunset", title: "First sunset spot", prompt: "Where did you watch it from?"),
        First(id: "wander", title: "First wander with no plan", prompt: "Where did you end up?"),
        First(id: "museum", title: "First museum on a free day", prompt: "What stayed with you?"),
        First(id: "live", title: "First live music", prompt: "Who played?"),
        First(id: "words", title: "First conversation in the local language", prompt: "What did you manage to say?"),
        First(id: "cooked", title: "First meal cooked from market food", prompt: "What did you make?"),
        First(id: "solo", title: "First evening out on your own", prompt: "Where did you go?"),
    ]
}

// MARK: - Text folding for accent-insensitive search ("istar" finds "Ištar")

extension String {
    var folded: String {
        let base = folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        var out = ""
        out.reserveCapacity(base.count)
        for ch in base {
            switch ch {
            case "ß": out += "ss"
            case "ø": out += "o"
            case "æ": out += "ae"
            case "œ": out += "oe"
            case "ł": out += "l"
            case "đ": out += "d"
            case "þ": out += "th"
            case "ı": out += "i"
            default: out.append(ch)
            }
        }
        return out
    }
}

// MARK: - Reading saved data safely

/// Reads a list one item at a time and skips any item that no longer reads, instead of
/// losing the whole list (and with it everything else) over one bad entry.
struct LossyList<T: Decodable>: Decodable {
    let items: [T]
    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        var out: [T] = []
        while !c.isAtEnd {
            if let v = try? c.decode(T.self) { out.append(v) } else { _ = try? c.decode(Skip.self) }
        }
        items = out
    }
    private struct Skip: Decodable { init(from decoder: Decoder) throws {} }
}

extension KeyedDecodingContainer {
    /// The value if it's there and reads; nil otherwise (never throws).
    func soft<T: Decodable>(_ type: T.Type, _ key: Key) -> T? {
        (try? decodeIfPresent(T.self, forKey: key)) ?? nil
    }
    func list<T: Decodable>(_ type: T.Type, _ key: Key) -> [T]? {
        ((try? decodeIfPresent(LossyList<T>.self, forKey: key)) ?? nil)?.items
    }
}

extension AppData {
    enum CodingKeys: String, CodingKey {
        case version, settings, profile, expenses, visits, saved, skipped, plan, journal, jar, firsts, sampleFirsts,
             events, checkins, dismissed, fixes, trips, cityRequests, hasSample, planFeedback, detectedVisits, quests, dailyPicks, me
    }

    /// Field by field, so a part that no longer reads (from an older or newer version of the app)
    /// falls back to its default instead of wiping everything.
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = c.soft(Int.self, .version) ?? version
        settings = c.soft(Settings.self, .settings) ?? settings
        profile = c.soft(TasteProfile.self, .profile)
        expenses = c.list(Expense.self, .expenses) ?? []
        visits = c.list(Visit.self, .visits) ?? []
        saved = c.list(SavedPlace.self, .saved) ?? []
        skipped = c.soft([String: Date].self, .skipped) ?? [:]
        plan = c.list(PlanItem.self, .plan) ?? []
        journal = c.list(JournalEntry.self, .journal) ?? []
        jar = c.soft(TreatJar.self, .jar) ?? jar
        firsts = c.soft([String: Date].self, .firsts) ?? [:]
        sampleFirsts = c.soft([String].self, .sampleFirsts) ?? []
        events = c.list(ProgramEvent.self, .events) ?? []
        checkins = c.list(CheckIn.self, .checkins) ?? []
        dismissed = c.soft([String: Date].self, .dismissed) ?? [:]
        fixes = c.list(FixNote.self, .fixes) ?? []
        trips = c.list(Trip.self, .trips) ?? []
        cityRequests = c.soft([String].self, .cityRequests) ?? []
        hasSample = c.soft(Bool.self, .hasSample) ?? false
        planFeedback = c.list(PlanFeedback.self, .planFeedback)
        detectedVisits = c.list(DetectedVisit.self, .detectedVisits)
        quests = c.soft(QuestState.self, .quests)
        dailyPicks = c.soft([String: String].self, .dailyPicks)
        me = c.soft(MyProfile.self, .me)
    }
}

extension Settings {
    enum CodingKeys: String, CodingKey {
        case cityId, startDay, endDay, totalBudget, homeCurrency, customRate, showHome, homeArea, groupMode,
             reminders, appearance, onboarded, learnFromPlaces, useCalendar, homeAt, textSize
    }

    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cityId = c.soft(String.self, .cityId)
        startDay = c.soft(String.self, .startDay) ?? ""
        endDay = c.soft(String.self, .endDay) ?? ""
        totalBudget = c.soft(Double.self, .totalBudget) ?? 0
        homeCurrency = c.soft(String.self, .homeCurrency) ?? homeCurrency
        customRate = c.soft(Double.self, .customRate)
        showHome = c.soft(Bool.self, .showHome) ?? false
        homeArea = c.soft(Int.self, .homeArea)
        groupMode = c.soft(Bool.self, .groupMode) ?? false
        reminders = c.soft(Bool.self, .reminders) ?? false
        appearance = c.soft(Appearance.self, .appearance) ?? .system
        onboarded = c.soft(Bool.self, .onboarded) ?? false
        learnFromPlaces = c.soft(Bool.self, .learnFromPlaces)
        useCalendar = c.soft(Bool.self, .useCalendar)
        homeAt = c.soft([Double].self, .homeAt)
        textSize = c.soft(TextSize.self, .textSize)
    }
}
