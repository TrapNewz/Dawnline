import SwiftUI
import DawnlineCore

/// Settings > Routine > Learn my times: every task Dawnline has times of, and what it makes of them.
struct LearnedTimesPage: View {
    @Environment(AppModel.self) private var model
    @State private var confirmsDelete = false

    var body: some View {
        let tasks = model.data.timedTasks
        PlainForm {
            Section {
                Toggle("Learn my times", isOn: Binding(get: { model.data.learnsTimes }, set: { on in withAnimation(.move()) { model.change { $0.setLearning(on) } } }))
                    .accessibilityIdentifier("learnsTimes")
            } footer: {
                Text("Each time you tap Done, Dawnline keeps how long the task took. When the same or similar times come up again and again, the task gets that time by itself.")
            }
            if !tasks.isEmpty {
                Section {
                    ForEach(tasks) { task in PushRow { TaskTimesPage(id: task.id).closesSettings() } label: { row(task) } }
                } header: {
                    Text("Your tasks")
                } footer: {
                    Text("Tap a task to see all of its times. They never leave your iPhone.")
                }
                Section {
                    Button("Delete all times", role: .destructive) { confirmsDelete = true }
                        .accessibilityIdentifier("deleteAllTimes")
                        .confirmationDialog("Delete all times?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                            Button("Delete all times", role: .destructive) { withAnimation(.move()) { model.change { $0.deleteTimes() } } }
                        } message: {
                            Text("Your routine keeps the times it has now.")
                        }
                }
            } else if model.data.learnsTimes {
                Section { Text("Nothing yet. Start a routine and tap Done after each task.").foregroundStyle(Palette.soft) }
            }
        }
        .navigationTitle("Learn my times")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ task: RoutineTask) -> some View {
        HStack(spacing: 14) {
            Badge(symbol: task.symbol, size: 40, fill: Tint.orange.fill, ink: Tint.orange.ink)
            VStack(alignment: .leading, spacing: 2) {
                Text(task.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                Text(model.data.learned(about: task)).font(.subheadline).foregroundStyle(Palette.soft)
            }
            Spacer(minLength: 8)
            LengthText(length: task.length)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("times \(task.name)")
    }
}

/// Every time one task took, the newest first.
private struct TaskTimesPage: View {
    @Environment(AppModel.self) private var model
    @State private var confirmsDelete = false
    let id: UUID

    var body: some View {
        let times = model.data.times(of: id), deciding = model.data.deciding(for: id), most = times.map(\.seconds).max() ?? 1
        PlainForm {
            if let task = model.data.tasks.first(where: { $0.id == id }) {
                Section {
                    LabeledContent("In your routine") { Text(task.lengthText).contentTransition(.numericText()) }
                    Toggle("Always keep \(task.lengthText)", isOn: Binding(get: { model.data.keepsTime(id) }, set: { on in model.change { $0.keepTime(of: id, on) } }))
                        .accessibilityIdentifier("keepsTime")
                } footer: {
                    Text(model.data.learned(about: task)).contentTransition(.opacity)
                }
            }
            if times.isEmpty {
                Section { Text("No times yet").foregroundStyle(Palette.soft) }
            } else {
                Section {
                    ForEach(times) { row($0, decides: deciding.contains($0.id), most: most) }
                } header: {
                    Text("Each time you tapped Done")
                } footer: {
                    Text(deciding.isEmpty ? "Swipe one to the left to delete it. The last \(UsualTime.kept) are kept." : "The marked ones are alike, so they decide. Swipe one to the left to delete it. The last \(UsualTime.kept) are kept.")
                }
                Section {
                    Button("Delete these times", role: .destructive) { confirmsDelete = true }
                        .accessibilityIdentifier("deleteTimes")
                        .confirmationDialog("Delete the times of this task?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                            Button("Delete these times", role: .destructive) { withAnimation(.move()) { model.change { $0.deleteTimes(of: id) } } }
                        } message: {
                            Text("Your routine keeps the time it has now.")
                        }
                }
            }
        }
        .animation(.move(), value: times)
        .navigationTitle(model.data.tasks.first { $0.id == id }?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ time: TaskTime, decides: Bool, most: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(time.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())).foregroundStyle(Palette.soft)
                Spacer(minLength: 8)
                Text(RunSettings.text(time.seconds)).fontWeight(.medium).monospacedDigit().foregroundStyle(decides ? Palette.ink : Palette.soft)
            }
            .font(.subheadline)
            Capsule().fill(Palette.quiet).frame(height: 6).overlay(alignment: .leading) {
                GeometryReader { space in
                    Capsule().fill(decides ? Palette.tick : Palette.quietInk.opacity(0.4)).frame(width: max(6, space.size.width * Double(time.seconds) / Double(most)))
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(decides ? .isSelected : [])
        .accessibilityIdentifier("time \(time.seconds)")
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) { model.change { $0.deleteTime(time.id) } }
        }
    }
}

extension AppData {
    /// What Dawnline knows about a task, in a few words.
    fileprivate func learned(about task: RoutineTask) -> String {
        if keepsTime(task.id) { return String(localized: "Stays at \(task.lengthText)") }
        return switch learning(of: task.id) {
        case .usual(let seconds): String(localized: "Usually \(RunSettings.text(seconds))")
        case .varies: String(localized: "Different each time, so it stays")
        case .missing(1): String(localized: "Still learning, one more time")
        case .missing(let count): String(localized: "Still learning, \(count) more times")
        }
    }
}

/// When a routine is over: the tasks that got another time, and the way back.
struct LearnedNote: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let learned = model.data.learnedTimes
        if !learned.isEmpty {
            Group {
                if learned.count == 1 {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) { line(learned[0]).lineLimit(1); undo }
                        VStack(spacing: 0) { line(learned[0]); undo }
                    }
                } else {
                    VStack(spacing: 4) {
                        ForEach(learned.prefix(3)) { line($0) }
                        HStack(spacing: 6) {
                            if learned.count > 3 { Text("and \(learned.count - 3) more").foregroundStyle(Palette.ink.opacity(0.8)) }
                            undo
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .transition(.swap(reduceMotion))
        }
    }

    private func line(_ time: LearnedTime) -> some View {
        Text("\(time.name): \(Text(RunSettings.text(time.from)).strikethrough().foregroundStyle(Palette.ink.opacity(0.6))) \(Text(RunSettings.text(time.to)).fontWeight(.semibold))")
            .foregroundStyle(Palette.ink)
            .multilineTextAlignment(.center)
            .accessibilityLabel("\(time.name) now has \(RunSettings.text(time.to)) instead of \(RunSettings.text(time.from))")
            .accessibilityIdentifier("learned \(time.name)")
    }

    private var undo: some View {
        Button { withAnimation(.move()) { model.change { $0.undoLearned() } } } label: {
            Text("Undo").fontWeight(.semibold).foregroundStyle(Palette.ink).underline().padding(.horizontal, 8).frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.press(0.94))
        .accessibilityIdentifier("undoLearned")
    }
}
