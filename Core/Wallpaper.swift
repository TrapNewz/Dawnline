import Foundation

/// The living pictures behind the app in the theme with windows of glass. Every five minutes the next one comes.
public enum Wallpaper: Int, CaseIterable, Sendable {
    case street, lake, bridge, planet

    /// How long each of them stays, in seconds.
    public static let stay = 300.0
    /// How long the next one takes to spread over the screen.
    public static let spread = 1.5

    /// The one colour of everything that stands out while this one is there.
    public var accent: UInt32 {
        switch self {
        case .street: 0xB794FF
        case .lake: 0x9BA6FF
        case .bridge: 0xFF9EC0
        case .planet: 0xFFB38C
        }
    }

    public var next: Wallpaper { Self.allCases[(rawValue + 1) % Self.allCases.count] }

    /// The one a page has at this moment. They go by the clock, and each tab is one ahead of the tab before it, so every tab has its own.
    public static func at(_ date: Date, tab: Int = 0) -> Wallpaper {
        let count = allCases.count, turn = Int((date.timeIntervalSinceReferenceDate / stay).rounded(.down)) + tab
        return allCases[((turn % count) + count) % count]
    }

    /// When the next one comes.
    public static func change(after date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: ((date.timeIntervalSinceReferenceDate / stay).rounded(.down) + 1) * stay)
    }
}

/// One wallpaper on its way over another: a circle that grows from one place, with an edge that is never quite still.
public struct WallpaperDrop: Equatable, Sendable {
    public let from: Spot
    public let width: Double
    public let height: Double

    public init(from: Spot, width: Double, height: Double) {
        self.from = from
        self.width = width
        self.height = height
    }

    /// How far it has to reach until nothing of the old one is left, wherever its edge swings to.
    public var reach: Double { hypot(max(from.x, width - from.x), max(from.y, height - from.y)) + 14 }

    /// How far the edge is from the middle in this direction. `part` goes from 0 to 1.
    public func edge(at angle: Double, part: Double, seconds: Double) -> Double {
        let radius = min(1, max(0, part)) * reach, calm = min(1, radius / 140)
        return max(0, radius + 7 * calm * sin(5 * angle + 3 * seconds) + 4 * calm * sin(9 * angle - 4.4 * seconds))
    }
}

/// The way around a frame with round corners, clockwise from the middle of its top.
public struct FrameWay: Equatable, Sendable {
    public let width: Double
    public let height: Double
    public let radius: Double

    public init(width: Double, height: Double, radius: Double) {
        (self.width, self.height) = (max(0, width), max(0, height))
        self.radius = max(0, min(radius, min(self.width, self.height) / 2))
    }

    private var arc: Double { .pi / 2 * radius }
    public var length: Double { 2 * (width + height) - 8 * radius + 4 * arc }

    /// Where someone is after this way. `out` is how far to the outside of the frame.
    public func spot(at place: Double, out: Double = 0) -> Spot {
        let across = width - 2 * radius, down = height - 2 * radius
        var rest = min(length, max(0, place))
        if rest <= across / 2 { return Spot(width / 2 + rest, -out) }
        rest -= across / 2
        // Three times: a corner, and the straight side after it. The last corner leads back to the top.
        let sides = [down, across, down], middles = [Spot(width - radius, radius), Spot(width - radius, height - radius), Spot(radius, height - radius), Spot(radius, radius)]
        for corner in 0..<4 {
            let begin = Double(corner - 1) * .pi / 2
            if rest <= arc {
                let angle = begin + (radius > 0 ? rest / radius : 0)
                return Spot(middles[corner].x + (radius + out) * cos(angle), middles[corner].y + (radius + out) * sin(angle))
            }
            rest -= arc
            guard corner < 3 else { break }
            if rest <= sides[corner] {
                switch corner {
                case 0: return Spot(width + out, radius + rest)
                case 1: return Spot(width - radius - rest, height + out)
                default: return Spot(-out, height - radius - rest)
                }
            }
            rest -= sides[corner]
        }
        return Spot(radius + rest, -out)
    }
}
