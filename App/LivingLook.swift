import SwiftUI
import DawnlineCore

// The theme with living wallpapers: one of them lies behind all tabs, and everything on top is a window of blurred glass.

extension Colours {
    /// Always dark, with solid colours. The strong one comes with the wallpaper.
    static func living(_ accent: UInt32) -> Colours {
        func solid(_ colour: UInt32) -> Color { Palette.dynamic(colour, colour) }
        let strong = solid(accent), dark = solid(0x140C20)
        return Colours(
            ink: solid(0xF6F1FF), onInk: dark, soft: solid(0xC6BBDC), quietInk: solid(0xB0A5C8),
            ground: solid(0x0F0A18), page: solid(0x0F0A18), tile: solid(0x1C142B), quiet: solid(0x31274A), card: solid(0x1C142B), sheet: solid(0x261C39),
            tone: solid(0x31274A), toneInk: solid(0xF6F1FF), add: strong, addInk: dark, line: strong, tick: strong, onTick: dark, danger: solid(0xFF9DB0),
            water: solid(0x7FD9EE), waterEmpty: solid(0x463A62), skyTop: solid(0x0F0A18), dawnTop: solid(0x0F0A18),
            hairline: 0.12)
    }
}

/// The glass of a window: what lies behind it is blurred, a little darker, and has a fine bright rim.
struct WindowGlass: View {
    let shape: CornerShape
    /// For something that lies on a window itself.
    var isInside = false
    /// Rows that lie close together have no rim, or there would be two lines between them.
    var hasRim = true

    var body: some View {
        if isInside { shape.fill(Color.white.opacity(0.09)) } else {
            shape.fill(.ultraThinMaterial)
                .overlay { shape.fill(Color(hex: 0x140D21).opacity(0.42)) }
                .overlay { shape.strokeBorder(Color.white.opacity(hasRim ? 0.13 : 0), lineWidth: 1) }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

extension View {
    /// The ground of a card: a colour, or a window where a wallpaper lies behind it.
    @ViewBuilder func lies(on ground: CardGround, fill: Color, in shape: CornerShape, isInside: Bool = false) -> some View {
        if ground == .wallpaper { background { WindowGlass(shape: shape, isInside: isInside || fill == Palette.quiet) } } else { background(Palette.card(fill, on: ground), in: shape) }
    }
}

extension View {
    /// Words that lie on the wallpaper itself get a soft shadow, so that they can be read on every one of them.
    func readsOnWallpaper() -> some View {
        let isLiving = Appearance.shared.isLiving, dark = Color(hex: 0x080410)
        return shadow(color: dark.opacity(isLiving ? 0.8 : 0), radius: 2).shadow(color: dark.opacity(isLiving ? 0.7 : 0), radius: 9)
    }

    /// The top of a card that opens. What comes out from behind it must not be seen through it, but on a window it already has the glass.
    @ViewBuilder func coversRows(on ground: CardGround) -> some View { if ground == .wallpaper { self } else { background(Palette.card(Palette.tile, on: ground)) } }
}

// MARK: The wallpaper behind all tabs

/// Shows the wallpaper of the tab that is open. When another one comes, by the clock or with a tap on a tab, it spreads from the tab bar over the old one.
struct WallpaperBackdrop: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Wallpaper?
    @State private var lift = 0.0
    @State private var coming: Coming?

    private struct Coming: Equatable {
        let wallpaper: Wallpaper
        let start: Date
        /// The tab it comes from, or nil for the plus.
        let tab: Int?
        let lift: Double
    }

    private var isCalm: Bool { reduceMotion || TestSupport.isCalm }
    private func now(at date: Date) -> Wallpaper { Wallpaper.at(TestSupport.wallpaperTime(date), tab: model.page.rawValue) }

    /// How far down it stands on this page, so that the moon or the planet is where there is room for it. The street reaches everywhere.
    private func place(of wallpaper: Wallpaper) -> Double {
        switch model.page {
        case .routine where wallpaper == .street: 0
        case .routine where model.isRunning: wallpaper == .planet ? 116 : 92
        // Between the words and Start. After a routine the words need more room.
        case .routine: model.routineResult != nil ? 14 : wallpaper == .lake ? -100 : wallpaper == .planet ? -72 : -40
        case .todo: -196
        case .quick: -150
        case .journey: -96
        }
    }

    var body: some View {
        let isStill = isCalm || ProcessInfo.processInfo.isLowPowerModeEnabled && coming == nil
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: coming == nil ? 1.0 / 30 : nil, paused: isStill)) { time in
                let seconds = isStill ? 2 : time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 72_000)
                ZStack {
                    WallpaperScene(wallpaper: shown ?? now(at: .now), seconds: seconds, dawn: dawn(at: time.date), lift: lift)
                    if let coming { drop(coming, at: time.date, seconds: seconds, size: geo.size) }
                }
            }
            // Words at the top stay easy to read, whatever is behind them.
            .overlay(alignment: .top) { LinearGradient(colors: [.black.opacity(0.42), .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 300) }
            // Behind cards and titles it steps back a little. A running task has it for itself.
            .overlay { Color(hex: 0x0A0612).opacity(model.page == .routine && model.isRunning ? 0 : 0.26).animation(.smooth(duration: 0.8), value: model.isRunning) }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { show(now(at: .now), animated: false) }
        .onChange(of: [model.isRunning, model.routineResult != nil]) { withAnimation(isCalm ? nil : .smooth(duration: 1)) { lift = place(of: coming?.wallpaper ?? shown ?? now(at: .now)) } }
        .onChange(of: model.page) { turn(to: now(at: .now), from: model.page.rawValue) }
        .task {
            while !Task.isCancelled {
                let next = Wallpaper.change(after: .now)
                try? await Task.sleep(for: .seconds(max(0.2, next.timeIntervalSinceNow + 0.05)))
                if !Task.isCancelled { turn(to: now(at: .now), from: nil) }
            }
        }
        .task(id: coming) {
            guard let coming else { return }
            try? await Task.sleep(for: .seconds(Wallpaper.spread))
            if !Task.isCancelled { (shown, lift, self.coming) = (coming.wallpaper, coming.lift, nil) }
        }
    }

    /// The day at the end of the street begins with the time of a running routine.
    private func dawn(at date: Date) -> Double {
        guard let run = model.run, !run.isOver else { return 0.25 }
        return run.light(at: date, on: run.dawnLine(least: 0))
    }

    private func turn(to new: Wallpaper, from tab: Int?) {
        guard new != (coming?.wallpaper ?? shown) else { return }
        guard !isCalm else { return withAnimation(.smooth(duration: 0.4)) { show(new, animated: true) } }
        // One that is still on its way is taken as there.
        if let coming { (shown, lift) = (coming.wallpaper, coming.lift) }
        coming = Coming(wallpaper: new, start: .now, tab: tab, lift: place(of: new))
        withAnimation(.smooth(duration: 1.1)) { Appearance.shared.colour(new.accent) }
    }

    private func show(_ new: Wallpaper, animated: Bool) {
        (shown, coming, lift) = (new, nil, place(of: new))
        Appearance.shared.colour(new.accent)
    }

    private func drop(_ coming: Coming, at date: Date, seconds: Double, size: CGSize) -> some View {
        let time = min(1, max(0, date.timeIntervalSince(coming.start) / Wallpaper.spread)), part = time * time * (3 - 2 * time), width = Double(size.width), height = Double(size.height)
        let from = Spot(coming.tab.map { width * (Appearance.shared.dock.isGlass ? 0.13 + 0.19 * Double($0) : 0.2 + 0.15 * Double($0)) } ?? width * 0.87, height - 75), edge = DropEdge(drop: WallpaperDrop(from: from, width: width, height: height), part: part, seconds: seconds)
        let light = Color(hex: coming.wallpaper.accent)
        return ZStack {
            WallpaperScene(wallpaper: coming.wallpaper, seconds: seconds, dawn: dawn(at: date), lift: coming.lift).scaleEffect(1.1 - 0.1 * part).clipShape(edge)
            edge.stroke(light, lineWidth: 2).shadow(color: light, radius: 9).opacity(min(1, time * 8) * min(1, (1 - time) * 2.6))
        }
    }
}

private struct DropEdge: Shape {
    let drop: WallpaperDrop
    let part: Double
    let seconds: Double

    func path(in rect: CGRect) -> Path {
        Path { path in
            for step in 0..<140 {
                let angle = Double(step) / 140 * 2 * .pi, far = drop.edge(at: angle, part: part, seconds: seconds), point = CGPoint(x: drop.from.x + far * cos(angle), y: drop.from.y + far * sin(angle))
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
        }
    }
}

// MARK: A running routine

/// A running task as one large window without glass. Its frame is the time: the part that is over is bright, and in the expressive style it runs as a wave.
struct LivingRunPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Nil before it starts and once it is over.
    let run: RoutineRun?

    var body: some View { ZStack { if let run { page(run).transition(reduceMotion ? .opacity : .scale(scale: 0.94).combined(with: .opacity)) } } }

    private func page(_ run: RoutineRun) -> some View {
        ZStack {
            // Nothing on the page below can be tapped through it.
            Color.black.opacity(0.001).ignoresSafeArea()
            VStack(spacing: 10) {
                RunTopBar(run: run).overlay { LivingPlaces(run: run) }
                RunTitle(run: run, place: .ahead)
                    .shadow(color: Color(hex: 0x080410).opacity(0.75), radius: 9)
                    .padding(.horizontal, 18)
                    .padding(.top, 34)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .overlay(alignment: .bottom) { if case .water(let bottleML, let goal) = run.current.kind { WaterDrops(bottleML: bottleML, goal: goal).padding(14).background { WindowGlass(shape: CornerShape(CornerStyle.round.card())) }.padding(.bottom, 18) } }
                    .background { TimeFrame(run: run) }
                    .arrives(0)
                let ahead = Array(run.tasks.dropFirst(run.index + 1).prefix(3))
                if !ahead.isEmpty { LivingNext(tasks: ahead).arrives(1) }
                RunButtons(run: run).arrives(2)
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 10)
        }
    }
}

/// The tasks of a routine in one line, like the workspaces of a desktop. The current one is wider and says where it is.
private struct LivingPlaces: View {
    @Environment(AppModel.self) private var model
    let run: RoutineRun

    var body: some View {
        if model.heard == nil {
            HStack(spacing: 5) {
                ForEach(places, id: \.self) { index in
                    let task = run.tasks[index], isNow = index == run.index, isDone = run.finished.contains(task.id)
                    HStack(spacing: 6) {
                        Image(systemName: isDone ? "checkmark" : task.symbol).font(.system(size: 12, weight: .bold)).contentTransition(.symbolEffect(.replace))
                        if isNow { Text("\(index + 1) of \(run.tasks.count)").font(.footnote.weight(.bold)).monospacedDigit().fixedSize() }
                    }
                    .foregroundStyle(isNow || isDone ? Palette.onTick : Palette.soft)
                    .frame(minWidth: 30, minHeight: 26)
                    .padding(.horizontal, isNow ? 9 : 0)
                    .background { Capsule().fill(isNow ? Palette.tick : isDone ? Color(hex: 0x8FE3A8) : .clear) }
                }
            }
            .padding(6)
            .background { WindowGlass(shape: CornerShape(Corners(all: 19, bend: .round))) }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Task \(run.index + 1) of \(run.tasks.count), \(run.finished.count) done")
        }
    }

    /// Five fit between the two buttons.
    private var places: Range<Int> {
        let count = min(5, run.tasks.count), first = min(max(0, run.index - 1), run.tasks.count - count)
        return first..<(first + count)
    }
}

/// What comes next, with how long it takes.
private struct LivingNext: View {
    @Environment(\.corners) private var corners
    let tasks: [RoutineTask]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(tasks) { task in
                HStack(spacing: 9) {
                    Badge(symbol: task.symbol, size: 36, fill: task.tint.fill, ink: task.tint.ink)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(task.name).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
                        Text(task.lengthText).font(.footnote).foregroundStyle(Palette.soft)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .background { WindowGlass(shape: CornerShape(corners.card())) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Next: \(tasks.map(\.name).joined(separator: ", "))")
    }
}

/// The frame around a running task. It fills once around with the time, from the middle of its top.
private struct TimeFrame: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.corners) private var corners
    let run: RoutineRun

    var body: some View {
        let isStill = reduceMotion || TestSupport.isCalm || run.isPaused, waves = Appearance.shared.motion.isExpressive
        TimelineView(.animation(minimumInterval: waves ? 1.0 / 30 : 0.2, paused: run.isPaused)) { time in
            let part = run.progress(at: time.date)
            FrameLine(part: part, phase: isStill ? 0 : (time.date.timeIntervalSinceReferenceDate * 0.9).truncatingRemainder(dividingBy: 1), swing: waves ? 2.2 : 0, radius: CGFloat(corners.card().radiusBehind), isRest: false)
                .stroke(Palette.tick, style: StrokeStyle(lineWidth: 3.6, lineCap: .round, lineJoin: .round))
                .shadow(color: Palette.tick.opacity(0.8), radius: 9)
                .background { FrameLine(part: part, phase: 0, swing: 0, radius: CGFloat(corners.card().radiusBehind), isRest: true).stroke(Color.white.opacity(0.18), style: StrokeStyle(lineWidth: 3, lineCap: .round)) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One part of a frame: what is over, or the rest after a small gap.
private struct FrameLine: Shape {
    let part: Double
    let phase: Double
    let swing: Double
    let radius: CGFloat
    let isRest: Bool

    func path(in rect: CGRect) -> Path {
        let box = FrameWay(width: Double(rect.width) - 7, height: Double(rect.height) - 7, radius: Double(radius)), length = box.length, end = length * part, gap = 9.0
        let from = isRest ? end + gap : 0, to = isRest ? length - gap : end, wave = Wave(length: length / max(1, (length / 38).rounded()), height: swing)
        guard to - from > 1 else { return Path() }
        return Path { path in
            for (index, place) in stride(from: from, through: to, by: swing > 0 ? 2 : 3).enumerated() {
                let spot = box.spot(at: place, out: swing > 0 ? wave.swing(at: place - from, end: to - from, phase: phase) : 0), point = CGPoint(x: spot.x + 3.5, y: spot.y + 3.5)
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
    }
}
