import SwiftUI
import DawnlineCore

/// Lets someone choose how everything moves. It goes with every theme, and each choice shows itself.
struct MotionPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ForEach(MotionStyle.allCases, id: \.self) { choice($0) }
                Text("For every button, row and page, in any theme. With Reduce Motion on, your iPhone keeps all of them calm.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.soft)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                    .padding(.top, 6)
            }
            .padding(16)
        }
        .background(Palette.page.ignoresSafeArea())
        .navigationTitle("Animations")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: model.data.motion)
    }

    private func choice(_ style: MotionStyle) -> some View {
        let on = style == model.data.motion
        return Button {
            withAnimation(.move(0.45, bounce: 0.2, in: style)) { model.change { $0.motion = style } }
        } label: {
            VStack(spacing: 16) {
                MotionPicture(style: style)
                VStack(spacing: 2) {
                    HStack(spacing: 6) {
                        Text(style.title).font(.body.weight(on ? .semibold : .medium)).foregroundStyle(Palette.ink)
                        if on { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.tick).transition(.scale.combined(with: .opacity)) }
                    }
                    Text(style.detail).font(.footnote).foregroundStyle(Palette.soft).multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 14)
            .padding(.vertical, 20)
            .onCard(Palette.tile)
            .overlay { CornerShape(corners.card()).strokeBorder(Palette.tick, lineWidth: on ? 2.5 : 0) }
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.97))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(style.title)
        .accessibilityHint(style.detail)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("motion \(style.rawValue)")
    }
}

extension MotionStyle {
    var title: LocalizedStringKey {
        switch self {
        case .original: "Original"
        case .expressive: "Expressive"
        case .snappy: "Snappy"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .original: "Soft and calm"
        case .expressive: "Springs, changing shapes and waves"
        case .snappy: "Quick and straight to the point"
        }
    }
}

/// Three buttons and a symbol that are used again and again, each time in the way of one style.
private struct MotionPicture: View {
    @Environment(\.corners) private var corners
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let style: MotionStyle

    private enum Moment: CaseIterable { case rest, press, done, stays }

    var body: some View {
        Group {
            if reduceMotion || TestSupport.isCalm { picture(.done) } else {
                PhaseAnimator(Moment.allCases) { picture($0) } animation: { moment in
                    switch moment {
                    case .rest: .move(0.5, bounce: 0, in: style).delay(0.9)
                    case .press: .move(0.3, bounce: 0.4, in: style).delay(0.7)
                    case .done: .move(0.35, bounce: 0.4, in: style).delay(0.05)
                    case .stays: .linear(duration: 0.4)
                    }
                }
            }
        }
        .frame(height: 66)
        .accessibilityHidden(true)
    }

    private func picture(_ moment: Moment) -> some View {
        let isDown = moment == .press, isDone = moment == .done || moment == .stays, room: CGFloat = isDown && style.isExpressive ? 8 : 0
        return HStack(spacing: 14) {
            ZStack {
                BlobShape(step: isDone && style.isExpressive ? 1 : 0, forms: [.circle, .cookie]).fill(isDone ? Palette.tick : Palette.quiet)
                Image(systemName: "checkmark").font(.system(size: 20, weight: .bold)).foregroundStyle(Palette.onTick).scaleEffect(isDone ? 1 : 0.3).opacity(isDone ? 1 : 0)
                Image(systemName: "leaf.fill").font(.system(size: 20, weight: .medium)).foregroundStyle(Palette.quietInk).opacity(isDone ? 0 : 1)
            }
            .frame(width: 50, height: 50)
            HStack(spacing: 6) {
                side.padding(.trailing, room)
                CornerShape(style.button(corners, height: 46, isPressed: isDown))
                    .fill(Appearance.shared.isInk ? Palette.tick : Palette.ink)
                    .overlay { Capsule().fill(Palette.onInk.opacity(0.85)).frame(width: 34, height: 5) }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, -room)
                    .scaleEffect(isDown && !style.isExpressive ? style.pressed(0.94) : 1)
                side.padding(.leading, room)
            }
            .frame(height: 46)
        }
        .frame(maxWidth: 290)
    }

    private var side: some View {
        CornerShape(style.button(corners, height: 46, isPressed: false)).fill(Palette.tone).frame(width: 58)
    }
}
