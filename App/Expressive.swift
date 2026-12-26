import SwiftUI
import DawnlineCore

// The parts that move in the way someone chose. In the original style each of them looks and behaves as if it wasn't there.

extension Animation {
    /// The spring for something that takes this long in the original style. Everything in the app moves with one of these.
    static func move(_ duration: Double = 0.5, bounce: Double = 0) -> Animation { move(duration, bounce: bounce, in: Appearance.shared.motion) }

    static func move(_ duration: Double, bounce: Double, in style: MotionStyle) -> Animation {
        let spring = style.spring(duration, bounce: bounce)
        return .spring(duration: spring.duration, bounce: spring.bounce)
    }
}

extension EnvironmentValues {
    /// The button this belongs to is pressed. Only in the expressive style, where shapes follow the finger.
    @Entry var isPressed = false
    @Entry var buttonRow: ButtonRowState?
    @Entry var pusher: Pusher?
}

// MARK: Pressing

/// Keeps a button down for a moment, so that a quick tap can be seen too.
struct Held<Content: View>: View {
    let isPressed: Bool
    @ViewBuilder let content: (Bool) -> Content
    @State private var stays = false
    @State private var since = Date.distantPast

    var body: some View {
        content(isPressed || stays)
            .onChange(of: isPressed) { _, now in
                let least = Appearance.shared.motion.leastPress
                guard least > 0 else { return }
                if now { (stays, since) = (true, .now) } else {
                    let rest = max(0, least - Date.now.timeIntervalSince(since))
                    Task {
                        try? await Task.sleep(for: .seconds(rest))
                        stays = false
                    }
                }
            }
    }
}

extension View {
    /// For what has the plain look of iOS in the other styles.
    @ViewBuilder func tapStyle(_ scale: Double = 0.9) -> some View { if Appearance.shared.motion.isExpressive { buttonStyle(.press(scale)) } else { buttonStyle(.plain) } }

    /// A symbol that jumps up a little when its button is pressed.
    func leaps() -> some View { modifier(Leap()) }

    /// Part number `place` of a page. In the expressive style the parts come one after the other, each a little too far and back.
    func arrives(_ place: Int) -> some View { modifier(Arrival(place: place)) }

    fileprivate func hops(when on: Bool) -> some View { modifier(Hop(on: on)) }
    func hopsWhenChosen(_ on: Bool) -> some View { hops(when: on) }
}

private struct Leap: ViewModifier {
    @Environment(\.isPressed) private var isPressed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View { content.scaleEffect(isPressed && !reduceMotion ? 1.3 : 1).rotationEffect(.degrees(isPressed && !reduceMotion ? -10 : 0)) }
}

private struct Arrival: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let place: Int
    @State private var isThere = false

    func body(content: Content) -> some View {
        let style = Appearance.shared.motion, comes = style.isExpressive && !reduceMotion && !TestSupport.isCalm, waits = comes && !isThere
        content
            .scaleEffect(waits ? 0.86 : 1)
            .offset(y: waits ? 28 : 0)
            .opacity(waits ? 0 : 1)
            .onAppear {
                guard comes, !isThere else { return isThere = true }
                withAnimation(.move(0.5).delay(style.wait(for: place))) { isThere = true }
            }
    }
}

/// The symbol of a tab jumps once when its tab is chosen.
private struct Hop: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let on: Bool
    @State private var hops = 0

    func body(content: Content) -> some View {
        KeyframeAnimator(initialValue: 1.0, trigger: hops) { content.scaleEffect($0) } keyframes: { _ in
            KeyframeTrack(\.self) {
                CubicKeyframe(0.7, duration: 0.08)
                SpringKeyframe(1, duration: 0.6, spring: Spring(duration: 0.26, bounce: 0.55))
            }
        }
        .onChange(of: on) { _, now in if now, Appearance.shared.motion.isExpressive, !reduceMotion, !TestSupport.isCalm { hops += 1 } }
    }
}

// MARK: Buttons side by side

/// Which button of a row is pressed, and from where to where each of them reaches.
@MainActor @Observable final class ButtonRowState {
    private var spans: [UUID: ClosedRange<Double>] = [:]
    private var pressed: UUID?

    func ends(of button: UUID) -> ButtonRoom.Ends { ButtonRoom.ends(of: button, pressed: pressed, in: spans) }
    func place(_ button: UUID, _ span: ClosedRange<Double>?) { if spans[button] != span { spans[button] = span } }
    func press(_ button: UUID, _ isDown: Bool) {
        if isDown { pressed = button } else if pressed == button { pressed = nil }
    }
}

/// Big buttons next to each other. In the expressive style the pressed one gets wider and the others make room for it.
struct ButtonRow<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var state = ButtonRowState()

    var body: some View { HStack(spacing: 8) { content }.environment(\.buttonRow, state) }
}

extension View {
    /// Tells the row about a button in it.
    func joinsRow(_ id: UUID, isDown: Bool) -> some View { modifier(RowMember(id: id, isDown: isDown)) }
}

private struct RowMember: ViewModifier {
    @Environment(\.buttonRow) private var row
    let id: UUID
    let isDown: Bool

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: ClosedRange<Double>.self) { place in
                let frame = place.frame(in: .global)
                return Double(frame.minX)...Double(max(frame.minX, frame.maxX))
            } action: { row?.place(id, $0) }
            .onChange(of: isDown) { _, now in row?.press(id, now) }
            .onDisappear {
                row?.press(id, false)
                row?.place(id, nil)
            }
    }
}

// MARK: Shapes

/// A soft shape on its way through some forms. `step` 1.5 is halfway between the second one and the third. It turns a little with every step.
struct BlobShape: Shape {
    var step: Double
    let forms: [BlobForm]
    var turn = Double.pi / 4

    var animatableData: Double {
        get { step }
        set { step = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let radius = Double(min(rect.width, rect.height)) / 2, count = 120
        return Path { path in
            for index in 0..<count {
                let angle = Double(index) / Double(count) * 2 * .pi, reach = radius * BlobForm.reach(at: angle, step: step, through: forms), way = angle + (step * turn).truncatingRemainder(dividingBy: 2 * .pi)
                let point = CGPoint(x: Double(rect.midX) + reach * cos(way), y: Double(rect.midY) + reach * sin(way))
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
        }
    }
}

/// The ground of a large symbol, which takes on another form every two seconds.
struct LivingBlob: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let fill: Color
    private static let pace = 2.0

    var body: some View {
        if reduceMotion || TestSupport.isCalm { BlobShape(step: 0, forms: BlobForm.round).fill(fill) } else {
            // By the clock, so that two of them that lie on each other always have the same form.
            TimelineView(.periodic(from: Date(timeIntervalSinceReferenceDate: 0), by: Self.pace)) { time in
                let step = (time.date.timeIntervalSinceReferenceDate / Self.pace).rounded(.down).truncatingRemainder(dividingBy: 80_000)
                BlobShape(step: step, forms: BlobForm.round).fill(fill).animation(.move(0.5), value: step)
            }
        }
    }
}

/// Little sparks around something that was just ticked.
struct Sparks: View {
    let on: Bool
    let colour: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bursts = 0

    var body: some View {
        KeyframeAnimator(initialValue: 1.0, trigger: bursts) { way in
            ZStack {
                ForEach(0..<8, id: \.self) { index in
                    let angle = Double(index) / 8 * 2 * .pi + 0.35, far = 13 + 13 * way
                    Circle().fill(index.isMultiple(of: 2) ? colour : Palette.line).frame(width: 4.5, height: 4.5).scaleEffect(1 - way).offset(x: cos(angle) * far, y: sin(angle) * far)
                }
            }
            .opacity(way < 1 ? 1 : 0)
        } keyframes: { _ in
            KeyframeTrack(\.self) {
                MoveKeyframe(0)
                CubicKeyframe(1, duration: 0.5)
            }
        }
        .allowsHitTesting(false)
        .onChange(of: on) { _, now in if now, !reduceMotion, !TestSupport.isCalm { bursts += 1 } }
    }
}

// MARK: Time as a wave

/// The part of a line that is over runs as a wave, and the rest is a quiet line after a small gap.
struct WaveBar: View {
    let part: Double
    var height: CGFloat = 8

    var body: some View {
        Moving { phase in
            GeometryReader { geo in
                let end = max(height, geo.size.width * CGFloat(part)), line = height * 0.62
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.quiet).frame(width: max(0, geo.size.width - end - height), height: line).frame(maxWidth: .infinity, alignment: .trailing)
                    WaveLine(end: Double(end), phase: phase, wave: Wave(length: 22, height: Double(height) * 0.3)).stroke(Palette.line, style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
                }
                .frame(height: height)
            }
        }
        .frame(height: height)
    }
}

private struct WaveLine: Shape {
    var end: Double
    let phase: Double
    let wave: Wave
    var animatableData: Double {
        get { end }
        set { end = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let inset = Double(rect.height) * 0.31, last = max(inset + 0.1, end - inset)
        return Path { path in
            path.move(to: CGPoint(x: inset, y: Double(rect.midY)))
            for x in stride(from: inset + 1, through: last, by: 1) { path.addLine(to: CGPoint(x: x, y: Double(rect.midY) + wave.swing(at: x - inset, end: last - inset, phase: phase))) }
        }
    }
}

/// The same around a circle, from the top.
struct WaveRing: View {
    let part: Double

    var body: some View {
        Moving { phase in
            ZStack {
                Circle().inset(by: 1.25).trim(from: min(1, part + 0.07), to: 0.93).stroke(Palette.quietInk.opacity(0.32), style: StrokeStyle(lineWidth: 2.2, lineCap: .round)).rotationEffect(.degrees(-90))
                RingLine(part: part, phase: phase).stroke(Palette.line, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

private struct RingLine: Shape {
    let part: Double
    let phase: Double

    func path(in rect: CGRect) -> Path {
        let radius = Double(min(rect.width, rect.height)) / 2 - 1.6, way = 2 * .pi * radius, end = way * min(1, max(0, part)), wave = Wave(length: way / 7, height: 1.25)
        guard end > 1 else { return Path() }
        return Path { path in
            for place in stride(from: 0, through: end, by: 0.8) {
                let angle = place / radius - .pi / 2, reach = radius - 0.6 + wave.swing(at: place, end: part >= 1 ? way * 2 : end, phase: phase)
                let point = CGPoint(x: Double(rect.midX) + reach * cos(angle), y: Double(rect.midY) + reach * sin(angle))
                if place == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
    }
}

/// Lets a wave run on. It stands still where nothing should move by itself, and while the iPhone saves power.
private struct Moving<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewBuilder let content: (Double) -> Content

    var body: some View {
        let isStill = reduceMotion || TestSupport.isCalm || ProcessInfo.processInfo.isLowPowerModeEnabled
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: isStill)) { time in
            content(isStill ? 0 : (time.date.timeIntervalSinceReferenceDate * 0.9).truncatingRemainder(dividingBy: 1))
        }
    }
}

// MARK: Lists of iOS

/// The page that a row opened.
@MainActor @Observable final class Pusher {
    struct Page: Hashable {
        let id = UUID()
        let content: AnyView
        nonisolated static func == (one: Self, other: Self) -> Bool { one.id == other.id }
        nonisolated func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    var page: Page?
}

/// A row of a settings list that leads to a page. In the expressive style it answers the finger, which the rows of iOS can't.
struct PushRow<Page: View, Label: View>: View {
    @Environment(\.pusher) private var pusher
    private let page: () -> Page
    private let label: Label

    init(@ViewBuilder page: @escaping () -> Page, @ViewBuilder label: () -> Label) {
        self.page = page
        self.label = label()
    }

    var body: some View {
        if Appearance.shared.motion.isExpressive, let pusher {
            Button { pusher.page = Pusher.Page(content: AnyView(page())) } label: {
                HStack(spacing: 10) {
                    label.frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Palette.quietInk.opacity(0.7)).accessibilityHidden(true)
                }
                .foregroundStyle(Palette.ink)
                // As high as the rows of iOS. Without this each would be a little higher, and the settings would no longer fit on a normal iPhone.
                .padding(.vertical, -2)
                // The edges of the row belong to it too.
                .contentShape(Rectangle().inset(by: -14))
            }
            .buttonStyle(.press(0.96))
        } else {
            NavigationLink(destination: page()) { label }
        }
    }
}

extension PushRow where Label == Text {
    init(_ title: LocalizedStringKey, @ViewBuilder page: @escaping () -> Page) { self.init(page: page) { Text(title) } }
}

/// For a list with rows like that.
struct PushesPages: ViewModifier {
    @State private var pusher = Pusher()
    func body(content: Content) -> some View {
        @Bindable var pusher = pusher
        content.environment(\.pusher, pusher).navigationDestination(item: $pusher.page) { $0.content }
    }
}

// MARK: Switches

/// The switch that fits: the one of iOS, the one of Lines, or one whose knob grows under the finger.
struct ThemeSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        if Appearance.shared.motion.isExpressive { LivelySwitch().makeBody(configuration: configuration) }
        else if Appearance.shared.isInk { LinesSwitch().makeBody(configuration: configuration) }
        else { Toggle(configuration).toggleStyle(.switch) }
    }
}

private struct LivelySwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 12) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                Knob(on: on)
            }
            .contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(SwitchPress())
        .sensoryFeedback(.selection, trigger: on)
        // For VoiceOver it stays the switch that everybody knows.
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }

    private struct SwitchPress: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View { Held(isPressed: configuration.isPressed) { configuration.label.environment(\.isPressed, $0) } }
    }

    private struct Knob: View {
        @Environment(\.isPressed) private var isPressed
        let on: Bool

        var body: some View {
            let size: CGFloat = isPressed ? 28 : on ? 24 : 17
            Capsule().fill(on ? Palette.tick : Palette.quiet)
                .overlay { Capsule().strokeBorder(Palette.quietInk.opacity(on ? 0 : 0.7), lineWidth: 2) }
                .overlay {
                    BlobShape(step: on ? 1 : 0, forms: [.circle, .cookie], turn: .pi / 2)
                        .fill(on ? Palette.onTick : Palette.quietInk)
                        .overlay { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.tick).scaleEffect(on ? 1 : 0.3).opacity(on ? 1 : 0) }
                        .frame(width: size, height: size)
                        .offset(x: on ? 10 : -10)
                }
                .frame(width: 52, height: 32)
                .animation(.move(0.35, bounce: 0.35), value: on)
                .animation(.move(0.3, bounce: 0.35), value: isPressed)
        }
    }
}
