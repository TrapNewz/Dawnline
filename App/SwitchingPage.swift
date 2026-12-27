import SwiftUI
import DawnlineCore

/// Settings > Routine > Switch automatically: who decides which of several routines is shown, and when each one of today comes up.
struct SwitchingPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let switching = model.data.switching, isOff = switching == .off
        PlainForm {
            Section {
                ForEach(RoutineSwitching.allCases, id: \.self) { choice($0, isOn: $0 == switching) }
            } footer: {
                Text(isOff ? "The routine you picked stays until you pick another one." : "If you pick a routine yourself, it stays until the time of the next one comes. Nothing switches while a routine runs.")
                    .contentTransition(.opacity)
            }
            if !isOff {
                Section {
                    ForEach(model.todaysRoutines) { row($0) }
                } header: {
                    Text("Today")
                } footer: {
                    if switching == .smart { Text("Smart looks at when you really start each routine, on weekdays and at weekends. It never leaves your iPhone.") }
                    else if !model.hasSeveralRoutines { Text("Once you have a second routine, they take turns.") }
                }
            }
        }
        .animation(.move(), value: switching)
        .navigationTitle("Switch automatically")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: switching)
    }

    private func choice(_ new: RoutineSwitching, isOn: Bool) -> some View {
        Button { withAnimation(.move(0.35)) { model.setSwitching(new) } } label: {
            HStack(spacing: 14) {
                Badge(symbol: new.symbol, size: 40, fill: new.tint.fill, ink: new.tint.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text(new.title).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                    Text(new.detail).font(.subheadline).foregroundStyle(Palette.soft)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if isOn { Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Palette.tick).transition(.pop(reduceMotion)) }
            }
            .contentShape(.rect)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("switching \(new.rawValue)")
    }

    private func row(_ routine: DayRoutine) -> some View {
        let reason = model.data.switchReason(of: routine, on: .now, calendar: model.calendar)
        return HStack(spacing: 14) {
            Badge(symbol: routine.symbol, size: 40, fill: Tint.orange.fill, ink: Tint.orange.ink)
            VStack(alignment: .leading, spacing: 2) {
                Text(routine.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                Text(why(reason)).font(.subheadline).foregroundStyle(Palette.soft).contentTransition(.opacity)
            }
            Spacer(minLength: 8)
            if let time = time(reason) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Comes up").font(.caption).foregroundStyle(Palette.soft)
                    Text(model.timeText(AppData.switchMinutes(before: time))).font(.body.weight(.medium)).monospacedDigit().foregroundStyle(Palette.ink).contentTransition(.numericText())
                }
                .fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("comes up \(routine.name)")
    }

    private func time(_ reason: AppData.SwitchReason) -> Int? {
        switch reason {
        case .habit(let time), .planned(let time): time
        case .learning, .free, .noTasks: nil
        }
    }

    private func why(_ reason: AppData.SwitchReason) -> String {
        switch reason {
        case .habit(let time): "You usually start at \(model.timeText(time))"
        case .planned(let time): "Starts at \(model.timeText(time))"
        case .learning(1): "Still learning, one more start"
        case .learning(let missing): "Still learning, \(missing) more starts"
        case .free: "Shown when nothing else is due"
        case .noTasks: "No tasks today"
        }
    }
}

extension RoutineSwitching {
    var title: LocalizedStringKey {
        switch self {
        case .off: "Off"
        case .byTime: "By start time"
        case .smart: "Smart"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .off: "Stays on the one you picked"
        case .byTime: "An hour before a routine starts"
        case .smart: "Learns when you really start"
        }
    }

    var symbol: String {
        switch self {
        case .off: "hand.tap.fill"
        case .byTime: "clock.fill"
        case .smart: "sparkles"
        }
    }

    var tint: Tint {
        switch self {
        case .off: .gray
        case .byTime: .blue
        case .smart: .violet
        }
    }
}
