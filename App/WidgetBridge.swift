import Foundation
import WidgetKit

// Builds the widget snapshot from the app's data and asks WidgetKit to refresh.
// Called when the app goes to the background, so widgets show the latest plan and money.

@MainActor
enum WidgetBridge {
    static func refresh(store: AppStore, cities: CityStore) {
        let ctx = Ctx(store, cities)
        guard let city = ctx.city else { return }
        let today = ctx.clock.todayKey
        let now = ctx.clock.minuteOfDay
        let items = store.data.plan
            .filter { $0.day == today && $0.end > now && !$0.done }
            .sorted { $0.start < $1.start }
            .prefix(4)
            .map { WidgetSnapshot.Item(time: hhmm($0.start), title: $0.kind == .wander ? "Wander · \($0.areaName ?? "")" : $0.title, note: $0.note) }
        let snapshot = WidgetSnapshot(
            updated: Date(),
            city: city.name,
            day: ctx.clock.dayTitle(today),
            left: ctx.budget.isSet ? ctx.money(abs(ctx.budget.left)) : "—",
            leftCaption: !ctx.budget.isSet ? "set a budget" : (ctx.budget.left < 0 ? "over this week" : "left this week"),
            over: ctx.budget.left < 0,
            items: Array(items),
            freeTip: freeTip(ctx, city: city))
        if snapshot.write() { WidgetCenter.shared.reloadAllTimelines() }
    }

    /// The best-known place that's free today or tomorrow, for the widget's footer.
    private static func freeTip(_ ctx: Ctx, city: CityData) -> String? {
        var best: (Place, String, Date)?
        for p in city.places where p.category == .culture || p.category == .outdoors {
            guard !Deals.forPlace(p, city: city).isEmpty, let next = Deals.nextFree(p, city: city, clock: ctx.clock), next.label != "Every day" else { continue }
            guard ctx.clock.days(from: ctx.clock.now, to: next.date) <= 1 else { continue }
            if best == nil || next.date < best!.2 || (next.date == best!.2 && p.percentile > best!.0.percentile) {
                best = (p, next.label, next.date)
            }
        }
        guard let b = best else { return nil }
        return "\(b.0.name) is free \(b.1.prefix(1).lowercased() + b.1.dropFirst())"
    }
}
