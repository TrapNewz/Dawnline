import Foundation

/// What the widgets show: how far the routine, today's tasks and the water are.
/// Dawnline is asleep most of the time, so it works out ahead of time what they show from now on, for a whole week.
public struct Rings: Codable, Equatable, Sendable {
    /// What they show from one moment until the next.
    public struct Moment: Codable, Equatable, Sendable {
        public var at: Date
        /// The sun is down.
        public var isDark: Bool
        public var routine: Routine
        public var todo: Count
        /// In millilitres. Nil for someone who doesn't count their water.
        public var water: Count?
    }

    public struct Count: Codable, Equatable, Sendable {
        public var done: Int
        public var all: Int
        public init(done: Int, all: Int) { (self.done, self.all) = (done, all) }
        public var left: Int { max(0, all - done) }
        /// 0 to 1.
        public var part: Double { all > 0 ? min(1, Double(done) / Double(all)) : 0 }
    }

    public struct Routine: Codable, Equatable, Sendable {
        public enum State: Codable, Equatable, Sendable {
            /// Not started yet: how many tasks it has, and how many seconds it takes.
            case waiting(tasks: Int, seconds: Int)
            /// A task or a cooldown, with the number of tasks before it.
            case running(Island.Step, before: Int, of: Int)
            /// The clock stands still, with so many seconds left.
            case paused(Island.Step, before: Int, of: Int, left: Double)
            case done(Int, of: Int)
            /// No tasks today.
            case free
        }

        public var name: String
        public var symbol: String
        public var state: State
        /// The task its button is for.
        public var subject: UUID?
    }

    /// How the app looks, so the widgets can go with it.
    public struct Theme: Codable, Equatable, Sendable {
        public var look: Look
        public var ink: InkTone
        public var linesAtNight: Bool
        public func look(isDark: Bool) -> Look { look == .dawn && linesAtNight && isDark ? .ink : look }
    }

    public var theme: Theme
    public var moments: [Moment]

    /// The same from this moment on.
    public func from(_ now: Date) -> Rings {
        var new = self
        if let index = moments.lastIndex(where: { $0.at <= now }) {
            new.moments.removeFirst(index)
            new.moments[0].at = now
        }
        return new
    }

    /// Whether the widgets already show this. When it was worked out makes no difference, and neither does how far ahead it reaches.
    public func shows(_ new: Rings, at now: Date) -> Bool {
        let mine = from(now), other = new.from(now)
        guard mine.theme == other.theme, let last = mine.moments.last?.at, let end = other.moments.last?.at else { return false }
        // Worked out later, it reaches further. A day more is worth telling them.
        return end < last.addingTimeInterval(26 * 3600) && mine.moments == other.moments.filter { $0.at <= last }
    }

    /// A day like any other, for the page where someone picks a widget.
    public static func example(at now: Date) -> Rings {
        let step = Island.Step(name: "Stretch", symbol: "figure.flexibility", start: now.addingTimeInterval(-48), end: now.addingTimeInterval(252))
        let routine = Routine(name: "Morning", symbol: "sunrise.fill", state: .running(step, before: 2, of: 5))
        return Rings(theme: Theme(look: .living, ink: .white, linesAtNight: false), moments: [Moment(at: now, isDark: true, routine: routine, todo: Count(done: 4, all: 7), water: Count(done: 500, all: 2000))])
    }

    /// How many days ahead.
    static let days = 7
}

extension Rings.Moment {
    /// How much of the routine is done, 0 to 1. Every task is an equal piece of the ring, and the one that runs fills its piece with the time.
    public func part(at now: Date) -> Double {
        switch routine.state {
        case .waiting, .free: return 0
        case .done(let done, let all): return all > 0 ? min(1, Double(done) / Double(all)) : 0
        case .running(let step, let before, let all): return piece(before, all, step, passed: now.timeIntervalSince(step.start))
        case .paused(let step, let before, let all, let left): return piece(before, all, step, passed: step.end.timeIntervalSince(step.start) - left)
        }
    }

    private func piece(_ before: Int, _ all: Int, _ step: Island.Step, passed: TimeInterval) -> Double {
        let length = step.end.timeIntervalSince(step.start), own = step.isRest || length <= 0 ? 0 : min(1, max(0, passed / length))
        return min(1, (Double(before) + own) / Double(max(1, all)))
    }

    /// What the button does. Nil when there is nothing to do.
    public var button: IslandButton? {
        switch routine.state {
        case .waiting: .start
        case .running(let step, _, _): step.isRest ? .next : .done
        case .paused: .resume
        case .done, .free: nil
        }
    }

    /// When the ring has to be drawn again until the next moment, so that it is seen to grow. The clock in it counts by itself.
    public func ticks(until next: Date?) -> [Date] {
        guard case .running(let step, _, let all) = routine.state, !step.isRest else { return [] }
        // A hundredth of the ring, and never so often that iOS would mind.
        let pace = max(20, step.end.timeIntervalSince(step.start) * Double(all) / 100), end = min(step.end, next ?? step.end)
        var ticks: [Date] = [], time = at.addingTimeInterval(pace)
        while time < end.addingTimeInterval(-pace / 2), ticks.count < 60 { ticks.append(time); time += pace }
        return ticks
    }
}

extension AppData {
    /// Everything the widgets need for the coming days.
    public func rings(from now: Date, calendar: Calendar) -> Rings {
        var moments: [Rings.Moment] = [], copy = self
        copy.settle(at: now, calendar: calendar)
        moments.append(copy.ringMoment(at: now, calendar: calendar))
        // A routine that runs goes on by itself: task, cooldown, task.
        var time = now
        while let run = copy.run, !run.isOver, !run.isPaused, run.endsAt > time, moments.count < 80 {
            time = run.endsAt
            copy.settle(at: time, calendar: calendar)
            moments.append(copy.ringMoment(at: time, calendar: calendar))
        }
        let isPaused = copy.run?.isPaused == true
        // After that, everything that happens at a time of the day.
        for next in ringTimes(after: time, calendar: calendar) {
            copy.settle(at: next, calendar: calendar)
            var moment = copy.ringMoment(at: next, calendar: calendar)
            // A pause ends when somebody comes back. Only midnight goes by without them.
            if isPaused, copy.run != nil, let old = moments.last { moment.routine = old.routine }
            if let old = moments.last, (old.isDark, old.routine, old.todo, old.water) == (moment.isDark, moment.routine, moment.todo, moment.water) { continue }
            moments.append(moment)
        }
        return Rings(theme: .init(look: look, ink: inkTone, linesAtNight: linesAtNight), moments: moments)
    }

    /// As it will be by then, if nobody touches anything.
    private mutating func settle(at now: Date, calendar: Calendar) {
        refresh(now: now, calendar: calendar)
        if run?.isOver == true { closeRun(at: now, calendar: calendar) }
    }

    private func ringMoment(at now: Date, calendar: Calendar) -> Rings.Moment {
        let today = todoCount(at: now, calendar: calendar)
        return Rings.Moment(at: now, isDark: Sky.isDark(at: now, calendar: calendar), routine: ringRoutine(at: now, calendar: calendar),
                            todo: .init(done: today.done, all: today.done + today.open.count), water: ringWater(at: now, calendar: calendar))
    }

    private func ringRoutine(at now: Date, calendar: Calendar) -> Rings.Routine {
        if let run, !run.isOver {
            let own = routine(run.routine), island = Island(run), all = run.tasks.count
            let state: Rings.Routine.State = run.isPaused ? .paused(island.now, before: island.before, of: all, left: run.remaining(at: now)) : .running(island.now, before: island.before, of: all)
            return .init(name: own.name, symbol: own.symbol, state: state, subject: run.current.id)
        }
        let own = shownRoutine(at: now, calendar: calendar), tasks = tasks(in: own.id, on: now, calendar: calendar)
        let state: Rings.Routine.State = if let result = routineResult(of: own.id, on: now, calendar: calendar) { .done(result.finished, of: result.total) }
            else if tasks.isEmpty { .free } else { .waiting(tasks: tasks.count, seconds: Int(duration(of: tasks))) }
        return .init(name: own.name, symbol: own.symbol, state: state)
    }

    /// The water task of the day. With several, the one that asks for the most.
    private func ringWater(at now: Date, calendar: Calendar) -> Rings.Count? {
        let goals = routines(on: now, calendar: calendar).flatMap { tasks(in: $0.id, on: now, calendar: calendar) }.compactMap { task -> Int? in
            if case .water(let bottle, let goal) = task.kind { bottle * goal } else { nil }
        }
        return goals.max().flatMap { $0 > 0 ? .init(done: waterML(on: now, calendar: calendar), all: $0) : nil }
    }

    /// Midnight, the sun, and when a routine comes up.
    private func ringTimes(after now: Date, calendar: Calendar) -> [Date] {
        let today = calendar.startOfDay(for: now), place = Place(of: calendar.timeZone, at: now)
        var times: Set<Date> = []
        for offset in 0..<Rings.days {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            times.insert(day)
            if case .normal(let rise, let set) = SunDay(on: day, at: place, calendar: calendar) { times.formUnion([rise, set]) }
            for routine in routines(on: day, calendar: calendar) {
                guard let minutes = comesUp(routine, on: day, calendar: calendar) else { continue }
                if let time = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day) { times.insert(time) }
            }
        }
        return times.filter { $0 > now }.sorted()
    }
}
