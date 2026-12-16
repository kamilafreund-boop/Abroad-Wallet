import WidgetKit
import SwiftUI
import UIKit

// Home Screen and Lock Screen widgets: today's plan and money left this week, in the app's
// paper-and-ink look. They read the snapshot the app writes to the shared app group.

private enum Ink {
    static let paper = Color(light: 0xF3EFE7, dark: 0x0A1238)
    static let ink = Color(light: 0x002FA7, dark: 0xC8D3F5)
    static let soft = Color(light: 0x485DA4, dark: 0xA9B8EE)
    static let accent = Color(light: 0x002FA7, dark: 0x8EA6FF)
    static let rose = Color(light: 0xAE3528, dark: 0xF0A9A0)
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
                .font(.custom("Jost-Medium", size: 28, relativeTo: .title))
                .monospacedDigit()
                .foregroundStyle(s.over ? Ink.rose : Ink.ink)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(s.leftCaption).font(.caption2).foregroundStyle(Ink.soft)
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s.city.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.8).foregroundStyle(Ink.accent)
            money
            Spacer(minLength: 0)
            if let first = s.items.first {
                VStack(alignment: .leading, spacing: 1) {
                    Text(first.time).font(.custom("Jost-Regular", size: 11, relativeTo: .caption2).monospacedDigit()).foregroundStyle(Ink.soft)
                    Text(first.title).font(.custom("Jost-Medium", size: 13, relativeTo: .footnote)).foregroundStyle(Ink.ink).lineLimit(2)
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
                Text(s.city.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.8).foregroundStyle(Ink.accent)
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
                            Text(item.time).font(.custom("Jost-Regular", size: 11, relativeTo: .caption2).monospacedDigit()).foregroundStyle(Ink.soft)
                            Text(item.title).font(.custom("Jost-Medium", size: 12, relativeTo: .caption)).foregroundStyle(Ink.ink).lineLimit(1)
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
