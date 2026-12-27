import SwiftUI
import DawnlineCore

// The docks without glass: a bar that blurs what is behind it, and a mark or icons that move the way windows do on a Hyprland desktop.

// MARK: The ground

extension EnvironmentValues {
    /// How much a dock without glass blurs and covers.
    @Entry var dockGround = DockGround.usual
}

extension Palette {
    /// What covers a dock, more or less.
    static var dock: Color { Appearance.shared.isLiving ? Color(hex: 0x120C1E) : Appearance.shared.isInk ? page : tile }
}

/// iOS only offers its blur in a few steps. An animation towards it that stands still on the way gives every strength in between.
private struct BackdropBlur: UIViewRepresentable {
    let strength: Double
    /// iOS finishes every animation while the app is away, and with it the blur would be at its strongest.
    let isActive: Bool
    let outline: (CGRect) -> Path

    func makeUIView(context: Context) -> BlurView { BlurView() }
    func updateUIView(_ view: BlurView, context: Context) { view.show(strength, isActive: isActive, outline: outline) }
    /// An animation that stands still must be ended before it goes, or iOS stops the app.
    static func dismantleUIView(_ view: BlurView, coordinator: ()) { view.end() }
}

private final class BlurView: UIVisualEffectView {
    private var animator: UIViewPropertyAnimator?
    private var strength = -1.0
    private var isActive = true
    private var outline: (CGRect) -> Path = { Path($0) }
    private let cut = CAShapeLayer()

    init() {
        super.init(effect: nil)
        isUserInteractionEnabled = false
        // Cut by its own mask. A shape around it would take the blur away.
        let shape = UIView()
        shape.layer.addSublayer(cut)
        mask = shape
    }

    required init?(coder: NSCoder) { nil }

    func show(_ new: Double, isActive now: Bool, outline: @escaping (CGRect) -> Path) {
        self.outline = outline
        setNeedsLayout()
        let isBack = now && !isActive
        isActive = now
        guard new != strength || isBack else { return }
        strength = new
        // While a slider is moved it only goes on from where it is.
        if !isBack, new > 0, let animator { return animator.fractionComplete = CGFloat(new) }
        end()
        effect = nil
        guard new > 0 else { return }
        // Apple's screen tests wait a minute for this animation before every tap, and it never ends.
        guard !TestSupport.hasStillBlur else { return effect = UIBlurEffect(style: .systemUltraThinMaterial) }
        let turned = UIViewPropertyAnimator(duration: 1, curve: .linear) { [weak self] in self?.effect = UIBlurEffect(style: .systemUltraThinMaterial) }
        turned.pausesOnCompletion = true
        turned.fractionComplete = CGFloat(new)
        animator = turned
    }

    func end() {
        animator?.stopAnimation(true)
        animator = nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mask?.frame = bounds
        cut.path = outline(bounds).cgPath
        CATransaction.commit()
    }
}

/// The ground of a dock without glass, and of the round buttons that go with it.
struct DockBacking<S: Shape>: View {
    @Environment(\.dockGround) private var ground
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceTransparency) private var isSolid
    let shape: S
    /// Off for a picture with nothing behind it.
    var blurs = true

    var body: some View {
        let isInk = Appearance.shared.isInk
        ZStack {
            if !isInk, !isSolid, blurs { BackdropBlur(strength: ground.strength, isActive: phase == .active) { shape.path(in: $0) } }
            shape.fill(Palette.dock).opacity(isInk || isSolid ? 1 : ground.tint)
            shape.stroke(isInk ? Palette.ink.opacity(0.3) : Palette.ink.opacity(0.13), lineWidth: 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: What can be seen

/// The symbol of a tab.
struct TabSymbol: View {
    let tab: Int
    var size: CGFloat = 21

    var body: some View {
        switch tab {
        case 0: Image(systemName: InkSymbol.now("sun.horizon.fill")).font(.system(size: size, weight: weight))
        case 1: Image(systemName: "checklist").font(.system(size: size, weight: weight))
        case 2: Image(systemName: QuickTask.symbol).font(.system(size: size, weight: weight))
        default: CometGlyph().stroke(style: StrokeStyle(lineWidth: size * (isInk ? 0.08 : 0.11), lineCap: .round)).frame(width: size * 1.16, height: size)
        }
    }

    private var isInk: Bool { Appearance.shared.isInk }
    private var weight: Font.Weight { isInk ? .light : .medium }
}

/// A dock without glass, as it looks at every moment. The bar of the app and the pictures in Settings are both made of it.
struct DockFace: View, Animatable {
    @Environment(\.corners) private var corners
    let style: DockStyle
    let motion: DockMotion
    let tab: Int
    let room: Double
    let titles: [String]
    /// How wide the titles are.
    let names: [Double]
    /// Tabs in which something is running.
    var busy: Set<Int> = []
    /// 1 for the plus, 2 with the bin.
    var extras = 1.0
    /// How far the icons have grown under a finger, 0 to 1, and where it is.
    var press = 0.0
    var finger: Double?
    var isCalm = false
    /// In a picture nobody taps on the plus.
    var showsPlus = false
    var blurs = true

    /// The tab the mark knows of. For a moment after a tap it is still the old one.
    @State private var last: Int?
    @State private var from: Double?
    @State private var since = Date.distantPast
    @State private var isMoving = false

    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(extras, press) }
        set { (extras, press) = (newValue.first, newValue.second) }
    }

    /// Where everything lies once the mark has arrived.
    static func rest(_ style: DockStyle, tab: Int, room: Double, names: [Double], extras: Double) -> DockLayout {
        DockLayout(style: style, room: room, names: names, open: names.indices.map { $0 == tab ? 1 : 0 }, extras: extras)
    }

    var body: some View {
        TimelineView(.animation(paused: !isMoving)) { time in
            // The first picture after a tap comes before `onChange`. Without this it would show the mark in its new place already, and then again in the old one.
            let isNew = !isCalm && last != nil && last != tab, gone = isNew ? 0 : isMoving ? time.date.timeIntervalSince(since) : 60
            let start = isNew ? Double(last ?? tab) : from ?? Double(tab), old = Int(start.rounded())
            let open = names.indices.map { $0 == tab ? (old == tab ? 1 : motion.opening(after: gone)) : $0 == old ? motion.closing(after: gone) : 0 }
            picture(DockLayout(style: style, room: room, names: names, open: open, extras: extras), motion.mark(from: start, to: Double(tab), after: gone), gone)
        }
        .overlay { if motion == .comet, !isCalm { NeonTabFlight(tabs: centres, tab: tab) } }
        .onAppear { last = tab }
        .onChange(of: tab) { before, _ in
            last = tab
            guard !isCalm else { return from = nil }
            // Tapped again on its way, it goes on from where it is.
            let place = isMoving && motion != .pop && motion != .comet ? motion.mark(from: from ?? Double(before), to: Double(before), after: Date.now.timeIntervalSince(since)).front : Double(before)
            (from, since, isMoving) = (place, .now, true)
        }
        .task(id: since) {
            guard isMoving else { return }
            try? await Task.sleep(for: .seconds(motion.length + 0.05))
            if !Task.isCancelled { (isMoving, from) = (false, nil) }
        }
        .accessibilityHidden(true)
    }

    private var centres: [Double] {
        let layout = Self.rest(style, tab: tab, room: room, names: names, extras: extras)
        return names.indices.map { layout.middle(of: $0) }
    }

    /// Everything here is worked out picture by picture. So nothing in it may join the animation of the page, or it would be moved twice.
    /// Only the colours glide, when a wallpaper brings a new one.
    private func picture(_ layout: DockLayout, _ mark: DockMark, _ gone: Double) -> some View {
        let height = CGFloat(DockLayout.height), bar = corners.button(height: DockLayout.height)
        return ZStack(alignment: .topLeading) {
            DockBacking(shape: CornerShape(bar), blurs: blurs).transaction { $0.animation = nil }
            if style == .icons { icons(layout, mark, gone).transaction { $0.animation = nil } } else { row(layout, mark, inside: bar.inside(6)) }
            Palette.ink.opacity(0.18).frame(width: 1, height: 28).offset(x: layout.line, y: (height - 28) / 2).transaction { $0.animation = nil }
            if showsPlus { Image(systemName: "plus").font(.system(size: 23, weight: .semibold)).foregroundStyle(Palette.tick).frame(width: 44, height: height).offset(x: layout.plus - 22) }
        }
        .frame(width: layout.width, height: height, alignment: .topLeading)
    }

    // MARK: Symbols with a mark behind the open one

    @ViewBuilder private func row(_ layout: DockLayout, _ mark: DockMark, inside: Corners) -> some View {
        let low = layout.span(at: min(mark.back, mark.front)).lowerBound, high = layout.span(at: max(mark.back, mark.front)).upperBound
        ForEach(busy.sorted(), id: \.self) { place in
            // As on a desktop, where a room in use lies on a quiet ground.
            CornerShape(inside.inside(3)).fill(Palette.quietInk.opacity(0.2)).frame(width: layout.widths[place] - 4, height: 48).offset(x: layout.lefts[place] + 2, y: 9).transaction { $0.animation = nil }
        }
        // The colour fills the whole dock, and what can be seen of it is cut out.
        Rectangle().fill(Palette.tick).frame(width: layout.width, height: 66).mask(alignment: .topLeading) {
            CornerShape(inside)
                .frame(width: max(0, high - low), height: 54)
                .scaleEffect(mark.size)
                .opacity(mark.opacity)
                .offset(x: low, y: 6)
                .transaction { $0.animation = nil }
        }
        symbols(layout, mark).transaction { $0.animation = nil }
    }

    private func symbols(_ layout: DockLayout, _ mark: DockMark) -> some View {
        ForEach(names.indices, id: \.self) { place in
            let covered = mark.covers(place), name = style == .names ? layout.widths[place] - (layout.widths.min() ?? 0) : 0, slim = layout.widths[place] - name
            symbol(place, covered: covered).frame(width: slim, height: 66).offset(x: layout.lefts[place])
            if style == .names {
                Text(titles[place]).font(.system(size: 16, weight: .semibold)).monospacedDigit().foregroundStyle(Palette.onTick).fixedSize()
                    .opacity(max(0, min(1, name / (names[place] + 12) * 1.8 - 0.8)) * covered)
                    .frame(height: 66)
                    .offset(x: layout.lefts[place] + slim / 2 + 18)
            }
        }
    }

    private func symbol(_ place: Int, covered: Double) -> some View {
        ZStack {
            TabSymbol(tab: place).foregroundStyle(Palette.ink).opacity(1 - covered)
            TabSymbol(tab: place).foregroundStyle(Palette.onTick).opacity(covered)
        }
    }

    // MARK: Coloured icons

    private func icons(_ layout: DockLayout, _ mark: DockMark, _ gone: Double) -> some View { ZStack(alignment: .topLeading) { iconsAndLine(layout, mark, gone) } }

    @ViewBuilder private func iconsAndLine(_ layout: DockLayout, _ mark: DockMark, _ gone: Double) -> some View {
        let tints: [Tint] = [.orange, .blue, .pink, .violet], isInk = Appearance.shared.isInk
        let low = layout.middle(at: min(mark.back, mark.front)) - 7, high = layout.middle(at: max(mark.back, mark.front)) + 7
        ForEach(names.indices, id: \.self) { place in
            let open = mark.covers(place), side = layout.widths[place], far = finger.map { ($0 - layout.middle(of: place)) / (side + 9) }, size = DockIcon.size(open: open, far: far, press: press) * (place == tab ? motion.swell(after: gone) : 1), hop = place == tab ? motion.hop(after: gone) : 0
            CornerShape(corners.square(side))
                .fill(isInk ? Palette.quiet : tints[place].solid)
                .overlay { if isInk { CornerShape(corners.square(side)).fill(Palette.tick).opacity(open) } }
                .overlay {
                    TabSymbol(tab: place, size: side * 0.46).foregroundStyle(isInk ? Palette.tick : Color(hex: 0x1A1024))
                        .overlay { if isInk { TabSymbol(tab: place, size: side * 0.46).foregroundStyle(Palette.onTick).opacity(open) } }
                }
                .opacity(0.82 + 0.18 * max(open, press))
                .frame(width: side, height: side)
                .scaleEffect(size, anchor: .bottom)
                .offset(x: layout.lefts[place], y: 66 - 11 - side - hop)
            Circle().fill(Palette.ink).frame(width: 5, height: 5).opacity(busy.contains(place) ? 0.55 * (1 - open) : 0).offset(x: layout.middle(of: place) - 2.5, y: 58)
        }
        Capsule().fill(Palette.ink).frame(width: max(0, high - low), height: 4).scaleEffect(mark.size).opacity(mark.opacity).offset(x: low, y: 58.5)
    }
}

/// Finds out how wide some words are, without showing them.
struct NameRuler: View {
    let titles: [String]
    @Binding var widths: [Double]

    var body: some View {
        ZStack {
            ForEach(titles.indices, id: \.self) { place in
                Text(titles[place]).font(.system(size: 16, weight: .semibold)).monospacedDigit().fixedSize()
                    .onGeometryChange(for: Double.self) { Double($0.size.width) } action: { new in if widths.indices.contains(place), abs(widths[place] - new) > 0.5 { widths[place] = new } }
            }
        }
        .hidden()
        .accessibilityHidden(true)
    }

    static let titles = ["Routine", "To-do", "Quick", "Journey"]
    static let usual = [58.0, 43, 44, 61]
}

// MARK: The bar of the app

extension AppModel {
    /// There is something in the bin, or on its way there.
    var showsBin: Bool { page == .todo && (data.bin.count > 0 || !trash.flights.isEmpty) }

    /// What the plus adds on this page.
    var adds: (sheet: Sheet, label: LocalizedStringKey) {
        switch page {
        case .todo: (.newTodo(folder: nil), "Add a to-do")
        case .quick: (.newQuick(name: nil), "Add a quick task")
        case .routine, .journey: (.newTask, "Add a task")
        }
    }
}

/// The tabs, the bin and the plus in one dock. A finger can also slide along it, and lets go on the tab it wants.
struct DockBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var room = 362.0
    @State private var names = NameRuler.usual
    @State private var press = 0.0
    @State private var finger: Double?
    @GestureState private var isTouched = false
    /// When a finger last slid along the dock. A button lets go a little beside itself too, and must not count then.
    @State private var slid = Date.distantPast

    var body: some View {
        let next = model.quick.first { !model.quickDone.contains($0.id) }
        // While something runs, Quick says how long the next one still has.
        TimelineView(.animation(minimumInterval: 1, paused: next == nil)) { time in
            let titles = [NameRuler.titles[0], NameRuler.titles[1], next.map { QuickTask.clock($0.remaining(at: time.date)) } ?? NameRuler.titles[2], NameRuler.titles[3]]
            dock(titles, busy: Set([model.isRunning ? 0 : nil, next == nil ? nil : 2].compactMap(\.self))).background { NameRuler(titles: titles, widths: $names) }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: Double.self) { Double($0.size.width) } action: { room = $0 }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func dock(_ titles: [String], busy: Set<Int>) -> some View {
        let style = model.data.dock, tab = model.page.rawValue, extras = model.showsBin ? 2.0 : 1, layout = DockFace.rest(style, tab: tab, room: room, names: names, extras: extras)
        return DockFace(style: style, motion: model.data.dockMotion, tab: tab, room: room, titles: titles, names: names, busy: busy, extras: extras, press: press, finger: finger, isCalm: reduceMotion || TestSupport.isCalm)
            .overlay(alignment: .topLeading) { buttons(layout, titles) }
            .overlay(alignment: .topTrailing) { ends(layout) }
            .animation(.move(0.4), value: extras)
            .simultaneousGesture(slide(layout, isIcons: style == .icons))
            // iOS can take the finger away without saying that the gesture ended.
            .onChange(of: isTouched) { if !isTouched { letGo() } }
    }

    private func buttons(_ layout: DockLayout, _ titles: [String]) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(AppModel.Page.allCases, id: \.self) { page in
                let place = page.rawValue, on = model.page == page
                Button { if abs(slid.timeIntervalSinceNow) > 0.3 { go(to: page) } } label: { Color.clear.frame(width: layout.widths[place] + 3, height: 66).contentShape(.rect) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(NameRuler.titles[place])
                    .accessibilityValue(titles[place] == NameRuler.titles[place] ? "" : titles[place])
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .sensoryFeedback(.selection, trigger: on)
                    .offset(x: layout.lefts[place] - 1.5)
            }
        }
    }

    /// The bin and the plus hang on the right edge. So they go with it while a tab with a longer name opens.
    private func ends(_ layout: DockLayout) -> some View {
        let adds = model.adds
        return ZStack(alignment: .topTrailing) {
            BinButton().scaleEffect(0.84).frame(width: 42, height: 66).offset(x: layout.bin + 21 - layout.width)
            Button { model.sheet = adds.sheet } label: {
                Image(systemName: "plus").font(.system(size: 23, weight: .semibold)).foregroundStyle(Palette.tick).leaps().frame(width: 44, height: 66).contentShape(.rect)
            }
            .buttonStyle(.press(0.84))
            .opensPage(adds.sheet.id, radius: 20)
            .accessibilityLabel(adds.label)
            .accessibilityIdentifier("addButton")
            .offset(x: layout.plus + 22 - layout.width)
        }
    }

    private func go(to page: AppModel.Page) {
        guard page != model.page else { return }
        // Without a bounce: the page behind it slides along, and must not show an edge.
        withAnimation(.smooth(duration: 0.4)) { model.page = page }
    }

    private func slide(_ layout: DockLayout, isIcons: Bool) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isTouched) { _, state, _ in state = true }
            .onChanged { value in
                guard Double(value.startLocation.x) < layout.line else { return }
                finger = Double(value.location.x)
                if abs(value.translation.width) > 14 { slid = .now }
                if press == 0, isIcons { withAnimation(reduceMotion ? nil : .move(0.2)) { press = 1 } }
            }
            .onEnded { value in
                // A tap is for the button below it.
                if abs(value.translation.width) > 14, Double(value.startLocation.x) < layout.line, let page = AppModel.Page(rawValue: layout.tab(at: Double(value.location.x))) {
                    slid = .now
                    go(to: page)
                }
                letGo()
            }
    }

    private func letGo() { if press != 0 { withAnimation(.move(0.4, bounce: 0.25)) { press = 0 } } }
}
