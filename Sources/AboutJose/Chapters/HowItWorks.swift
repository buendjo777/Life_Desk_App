import SwiftUI
import DeskKit

/// How Desk works, as a circuit: a signal runs from box to box in step with the demo above, and back to the start.
/// A click on a box plays its step.
struct HowItWorks: View {
    @Environment(Reader.self) private var reader
    @Environment(\.theme) private var t
    let desk: Story.DeskCase

    var body: some View {
        // Read here, so a jump is drawn even while the clock stands still.
        let _ = reader.demo.jumps
        VStack(alignment: .leading, spacing: t.sp10) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: desk.architectureTitle).style(\.groupTitle, \.ink)
                Spacer()
                Text(verbatim: desk.architectureNote).style(\.small, \.inkMuted)
            }
            TimelineView(.animation(paused: !reader.demo.playing)) { timeline in
                let shot = reader.demo.shot(at: timeline.date)
                VStack(spacing: t.sp2) {
                    HStack(spacing: 0) {
                        ForEach(Array(desk.architecture.enumerated()), id: \.offset) { index, part in
                            box(part, index, glow(index, shot))
                            if let sends = part.sends {
                                wire(sends, travelled(index, shot), shot)
                            }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    wayBack(travelled(desk.architecture.count - 1, shot), shot)
                }
            }
        }
        .padding(t.sp16)
        .glass(lifts: false, liquid: false)
    }

    private func box(_ part: Story.DeskCase.Part, _ index: Int, _ glow: Double) -> some View {
        Button { reader.demo.jump(to: index) } label: {
            VStack(alignment: .leading, spacing: t.sp4) {
                HStack(spacing: t.sp6) {
                    Image(systemName: part.symbol).font(.system(size: t.symbol, weight: .semibold)).foregroundStyle(t.focus)
                        .frame(width: t.sp20, height: t.sp16)
                    Text(verbatim: part.title).style(\.bodyStrong, \.ink)
                }
                Text(verbatim: part.detail).style(\.small, \.inkMuted).fixedSize(horizontal: false, vertical: true)
            }
            .padding(t.sp12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(t.selection.opacity(glow), in: RoundedRectangle(cornerRadius: t.radiusRow))
            .glass(radius: t.radiusRow, fill: t.raised, liquid: false)
            .overlay(RoundedRectangle(cornerRadius: t.radiusRow).strokeBorder(t.focus.opacity(glow), lineWidth: t.hairline))
            .contentShape(RoundedRectangle(cornerRadius: t.radiusRow))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    /// The arrow between two boxes, with what travels along it.
    private func wire(_ label: String, _ travel: Double, _ shot: DemoShot) -> some View {
        Signal(travel: travel, strength: strength(shot), points: { size in
            [CGPoint(x: t.sp8, y: size.height / 2), CGPoint(x: size.width - t.sp8, y: size.height / 2)]
        })
        .overlay {
            Text(verbatim: label).style(\.small, \.inkMuted).lineLimit(1).fixedSize().offset(y: -t.sp12)
        }
        .frame(width: t.wire)
        .accessibilityHidden(true)
    }

    /// The line from the last box back to the first.
    private func wayBack(_ travel: Double, _ shot: DemoShot) -> some View {
        Signal(travel: travel, strength: strength(shot), points: { size in
            let wires = t.wire * CGFloat(desk.architecture.count - 1)
            let half = (size.width - wires) / CGFloat(desk.architecture.count) / 2
            return [CGPoint(x: size.width - half, y: t.sp2), CGPoint(x: size.width - half, y: size.height - t.sp2),
                    CGPoint(x: half, y: size.height - t.sp2), CGPoint(x: half, y: t.sp2)]
        })
        .frame(height: t.wayBack)
        .overlay { Text(verbatim: desk.loop).style(\.small, \.inkMuted).offset(y: -t.sp2) }
    }

    /// How far the signal has got along an arrow: 1 once it has passed. While the first step starts again, the last round fades out.
    private func travelled(_ wire: Int, _ shot: DemoShot) -> Double {
        if shot.step == 0 || wire < shot.step - 1 { return 1 }
        return wire == shot.step - 1 ? DemoShot.ease(shot.part, 0, t.wireShare) : 0
    }

    private func strength(_ shot: DemoShot) -> Double {
        shot.step == 0 ? 1 - DemoShot.ease(shot.part, 0, DemoShot.wideAt) : 1
    }

    /// A box lights up when the signal reaches it and goes dark when the signal moves on.
    private func glow(_ box: Int, _ shot: DemoShot) -> Double {
        if box == shot.step % desk.architecture.count { return shot.step == 0 ? 1 : DemoShot.ease(shot.part, t.wireShare * 0.8, t.wireShare * 1.2) }
        return box == shot.step - 1 ? 1 - DemoShot.ease(shot.part, 0, t.wireShare / 2) : 0
    }
}

/// An arrow with a signal on it: dim, lit as far as the signal has got, and the signal itself as a glowing dot.
private struct Signal: View {
    @Environment(\.theme) private var t
    let travel: Double
    let strength: Double
    let points: (CGSize) -> [CGPoint]

    var body: some View {
        Canvas { context, size in
            let points = points(size)
            guard let start = points.first, let end = points.last, points.count > 1 else { return }
            let path = Path { path in
                path.move(to: start)
                for (corner, next) in zip(points.dropFirst(), points.dropFirst(2)) {
                    path.addArc(tangent1End: corner, tangent2End: next, radius: t.sp12)
                }
                path.addLine(to: end)
            }
            let before = points[points.count - 2]
            let away = atan2(end.y - before.y, end.x - before.x)
            let head = Path { path in
                path.move(to: CGPoint(x: end.x - t.sp6 * cos(away - .pi / 4), y: end.y - t.sp6 * sin(away - .pi / 4)))
                path.addLine(to: end)
                path.addLine(to: CGPoint(x: end.x - t.sp6 * cos(away + .pi / 4), y: end.y - t.sp6 * sin(away + .pi / 4)))
            }
            let pen = StrokeStyle(lineWidth: t.stroke, lineCap: .round, lineJoin: .round)
            context.stroke(path, with: .color(t.inkMuted.opacity(t.wireRest)), style: pen)
            context.stroke(head, with: .color(t.inkMuted.opacity(t.wireRest)), style: pen)
            context.opacity = strength
            let lit = path.trimmedPath(from: 0, to: travel)
            context.stroke(lit, with: .color(t.focus), style: pen)
            if travel >= 1 { context.stroke(head, with: .color(t.focus), style: pen) }
            guard travel > 0, travel < 1, let dot = lit.currentPoint else { return }
            func disc(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: dot.x - radius, y: dot.y - radius, width: radius * 2, height: radius * 2)) }
            context.fill(disc(t.signalGlow), with: .radialGradient(Gradient(colors: [t.focus.opacity(t.tintOpacity * 2), t.focus.opacity(0)]), center: dot, startRadius: 0, endRadius: t.signalGlow))
            context.fill(disc(t.signalDot), with: .color(t.focus))
            context.fill(disc(t.signalDot / 2), with: .color(t.onFocus))
        }
    }
}
