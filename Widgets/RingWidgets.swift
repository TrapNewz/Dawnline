import AppIntents
import DawnlineCore
import SwiftUI
import WidgetKit

/// One picture of the rings.
struct RingEntry: TimelineEntry {
    let date: Date
    /// Nil until Dawnline has left something for the widgets.
    var moment: Rings.Moment?
    var theme: Rings.Theme

    init(date: Date, moment: Rings.Moment? = nil, theme: Rings.Theme? = nil) { (self.date, self.moment, self.theme) = (date, moment, theme ?? Rings.example(at: date).theme) }

    /// For the page where someone picks a widget.
    static func example(at now: Date) -> RingEntry { RingEntry(date: now, moment: Rings.example(at: now).moments[0]) }
}

/// Dawnline has worked out everything ahead of time. Here it only becomes pictures.
struct RingProvider: TimelineProvider {
    func placeholder(in context: Context) -> RingEntry { .example(at: .now) }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (RingEntry) -> Void) {
        let now = Date.now
        if context.isPreview { return completion(.example(at: now)) }
        completion(Self.entries(from: now, most: 1).first ?? RingEntry(date: now))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<RingEntry>) -> Void) {
        let now = Date.now, entries = Self.entries(from: now, most: 150)
        RingStore.confirm()
        // Without anything to show it looks again soon. Dawnline also says so itself when there is something new.
        guard let last = entries.last else { return completion(Timeline(entries: [RingEntry(date: now)], policy: .after(now.addingTimeInterval(900)))) }
        completion(Timeline(entries: entries, policy: entries.count > 1 ? .after(last.date) : .after(now.addingTimeInterval(6 * 3600))))
    }

    private static func entries(from now: Date, most: Int) -> [RingEntry] {
        guard let rings = RingStore.read()?.from(now) else { return [] }
        var entries: [RingEntry] = []
        for (index, moment) in rings.moments.enumerated() {
            let next = index + 1 < rings.moments.count ? rings.moments[index + 1].at : nil
            for date in [moment.at] + moment.ticks(until: next) where entries.count < most { entries.append(RingEntry(date: date, moment: moment, theme: rings.theme)) }
        }
        return entries
    }
}

struct RoutineRingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "routine-ring", provider: RingProvider()) { entry in
            RingFace(entry: entry, place: "routine") { moment, colours in RoutineRing(moment: moment, now: entry.date, colours: colours) } small: { moment in
                SmallRing(part: moment.part(at: entry.date)) { Image(systemName: Self.symbol(of: moment)).font(.system(size: 18, weight: .semibold)) }
            }
        }
        .configurationDisplayName("Routine")
        .description("How far your routine is, and the time of the task.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
        .contentMarginsDisabled()
    }

    static func symbol(of moment: Rings.Moment) -> String {
        switch moment.routine.state {
        case .running(let step, _, _): step.symbol
        case .paused: "pause.fill"
        case .done: "checkmark"
        case .waiting, .free: moment.routine.symbol
        }
    }
}

struct TodoRingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "todo-ring", provider: RingProvider()) { entry in
            RingFace(entry: entry, place: "todo") { moment, colours in TodoRing(count: moment.todo, colours: colours) } small: { moment in
                SmallRing(part: moment.todo.all == 0 ? 1 : moment.todo.part) {
                    if moment.todo.left > 0 { Text("\(moment.todo.left)").font(.system(size: 22, weight: .semibold)) } else { Image(systemName: "checkmark").font(.system(size: 18, weight: .semibold)) }
                }
            }
        }
        .configurationDisplayName("To-do")
        .description("How many of today's to-dos are left.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
        .contentMarginsDisabled()
    }
}

struct DayRingsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "day-rings", provider: RingProvider()) { entry in
            RingFace(entry: entry, place: "routine") { moment, colours in
                DayRings(moment: moment, now: entry.date, colours: colours) { button in
                    Button(intent: IslandPress(button, on: moment.routine.subject)) { RingButtonLabel(button: button, colours: colours) }.buttonStyle(.plain)
                }
            } small: { _ in EmptyView() }
        }
        .configurationDisplayName("Your day")
        .description("Routine, to-dos and water in one. Start and finish tasks right here.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

/// What all of them have in common: the colours of the theme, and what they say before Dawnline was opened.
private struct RingFace<Large: View, Small: View>: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    let entry: RingEntry
    let place: String
    @ViewBuilder let large: (Rings.Moment, RingColours) -> Large
    @ViewBuilder let small: (Rings.Moment) -> Small

    private var colours: RingColours {
        guard mode == .fullColor else { return RingColours(plain: ()) }
        let isDark = entry.moment?.isDark ?? true
        return RingColours(entry.theme.look(isDark: isDark), ink: entry.theme.ink, isDark: isDark)
    }

    var body: some View {
        Group {
            if family == .accessoryCircular {
                if let moment = entry.moment { small(moment) } else { SmallRing(part: 0) { Image(systemName: "sunrise.fill") } }
            } else if let moment = entry.moment {
                large(moment, colours).padding(14)
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "sunrise.fill").font(.system(size: 26)).foregroundStyle(colours.routine)
                    Text("Open Dawnline once").font(.system(size: 13, weight: .medium)).foregroundStyle(colours.soft).multilineTextAlignment(.center)
                }
                .padding(14)
            }
        }
        .containerBackground(for: .widget) { LinearGradient(colors: colours.ground, startPoint: .top, endPoint: .bottom) }
        .widgetURL(URL(string: "dawnline://\(place)"))
    }
}

/// On the Lock Screen, and small on an Apple Watch.
private struct SmallRing<Middle: View>: View {
    let part: Double
    @ViewBuilder let middle: Middle

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            Ring(part: part, colour: .white, track: .white.opacity(0.25), width: 5).widgetAccentable().padding(1)
            middle
        }
    }
}
