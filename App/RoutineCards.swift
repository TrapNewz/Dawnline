import SwiftUI
import DawnlineCore

/// Which routine the page shows, right over Start. Its button brings out all routines of today as cards.
/// Only there once there are several.
struct RoutineSwitch: View {
    @Environment(\.corners) private var corners
    /// Both come from the page. When it looked them up itself, it once kept the old routine after a new one was made: it comes in at the very moment
    /// the routine changes, and then missed the change that the page had seen.
    let routine: DayRoutine
    let detail: String
    @Binding var isOpen: Bool

    var body: some View {
        Button { withAnimation(.move(0.45, bounce: 0.12)) { isOpen.toggle() } } label: {
            HStack(spacing: 12) {
                Badge(symbol: routine.symbol, size: 42, fill: Tint.orange.fill, ink: Tint.orange.ink)
                VStack(alignment: .leading, spacing: 1) {
                    Text(routine.name).font(.body.weight(.semibold)).foregroundStyle(Palette.ink)
                    Text(detail).font(.subheadline).foregroundStyle(Palette.soft)
                }
                .contentTransition(.opacity)
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                HStack(spacing: 7) {
                    Image(systemName: isOpen ? "xmark" : "square.grid.2x2").contentTransition(.symbolEffect(.replace))
                    Text(isOpen ? "Close" : "Switch").contentTransition(.opacity)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isOpen ? Palette.ink : Palette.tick)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background((isOpen ? Palette.ink : Palette.tick).opacity(isOpen ? 0.1 : 0.15), in: CornerShape(corners.button(height: 44)))
                .fixedSize()
            }
            .lineLimit(1)
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .onCard()
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.98))
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .sensoryFeedback(.selection, trigger: isOpen)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isOpen ? "Close the routines" : "Switch routine")
        .accessibilityValue(routine.name)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("switchRoutine")
    }
}

/// Two cards side by side, or one below the other where the text is very large.
struct CardGrid<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var spacing: CGFloat = 8
    @ViewBuilder let content: Content

    var body: some View {
        CardLayout(columns: typeSize.isAccessibilitySize ? 1 : 2, spacing: spacing) { content }
    }
}

/// Columns of the same width, and in a row all are as high as the highest. All cards are there at once: a lazy grid only makes those on the screen,
/// so VoiceOver would not find the others, and what lies below them would jump when they come.
private struct CardLayout: Layout {
    let columns: Int
    let spacing: CGFloat

    private func width(in total: CGFloat) -> CGFloat { max(0, (total - spacing * CGFloat(columns - 1)) / CGFloat(columns)) }

    private func heights(_ subviews: Subviews, width: CGFloat) -> [CGFloat] {
        stride(from: 0, to: subviews.count, by: columns).map { first in
            subviews[first..<min(first + columns, subviews.count)].map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }.max() ?? 0
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let total = proposal.width ?? 320, rows = heights(subviews, width: width(in: total))
        return CGSize(width: total, height: rows.reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = width(in: bounds.width)
        var y = bounds.minY
        for (row, height) in heights(subviews, width: width).enumerated() {
            for column in 0..<columns where row * columns + column < subviews.count {
                subviews[row * columns + column].place(at: CGPoint(x: bounds.minX + CGFloat(column) * (width + spacing), y: y), anchor: .topLeading, proposal: ProposedViewSize(width: width, height: height))
            }
            y += height + spacing
        }
    }
}

/// The routines of today. A tap shows one of them, and the last card makes a new one.
struct RoutineCards: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let routines: [DayRoutine]
    /// The one the page shows.
    let shown: UUID
    /// Gets the one that was tapped.
    let choose: (DayRoutine) -> Void
    /// It lights up before the cards go, so that everyone sees what was picked.
    @State private var picked: UUID?

    private func pick(_ routine: DayRoutine) {
        guard picked == nil else { return }
        withAnimation(.move(0.18)) { picked = routine.id }
        Task {
            if routine.id != shown { try? await Task.sleep(for: .seconds(0.16)) }
            choose(routine)
        }
    }

    var body: some View {
        CardGrid {
            ForEach(Array(routines.enumerated()), id: \.element.id) { index, routine in
                card(routine).arrives(index).transition(.pop(reduceMotion))
            }
            Button { model.sheet = .newRoutine } label: { RoutineCard(symbol: "plus", title: "New routine", detail: "Ready-made or your own", kind: .new) }
                .buttonStyle(.press(0.96))
                .opensPage("newRoutine")
                .arrives(routines.count)
                .accessibilityIdentifier("addRoutine")
        }
        .padding(8)
        .onCard()
        .sensoryFeedback(.selection, trigger: picked)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Routines of today")
    }

    private func card(_ routine: DayRoutine) -> some View {
        let isChosen = routine.id == picked ?? shown, detail = model.detail(of: routine)
        return Button { pick(routine) } label: { RoutineCard(symbol: routine.symbol, title: routine.name, detail: detail, kind: isChosen ? .chosen : .plain) }
            .buttonStyle(.press(0.96))
            .accessibilityLabel(routine.name)
            .accessibilityValue(detail)
            .accessibilityHint(isChosen ? "Closes the routines" : "Shows its tasks")
            .accessibilityAddTraits(isChosen ? .isSelected : [])
            .accessibilityIdentifier("routine \(routine.name)")
            .overlay(alignment: .topTrailing) {
                if isChosen, picked == nil { pencil(routine) } else if !isChosen, model.isDone(routine) { tick }
            }
    }

    private var tick: some View {
        Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(Palette.onTick).frame(width: 26, height: 26)
            .background(Palette.tick, in: .circle)
            .padding(14)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func pencil(_ routine: DayRoutine) -> some View {
        Button { model.sheet = .editRoutine(routine) } label: {
            Image(systemName: "pencil").font(.system(size: 15, weight: .bold)).foregroundStyle(Palette.onTick).frame(width: 34, height: 34)
                .background(Palette.onTick.opacity(0.14), in: .circle)
                .padding(10)
                .contentShape(.rect)
        }
        .buttonStyle(.press(0.88))
        .opensPage("routine \(routine.id.uuidString)", radius: 17)
        .accessibilityLabel("Edit \(routine.name)")
        .accessibilityIdentifier("editThisRoutine")
    }
}

/// A routine as a card: one of today's, or a ready-made one to begin with.
struct RoutineCard: View {
    enum Kind { case plain, chosen, new }

    @Environment(\.corners) private var corners
    @Environment(\.cardGround) private var ground
    let symbol: String
    let title: String
    let detail: String
    var kind = Kind.plain
    /// It lies on a card that holds several. On a page of its own it has the colour of other cards.
    var isInside = true

    var body: some View {
        let isChosen = kind == .chosen
        VStack(alignment: .leading, spacing: 2) {
            Badge(symbol: symbol, size: 42, isChosen: isChosen,
                  fill: isChosen ? Palette.onTick : kind == .new ? Palette.quietInk.opacity(0.16) : Tint.orange.fill,
                  ink: isChosen ? Palette.tick : kind == .new ? Palette.ink : Tint.orange.ink)
            Spacer(minLength: 10)
            Text(title).font(.body.weight(.semibold)).foregroundStyle(isChosen ? Palette.onTick : Palette.ink)
            Text(detail).font(.subheadline).foregroundStyle(isChosen ? Palette.onTick.opacity(0.78) : Palette.soft).contentTransition(.opacity)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 122, maxHeight: .infinity, alignment: .leading)
        .background { back }
        .contentShape(.rect)
    }

    @ViewBuilder private var back: some View {
        let shape = CornerShape(corners.card(isInside: isInside))
        switch kind {
        case .new: shape.strokeBorder(Palette.quietInk.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
        case .chosen: shape.fill(Palette.tick)
        case .plain:
            if ground == .wallpaper { shape.fill(Color.white.opacity(0.09)) } else { shape.fill(Palette.card(isInside ? Palette.quiet : Palette.tile, on: ground)) }
        }
    }
}

/// What a new routine begins with. Ready-made ones are filled in with one tap.
struct RoutineBeginnings: View {
    @Environment(AppModel.self) private var model
    let preset: (RoutinePreset) -> Void
    let copy: (DayRoutine) -> Void
    let empty: () -> Void

    var body: some View {
        let mine = model.data.allRoutines.filter { !model.data.tasks(in: $0.id).isEmpty }
        VStack(spacing: 10) {
            CardGrid(spacing: 10) {
                ForEach(Array(RoutinePreset.forAnother.enumerated()), id: \.element.id) { index, one in
                    Button { preset(one) } label: { RoutineCard(symbol: one.symbol, title: one.name, detail: "\(one.steps.count) tasks, \(one.minutes) min", isInside: false) }
                        .buttonStyle(.press(0.96))
                        .arrives(index / 2)
                        .accessibilityIdentifier("start \(one.name)")
                }
            }
            if mine.count == 1 {
                Button { copy(mine[0]) } label: { row("doc.on.doc", "Copy \(mine[0].name)") }.buttonStyle(.press).arrives(3).accessibilityIdentifier("start copy")
            } else if mine.count > 1 {
                Menu { ForEach(mine) { routine in Button(model.data.fullName(of: routine), systemImage: routine.symbol) { copy(routine) } } } label: { row("doc.on.doc", "Copy one of mine") }
                    .arrives(3)
                    .accessibilityIdentifier("start copy")
            }
            Button(action: empty) { row("plus", "Start empty") }.buttonStyle(.press).arrives(4).accessibilityIdentifier("start empty")
        }
    }

    private func row(_ symbol: String, _ title: String) -> some View {
        HStack(spacing: 14) {
            Badge(symbol: symbol, size: 42, fill: Palette.quietInk.opacity(0.16), ink: Palette.ink)
            Text(title).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .onCard(Palette.tile)
        .contentShape(.rect)
    }
}
