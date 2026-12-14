import WidgetKit
import SwiftUI
import UIKit

// Home Screen and Lock Screen widgets: today's plan and money left this week, in the app's
// paper-and-ink look. They read the snapshot the app writes to the shared app group.

private enum Ink {
    static let paper = Color(light: 0xF4EFE6, dark: 0x14161B)
    static let ink = Color(light: 0x1D1B18, dark: 0xECE5D8)
    static let soft = Color(light: 0x5A5348, dark: 0xA9A194)
    static let brass = Color(light: 0x7A5A22, dark: 0xC9A45C)
    static let oxblood = Color(light: 0x7C2D2D, dark: 0xD98080)
    static let positive = Color(light: 0x3B6532, dark: 0x93C287)
}

private extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { t in
            let v = t.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        })
    }
}

struct SemesterEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let isPlaceholder: Bool
}

struct SemesterProvider: TimelineProvider {
    func placeholder(in context: Context) -> SemesterEntry {
        SemesterEntry(date: Date(), snapshot: .placeholder, isPlaceholder: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (SemesterEntry) -> Void) {
        let s = WidgetSnapshot.read()
        completion(SemesterEntry(date: Date(), snapshot: s ?? .placeholder, isPlaceholder: s == nil))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SemesterEntry>) -> Void) {
        let s = WidgetSnapshot.read()
        let entry = SemesterEntry(date: Date(), snapshot: s ?? .placeholder, isPlaceholder: s == nil)
        // the app refreshes the widget whenever it's closed; check again within the hour anyway
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(3600))))
    }
}

// MARK: - Views

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SemesterEntry

    private var s: WidgetSnapshot { entry.snapshot }

    var body: some View {
        switch family {
        case .accessoryInline:
            Text("\(s.left) \(s.leftCaption)")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("\(s.left) \(s.leftCaption)").font(.headline).widgetAccentable()
                if let first = s.items.first {
                    Text("\(first.time) \(first.title)").font(.caption).lineLimit(1)
                } else if let tip = s.freeTip {
                    Text(tip).font(.caption).lineLimit(2)
                } else {
                    Text("Nothing planned today").font(.caption)
                }
            }
        case .systemSmall:
            small
        default:
            medium
        }
    }

    private var money: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(s.left)
                .font(.system(.title, design: .serif).weight(.medium))
                .monospacedDigit()
                .foregroundStyle(s.over ? Ink.oxblood : Ink.ink)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(s.leftCaption).font(.caption2).foregroundStyle(Ink.soft)
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s.city.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.8).foregroundStyle(Ink.brass)
            money
            Spacer(minLength: 0)
            if let first = s.items.first {
                VStack(alignment: .leading, spacing: 1) {
                    Text(first.time).font(.system(.caption2, design: .serif).monospacedDigit()).foregroundStyle(Ink.soft)
                    Text(first.title).font(.system(.footnote, design: .serif).weight(.medium)).foregroundStyle(Ink.ink).lineLimit(2)
                }
            } else {
                Text("Nothing planned. Free time is allowed.").font(.caption2).foregroundStyle(Ink.soft).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(s.city.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.8).foregroundStyle(Ink.brass)
                money
                Spacer(minLength: 0)
                if let tip = s.freeTip {
                    Label(tip, systemImage: "ticket").font(.caption2).foregroundStyle(Ink.positive).lineLimit(3)
                }
            }
            .frame(width: 120, alignment: .leading)
            Rectangle().fill(Ink.soft.opacity(0.3)).frame(width: 0.5)
            VStack(alignment: .leading, spacing: 5) {
                Text("TODAY").font(.system(size: 10, weight: .semibold)).tracking(0.8).foregroundStyle(Ink.soft)
                if s.items.isEmpty {
                    Text("Nothing planned yet. Open Plan my day to fill it.").font(.caption).foregroundStyle(Ink.soft)
                } else {
                    ForEach(s.items.prefix(3), id: \.self) { item in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(item.time).font(.system(.caption2, design: .serif).monospacedDigit()).foregroundStyle(Ink.soft)
                            Text(item.title).font(.system(.caption, design: .serif).weight(.medium)).foregroundStyle(Ink.ink).lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SemesterToday", provider: SemesterProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(for: .widget) { Ink.paper }
        }
        .configurationDisplayName("Today")
        .description("Money left this week and what's next on today's plan.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

@main
struct SemesterWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
    }
}
