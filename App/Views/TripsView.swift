import SwiftUI

/// Weekend trips across the app's cities, using the same budget and recommendations.
struct TripsView: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @State private var destination: String?
    @State private var start = Date()
    @State private var end = Date()
    @State private var transport = ""
    @State private var tripCity: CityData?
    @State private var picks: [Recommendation] = []
    @State private var choosing = false

    var body: some View {
        let ctx = Ctx(store, cities)
        VStack(spacing: 0) {
            SheetHeader(kicker: "Weekend trips", title: "Plan a weekend away") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Button { choosing = true } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Kicker("Where to")
                                Text(destination.flatMap { cities.entry($0)?.name } ?? "Choose a city").font(.serif(.title2)).foregroundStyle(Theme.ink)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(Theme.inkFaint)
                        }
                        .frame(minHeight: 56).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Hairline()
                    DatePicker("Leave", selection: $start, displayedComponents: .date)
                    DatePicker("Come back", selection: $end, in: start..., displayedComponents: .date)
                    HStack {
                        Text("Getting there and back")
                        Spacer()
                        TextField(ctx.currency, text: $transport).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 110)
                    }
                    .frame(minHeight: 44)
                    Hairline()
                    if let entry = destination.flatMap({ cities.entry($0) }) {
                        estimate(ctx, entry)
                    }
                    if !picks.isEmpty, let tc = tripCity {
                        Kicker("Top picks for you in \(tc.name)")
                        ForEach(picks) { r in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 10) {
                                    CategoryTile(category: r.place.category, size: 32)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(r.place.name).font(.serif(.body, weight: .semibold)).foregroundStyle(Theme.ink)
                                        Text([r.place.kind, tc.areaName(r.place.area)].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(Theme.inkSoft)
                                    }
                                }
                                Text(r.reason).font(.footnote.italic()).foregroundStyle(Theme.ink)
                            }
                            .padding(.vertical, 6)
                            Hairline()
                        }
                        Text("Places © OpenStreetMap contributors").font(.caption2).foregroundStyle(Theme.inkSoft)
                    }
                    Button {
                        guard let d = destination, let e = cities.entry(d) else { return }
                        store.data.trips.append(Trip(cityId: d, cityName: e.name, startDay: ctx.clock.dayKey(start), endDay: ctx.clock.dayKey(end), transport: parseAmount(transport) ?? 0))
                        dismiss()
                    } label: { Text("Save this trip").frame(maxWidth: .infinity) }
                    .buttonStyle(InkButtonStyle())
                    .disabled(destination == nil)
                    .opacity(destination == nil ? 0.5 : 1)

                    let trips = store.data.trips.sorted { $0.startDay < $1.startDay }
                    if !trips.isEmpty {
                        Kicker("Your trips").padding(.top, 10)
                        ForEach(trips) { t in
                            HStack {
                                Text(t.cityName).font(.serif(.body))
                                Spacer()
                                Text("\(t.startDay) → \(t.endDay)").font(.caption.monospacedDigit()).foregroundStyle(Theme.inkSoft)
                                Button { store.data.trips.removeAll { $0.id == t.id } } label: {
                                    Image(systemName: "trash").foregroundStyle(Theme.inkSoft).frame(width: 40, height: 40)
                                }
                                .accessibilityLabel("Delete trip to \(t.cityName)")
                            }
                            Hairline()
                        }
                    }
                }
                .padding(20)
            }
        }
        .paperBackground()
        .onAppear { defaultWeekend(ctx) }
        .sheet(isPresented: $choosing) {
            CityPicker(selected: $destination) { choosing = false }.paperBackground()
        }
        .task(id: destination) { await loadPicks(ctx) }
    }

    private func defaultWeekend(_ ctx: Ctx) {
        let wd = ctx.clock.weekdayIndex(ctx.clock.now)
        let fri = ctx.clock.addDays((4 - wd + 7) % 7 == 0 && wd != 4 ? 7 : (4 - wd + 7) % 7, to: ctx.clock.startOfDay(ctx.clock.now))
        start = fri
        end = ctx.clock.addDays(2, to: fri)
    }

    /// Per-day cost for a weekend: somewhere to sleep, food, a night out and local transport,
    /// at Madrid prices, scaled by the destination's cost multiplier. An estimate, labelled so.
    private func estimate(_ ctx: Ctx, _ entry: CityEntry) -> some View {
        let perEur = cities.index?.fxPerEur ?? [:]
        let nights = max(1, Calendar.current.dateComponents([.day], from: start, to: end).day ?? 1)
        let perDayEUR = 85.0 * entry.cost
        let localPerEur = perEur[ctx.currency] ?? 1
        let stay = perDayEUR * Double(nights + 1) * localPerEur
        let total = stay + (parseAmount(transport) ?? 0)
        let perDay = ctx.budget.explanation?.perDay ?? 0
        return VStack(alignment: .leading, spacing: 6) {
            Kicker("Estimated cost")
            Text("≈ \(ctx.money(total)) all in").font(.serif(.title2)).foregroundStyle(Theme.ink)
            Text("A hostel or shared room, food, one night out and getting around for \(nights + 1) days in \(entry.name), plus your travel. An estimate, not a quote.")
                .font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            if perDay > 0 {
                Text(String(format: "About %.1f days of your budget. Log it as Trips and it's spread over the weeks ahead, or pay part from the treat jar (%@).", total / perDay, ctx.money(ctx.budget.jarBalance)))
                    .font(.footnote).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func loadPicks(_ ctx: Ctx) async {
        guard let d = destination, let data = await cities.data(for: d) else { picks = []; return }
        tripCity = data
        let clock = CityClock(tz: data.timeZone)
        let rec = Recommender(city: data, data: store.data, budget: ctx.budget, clock: clock, money: ctx.money,
                              places: Dictionary(data.places.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }))
        picks = rec.recommend(from: data.places, context: .trip, limit: 6)
    }
}
