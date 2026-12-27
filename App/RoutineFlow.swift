import SwiftUI
import DawnlineCore

/// The title over a list of tasks. Edit brings out the grips that slide them to another place, and Track time opens the cards that take the time of one.
struct TasksTitle: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var isMoving: Bool
    /// One task alone has nowhere to go.
    let canMove: Bool
    var id = "editTasks"
    /// Gets how far down the screen the button is, for the cards to come from there. Nil without tasks.
    var track: ((CGFloat) -> Void)?
    @State private var y: CGFloat = 0

    var body: some View {
        // With very large text, the symbol of the stopwatch says enough.
        ViewThatFits(in: .horizontal) {
            row(hasWords: true)
            row(hasWords: false)
        }
        .sensoryFeedback(.selection, trigger: isMoving)
        .onChange(of: canMove) { if !canMove { isMoving = false } }
    }

    private func row(hasWords: Bool) -> some View {
        HStack(spacing: 6) {
            Text("Tasks").sectionTitle()
            Spacer(minLength: 8)
            if let track, !isMoving {
                Button { track(y) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "stopwatch")
                        if hasWords { Text("Track time") }
                    }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Palette.tick)
                    .readsOnWallpaper()
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.press(0.94))
                .padding(.vertical, -10)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midY } action: { y = $0 }
                .accessibilityLabel("Track time")
                .accessibilityHint("Takes the time while you do a task")
                .accessibilityIdentifier("trackTime")
                .transition(.pop(reduceMotion))
            }
            if canMove {
                Button { withAnimation(.move(0.3)) { isMoving.toggle() } } label: {
                    Text(isMoving ? "Done" : "Edit")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Palette.tick)
                        .readsOnWallpaper()
                        .contentTransition(.opacity)
                        .frame(minWidth: 60, minHeight: 44, alignment: .trailing)
                        .contentShape(.rect)
                }
                .buttonStyle(.press(0.94))
                // Easy to hit, without pushing the list down.
                .padding(.vertical, -10)
                .accessibilityHint(isMoving ? "Hides the grips" : "Shows grips that move the tasks")
                .accessibilityIdentifier(id)
            }
        }
    }
}

/// A routine in the order it runs. A tap on a task opens it. While its order is being changed, the grip beside it slides it to another place.
struct RoutineFlow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pageScroller) private var scroller
    @Environment(\.cardGround) private var ground
    let tasks: [RoutineTask]
    let routine: UUID
    /// Only then are the grips there, so that nothing moves by accident.
    let isMoving: Bool
    var fill = Palette.card
    var showsDays = false
    /// Gets the task and how far down the screen it is.
    let open: (RoutineTask, CGFloat) -> Void

    /// The row under the finger moves with it at once. The others follow `shown`, which changes with an animation.
    @State private var held: Held?
    @State private var shown: Sliding?
    /// Let go, and on its way to its place. Until it is there, the rows are still laid out in the order they had before:
    /// if the list changed right away, one animation for the list and one for the row would have to cancel each other out, and they don't.
    @State private var landing: Landing?
    /// The one that was moved last. It stays above the others until it has settled.
    @State private var top: UUID?
    @State private var places = Places()
    @GestureState private var isTouched = false

    private struct Held {
        let id: UUID
        let from: Int
        let heights: [Double]
        /// Where the page was scrolled to when it was picked up.
        let scroll: Double
        var finger = 0.0
        var moved = 0.0
        /// From -1 to 1: how fast the page scrolls, because the finger is close to its end.
        var pull = 0.0
    }

    private struct Landing: Equatable {
        let id = UUID()
        let before: [UUID]
        let after: [UUID]
    }

    /// Where the rows are. Not watched, so scrolling costs nothing.
    private final class Places { var frames: [UUID: CGRect] = [:] }

    private static var shift: Animation { .move(0.34, bounce: 0.16) }

    /// The rows as they are laid out.
    private var rows: [RoutineTask] {
        guard let landing else { return tasks }
        let byID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return landing.before.compactMap { byID[$0] }
    }

    var body: some View {
        VStack(spacing: corners.gap) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, task in
                let isHeld = held?.id == task.id
                row(task, at: index, isHeld: isHeld)
                    .offset(y: isHeld ? held?.moved ?? 0 : landing == nil ? shown?.offset(of: index) ?? 0 : shown?.landing(of: index) ?? 0)
                    .zIndex(task.id == top ? 1 : 0)
                    .transition(.settle(reduceMotion))
            }
        }
        // One card behind them, so that no hole opens up where a row was.
        .environment(\.liesInRows, true)
        .background { if corners.joinsRows { if ground == .wallpaper { WindowGlass(shape: CornerShape(corners.card())) } else { CornerShape(corners.card()).fill(fill) } } }
        .sensoryFeedback(.selection, trigger: shown?.target)
        .sensoryFeedback(.impact(weight: .light), trigger: held?.id)
        // iOS can take the finger away without saying that the gesture ended.
        .onChange(of: isTouched) { if !isTouched { drop() } }
        // Someone else changed the list, such as Obsidian.
        .onChange(of: tasks.map(\.id)) { _, now in if landing.map({ $0.after != now }) ?? (held != nil) { (held, shown, landing, top) = (nil, nil, nil, nil) } }
        .onChange(of: isMoving) { if !isMoving { drop() } }
    }

    private var hasGrips: Bool { isMoving && tasks.count > 1 }

    private func row(_ task: RoutineTask, at index: Int, isHeld: Bool) -> some View {
        HStack(spacing: 0) {
            Button { open(task, places.frames[task.id]?.midY ?? 0) } label: {
                HStack(spacing: 14) {
                    Badge(symbol: task.symbol, fill: task.tint.fill, ink: task.tint.ink)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                        if showsDays, task.weekdays != RoutineTask.everyDay { Text(model.dayNames(task.weekdays)).font(.subheadline).foregroundStyle(Palette.soft) }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    LengthText(length: task.length)
                }
                .padding(.leading, 14)
                .padding(.trailing, hasGrips ? 4 : 18)
                .padding(.vertical, 9)
                .contentShape(.rect)
            }
            .buttonStyle(.press(0.98))
            .accessibilityHint("Opens it to make changes")
            .accessibilityIdentifier("task \(task.name)")
            if hasGrips { grip(task, at: index).transition(.pop(reduceMotion)) }
        }
        .tile(isHeld ? 0 : shown?.place(of: index) ?? index, of: isHeld ? 1 : tasks.count, isRaised: top == task.id, fill: fill, line: 72)
        .opensPage(task.id.uuidString, fill: fill)
        .shadow(color: .black.opacity(isHeld ? 0.16 : 0), radius: isHeld ? 14 : 0, y: isHeld ? 6 : 0)
        .scaleEffect(isHeld && !reduceMotion ? 1.025 : 1)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { places.frames[task.id] = $0 }
    }

    private func grip(_ task: RoutineTask, at index: Int) -> some View {
        // While a row lands, the list has its new order already.
        let index = tasks.firstIndex { $0.id == task.id } ?? index
        return Image(systemName: "line.3.horizontal")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Palette.quietInk.opacity(held?.id == task.id ? 1 : 0.8))
            .frame(width: 48)
            .frame(minHeight: 52, maxHeight: .infinity)
            .contentShape(.rect)
            .highPriorityGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .updating($isTouched) { _, state, _ in state = true }
                    .onChanged { slide(task, to: $0) }
                    .onEnded { _ in drop() }
            )
            .accessibilityElement()
            .accessibilityLabel("Move \(task.name)")
            .accessibilityValue("\(index + 1) of \(tasks.count)")
            .accessibilityHint("Swipe up or down to change its place")
            .accessibilityAdjustableAction { direction in
                let place = direction == .increment ? index + 1 : index - 1
                guard tasks.indices.contains(place) else { return }
                var order = tasks.map(\.id)
                order.swapAt(index, place)
                withAnimation(Self.shift) { model.change { $0.setOrder(order, in: routine) } }
            }
            .accessibilityIdentifier("grip \(task.name)")
    }

    // MARK: Sliding

    private func slide(_ task: RoutineTask, to finger: DragGesture.Value) {
        if held == nil {
            land()
            guard let from = tasks.firstIndex(where: { $0.id == task.id }) else { return }
            let heights = tasks.map { Double(places.frames[$0.id]?.height ?? 62) }
            withAnimation(Self.shift) { (self.top, held) = (task.id, Held(id: task.id, from: from, heights: heights, scroll: scroller?.y ?? 0)) }
        }
        guard held?.id == task.id else { return }
        held?.finger = Double(finger.translation.height)
        follow()
        guard let scroller, scroller.frame.height > 0 else { return }
        let zone = 84.0, y = Double(finger.location.y), top = Double(scroller.frame.minY) + zone, bottom = Double(scroller.frame.maxY) - zone
        let wasStill = held?.pull == 0
        held?.pull = y > bottom ? min(1, (y - bottom) / zone) : y < top ? max(-1, (y - top) / zone) : 0
        if wasStill, held?.pull != 0 { scroll(with: scroller) }
    }

    /// The page goes on for as long as the finger stays close to its end.
    private func scroll(with scroller: PageScroller) {
        Task {
            while let pull = held?.pull, pull != 0 {
                scroller.move(by: pull * 9)
                try? await Task.sleep(for: .milliseconds(16))
                follow()
            }
        }
    }

    private func follow() {
        guard let held else { return }
        let now = Sliding(from: held.from, moved: held.finger + (scroller?.y ?? 0) - held.scroll, heights: held.heights, gap: corners.gap)
        self.held?.moved = now.moved
        if now.target != (shown?.target ?? held.from) || shown == nil { withAnimation(Self.shift) { shown = now } }
    }

    private func drop() {
        guard let held else { return }
        let before = tasks.map(\.id)
        guard before.count == held.heights.count else { return withAnimation(Self.shift) { (self.held, shown, top) = (nil, nil, nil) } }
        let now = Sliding(from: held.from, moved: held.moved, heights: held.heights, gap: corners.gap), new = Landing(before: before, after: now.order(of: before))
        // It is saved at once. What can be seen follows as soon as the row is there.
        landing = new
        if now.target != held.from { model.change { $0.setOrder(new.after, in: routine) } }
        withAnimation(Self.shift, completionCriteria: .removed) { (self.held, shown) = (nil, now) } completion: { if landing == new { land() } }
        // It is there long before the spring has come to rest, and becomes one of the others again.
        Task {
            try? await Task.sleep(for: .seconds(0.32))
            if landing == new { withAnimation(.move(0.2)) { top = nil } }
        }
    }

    /// The rows are where the new order puts them, so nothing moves when it takes over.
    private func land() {
        guard landing != nil else { return }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { (landing, shown) = (nil, nil) }
        withAnimation(.move(0.2)) { top = nil }
    }
}

// MARK: Scrolling while a row is slid

/// Lets something on a page scroll that page.
@MainActor final class PageScroller {
    fileprivate(set) var y = 0.0
    fileprivate(set) var frame = CGRect.zero
    fileprivate var end = 0.0
    fileprivate var go: (Double) -> Void = { _ in }

    func move(by step: Double) {
        let new = min(max(0, y + step), max(0, end))
        if abs(new - y) > 0.1 { go(new) }
    }
}

extension EnvironmentValues {
    @Entry var pageScroller: PageScroller?
}

private struct ScrollsForRows: ViewModifier {
    @State private var position = ScrollPosition(edge: .top)
    @State private var scroller = PageScroller()

    private struct Place: Equatable {
        let y: Double
        let end: Double
    }

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onScrollGeometryChange(for: Place.self) {
                Place(y: $0.contentOffset.y + $0.contentInsets.top, end: $0.contentSize.height + $0.contentInsets.top + $0.contentInsets.bottom - $0.containerSize.height)
            } action: { _, now in (scroller.y, scroller.end) = (now.y, now.end) }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { scroller.frame = $0 }
            .environment(\.pageScroller, scroller)
            .onAppear { scroller.go = { position.scrollTo(y: $0) } }
    }
}

extension View {
    /// For a scroll view with a routine on it: a task slid to its end scrolls it on.
    func scrollsForRows() -> some View { modifier(ScrollsForRows()) }
}

// MARK: Cooldowns

/// The cooldown after a task. The usual lengths are one tap away, the others are behind the last button.
struct CooldownChips: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var seconds: Int
    var note: LocalizedStringKey?
    /// The wheels are open, for a time of one's own.
    @State private var isExact = false

    private static let usual = [0, 10, 30, 60, 120, 300, 600]
    private var isUsual: Bool { Self.usual.contains(seconds) }

    var body: some View {
        let columns = typeSize.isAccessibilitySize ? 2 : 4
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "cup.and.saucer.fill").font(.subheadline).foregroundStyle(Tint.orange.ink).accessibilityHidden(true)
                Text("Cooldown after it").foregroundStyle(Palette.ink)
            }
            .padding(.horizontal, 4)
            VStack(spacing: 6) {
                ForEach(Array(stride(from: 0, through: Self.usual.count, by: columns)), id: \.self) { start in
                    HStack(spacing: 6) {
                        ForEach(start..<min(start + columns, Self.usual.count + 1), id: \.self) { place in
                            if place < Self.usual.count { chip(Self.usual[place]) } else { others }
                        }
                    }
                }
            }
            if isExact { TimeWheels(length: Binding(get: { seconds }, set: { seconds = $0 }), longest: 3600).transition(.settle(reduceMotion)) }
            if let note { Text(note).font(.footnote).foregroundStyle(Palette.soft).padding(.horizontal, 4) }
        }
        .padding(14)
        .tile()
        .sensoryFeedback(.selection, trigger: seconds)
        .animation(.move(0.25), value: seconds)
    }

    private func chip(_ length: Int) -> some View {
        let on = length == seconds, text = length == 0 ? "Off" : RunSettings.text(length)
        return Button { (seconds, isExact) = (length, false) } label: { face(text, on: on) }
            .buttonStyle(.press(0.94))
            .accessibilityLabel(length == 0 ? "No cooldown" : "\(text) cooldown")
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier("cooldown \(text)")
    }

    private var others: some View {
        Menu {
            Button("Custom time", systemImage: "clock") { withAnimation(.move(0.35)) { isExact = true } }
            Picker("Cooldown after it", selection: $seconds) {
                ForEach(RunSettings.choices(with: seconds).filter { !Self.usual.contains($0) }, id: \.self) { Text(RunSettings.text($0)).tag($0) }
            }
            .pickerStyle(.inline)
        } label: { face(isUsual ? "More" : RunSettings.text(seconds), on: !isUsual) }
            .buttonStyle(.plain)
            .accessibilityLabel(isUsual ? "Other lengths" : "\(RunSettings.text(seconds)) cooldown")
            .accessibilityAddTraits(isUsual ? [] : .isSelected)
            .accessibilityIdentifier("cooldown more")
    }

    private func face(_ text: String, on: Bool) -> some View { LengthFace(text: text, on: on) }
}

/// One of the lengths someone can choose from.
struct LengthFace: View {
    @Environment(\.corners) private var corners
    let text: String
    let on: Bool
    var symbol: String?

    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
            Text(text)
        }
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .foregroundStyle(on ? Palette.onInk : Palette.ink)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(on ? Palette.ink : Palette.quiet, in: CornerShape(corners.button(height: 44)))
        .contentShape(.rect)
    }
}

/// Every cooldown at once: in one routine, or in all of them.
struct CooldownPicker: View {
    @Environment(AppModel.self) private var model
    /// Nil is every routine.
    var routine: UUID?
    private static let mixed = -1

    private var common: Int? { if let routine { model.data.commonCooldown(in: routine) } else { model.data.commonCooldown } }

    var body: some View {
        let common = common
        Picker("All cooldowns", selection: Binding(get: { common ?? Self.mixed }, set: { set($0) })) {
            if common == nil { Text("Mixed").tag(Self.mixed) }
            Text("Off").tag(0)
            ForEach(RunSettings.choices(with: common ?? 0), id: \.self) { Text(RunSettings.text($0)).tag($0) }
        }
        .accessibilityIdentifier("cooldown")
        // Its width must not grow slowly: until it has grown, iOS writes "…" instead of the new value.
        .transaction { $0.animation = nil }
    }

    private func set(_ seconds: Int) {
        guard seconds != Self.mixed else { return }
        withAnimation(.move()) { model.change { data in if let routine { data.setCooldowns(seconds, in: routine) } else { data.setCooldown(seconds) } } }
    }
}
