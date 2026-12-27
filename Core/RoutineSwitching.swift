import Foundation

/// Who decides which of several routines the page shows.
public enum RoutineSwitching: String, Codable, CaseIterable, Sendable {
    /// The one that was picked stays.
    case off
    /// An hour before its start time a routine takes the place of the one before it.
    case byTime
    /// The same, with the time it is really started at, as soon as there is a habit.
    case smart
}

/// One time a routine was started, to learn from. Only the first start of a day counts.
public struct RoutineStart: Codable, Equatable, Sendable {
    public var routine: UUID
    /// "2026-12-23"
    public var day: String
    /// In minutes after midnight.
    public var minutes: Int
    public var isWeekend: Bool
    /// The start time the routine had then. With another one it is a new habit, and this no longer counts.
    public var planned: Int?
}

/// The routine someone picked by hand.
public struct RoutinePick: Codable, Equatable, Sendable {
    public var routine: UUID
    public var day: String
    /// The one the app would have shown instead. The pick stays until that changes, because then the time of another one has come.
    public var instead: UUID
}

/// The time around which something usually happens.
public enum Habit {
    /// It takes three times to call it a habit, and older ones than the last seven no longer count.
    public static let needed = 3
    static let kept = 7
    /// Half of them have to be this close, in minutes. Otherwise there is no usual time.
    static let near = 75

    /// Around the clock: from 23:50 to 0:10 it is 20 minutes.
    static func gap(_ a: Int, _ b: Int) -> Int {
        let apart = abs(a - b) % 1440
        return min(apart, 1440 - apart)
    }

    /// The one that lies closest to all the others, so a single late day doesn't move it. `times` are in the order they happened.
    public static func time(of times: [Int]) -> Int? {
        let last = Array(times.suffix(kept))
        guard last.count >= needed else { return nil }
        func distance(_ time: Int) -> Int { last.reduce(0) { $0 + gap(time, $1) } }
        guard let middle = last.min(by: { (distance($0), $0) < (distance($1), $1) }) else { return nil }
        return last.filter { gap($0, middle) <= near }.count * 2 > last.count ? middle : nil
    }
}

extension AppData {
    // MARK: Learning

    /// Starts are kept with every setting, so that Smart knows something when it is chosen.
    mutating func learnStart(of id: UUID, at now: Date, calendar: Calendar) {
        let day = Self.dayKey(now, calendar: calendar)
        guard !routineStarts.contains(where: { $0.routine == id && $0.day == day }) else { return }
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        routineStarts.append(RoutineStart(routine: id, day: day, minutes: (parts.hour ?? 0) * 60 + (parts.minute ?? 0), isWeekend: calendar.isDateInWeekend(now), planned: routine(id).minutes))
        // Enough for both kinds of days.
        let own = routineStarts.indices.filter { routineStarts[$0].routine == id }
        if own.count > 30 { routineStarts.remove(at: own[0]) }
    }

    private func starts(of routine: DayRoutine) -> [RoutineStart] { routineStarts.filter { $0.routine == routine.id && $0.planned == routine.minutes } }

    /// When a routine is usually started on such a day. Until there is enough for weekends alone, all days count.
    public func usualStart(of routine: DayRoutine, isWeekend: Bool) -> Int? {
        let all = starts(of: routine), alike = all.filter { $0.isWeekend == isWeekend }
        return Habit.time(of: (alike.count >= Habit.needed ? alike : all).map(\.minutes))
    }

    /// How many more starts it takes until there can be a habit.
    public func startsMissing(for routine: DayRoutine) -> Int { max(0, Habit.needed - starts(of: routine).count) }

    /// Why a routine is shown when it is. For the page about it.
    public enum SwitchReason: Equatable, Sendable {
        /// It is usually started at this time.
        case habit(Int)
        case planned(Int)
        /// So many more starts until there can be a habit.
        case learning(Int)
        /// It has no time, or none that is always the same. It is shown when nothing else is due.
        case free
        /// It has no tasks on that day.
        case noTasks
    }

    public func switchReason(of routine: DayRoutine, on day: Date, calendar: Calendar) -> SwitchReason {
        if tasks(in: routine.id, on: day, calendar: calendar).isEmpty { return .noTasks }
        if switching == .smart, let usual = usualStart(of: routine, isWeekend: calendar.isDateInWeekend(day)) { return .habit(usual) }
        if let minutes = routine.minutes { return .planned(minutes) }
        let missing = startsMissing(for: routine)
        return switching == .smart && missing > 0 ? .learning(missing) : .free
    }

    /// When a routine comes up on that day, in minutes after midnight. Nil when it has no time to go by.
    public func comesUp(_ routine: DayRoutine, on day: Date, calendar: Calendar) -> Int? {
        guard !tasks(in: routine.id, on: day, calendar: calendar).isEmpty else { return nil }
        return switchTime(of: routine, on: day, calendar: calendar).map { max(0, $0 - Int(Self.ahead) / 60) }
    }

    /// The time that decides when a routine is shown.
    func switchTime(of routine: DayRoutine, on day: Date, calendar: Calendar) -> Int? {
        guard switching == .smart, let usual = usualStart(of: routine, isWeekend: calendar.isDateInWeekend(day)) else { return routine.minutes }
        // Someone who goes to bed late starts the evening after midnight. That is the end of a day, and must not come up at breakfast.
        let isLate = usual < (routine.minutes ?? 0 >= 12 * 60 ? 6 : 3) * 60
        return isLate ? 24 * 60 - 1 : usual
    }

    // MARK: Picking

    /// What the Routine page shows: the one that was picked, for as long as that counts, or else the one that fits the time.
    public func shownRoutine(at now: Date, calendar: Calendar) -> DayRoutine {
        let fitting = routineForNow(at: now, calendar: calendar), all = routines(on: now, calendar: calendar), picked = routinePick.flatMap { pick in all.first { $0.id == pick.routine } }
        // The one that was picked may be gone, or belong to another profile. Nothing goes by the time then, either.
        if switching == .off { return picked ?? all.first { !tasks(in: $0.id, on: now, calendar: calendar).isEmpty } ?? all[0] }
        guard let pick = routinePick, let picked else { return fitting }
        let counts = pick.day == Self.dayKey(now, calendar: calendar) && pick.instead == fitting.id && routineResult(of: picked.id, on: now, calendar: calendar) == nil
        return counts ? picked : fitting
    }

    public mutating func pick(_ routine: UUID, at now: Date, calendar: Calendar) {
        let fitting = routineForNow(at: now, calendar: calendar).id
        routinePick = switching != .off && routine == fitting ? nil : RoutinePick(routine: routine, day: Self.dayKey(now, calendar: calendar), instead: fitting)
    }

    /// Changing the setting never changes the page right away: Off stays with what is there.
    public mutating func setSwitching(_ new: RoutineSwitching, at now: Date, calendar: Calendar) {
        guard new != switching else { return }
        let shown = shownRoutine(at: now, calendar: calendar).id
        switching = new
        routinePick = nil
        if new == .off { pick(shown, at: now, calendar: calendar) }
    }
}
