import SwiftUI
import DawnlineCore

/// Everything about the bar at the bottom: what it is, how it moves, and how much of the page shows through. The picture at the top is the real one, and follows every choice.
struct DockPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var ground = DockGround.usual

    private var style: DockStyle { model.data.dock }

    var body: some View {
        let hasGlass = style.isGlass
        VStack(spacing: 0) {
            DockStage(style: style, motion: model.data.dockMotion).environment(\.dockGround, ground).padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 12)
            ScrollView {
                VStack(spacing: 28) {
                    section("Style", note: "What your tabs lie on. The round buttons go with it.") {
                        CardGrid(spacing: 12) { ForEach(DockStyle.allCases, id: \.self) { choice($0) } }
                    }
                    section("Animation", note: "How the open tab moves. Only the dock, everything else follows Settings > Animations.", lock: hasGlass ? "Liquid Glass has its own animation. Choose another style to use these." : nil) {
                        CardGrid(spacing: 12) { ForEach(DockMotion.allCases, id: \.self) { choice($0) } }
                    }
                    section("Blur", note: "Blur makes what lies behind the dock soft. See-through says how much of it comes through.", lock: hasGlass ? "Liquid Glass bends the light instead. Choose another style to set the blur." : nil) { blur }
                    if model.look != .ink {
                        section("Glass", note: "For the tab bar and the round buttons. Neutral follows the setting of your iPhone.", lock: hasGlass ? nil : "Only for Liquid Glass. Your dock has none.") { GlassChoice() }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
        }
        .background(Palette.page.ignoresSafeArea())
        .navigationTitle("Dock")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: style)
        .sensoryFeedback(.selection, trigger: model.data.dockMotion)
        .onAppear { ground = model.data.dockGround }
        // VoiceOver moves a slider without a finger that lets go.
        .onDisappear { if ground != model.data.dockGround { model.change { $0.dockGround = DockGround(blur: ground.blur, cover: ground.cover) } } }
    }

    /// With a `lock` it steps back, and says why it can't be changed now.
    private func section(_ title: LocalizedStringKey, note: LocalizedStringKey, lock: LocalizedStringKey? = nil, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Text(title).sectionTitle()
                if lock != nil { Image(systemName: "lock.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.quietInk).transition(.scale.combined(with: .opacity)).accessibilityLabel("Locked") }
            }
            .padding(.leading, 4)
            content().opacity(lock == nil ? 1 : 0.35).disabled(lock != nil)
            Text(lock ?? note).font(.subheadline).foregroundStyle(Palette.soft).contentTransition(.opacity).padding(.horizontal, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.move(0.3), value: lock == nil)
    }

    // MARK: The cards

    private func choice(_ new: DockStyle) -> some View {
        card(new.title, new.detail, isOn: new == style, id: "dock \(new.rawValue)") { withAnimation(.move(0.45, bounce: 0.2)) { model.change { $0.dock = new } } } picture: {
            DockShow(style: new, motion: new.isGlass ? .stretch : model.data.dockMotion, part: 0.42)
        }
    }

    private func choice(_ new: DockMotion) -> some View {
        card(new.title, new.detail, isOn: new == model.data.dockMotion && !style.isGlass, id: "dockMotion \(new.rawValue)") { withAnimation(.move(0.3)) { model.change { $0.dockMotion = new } } } picture: {
            DockShow(style: style.isGlass ? .switcher : style, motion: new, part: 0.42)
        }
    }

    private func card(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, isOn: Bool, id: String, choose: @escaping () -> Void, @ViewBuilder picture: () -> some View) -> some View {
        Button(action: choose) {
            VStack(spacing: 10) {
                picture().environment(\.dockGround, ground).frame(height: 46)
                VStack(spacing: 2) {
                    HStack(spacing: 5) {
                        Text(title).font(.callout.weight(.semibold)).foregroundStyle(Palette.ink)
                        if isOn { Image(systemName: "checkmark.circle.fill").font(.callout).foregroundStyle(Palette.tick).transition(.scale.combined(with: .opacity)) }
                    }
                    Text(detail).font(.footnote).foregroundStyle(Palette.soft)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 8)
            .padding(.vertical, 15)
            .onCard(Palette.tile)
            .overlay { ChosenRim(isOn: isOn) }
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.97))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(id)
    }

    // MARK: Blur

    private var blur: some View {
        VStack(spacing: 18) {
            slider("Blur", value: $ground.blur, low: "Off", high: "Strong", id: "dockBlur")
            slider("See-through", value: Binding(get: { 1 - ground.cover }, set: { ground.cover = 1 - $0 }), low: "Solid", high: "Clear", id: "dockClear")
        }
        .padding(16)
        .onCard(Palette.tile)
    }

    private func slider(_ title: LocalizedStringKey, value: Binding<Double>, low: LocalizedStringKey, high: LocalizedStringKey, id: String) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(title).foregroundStyle(Palette.ink)
                Spacer()
                Text("\(Int((value.wrappedValue * 100).rounded()))%").monospacedDigit().foregroundStyle(Palette.soft).accessibilityHidden(true)
            }
            Slider(value: value, in: 0...1) { Text(title) } onEditingChanged: { isSliding in
                // Seen at once in the picture above, and saved when the finger lets go.
                if !isSliding { model.change { $0.dockGround = DockGround(blur: ground.blur, cover: ground.cover) } }
            }
            .tint(Palette.tick)
            .accessibilityIdentifier(id)
            HStack {
                Text(low)
                Spacer()
                Text(high)
            }
            .font(.footnote)
            .foregroundStyle(Palette.soft)
            .accessibilityHidden(true)
        }
    }
}

/// The rim of a card that is chosen.
private struct ChosenRim: View {
    @Environment(\.corners) private var corners
    let isOn: Bool
    var body: some View { CornerShape(corners.card()).strokeBorder(Palette.tick, lineWidth: isOn ? 2.5 : 0) }
}

extension DockStyle {
    var title: LocalizedStringKey {
        switch self {
        case .glass: "Liquid Glass"
        case .switcher: "Switcher"
        case .icons: "Icons"
        case .names: "Names"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .glass: "As it has always been"
        case .switcher: "Small, with a mark"
        case .icons: "They grow under your finger"
        case .names: "The open tab is wide"
        }
    }
}

extension DockMotion {
    var title: LocalizedStringKey {
        switch self {
        case .slide: "Slide"
        case .stretch: "Stretch"
        case .bounce: "Bounce"
        case .pop: "Pop"
        case .comet: "Comet"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .slide: "Fast, with a soft end"
        case .stretch: "The front runs ahead"
        case .bounce: "A bit too far, and back"
        case .pop: "Closes here, opens there"
        case .comet: "A small one flies over"
        }
    }
}

// MARK: Pictures

/// A dock that goes from tab to tab by itself. `part` is how large it is, 1 is the size it has in the app.
private struct DockShow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let style: DockStyle
    let motion: DockMotion
    var part: CGFloat = 1
    /// Only the large picture has something behind it.
    var blurs = false
    @State private var names = NameRuler.usual
    @State private var tab = 0
    @State private var finger: Double?
    @State private var press = 0.0

    private static let way = [1, 3, 2, 0]
    private var isCalm: Bool { reduceMotion || TestSupport.isCalm }

    var body: some View {
        let layout = DockFace.rest(style, tab: tab, room: 360, names: names, extras: 1)
        Group {
            if style.isGlass { GlassFace(tab: tab) } else {
                DockFace(style: style, motion: motion, tab: tab, room: 360, titles: NameRuler.titles, names: names, busy: [2], press: press, finger: finger, isCalm: isCalm, showsPlus: true, blurs: blurs)
                    .background { NameRuler(titles: NameRuler.titles, widths: $names) }
            }
        }
        .scaleEffect(part)
        .frame(width: (style.isGlass ? 340 : layout.width) * part, height: 66 * part)
        .accessibilityHidden(true)
        .task(id: [style.rawValue, motion.rawValue]) {
            guard !isCalm else { return }
            while !Task.isCancelled {
                for next in Self.way {
                    try? await Task.sleep(for: .seconds(1.15))
                    if Task.isCancelled { return }
                    // The icons grow a moment before, as if a finger came down there.
                    if style == .icons {
                        finger = DockFace.rest(style, tab: next, room: 360, names: names, extras: 1).middle(of: next)
                        withAnimation(.move(0.22)) { press = 1 }
                        try? await Task.sleep(for: .seconds(0.24))
                    }
                    withAnimation(.move(0.35)) { tab = next }
                    if press > 0 { withAnimation(.move(0.45, bounce: 0.25)) { press = 0 } }
                }
            }
        }
    }
}

/// The bar of glass as a picture: four symbols, the chosen one with its colour, and the plus beside it.
private struct GlassFace: View {
    @Environment(\.corners) private var corners
    let tab: Int

    var body: some View {
        let isInk = Appearance.shared.isInk
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<4, id: \.self) { place in
                    TabSymbol(tab: place).foregroundStyle(place == tab ? (isInk ? Palette.tick : Palette.onTick) : Palette.ink).frame(width: 58, height: 54)
                }
            }
            .background(alignment: .leading) { if !isInk { CornerShape(corners.tabMark).fill(Palette.tick).frame(width: 58, height: 54).offset(x: 58 * CGFloat(tab)) } }
            .overlay(alignment: .bottomLeading) { if isInk { Circle().fill(Palette.tick).frame(width: 7, height: 7).offset(x: 58 * CGFloat(tab) + 25.5) } }
            .padding(5)
            .modifier(GlassIfAny(shape: CornerShape(corners.tabBar), isInk: isInk))
            Spacer(minLength: 0)
            CornerShape(corners.square(62)).fill(Palette.add).frame(width: 62, height: 62).overlay { Image(systemName: "plus").font(.system(size: 24, weight: .semibold)).foregroundStyle(Palette.addInk) }
        }
        .frame(width: 340, height: 66)
    }
}

private struct GlassIfAny: ViewModifier {
    let shape: CornerShape
    let isInk: Bool
    func body(content: Content) -> some View { if isInk { content } else { content.onGlass(in: shape, reacts: false, always: true) } }
}

/// The dock in its real size, over a small page whose rows drift up and down behind it. So every bit of blur can be seen.
private struct DockStage: View {
    @Environment(\.corners) private var corners
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let style: DockStyle
    let motion: DockMotion

    var body: some View {
        let isCalm = reduceMotion || TestSupport.isCalm, isLiving = Appearance.shared.isLiving
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: isCalm)) { time in
            let seconds = isCalm ? 2 : time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 72_000)
            ZStack {
                if isLiving { WallpaperScene(wallpaper: Wallpaper.at(time.date, tab: 0), seconds: seconds, dawn: 0.5, lift: -120) } else { Palette.ground }
                VStack(spacing: 9) { ForEach(0..<4, id: \.self) { row($0) } }.padding(.horizontal, 18).offset(y: 8 + 26 * sin(seconds * 0.55))
            }
        }
        .frame(height: 178)
        .overlay(alignment: .bottom) { DockShow(style: style, motion: motion, part: 0.94, blurs: true).padding(.bottom, 16) }
        .clipShape(CornerShape(corners.card()))
        .overlay { CornerShape(corners.card()).strokeBorder(Palette.hairline, lineWidth: 1) }
        .accessibilityHidden(true)
    }

    private func row(_ place: Int) -> some View {
        let tints: [Tint] = [.orange, .blue, .green, .pink], symbols = ["drop.fill", "book.fill", "leaf.fill", "heart.fill"], isLiving = Appearance.shared.isLiving
        return HStack(spacing: 12) {
            Badge(symbol: symbols[place], size: 36, fill: tints[place].fill, ink: tints[place].ink)
            Capsule().fill(Palette.ink.opacity(0.75)).frame(width: [120, 86, 138, 104][place], height: 8)
            Spacer()
            Capsule().fill(Palette.ink.opacity(0.35)).frame(width: 34, height: 8)
        }
        .padding(.horizontal, 10)
        .frame(height: 52)
        .background(isLiving ? Color(hex: 0x140D21).opacity(0.62) : Palette.card, in: CornerShape(corners.button(height: 52)))
    }
}
