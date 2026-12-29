import SwiftUI
import DawnlineCore

/// One of the living wallpapers. What never moves is a picture, and everything that lives is painted on top of it.
struct WallpaperScene: View {
    let wallpaper: Wallpaper
    let seconds: Double
    /// How far the day has begun at the end of the street, from 0 to 1. It follows the time of a running task.
    var dawn = 0.3
    /// How far down it is moved, in its own points. Above and below it goes on in its darkest colour.
    var lift = 0.0

    /// The pictures were made for this size, and fill every other one.
    static let size = CGSize(width: 440, height: 956)

    var body: some View {
        GeometryReader { geo in
            let scale = max(geo.size.width / Self.size.width, geo.size.height / Self.size.height)
            layers
                .frame(width: Self.size.width, height: Self.size.height)
                .offset(y: lift)
                .background { VStack(spacing: 0) { Color(hex: wallpaper == .street ? 0x07050E : 0x0A0914); Color(hex: 0x0E0A18) } }
                .clipped()
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityHidden(true)
    }

    private var layers: some View {
        ZStack(alignment: .topLeading) {
            switch wallpaper {
            case .street:
                picture("street-sky")
                paint { $0.dawnBehindTheStreet(dawn) }
                picture("street")
                paint { $0.street(dawn) }
            case .lake:
                picture("lake")
                paint { $0.lake() }
            case .bridge:
                picture("bridge")
                paint { $0.bridge() }
            case .planet:
                picture("planet-sky")
                paint { $0.planet() }
                PlanetLand()
                paint { $0.light(91, 470, 10, .red, 0.6 * max(0, $0.wave(2))) }
            }
        }
    }

    /// Only decoration, so it has no name that could be read out. It has to begin at the top, see `PlanetLand`.
    private func picture(_ name: String) -> some View { Image(decorative: "Wallpapers/\(name)").resizable().frame(width: Self.size.width, height: Self.size.height) }

    private func paint(_ draw: @escaping @MainActor (WallpaperPainter) -> Void) -> some View {
        Canvas { context, _ in draw(WallpaperPainter(context: context, seconds: seconds)) }.frame(width: Self.size.width, height: Self.size.height)
    }
}

/// The land in front of the planet. Painted, not placed as a picture: iOS sorts what is on the screen by where it begins, so a picture that begins in the middle would lie over the buttons for it, although it is behind them. It depends on nothing, so it is painted once.
private struct PlanetLand: View {
    var body: some View {
        Canvas { context, _ in context.draw(context.resolve(Image("Wallpapers/planet-land")), in: CGRect(x: 0, y: 449, width: 440, height: 507)) }
            .frame(width: WallpaperScene.size.width, height: WallpaperScene.size.height)
    }
}

/// Paints what moves. Everything only depends on the time, so it can start and stop anywhere.
@MainActor struct WallpaperPainter {
    let context: GraphicsContext
    let seconds: Double

    enum Ink: UInt32 {
        case white = 0xFFFFFF, orange = 0xFFA873, pink = 0xFF62B8, rose = 0xFFB3DF, blue = 0x74DAF2, yellow = 0xFFDCA0, violet = 0xB98CFF, green = 0x8FE3B0, red = 0xFF7D9C, moon = 0xF4EAFB, sun = 0xFFC79A, night = 0x0C0816, haze = 0xFFC8DC
    }

    private static let level = 512.0

    /// Up and down, `times` in eight seconds. `shift` 0.5 is the other way round.
    func wave(_ times: Double, _ shift: Double = 0) -> Double { sin(2 * .pi * (seconds * times / 8 + shift)) }
    /// How far something is on a way that takes `length` seconds and begins again.
    private func way(_ length: Double, _ shift: Double = 0) -> Double {
        let part = (seconds / length + shift).truncatingRemainder(dividingBy: 1)
        return part < 0 ? part + 1 : part
    }
    /// Always the same number between 0 and 1 for this place.
    private func chance(_ index: Int, _ salt: Int) -> Double {
        let value = sin(Double(index) * 12.9898 + Double(salt) * 78.233) * 43758.5453
        return value - value.rounded(.down)
    }

    private func color(_ ink: Ink, _ opacity: Double) -> GraphicsContext.Shading { .color(Color(hex: ink.rawValue).opacity(min(1, max(0, opacity)))) }
    private func dot(_ x: Double, _ y: Double, _ radius: Double, _ ink: Ink, _ opacity: Double) {
        guard radius > 0, opacity > 0 else { return }
        context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)), with: color(ink, opacity))
    }
    private func bar(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ ink: Ink, _ opacity: Double) {
        guard width > 0, opacity > 0.004 else { return }
        context.fill(Path(roundedRect: CGRect(x: x - width / 2, y: y, width: width, height: height), cornerRadius: height / 2), with: color(ink, opacity))
    }
    /// Light that gets weaker on its way out.
    func light(_ x: Double, _ y: Double, _ radius: Double, _ ink: Ink, _ opacity: Double) {
        guard radius > 0, opacity > 0 else { return }
        let hue = Color(hex: ink.rawValue), strength = min(1, opacity)
        let stops = [Gradient.Stop(color: hue.opacity(strength), location: 0), .init(color: hue.opacity(strength * 0.3), location: 0.45), .init(color: hue.opacity(0), location: 1)]
        context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)), with: .radialGradient(Gradient(stops: stops), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: radius))
    }
    private func twinkle(_ count: Int, _ salt: Int, to end: Double) {
        for index in 0..<count { dot(chance(index, salt) * 440, 50 + chance(index, salt + 1) * (end - 50), 0.9, .white, 0.75 * wave(Double(1 + index % 2), chance(index, salt + 2))) }
    }
    /// Light on wet ground: short lines below each other that swim to the side.
    private func streak(_ x: Double, _ y: Double, _ width: Double, _ length: Double, _ ink: Ink, _ opacity: Double, _ shift: Double) {
        for step in 0..<max(1, Int(length / 6)) {
            let down = Double(step) * 6, wide = width * (0.55 + 0.45 * abs(wave(Double(1 + step % 3), Double(step) * 0.29 + shift))) * (1 + down / length * 0.5)
            bar(x + 1.8 * wave(2, Double(step) * 0.21 + shift), y + down, wide, 2.2, ink, opacity * exp(-down / (length * 0.38)))
        }
    }
    private func shootingStar(every length: Double, _ x: Double, _ y: Double) {
        let part = way(length) * length / 0.9
        guard part < 1 else { return }
        let gone = 1 - pow(1 - part, 3), headX = x - gone * 150, headY = y + gone * 54
        var path = Path()
        path.move(to: CGPoint(x: headX, y: headY))
        path.addLine(to: CGPoint(x: headX + 58, y: headY - 21))
        context.stroke(path, with: .linearGradient(Gradient(colors: [.white.opacity(sin(.pi * part)), .white.opacity(0)]), startPoint: CGPoint(x: headX, y: headY), endPoint: CGPoint(x: headX + 58, y: headY - 21)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
    }

    // MARK: The street

    private struct Sign { let x, y, width, height: Double, ink: Ink }
    private static let signs = [
        Sign(x: 155.7, y: 562, width: 11.3, height: 12.2, ink: .green), Sign(x: 305.7, y: 554, width: 11.3, height: 12.2, ink: .blue),
        Sign(x: 130.1, y: 542.6, width: 16.2, height: 29.2, ink: .orange), Sign(x: 338.9, y: 536, width: 17.8, height: 32.1, ink: .violet),
        Sign(x: 95.3, y: 498.7, width: 22.7, height: 57.4, ink: .pink), Sign(x: 381.8, y: 476.8, width: 27.5, height: 49.6, ink: .blue),
        Sign(x: 42.2, y: 433.2, width: 32.4, height: 58.4, ink: .yellow), Sign(x: 417.8, y: 554.8, width: 27.5, height: 29.6, ink: .pink)
    ]
    /// The shops on both sides, from far to near: how far away each one is, and its light.
    private static let shops: [(away: Double, left: Ink, right: Ink)] = [
        (0.935, .orange, .violet), (0.887, .pink, .orange), (0.825, .blue, .rose), (0.745, .yellow, .blue), (0.643, .violet, .yellow),
        (0.513, .orange, .orange), (0.345, .rose, .pink), (0.115, .blue, .blue), (-0.26, .yellow, .yellow)
    ]
    /// Where all lines of the street meet.
    private static let far = (x: 236.0, y: 600.0)

    func dawnBehindTheStreet(_ dawn: Double) {
        let far = Self.far, breath = 0.5 + 0.5 * wave(1)
        twinkle(24, 9, to: 400)
        light(far.x, far.y - 6, 150 + 190 * dawn, .pink, 0.34 + 0.24 * dawn)
        light(far.x, far.y - 4, 70 + 90 * dawn, .sun, 0.55 + 0.4 * dawn)
        light(far.x, far.y - 4 - 13 * dawn, 34 + 26 * dawn + 5 * breath, .yellow, 0.8)
        dot(far.x, far.y - 4 - 13 * dawn, 11 + 17 * dawn, .white, 0.96)
        // The railway, and a train every now and then.
        context.fill(Path(CGRect(x: far.x - 90, y: far.y - 64, width: 180, height: 2.6)), with: color(.night, 0.86))
        for post in [-46.0, -14, 18, 50] { context.fill(Path(CGRect(x: far.x + post, y: far.y - 62, width: 2, height: 66)), with: color(.night, 0.86)) }
        let ride = way(16) * 16 / 3.4
        guard ride < 1 else { return }
        for car in 0..<4 {
            let x = far.x - 150 + ride * 300 - Double(car) * 25 - 23
            context.fill(Path(roundedRect: CGRect(x: x, y: far.y - 74, width: 23, height: 9.6), cornerRadius: 2.6), with: color(.night, 1))
            for window in 0..<4 { context.fill(Path(CGRect(x: x + 2.4 + Double(window) * 5, y: far.y - 72, width: 3.2, height: 3.4)), with: color(.yellow, 0.95)) }
        }
    }

    func street(_ dawn: Double) {
        let far = Self.far
        light(far.x, far.y + 4, 120 + 150 * dawn, .sun, 0.12 + 0.18 * dawn)
        for (index, shop) in Self.shops.enumerated() {
            let near = Double(index) / 8, y = 814 + (far.y - 814) * shop.away + 2, shift = Double(index) * 0.13
            streak(-48 + (far.x + 48) * shop.away, y, 8 + near * 74, 26 + near * 150, shop.left, 0.22 - 0.05 * near, shift)
            streak(480 + (far.x - 480) * shop.away, y, 8 + near * 74, 26 + near * 150, shop.right, 0.22 - 0.05 * near, shift + 0.4)
        }
        for (index, sign) in Self.signs.enumerated() {
            let shift = Double(index) * 0.171
            light(sign.x, sign.y, 26 + sign.height * 0.85, sign.ink, 0.2 + 0.06 * wave(2, shift))
            streak(sign.x + (far.x - sign.x) * 0.12, far.y + 22 + abs(sign.x - far.x) * 0.42, sign.width * 0.9, 60 + sign.height * 1.1, sign.ink, 0.24, shift)
        }
        streak(far.x, far.y + 3, 20 + 26 * dawn, 300, .sun, 0.42 + 0.3 * dawn, 0)
        walker(dawn)
        for side in 0..<2 {
            for puff in 0..<8 {
                let part = way(4, Double(puff) / 8), x = (side == 0 ? 70 : 392) + (side == 0 ? 18 : -18) * part + 6 * sin(part * 6 + Double(puff))
                dot(x, 700 - part * 120, 6 + part * 26, .haze, 0.05 * (1 - part) * min(1, part * 5))
            }
        }
        rain()
    }

    /// Someone with an umbrella on the way to the light. The further the day, the further away.
    private func walker(_ dawn: Double) {
        let far = Self.far, scale = 1.02 - 0.34 * dawn, step = 1.1 * abs(wave(6))
        let x = far.x + (220 - far.x) * scale, y = far.y + (640 - far.y) * scale + step * scale
        // The picture is cut out around the feet at 220, 640.
        context.draw(context.resolve(Image("Wallpapers/street-walker")), in: CGRect(x: x + (199 - 220) * scale, y: y + (590 - 640) * scale, width: 42 * scale, height: 54 * scale))
    }

    private func rain() {
        for drop in 0..<110 {
            let near = chance(drop, 3), part = way(1.4 - 0.7 * near, chance(drop, 4)), x = chance(drop, 5) * 530 - 20, y = part * 996 - 20, length = 9 + near * 20
            var path = Path()
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x - length * 0.16, y: y + length))
            context.stroke(path, with: color(.moon, 0.04 + 0.13 * near), style: StrokeStyle(lineWidth: 0.7 + near * 0.3, lineCap: .round))
        }
        for ring in 0..<26 {
            let part = way(2.4, chance(ring, 6)), down = pow(chance(ring, 7), 0.7), x = chance(ring, 8) * 440, y = 624 + down * 330, wide = 1 + part * (3 + down * 9), high = 0.3 + part * (0.8 + down * 2.4)
            context.stroke(Path(ellipseIn: CGRect(x: x - wide, y: y - high, width: 2 * wide, height: 2 * high)), with: color(.haze, 0.34 * (1 - part)), style: StrokeStyle(lineWidth: 0.7))
        }
    }

    // MARK: The lake

    func lake() {
        let level = Self.level
        twinkle(26, 19, to: 330)
        shootingStar(every: 23, 390, 130)
        for step in 0..<16 {
            let place = Double(step), y = level + 5 + place * 6.2 + place * place * 0.18, wide = (30 + place * 2.2) * (0.5 + 0.4 * abs(wave(Double(1 + step % 3), place * 0.37)))
            bar(132 + 3 * wave(2, place * 0.23), y, 2 * wide, 1.4, .moon, 0.4 * exp(-place / 9))
        }
        for cloud in 0..<4 {
            let place = Double(cloud), x = 220 + 185 * wave(0.4, place * 0.27)
            var mist = context
            mist.translateBy(x: x, y: 486 + place * 8)
            mist.scaleBy(x: 1, y: 0.075)
            WallpaperPainter(context: mist, seconds: seconds).light(0, 0, 150, .moon, 0.18)
        }
        for puff in 0..<7 {
            let part = way(4, Double(puff) / 7)
            dot(285 + 7 * part * sin(part * 5 + Double(puff)), level - 28 - part * 40, 1.6 + part * 6, .moon, 0.17 * (1 - part) * min(1, part * 6))
        }
    }

    // MARK: The bridge

    private static let lamps: [(x: Double, y: Double)] = [
        (1.8, 387.3), (13.1, 379.9), (24.4, 372), (35.7, 363.8), (47, 355.3), (58.3, 346.3), (69.6, 337.1), (80.9, 327.4), (92.2, 317.4), (104.3, 336.4),
        (116.7, 367.2), (129.1, 394.4), (141.5, 418.2), (153.9, 438.5), (166.3, 455.3), (178.7, 468.7), (191.1, 478.5), (203.5, 484.9), (215.9, 487.8), (228.3, 487.2),
        (240.7, 483.2), (253.1, 475.6), (265.5, 464.6), (277.9, 450.1), (290.3, 432.1), (302.7, 410.7), (315.1, 385.7), (327.5, 357.3), (339.9, 325.4), (351.5, 320.8),
        (362.8, 330.7), (374.1, 340.2), (385.4, 349.3), (396.7, 358.1), (408, 366.6), (419.3, 374.7), (430.6, 382.4), (441.9, 389.7)
    ]
    private static let deck = 478.0

    func bridge() {
        let level = Self.level
        twinkle(22, 31, to: 300)
        for lamp in Self.lamps {
            let glow = 0.55 + 0.45 * wave(1, -lamp.x / 440)
            light(lamp.x, lamp.y, 7, .yellow, 0.55 * glow)
            dot(lamp.x, lamp.y, 1.05, .white, 0.5 + 0.5 * glow)
        }
        for (index, x) in [96.0, 344].enumerated() {
            let glow = max(0, wave(4, Double(index) * 0.5))
            light(x, level - 216, 13, .red, 0.7 * glow)
            dot(x, level - 216, 1.5, .red, glow)
        }
        for car in 0..<12 {
            let back = car % 2 == 1, part = way(9 + Double(car % 3), Double(car) * 0.137), x = back ? 460 - part * 480 : -20 + part * 480, y = Self.deck - (back ? 4.6 : 3)
            bar(x + (back ? 7 : -7), y - 0.6, 14, 1.3, back ? .red : .yellow, 0.4)
            dot(x, y, 1.1, back ? .red : .white, 1)
        }
        for (index, shine) in [(96.0, Ink.blue), (344, .blue), (220, .rose), (300, .yellow), (40, .rose)].enumerated() {
            for step in 0..<13 {
                let place = Double(step), wide = (5 + place * 1.2) * (0.5 + 0.5 * abs(wave(Double(1 + step % 3), place * 0.31 + Double(index) * 0.2)))
                bar(shine.0 + 2.5 * wave(2, place * 0.2 + Double(index) * 0.3), level + 6 + place * 7 + place * place * 0.2, 2 * wide, 1.3, shine.1, 0.4 * exp(-place / 6))
            }
        }
        boat(-45 + way(46) * 530)
    }

    private func boat(_ x: Double) {
        let level = Self.level
        var hull = Path()
        hull.move(to: CGPoint(x: x - 19, y: level + 21))
        hull.addLine(to: CGPoint(x: x + 20, y: level + 21))
        hull.addLine(to: CGPoint(x: x + 14, y: level + 28))
        hull.addLine(to: CGPoint(x: x - 15, y: level + 28))
        hull.closeSubpath()
        hull.addRect(CGRect(x: x - 10, y: level + 14, width: 15, height: 8))
        context.fill(hull, with: color(.night, 1))
        for (place, ink) in [(-7.0, Ink.orange), (-2, .yellow), (17, .blue)] {
            light(x + place, level + 18, 9, ink, 0.6)
            dot(x + place, level + 18, 1, .white, 1)
        }
    }

    // MARK: The planet

    private static let planet = (x: 286.0, y: 386.0, radius: 74.0, tilt: -0.32)

    func planet() {
        let planet = Self.planet
        twinkle(34, 47, to: 400)
        shootingStar(every: 19, 330, 110)
        ring(isFront: false)
        light(planet.x, planet.y, planet.radius + 40 + 6 * wave(1), .haze, 0.4)
        context.draw(context.resolve(Image("Wallpapers/planet")), in: CGRect(x: planet.x - 82, y: planet.y - 82, width: 164, height: 164))
        ring(isFront: true)
        // A small moon goes around it once in a while, and behind it on half of its way.
        let turn = seconds / 40 * 2 * .pi + 2.2, x = planet.x + 132 * cos(turn), y = planet.y - 34 + 24 * sin(turn)
        if sin(turn) > 0 || hypot(x - planet.x, y - planet.y) > planet.radius + 5 {
            dot(x, y, 4.4, .moon, 1)
            dot(x + 1.4, y + 1.2, 3.6, .night, 0.4)
        }
    }

    /// Half of the ring lies behind the planet, the other half in front of it.
    private func ring(isFront: Bool) {
        let planet = Self.planet
        var tilted = context
        tilted.translateBy(x: planet.x, y: planet.y)
        tilted.rotate(by: .radians(planet.tilt))
        for line in 0..<22 where line != 11 && line != 12 {
            let radius = planet.radius * (1.32 + Double(line) * 0.036)
            var path = Path()
            for step in 0...40 {
                let angle = Double(step) / 40 * .pi + (isFront ? 0 : .pi), point = CGPoint(x: radius * cos(angle), y: radius * 0.235 * sin(angle))
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            tilted.stroke(path, with: color(line % 5 == 0 ? .yellow : line % 3 == 0 ? .violet : .haze, 0.2 + 0.32 * abs(sin(Double(line) * 1.7))), style: StrokeStyle(lineWidth: 1.9))
        }
        let stones = WallpaperPainter(context: tilted, seconds: seconds)
        for stone in 0..<46 {
            let part = way(36, Double(stone) * 0.618), angle = part * 2 * .pi
            guard (angle < .pi) == isFront else { continue }
            let radius = planet.radius * (1.33 + Double(stone * 37 % 100) / 100 * 0.76)
            stones.dot(radius * cos(angle), radius * 0.235 * sin(angle), 0.8, .yellow, 0.35 + 0.5 * abs(cos(angle)))
        }
    }
}
