import Foundation
import CoreLocation
import EventKit

// Opt-in signals from the phone itself, both read and kept on this phone only:
//  • Location: iOS tells the app when the user has spent a while somewhere (a "visit").
//    Visits that match a place in the city are kept as DetectedVisit and teach the
//    recommender what the user actually goes back to, and at what time of day.
//  • Calendar: the user's own events, so "Plan my day" works around classes and plans.
// Nothing is sent anywhere. Both are off until the user turns them on.

/// A stop iOS noticed. Coordinates are kept only until it's matched to a place in the city.
struct DetectedVisit: Codable, Hashable, Identifiable {
    var id = UUID()
    var lat: Double?
    var lon: Double?
    var arrival: Date
    var departure: Date
    var placeId: String?
    var cityId: String?
    var placeName: String?
    var category: PlaceCategory?
    var kind: String?
    var area: Int?
    /// Set once the user rates it ("How was it?") or says it wasn't them.
    var handled: Bool?
    var notMe: Bool?

    var minutes: Int { max(0, Int(departure.timeIntervalSince(arrival) / 60)) }
}

@MainActor
final class Signals: NSObject, CLLocationManagerDelegate {
    static let shared = Signals()

    private let manager = CLLocationManager()
    private let eventStore = EKEventStore()
    private weak var store: AppStore?
    /// Visits that arrive before the app's data is ready (iOS can wake the app for one).
    private let bufferKey = "signals.pendingVisits"

    override init() {
        super.init()
        manager.delegate = self
    }

    // MARK: connecting

    func connect(store: AppStore) {
        self.store = store
        drainBuffer()
        if store.data.settings.learnFromPlaces == true { startVisits() }
    }

    // MARK: location

    var locationStatus: CLAuthorizationStatus { manager.authorizationStatus }

    /// True when iOS will report visits (needs "Always" access).
    var visitsActive: Bool { manager.authorizationStatus == .authorizedAlways }

    func enableLocation() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse: manager.requestAlwaysAuthorization()
        case .authorizedAlways: startVisits()
        default: break
        }
    }

    func disableLocation() {
        manager.stopMonitoringVisits()
    }

    private func startVisits() {
        guard manager.authorizationStatus == .authorizedAlways else { return }
        manager.startMonitoringVisits()
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard self.store?.data.settings.learnFromPlaces == true else { return }
            // "While using" first, then ask once for "Always" so visits can be noticed.
            if status == .authorizedWhenInUse { self.manager.requestAlwaysAuthorization() }
            if status == .authorizedAlways { self.startVisits() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        let lat = visit.coordinate.latitude
        let lon = visit.coordinate.longitude
        let arrival = visit.arrivalDate
        let departure = visit.departureDate
        Task { @MainActor in self.received(lat: lat, lon: lon, arrival: arrival, departure: departure) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    private func received(lat: Double, lon: Double, arrival: Date, departure: Date) {
        // iOS reports an arrival first (departure unknown) and the full visit later; keep only full ones
        guard arrival != .distantPast, departure != .distantFuture else { return }
        let stay = departure.timeIntervalSince(arrival)
        guard stay >= 12 * 60, stay <= 6 * 3600 else { return }
        let v = DetectedVisit(lat: lat, lon: lon, arrival: arrival, departure: departure)
        if let store {
            var list = store.data.detectedVisits ?? []
            list.append(v)
            store.data.detectedVisits = Array(list.suffix(600))
        } else {
            var buf = (UserDefaults.standard.data(forKey: bufferKey)).flatMap { try? JSONDecoder().decode([DetectedVisit].self, from: $0) } ?? []
            buf.append(v)
            UserDefaults.standard.set(try? JSONEncoder().encode(Array(buf.suffix(100))), forKey: bufferKey)
        }
    }

    private func drainBuffer() {
        guard let store, let raw = UserDefaults.standard.data(forKey: bufferKey),
              let buf = try? JSONDecoder().decode([DetectedVisit].self, from: raw), !buf.isEmpty else { return }
        store.data.detectedVisits = Array(((store.data.detectedVisits ?? []) + buf).suffix(600))
        UserDefaults.standard.removeObject(forKey: bufferKey)
    }

    /// Matches unmatched visits to places in the city that's loaded. Coordinates are dropped
    /// once a visit is matched; ones that match nothing are dropped after a day.
    func resolve(city: CityData) {
        guard let store, var list = store.data.detectedVisits, list.contains(where: { $0.placeId == nil }) else { return }
        let dayAgo = Date().addingTimeInterval(-86400)
        for i in list.indices where list[i].placeId == nil {
            guard let lat = list[i].lat, let lon = list[i].lon else { continue }
            var best: (Place, Double)?
            for p in city.places {
                let d = Geo.metres(lat, lon, p.lat, p.lon)
                if d <= 60, d < (best?.1 ?? .infinity) { best = (p, d) }
            }
            if let match = best {
                let p = match.0
                list[i].placeId = p.id
                list[i].cityId = city.id
                list[i].placeName = p.name
                list[i].category = p.category
                list[i].kind = p.kind
                list[i].area = p.area
                list[i].lat = nil
                list[i].lon = nil
            }
        }
        list.removeAll { $0.placeId == nil && $0.departure < dayAgo }
        store.data.detectedVisits = list
    }

    // MARK: calendar

    var calendarAllowed: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    func enableCalendar() async -> Bool {
        if calendarAllowed { return true }
        return (try? await eventStore.requestFullAccessToEvents()) ?? false
    }

    /// The user's own timed events on `day`, as minutes after midnight in city time.
    func busy(day: String, clock: CityClock) -> [(Int, Int)] {
        guard store?.data.settings.useCalendar == true, calendarAllowed,
              let start = clock.date(fromKey: day) else { return [] }
        let end = clock.addDays(1, to: start)
        let predicate = eventStore.predicateForEvents(withStart: start, end: end, calendars: nil)
        return eventStore.events(matching: predicate)
            .filter { !$0.isAllDay && $0.availability != .free }
            .map { e in
                let s = e.startDate < start ? 0 : CityClock(tz: clock.tz, now: e.startDate).minuteOfDay
                let f = e.endDate >= end ? 1440 : CityClock(tz: clock.tz, now: e.endDate).minuteOfDay
                return (s, max(f, s + 15))
            }
    }
}

// MARK: - Turning things on and off (shared by the Plan tab and Settings)

extension Signals {
    func turnOnPlaces(store: AppStore) {
        store.data.settings.learnFromPlaces = true
        enableLocation()
    }

    func turnOffPlaces(store: AppStore) {
        store.data.settings.learnFromPlaces = false
        disableLocation()
    }

    func turnOnCalendar(store: AppStore) async {
        store.data.settings.useCalendar = await enableCalendar()
    }
}

// MARK: - Detected visits as a signal

extension AppStore {
    /// Matched visits in a city that the user hasn't said weren't them.
    func detected(cityId: String) -> [DetectedVisit] {
        (data.detectedVisits ?? []).filter { $0.cityId == cityId && $0.placeId != nil && $0.notMe != true }
    }

    /// The latest noticed stop from the last two days that hasn't been rated yet.
    func visitToAsk(cityId: String) -> DetectedVisit? {
        let twoDays = Date().addingTimeInterval(-2 * 86400)
        return detected(cityId: cityId)
            .filter { d in
                d.handled != true && d.departure > twoDays
                    && !data.visits.contains(where: { v in v.placeId == d.placeId && abs(v.date.timeIntervalSince(d.arrival)) < 12 * 3600 })
            }
            .max { $0.departure < $1.departure }
    }

    func markDetected(_ id: UUID, notMe: Bool) {
        guard var list = data.detectedVisits, let i = list.firstIndex(where: { $0.id == id }) else { return }
        list[i].handled = true
        if notMe { list[i].notMe = true }
        data.detectedVisits = list
    }
}
