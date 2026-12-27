import Foundation
import Testing
@testable import DawnlineCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Toronto")!
    return c
}()

/// December 2026. The 1st is a Tuesday.
private func at(_ hour: Int, _ minute: Int = 0, _ second: Int = 0, day: Int = 1) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))! }

/// Shower for 10 minutes and breakfast for 5, with a minute between them. At 7:00.
private func sample() -> AppData {
    var data = AppData(tasks: [RoutineTask(name: "Shower", symbol: "shower.fill", minutes: 10), RoutineTask(name: "Breakfast", symbol: "fork.knife", minutes: 5)])
    data.running.cooldown = 60
    data.morning = MorningSettings(minutes: 7 * 60, reminds: true)
    return data
}

private func running(at start: Date) -> AppData {
    var data = sample()
    data.run = RoutineRun(tasks: data.tasks, cooldown: 60, now: start)
    data.noteStart(of: RoutineProfile.mainID, at: start, calendar: calendar)
    return data
}

private extension Rings {
    func moment(at now: Date) -> Moment { moments.last { $0.at <= now }! }
}

@Suite struct RingTests {
    @Test func nothingRunsYet() {
        let rings = sample().rings(from: at(6, 30), calendar: calendar), now = rings.moments[0]
        #expect(now.routine.state == .waiting(tasks: 2, seconds: 16 * 60) && now.routine.name == "Morning")
        #expect(now.button == .start && now.part(at: at(6, 40)) == 0)
        #expect(now.water == nil && now.todo == .init(done: 0, all: 0) && now.todo.part == 0)
        #expect(now.isDark && !rings.moment(at: at(12)).isDark && rings.moment(at: at(20)).isDark, "it goes with the sun")
    }

    @Test func aRoutineGoesOnByItself() {
        let data = running(at: at(7)), rings = data.rings(from: at(7, 5), calendar: calendar)
        #expect(rings.moments.prefix(4).map(\.at) == [at(7, 5), at(7, 10), at(7, 11), at(7, 16)])
        let shower = rings.moments[0], rest = rings.moments[1], breakfast = rings.moments[2], after = rings.moments[3]
        // Half of the first of two tasks.
        #expect(abs(shower.part(at: at(7, 5)) - 0.25) < 0.001 && shower.button == .done && shower.routine.subject == data.tasks[0].id)
        #expect(rest.part(at: at(7, 10, 30)) == 0.5 && rest.button == .next, "a cooldown fills nothing")
        #expect(abs(breakfast.part(at: at(7, 13, 30)) - 0.75) < 0.001 && breakfast.part(at: at(9)) == 1)
        // Nobody said that anything was done.
        #expect(after.routine.state == .waiting(tasks: 2, seconds: 16 * 60))
    }

    @Test func theRingGrowsAlongTheWay() {
        let rings = running(at: at(7)).rings(from: at(7), calendar: calendar), ticks = rings.moments[0].ticks(until: rings.moments[1].at)
        #expect(ticks.count > 20 && ticks.count <= 60 && ticks == ticks.sorted() && ticks.first! >= at(7, 0, 20) && ticks.last! < at(7, 10))
        let parts = ticks.map { rings.moments[0].part(at: $0) }
        #expect(zip(parts, parts.dropFirst()).allSatisfy { $0 < $1 && $1 - $0 < 0.03 }, "no jumps")
        #expect(rings.moments[1].ticks(until: nil).isEmpty)
        // Three hours for one task are still not too many.
        var long = AppData(tasks: [RoutineTask(name: "Hike", symbol: "s", minutes: 180)])
        long.run = RoutineRun(tasks: long.tasks, now: at(9))
        #expect((1...60).contains(long.rings(from: at(9), calendar: calendar).moments[0].ticks(until: nil).count))
    }

    @Test func aPauseStandsStill() {
        var data = running(at: at(7))
        data.run?.pause(at: at(7, 5))
        let rings = data.rings(from: at(7, 8), calendar: calendar), now = rings.moments[0]
        #expect(now.button == .resume && now.part(at: at(7, 8)) == 0.25 && now.part(at: at(8)) == 0.25)
        #expect(rings.moment(at: at(11)).routine == now.routine, "the sun changes, the pause does not")
        #expect(rings.moment(at: at(6, day: 2)).button == .start, "the next day begins anew")
    }

    @Test func aRoutineThatIsDone() {
        var data = running(at: at(7))
        let ids = data.tasks.map(\.id)
        data.run?.markDone(ids[0], at: at(7, 4))
        data.run?.startNext(after: ids[0], at: at(7, 4, 10))
        data.run?.markDone(ids[1], at: at(7, 8))
        #expect(data.run?.isOver == true)
        let rings = data.rings(from: at(7, 8, 1), calendar: calendar), now = rings.moments[0]
        #expect(now.routine.state == .done(2, of: 2) && now.button == nil && now.part(at: at(8)) == 1)
        #expect(rings.moment(at: at(23, 59)).routine.state == .done(2, of: 2))
        #expect(rings.moment(at: at(0, 1, day: 2)).routine.state == .waiting(tasks: 2, seconds: 16 * 60))
    }

    @Test func theEveningComesUp() {
        var data = sample()
        let evening = DayRoutine(name: "Evening", minutes: 21 * 60)
        data.save(evening)
        var tea = RoutineTask(name: "Tea", symbol: "cup.and.saucer.fill", minutes: 5)
        tea.profileID = evening.id
        data.tasks.append(tea)
        let rings = data.rings(from: at(9), calendar: calendar)
        #expect(rings.moments[0].routine.name == "Morning" && rings.moment(at: at(19, 59)).routine.name == "Morning")
        #expect(rings.moment(at: at(20)).routine.name == "Evening" && rings.moment(at: at(9, day: 5)).routine.name == "Morning" && rings.moment(at: at(20, day: 5)).routine.name == "Evening")
    }

    @Test func toDosOfTheDay() {
        var data = sample()
        let today = calendar.startOfDay(for: at(9)), tomorrow = calendar.startOfDay(for: at(9, day: 2))
        var done = TodoItem(title: "Plants", due: today)
        done.setDone(true, at: at(8))
        data.todos = [TodoItem(title: "Dentist", due: today), TodoItem(title: "Parcel"), done, TodoItem(title: "Train", due: tomorrow)]
        let rings = data.rings(from: at(9), calendar: calendar)
        #expect(rings.moments[0].todo == .init(done: 1, all: 3) && rings.moments[0].todo.left == 2)
        // What was not done moves on, the one for tomorrow joins it, and the tick of yesterday no longer counts.
        #expect(rings.moment(at: at(0, 0, day: 2)).todo == .init(done: 0, all: 3))
        // The same number as in the Dynamic Island.
        data.live = LiveSettings(showsLeft: true)
        #expect(data.island(at: at(9), calendar: calendar)?.kind == .left(2, done: 1))
    }

    @Test func water() {
        var data = sample()
        data.tasks.append(RoutineTask(name: "Drink", symbol: "drop.fill", minutes: 2, kind: .water(bottleML: 500, goal: 4)))
        data.setWater(ml: 500, on: at(9), calendar: calendar)
        let rings = data.rings(from: at(9), calendar: calendar)
        #expect(rings.moments[0].water == .init(done: 500, all: 2000) && rings.moments[0].water?.part == 0.25)
        #expect(rings.moment(at: at(1, day: 2)).water == .init(done: 0, all: 2000), "every day begins with an empty glass")
        data.setWater(ml: 3000, on: at(9), calendar: calendar)
        #expect(data.rings(from: at(9), calendar: calendar).moments[0].water?.part == 1)
    }

    @Test func aWholeWeekWithoutTheApp() throws {
        let rings = sample().rings(from: at(9), calendar: calendar)
        #expect(rings.moments.map(\.at) == rings.moments.map(\.at).sorted() && Set(rings.moments.map(\.at)).count == rings.moments.count)
        #expect(rings.moments.last!.at > at(12, day: 7) && rings.moments.count < 40)
        let bytes = try JSONEncoder().encode(rings)
        #expect(bytes.count < 12_000, "\(bytes.count)")
        #expect(try JSONDecoder().decode(Rings.self, from: bytes) == rings)
        // Nothing at all is fine, too.
        #expect(AppData().rings(from: at(9), calendar: calendar).moments[0].routine.state == .free)
    }

    @Test func theyAreOnlyToldWhatIsNew() {
        var data = running(at: at(7))
        let old = data.rings(from: at(7, 1), calendar: calendar)
        #expect(old.shows(data.rings(from: at(7, 2), calendar: calendar), at: at(7, 2)) && old.shows(old, at: at(7, 12)))
        #expect(old.from(at(7, 12)).moments[0].at == at(7, 12) && old.from(at(7, 12)).moments[0].routine == old.moments[2].routine)
        #expect(!old.shows(data.rings(from: at(9, day: 3), calendar: calendar), at: at(9, day: 3)), "they need more days")
        data.look = .living
        #expect(!old.shows(data.rings(from: at(7, 2), calendar: calendar), at: at(7, 2)))
        data = running(at: at(7))
        data.run?.markDone(data.tasks[0].id, at: at(7, 3))
        #expect(!old.shows(data.rings(from: at(7, 3), calendar: calendar), at: at(7, 3)))
    }

    @Test func theyGoWithTheTheme() {
        var data = sample()
        #expect(data.rings(from: at(9), calendar: calendar).theme.look(isDark: true) == .dawn)
        data.linesAtNight = true
        let theme = data.rings(from: at(9), calendar: calendar).theme
        #expect(theme.look(isDark: true) == .ink && theme.look(isDark: false) == .dawn)
    }
}
