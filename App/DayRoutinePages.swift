import SwiftUI
import DawnlineCore

/// Adds or changes one of the routines of a day. A new one begins with a card, and then only has to be checked.
struct DayRoutineEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.corners) private var corners
    @Environment(\.dismiss) private var dismiss

    /// What a new routine begins with.
    private enum Beginning: Hashable { case nothing, preset(RoutinePreset), copy(UUID) }
    private enum Step: Hashable { case check }

    private let original: DayRoutine?
    /// The profile a new one goes to.
    private let profile: UUID
    @State private var path: [Step] = []
    @State private var name: String
    /// The name that came with a card. It gives way to that of another card, but one that was typed stays.
    @State private var givenName = ""
    @State private var icon: AutoIcon
    @State private var showsIcons = false
    @State private var hasTime: Bool
    @State private var minutes: Int
    @State private var times: [Int]
    /// The wheel for a time of one's own is out.
    @State private var isExact: Bool
    @State private var beginning = Beginning.nothing
    /// What comes with the card.
    @State private var planned: [RoutineTask] = []
    @State private var showsTasks = false
    @State private var confirmsDelete = false
    /// A double tap makes only one.
    @State private var isCreated = false

    init(routine: DayRoutine?, profile: UUID) {
        original = routine
        self.profile = routine?.profile ?? profile
        let times = RoutinePreset.anyTimes
        _name = State(initialValue: routine?.name ?? "")
        _icon = State(initialValue: AutoIcon(symbol: routine?.symbol, name: routine?.name ?? "", fallback: DayRoutine.symbol))
        _hasTime = State(initialValue: routine?.minutes != nil)
        _minutes = State(initialValue: routine?.minutes ?? times[1])
        _times = State(initialValue: times)
        _isExact = State(initialValue: routine?.minutes.map { !times.contains($0) } ?? false)
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack(path: $path) {
            if original == nil {
                ScrollView { RoutineBeginnings(preset: begin, copy: begin, empty: beginEmpty).padding(16) }
                    .editorPage(title: "New routine", top: Palette.dawnTop)
                    .navigationDestination(for: Step.self) { _ in
                        form.editorPage(title: "New routine", top: Palette.dawnTop, closes: false)
                            .safeAreaInset(edge: .bottom) { createButton }
                    }
            } else {
                form.editorPage(title: "Edit routine", top: Palette.dawnTop, canSave: !trimmed.isEmpty, save: save)
            }
        }
        .onChange(of: name) { icon.update(name: name, fallback: DayRoutine.symbol) }
        .sheet(isPresented: $showsTasks) { RoutineEditor(routine: original?.id ?? RoutineProfile.mainID) }
    }

    // MARK: How it begins

    private func begin(with preset: RoutinePreset) {
        fill(.preset(preset), name: preset.name, symbol: preset.symbol, tasks: preset.makeTasks(), times: preset.usualTimes)
    }

    private func begin(with routine: DayRoutine) {
        fill(.copy(routine.id), name: "\(routine.name) copy", symbol: routine.symbol, tasks: model.data.tasks(in: routine.id), times: RoutinePreset.anyTimes)
    }

    private func beginEmpty() { fill(.nothing, name: "", symbol: nil, tasks: [], times: RoutinePreset.anyTimes) }

    private func fill(_ new: Beginning, name: String, symbol: String?, tasks: [RoutineTask], times: [Int]) {
        if self.name == givenName { self.name = name }
        givenName = name
        icon = AutoIcon(symbol: symbol, name: self.name, fallback: DayRoutine.symbol)
        (beginning, planned, self.times) = (new, tasks, times)
        if !hasTime { minutes = times[times.count - 1] }
        isExact = hasTime && !times.contains(minutes)
        path = [.check]
    }

    private var createButton: some View {
        Button("Create routine") {
            guard !isCreated else { return }
            isCreated = true
            save()
        }
            .buttonStyle(MorphButtonStyle())
            .opacity(trimmed.isEmpty ? 0.4 : 1)
            .disabled(trimmed.isEmpty)
            .animation(.move(0.25), value: trimmed.isEmpty)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .accessibilityIdentifier("save")
    }

    // MARK: The page itself

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(spacing: 14) {
                    EditorHeader(symbol: icon.symbol, tint: .orange, prompt: "Routine name", name: $name) { withAnimation(.move(0.35)) { showsIcons.toggle() } }
                    if showsIcons { IconPicker(name: name, icon: $icon).transition(.settle(reduceMotion)) }
                }
                startTime
                if let original {
                    taskRow(original)
                    if model.data.hasSeveralRoutines(in: original.profile) { deleteButton(original) }
                } else {
                    plan
                }
            }
            .padding(16)
        }
    }

    private var startTime: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Starts at").font(.headline).foregroundStyle(Palette.ink).padding(.horizontal, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: typeSize.isAccessibilitySize ? 2 : 4), spacing: 6) {
                chip(Text("Any time"), on: !hasTime, id: "time any") { (hasTime, isExact) = (false, false) }
                ForEach(Array(times.enumerated()), id: \.offset) { index, time in
                    chip(Text(model.timeText(time)), on: hasTime && !isExact && minutes == time, id: "time \(index + 1)") { (hasTime, isExact, minutes) = (true, false, time) }
                }
                chip(Image(systemName: "clock"), on: hasTime && isExact, id: "time other") { (hasTime, isExact) = (true, true) }.accessibilityLabel("Another time")
            }
            if hasTime, isExact {
                DatePicker("Time", selection: $minutes.time(in: model.calendar), displayedComponents: .hourAndMinute)
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 56)
                    .tile()
                    .transition(.settle(reduceMotion))
            }
            Text(hasTime ? "You get a notification when it starts." : "You start it whenever you like.")
                .font(.footnote).foregroundStyle(Palette.soft).contentTransition(.opacity).padding(.horizontal, 4)
        }
        .sensoryFeedback(.selection, trigger: [hasTime ? minutes : -1, isExact ? 1 : 0])
    }

    private func chip(_ face: some View, on: Bool, id: String, choose: @escaping () -> Void) -> some View {
        Button { withAnimation(.move(0.3)) { choose() } } label: {
            face.font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(on ? Palette.onTick : Palette.ink)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(on ? Palette.tick : Palette.tile, in: CornerShape(corners.button(height: 46)))
                .contentShape(.rect)
        }
        .buttonStyle(.press(0.94))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    /// The tasks that come with the card.
    private var plan: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(planned.isEmpty ? "No tasks yet" : "\(planned.count) \(planned.count == 1 ? "task" : "tasks"), \(planned.reduce(0) { $0 + $1.minutes }) min").font(.headline).foregroundStyle(Palette.ink)
                Spacer(minLength: 8)
                Button { path = [] } label: { Text("Change").font(.body.weight(.semibold)).foregroundStyle(Palette.tick).frame(minHeight: 44).contentShape(.rect) }
                    .buttonStyle(.press(0.94))
                    .padding(.vertical, -10)
                    .accessibilityHint("Goes back to the cards")
            }
            .padding(.horizontal, 4)
            if planned.isEmpty {
                Text("You add them on the Routine page, once it is created.").font(.footnote).foregroundStyle(Palette.soft).padding(.horizontal, 4)
            } else {
                Rows {
                    ForEach(Array(planned.enumerated()), id: \.element.id) { index, task in
                        HStack(spacing: 13) {
                            Badge(symbol: task.symbol, size: 36, fill: task.tint.fill, ink: task.tint.ink)
                            Text(task.name).foregroundStyle(Palette.ink)
                            Spacer(minLength: 8)
                            LengthText(length: task.length)
                        }
                        .padding(.leading, 12)
                        .padding(.trailing, 18)
                        .padding(.vertical, 7)
                        .tile(index, of: planned.count, line: 61)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func taskRow(_ routine: DayRoutine) -> some View {
        Button { showsTasks = true } label: {
            HStack {
                Text("Tasks").foregroundStyle(Palette.ink)
                Spacer()
                Text(model.summary(of: routine.id)).foregroundStyle(Palette.soft)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk).accessibilityHidden(true)
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 56)
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.98))
        .tile()
        .accessibilityIdentifier("routineTasks")
    }

    private func deleteButton(_ routine: DayRoutine) -> some View {
        Button("Delete routine", role: .destructive) { confirmsDelete = true }
            .frame(maxWidth: .infinity, minHeight: 54)
            .tint(.red)
            .tile()
            .confirmationDialog("Delete \(routine.name) and its tasks?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    withAnimation(Motion.behindSheet) { model.removeRoutine(routine.id) }
                    dismiss()
                }
            }
    }

    private func save() {
        // Someone may have started it, or changed it in Obsidian, while this page was open.
        var routine = original.map { model.data.routine($0.id) } ?? DayRoutine(name: trimmed, profile: profile)
        (routine.name, routine.symbol, routine.minutes) = (trimmed, icon.symbol, hasTime ? minutes : nil)
        withAnimation(Motion.behindSheet) {
            model.change { data in
                data.save(routine)
                switch beginning {
                case .nothing: break
                case .preset(let preset): data.add(preset, replacing: false, to: routine.id)
                case .copy(let id): data.copyTasks(from: id, to: routine.id)
                }
            }
        }
        // The light goes there once the page is back in its button.
        if original == nil { model.show(routine.id, after: 0.5) }
        if hasTime { Task { await model.askForNotifications() } }
        dismiss()
    }
}

/// The routines of today's profile. Reached from Settings.
struct DayRoutineList: View {
    @Environment(AppModel.self) private var model
    @State private var editing: DayRoutine?
    @State private var isAdding = false

    var body: some View {
        let profile = model.todaysProfile
        PlainList {
            Section {
                ForEach(model.data.routines(in: profile.id)) { routine in
                    Button { editing = routine } label: { row(routine) }.accessibilityIdentifier("edit \(routine.name)")
                }
                Button("Add a routine", systemImage: "plus") { isAdding = true }.accessibilityIdentifier("addRoutineHere")
            } footer: {
                Text(model.data.usesProfiles ? "These are the routines of \(profile.name). Each profile has its own." : "For the morning, the gym, the evening or anything else. Each routine has its own tasks and start time.")
            }
        }
        .animation(.move(), value: model.data.moreRoutines)
        .navigationTitle("Routines")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { DayRoutineEditor(routine: $0, profile: $0.profile) }
        .sheet(isPresented: $isAdding) { DayRoutineEditor(routine: nil, profile: profile.id) }
    }

    private func row(_ routine: DayRoutine) -> some View {
        HStack(spacing: 14) {
            Badge(symbol: routine.symbol, fill: Tint.orange.fill, ink: Tint.orange.ink)
            VStack(alignment: .leading, spacing: 2) {
                Text(routine.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                Text(model.summary(of: routine.id)).font(.subheadline).foregroundStyle(Palette.soft)
            }
            Spacer(minLength: 0)
            if let minutes = routine.minutes { Text(model.timeText(minutes)).foregroundStyle(Palette.soft) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The way to a second routine, under the tasks of the only one.
struct AddRoutineRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.sheet = .newRoutine } label: {
            HStack(spacing: 14) {
                Badge(symbol: "plus", fill: Tint.orange.fill, ink: Tint.orange.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add another routine").font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                    Text("For the evening, the gym or anything else").font(.subheadline).foregroundStyle(Palette.soft)
                }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .padding(14)
            .onCard()
        }
        .buttonStyle(.press)
        .opensPage("newRoutine")
        .accessibilityIdentifier("addRoutine")
    }
}
