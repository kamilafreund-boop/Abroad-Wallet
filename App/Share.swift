import SwiftUI
import UserNotifications

// MARK: - Sharing without accounts: the link carries the data inside it, no server.

struct SharePayload: Codable, Identifiable, Equatable {
    struct Item: Codable, Equatable {
        var n: String          // name
        var p: String?         // place id in that city's data
        var t: Int?            // start minute, for day plans
        var w: String?         // wander area
    }
    var v = 1
    var k: String              // "day" or "list"
    var c: String              // city id
    var title: String
    var d: String?             // day key for a day plan
    var items: [Item]

    var id: String { "\(k)-\(c)-\(title)-\(items.count)" }

    static let scheme = "semesterwallet"

    var url: URL? {
        guard let json = try? JSONEncoder().encode(self) else { return nil }
        let b64 = json.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return URL(string: "\(Self.scheme)://share?d=\(b64)")
    }

    static func decode(_ url: URL) -> SharePayload? {
        guard url.scheme == scheme, let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "d" })?.value else { return nil }
        var s = q.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s += "=" }
        guard let data = Data(base64Encoded: s) else { return nil }
        return try? JSONDecoder().decode(SharePayload.self, from: data)
    }

    var shareText: String {
        var lines = [title]
        for i in items {
            if let t = i.t { lines.append("\(hhmm(t))  \(i.w.map { "Wander · \($0)" } ?? i.n)") }
            else { lines.append("• \(i.n)") }
        }
        if let url { lines.append(""); lines.append("Open in Semester Wallet: \(url.absoluteString)") }
        lines.append("Places © OpenStreetMap contributors")
        return lines.joined(separator: "\n")
    }

    @MainActor
    static func dayPlan(ctx: Ctx, day: String) -> SharePayload {
        let items = ctx.store.data.plan.filter { $0.day == day }.sorted { $0.start < $1.start }.map {
            Item(n: $0.title, p: $0.placeId, t: $0.start, w: $0.kind == .wander ? $0.areaName : nil)
        }
        return SharePayload(k: "day", c: ctx.store.cityId, title: "My plan for \(ctx.clock.dayTitle(day)) in \(ctx.city?.name ?? "")", d: day, items: items)
    }

    @MainActor
    static func list(ctx: Ctx, name: String, places: [Place]) -> SharePayload {
        SharePayload(k: "list", c: ctx.store.cityId, title: name, items: places.map { Item(n: $0.name, p: $0.id) })
    }
}

struct ImportedShareView: View {
    let payload: SharePayload
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let ctx = Ctx(store, cities)
        let sameCity = payload.c == store.cityId
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(kicker: payload.k == "day" ? "A shared day plan" : "A shared list", title: payload.title) { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(payload.items.enumerated()), id: \.offset) { _, i in
                        HStack(spacing: 12) {
                            if let t = i.t { Text(hhmm(t)).font(.system(.footnote, design: .serif).monospacedDigit()).foregroundStyle(Theme.inkSoft).frame(width: 44, alignment: .leading) }
                            if let p = i.p.flatMap({ cities.places[$0] }), sameCity { CategoryTile(category: p.category, size: 30) }
                            Text(i.w.map { "Wander · \($0)" } ?? i.n).font(.serif(.body)).foregroundStyle(Theme.ink)
                            Spacer()
                        }
                        .frame(minHeight: 48)
                        Hairline()
                    }
                    if !sameCity {
                        Text("These places are in \(cities.entry(payload.c)?.name ?? "another city"). Switch city to save them.")
                            .font(.footnote).foregroundStyle(Theme.inkSoft).padding(.vertical, 12)
                    } else {
                        Button {
                            for i in payload.items {
                                if let p = i.p.flatMap({ cities.places[$0] }), !store.isSaved(p.id) { store.toggleSave(p, cityId: store.cityId) }
                            }
                            store.moment = Moment(kicker: "Saved", title: "Added to your Want list.")
                            dismiss()
                        } label: { Text("Save these places").frame(maxWidth: .infinity) }
                        .buttonStyle(InkButtonStyle())
                        .padding(.top, 16)
                        if payload.k == "day" {
                            Button {
                                let day = ctx.clock.todayKey
                                for i in payload.items {
                                    let start = i.t ?? 19 * 60
                                    store.addPlan(PlanItem(day: day, start: start, end: start + 90, kind: i.w != nil ? .wander : (i.p != nil ? .place : .custom), title: i.n, placeId: i.p, areaName: i.w))
                                }
                                store.moment = Moment(kicker: "Plan", title: "Added to today.")
                                dismiss()
                            } label: { Text("Add to today's plan").frame(maxWidth: .infinity) }
                            .buttonStyle(InkButtonStyle(filled: false))
                            .padding(.top, 8)
                        }
                    }
                }
                .padding(20)
            }
        }
        .paperBackground()
    }
}

// MARK: - Local-only reminders (opt-in). No push, no server, at most two pending.

enum Reminders {
    @MainActor
    static func refresh(store: AppStore, ctx: Ctx, requestIfNeeded: Bool = false) async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard store.data.settings.reminders, store.data.settings.onboarded else { return }
        if requestIfNeeded {
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            if !granted { store.data.settings.reminders = false; return }
        }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        // Friday morning: weekends left, framed as a nudge to plan, never panic.
        let weekends = ctx.budget.weekendsLeft
        if weekends > 0, ctx.budget.phase == .during {
            var comps = DateComponents()
            comps.weekday = 6
            comps.hour = 10
            comps.timeZone = ctx.clock.tz
            let content = UNMutableNotificationContent()
            content.title = weekends == 1 ? "Friday: the last weekend" : "Friday: \(weekends) weekends left"
            content.body = "Anything you'd like to plan for this one? A trip, a big night or a slow day."
            try? await center.add(UNNotificationRequest(identifier: "weekends", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }

        // One place saved three weeks ago or more, mentioned once.
        let cutoff = Date().addingTimeInterval(-21 * 86400)
        if let i = store.data.saved.firstIndex(where: { $0.savedAt < cutoff && !$0.reminded && !$0.sample }) {
            let s = store.data.saved[i]
            let content = UNMutableNotificationContent()
            content.title = "You saved \(s.name) three weeks ago"
            content.body = "Still want to go? It's in your Want list."
            var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date().addingTimeInterval(86400))
            comps.hour = 12
            try? await center.add(UNNotificationRequest(identifier: "saved-\(s.placeId)", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
            store.data.saved[i].reminded = true
        }
    }
}
