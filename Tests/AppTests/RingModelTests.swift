import DawnlineCore
import Foundation
import Testing
@testable import Dawnline

@MainActor @Suite(.serialized) struct RingModelTests {
    private func model() -> AppModel {
        var data = AppData(tasks: [RoutineTask(name: "Shower", symbol: "shower.fill", minutes: 10), RoutineTask(name: "Get dressed", symbol: "tshirt.fill", minutes: 5)])
        data.hasSeenIntro = true
        data.running.cooldown = 60
        return AppModel(data: data, reminders: SampleReminders())
    }

    /// The place both programs may see, for real.
    @Test func whatIsWrittenIsFound() {
        let rings = Rings.example(at: .now)
        RingStore.write(rings)
        #expect(RingStore.read()?.moments.first?.routine == rings.moments[0].routine)
        RingStore.confirm()
        #expect(RingStore.isConfirmed)
    }

    /// The way iOS runs the button of a widget: without opening the app. Right after it, the widget is drawn, so the news has to be there by then.
    @Test func itsButtonsAreFollowedAtOnce() async {
        let model = model()
        model.rings = RingKeeper()
        await model.press(.start, on: nil)
        #expect(model.run?.current.name == "Shower")
        var now = RingStore.read()?.moments.first
        #expect(now?.button == .done && now?.routine.subject == model.run?.current.id)
        await model.press(.done, on: now?.routine.subject)
        now = RingStore.read()?.moments.first
        #expect(now?.button == .next && now?.part(at: .now) == 0.5)
        await model.press(.next, on: now?.routine.subject)
        await model.press(.done, on: model.run?.current.id)
        now = RingStore.read()?.moments.first
        #expect(now?.routine.state == .done(2, of: 2) && now?.button == nil)
    }

    /// A tap on Start while one runs already, such as on a widget that is a moment behind.
    @Test func startingTwiceChangesNothing() async {
        let model = model()
        await model.press(.start, on: nil)
        let first = model.run?.startedAt
        await model.press(.start, on: nil)
        #expect(model.run?.startedAt == first)
    }

    @Test func aChangeIsToldAMomentLater() async throws {
        let model = model()
        model.rings = RingKeeper()
        model.saveTodo(TodoItem(title: "Water the plants", due: Calendar.current.startOfDay(for: .now)))
        for _ in 0..<40 where RingStore.read()?.moments.first?.todo.left != 1 { try await Task.sleep(for: .milliseconds(100)) }
        #expect(RingStore.read()?.moments.first?.todo == .init(done: 0, all: 1))
    }
}
