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
}
