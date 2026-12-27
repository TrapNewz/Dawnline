import DawnlineCore
import SwiftUI

/// The colours of the rings, in every theme.
struct RingColours {
    var ground: [Color]
    var text = Color.white
    var routine: Color
    var todo: Color
    var water: Color
    var button: Color
    var onButton: Color
    /// Lines are finer.
    var isFine = false

    var soft: Color { text.opacity(0.62) }
    var track: Color { text.opacity(isFine ? 0.16 : 0.13) }

    init(_ look: Look, ink: InkTone, isDark: Bool) {
        func c(_ hex: UInt32) -> Color { Color(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
        switch look {
        case .living:
            (ground, routine, todo, water) = ([c(0x2A223E), c(0x15101F)], c(0x9BA6FF), c(0x8FE3A8), c(0x7FD6EA))
            (button, onButton) = (c(0x9BA6FF), c(0x130C22))
        case .ink:
            let line = ink == .gold ? c(0xEBCB8F) : .white
            (ground, routine, todo, water) = ([.black, .black], line, line.opacity(0.72), line.opacity(0.46))
            (button, onButton, isFine) = (line, .black, true)
        case .dawn, .classic:
            if isDark {
                (ground, routine, todo, water) = ([c(0x141A38), c(0x2C345C)], c(0xFFB37A), c(0x8FE3A8), c(0x9CC8FF))
                (button, onButton) = (c(0xFFB37A), c(0x2B1606))
            } else {
                (ground, text, routine, todo, water) = ([c(0xC4DFFC), c(0xFFF4E8)], c(0x1B1D29), c(0xDB6A16), c(0x1F8A4C), c(0x2674C9))
                (button, onButton) = (c(0xDB6A16), .white)
            }
        }
    }

    /// Where iOS gives everything a colour of its own: on a tinted or clear Home Screen, and on the Lock Screen.
    init(plain: Void) { (ground, routine, todo, water, button, onButton) = ([.clear, .clear], .white, .white, .white, .white.opacity(0.22), .white) }
}

/// One ring. It begins at the top.
struct Ring: View {
    let part: Double
    let colour: Color
    let track: Color
    let width: CGFloat

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: width)
            if part > 0 { Circle().trim(from: 0, to: part).stroke(colour, style: StrokeStyle(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90)) }
        }
        .padding(width / 2)
        .accessibilityHidden(true)
    }
}

/// The routine, with its time or what there is to do in the middle.
struct RoutineRing: View {
    let moment: Rings.Moment
    let now: Date
    let colours: RingColours

    var body: some View {
        ZStack {
            Ring(part: moment.part(at: now), colour: colours.routine, track: colours.track, width: colours.isFine ? 4 : 10)
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 22, weight: .medium)).foregroundStyle(colours.routine).frame(height: 26)
                RingClock(state: moment.routine.state).font(.system(size: 25, weight: .medium)).foregroundStyle(colours.text)
                Text(words).font(.system(size: 12.5, weight: .medium)).foregroundStyle(colours.soft)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 24)
        }
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch moment.routine.state {
        case .running(let step, _, _): step.symbol
        case .paused: "pause.fill"
        case .done: "checkmark"
        case .waiting, .free: moment.routine.symbol
        }
    }

    private var words: String {
        switch moment.routine.state {
        case .running(let step, _, _): step.name
        case .paused(let step, _, _, _): step.name
        case .waiting, .done: moment.routine.name
        case .free: "today"
        }
    }
}

/// The big words in the middle of the ring. Its clock counts without the app.
struct RingClock: View {
    let state: Rings.Routine.State

    var body: some View {
        switch state {
        // A text that counts takes all the room there is.
        case .running(let step, _, _): Text(timerInterval: step.start...step.end, countsDown: true).monospacedDigit().multilineTextAlignment(.center).frame(maxWidth: 92)
        case .paused(_, _, _, let left): Text(QuickTask.clock(left)).monospacedDigit()
        case .waiting(_, let seconds): Text("\(max(1, (seconds + 59) / 60)) min")
        case .done(let done, let all): Text(done >= all ? "Done" : "\(done) of \(all)")
        case .free: Text("No tasks")
        }
    }
}

/// How many of today's to-dos are left.
struct TodoRing: View {
    let count: Rings.Count
    let colours: RingColours

    var body: some View {
        ZStack {
            // An empty day is a day with everything done.
            Ring(part: count.all == 0 ? 1 : count.part, colour: colours.todo.opacity(count.all == 0 ? 0.45 : 1), track: colours.track, width: colours.isFine ? 4 : 10)
            VStack(spacing: 1) {
                if count.left > 0 {
                    Text("\(count.left)").font(.system(size: 40, weight: .semibold)).foregroundStyle(colours.text)
                    Text(count.left == 1 ? "to-do left" : "to-dos left").font(.system(size: 12.5, weight: .medium)).foregroundStyle(colours.soft)
                } else {
                    Image(systemName: "checkmark").font(.system(size: 30, weight: .semibold)).foregroundStyle(colours.todo).frame(height: 38)
                    Text(count.all == 0 ? "Nothing to do" : "All done").font(.system(size: 12.5, weight: .medium)).foregroundStyle(colours.soft)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 24)
        }
        .accessibilityElement(children: .combine)
    }
}

/// All of the day in one: a ring in a ring in a ring, with a line for each.
struct DayRings<Main: View>: View {
    let moment: Rings.Moment
    let now: Date
    let colours: RingColours
    /// The button for the routine. In the app's own pictures it does nothing.
    @ViewBuilder let button: (IslandButton) -> Main

    var body: some View {
        HStack(spacing: 16) {
            let width: CGFloat = colours.isFine ? 4 : 11, gap: CGFloat = colours.isFine ? 13 : 14.5
            ZStack {
                Ring(part: moment.part(at: now), colour: colours.routine, track: colours.track, width: width)
                Ring(part: moment.todo.all == 0 ? 0 : moment.todo.part, colour: colours.todo, track: colours.track, width: width).padding(gap)
                if let water = moment.water { Ring(part: water.part, colour: colours.water, track: colours.track, width: width).padding(gap * 2) }
            }
            .aspectRatio(1, contentMode: .fit)
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 7) {
                    line(moment.routine.name, colours.routine) { routine }
                    line("To-do", colours.todo) { Text(moment.todo.all == 0 ? "None" : "\(moment.todo.done) of \(moment.todo.all)") }
                    if let water = moment.water { line("Water", colours.water) { Text("\(Self.litres(water.done)) of \(Self.litres(water.all)) L") } }
                }
                if let main = moment.button {
                    Spacer(minLength: 8)
                    button(main)
                }
            }
            .frame(maxHeight: .infinity, alignment: moment.button == nil ? .center : .top)
        }
    }

    @ViewBuilder private var routine: some View {
        switch moment.routine.state {
        case .running(let step, let before, let all):
            if step.isRest { Text("\(before) of \(all)") } else { Text(timerInterval: step.start...step.end, countsDown: true).multilineTextAlignment(.trailing).frame(maxWidth: 54, alignment: .trailing) }
        case .paused(_, let before, let all, _): Text("\(before) of \(all)")
        case .waiting(_, let seconds): Text("\(max(1, (seconds + 59) / 60)) min")
        case .done(let done, let all): Text(done >= all ? "Done" : "\(done) of \(all)")
        case .free: Text("No tasks")
        }
    }

    private func line(_ name: String, _ colour: Color, @ViewBuilder value: () -> some View) -> some View {
        HStack(spacing: 8) {
            Circle().fill(colour).frame(width: 9, height: 9)
            Text(name).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(colours.text)
            Spacer(minLength: 4)
            value().font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(colours.soft).layoutPriority(1)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .accessibilityElement(children: .combine)
    }

    static func litres(_ ml: Int) -> String { (Double(ml) / 1000).formatted(.number.precision(.fractionLength(0...1))) }
}

/// The words on the button.
struct RingButtonLabel: View {
    let button: IslandButton
    let colours: RingColours

    var body: some View {
        // A label would be spread out by the lists in Settings.
        HStack(spacing: 6) {
            Image(systemName: button == .done ? "checkmark" : "play.fill").font(.system(size: 12.5, weight: .bold))
            Text(title)
        }
        .font(.system(size: 14.5, weight: .semibold))
        .foregroundStyle(colours.onButton)
        .frame(maxWidth: .infinity, minHeight: 38)
        .background(colours.button, in: .rect(cornerRadius: 13, style: .continuous))
    }

    private var title: LocalizedStringKey {
        switch button {
        case .start: "Start"
        case .next: "Start now"
        case .resume: "Go on"
        default: "Done"
        }
    }
}
