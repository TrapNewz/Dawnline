import Foundation
import Testing
@testable import DawnlineCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Toronto")!
    return c
}()

/// December 2026. The 1st is a Tuesday, the 5th a Saturday.
private func at(_ hour: Int, _ minute: Int = 0, day: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))! }

private let main = RoutineProfile.mainID

/// A morning at 7:00, a gym without a start time, and an evening at 21:00.
private func sample(_ switching: RoutineSwitching = .smart) -> (data: AppData, gym: UUID, evening: UUID) {
    var data = AppData(tasks: [RoutineTask(name: "Stretch", symbol: "s", minutes: 5)])
    data.morning = MorningSettings(minutes: 7 * 60, reminds: true)
    data.switching = switching
    let evening = DayRoutine(name: "Evening", minutes: 21 * 60), gym = DayRoutine(name: "Gym")
    for routine in [evening, gym] {
        data.save(routine)
        var task = RoutineTask(name: "Task of \(routine.name)", symbol: "s", minutes: 5)
        task.profileID = routine.id
        data.tasks.append(task)
    }
    return (data, gym.id, evening.id)
}

@Suite struct RoutineSwitchingTests {
    private func shown(_ data: AppData, _ date: Date) -> UUID { data.shownRoutine(at: date, calendar: calendar).id }
    private func done(_ data: inout AppData, _ id: UUID, at now: Date) { data.routineResults.append(data.finishedForToday(id, at: now, calendar: calendar)) }
    private func start(_ data: inout AppData, _ id: UUID, _ dates: Date...) { for date in dates { data.noteStart(of: id, at: date, calendar: calendar) } }

    @Test func aHabitTakesThreeTimes() {
        #expect(Habit.time(of: []) == nil && Habit.time(of: [1000, 1005]) == nil)
        #expect(Habit.time(of: [1000, 1005, 1010]) == 1005)
        #expect(Habit.time(of: [1000, 1005, 1010, 400, 1005]) == 1005, "one odd day changes nothing")
        #expect(Habit.time(of: [1000, 300, 700, 60]) == nil, "always at another time is no habit")
        #expect(Habit.time(of: [1430, 5, 1435]) == 1435, "midnight lies between them")
        #expect(Habit.time(of: [400, 400, 400] + [Int](repeating: 900, count: 7)) == 900, "only the last seven count")
    }

    @Test func smartLearnsARoutineWithoutAStartTime() {
        var (data, gym, _) = sample()
        #expect(shown(data, at(16, 30, day: 4)) == main, "nothing is known yet")
        start(&data, gym, at(17, 0, day: 1), at(17, 20, day: 2))
        #expect(data.startsMissing(for: data.routine(gym)) == 1 && shown(data, at(16, 30, day: 4)) == main)
        start(&data, gym, at(17, 10, day: 3))
        #expect(data.startsMissing(for: data.routine(gym)) == 0 && data.usualStart(of: data.routine(gym), isWeekend: false) == 17 * 60 + 10)
        #expect(shown(data, at(16, 0, day: 4)) == main)
        #expect(shown(data, at(16, 30, day: 4)) == gym, "ready before it usually starts")
        #expect(shown(data, at(20, 15, day: 4)) != gym, "and then the evening")
        data.switching = .byTime
        #expect(shown(data, at(16, 30, day: 4)) == main, "only Smart uses it")
    }

    @Test func smartFollowsWhatReallyHappens() {
        var (data, _, evening) = sample()
        start(&data, evening, at(18, 30, day: 1), at(18, 40, day: 2), at(18, 35, day: 3))
        #expect(shown(data, at(17, 45, day: 4)) == evening, "planned for 21:00, but it is always started earlier")
        data.moreRoutines[data.moreRoutines.firstIndex { $0.id == evening }!].minutes = 22 * 60
        #expect(shown(data, at(17, 45, day: 4)) == main, "a new start time comes before an old habit")
    }

    @Test func weekendsAreTheirOwn() {
        var (data, gym, _) = sample()
        start(&data, gym, at(17, day: 1), at(17, day: 2), at(17, day: 3))
        #expect(data.usualStart(of: data.routine(gym), isWeekend: true) == 17 * 60, "until weekends are known, every day counts")
        start(&data, gym, at(10, day: 5), at(10, day: 6), at(10, day: 12))
        #expect(data.usualStart(of: data.routine(gym), isWeekend: true) == 10 * 60 && data.usualStart(of: data.routine(gym), isWeekend: false) == 17 * 60)
        #expect(shown(data, at(9, 30, day: 13)) == gym && shown(data, at(9, 30, day: 14)) == main)
    }

    @Test func anEveningAfterMidnightDoesNotComeUpAtBreakfast() {
        var (data, _, evening) = sample()
        start(&data, evening, at(0, 30, day: 2), at(0, 40, day: 3), at(0, 20, day: 4))
        #expect(data.usualStart(of: data.routine(evening), isWeekend: false) == 30)
        done(&data, main, at: at(7, 30, day: 8))
        #expect(shown(data, at(8, day: 8)) != evening && shown(data, at(23, 10, day: 8)) == evening)
        #expect(data.comesUp(data.routine(evening), on: at(8, day: 8), calendar: calendar) == 22 * 60 + 59)
        // Someone who bakes bread gets up that early.
        var early = AppData(tasks: [RoutineTask(name: "Knead", symbol: "s", minutes: 5)])
        early.switching = .smart
        for day in 1...3 { early.noteStart(of: main, at: at(3, 30, day: day), calendar: calendar) }
        #expect(early.comesUp(early.routine(main), on: at(3, day: 4), calendar: calendar) == 150)
    }

    @Test func withOffNothingGoesByTheTime() {
        var (data, gym, evening) = sample(.byTime)
        data.setSwitching(.off, at: at(17, day: 1), calendar: calendar)
        data.pick(gym, at: at(17, day: 1), calendar: calendar)
        data.removeRoutine(gym)
        #expect(shown(data, at(8, day: 2)) == main && shown(data, at(21, day: 2)) == main, "the one that was picked is gone, and the evening still doesn't push in")
        #expect(data.routineForNow(at: at(21, day: 2), calendar: calendar).id == evening, "what starts by itself still goes by the time")
    }

    @Test func aProfileTakesItsHabitsAlong() {
        var (data, _, _) = sample()
        let work = RoutineProfile(name: "Work")
        data.save(work)
        start(&data, work.id, at(9, day: 1))
        data.removeProfile(work.id)
        #expect(data.routineStarts.isEmpty)
    }

    @Test func onlyTheFirstStartOfADayCounts() {
        var (data, gym, _) = sample()
        start(&data, gym, at(17, day: 1), at(22, day: 1))
        #expect(data.routineStarts.map(\.minutes) == [17 * 60])
        for day in 2...31 { start(&data, gym, at(17, day: day)) }
        for hour in 1...8 { start(&data, gym, calendar.date(byAdding: .day, value: 31 + hour, to: at(17, day: 1))!) }
        #expect(data.routineStarts.count == 30, "it doesn't grow for ever")
    }

    @Test(arguments: [RoutineSwitching.byTime, .smart]) func aPickStaysUntilTheNextOnesTime(switching: RoutineSwitching) {
        var (data, gym, evening) = sample(switching)
        data.pick(gym, at: at(8, day: 2), calendar: calendar)
        #expect(shown(data, at(8, 1, day: 2)) == gym && shown(data, at(19, 59, day: 2)) == gym, "also hours later")
        #expect(shown(data, at(20, day: 2)) == evening, "its time has come")
        #expect(shown(data, at(8, day: 3)) == main, "a new day begins anew")
        data.pick(gym, at: at(8, day: 4), calendar: calendar)
        done(&data, gym, at: at(9, day: 4))
        #expect(shown(data, at(9, 5, day: 4)) == main, "it is done, and the morning is not")
        data.pick(main, at: at(9, 5, day: 4), calendar: calendar)
        #expect(data.routinePick == nil, "that one is shown anyway")
    }

    @Test func offStaysWithWhatWasPicked() {
        var (data, gym, evening) = sample(.byTime)
        data.setSwitching(.off, at: at(20, 30, day: 1), calendar: calendar)
        #expect(shown(data, at(20, 30, day: 1)) == evening && shown(data, at(8, day: 2)) == evening, "nothing moves by itself")
        data.pick(gym, at: at(8, day: 2), calendar: calendar)
        done(&data, gym, at: at(9, day: 2))
        #expect(shown(data, at(9, day: 2)) == gym && shown(data, at(21, day: 9)) == gym)
        data.setSwitching(.smart, at: at(21, day: 9), calendar: calendar)
        #expect(shown(data, at(21, day: 9)) == evening)
        data.setSwitching(.off, at: at(21, day: 9), calendar: calendar)
        data.removeRoutine(evening)
        #expect([main, gym].contains(shown(data, at(21, day: 9))), "one that is gone can't be shown")
    }

    @Test func itIsKeptAndOldFilesStillOpen() throws {
        var (data, gym, _) = sample()
        start(&data, gym, at(17, day: 1))
        data.pick(gym, at: at(8, day: 2), calendar: calendar)
        let file = try JSONEncoder().encode(data)
        #expect(try JSONDecoder().decode(AppData.self, from: file) == data)
        var json = try #require(try JSONSerialization.jsonObject(with: file) as? [String: Any])
        for key in ["switching", "routinePick", "routineStarts"] { json[key] = nil }
        let old = try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.switching == .byTime && old.routinePick == nil && old.routineStarts.isEmpty)
        json["switching"] = "something new"
        #expect(try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: json)).switching == .byTime)
    }
}
