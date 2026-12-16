import SwiftUI
import PhotosUI

enum ListsSegment: String, CaseIterable, Identifiable {
    case been, want, journal, explored
    var id: String { rawValue }
    var title: String {
        switch self {
        case .been: return "Been"
        case .want: return "Want"
        case .journal: return "Journal"
        case .explored: return "Explored"
        }
    }
}

struct ListsView: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.openPlace) private var openPlace
    @AppStorage("lists.segment") private var segmentRaw = ListsSegment.been.rawValue
    @State private var showRecap = false
    @State private var newMemory: JournalDraft?
    @State private var editing: JournalEntry?

    private var segment: ListsSegment { ListsSegment(rawValue: segmentRaw) ?? .been }

    private func segmentTabs(spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            ForEach(ListsSegment.allCases) { s in
                let on = s == segment
                Button { segmentRaw = s.rawValue } label: {
                    VStack(spacing: 6) {
                        Text(s.title).font(.system(.subheadline, weight: on ? .semibold : .regular)).foregroundStyle(on ? Theme.ink : Theme.inkSoft)
                        Rectangle().fill(on ? Theme.accentFill : Color.clear).frame(height: 1.5)
                    }
                    .frame(minHeight: 44).fixedSize()
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    var body: some View {
        let ctx = Ctx(store, cities)
        VStack(spacing: 0) {
            // on a narrow phone (or with large text) the row tightens, and only scrolls as a last resort:
            // it must never grow wider than the screen, or it drags the whole tab with it
            HStack(spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    segmentTabs(spacing: 18)
                    segmentTabs(spacing: 12)
                    ScrollView(.horizontal, showsIndicators: false) { segmentTabs(spacing: 16) }
                }
                .layoutPriority(1)
                Spacer(minLength: 12)
                Button { showRecap = true } label: {
                    Text("My semester").font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent).lineLimit(1).fixedSize().frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            Hairline()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    switch segment {
                    case .been: been(ctx)
                    case .want: want(ctx)
                    case .journal: journal(ctx)
                    case .explored: explored(ctx)
                    }
                }
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
        .fullScreenCover(isPresented: $showRecap) { RecapView() }
        .sheet(item: $newMemory) { JournalEditor(draft: $0) }
    }

    // MARK: Been

    @ViewBuilder
    private func been(_ ctx: Ctx) -> some View {
        let mine = store.data.visits.filter { $0.cityId == store.cityId }
        let byPlace = Dictionary(grouping: mine, by: \.placeId)
        let rows: [(Place?, Visit, Int, Rating)] = byPlace.compactMap { id, vs in
            guard let last = vs.max(by: { $0.date < $1.date }) else { return nil }
            let good = vs.filter { $0.rating != .meh }.count
            return (cities.places[id], last, good, last.rating)
        }
        if rows.isEmpty {
            EmptyNote(title: "Nowhere yet.", detail: "Tap “I went” on any place to rate it. Three good visits make it ★ Your spot.").padding(.horizontal, 20)
        }
        ForEach(Rating.allCases, id: \.self) { r in
            let group = rows.filter { $0.3 == r }.sorted { ($0.2, $0.1.date) > ($1.2, $1.1.date) }
            if !group.isEmpty {
                Kicker("\(r.title) · \(group.count)").padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 4)
                ForEach(group, id: \.1.id) { place, last, good, _ in
                    Button { if let place { openPlace(place) } } label: {
                        HStack(spacing: 14) {
                            CategoryTile(category: place?.category ?? last.category, size: 40)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(last.placeName).font(.serif(.headline, weight: .semibold)).foregroundStyle(Theme.ink)
                                    if good >= 3 { Image(systemName: "star.fill").font(.caption).foregroundStyle(Theme.accent).accessibilityLabel("Your spot") }
                                }
                                let visits = byPlace[last.placeId]?.count ?? 1
                                Text("\(visits) visit\(visits == 1 ? "" : "s") · last \(ctx.clock.format(last.date, "dMMM"))\(place.flatMap { ctx.areaName($0) }.map { " · \($0)" } ?? "")")
                                    .font(.footnote).foregroundStyle(Theme.inkSoft)
                            }
                            Spacer()
                            if good >= 3 { StampView(top: "Your spot", word: "★", style: .red, seed: last.placeId, size: 36) }
                            if r != .meh { ProgressDots(filled: good) }
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 20)
                    Hairline().padding(.horizontal, 20)
                }
            }
        }
    }

    // MARK: Want

    @ViewBuilder
    private func want(_ ctx: Ctx) -> some View {
        let saved = store.data.saved.filter { $0.cityId == store.cityId }.sorted { $0.savedAt > $1.savedAt }
        if saved.isEmpty {
            EmptyNote(title: "Nothing saved yet.", detail: "Save places from Discover to keep them here.").padding(.horizontal, 20)
        } else {
            HStack {
                Text("\(saved.count) saved").font(.footnote).foregroundStyle(Theme.inkSoft)
                Spacer()
                ShareLink(item: SharePayload.list(ctx: ctx, name: "Places I want to go in \(ctx.city?.name ?? "")", places: saved.compactMap { cities.places[$0.placeId] }).shareText) {
                    Label("Share list", systemImage: "square.and.arrow.up").font(.footnote).foregroundStyle(Theme.accent).frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 20)
        }
        ForEach(saved) { s in
            if let p = cities.places[s.placeId] {
                Button { openPlace(p) } label: { PlaceRow(place: p, ctx: ctx) }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 20)
                    .contextMenu { Button("Remove", role: .destructive) { store.toggleSave(p, cityId: store.cityId) } }
            } else {
                Text(s.name).padding(20)
            }
            Hairline().padding(.horizontal, 20)
        }
    }

    // MARK: Journal

    @ViewBuilder
    private func journal(_ ctx: Ctx) -> some View {
        let entries = store.data.journal.sorted { $0.date > $1.date }
        Button { newMemory = JournalDraft() } label: { Label("New memory", systemImage: "plus").frame(maxWidth: .infinity) }
            .buttonStyle(InkButtonStyle(filled: false))
            .padding(20)
        if entries.isEmpty {
            InkArt(name: "art-journal-empty", opacity: 0.85)
                .frame(width: 170)
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
            EmptyNote(title: "No memories yet.", detail: "One line, a photo if you like, who you were with. That's it.").padding(.horizontal, 20)
        }
        ForEach(entries) { e in
            VStack(alignment: .leading, spacing: 10) {
                PhotoOrArt(entry: e)
                    .frame(height: 190)
                    .frame(maxWidth: .infinity)
                    .clipShape(Rectangle())
                HStack(alignment: .firstTextBaseline) {
                    Kicker([ctx.clock.format(e.date, "EEEdMMMM"), e.placeName].compactMap { $0 }.joined(separator: " · "))
                    Spacer()
                    Button { toggleFavourite(e) } label: {
                        Image(systemName: e.favourite ? "star.fill" : "star").foregroundStyle(e.favourite ? Theme.accent : Theme.inkFaint).frame(width: 40, height: 40)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(e.favourite ? "Remove from favourite lines" : "Mark as a favourite line")
                }
                Text("“\(e.line)”").font(.serif(.title3)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                if !e.with.isEmpty { Text("With \(e.with)").font(.footnote).foregroundStyle(Theme.inkSoft) }
                if let f = e.firstId, let first = Firsts.all.first(where: { $0.id == f }) {
                    Badge(text: first.title, icon: "sparkle", tint: Theme.accent)
                }
            }
            .padding(20)
            .contextMenu { Button("Delete memory", role: .destructive) { store.deleteJournal(e.id) } }
            Hairline().padding(.horizontal, 20)
        }
    }

    private func toggleFavourite(_ e: JournalEntry) {
        if let i = store.data.journal.firstIndex(where: { $0.id == e.id }) { store.data.journal[i].favourite.toggle() }
    }

    // MARK: Explored

    @ViewBuilder
    private func explored(_ ctx: Ctx) -> some View {
        if let city = ctx.city {
            let done = store.exploredAreas(cityId: city.id)
            let home = ctx.home
            let next = city.areas.enumerated().filter { !done.contains($0.offset) && $0.element.c >= 5 }
                .min { Geo.metres(home.lat, home.lon, $0.element.y, $0.element.x) < Geo.metres(home.lat, home.lon, $1.element.y, $1.element.x) }
            VStack(alignment: .leading, spacing: 12) {
                Kicker("Neighbourhoods")
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(done.count)").font(.custom(BrandFont.medium, size: 44, relativeTo: .largeTitle)).foregroundStyle(Theme.ink)
                    Text("of \(city.areas.count) explored").font(.subheadline).foregroundStyle(Theme.inkSoft)
                }
                ExploredMapView(city: city, explored: done, home: home, highlight: next?.offset)
                    .frame(height: 320)
                if let next {
                    let walk = Geo.walkMinutes(Geo.metres(home.lat, home.lon, next.element.y, next.element.x))
                    VStack(alignment: .leading, spacing: 6) {
                        Kicker("Next to explore", color: Theme.accent)
                        Text(next.element.n).font(.serif(.title2)).foregroundStyle(Theme.ink)
                        Text("\(Geo.walkLabel(walk)) from \(ctx.homeName) · \(next.element.c) places on the map").font(.footnote).foregroundStyle(Theme.inkSoft)
                        Button {
                            let day = ctx.clock.todayKey
                            store.addPlan(PlanItem(day: day, start: max(ctx.clock.minuteOfDay + 30, 11 * 60), end: max(ctx.clock.minuteOfDay + 30, 11 * 60) + 150, kind: .wander, title: "Wander", areaName: next.element.n))
                            store.moment = Moment(kicker: "Wander", title: "\(next.element.n) is on today's plan.")
                        } label: { Text("Add a wander to today").frame(maxWidth: .infinity) }
                        .buttonStyle(InkButtonStyle(filled: false))
                    }
                    .padding(.top, 6)
                }
                Text("An area fills in when you rate a place there, or mark a wander there as done.")
                    .font(.caption).foregroundStyle(Theme.inkSoft)
            }
            .padding(20)
        }
    }
}

// MARK: - Journal editor (photo resized on the device, stored locally)

struct JournalEditor: View {
    let draft: JournalDraft
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @State private var line = ""
    @State private var with = ""
    @State private var date = Date()
    @State private var pick: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var placeId: String?
    @State private var placeName: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(kicker: draft.firstId.flatMap { id in Firsts.all.first { $0.id == id }?.title } ?? "New memory", title: draft.prompt ?? "Keep a line") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PhotosPicker(selection: $pick, matching: .images) {
                        ZStack {
                            if let image {
                                Image(uiImage: image).resizable().scaledToFill()
                            } else {
                                Rectangle().fill(Theme.paperRaised)
                                VStack(spacing: 6) {
                                    Image(systemName: "photo").font(.title2)
                                    Text("Add a photo (optional)").font(.footnote)
                                }
                                .foregroundStyle(Theme.inkSoft)
                            }
                        }
                        .frame(height: 170).frame(maxWidth: .infinity).clipped()
                        .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 0.5))
                    }
                    .accessibilityLabel(image == nil ? "Add a photo" : "Change photo")
                    TextField("One line you'll want to read in ten years", text: $line, axis: .vertical)
                        .font(.serif(.title3)).lineLimit(2...5).padding(.vertical, 8).overlay(alignment: .bottom) { Hairline() }
                    TextField("Who were you with?", text: $with).padding(.vertical, 8).overlay(alignment: .bottom) { Hairline() }
                    if let placeName {
                        HStack {
                            Image(systemName: "mappin").foregroundStyle(Theme.inkSoft)
                            Text(placeName).font(.subheadline)
                            Spacer()
                            Button("Remove") { self.placeId = nil; self.placeName = nil }.buttonStyle(QuietButtonStyle(tint: Theme.inkSoft))
                        }
                    }
                    DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                    Text("Photos are resized on this phone and kept with your journal: in your backup, and in your own iCloud if you sign in.")
                        .font(.caption).foregroundStyle(Theme.inkSoft)
                    Button {
                        let photo = image.flatMap { PhotoStore.save($0) }
                        store.addJournal(JournalEntry(date: date, placeId: placeId, placeName: placeName, with: with, line: line.trimmingCharacters(in: .whitespacesAndNewlines), photo: photo, firstId: draft.firstId))
                        store.moment = Moment(kicker: "Journal", title: "Saved. A good one.")
                        dismiss()
                    } label: { Text("Save memory").frame(maxWidth: .infinity) }
                    .buttonStyle(InkButtonStyle())
                    .disabled(line.trimmingCharacters(in: .whitespaces).isEmpty)
                    .opacity(line.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
                }
                .padding(20)
            }
        }
        .paperBackground()
        .onAppear { placeId = draft.placeId; placeName = draft.placeName }
        .onChange(of: pick) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    image = img
                }
            }
        }
    }
}
