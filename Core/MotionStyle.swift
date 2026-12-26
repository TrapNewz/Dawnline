import Foundation

/// How everything in the app moves. It goes with every theme.
public enum MotionStyle: String, Codable, CaseIterable, Sendable {
    /// Soft and calm, as the app has always moved.
    case original
    /// Springs that go a little too far and come back, buttons that give way, and shapes that turn into each other.
    case expressive
    /// The same ways in less time, and nothing bounces.
    case snappy

    /// Shapes change and waves run only in this one.
    public var isExpressive: Bool { self == .expressive }

    /// The spring for something that would take this long in the original style, with this much bounce.
    public func spring(_ duration: Double, bounce: Double = 0) -> MotionSpring {
        let asked = MotionSpring(duration: duration, bounce: bounce)
        // What takes that long is a scene of its own, such as the light that moves on. Its parts are timed to fit each other.
        guard duration <= 0.7 else { return asked }
        switch self {
        case .original: return asked
        case .expressive: return bounce >= 0.3 ? .small : duration <= 0.35 ? .medium : .large
        case .snappy: return MotionSpring(duration: max(0.12, duration * 0.55), bounce: 0)
        }
    }

    /// How long a button stays pressed at least, in seconds. A quick tap would otherwise be over before anyone sees it.
    public var leastPress: Double { isExpressive ? 0.12 : 0 }

    /// How large something is while it is pressed, if it shrinks to `scale` in the original style.
    public func pressed(_ scale: Double) -> Double {
        switch self {
        case .original: scale
        case .expressive: max(0.7, 1 - (1 - scale) * 1.6)
        case .snappy: 1 - (1 - scale) * 0.6
        }
    }

    /// The corners of a button in its row. In the expressive style a round one gets tight while it is pressed, and a tight one gets round.
    public func button(_ corners: CornerStyle, height: Double, isPressed: Bool) -> Corners {
        guard isExpressive, isPressed else { return corners.button(height: height, isPressed: isPressed) }
        return button(corners.button(height: height), side: height, isPressed: true)
    }

    /// The same for something about as wide as it is high.
    public func button(_ rest: Corners, side: Double, isPressed: Bool) -> Corners {
        guard isExpressive, isPressed else { return rest }
        var new = rest
        let reach = rest.average > side * 0.3 ? side * 0.2 : side * 0.42
        (new.topLeading, new.topTrailing, new.bottomTrailing, new.bottomLeading) = (reach, reach, reach, reach)
        return new
    }

    /// The corners of a card that is pressed.
    public func card(_ corners: Corners, isPressed: Bool) -> Corners { isExpressive && isPressed ? corners.scaled(corners.average > 24 ? 0.55 : 1.7) : corners }

    /// How long part number `place` of a page waits until it comes, in seconds. Those far below come together.
    public func wait(for place: Int) -> Double { isExpressive ? 0.03 + 0.05 * Double(min(max(0, place), 6)) : 0 }
}

/// A spring, the way SwiftUI describes one: how long it seems to take, and how far it goes too far.
public struct MotionSpring: Equatable, Sendable {
    public let duration: Double
    public let bounce: Double

    public init(duration: Double, bounce: Double) {
        self.duration = duration
        self.bounce = bounce
    }

    /// From stiffness and damping, which is how Material describes them.
    init(stiffness: Double, damping: Double) { self.init(duration: 2 * .pi / stiffness.squareRoot(), bounce: 1 - damping) }

    /// The springs of Material 3 Expressive: for buttons and ticks, for rows and cards, and for what fills the screen.
    public static let small = MotionSpring(stiffness: 800, damping: 0.6)
    public static let medium = MotionSpring(stiffness: 380, damping: 0.8)
    public static let large = MotionSpring(stiffness: 200, damping: 0.8)
}

/// A round shape with a soft edge that can turn into another one. Each says how far it reaches in every direction, from 0 to 1.
public enum BlobForm: CaseIterable, Sendable {
    case circle, cookie, flower, square, clover, burst

    /// The forms the sign of a running task goes through, one after the other.
    public static let round: [BlobForm] = [.cookie, .flower, .square, .clover]

    public func reach(at angle: Double) -> Double {
        switch self {
        case .circle: 0.97
        case .cookie: 0.93 + 0.06 * cos(9 * angle)
        case .flower: 0.89 + 0.1 * cos(6 * angle)
        case .clover: 0.87 + 0.12 * cos(4 * angle)
        case .burst: 0.9 + 0.09 * cos(12 * angle)
        case .square: 0.85 / pow(pow(abs(cos(angle)), 4.6) + pow(abs(sin(angle)), 4.6), 1 / 4.6)
        }
    }

    /// How far the shape reaches on its way through these forms. `step` 1.5 is halfway between the second one and the third.
    public static func reach(at angle: Double, step: Double, through forms: [BlobForm]) -> Double {
        guard !forms.isEmpty else { return 1 }
        let whole = step.rounded(.down), part = step - whole
        func form(_ place: Double) -> BlobForm { forms[((Int(place) % forms.count) + forms.count) % forms.count] }
        return form(whole).reach(at: angle) * (1 - part) + form(whole + 1).reach(at: angle) * part
    }
}

/// Time that runs as a wave: how far it swings to the side at each place of a line.
public struct Wave: Equatable, Sendable {
    /// In points: from crest to crest, and from the middle to a crest.
    public var length: Double
    public var height: Double

    public init(length: Double, height: Double) {
        self.length = length
        self.height = height
    }

    /// `place` and `end` count along the line. It is calm at both ends, so that the ends stay where they belong. `phase` 1 is one wave further.
    public func swing(at place: Double, end: Double, phase: Double) -> Double {
        guard length > 0, place > 0, place < end else { return 0 }
        let calm = min(1, place / (length * 0.6)) * min(1, (end - place) / (length * 0.6))
        return height * calm * sin(2 * .pi * (place / length - phase))
    }
}

/// Buttons side by side. The one that is pressed gets wider, and those next to it make room.
public enum ButtonRoom {
    /// How far each end of a button moves out, in points. Less than zero is inwards.
    public struct Ends: Equatable, Sendable {
        public var leading = 0.0
        public var trailing = 0.0
        public init(leading: Double = 0, trailing: Double = 0) { (self.leading, self.trailing) = (leading, trailing) }
    }

    static let way = 9.0
    /// Two buttons further apart than this don't belong together.
    static let gap = 24.0

    /// `spans` says from where to where each button of the row reaches, from left to right.
    public static func ends<ID: Hashable>(of button: ID, pressed: ID?, in spans: [ID: ClosedRange<Double>]) -> Ends {
        guard let pressed, let mine = spans[button], let other = spans[pressed] else { return Ends() }
        func isLeft(_ one: ClosedRange<Double>, of two: ClosedRange<Double>) -> Bool { one.upperBound <= two.lowerBound + 1 && two.lowerBound - one.upperBound < gap }
        guard button != pressed else {
            let others = spans.filter { $0.key != button }.values
            return Ends(leading: others.contains { isLeft($0, of: mine) } ? way : 0, trailing: others.contains { isLeft(mine, of: $0) } ? way : 0)
        }
        return Ends(leading: isLeft(other, of: mine) ? -way : 0, trailing: isLeft(mine, of: other) ? -way : 0)
    }
}
