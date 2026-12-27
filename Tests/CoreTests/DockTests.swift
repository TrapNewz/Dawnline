import Foundation
import Testing
@testable import DawnlineCore

@Suite struct DockTests {
    // MARK: How it moves

    @Test(arguments: DockMotion.allCases) func theMarkArrives(motion: DockMotion) {
        for (from, to) in [(0.0, 3.0), (3, 1), (1, 2), (1.4, 0)] {
            #expect(motion.mark(from: from, to: to, after: motion.length) == DockMark(at: to))
            #expect(motion.mark(from: from, to: to, after: 60) == DockMark(at: to))
            let first = motion.mark(from: from, to: to, after: -1)
            #expect(first.back == from && first.front == from, "a clock that was set back")
            // No jump at the end, and none on the way: a picture comes 60 times a second at least.
            var last = motion.mark(from: from, to: to, after: 0)
            for step in 1...Int(motion.length * 240) {
                let now = motion.mark(from: from, to: to, after: Double(step) / 240)
                if motion != .pop, motion != .comet { #expect(abs(now.front - last.front) < abs(to - from) * 0.2 && abs(now.back - last.back) < abs(to - from) * 0.2) }
                #expect((0...1).contains(now.opacity) && now.size >= 0 && now.size < 1.5)
                last = now
            }
            #expect(abs(last.front - to) < 0.02 && abs(last.back - to) < 0.02 && abs(last.size - 1) < 0.02)
        }
    }

    @Test func everyKindLooksDifferent() {
        let slide = DockMotion.slide.mark(from: 0, to: 2, after: 0.1), stretch = DockMotion.stretch.mark(from: 0, to: 2, after: 0.1)
        #expect(slide.back == slide.front, "it stays in one piece")
        #expect(stretch.front - stretch.back > 0.5, "the front runs ahead")
        let far = stride(from: 0, to: 0.6, by: 0.01).map { DockMotion.bounce.mark(from: 0, to: 2, after: $0).front }.max()!
        #expect(far > 2.05 && far < 2.6, "a little too far, not more: \(far)")
        #expect(DockMotion.pop.mark(from: 0, to: 2, after: 0.05).back == 0 && DockMotion.pop.mark(from: 0, to: 2, after: 0.2).back == 2, "it is never in between")
        #expect(DockMotion.comet.mark(from: 0, to: 2, after: 0.3).opacity == 0, "only the comet is on its way")
    }

    @Test(arguments: DockMotion.allCases) func iconsComeToRest(motion: DockMotion) {
        #expect(motion.hop(after: 0) == 0 && motion.hop(after: motion.length) == 0 && motion.swell(after: 0) == 1 && motion.swell(after: motion.length) == 1)
        #expect(motion.closing(after: 0) == 1 && motion.closing(after: 0.36) == 0 && motion.opening(after: 0) == 0 && abs(motion.opening(after: motion.length) - 1) < 0.02)
        var last = (hop: 0.0, swell: 1.0)
        for step in 1...240 {
            let now = (hop: motion.hop(after: Double(step) / 240), swell: motion.swell(after: Double(step) / 240))
            #expect(abs(now.hop - last.hop) < 1.2 && abs(now.swell - last.swell) < 0.08 && now.hop >= 0 && now.swell > 0.6 && now.swell < 1.2, "no jump at \(step)")
            last = now
        }
        #expect((motion == .bounce) == (motion.hop(after: 0.15) > 10) && (motion == .pop) == (motion.swell(after: 0.1) < 0.7))
    }

    @Test(arguments: DockMotion.allCases) func aDockNeverShrinksOnTheWay(motion: DockMotion) {
        let names = [58.0, 43, 44, 61]
        func layout(_ open: [Double]) -> DockLayout { DockLayout(style: .names, room: 362, names: names, open: open, extras: 1) }
        func rest(_ tab: Int) -> DockLayout { layout((0..<4).map { $0 == tab ? 1 : 0 }) }
        for old in 0..<4 {
            for tab in 0..<4 where tab != old {
                for step in 0...40 {
                    let time = motion.length * Double(step) / 40
                    let now = layout((0..<4).map { $0 == tab ? motion.opening(after: time) : $0 == old ? motion.closing(after: time) : 0 })
                    #expect(now.width > min(rest(old).width, rest(tab).width) - 1, "from \(old) to \(tab) after \(time) s")
                }
            }
        }
        #expect(abs(rest(0).width - rest(0).plus - (rest(3).width - rest(3).plus)) < 0.01, "the plus is always as far from the right edge")
    }

    @Test func symbolsChangeTheirColourUnderTheMark() {
        #expect(DockMark(at: 1).covers(1) == 1 && DockMark(at: 1).covers(0) == 0)
        #expect(abs(DockMark(at: 1.5).covers(1) - 0.5) < 0.001 && abs(DockMark(at: 1.5).covers(2) - 0.5) < 0.001)
        #expect(DockMark(back: 0, front: 2).covers(1) == 1)
        #expect(DockMark(at: 1, size: 0).covers(1) == 0)
    }

    @Test func theCurvesOfHyprland() {
        #expect(Bezier.decelerate(0) == 0 && Bezier.decelerate(1) == 1 && Bezier.decelerate(-3) == 0 && Bezier.overshoot(7) == 1)
        #expect(Bezier.decelerate(0.2) > 0.7, "most of the way is done early")
        // A straight line has to stay one.
        #expect(abs(Bezier(x1: 1.0 / 3, y1: 1.0 / 3, x2: 2.0 / 3, y2: 2.0 / 3).value(at: 0.37) - 0.37) < 0.0001)
    }

    // MARK: Where everything lies

    private let names = [58.0, 42, 44, 60]

    @Test(arguments: [DockStyle.switcher, .icons, .names]) func itFitsOnEveryIPhone(style: DockStyle) {
        for screen in [375.0, 390, 393, 402, 430, 440] {
            for extras in [1.0, 1.4, 2] {
                for tab in 0..<4 {
                    for part in [0.0, 0.5, 1] {
                        let open = (0..<4).map { $0 == tab ? part : $0 == (tab + 1) % 4 ? 1 - part : 0 }, layout = DockLayout(style: style, room: screen - 40, names: names, open: open, extras: extras)
                        #expect(layout.width <= screen - 40 + 0.5, "\(style) is \(layout.width) wide on \(screen)")
                        #expect(zip(layout.lefts, layout.lefts.dropFirst()).allSatisfy { $0 < $1 } && layout.widths.allSatisfy { $0 >= 30 })
                        #expect(layout.line > layout.lefts[3] + layout.widths[3] && layout.plus > layout.line && layout.plus < layout.width - 15)
                        if extras == 2 { #expect(layout.bin < layout.plus - 38, "both can be hit") }
                    }
                }
            }
        }
    }

    @Test func theMarkLiesOnItsTab() {
        let layout = DockLayout(style: .names, room: 400, names: names, open: [0, 1, 0, 0], extras: 1)
        for tab in 0..<4 {
            let span = layout.span(at: Double(tab))
            #expect(abs(span.lowerBound - layout.lefts[tab]) < 0.001 && abs(span.upperBound - layout.lefts[tab] - layout.widths[tab]) < 0.001)
            #expect(layout.tab(at: layout.middle(of: tab)) == tab)
        }
        #expect(layout.tab(at: -50) == 0 && layout.tab(at: 900) == 3)
        // Too far on either side it stays in the dock.
        #expect(layout.span(at: -0.5).lowerBound >= 3 && layout.span(at: 3.5).upperBound <= layout.line + 8)
        #expect(layout.widths[1] > layout.widths[0] + 40)
    }

    @Test func iconsGrowUnderTheFinger() {
        #expect(DockIcon.size(open: 1, far: nil, press: 0) == 1 && DockIcon.size(open: 0, far: nil, press: 0) == 0.85)
        #expect(abs(DockIcon.size(open: 0, far: 0, press: 1) - DockIcon.grown) < 0.001)
        let row = [0.0, 1, 2, 3].map { DockIcon.size(open: 0, far: $0, press: 1) }
        #expect(row == row.sorted(by: >) && row[3] == 0.85, "less with every step away")
    }

    // MARK: Blur, and what is saved

    @Test func moreBlurIsMore() {
        let steps = stride(from: 0, through: 1, by: 0.05).map { DockGround(blur: $0, cover: 0.5).strength }
        #expect(steps == steps.sorted() && steps.first == 0 && abs(steps.last! - 1) < 0.0001)
        #expect(DockGround(blur: .nan, cover: 9) == DockGround(blur: 0.5, cover: 1))
        #expect(DockGround(blur: 0, cover: 0.5).tint > DockGround(blur: 0.5, cover: 0.5).tint, "without blur more of it is covered")
        #expect(DockGround(blur: 1, cover: 1).tint <= 1)
    }

    @Test func theChoiceIsSaved() throws {
        var data = AppData()
        #expect(data.dock == .glass && data.dockGround == .usual, "nothing changes until someone chooses it")
        (data.dock, data.dockMotion, data.dockGround) = (.icons, .comet, DockGround(blur: 0.8, cover: 0.3))
        let bytes = try JSONEncoder().encode(data), back = try JSONDecoder().decode(AppData.self, from: bytes)
        #expect(back.dock == .icons && back.dockMotion == .comet && back.dockGround == DockGround(blur: 0.8, cover: 0.3))
        var json = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        (json["dock"], json["dockMotion"], json["dockGround"]) = ("hologram", "teleport", nil)
        let old = try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.dock == .glass && old.dockMotion == .stretch && old.dockGround == .usual, "a later version's choice does not make the file unreadable")
    }
}
