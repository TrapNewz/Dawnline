import Foundation
import Testing
@testable import DawnlineCore

struct MotionStyleTests {
    @Test func originalMovesAsBefore() {
        for (duration, bounce) in [(0.3, 0.0), (0.45, 0.18), (0.35, 0.4), (0.62, 0.14)] {
            #expect(MotionStyle.original.spring(duration, bounce: bounce) == MotionSpring(duration: duration, bounce: bounce))
        }
        for scale in [0.8, 0.94, 0.98] { #expect(MotionStyle.original.pressed(scale) == scale) }
        for corners in CornerStyle.allCases {
            for isPressed in [true, false] { #expect(MotionStyle.original.button(corners, height: 64, isPressed: isPressed) == corners.button(height: 64, isPressed: isPressed)) }
            #expect(MotionStyle.original.card(corners.card(), isPressed: true) == corners.card())
        }
        #expect(MotionStyle.original.leastPress == 0)
        #expect(MotionStyle.original.wait(for: 4) == 0)
    }

    @Test func springsOfMaterial() {
        #expect(abs(MotionSpring.small.duration - 0.2221) < 0.001 && abs(MotionSpring.small.bounce - 0.4) < 0.001)
        #expect(abs(MotionSpring.medium.duration - 0.3223) < 0.001 && abs(MotionSpring.medium.bounce - 0.2) < 0.001)
        #expect(abs(MotionSpring.large.duration - 0.4443) < 0.001 && abs(MotionSpring.large.bounce - 0.2) < 0.001)
        #expect(MotionStyle.expressive.spring(0.35, bounce: 0.4) == .small)
        #expect(MotionStyle.expressive.spring(0.3) == .medium)
        #expect(MotionStyle.expressive.spring(0.5) == .large)
    }

    @Test func longScenesKeepTheirTime() {
        for style in MotionStyle.allCases { #expect(style.spring(1.2) == MotionSpring(duration: 1.2, bounce: 0)) }
    }

    @Test func snappyIsFasterAndNeverBounces() {
        for duration in [0.2, 0.3, 0.45, 0.6] {
            let spring = MotionStyle.snappy.spring(duration, bounce: 0.4)
            #expect(spring.duration < duration && spring.bounce == 0)
        }
    }

    @Test func pressedButtonsChangeTheirCorners() {
        for corners in CornerStyle.allCases {
            let rest = MotionStyle.expressive.button(corners, height: 64, isPressed: false), down = MotionStyle.expressive.button(corners, height: 64, isPressed: true)
            #expect(rest == corners.button(height: 64))
            #expect(abs(rest.topLeading - down.topLeading) > 5, "\(corners) has to be seen changing")
            #expect(down.bend == rest.bend)
            #expect(MotionStyle.expressive.card(corners.card(), isPressed: false) == corners.card())
            #expect(MotionStyle.expressive.card(corners.card(), isPressed: true) != corners.card())
        }
        for scale in [0.8, 0.9, 0.98] {
            #expect(MotionStyle.expressive.pressed(scale) < scale && MotionStyle.expressive.pressed(scale) >= 0.7)
            #expect(MotionStyle.snappy.pressed(scale) > scale && MotionStyle.snappy.pressed(scale) < 1)
        }
    }

    @Test func partsOfAPageComeOneAfterTheOther() {
        let waits = (0..<9).map { MotionStyle.expressive.wait(for: $0) }
        #expect(zip(waits, waits.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(waits[1] > waits[0] && (waits.last ?? 9) < 0.4)
    }

    @Test func formsStayInsideTheirPlace() {
        for form in BlobForm.allCases {
            for degree in 0..<360 {
                let reach = form.reach(at: Double(degree) * .pi / 180)
                #expect(reach > 0.6 && reach <= 1.05, "\(form) at \(degree)")
            }
        }
    }

    @Test func oneFormTurnsIntoTheNext() {
        let forms = BlobForm.round, angle = 0.4
        #expect(BlobForm.reach(at: angle, step: 0, through: forms) == forms[0].reach(at: angle))
        #expect(abs(BlobForm.reach(at: angle, step: 1.5, through: forms) - (forms[1].reach(at: angle) + forms[2].reach(at: angle)) / 2) < 1e-9)
        // After the last one it begins again, and a spring that swings back below zero is no problem.
        #expect(BlobForm.reach(at: angle, step: 4, through: forms) == forms[0].reach(at: angle))
        #expect(BlobForm.reach(at: angle, step: -0.1, through: forms) > 0)
        #expect(BlobForm.reach(at: angle, step: 2, through: []) == 1)
    }

    @Test func waveIsCalmAtItsEnds() {
        let wave = Wave(length: 20, height: 2)
        #expect(wave.swing(at: 0, end: 100, phase: 0.3) == 0)
        #expect(wave.swing(at: 100, end: 100, phase: 0.3) == 0)
        #expect(abs(wave.swing(at: 0.5, end: 100, phase: 0.3)) < 0.2)
        #expect((0..<100).allSatisfy { abs(wave.swing(at: Double($0), end: 100, phase: 0.7)) <= 2 })
        #expect(abs(wave.swing(at: 45, end: 100, phase: 0.2) - wave.swing(at: 45, end: 100, phase: 1.2)) < 1e-9, "one whole wave further looks the same")
    }

    @Test func choiceIsKeptAndOldFilesOpen() throws {
        var data = AppData()
        #expect(data.motion == .original)
        data.motion = .expressive
        let saved = try JSONEncoder().encode(data)
        #expect(try JSONDecoder().decode(AppData.self, from: saved).motion == .expressive)
        var file = try #require(try JSONSerialization.jsonObject(with: saved) as? [String: Any])
        file["motion"] = "from a later version"
        #expect(try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: file)).motion == .original)
        file["motion"] = nil
        #expect(try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: file)).motion == .original)
    }

    @Test func neighboursMakeRoom() {
        let spans: [String: ClosedRange<Double>] = ["+1": 20...124, "Done": 132...258, "Skip": 266...370]
        #expect(ButtonRoom.ends(of: "Done", pressed: "Done", in: spans) == ButtonRoom.Ends(leading: 9, trailing: 9))
        #expect(ButtonRoom.ends(of: "+1", pressed: "Done", in: spans) == ButtonRoom.Ends(trailing: -9))
        #expect(ButtonRoom.ends(of: "Skip", pressed: "Done", in: spans) == ButtonRoom.Ends(leading: -9))
        // One at the edge only grows to the inside, and the one at the other end has nothing to do.
        #expect(ButtonRoom.ends(of: "+1", pressed: "+1", in: spans) == ButtonRoom.Ends(trailing: 9))
        #expect(ButtonRoom.ends(of: "Skip", pressed: "+1", in: spans) == ButtonRoom.Ends())
        #expect(ButtonRoom.ends(of: "Done", pressed: nil, in: spans) == ButtonRoom.Ends())
        #expect(ButtonRoom.ends(of: "Done", pressed: "Done", in: ["Done": 20...370]) == ButtonRoom.Ends())
    }
}
