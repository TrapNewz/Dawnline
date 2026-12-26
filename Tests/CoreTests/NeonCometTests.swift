import Foundation
import Testing
@testable import DawnlineCore

struct NeonCometTests {
    @Test func everyStageIsMoreThanTheOneBefore() {
        let all = Stage.allCases.map(NeonComet.init)
        #expect(Set(all.map { "\($0.body) \($0.shades) \($0.size)" }).count == all.count, "each has a look of its own")
        #expect(zip(all, all.dropFirst()).allSatisfy { $0.size < $1.size })
        #expect(zip(all, all.dropFirst()).allSatisfy { $0.rings <= $1.rings })
        for comet in all { #expect(comet.shades.count == 6 && !comet.lights.isEmpty && comet.light(99) == comet.light(99 % comet.lights.count)) }
    }

    @Test func stonesShowOnlyTheirFront() throws {
        #expect(CutStone(.dust) == nil)
        for body in [NeonComet.Body.rock, .gem, .star, .crystal] {
            let stone = try #require(CutStone(body))
            for turn in 0..<24 {
                let sides = stone.seen(spin: Double(turn) / 24 * 2 * .pi, lean: 0.32, tilt: 0.7, shades: 6)
                #expect(sides.count >= 4, "\(body) has a hole")
                #expect(sides.allSatisfy { $0.corners.count >= 3 && (0..<6).contains($0.shade) })
                #expect(sides.flatMap(\.corners).allSatisfy { hypot($0.x, $0.y) < 1.4 })
            }
            // Flat colours only look like a stone when its sides differ.
            #expect(Set(stone.seen(spin: 0.4, lean: 0.32, tilt: 0.7, shades: 6).map(\.shade)).count >= 2)
        }
    }

    @Test func hopStartsAndLandsOnTheTabs() {
        let hop = TabHop(from: 40, to: 290)
        #expect(hop.spot(at: 0) == Spot(40, 0))
        #expect(abs(hop.spot(at: 1).x - 290) < 1e-9 && abs(hop.spot(at: 1).y) < 1e-9)
        #expect(hop.spot(at: 0.5).y < -60)
        #expect(hop.spot(at: 0.5).y < TabHop(from: 40, to: 123).spot(at: 0.5).y, "a longer way goes higher")
    }

    @Test func slipsOnlyForAMoment() {
        let times = stride(from: 0.0, to: 8, by: 0.01).map(NeonComet.isSlipping)
        #expect(times.contains(true))
        #expect(Double(times.count { $0 }) < 0.06 * Double(times.count))
    }
}
