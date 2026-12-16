import SwiftUI

/// "My semester": a full-screen recap that fits one phone screen, good enough to screenshot,
/// and shareable as an image rendered on the device.
struct RecapView: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var rendered: Image?

    var body: some View {
        let ctx = Ctx(store, cities)
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.inkSoft).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Close")
                Spacer()
                if let rendered {
                    ShareLink(item: rendered, preview: SharePreview("My semester in \(ctx.city?.name ?? "")", image: rendered)) {
                        Label("Share", systemImage: "square.and.arrow.up").font(.subheadline.weight(.medium)).foregroundStyle(Theme.accent).frame(minHeight: 44)
                    }
                }
            }
            .padding(.horizontal, 12)
            RecapCard(ctx: ctx)
                .frame(maxHeight: .infinity)
        }
        .paperBackground()
        .task { render(ctx) }
    }

    @MainActor private func render(_ ctx: Ctx) {
        let renderer = ImageRenderer(content: RecapCard(ctx: ctx).frame(width: 390, height: 760).environment(\.colorScheme, scheme))
        renderer.scale = 3
        if let ui = renderer.uiImage { rendered = Image(uiImage: ui) }
    }
}

struct RecapCard: View {
    let ctx: Ctx

    var body: some View {
        let store = ctx.store
        let cityId = store.cityId
        let visits = store.data.visits.filter { $0.cityId == cityId }
        let places = Set(visits.map(\.placeId))
        let areas = store.exploredAreas(cityId: cityId)
        let spots = Dictionary(grouping: visits.filter { $0.rating != .meh }, by: \.placeId)
            .filter { $0.value.count >= 1 }
            .sorted { $0.value.count > $1.value.count }
            .prefix(3)
            .compactMap { $0.value.first?.placeName }
        let firstsDone = Firsts.all.filter { store.data.firsts[$0.id] != nil }.count
        let lines = store.data.journal.sorted { ($0.favourite ? 1 : 0, $0.date) > ($1.favourite ? 1 : 0, $1.date) }.prefix(2).map(\.line)
        let weeksSoFar: Int = {
            switch ctx.budget.phase {
            case .after: return ctx.budget.weekCount
            case .during: return ctx.budget.weekNumber
            default: return 0
            }
        }()

        VStack(alignment: .leading, spacing: 0) {
            Kicker("My semester")
            Text(ctx.city?.name ?? "")
                .font(.custom(BrandFont.medium, size: 46, relativeTo: .largeTitle))
                .foregroundStyle(Theme.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(ctx.budget.weekCount > 0 ? "\(weeksSoFar) of \(ctx.budget.weekCount) weeks" : "")
                .font(.subheadline).foregroundStyle(Theme.inkSoft)
            Hairline().padding(.vertical, 16)
            HStack(alignment: .top, spacing: 0) {
                stat("\(places.count)", "places")
                VHairline()
                stat("\(areas.count)/\(ctx.city?.areas.count ?? 0)", "neighbourhoods")
                VHairline()
                stat("\(store.data.journal.count)", "memories")
            }
            .frame(height: 64)
            Hairline().padding(.vertical, 16)
            VStack(alignment: .leading, spacing: 6) {
                Kicker("Top spots")
                if spots.isEmpty { Text("Still finding them.").font(.serif(.body)).foregroundStyle(Theme.inkSoft) }
                ForEach(Array(spots.enumerated()), id: \.offset) { i, n in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(i + 1)").font(.serif(.footnote)).foregroundStyle(Theme.accent)
                        Text(n).font(.serif(.title3)).foregroundStyle(Theme.ink).lineLimit(1)
                    }
                }
            }
            Hairline().padding(.vertical, 16)
            HStack {
                Kicker("Firsts")
                Spacer()
                Text("\(firstsDone) of \(Firsts.all.count)").font(.serif(.body)).foregroundStyle(Theme.ink)
            }
            HStack(spacing: 4) {
                ForEach(Firsts.all) { f in
                    Rectangle().fill(store.data.firsts[f.id] != nil ? Theme.accentFill : Theme.rule).frame(height: 3)
                }
            }
            .padding(.top, 6)
            .accessibilityHidden(true)
            Hairline().padding(.vertical, 16)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                    Text("“\(l)”").font(.serif(.body).italic()).foregroundStyle(Theme.ink).lineLimit(3)
                }
            }
            Spacer(minLength: 12)
            HStack {
                Text("Semester Wallet").font(.serif(.caption)).foregroundStyle(Theme.inkSoft)
                Spacer()
                Text("Places © OpenStreetMap contributors").font(.system(size: 9)).foregroundStyle(Theme.inkFaint)
            }
        }
        .padding(28)
        .background(Theme.paper)
    }

    private func stat(_ v: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(.custom(BrandFont.medium, size: 30, relativeTo: .largeTitle)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.caption).foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .accessibilityElement(children: .combine)
    }
}
