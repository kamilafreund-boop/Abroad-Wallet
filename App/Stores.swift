import Foundation
import SwiftUI
import UIKit
import Observation

// MARK: - App data store: everything the user does lives here, on the device (and in their own iCloud if they
// sign in: see Sync).

struct Moment: Identifiable, Equatable {
    let id = UUID()
    let kicker: String
    let title: String
}

@MainActor
@Observable
final class AppStore {
    var data: AppData {
        didSet {
            scheduleSave()
            onChange?()
        }
    }
    /// Told about every change, so a signed-in phone can sync it.
    @ObservationIgnored var onChange: (() -> Void)?
    var moment: Moment?
    var pendingShare: SharePayload?
    /// Set when someone opens the example; the sample semester is laid out once the city's data has loaded.
    var loadSampleWhenReady = false
    /// Done with the example: asking for their own budget and dates before showing the app again.
    private(set) var settingUpOwn = UserDefaults.standard.bool(forKey: "example.settingUpOwn") {
        didSet { UserDefaults.standard.set(settingUpOwn, forKey: "example.settingUpOwn") }
    }
    /// Setting up: the semester is saved and only the taste quiz is left. Kept, so closing the app halfway
    /// comes back to the quiz and not to the start.
    var quizLeftInSetup = UserDefaults.standard.bool(forKey: "setup.quizLeft") {
        didSet { UserDefaults.standard.set(quizLeftInSetup, forKey: "setup.quizLeft") }
    }
    nonisolated static let startCardKey = "start.show"
    /// The budget and dates came with the example, not from the person.
    private static let exampleBudgetKey = "example.budget"

    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let fileURL: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SemesterWallet", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("semester.json")
        let backups = dir.appendingPathComponent("Backups", isDirectory: true)
        backupDir = backups
        try? FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        let raw = try? Data(contentsOf: fileURL)
        if let raw, let decoded = try? Self.decoder.decode(AppData.self, from: raw) {
            data = decoded
            Self.backUp(raw, in: backups)
        } else {
            // Never let an unreadable file be overwritten: set it aside, then fall back to the newest backup.
            if let raw {
                let stamp = Int(Date().timeIntervalSince1970)
                try? raw.write(to: dir.appendingPathComponent("semester-unreadable-\(stamp).json"), options: [.atomic])
            }
            if let found = Self.newestBackup(in: backups) {
                data = found.0
                restoredFrom = found.1
                moment = Moment(kicker: "Your data is safe", title: "Restored from your backup of \(found.1).")
            } else {
                data = AppData()
            }
        }
    }

    /// The day of the backup that was restored at launch, if the saved file couldn't be read.
    private(set) var restoredFrom: String?
    @ObservationIgnored private let backupDir: URL

    /// One backup a day, the last 14 days kept.
    nonisolated private static func backUp(_ raw: Data, in dir: URL) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let url = dir.appendingPathComponent("semester-\(f.string(from: Date())).json")
        try? raw.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        let all = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
            .filter { $0.hasPrefix("semester-") && $0.hasSuffix(".json") }.sorted()
        for old in all.dropLast(14) { try? FileManager.default.removeItem(at: dir.appendingPathComponent(old)) }
    }

    /// The newest backup that reads, and its day.
    nonisolated private static func newestBackup(in dir: URL) -> (AppData, String)? {
        let all = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
            .filter { $0.hasPrefix("semester-") && $0.hasSuffix(".json") }.sorted().reversed()
        for name in all {
            if let raw = try? Data(contentsOf: dir.appendingPathComponent(name)),
               let d = try? decoder.decode(AppData.self, from: raw) {
                let day = String(name.dropFirst("semester-".count).dropLast(".json".count))
                return (d, day)
            }
        }
        return nil
    }

    nonisolated static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()
    nonisolated static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private func scheduleSave() {
        saveTask?.cancel()
        let snapshot = data
        let url = fileURL
        saveTask = Task.detached(priority: .utility) {
            try? await Task.sleep(nanoseconds: 300_000_000)
            if Task.isCancelled { return }
            if let raw = try? AppStore.encoder.encode(snapshot) {
                try? raw.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
        }
    }

    func flush() {
        saveTask?.cancel()
        if let raw = try? Self.encoder.encode(data) {
            try? raw.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    // MARK: derived

    var cityId: String { data.settings.cityId ?? "" }

    func visits(for placeId: String) -> [Visit] {
        data.visits.filter { $0.placeId == placeId }
    }

    /// Visits that weren't "meh" — three of these make a place ★ Your spot.
    func goodVisits(_ placeId: String) -> Int {
        data.visits.filter { $0.placeId == placeId && $0.rating != .meh }.count
    }

    func isYourSpot(_ placeId: String) -> Bool { goodVisits(placeId) >= 3 }
    func isSaved(_ placeId: String) -> Bool { data.saved.contains { $0.placeId == placeId } }
    func lastRating(_ placeId: String) -> Rating? { visits(for: placeId).max { $0.date < $1.date }?.rating }

    /// Sets the home base to one of the city's neighbourhoods, or the centre for nil, and remembers where it is.
    func setHome(_ index: Int?, in city: CityData?) {
        var s = data.settings
        s.homeArea = index
        if let index, let city, city.areas.indices.contains(index) {
            s.homeAt = [city.areas[index].y, city.areas[index].x]
        } else {
            s.homeAt = nil
        }
        data.settings = s
    }

    /// Visits, plan feedback, noticed stops and the home base keep a neighbourhood by its number in the city's
    /// data, and an update can rename or renumber them (Lisbon's were). When the city loads each is matched
    /// again: a visit by its place, the home base by where it is. Saves only if something moved.
    func matchAreas(to city: CityData) {
        var areaOf: [String: Int] = [:]
        for p in city.places { areaOf[p.id] = p.area }
        var d = data
        var changed = false
        for i in d.visits.indices where d.visits[i].cityId == city.id {
            if let a = areaOf[d.visits[i].placeId], a != d.visits[i].area { d.visits[i].area = a; changed = true }
        }
        if var list = d.planFeedback {
            for i in list.indices where list[i].cityId == city.id {
                if let a = areaOf[list[i].placeId], a != list[i].area { list[i].area = a; changed = true }
            }
            d.planFeedback = list
        }
        if var list = d.detectedVisits {
            for i in list.indices where list[i].cityId == city.id {
                if let pid = list[i].placeId, let a = areaOf[pid], a != list[i].area { list[i].area = a; changed = true }
            }
            d.detectedVisits = list
        }
        func nearest(_ y: Double, _ x: Double) -> Int? {
            city.areas.indices.min { Geo.metres(y, x, city.areas[$0].y, city.areas[$0].x) < Geo.metres(y, x, city.areas[$1].y, city.areas[$1].x) }
        }
        let before = AreasBefore.list(city.id)
        if d.settings.cityId == city.id, let h = d.settings.homeArea {
            if d.settings.homeAt?.count != 2, let before, before.indices.contains(h) {
                // saved by its number in the city's old list: that's where it was
                d.settings.homeAt = [before[h].y, before[h].x]
                changed = true
            }
            if let at = d.settings.homeAt, at.count == 2 {
                let n = nearest(at[0], at[1])
                if n != h { d.settings.homeArea = n; changed = true }
            } else if city.areas.indices.contains(h) {
                // saved before the app remembered where: from now on it does
                d.settings.homeAt = [city.areas[h].y, city.areas[h].x]
                changed = true
            } else {
                d.settings.homeArea = nil
                changed = true
            }
        }
        // planned stops keep their neighbourhood's name: a place's follows the place, and a wander in a
        // neighbourhood that has since been renamed or merged moves to the one that's there now
        if d.settings.cityId == city.id {
            let names = Set(city.areas.map(\.n))
            for i in d.plan.indices {
                guard let n = d.plan[i].areaName else { continue }
                var now: String?
                if let pid = d.plan[i].placeId, let a = areaOf[pid] {
                    now = city.areaName(a)
                } else if !names.contains(n), let old = before?.first(where: { $0.n == n }), let j = nearest(old.y, old.x) {
                    now = city.areas[j].n
                }
                if let now, now != n { d.plan[i].areaName = now; changed = true }
            }
        }
        if changed { data = d }
    }

    func exploredAreas(cityId: String) -> Set<Int> {
        var s = Set(data.visits.filter { $0.cityId == cityId && $0.area >= 0 }.map(\.area))
        s.formUnion(data.plan.filter { $0.kind == .wander && $0.done }.compactMap { item in
            areaIndexByName[item.areaName ?? ""]
        })
        return s
    }
    @ObservationIgnored var areaIndexByName: [String: Int] = [:]

    // MARK: money

    func addExpense(_ e: Expense) { data.expenses.append(e) }
    func deleteExpense(_ id: UUID) { data.expenses.removeAll { $0.id == id } }

    func moveToJar(amount: Double, weekIndex: Int?) {
        guard amount > 0 else { return }
        data.jar.deposits.append(JarDeposit(date: Date(), amount: (amount * 100).rounded() / 100, weekIndex: weekIndex, note: "Last week's leftover"))
        moment = Moment(kicker: "Treat jar", title: "Moved into the jar. Spend it on something memorable.")
    }

    // MARK: places

    func recordVisit(_ p: Place, cityId: String, rating: Rating, date: Date, areaCount: Int) {
        let before = exploredAreas(cityId: cityId)
        let wasSpot = isYourSpot(p.id)
        data.visits.append(Visit(placeId: p.id, cityId: cityId, placeName: p.name, category: p.category, kind: p.kind, area: p.area, date: date, rating: rating))
        data.saved.removeAll { $0.placeId == p.id }
        data.skipped[p.id] = nil
        if !wasSpot && isYourSpot(p.id) {
            moment = Moment(kicker: "★ Your spot", title: "\(p.name) is one of your places now.")
        } else if p.area >= 0 && !before.contains(p.area) {
            let n = before.count + 1
            moment = Moment(kicker: "New neighbourhood", title: "\(n) of \(areaCount) explored")
        }
    }

    func toggleSave(_ p: Place, cityId: String) {
        if let i = data.saved.firstIndex(where: { $0.placeId == p.id }) {
            data.saved.remove(at: i)
        } else {
            data.saved.append(SavedPlace(placeId: p.id, cityId: cityId, name: p.name, savedAt: Date()))
            data.skipped[p.id] = nil
        }
    }

    func skip(_ p: Place) {
        data.skipped[p.id] = Date()
        data.saved.removeAll { $0.placeId == p.id }
    }

    func unskip(_ id: String) { data.skipped[id] = nil }

    // MARK: plan

    func addPlan(_ item: PlanItem) { data.plan.append(item) }
    func removePlan(_ id: UUID) { data.plan.removeAll { $0.id == id } }
    func toggleDone(_ id: UUID) {
        if let i = data.plan.firstIndex(where: { $0.id == id }) { data.plan[i].done.toggle() }
    }

    // MARK: journal & firsts

    func addJournal(_ e: JournalEntry) {
        data.journal.append(e)
        if let f = e.firstId, data.firsts[f] == nil { data.firsts[f] = e.date }
    }

    func deleteJournal(_ id: UUID) {
        if let e = data.journal.first(where: { $0.id == id }), let photo = e.photo { PhotoStore.delete(photo) }
        data.journal.removeAll { $0.id == id }
    }

    func toggleFirst(_ id: String) {
        if data.firsts[id] != nil { data.firsts[id] = nil } else { data.firsts[id] = Date() }
        data.sampleFirsts.removeAll { $0 == id }
    }

    // MARK: samples

    /// "Start with my own": clears every sample record in one tap, keeps settings and quiz.
    func clearSamples() {
        for e in data.journal where e.sample { if let p = e.photo { PhotoStore.delete(p) } }
        data.expenses.removeAll(where: \.sample)
        data.visits.removeAll(where: \.sample)
        data.saved.removeAll(where: \.sample)
        data.plan.removeAll(where: \.sample)
        data.journal.removeAll(where: \.sample)
        data.jar.deposits.removeAll(where: \.sample)
        for f in data.sampleFirsts { data.firsts[f] = nil }
        data.sampleFirsts = []
        data.checkins.removeAll()
        data.hasSample = false
        moment = Moment(kicker: "Your semester", title: "A clean slate. Everything from here is yours.")
    }

    /// Lays out the example semester (its settings are already in place).
    func openExample() {
        UserDefaults.standard.set(true, forKey: Self.exampleBudgetKey)
        loadSampleWhenReady = true
    }

    /// "Start with my own". The example's budget was made up too, so that's asked for next.
    func startOwn() {
        clearSamples()
        if UserDefaults.standard.bool(forKey: Self.exampleBudgetKey) {
            moment = nil
            settingUpOwn = true
        }
    }

    /// Their own city, budget and dates are in, and the quiz is done.
    func ownSetupDone() {
        UserDefaults.standard.set(false, forKey: Self.exampleBudgetKey)
        UserDefaults.standard.set(true, forKey: Self.startCardKey)
        settingUpOwn = false
        quizLeftInSetup = false
    }

    func eraseEverything() {
        PhotoStore.deleteAll()
        UserDefaults.standard.set(false, forKey: Self.exampleBudgetKey)
        settingUpOwn = false
        quizLeftInSetup = false
        data = AppData()
    }

    // MARK: backup & export

    struct Backup: Codable {
        var app = "Semester Wallet"
        var exported: Date
        var data: AppData
        var photos: [String: String]
    }

    func backupData() throws -> Data {
        var photos: [String: String] = [:]
        for e in data.journal {
            if let p = e.photo, let raw = PhotoStore.rawData(p) { photos[p] = raw.base64EncodedString() }
        }
        let backup = Backup(exported: Date(), data: data, photos: photos)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(backup)
    }

    func restore(from raw: Data) throws {
        let backup = try Self.decoder.decode(Backup.self, from: raw)
        for (name, b64) in backup.photos {
            if let d = Data(base64Encoded: b64) { PhotoStore.writeRaw(d, name: name) }
        }
        data = backup.data
        moment = Moment(kicker: "Restored", title: "Your semester is back.")
    }

    func expensesCSV(currency: String) -> String {
        var lines = ["date,amount,currency,category,note,place,paid_from_treat_jar"]
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withFullDate]
        func esc(_ s: String) -> String {
            s.contains(",") || s.contains("\"") || s.contains("\n") ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
        }
        for e in data.expenses.sorted(by: { $0.date < $1.date }) {
            lines.append([f.string(from: e.date), String(format: "%.2f", e.amount), currency, e.category.title, esc(e.note), esc(e.placeName ?? ""), e.fromJar ? "yes" : "no"].joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    func fixesText() -> String {
        guard !data.fixes.isEmpty else { return "No notes yet." }
        var out = ["Notes for OpenStreetMap, collected in Semester Wallet", ""]
        let f = DateFormatter()
        f.dateStyle = .medium
        for n in data.fixes.sorted(by: { $0.date < $1.date }) {
            out.append("• \(n.placeName) — \(n.kind.title)\(n.note.isEmpty ? "" : ": \(n.note)")")
            out.append("  https://www.openstreetmap.org/\(n.osmPath)  (\(f.string(from: n.date)))")
        }
        return out.joined(separator: "\n")
    }
}

// MARK: - City data: bundled static JSON, loaded on demand

@MainActor
@Observable
final class CityStore {
    private(set) var index: CityIndex?
    private(set) var city: CityData?
    private(set) var places: [String: Place] = [:]
    private(set) var loading = false
    private(set) var error: String?
    @ObservationIgnored private var cache: [String: CityData] = [:]

    init() {
        if let url = Self.url(for: "index"), let raw = try? Data(contentsOf: url) {
            index = try? JSONDecoder().decode(CityIndex.self, from: raw)
        }
    }

    static func url(for id: String) -> URL? {
        Bundle.main.resourceURL?.appendingPathComponent("PlaceData/\(id).json")
    }

    func entry(_ id: String) -> CityEntry? { index?.cities.first { $0.id == id } }

    func load(_ id: String) async {
        if city?.id == id { return }
        loading = true
        defer { loading = false }
        if let c = await data(for: id) {
            city = c
            places = Dictionary(c.places.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            error = nil
        } else {
            error = "Couldn't load place data for this city."
        }
    }

    func data(for id: String) async -> CityData? {
        if let c = cache[id] { return c }
        guard let url = Self.url(for: id) else { return nil }
        let decoded: CityData? = await Task.detached(priority: .userInitiated) {
            guard let raw = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(CityData.self, from: raw)
        }.value
        if let decoded { cache[id] = decoded }
        return decoded
    }

    func fxRate(local: String, home: String, custom: Double?) -> Double {
        if let custom, custom > 0 { return custom }
        return FX.referenceRate(local: local, home: home, perEur: index?.fxPerEur ?? [:])
    }

    // MARK: search

    struct Keyword {
        let words: [String]
        let label: String
        let test: (Place) -> Bool
    }

    static let keywords: [Keyword] = [
        Keyword(words: ["rooftop", "rooftops", "terraza", "azotea"], label: "Rooftops") { $0.kind == "rooftop" || $0.searchKey.contains("rooftop") || $0.group == "rooftops" },
        Keyword(words: ["techno", "house", "electronic"], label: "Techno") { $0.kind == "techno club" || $0.searchKey.contains("techno") || $0.searchKey.contains("electronic") || ($0.category == .clubs && $0.kind == "club" && $0.lateNight) },
        Keyword(words: ["jazz"], label: "Jazz") { $0.kind == "jazz" || $0.searchKey.contains("jazz") },
        Keyword(words: ["cocktail", "cocktails", "speakeasy"], label: "Cocktails") { $0.kind == "cocktail bar" || $0.searchKey.contains("cocktail") },
        Keyword(words: ["brunch", "breakfast"], label: "Brunch") { $0.kind == "brunch" || $0.kind == "brunch café" || $0.searchKey.contains("brunch") || $0.searchKey.contains("breakfast") || $0.group == "brunch" },
        Keyword(words: ["vintage", "secondhand", "thrift"], label: "Vintage") { $0.kind == "vintage" || $0.kind == "antiques" || $0.searchKey.contains("vintage") },
        Keyword(words: ["free"], label: "Free") { $0.free },
        Keyword(words: ["wine"], label: "Wine") { $0.kind == "wine bar" || $0.kind == "wine shop" },
        Keyword(words: ["beer", "craft", "brewery"], label: "Beer") { ["craft beer", "beer garden", "pub"].contains($0.kind) },
        Keyword(words: ["club", "clubs", "clubbing", "dancing", "disco"], label: "Clubs") { $0.category == .clubs && ($0.kind == "club" || $0.kind == "techno club") },
        Keyword(words: ["live", "gig", "gigs", "concert", "concerts"], label: "Live music") { $0.kind == "live music" || $0.kind == "live music bar" || $0.kind == "jazz" },
        Keyword(words: ["coffee", "cafe", "espresso"], label: "Coffee") { $0.category == .coffee },
        Keyword(words: ["vegan", "vegetarian", "veggie", "plant"], label: "Vegetarian") { $0.vegetarian },
        Keyword(words: ["museum", "museums"], label: "Museums") { $0.kind == "museum" },
        Keyword(words: ["gallery", "galleries", "art"], label: "Galleries") { $0.kind == "gallery" || $0.kind == "arts centre" || $0.kind == "museum" },
        Keyword(words: ["park", "parks", "green"], label: "Parks") { $0.kind == "park" || $0.kind == "garden" },
        Keyword(words: ["view", "views", "viewpoint", "sunset", "mirador"], label: "Viewpoints") { $0.kind == "viewpoint" },
        Keyword(words: ["tiktok", "instagram", "insta", "viral", "trending"], label: "Big on TikTok & Instagram") { $0.viral },
        Keyword(words: ["student", "students", "erasmus", "favourite", "favourites", "favorite", "favorites"], label: "Student favourites") { $0.loved },
        Keyword(words: ["beach", "beaches"], label: "Beaches") { $0.kind == "beach" || $0.kind == "beach club" },
        Keyword(words: ["market", "markets", "mercado"], label: "Markets") { $0.kind == "market" || $0.kind == "food hall" },
        Keyword(words: ["books", "bookshop", "bookstore"], label: "Bookshops") { $0.kind == "bookshop" },
        Keyword(words: ["records", "vinyl"], label: "Records") { $0.kind == "records" },
        Keyword(words: ["gelato", "icecream", "helado"], label: "Ice cream") { $0.kind == "ice cream" },
        Keyword(words: ["pizza"], label: "Pizza") { $0.kind == "pizza" },
        Keyword(words: ["ramen"], label: "Ramen") { $0.kind == "ramen" || $0.searchKey.contains("ramen") },
        Keyword(words: ["sushi"], label: "Sushi") { $0.kind == "sushi" || $0.searchKey.contains("sushi") },
        Keyword(words: ["tapas"], label: "Tapas") { $0.kind == "tapas" || $0.searchKey.contains("tapas") },
        Keyword(words: ["pub", "pubs"], label: "Pubs") { $0.kind == "pub" },
        Keyword(words: ["karaoke"], label: "Karaoke") { $0.kind == "karaoke" || $0.searchKey.contains("karaoke") },
        Keyword(words: ["late", "afterhours"], label: "Open late") { $0.lateNight },
        Keyword(words: ["bakery", "pastry", "pastries", "cake"], label: "Bakeries") { $0.category == .sweet },
    ]

    struct SearchResult {
        var places: [Place]
        var understood: [String]
        var otherCity: CityEntry?
        var area: Int?
    }

    func search(_ raw: String) -> SearchResult {
        let q = raw.folded.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let city, q.count >= 2 else { return SearchResult(places: [], understood: [], otherCity: nil, area: nil) }
        var tokens = q.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
        var filters: [(Place) -> Bool] = []
        var understood: [String] = []
        if q.contains("ice cream") {
            tokens.removeAll { $0 == "ice" || $0 == "cream" }
            filters.append { $0.kind == "ice cream" }
            understood.append("Ice cream")
        }
        if q.contains("live music") {
            tokens.removeAll { $0 == "live" || $0 == "music" }
            filters.append { $0.kind == "live music" || $0.kind == "live music bar" || $0.kind == "jazz" }
            understood.append("Live music")
        }
        var remaining: [String] = []
        for t in tokens {
            if let k = Self.keywords.first(where: { $0.words.contains(t) }) {
                filters.append(k.test)
                understood.append(k.label)
            } else {
                remaining.append(t)
            }
        }
        // a neighbourhood name narrows to that area
        var areaHit: Int?
        if !remaining.isEmpty {
            let rest = remaining.joined(separator: " ")
            if let i = city.areas.firstIndex(where: { $0.n.folded == rest || ($0.n.folded.hasPrefix(rest) && rest.count >= 4) }) {
                areaHit = i
                understood.append("in \(city.areas[i].n)")
                remaining = []
            }
        }
        let nameQuery = remaining.joined(separator: " ")
        var scored: [(Place, Double)] = []
        for p in city.places {
            if let a = areaHit, p.area != a { continue }
            if !filters.allSatisfy({ $0(p) }) { continue }
            var s = Double(p.percentile) / 100 + (p.wellKnown ? 1 : 0)
            if !nameQuery.isEmpty {
                if p.foldedName.hasPrefix(nameQuery) { s += 6 }
                else if p.foldedName.contains(nameQuery) { s += 4 }
                else if remaining.allSatisfy({ p.searchKey.contains($0) }) { s += 2 }
                else { continue }
            }
            scored.append((p, s))
        }
        scored.sort { $0.1 > $1.1 }
        // searching another city's name offers to switch
        var other: CityEntry?
        if q.count >= 3 {
            other = index?.cities.first { $0.id != city.id && ($0.name.folded.hasPrefix(q) || $0.id.hasPrefix(q.replacingOccurrences(of: " ", with: "-"))) }
        }
        return SearchResult(places: scored.prefix(60).map(\.0), understood: understood, otherCity: other, area: areaHit)
    }
}

// MARK: - Photos: resized on the device, stored locally, pruned when unused

enum PhotoStore {
    static var dir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SemesterWallet/Photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static func save(_ image: UIImage) -> String? {
        let maxSide: CGFloat = 1600
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let jpeg = resized.jpegData(compressionQuality: 0.78) else { return nil }
        let name = UUID().uuidString + ".jpg"
        writeRaw(jpeg, name: name)
        return name
    }

    static func writeRaw(_ data: Data, name: String) {
        try? data.write(to: dir.appendingPathComponent(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func rawData(_ name: String) -> Data? { try? Data(contentsOf: dir.appendingPathComponent(name)) }
    static func image(_ name: String) -> UIImage? { rawData(name).flatMap(UIImage.init(data:)) }
    static func delete(_ name: String) { try? FileManager.default.removeItem(at: dir.appendingPathComponent(name)) }
    static func deleteAll() { try? FileManager.default.removeItem(at: dir) }

    static func prune(keeping names: Set<String>) {
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return }
        for f in files where !names.contains(f) { delete(f) }
    }
}

// MARK: - Moving to another city

extension AppStore {
    /// Moves the semester to another city. Amounts are kept in the city's currency, so when the
    /// currency changes every stored amount is converted at the bundled reference rate.
    /// Returns a sentence saying what was converted, or nil when nothing needed it.
    @discardableResult
    func moveCity(to id: String, from old: CityEntry?, to new: CityEntry?, perEur: [String: Double]) -> String? {
        var d = data
        d.settings.cityId = id
        d.settings.homeArea = nil
        d.settings.homeAt = nil
        var note: String?
        if let o = old?.currency, let n = new?.currency, o != n, let po = perEur[o], let pn = perEur[n], po > 0, pn > 0 {
            let k = pn / po // new units per old unit
            let whole = MoneyFormat.zeroDecimal.contains(n)
            func conv(_ v: Double) -> Double { whole ? (v * k).rounded() : (v * k * 100).rounded() / 100 }
            d.settings.totalBudget = conv(d.settings.totalBudget)
            if let r = d.settings.customRate { d.settings.customRate = r / k }
            for i in d.expenses.indices { d.expenses[i].amount = conv(d.expenses[i].amount) }
            for i in d.jar.deposits.indices { d.jar.deposits[i].amount = conv(d.jar.deposits[i].amount) }
            d.jar.goal = conv(d.jar.goal)
            for i in d.events.indices { if let c = d.events[i].cost { d.events[i].cost = conv(c) } }
            for i in d.trips.indices { d.trips[i].transport = conv(d.trips[i].transport) }
            // say the rate the readable way round: "1 EUR ≈ 24.4 CZK", never "1 CZK ≈ 0.04 EUR"
            let (one, other, r) = k >= 1 ? (o, n, k) : (n, o, 1 / k)
            let rate = r >= 100 ? String(format: "%.0f", r) : String(format: r >= 10 ? "%.1f" : "%.2f", r)
            note = "Your budget and spending are now in \(n), converted from \(o) at the reference rate (1 \(one) ≈ \(rate) \(other))."
        }
        data = d
        // the sample semester is made of the old city's places: lay it out again for the new one
        if data.hasSample {
            clearSamples()
            moment = nil
            loadSampleWhenReady = true
        }
        return note
    }
}
