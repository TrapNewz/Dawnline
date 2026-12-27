import SwiftUI
import DawnlineCore

/// Paints the comet of the theme with wallpapers. Everything only depends on the time.
@MainActor struct NeonPainter {
    let context: GraphicsContext
    let comet: NeonComet
    let seconds: Double
    /// Down to the left: that is where its streams run.
    var angle = 2.36
    var scale = 1.0

    private func wave(_ times: Double, _ shift: Double = 0) -> Double { sin(2 * .pi * (seconds * times / 8 + shift)) }
    private func way(_ times: Double, _ shift: Double) -> Double {
        let part = (seconds * times / 8 + shift).truncatingRemainder(dividingBy: 1)
        return part < 0 ? part + 1 : part
    }
    private func chance(_ index: Int, _ salt: Int) -> Double {
        let value = sin(Double(index) * 12.9898 + Double(salt) * 78.233) * 43758.5453
        return value - value.rounded(.down)
    }

    func paint(at head: Spot) {
        var glowing = context
        glowing.addFilter(.shadow(color: Color(hex: comet.light(0)).opacity(0.75), radius: 6 * scale))
        streams(head, glowing)
        sparks(head)
        halo(head)
        rings(head, isFront: false)
        shards(head, isFront: false)
        body(head)
        shards(head, isFront: true)
        rings(head, isFront: true)
        if comet.rings >= 2, comet.body != .star { bow(head) }
    }

    /// `back` is how far behind the head, `side` how far beside its way.
    private func place(_ head: Spot, _ back: Double, _ side: Double) -> CGPoint {
        CGPoint(x: head.x + (cos(angle) * back - sin(angle) * side) * scale, y: head.y + (sin(angle) * back + cos(angle) * side) * scale)
    }

    private func line(_ from: CGPoint, _ to: CGPoint, _ colour: UInt32, _ opacity: Double, _ width: Double, on layer: GraphicsContext) {
        var path = Path()
        path.move(to: from)
        path.addLine(to: to)
        layer.stroke(path, with: .color(Color(hex: colour).opacity(opacity)), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    /// Each stream has a quiet rail, and packets of light that race along it.
    private func streams(_ head: Spot, _ glowing: GraphicsContext) {
        let wide = comet.size * 0.95 + Double(comet.lanes) * 1.15, start = comet.size * 0.5, slips = NeonComet.isSlipping(at: seconds)
        for lane in 0..<comet.lanes {
            let side = comet.lanes > 1 ? Double(lane) / Double(comet.lanes - 1) * 2 - 1 : 0, colour = comet.light(lane * 7 % comet.lanes)
            let shift = slips && lane % 3 == 0 ? (lane % 2 == 0 ? -9.0 : 9) : 0, end = side * wide * (0.62 + 0.25 * chance(lane, 1)), far = comet.length * (1 - 0.5 * abs(side)) * (0.72 + 0.4 * chance(lane, 2))
            let width = [4.6, 2.6, 1.5][lane % 3] * (1 - 0.35 * abs(side))
            func beside(_ back: Double) -> Double { end * (0.55 + 0.45 * min(1, max(0, (back - start) / max(1, far - start)))) + shift }
            line(place(head, start, beside(start)), place(head, far, beside(far)), colour, 0.2, max(0.8, width * 0.42) * scale, on: context)
            for packet in 0..<(1 + lane % 2) {
                let part = way(Double(2 + lane * 7 % comet.lanes % 3), chance(lane, 3) + Double(packet) / 2), back = start + part * (far - start), long = (26 + 46 * chance(lane, 4)) * (1 - 0.55 * part), stop = min(far, back + long)
                let strength = min(1, part * 7) * pow(1 - part, 0.7)
                guard strength > 0.03 else { continue }
                line(place(head, back, beside(back)), place(head, stop, beside(stop)), colour, strength, width * scale * (1 - 0.45 * part), on: glowing)
            }
        }
    }

    /// Little squares that come loose, or the cloud that the first stage is made of.
    private func sparks(_ head: Spot) {
        for spark in 0..<comet.sparks {
            let part = way(Double(1 + spark % 2), chance(spark, 5)), colour = comet.light(spark)
            var side = (1.6 + chance(spark, 6) * 3) * scale, spot: CGPoint, strength: Double
            if comet.body == .dust {
                let turn = chance(spark, 7) * 2 * .pi + seconds * 2 * .pi / 8 * Double(spark % 2 == 0 ? 1 : 2) * (spark % 3 == 0 ? -1 : 1), far = (9 + 44 * pow(chance(spark, 8), 0.8)) * scale
                spot = CGPoint(x: head.x + far * cos(turn), y: head.y + far * 0.72 * sin(turn))
                strength = 0.45 + 0.55 * abs(wave(Double(1 + spark % 3), chance(spark, 9)))
            } else {
                spot = place(head, comet.size * 0.4 + part * comet.length * 0.92, (chance(spark, 7) * 2 - 1) * (comet.size * 0.7 + 14 + part * 30))
                strength = min(1, part * 8) * (1 - part)
                side *= 1 - 0.6 * part
            }
            context.fill(Path(CGRect(x: spot.x - side / 2, y: spot.y - side / 2, width: side, height: side)), with: .color(Color(hex: colour).opacity(strength)))
        }
    }

    private func halo(_ head: Spot) {
        let radius = comet.size * 2.1 * scale, colour = Color(hex: comet.light(0))
        let stops = [Gradient.Stop(color: colour.opacity(0.6 + 0.08 * wave(2)), location: 0), .init(color: colour.opacity(0.42), location: 0.42), .init(color: colour.opacity(0), location: 1)]
        context.fill(Path(ellipseIn: CGRect(x: head.x - radius, y: head.y - radius, width: 2 * radius, height: 2 * radius)), with: .radialGradient(Gradient(stops: stops), center: CGPoint(head), startRadius: 0, endRadius: radius))
    }

    private func body(_ head: Spot) {
        guard let stone = CutStone(comet.body) else {
            let side = (8 + 1.6 * wave(2)) * scale
            var turned = context
            turned.translateBy(x: head.x, y: head.y)
            turned.rotate(by: .radians(seconds * 2 * .pi / 8))
            return turned.fill(Path(CGRect(x: -side / 2, y: -side / 2, width: side, height: side)), with: .color(.white))
        }
        let sides = stone.seen(spin: seconds * 2 * .pi / 8, lean: comet.body == .star ? 0.25 * wave(1, 0.2) : 0.32, tilt: angle + .pi / 2 + 0.06 * wave(1), shades: comet.shades.count)
        if NeonComet.isSlipping(at: seconds) {
            paint(sides, at: Spot(head.x - 6 * scale, head.y + 1), size: comet.size * scale, flat: 0x5CE1FF)
            paint(sides, at: Spot(head.x + 6 * scale, head.y - 1), size: comet.size * scale, flat: 0xFF5FA8)
        }
        paint(sides, at: head, size: comet.size * scale)
    }

    func paint(_ sides: [CutStone.Side], at middle: Spot, size: Double, flat: UInt32? = nil) {
        for side in sides {
            var path = Path()
            path.addLines(side.corners.map { CGPoint(x: middle.x + $0.x * size, y: middle.y + $0.y * size) })
            path.closeSubpath()
            context.fill(path, with: .color(Color(hex: flat ?? comet.shades[side.shade])))
            if flat == nil { context.stroke(path, with: .color(.white.opacity(side.shade == 0 ? 0.95 : 0.34)), style: StrokeStyle(lineWidth: 0.9, lineJoin: .round)) }
        }
    }

    /// Thin rings with gaps, half behind the stone and half in front of it.
    private func rings(_ head: Spot, isFront: Bool) {
        let first = (comet.body == .star ? 1.32 : 1.62) * comet.size * scale + 7 * scale
        for ring in 0..<comet.rings {
            let radius = first + Double(ring) * 10 * scale, flat = [0.34, 0.42, 0.3][ring % 3], turn = seconds * 2 * .pi / 8 * [1, -1, 2][ring % 3], colour = Color(hex: comet.light(ring + 1))
            var tilted = context
            tilted.translateBy(x: head.x, y: head.y)
            tilted.rotate(by: .radians(angle + .pi / 2 + [0.28, -0.36, 0.95][ring % 3]))
            for (start, end) in [(0.0, 1.5), (1.75, 2.0), (2.2, 3.6), (3.95, 5.7)] {
                var path = Path(), isDrawing = false
                for step in 0...24 {
                    let angle = (start + (end - start) * Double(step) / 24 + turn).truncatingRemainder(dividingBy: 2 * .pi), place = angle < 0 ? angle + 2 * .pi : angle
                    guard (place < .pi) == isFront else { isDrawing = false; continue }
                    let point = CGPoint(x: radius * cos(place), y: radius * flat * sin(place))
                    if isDrawing { path.addLine(to: point) } else { path.move(to: point) }
                    isDrawing = true
                }
                tilted.stroke(path, with: .color(colour.opacity(isFront ? 1 : 0.42)), style: StrokeStyle(lineWidth: (ring == 0 ? 2.3 : 1.5) * scale))
            }
            let dot = (turn + 5.85).truncatingRemainder(dividingBy: 2 * .pi), place = dot < 0 ? dot + 2 * .pi : dot, side = 4.8 * scale
            if (place < .pi) == isFront { tilted.fill(Path(CGRect(x: radius * cos(place) - side / 2, y: radius * flat * sin(place) - side / 2, width: side, height: side)), with: .color(.white)) }
        }
    }

    private func shards(_ head: Spot, isFront: Bool) {
        guard comet.shards > 0, let stone = CutStone(.gem) else { return }
        let radius = comet.size * 1.75 * scale, tilt = angle + .pi / 2 - 0.36
        for shard in 0..<comet.shards {
            let turn = (Double(shard) / Double(comet.shards) * 2 * .pi - seconds * 2 * .pi / 8).truncatingRemainder(dividingBy: 2 * .pi), place = turn < 0 ? turn + 2 * .pi : turn
            guard (place < .pi) == isFront else { continue }
            let x = radius * cos(place), y = radius * 0.42 * sin(place), sides = stone.seen(spin: seconds * .pi / 2 + Double(shard), lean: 0.4, tilt: tilt + Double(shard), shades: comet.shades.count)
            paint(sides, at: Spot(head.x + x * cos(tilt) - y * sin(tilt), head.y + x * sin(tilt) + y * cos(tilt)), size: (shard % 2 == 0 ? 7.6 : 5.6) * scale)
        }
    }

    /// The air it cuts through: two sharp angles in front of it.
    private func bow(_ head: Spot) {
        for index in 0..<2 {
            let part = way(4, Double(index) * 0.5), far = comet.size * (1.55 + 0.75 * part), wide = comet.size * (0.75 + 0.5 * part)
            var path = Path()
            path.move(to: place(head, -far + wide * 0.72, wide))
            path.addLine(to: place(head, -far, 0))
            path.addLine(to: place(head, -far + wide * 0.72, -wide))
            context.stroke(path, with: .color(Color(hex: comet.light(1)).opacity(0.9 * sin(.pi * part))), style: StrokeStyle(lineWidth: 2.2 * scale))
        }
    }
}

/// The comet above the Journey page. It shoots in, and when another stage is chosen, the old one races off while the new one comes from behind.
struct NeonSky: View {
    let stage: Stage
    let isCalm: Bool
    @State private var since = Date.now
    @State private var old: Stage?

    var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / 440
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: isCalm)) { time in
                Canvas { context, _ in
                    var context = context
                    context.scaleBy(x: scale, y: scale)
                    let seconds = isCalm ? 1.5 : time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 72_000), gone = isCalm ? 9 : time.date.timeIntervalSince(since)
                    let home = Spot(258 + 4 * sin(seconds * .pi / 4), 196 + 5 * cos(seconds * .pi / 4))
                    if let old, gone < 0.42 {
                        let way = pow(gone / 0.42, 2.2)
                        var leaving = context
                        leaving.opacity = 1 - min(1, max(0, (gone - 0.3) / 0.12))
                        NeonPainter(context: leaving, comet: NeonComet(old), seconds: seconds, scale: 1.5 - 0.18 * way).paint(at: Spot(home.x + 330 * way, home.y - 316 * way))
                    }
                    let late = old == nil ? 0 : 0.16
                    guard gone > late else { return }
                    let way = 1 - Self.swing((gone - late) * 1.2)
                    NeonPainter(context: context, comet: NeonComet(stage), seconds: seconds, scale: 1.5).paint(at: Spot(home.x - 430 * way, home.y + 412 * way))
                }
            }
        }
        .onChange(of: stage) { before, _ in (old, since) = (before, .now) }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A spring from 0 to 1 that goes a little too far.
    private static func swing(_ time: Double) -> Double {
        guard time < 3 else { return 1 }
        return 1 - exp(-11.3 * time) * (cos(8.5 * time) + 1.33 * sin(8.5 * time))
    }
}

/// A stage as a small sign: only its body.
struct NeonSign: View {
    let stage: Stage
    let isReached: Bool

    var body: some View {
        let comet = NeonComet(stage)
        Canvas { context, size in
            let middle = Spot(Double(size.width) / 2, Double(size.height) / 2)
            guard let stone = CutStone(comet.body) else {
                for (index, dot) in [(0.0, 0.0, 6.0), (10, -7, 3.6), (-9, -9, 3.6), (8, 10, 3), (-12, 6, 2.8)].enumerated() {
                    context.fill(Path(CGRect(x: middle.x + dot.0 - dot.2 / 2, y: middle.y + dot.1 - dot.2 / 2, width: dot.2, height: dot.2)), with: .color(Color(hex: comet.light(index))))
                }
                return
            }
            NeonPainter(context: context, comet: comet, seconds: 0).paint(stone.seen(spin: 0.5, lean: 0.32, tilt: 2.36 + .pi / 2, shades: comet.shades.count), at: middle, size: 11.5 + comet.size * 0.13)
        }
        .frame(width: 38, height: 38)
        .saturation(isReached ? 1 : 0)
        .opacity(isReached ? 1 : 0.5)
        .accessibilityHidden(true)
    }
}

/// The mark behind the chosen tab in this theme. It turns into a small comet, jumps to the next tab and opens up there.
struct NeonTabMark: View {
    @Environment(\.corners) private var corners
    let tabs: [Double]
    let tab: Int
    let width: Double
    let isCalm: Bool
    @State private var from: Int?
    @State private var since = Date.distantPast
    @State private var isMoving = false

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: !isMoving)) { time in
                let gone = isMoving ? time.date.timeIntervalSince(since) : 9, middle = Double(geo.size.height) / 2, end = tabs[tab] - 4, start = from.map { tabs[$0] - 4 } ?? end
                let open = gone >= TabHop.lands ? Self.opening(gone - TabHop.lands) : max(0, 1 - gone / 0.1)
                // The colour fills the whole bar and glides. What can be seen of it is worked out picture by picture, or it would slide over from the old tab.
                Rectangle().fill(Palette.tick).mask {
                    CornerShape(corners.tabMark)
                        .frame(width: max(0, width * open), height: max(0, Double(geo.size.height) * min(1, open)))
                        .position(x: gone >= TabHop.lands ? end : start, y: middle)
                        .transaction { $0.animation = nil }
                }
            }
        }
        .onChange(of: tab) { before, _ in
            guard !isCalm else { return }
            (from, since, isMoving) = (before, .now, true)
        }
        .task(id: since) {
            guard isMoving else { return }
            try? await Task.sleep(for: .seconds(1.1))
            if !Task.isCancelled { isMoving = false }
        }
        .accessibilityHidden(true)
    }

    private static func opening(_ time: Double) -> Double { 1 - exp(-15 * time) * (cos(20 * time) + 0.75 * sin(20 * time)) }
}

/// The small comet on its way from tab to tab. It lies over the bar, because glass cuts off everything at its own edge.
struct NeonTabFlight: View {
    let tabs: [Double]
    let tab: Int
    @State private var from: Int?
    @State private var since = Date.distantPast
    @State private var isMoving = false

    var body: some View {
        GeometryReader { geo in
            if isMoving, let from {
                TimelineView(.animation(paused: false)) { time in
                    Canvas { context, _ in flight(context, TabHop(from: tabs[from], to: tabs[tab]), time.date.timeIntervalSince(since)) }
                }
                .frame(width: geo.size.width, height: 320)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
        }
        .onChange(of: tab) { before, _ in (from, since, isMoving) = (before, .now, true) }
        .task(id: since) {
            guard isMoving else { return }
            try? await Task.sleep(for: .seconds(TabHop.lands + 0.55))
            if !Task.isCancelled { isMoving = false }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func flight(_ context: GraphicsContext, _ hop: TabHop, _ gone: Double) {
        let comet = NeonComet(.comet), part = gone / TabHop.lands, high = 160.0
        func spot(_ part: Double) -> CGPoint { let spot = hop.spot(at: part); return CGPoint(x: spot.x, y: high + spot.y) }
        if part < 1 {
            for step in 0..<24 {
                let place = part - Double(step) * 0.018
                guard place > 0 else { break }
                let one = spot(place), two = spot(place - 0.02), turn = Double(atan2(two.y - one.y, two.x - one.x)) + .pi / 2
                for lane in -2...2 {
                    let side = Double(lane) * 3.4, aside = Spot(side * cos(turn), side * sin(turn)), strength = (1 - Double(step) / 24) * ((step + lane * 3 + 40) % 5 < 3 ? 1 : 0.25)
                    var path = Path()
                    path.move(to: CGPoint(x: one.x + aside.x, y: one.y + aside.y))
                    path.addLine(to: CGPoint(x: two.x + aside.x, y: two.y + aside.y))
                    context.stroke(path, with: .color(Color(hex: comet.light(lane + 2)).opacity(strength)), style: StrokeStyle(lineWidth: lane == 0 ? 3 : 2, lineCap: .round))
                }
            }
            let head = spot(part), before = spot(part - 0.02), tilt = atan2(before.y - head.y, before.x - head.x) + .pi / 2
            if let stone = CutStone(.gem) { NeonPainter(context: context, comet: comet, seconds: 0).paint(stone.seen(spin: gone * 9, lean: 0.32, tilt: tilt, shades: 6), at: Spot(head.x, head.y), size: 13) }
        } else {
            let out = min(1, (gone - TabHop.lands) / 0.5), far = 34 + 34 * (1 - pow(1 - out, 3)), side = 4 * (1 - out)
            for index in 0..<12 {
                let angle = .pi + .pi * (Double(index) + 0.5) / 12
                context.fill(Path(CGRect(x: hop.to + far * 1.25 * cos(angle) - side / 2, y: high + far * sin(angle) - side / 2, width: side, height: side)), with: .color(Color(hex: comet.light(index)).opacity(1 - out)))
            }
        }
    }
}
