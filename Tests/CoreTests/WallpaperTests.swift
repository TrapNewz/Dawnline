import Foundation
import Testing
@testable import DawnlineCore

struct WallpaperTests {
    private let start = Date(timeIntervalSinceReferenceDate: 300 * 2_000_000)

    @Test func changesEveryFiveMinutes() {
        let first = Wallpaper.at(start)
        #expect(Wallpaper.at(start.addingTimeInterval(299)) == first)
        #expect(Wallpaper.at(start.addingTimeInterval(300)) == first.next)
        #expect(Wallpaper.at(start.addingTimeInterval(1200)) == first, "after four of them it begins again")
        #expect(Set((0..<4).map { Wallpaper.at(start.addingTimeInterval(300 * Double($0))) }).count == 4)
    }

    @Test func knowsWhenTheNextOneComes() {
        #expect(Wallpaper.change(after: start) == start.addingTimeInterval(300))
        #expect(Wallpaper.change(after: start.addingTimeInterval(299)) == start.addingTimeInterval(300))
    }

    @Test func everyTabHasItsOwn() {
        #expect(Set((0..<4).map { Wallpaper.at(start, tab: $0) }).count == 4)
        #expect(Wallpaper.at(Date(timeIntervalSinceReferenceDate: -100), tab: 0) == .planet, "a date long ago is no problem")
        #expect(Set(Wallpaper.allCases.map(\.accent)).count == 4)
    }

    @Test func dropCoversEverythingAtTheEnd() {
        for from in [Spot(0, 0), Spot(220, 881), Spot(440, 956)] {
            let drop = WallpaperDrop(from: from, width: 440, height: 956), far = hypot(max(from.x, 440 - from.x), max(from.y, 956 - from.y))
            for step in 0..<72 {
                let angle = Double(step) / 72 * 2 * .pi
                #expect(drop.edge(at: angle, part: 0, seconds: 1.3) == 0)
                #expect(drop.edge(at: angle, part: 1, seconds: 1.3) >= far)
                #expect(drop.edge(at: angle, part: 0.4, seconds: 1.3) < drop.edge(at: angle, part: 0.6, seconds: 1.3))
            }
        }
    }

    @Test func frameIsWalkedOnceAround() {
        let way = FrameWay(width: 400, height: 560, radius: 24), end = way.length
        #expect(way.spot(at: 0) == Spot(200, 0))
        #expect(abs(way.spot(at: end).x - 200) < 0.001 && abs(way.spot(at: end).y) < 0.001)
        // No step is longer than the way that was walked, so there is no jump at a corner.
        for step in stride(from: 0.0, to: end - 1, by: 1) {
            let one = way.spot(at: step), two = way.spot(at: step + 1)
            #expect(hypot(one.x - two.x, one.y - two.y) < 1.001, "at \(step)")
            #expect(one.x > -0.001 && one.x < 400.001 && one.y > -0.001 && one.y < 560.001)
        }
        let half = way.spot(at: end / 2)
        #expect(abs(half.x - 200) < 0.001 && abs(half.y - 560) < 0.001, "half of the time is half of the way")
        #expect(way.spot(at: end * 0.25, out: 3).x > way.spot(at: end * 0.25).x)
        #expect(FrameWay(width: 20, height: 10, radius: 90).radius == 5)
    }
}
