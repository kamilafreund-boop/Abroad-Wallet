import SwiftUI

// MARK: - Discover › Free & deals

private struct DealRow: Identifiable {
    let place: Place
    let deals: [PlaceDeal]
    var next: (label: String, date: Date)?
    var id: String { place.id }
}

struct DealsSection: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.openPlace) private var openPlace
    @Environment(\.openURL) private var openURL

    var body: some View {
        let ctx = Ctx(store, cities)
        if let city = ctx.city {
            let tips = Deals.forCountry(city.country)
            let withDeals: [DealRow] = city.places.compactMap { p in
                let d = Deals.forPlace(p, city: city)
                return d.isEmpty ? nil : DealRow(place: p, deals: d, next: Deals.nextFree(p, city: city, clock: ctx.clock))
            }
            let free = withDeals.filter { $0.next != nil }.sorted { ($0.next?.date ?? .distantFuture) < ($1.next?.date ?? .distantFuture) }
            let studentOnly = withDeals.filter { $0.next == nil }

            VStack(alignment: .leading, spacing: 0) {
                SectionBlock(kicker: "Free & student deals", title: "Culture for less in \(city.name)") {
                    Text("Free hours, free days and student prices at the big museums and sites. Bring your student card and ID. Checked against official sites on \(Deals.verified); rules do change, so each one links its source.")
                        .font(.subheadline).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                    ForEach(tips) { t in
                        VStack(alignment: .leading, spacing: 4) {
                            Label(t.title, systemImage: "graduationcap").font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.ink)
                            Text(t.detail).font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                            if let url = URL(string: t.source) {
                                Button("Source") { openURL(url) }.font(.caption).buttonStyle(QuietButtonStyle())
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.brassWash))
                    }
                }
                Hairline()
                if !free.isEmpty {
                    SectionBlock(kicker: "Coming up", title: "Next free times") {
                        ForEach(free) { row in
                            let deal = row.deals.first { $0.free != nil } ?? row.deals[0]
                            Button { openPlace(row.place) } label: {
                                PlaceRow(place: row.place, ctx: ctx, reason: "\(deal.price == nil ? "Free" : "Cheap"): \(row.next?.label ?? ""). \(deal.title).")
                            }
                            .buttonStyle(.plain)
                            Hairline()
                        }
                    }
                }
                if !studentOnly.isEmpty {
                    SectionBlock(kicker: "Student prices", title: "Show your card") {
                        ForEach(studentOnly) { row in
                            Button { openPlace(row.place) } label: {
                                PlaceRow(place: row.place, ctx: ctx, reason: row.deals.first.map { "\($0.title)." })
                            }
                            .buttonStyle(.plain)
                            Hairline()
                        }
                    }
                }
                if tips.isEmpty && withDeals.isEmpty {
                    EmptyNote(title: "No deals listed for \(city.name) yet.", detail: "Ask at the ticket desk: most museums have a student or under-26 price.")
                        .padding(20)
                }
            }
        }
    }
}

// MARK: - On a place card

struct PlaceDealsBlock: View {
    let place: Place
    let ctx: Ctx
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let city = ctx.city {
            let deals = Deals.forPlace(place, city: city)
            if !deals.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Kicker("Free times & student deals")
                    if let next = Deals.nextFree(place, city: city, clock: ctx.clock) {
                        Label("Next free: \(next.label)", systemImage: "ticket")
                            .font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.positive)
                    }
                    ForEach(deals) { d in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(d.title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink)
                            Text(d.detail).font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                            if let url = URL(string: d.source) {
                                Button("Source · checked \(Deals.verified)") { openURL(url) }
                                    .font(.caption).buttonStyle(QuietButtonStyle())
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
