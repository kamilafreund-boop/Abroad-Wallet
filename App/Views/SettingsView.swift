import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// City, budget, taste, look, account and data. On its own page, or under the profile in You.
struct SettingsView: View {
    /// Just the sections, for a page that brings its own header and scrolling.
    var embedded = false
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @State private var showCity = false
    @State private var pickedCity: String?
    @State private var showQuiz = false
    @State private var showBudget = false
    @State private var convertedNote: String?

    var body: some View {
        Group {
            if embedded {
                sections(Ctx(store, cities))
            } else {
                VStack(spacing: 0) {
                    SheetHeader(kicker: "Settings", title: "Your semester") { dismiss() }
                    ScrollView { sections(Ctx(store, cities)) }
                }
                .paperBackground()
            }
        }
        .sheet(isPresented: $showCity) {
            CityPicker(selected: $pickedCity, confirmTitle: "Use this city") {
                if let id = pickedCity, id != store.data.settings.cityId {
                    let old = store.data.settings.cityId.flatMap { cities.entry($0) }
                    convertedNote = store.moveCity(to: id, from: old, to: cities.entry(id), perEur: cities.index?.fxPerEur ?? [:])
                }
                showCity = false
            }
            .paperBackground()
        }
        .sheet(isPresented: $showQuiz) { QuizView() }
        .sheet(isPresented: $showBudget) { BudgetSetupSheet() }
        .onAppear { pickedCity = store.data.settings.cityId }
    }

    private func sections(_ ctx: Ctx) -> some View {
                VStack(alignment: .leading, spacing: 0) {
                    group("City") {
                        row(ctx.city?.name ?? "Choose a city", detail: "Change city", icon: "building.2") { showCity = true }
                        if let convertedNote {
                            Text(convertedNote).font(.caption).foregroundStyle(Theme.inkSoft)
                                .fixedSize(horizontal: false, vertical: true).padding(.bottom, 10)
                        }
                        Hairline()
                        if let city = ctx.city {
                            Menu {
                                Button("City centre") { store.setHome(nil, in: city) }
                                ForEach(city.areas.indices.sorted { city.areas[$0].n < city.areas[$1].n }, id: \.self) { i in
                                    Button(city.areas[i].n) { store.setHome(i, in: city) }
                                }
                            } label: {
                                HStack {
                                    Image(systemName: "house").frame(width: 24)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("Home base: \(ctx.homeName)")
                                        Text("Walking times are measured from here.").font(.caption).foregroundStyle(Theme.inkSoft)
                                    }
                                    .multilineTextAlignment(.leading)
                                    Spacer()
                                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                                }
                                .font(.subheadline).foregroundStyle(Theme.ink).frame(minHeight: 52)
                            }
                        }
                    }
                    group("Budget") {
                        row("Budget, dates and currency", detail: nil, icon: "banknote") { showBudget = true }
                    }
                    group("Taste") {
                        Text(store.data.profile?.summary(currency: ctx.currency) ?? "No quiz yet").font(.subheadline).foregroundStyle(Theme.ink).padding(.vertical, 8)
                        row(store.data.profile == nil ? "Take the taste quiz" : "Retake the quiz", detail: nil, icon: "slider.horizontal.below.square.filled.and.square") { showQuiz = true }
                    }
                    group("Look") {
                        Picker("Appearance", selection: Binding(get: { store.data.settings.appearance }, set: { store.data.settings.appearance = $0 })) {
                            ForEach(Appearance.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .padding(.vertical, 8)
                        TextSizeControl()
                    }
                    group("Reminders") {
                        Toggle(isOn: Binding(get: { store.data.settings.reminders }, set: { on in
                            store.data.settings.reminders = on
                            Task { await Reminders.refresh(store: store, ctx: Ctx(store, cities), requestIfNeeded: on) }
                        })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Gentle reminders")
                                Text("At most two at a time: weekends left on a Friday, and a place you saved weeks ago. Scheduled on this phone; nothing is sent anywhere.")
                                    .font(.caption).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(Theme.accentFill)
                        .padding(.vertical, 8)
                    }
                    group("Smarter suggestions") {
                        Toggle(isOn: Binding(get: { store.data.settings.learnFromPlaces == true }, set: { on in
                            if on { Signals.shared.turnOnPlaces(store: store) } else { Signals.shared.turnOffPlaces(store: store) }
                        })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Learn from where I go")
                                Text("With location set to Always, iOS tells the app when you've spent a while somewhere. Places it recognises teach your suggestions and the day planner, and it may ask how one was. Kept on this phone only.")
                                    .font(.caption).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(Theme.accentFill)
                        .padding(.vertical, 8)
                        if store.data.settings.learnFromPlaces == true && !Signals.shared.visitsActive {
                            Button {
                                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                            } label: {
                                Text("Location isn't set to Always yet, so it can't notice stops. Open iOS Settings to change it.")
                                    .font(.caption).multilineTextAlignment(.leading)
                            }
                            .buttonStyle(QuietButtonStyle())
                            .padding(.bottom, 8)
                        }
                        Hairline()
                        Toggle(isOn: Binding(get: { store.data.settings.useCalendar == true }, set: { on in
                            if on { Task { await Signals.shared.turnOnCalendar(store: store) } } else { store.data.settings.useCalendar = false }
                        })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Plan around my calendar")
                                Text("Plan my day leaves room for your classes and plans. Events are read on this phone and never stored or sent.")
                                    .font(.caption).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(Theme.accentFill)
                        .padding(.vertical, 8)
                        if (store.data.detectedVisits ?? []).isEmpty == false {
                            Button("Forget the places it noticed") { store.data.detectedVisits = [] }
                                .buttonStyle(QuietButtonStyle(tint: Theme.inkSoft))
                                .padding(.bottom, 8)
                        }
                    }
                    group("Account") { AccountRows() }
                    group("Data") { DataExportRows() }
                    group("Privacy") {
                        Text(GoogleAuth.isConfigured
                             ? "Everything you enter lives on this phone: no analytics, no tracking, and no account unless you sign in. Signed in with Apple or Google, your semester also syncs through your own iCloud, encrypted on the phone so only your devices can read it. Google only learns that you signed in, and nothing comes to us. If you make or join a group, your profile and what you add to it go to the people in that group through iCloud, encrypted so only they can read it; anyone with its invite link can join. Inviting from Contacts uses Apple's contact picker, so the app sees only the people you pick, just to address the message you send, and keeps nothing. Location is used only when you tap Show where I am on Explore's map or turn on Learn from where I go, and calendar only if you turn it on; what they show stays on this phone, even when you sync. Apart from signing in, iCloud sync and groups, a once-a-day check for the newest student deals and the street map on Explore's Map, which Apple Maps draws for the area on screen, and the university and home town in your profile, where Apple's map search gets what you type to suggest matches, the app makes no network requests; every city's place data ships inside it, so the rest works offline. Links out, such as Google Maps or Booking.com for somewhere to sleep on a trip, open only when you tap them." + StayLinks.privacyNote
                             : "Everything you enter lives on this phone: no analytics, no tracking, and no account unless you sign in. Signed in, your semester also syncs through your own iCloud, encrypted on the phone so only your devices can read it; nothing comes to us. If you make or join a group, your profile and what you add to it go to the people in that group through iCloud, encrypted so only they can read it; anyone with its invite link can join. Inviting from Contacts uses Apple's contact picker, so the app sees only the people you pick, just to address the message you send, and keeps nothing. Location is used only when you tap Show where I am on Explore's map or turn on Learn from where I go, and calendar only if you turn it on; what they show stays on this phone, even when you sync. Apart from iCloud sync and groups, a once-a-day check for the newest student deals and the street map on Explore's Map, which Apple Maps draws for the area on screen, and the university and home town in your profile, where Apple's map search gets what you type to suggest matches, the app makes no network requests; every city's place data ships inside it, so the rest works offline. Links out, such as Google Maps or Booking.com for somewhere to sleep on a trip, open only when you tap them." + StayLinks.privacyNote)
                            .font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, 8)
                    }
                    group("Credits") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Place data © OpenStreetMap contributors, available under the Open Database Licence (ODbL).")
                            Link("openstreetmap.org/copyright", destination: URL(string: "https://www.openstreetmap.org/copyright")!).foregroundStyle(Theme.accent)
                            Text("Prices are estimates from typical costs per kind of place, scaled per city, never listed prices. Currency conversions use approximate reference rates (\(cities.index?.fxDate ?? "")) unless you set your own.")
                            Text("Data built \(ctx.city?.built ?? cities.index?.built ?? "").")
                        }
                        .font(.footnote).foregroundStyle(Theme.inkSoft).padding(.vertical, 8)
                    }
                }
                .padding(.bottom, 40)
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Kicker(title).padding(.top, 22).padding(.bottom, 6)
            content()
            Hairline()
        }
        .padding(.horizontal, 20)
    }

    private func row(_ title: String, detail: String?, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon).frame(width: 24)
                Text(title)
                Spacer()
                if let detail { Text(detail).font(.caption).foregroundStyle(Theme.inkSoft) }
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.inkFaint)
            }
            .font(.subheadline).foregroundStyle(Theme.ink).frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Backup, restore and exports

/// Opened from Money; the same rows are in Settings.
struct DataSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(kicker: "Your data", title: "Export and back up") { dismiss() }
            ScrollView { DataExportRows().padding(.horizontal, 20).padding(.bottom, 30) }
        }
        .paperBackground()
    }
}

struct DataExportRows: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @State private var shareURL: ShareFile?
    @State private var importing = false
    @State private var confirmRestore: Data?
    @State private var confirmErase = false
    @State private var confirmClear = false
    @State private var error: String?

    var body: some View {
        let ctx = Ctx(store, cities)
        VStack(spacing: 0) {
            button("Export expenses (CSV)", icon: "tablecells") {
                share(name: "semester-expenses.csv", data: Data(store.expensesCSV(currency: ctx.currency).utf8))
            }
            Hairline()
            button("Back up everything (JSON)", icon: "externaldrive") {
                do { share(name: "semester-wallet-backup-\(ctx.clock.todayKey).json", data: try store.backupData()) }
                catch { self.error = "Couldn't create the backup." }
            }
            Hairline()
            button("Restore from a backup", icon: "arrow.counterclockwise") { importing = true }
            Hairline()
            button("Export map fixes for OpenStreetMap (\(store.data.fixes.count))", icon: "map") {
                share(name: "openstreetmap-fixes.txt", data: Data(store.fixesText().utf8))
            }
            if store.data.hasSample {
                Hairline()
                button("Start with my own (clear the sample)", icon: "sparkles") { confirmClear = true }
            }
            Hairline()
            button("Erase everything", icon: "trash", tint: Theme.rose) { confirmErase = true }
            Text(Sync.shared.isSignedIn
                 ? "A backup includes your journal photos. iCloud keeps a copy too while you're signed in."
                 : "A backup includes your journal photos, so a lost phone doesn't mean a lost semester. Keep it somewhere safe; unless you sign in to sync, it's the only copy outside this phone.")
                .font(.caption).foregroundStyle(Theme.inkSoft).padding(.vertical, 8)
            if let error { Text(error).font(.caption).foregroundStyle(Theme.rose) }
        }
        .sheet(item: $shareURL) { ActivityView(items: [$0.url]).presentationDetents([.medium, .large]) }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            confirmRestore = try? Data(contentsOf: url)
            if confirmRestore == nil { error = "Couldn't read that file." }
        }
        .confirmationDialog("Replace everything on this phone with the backup?", isPresented: Binding(get: { confirmRestore != nil }, set: { if !$0 { confirmRestore = nil } }), titleVisibility: .visible) {
            Button("Restore backup", role: .destructive) {
                if let d = confirmRestore {
                    do { try store.restore(from: d) } catch { self.error = "That doesn't look like a Semester Wallet backup." }
                }
                confirmRestore = nil
            }
        } message: { Text(Sync.shared.isSignedIn ? "Your current data here and in iCloud will be replaced by the backup." : "Your current data will be replaced by the backup.") }
        .confirmationDialog("Clear the sample semester?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Start with my own") { store.startOwn() }
        } message: { Text("Removes the made-up places, memories, spending and jar deposits. Your own places, plans and spending stay.") }
        .confirmationDialog(Sync.shared.isSignedIn ? "Erase everything on this phone and in iCloud?" : "Erase everything on this phone?", isPresented: $confirmErase, titleVisibility: .visible) {
            Button("Erase everything", role: .destructive) {
                if Sync.shared.isSignedIn {
                    // the iCloud copy goes first, so a phone that's offline doesn't erase only half
                    Task {
                        if await Sync.shared.deleteAccount() { store.eraseEverything() }
                        else { error = "Couldn't reach iCloud, so nothing was erased. Try again when you're online." }
                    }
                } else {
                    store.eraseEverything()
                }
            }
        } message: {
            Text(Sync.shared.isSignedIn
                 ? "This deletes your budget, expenses, lists, journal, photos and profile here and in iCloud, and signs you out. It can't be undone unless you have a backup. Groups you're in stay until you leave them."
                 : "This deletes your budget, expenses, lists, journal, photos and profile. It can't be undone unless you have a backup. Groups you're in stay until you leave them.")
        }
    }

    private func share(name: String, data: Data) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: url, options: .atomic)
            shareURL = ShareFile(url: url)
        } catch { self.error = "Couldn't prepare the file." }
    }

    private func button(_ title: String, icon: String, tint: Color = Theme.ink, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack { Image(systemName: icon).frame(width: 24); Text(title); Spacer() }
                .font(.subheadline).foregroundStyle(tint).frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ShareFile: Identifiable {
    let url: URL
    var id: String { url.path }
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}


/// Text size, with a live preview so it's easy to see what each step looks like.
struct TextSizeControl: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let current = store.data.settings.textSize ?? .phone
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Text size").font(.subheadline).foregroundStyle(Theme.ink)
                Spacer()
                Text(current.title).font(.footnote).foregroundStyle(Theme.inkSoft)
            }
            HStack(spacing: 6) {
                ForEach(TextSize.allCases, id: \.self) { size in
                    let on = size == current
                    Button {
                        store.data.settings.textSize = size == .phone ? nil : size
                    } label: {
                        Text(size.short)
                            .font(.jost(.footnote, on ? .medium : .regular))
                            .dynamicTypeSize(.large)          // the buttons stay the same size, so they always fit
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .foregroundStyle(on ? Theme.paper : Theme.ink)
                            .background {
                                RoundedRectangle(cornerRadius: 2).fill(on ? Theme.ink : Color.clear)
                                RoundedRectangle(cornerRadius: 2).strokeBorder(on ? Theme.ink : Theme.ruleStrong, lineWidth: 0.75)
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(size.title)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            // preview, at the chosen size
            VStack(alignment: .leading, spacing: 6) {
                Kicker("Preview")
                Text("Mercado de San Antón").font(.serif(.headline, weight: .semibold)).foregroundStyle(Theme.ink)
                Text("Market downstairs, rooftop terrace upstairs. About €12 a head.")
                    .font(.footnote).foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 2).fill(Theme.paperRaised))
            .dynamicTypeSize(current.range)
            Text(current == .phone ? "Follows your iPhone's text size, up to the largest size the app is laid out for." : "Changes text everywhere in the app. Layouts adjust so nothing gets cut off.")
                .font(.caption).foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
    }
}
