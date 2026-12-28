import Foundation

/// How long a task really took once: from its start until someone tapped Done, without pauses.
public struct TaskTime: Codable, Equatable, Sendable, Identifiable {
    public var id = UUID()
    public var task: UUID
    /// When it was done.
    public var date: Date
    public var seconds: Int
    /// Someone chose another time for the task after that. It is still there to see, but no longer counts.
    public var isOld: Bool?
}

/// A time that was changed because of that. Shown when the routine is over, and can be taken back.
public struct LearnedTime: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var from: Int
    public var to: Int
}

/// Finds the time that comes up again and again.
public enum UsualTime {
    /// So many have to be alike. Fewer say nothing yet.
    public static let needed = 3
    /// The last ones it looks at. All others are only kept to be seen.
    static let looks = 10
    /// How many are kept for each task.
    public static let kept = 30
    /// Shorter than that was a slip, or the task was skipped.
    static let least = 15
    /// Someone who taps "I did it" this many seconds after the time was up was still at it. Later than that, nobody can know.
    static let late = 300.0

    /// Two times are alike when they are half a minute apart, or a fifth of the longer one.
    static func alike(_ a: Int, _ b: Int) -> Bool { abs(a - b) <= max(30, max(a, b) / 5) }

    /// Those that are alike, and more of them than any others. `times` are in the order they happened. Empty while there are too few.
    static func group(in times: [Int]) -> [Int] {
        let last = Array(times.suffix(looks))
        // With as many of one kind as of another, the newer ones count: habits change.
        let best = last.indices.reversed().map { index in last.filter { alike($0, last[index]) } }.reduce([]) { $1.count > $0.count ? $1 : $0 }
        // A third of all has to be like that, or it is different every time.
        return best.count >= needed && best.count * 3 > last.count ? best.sorted() : []
    }

    /// Nil when nothing comes up again and again. A single long day or a slip changes nothing.
    public static func of(_ times: [Int]) -> Int? {
        let alike = group(in: times)
        // A little above the middle of them, so that the time is enough on most days.
        return alike.isEmpty ? nil : round(alike[alike.count * 3 / 5])
    }

    /// Times a person would choose. A few seconds more than that make no difference.
    static func round(_ seconds: Int) -> Int {
        let step = seconds <= 60 ? 5 : seconds <= 300 ? 30 : 60, slack = step / 6
        return min(RoutineTask.longest, max(RoutineTask.shortest, (seconds - slack + step - 1) / step * step))
    }

    /// Whether it is worth changing. A minute more or less for half an hour is not.
    static func differs(_ new: Int, from old: Int) -> Bool { new != old && abs(new - old) * 10 >= old }
}

extension AppData {
    /// What there is to know about a task, for the page about it.
    public enum Learning: Equatable, Sendable {
        /// So many more times until it can know something.
        case missing(Int)
        /// It usually takes this long.
        case usual(Int)
        /// It is different every time.
        case varies
    }

    /// Every time that was noted for a task, the newest first.
    public func times(of task: UUID) -> [TaskTime] { taskTimes.filter { $0.task == task }.reversed() }

    /// Those that are alike and decide its time.
    public func deciding(for task: UUID) -> Set<UUID> {
        let last = taskTimes.filter { $0.task == task && $0.isOld != true }.suffix(UsualTime.looks), group = UsualTime.group(in: last.map(\.seconds))
        guard let least = group.first, let most = group.last else { return [] }
        return Set(last.filter { (least...most).contains($0.seconds) }.map(\.id))
    }

    /// Tasks with at least one time, in the order of the routines.
    public var timedTasks: [RoutineTask] {
        let ids = Set(taskTimes.map(\.task))
        return tasks.filter { ids.contains($0.id) }
    }

    public mutating func noteTime(of task: UUID, seconds: Int, at now: Date) {
        taskTimes.append(TaskTime(task: task, date: now, seconds: min(RoutineTask.longest, seconds)))
        let all = taskTimes.indices.filter { taskTimes[$0].task == task }
        if all.count > UsualTime.kept { taskTimes.remove(at: all[0]) }
    }

    private func seconds(of task: UUID) -> [Int] { taskTimes.filter { $0.task == task && $0.isOld != true }.map(\.seconds) }

    public func learning(of task: UUID) -> Learning {
        let all = seconds(of: task)
        if let usual = UsualTime.of(all) { return .usual(usual) }
        return all.count < UsualTime.needed ? .missing(UsualTime.needed - all.count) : .varies
    }

    /// The time in the routine stays as it is, whatever it takes.
    public func keepsTime(_ task: UUID) -> Bool { keptTimes.contains(task) }

    public mutating func keepTime(of task: UUID, _ keeps: Bool) {
        keptTimes.removeAll { $0 == task }
        if keeps { keptTimes.append(task) }
    }

    /// Switched off, nothing new is noted. What is there stays until someone deletes it.
    public mutating func setLearning(_ on: Bool) { learnsTimes = on }

    public mutating func deleteTime(_ id: UUID) { taskTimes.removeAll { $0.id == id } }

    /// Of one task, or of all of them. The routine keeps the times it has now.
    public mutating func deleteTimes(of task: UUID? = nil) { taskTimes.removeAll { task == nil || $0.task == task } }

    /// Everything that was learned in the last routine gets its old time again, and keeps it.
    public mutating func undoLearned() {
        for old in learnedTimes {
            if let index = tasks.firstIndex(where: { $0.id == old.id }) { tasks[index].length = old.from }
            keepTime(of: old.id, true)
        }
        learnedTimes = []
    }

    /// Called after every change, with what was there before: notes the times of tasks that were just done, and uses them once the routine is over.
    public mutating func learnTimes(since old: AppData, at now: Date) {
        // What belongs to tasks that are gone goes along, also while it is off.
        if tasks.count < old.tasks.count {
            let ids = Set(tasks.map(\.id))
            taskTimes.removeAll { !ids.contains($0.task) }
            keptTimes.removeAll { !ids.contains($0) }
        }
        // A time that someone chose counts, and what was noted before no longer does. Only this function changes one by itself, further down.
        let before = Dictionary(old.tasks.map { ($0.id, $0.length) }, uniquingKeysWith: { first, _ in first })
        let chosen = Set(tasks.filter { before[$0.id] != nil && before[$0.id] != $0.length }.map(\.id))
        if !chosen.isEmpty { for index in taskTimes.indices where chosen.contains(taskTimes[index].task) { taskTimes[index].isOld = true } }
        guard let run else { return }
        let goesOn = old.run.map { $0.tasks.map(\.id) == Array(run.tasks.map(\.id).prefix($0.tasks.count)) && $0.finished.isSubset(of: run.finished) } ?? false, wasGoing = goesOn && old.run?.isOver == false
        if !run.isOver, !wasGoing { learnedTimes = [] }
        guard learnsTimes else { return }
        var isNew = false
        for task in run.tasks where run.finished.contains(task.id) && !(goesOn && old.run?.finished.contains(task.id) == true) {
            guard let ran = run.ran[task.id], let own = tasks.first(where: { $0.id == task.id }), let over = overtime(of: task.id, in: run, at: now) else { continue }
            let seconds = Int((ran + over).rounded())
            guard seconds >= UsualTime.least, seconds * 20 >= own.length else { continue }
            noteTime(of: task.id, seconds: seconds, at: now)
            isNew = true
        }
        if run.isOver, isNew || wasGoing { useTimes(of: run) }
    }

    /// Between the end of its time and the moment someone said that it is done. None for one that was done in time. Nil when it is too long ago, or the next one goes already.
    private func overtime(of task: UUID, in run: RoutineRun, at now: Date) -> TimeInterval? {
        guard run.current.id == task else { return abs(now.timeIntervalSince(run.startedAt)) < 1 ? 0 : nil }
        let over = now.timeIntervalSince(run.endedAt ?? run.startedAt)
        return (0...UsualTime.late).contains(over) ? over : nil
    }

    private mutating func useTimes(of run: RoutineRun) {
        for task in run.tasks where run.finished.contains(task.id) && !keepsTime(task.id) {
            guard let index = tasks.firstIndex(where: { $0.id == task.id }), let usual = UsualTime.of(seconds(of: task.id)), UsualTime.differs(usual, from: tasks[index].length) else { continue }
            let first = learnedTimes.first { $0.id == task.id }?.from ?? tasks[index].length
            learnedTimes.removeAll { $0.id == task.id }
            tasks[index].length = usual
            if first != usual { learnedTimes.append(LearnedTime(id: task.id, name: tasks[index].name, from: first, to: usual)) }
        }
    }
}
