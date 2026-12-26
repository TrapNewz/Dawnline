import Foundation

/// The comet of the theme with living wallpapers: a cut body in solid colours, with streams of light behind it. One for each stage.
public struct NeonComet: Equatable, Sendable {
    public enum Body: Sendable { case dust, rock, gem, star, crystal }

    public let body: Body
    /// How large its body is, in points.
    public let size: Double
    /// From the brightest side to the darkest one.
    public let shades: [UInt32]
    /// The colours of its streams, sparks and rings.
    public let lights: [UInt32]
    public let lanes: Int
    /// How far the streams reach.
    public let length: Double
    public let rings: Int
    public let sparks: Int
    /// Small stones that go around it.
    public let shards: Int

    private static let cyan: UInt32 = 0x5CE1FF, pink: UInt32 = 0xFF5FA8, violet: UInt32 = 0xA06BFF, peach: UInt32 = 0xFFB072, white: UInt32 = 0xFFFFFF, yellow: UInt32 = 0xFFE08A
    private static let rose: [UInt32] = [0xFFFFFF, 0xFFD3EA, 0xFF8CC6, 0xC77BFF, 0x7E4DE0, 0x4A2AA0]
    private static let ice: [UInt32] = [0xFFFFFF, 0xD5F6FF, 0x8BE6FF, 0x6FA8FF, 0x5A66E6, 0x33348F]
    private static let hot: [UInt32] = [0xFFF3D6, 0xFFCB8A, 0xFF9A5C, 0xE8607E, 0x8E3A78, 0x3A1F4E]
    private static let dawn: [UInt32] = [0xFFFFFF, 0xFFEFC2, 0xFFC98F, 0xFF96A8, 0xC77BFF, 0x5A35B5]

    public init(_ stage: Stage) {
        switch stage {
        case .stardust: self.init(.dust, 7, Self.ice, [Self.cyan, Self.violet, Self.pink], lanes: 4, length: 120, rings: 0, sparks: 44)
        case .meteor: self.init(.rock, 20, Self.hot, [Self.peach, Self.pink, Self.yellow], lanes: 8, length: 215, rings: 0, sparks: 16)
        case .comet: self.init(.gem, 21, Self.rose, [Self.pink, Self.cyan, Self.violet, Self.white], lanes: 13, length: 300, rings: 1, sparks: 20)
        case .brightComet: self.init(.gem, 26, Self.ice, [Self.cyan, Self.white, Self.violet, Self.pink], lanes: 19, length: 340, rings: 2, sparks: 28)
        case .starShard: self.init(.star, 35, Self.rose, [Self.pink, Self.yellow, Self.violet, Self.white], lanes: 17, length: 330, rings: 2, sparks: 24)
        case .crystal: self.init(.crystal, 38, Self.ice, [Self.cyan, Self.violet, Self.white, Self.pink], lanes: 15, length: 330, rings: 2, sparks: 20, shards: 4)
        case .dawnCrystal: self.init(.crystal, 42, Self.dawn, [Self.peach, Self.pink, Self.yellow, Self.cyan, Self.white], lanes: 21, length: 360, rings: 3, sparks: 30, shards: 6)
        }
    }

    private init(_ body: Body, _ size: Double, _ shades: [UInt32], _ lights: [UInt32], lanes: Int, length: Double, rings: Int, sparks: Int, shards: Int = 0) {
        (self.body, self.size, self.shades, self.lights, self.lanes, self.length, self.rings, self.sparks, self.shards) = (body, size, shades, lights, lanes, length, rings, sparks, shards)
    }

    public func light(_ index: Int) -> UInt32 { lights[index % lights.count] }

    /// For a moment now and then the picture slips, like on a screen with a loose cable.
    public static func isSlipping(at seconds: Double) -> Bool {
        let part = seconds.truncatingRemainder(dividingBy: 8) / 8
        return (0.36..<0.378).contains(part) || (0.392..<0.4).contains(part) || (0.8..<0.815).contains(part)
    }
}

/// A cut stone with flat sides, seen from the front.
public struct CutStone: Sendable {
    public struct Side: Sendable {
        public let corners: [Spot]
        /// Which of the shades it has: 0 is the brightest.
        public let shade: Int
    }

    private typealias Point = SIMD3<Double>
    private let corners: [Point]
    private let sides: [[Int]]

    /// Nil for dust, which has no body.
    public init?(_ body: NeonComet.Body) {
        func ring(_ height: Double, _ radius: Double, _ turn: Double = 0, uneven: Double = 0) -> [Point] {
            (0..<6).map { index in
                let angle = Double(index) / 6 * 2 * .pi + turn, reach = radius * (1 + uneven * sin(Double(index) * 4.7 + height * 9))
                return Point(reach * cos(angle), height, reach * sin(angle))
            }
        }
        func fan(_ tip: Int, _ start: Int) -> [[Int]] { (0..<6).map { [tip, start + $0, start + ($0 + 1) % 6] } }
        let zigzag = (0..<6).map { [1 + $0, 1 + ($0 + 1) % 6, 7 + $0] } + (0..<6).map { [7 + $0, 7 + ($0 + 1) % 6, 1 + ($0 + 1) % 6] }
        switch body {
        case .dust: return nil
        case .gem:
            corners = [Point(0, -1.18, 0)] + ring(-0.32, 0.8) + ring(0.1, 0.8, .pi / 6) + [Point(0, 1.25, 0)]
            sides = fan(0, 1) + zigzag + fan(13, 7)
        case .rock:
            corners = [Point(0.1, -1, 0)] + ring(-0.45, 0.86, 0.2, uneven: 0.18) + ring(0.4, 0.82, 0.6, uneven: 0.2) + [Point(-0.1, 0.95, 0.1)]
            sides = fan(0, 1) + zigzag + fan(13, 7)
        case .crystal:
            corners = [Point(0, -1.25, 0)] + ring(-0.62, 0.55) + ring(0.66, 0.5) + [Point(0, 1.12, 0)]
            sides = fan(0, 1) + (0..<6).map { [1 + $0, 1 + ($0 + 1) % 6, 7 + ($0 + 1) % 6, 7 + $0] } + fan(13, 7)
        case .star:
            let points = (0..<8).map { index in
                let angle = Double(index) / 8 * 2 * .pi - .pi / 2, reach = index % 2 == 1 ? 0.33 : index % 4 == 0 ? 1.2 : 0.86
                return Point(reach * cos(angle), reach * sin(angle), 0)
            }
            corners = [Point(0, 0, -0.34), Point(0, 0, 0.34)] + points
            sides = (0..<2).flatMap { tip in (0..<8).map { [tip, 2 + $0, 2 + ($0 + 1) % 8] } }
        }
    }

    /// The sides that can be seen, the ones further away first. It spins around its long axis, leans towards the eye and is tilted on the screen.
    public func seen(spin: Double, lean: Double, tilt: Double, shades: Int) -> [Side] {
        let turned = corners.map { corner -> Point in
            let x = corner.x * cos(spin) + corner.z * sin(spin), z = corner.z * cos(spin) - corner.x * sin(spin)
            let y = corner.y * cos(lean) - z * sin(lean), deep = corner.y * sin(lean) + z * cos(lean)
            return Point(x * cos(tilt) - y * sin(tilt), x * sin(tilt) + y * cos(tilt), deep)
        }
        let light = Point(0.493, -0.672, -0.556)
        return sides.compactMap { side -> (Double, Side)? in
            let points = side.map { turned[$0] }, middle = points.reduce(Point.zero, +) / Double(points.count), one = points[1] - points[0], two = points[2] - points[0]
            var out = Point(one.y * two.z - one.z * two.y, one.z * two.x - one.x * two.z, one.x * two.y - one.y * two.x)
            out /= max(1e-9, (out * out).sum().squareRoot())
            if (out * middle).sum() < 0 { out = -out }
            guard out.z < 0.02 else { return nil }
            let shine = min(1, max(0, 0.5 + 0.5 * (out * light).sum()))
            let shade = min(shades - 1, max(0, Int((1 - shine) * 1.18 * Double(shades) + 0.75)))
            return (middle.z, Side(corners: points.map { Spot($0.x, $0.y) }, shade: shade))
        }
        .sorted { $0.0 > $1.0 }.map(\.1)
    }
}

/// The small comet that jumps from one tab to another.
public struct TabHop: Equatable, Sendable {
    public let from: Double
    public let to: Double
    /// When it lands, in seconds after the tap.
    public static let lands = 0.46

    public init(from: Double, to: Double) { (self.from, self.to) = (from, to) }

    /// Where it is, above the middle of the bar. `part` goes from 0 to 1.
    public func spot(at part: Double) -> Spot {
        let part = min(1, max(0, part)), height = 48 + 0.2 * abs(to - from)
        return Spot(from + (to - from) * part, -height * sin(.pi * part))
    }
}
