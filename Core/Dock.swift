import Foundation

/// What the tabs lie on at the bottom of every page.
public enum DockStyle: String, Codable, CaseIterable, Sendable {
    /// Apple's Liquid Glass, with the plus beside it.
    case glass
    /// Small symbols in a row, and a mark that goes from one to the next.
    case switcher
    /// Coloured icons that grow under the finger, with a line below the open one.
    case icons
    /// The open tab is wide and has its name.
    case names

    public var isGlass: Bool { self == .glass }
}

/// How the mark of a dock gets from one tab to the next. Only for docks without glass, which have the comet and the drops of their own.
public enum DockMotion: String, Codable, CaseIterable, Sendable {
    /// In one piece: off at once, and a long soft end.
    case slide
    /// Its front runs ahead and its back follows.
    case stretch
    /// A little too far, and back.
    case bounce
    /// It closes here and opens there.
    case pop
    /// The same, with the small comet on its way in between.
    case comet

    /// After that everything rests.
    public var length: Double {
        switch self {
        case .slide: 0.45
        case .stretch: 0.55
        case .bounce: 0.6
        case .pop: 0.5
        case .comet: TabHop.lands + 0.6
        }
    }

    /// Where the mark is some time after a tab was tapped. Places are counted in tabs, and `from` can lie between two of them.
    public func mark(from: Double, to: Double, after seconds: Double) -> DockMark {
        guard seconds < length else { return DockMark(at: to) }
        let time = max(0, seconds), way = to - from
        switch self {
        case .slide: return DockMark(at: from + way * Bezier.decelerate(time / 0.45))
        case .stretch: return DockMark(back: from + way * Bezier.decelerate((time - 0.07) / 0.48), front: from + way * Bezier.decelerate(time / 0.36))
        case .bounce: return DockMark(at: from + way * Bezier.overshoot(time / 0.6))
        case .pop:
            if time < 0.1 { return DockMark(at: from, size: 1 - 0.4 * time / 0.1, opacity: 1 - time / 0.1) }
            let part = (time - 0.1) / 0.4
            return DockMark(at: to, size: 0.6 + 0.4 * Bezier.overshoot(part), opacity: min(1, part * 5))
        case .comet:
            if time < TabHop.lands { return DockMark(at: from, size: max(0, 1 - time / 0.1), opacity: time < 0.1 ? 1 : 0) }
            let gone = time - TabHop.lands
            return DockMark(at: to, size: 1 - exp(-15 * gone) * (cos(20 * gone) + 0.75 * sin(20 * gone)))
        }
    }

    /// How far the old tab still is open. It closes at once, also while the comet is on its way.
    public func closing(after seconds: Double) -> Double { 1 - Bezier.decelerate(seconds / 0.36) }

    /// How high the icon that was tapped jumps, in points. It lands twice.
    public func hop(after seconds: Double) -> Double {
        guard self == .bounce, seconds > 0 else { return 0 }
        if seconds < 0.3 { return 15 * sin(.pi * seconds / 0.3) }
        return seconds < 0.5 ? 5 * sin(.pi * (seconds - 0.3) / 0.2) : 0
    }

    /// How large that icon is meanwhile, on top of everything else.
    public func swell(after seconds: Double) -> Double {
        guard self == .pop, seconds > 0, seconds < 0.5 else { return 1 }
        return seconds < 0.1 ? 1 - 3.5 * seconds : 0.65 + 0.35 * Bezier.overshoot((seconds - 0.1) / 0.4)
    }

    /// How far the new tab is open, from 0 to 1, where it gets wide. It takes the room that the old one gives back, so the dock never gets narrower
    /// than its plus needs. The comet finds an open place, and brings the colour and the name.
    public func opening(after seconds: Double) -> Double {
        let opened = 1 - closing(after: seconds)
        return self == .bounce ? max(opened, min(1.08, Bezier.overshoot(seconds / 0.42))) : opened
    }
}

/// The mark behind the open tab. Its edges are on their way at different times.
public struct DockMark: Equatable, Sendable {
    public var back: Double
    public var front: Double
    /// 1 is as large as it rests.
    public var size = 1.0
    public var opacity = 1.0

    public init(back: Double, front: Double) { (self.back, self.front) = (back, front) }
    public init(at place: Double, size: Double = 1, opacity: Double = 1) { (back, front, self.size, self.opacity) = (place, place, size, opacity) }

    /// How much of it lies on a tab, 0 to 1. Its symbol changes its colour with that.
    public func covers(_ tab: Int) -> Double {
        let low = min(back, front) - 0.5, high = max(back, front) + 0.5
        return max(0, min(1, min(high, Double(tab) + 0.5) - max(low, Double(tab) - 0.5))) * opacity * min(1, max(0, size))
    }
}

/// The curves that Hyprland desktops move their windows with: off at once, and a long way to come to rest.
public struct Bezier: Equatable, Sendable {
    let x1, y1, x2, y2: Double

    public static func decelerate(_ part: Double) -> Double { Bezier(x1: 0.05, y1: 0.7, x2: 0.1, y2: 1).value(at: part) }
    public static func overshoot(_ part: Double) -> Double { Bezier(x1: 0.1, y1: 1.5, x2: 0.76, y2: 0.92).value(at: part) }

    public func value(at part: Double) -> Double {
        guard part > 0 else { return 0 }
        guard part < 1 else { return 1 }
        func along(_ t: Double, _ a: Double, _ b: Double) -> Double { 3 * (1 - t) * (1 - t) * t * a + 3 * (1 - t) * t * t * b + t * t * t }
        var low = 0.0, high = 1.0
        for _ in 0..<26 {
            let middle = (low + high) / 2
            if along(middle, x1, x2) < part { low = middle } else { high = middle }
        }
        return along((low + high) / 2, y1, y2)
    }
}

/// Where everything in a dock lies, in points from its left edge. It is as wide as it needs to be, and never wider than there is room.
public struct DockLayout: Equatable, Sendable {
    public static let height = 66.0
    public let lefts: [Double]
    public let widths: [Double]
    /// The thin line before the plus.
    public let line: Double
    /// The middle of the bin and of the plus. The bin is only there while `extras` is above 1.
    public let bin: Double
    public let plus: Double
    public let width: Double

    /// `names` are the widths of the names, `open` says how far each tab is open, and `extras` counts what lies behind the line: 1 for the plus, 2 with the bin.
    public init(style: DockStyle, room: Double, names: [Double], open: [Double], extras: Double) {
        let count = names.count, edge = style == .icons ? 9.0 : 6, gap = style == .icons ? 9.0 : 3, extra = room < 372 ? 42.0 : 48, around = 13.0
        let longest = style == .names ? (names.max() ?? 0) + 12 : 0, free = room - 2 * edge - gap * Double(count - 1) - around - extras * extra - longest
        let tab = min(style == .icons ? 50 : 56, max(30, free / Double(count)))
        var widths = [Double](repeating: tab, count: count)
        if style == .names { for place in 0..<count { widths[place] += open[place] * (names[place] + 12) } }
        self.widths = widths
        var x = edge, lefts: [Double] = []
        for width in widths {
            lefts.append(x)
            x += width + gap
        }
        self.lefts = lefts
        line = x - gap + around / 2
        let first = x - gap + around
        plus = first + (extras - 0.5) * extra
        bin = first + 0.5 * extra
        width = first + extras * extra + edge - 3
    }

    public func middle(of tab: Int) -> Double { lefts[tab] + widths[tab] / 2 }

    /// From where to where the mark reaches when it is at this place. Past the first and the last tab it only goes a few points.
    public func span(at place: Double) -> ClosedRange<Double> {
        let last = lefts.count - 1, low = min(max(0, Int(place.rounded(.down))), last), high = min(low + 1, last), part = min(1, max(0, place - Double(low)))
        let past = place < 0 ? max(-0.12, place) * widths[0] : place > Double(last) ? min(0.12, place - Double(last)) * widths[last] : 0
        let left = lefts[low] + (lefts[high] - lefts[low]) * part + past
        let right = lefts[low] + widths[low] + (lefts[high] + widths[high] - lefts[low] - widths[low]) * part + past
        return max(3, left)...max(max(3, left), right)
    }

    public func middle(at place: Double) -> Double {
        let span = span(at: place)
        return (span.lowerBound + span.upperBound) / 2
    }

    /// The tab under a finger.
    public func tab(at x: Double) -> Int { lefts.indices.min { abs(middle(of: $0) - x) < abs(middle(of: $1) - x) } ?? 0 }
}

/// How large the icons of a dock are: the open one in full, the others a little smaller, and those close to a finger grow.
public enum DockIcon {
    public static let rest = 0.85, grown = 1.42

    /// `far` is how far the finger is, counted in tabs. Nil without a finger.
    public static func size(open: Double, far: Double?, press: Double) -> Double {
        let usual = rest + (1 - rest) * min(1, max(0, open))
        guard let far, press > 0 else { return usual }
        let near = pow(cos(min(1, abs(far) / 2.2) * .pi / 2), 2)
        return usual + (grown - usual) * near * press
    }
}

/// What a dock without glass lies on: how much it blurs what is behind it, and how much of its own colour covers that.
public struct DockGround: Codable, Equatable, Sendable {
    /// 0 is no blur at all.
    public var blur: Double
    /// 1 lets nothing through.
    public var cover: Double

    public static let usual = DockGround(blur: 0.5, cover: 0.55)

    public init(blur: Double, cover: Double) {
        func part(_ value: Double, _ usual: Double) -> Double { value.isFinite ? min(1, max(0, value)) : usual }
        (self.blur, self.cover) = (part(blur, 0.5), part(cover, 0.55))
    }

    /// How far iOS's own blur is turned up. The first half of the way is where most of the difference can be seen.
    public var strength: Double { blur < 0.02 ? 0 : 0.06 + 0.94 * pow(blur, 1.4) }

    /// Without blur, what lies behind would be as sharp as the symbols. So a bit more of its colour covers it then.
    public var tint: Double { min(1, 0.12 + 0.86 * cover + (blur < 0.02 ? 0.1 : 0)) }
}
