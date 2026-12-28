import Foundation
import Testing
@testable import DawnlineCore

private let start = Date(timeIntervalSince1970: 1_800_000_000)

/// Shower for 10 minutes and breakfast for 12, with a minute between them.
private func sample(learns: Bool = true) -> AppData {
    var data = AppData(tasks: [RoutineTask(name: "Shower", symbol: "shower.fill", minutes: 10), RoutineTask(name: "Breakfast", symbol: "fork.knife", minutes: 12)])
    data.running.cooldown = 60
    data.setLearning(learns)
    return data
}

/// What the app does with every change.
private func change(_ data: inout AppData, at now: Date, _ edit: (inout AppData) -> Void) {
    let old = data
    edit(&data)
    data.learnTimes(since: old, at: now)
}

/// The whole routine once, on another day each time. Nil stands for a task that is skipped.
private func routine(_ data: inout AppData, day: Int, _ first: Double?, _ second: Double? = 720) {
    var now = start.addingTimeInterval(Double(day) * 86_400)
    change(&data, at: now) { $0.run = RoutineRun(tasks: $0.tasks, cooldown: 60, now: now) }
    for (index, took) in [first, second].enumerated() {
        let id = data.tasks[index].id
        now += took ?? 1
        change(&data, at: now) { if took == nil { $0.run?.startNext(after: id, at: now) } else { $0.run?.markDone(id, at: now) } }
        if data.run?.isResting == true { now += 5; change(&data, at: now) { $0.run?.startNext(after: id, at: now) } }
    }
    #expect(data.run?.isOver == true)
    change(&data, at: now) { $0.run = nil }
}

@Suite struct LearnedTimeTests {
    @Test func whatIsAlwaysTheSame() {
        #expect(UsualTime.of([300, 300]) == nil, "twice says nothing yet")
        #expect(UsualTime.of([300, 300, 300]) == 300)
        #expect(UsualTime.of([300, 300, 360, 1200, 300]) == 300, "the long one stands alone")
        #expect(UsualTime.of([290, 310, 305, 298]) == 300, "similar is enough")
        #expect(UsualTime.of([300, 900, 1800, 60]) == nil, "never the same")
        #expect(UsualTime.of([300, 600, 1500, 310, 2400, 615, 305]) == 300, "the biggest group")
        #expect(UsualTime.of([600, 600, 600, 600, 300, 300, 300, 300]) == 300, "as often each, so the newer habit counts")
        #expect(UsualTime.of(Array(repeating: 600, count: 20) + Array(repeating: 300, count: 10)) == 300, "only the last ten")
        #expect(UsualTime.of([]) == nil)
    }

    @Test func timesAPersonWouldChoose() {
        #expect(UsualTime.round(303) == 300 && UsualTime.round(312) == 360 && UsualTime.round(41) == 45 && UsualTime.round(95) == 90 && UsualTime.round(100) == 120)
        #expect(UsualTime.round(1) == RoutineTask.shortest && UsualTime.round(99_999) == RoutineTask.longest)
        #expect(UsualTime.differs(300, from: 600) && !UsualTime.differs(1740, from: 1800) && !UsualTime.differs(300, from: 300))
    }

    /// The owner's example: done after 5 minutes, with 5 left on the clock.
    @Test func itTakesTheTimeItReallyNeeds() {
        var data = sample()
        for day in 1...2 { routine(&data, day: day, 300) }
        #expect(data.tasks[0].length == 600 && data.learning(of: data.tasks[0].id) == .missing(1) && data.learnedTimes.isEmpty)
        routine(&data, day: 3, 302)
        #expect(data.tasks[0].length == 300 && data.tasks[1].length == 720, "only the one that takes less")
        #expect(data.learnedTimes == [LearnedTime(id: data.tasks[0].id, name: "Shower", from: 600, to: 300)])
        #expect(data.times(of: data.tasks[0].id).map(\.seconds) == [302, 300, 300] && data.learning(of: data.tasks[0].id) == .usual(300))
        // The next one has nothing new to say.
        routine(&data, day: 4, 300)
        #expect(data.learnedTimes.isEmpty && data.tasks[0].length == 300 && data.times(of: data.tasks[0].id).count == 4)
    }

    @Test func aPauseDoesNotCount() {
        var data = sample(), now = start
        change(&data, at: now) { $0.run = RoutineRun(tasks: $0.tasks, cooldown: 60, now: now) }
        change(&data, at: now + 100) { $0.run?.pause(at: now + 100) }
        change(&data, at: now + 2000) { $0.run?.resume(at: now + 2000) }
        now += 2050
        let id = data.tasks[0].id
        change(&data, at: now) { $0.run?.markDone(id, at: now) }
        #expect(data.times(of: id).map(\.seconds) == [150])
        #expect(data.times(of: id).first?.date == now)
    }

    /// "I did it" half a minute after the time was up: it took longer than planned.
    @Test func itCanGetLongerAgain() {
        var data = sample()
        for day in 1...3 {
            let now = start.addingTimeInterval(Double(day) * 86_400), id = data.tasks[0].id
            change(&data, at: now) { $0.run = RoutineRun(tasks: $0.tasks, cooldown: 240, now: now) }
            change(&data, at: now + 601) { $0.run?.catchUp(to: now + 601) }
            #expect(data.run?.timeUp == id && data.times(of: id).count == day - 1, "nobody said that it is done")
            change(&data, at: now + 780) { $0.run?.markDone(id, at: now + 780) }
            #expect(data.times(of: id).first?.seconds == 780)
            change(&data, at: now + 5000) { $0.run?.catchUp(to: now + 5000) }
            change(&data, at: now + 5000) { $0.run = nil }
        }
        #expect(data.tasks[0].length == 780)
    }

    @Test func theLastTaskSaidHoursLater() {
        var data = sample(), now = start
        data.tasks.removeLast()
        change(&data, at: now) { $0.run = RoutineRun(tasks: $0.tasks, now: now) }
        now += 9000
        change(&data, at: now) { $0.run?.catchUp(to: now) }
        let id = data.tasks[0].id
        change(&data, at: now) { $0.run?.markDone(id, at: now) }
        #expect(data.times(of: id).isEmpty, "nobody can know how long it really was")
    }

    /// Without cooldowns the next one starts at once.
    @Test func withoutCooldowns() {
        var data = sample(), now = start
        let (shower, breakfast) = (data.tasks[0].id, data.tasks[1].id)
        change(&data, at: now) { $0.run = RoutineRun(tasks: $0.tasks, now: now) }
        now += 300
        change(&data, at: now) { $0.run?.markDone(shower, at: now) }
        #expect(data.run?.current.id == breakfast && data.times(of: shower).map(\.seconds) == [300])
        // A tap on the Lock Screen that comes when the next one goes already.
        now = start + 86_400
        change(&data, at: now) { $0.run = RoutineRun(tasks: $0.tasks, now: now) }
        change(&data, at: now + 660) { $0.run?.markDone(shower, at: now + 660) }
        #expect(data.run?.finished == [shower] && data.times(of: shower).count == 1)
    }

    /// The app was closed when the time ran out, so the tap is the first thing it hears of that.
    @Test func theFirstTapAfterTheAppWasClosed() {
        var data = sample()
        let id = data.tasks[0].id
        change(&data, at: start) { $0.run = RoutineRun(tasks: $0.tasks, cooldown: 60, now: start) }
        change(&data, at: start + 630) { $0.run?.markDone(id, at: start + 630) }
        #expect(data.times(of: id).map(\.seconds) == [630])
    }

    @Test func slipsAndSkippedOnes() {
        var data = sample()
        for day in 1...5 { routine(&data, day: day, day % 2 == 0 ? 3 : nil) }
        #expect(data.times(of: data.tasks[0].id).isEmpty && data.tasks[0].length == 600)
        #expect(data.times(of: data.tasks[1].id).count == 5)
    }

    @Test func undoAndKeep() {
        var data = sample()
        for day in 1...3 { routine(&data, day: day, 300) }
        change(&data, at: start) { $0.undoLearned() }
        let id = data.tasks[0].id
        #expect(data.tasks[0].length == 600 && data.keepsTime(id) && data.learnedTimes.isEmpty)
        for day in 4...8 { routine(&data, day: day, 300) }
        #expect(data.tasks[0].length == 600 && data.times(of: id).count == 8, "it is noted, but the time stays")
        change(&data, at: start) { $0.keepTime(of: id, false) }
        routine(&data, day: 9, 300)
        #expect(data.tasks[0].length == 300)
    }

    @Test func aTimeSomeoneChose() {
        var data = sample()
        for day in 1...3 { routine(&data, day: day, 300) }
        change(&data, at: start) { $0.tasks[0].length = 900 }
        let id = data.tasks[0].id
        #expect(data.times(of: id).count == 3 && data.learning(of: id) == .missing(3))
        for day in 4...5 { routine(&data, day: day, 300) }
        #expect(data.tasks[0].length == 900)
        routine(&data, day: 6, 300)
        #expect(data.tasks[0].length == 300 && data.times(of: id).count == 6)
    }

    @Test func deleting() {
        var data = sample()
        for day in 1...4 { routine(&data, day: day, 300) }
        let (shower, breakfast) = (data.tasks[0].id, data.tasks[1].id)
        data.deleteTime(data.times(of: shower)[0].id)
        #expect(data.times(of: shower).count == 3 && data.times(of: breakfast).count == 4)
        data.deleteTimes(of: shower)
        #expect(data.times(of: shower).isEmpty && data.times(of: breakfast).count == 4 && data.tasks[0].length == 300, "the routine keeps what it has")
        data.deleteTimes()
        #expect(data.times(of: breakfast).isEmpty)
        // A task that goes takes its times along.
        routine(&data, day: 5, 300)
        change(&data, at: start) { $0.tasks.removeFirst() }
        #expect(data.times(of: shower).isEmpty && data.times(of: breakfast).count == 1)
    }

    @Test func thoseThatDecide() {
        var data = sample()
        let id = data.tasks[0].id
        #expect(data.timedTasks.isEmpty && data.deciding(for: id).isEmpty)
        for (day, seconds) in [300, 310, 1200, 295].enumerated() { data.noteTime(of: id, seconds: seconds, at: start + Double(day)) }
        #expect(data.times(of: id).filter { data.deciding(for: id).contains($0.id) }.map(\.seconds) == [295, 310, 300])
        #expect(data.timedTasks.map(\.id) == [id])
    }

    @Test func itIsOffUntilSomeoneWantsIt() {
        var data = sample(learns: false)
        #expect(!AppData().learnsTimes)
        for day in 1...5 { routine(&data, day: day, 300) }
        #expect(data.times(of: data.tasks[0].id).isEmpty && data.tasks[0].length == 600)
        data.setLearning(true)
        for day in 6...7 { routine(&data, day: day, 300) }
        data.setLearning(false)
        routine(&data, day: 8, 300)
        #expect(data.times(of: data.tasks[0].id).count == 2, "off, nothing new is noted, and nothing is lost")
    }

    @Test func onlySoManyAreKept() {
        var data = sample()
        for day in 1...40 { routine(&data, day: day, 300) }
        #expect(data.times(of: data.tasks[0].id).count == UsualTime.kept)
    }

    @Test func itIsSavedAndOldFilesStillOpen() throws {
        var data = sample()
        for day in 1...3 { routine(&data, day: day, 300) }
        let bytes = try JSONEncoder().encode(data)
        #expect(try JSONDecoder().decode(AppData.self, from: bytes) == data)
        var old = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        for key in ["learnsTimes", "taskTimes", "keptTimes", "learnedTimes"] { old[key] = nil }
        #expect(try !JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: old)).learnsTimes)
    }
}
