import Foundation

/// What the Home Screen and Lock Screen widgets show. The app writes it to the shared app-group
/// container whenever it goes to the background; the widget only reads it. Compiled into both
/// the app and the widget extension, so it must not use anything app-only.
struct WidgetSnapshot: Codable, Equatable {
    struct Item: Codable, Equatable, Hashable {
        var time: String
        var title: String
        var note: String
    }

    var updated: Date
    var city: String
    var day: String            // "Monday 14 December"
    var left: String           // "€221" or "—"
    var leftCaption: String    // "left this week" / "over this week" / "set a budget"
    var over: Bool
    var items: [Item]          // the rest of today's plan, in order
    var freeTip: String?       // "Museo del Prado is free today 18:00–20:00"

    static let appGroup = "group.app.semesterwallet"
    private static let fileName = "widget.json"

    private static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?.appendingPathComponent(fileName)
    }

    static func read() -> WidgetSnapshot? {
        guard let url, let raw = try? Data(contentsOf: url) else { return nil }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try? d.decode(WidgetSnapshot.self, from: raw)
    }

    @discardableResult
    func write() -> Bool {
        guard let url = Self.url else { return false }
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        guard let raw = try? e.encode(self) else { return false }
        return (try? raw.write(to: url, options: .atomic)) != nil
    }

    static let placeholder = WidgetSnapshot(
        updated: Date(), city: "Madrid", day: "Today", left: "€180", leftCaption: "left this week", over: false,
        items: [Item(time: "09:30", title: "Café morning", note: "Breakfast"),
                Item(time: "14:30", title: "Lunch in La Latina", note: "Lunch"),
                Item(time: "18:00", title: "Museo del Prado", note: "Free 18:00–20:00")],
        freeTip: "Museo del Prado is free today 18:00–20:00")
}
