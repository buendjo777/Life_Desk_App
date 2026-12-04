import SwiftUI
import DeskKit

/// What part of a Desk screen is in view: its left edge, top edge and width, as fractions of the screen.
struct Camera: Equatable {
    var x: Double
    var y: Double
    var w: Double

    static let wide = Camera(x: 0, y: 0, w: 1)

    init(x: Double, y: Double, w: Double) {
        (self.x, self.y, self.w) = (x, y, w)
    }

    init(_ look: [Double]) {
        self = look.count == 3 ? Camera(x: look[0], y: look[1], w: look[2]) : .wide
    }

    /// Always closing in a little, so the picture never stands quite still.
    func pushed(_ amount: Double) -> Camera {
        let less = w * 0.03 * amount
        return Camera(x: x + less / 2, y: y + less / 2, w: w - less)
    }

    func towards(_ other: Camera, _ share: Double) -> Camera {
        Camera(x: x + (other.x - x) * share, y: y + (other.y - y) * share, w: w + (other.w - w) * share)
    }

    /// Where a place on the screen stands in a view of `size`.
    func place(_ at: [Double], in size: CGSize) -> CGPoint {
        guard at.count == 2 else { return .zero }
        return CGPoint(x: (at[0] - x) / w * size.width, y: (at[1] - y) / w * size.height)
    }
}

/// One moment of the demo, worked out from the time alone, so it can stop and go on anywhere. `web/index.html` has the same sums.
struct DemoShot {
    static let stepTime = 4.6
    /// On a change of screen, the share of the step at which the whole new screen is in view.
    static let wideAt = 0.16

    let step: Int
    /// 0…1 through the step.
    let part: Double
    let camera: Camera
    let screen: String
    /// The screen before this one, while it dissolves.
    let before: String
    let dissolve: Double
    /// The pointer (a fraction of the screen), how much of it shows, and its click: 0…1 as the ring spreads.
    var pointer: [Double]?
    var pointerShows = 0.0
    var click = 0.0
    /// The tick a click has left, and its size.
    var tick: [Double]?
    var tickSize = 0.0

    init(_ steps: [Story.DeskCase.Step], time: Double) {
        let turns = max(time, 0) / Self.stepTime
        step = Int(turns) % steps.count
        part = turns - turns.rounded(.down)
        let now = steps[step], last = steps[(step + steps.count - 1) % steps.count]
        let from = Camera(last.look).pushed(1), to = Camera(now.look).pushed(part)
        screen = now.screen
        before = last.screen
        if screen == before {
            camera = from.towards(to, Self.ease(part, 0, 0.26))
            dissolve = 1
        } else {
            // Pull back to the whole screen, dissolve into the new one, move in.
            camera = part < Self.wideAt ? from.towards(.wide, Self.ease(part, 0, Self.wideAt)) : Camera.wide.towards(to, Self.ease(part, Self.wideAt, 0.42))
            dissolve = Self.ease(part, 0.05, 0.15)
        }
        if last.tick == true, dissolve < 1 { (tick, tickSize) = (last.tap, 1) }
        guard let tap = now.tap, tap.count == 2 else { return }
        // There, the click, and a little way back, so what it did can be seen.
        let way = Self.ease(part, 0.36, 0.58) - 0.14 * Self.ease(part, 0.72, 0.84)
        let start = [camera.x + camera.w * 0.9, camera.y + camera.w * 0.92]
        pointer = [start[0] + (tap[0] - start[0]) * way, start[1] + (tap[1] - start[1]) * way]
        pointerShows = Self.ease(part, 0.34, 0.42) * (1 - Self.ease(part, 0.93, 1))
        click = min(max((part - 0.62) / 0.18, 0), 1)
        if now.tick == true, part > 0.63 { (tick, tickSize) = (tap, Self.ease(part, 0.63, 0.67)) }
    }

    /// 0 before `from`, 1 after `to`, smooth in between.
    static func ease(_ value: Double, _ from: Double, _ to: Double) -> Double {
        let share = min(max((value - from) / (to - from), 0), 1)
        return share * share * (3 - 2 * share)
    }
}

/// The demo's clock. The stage and the diagram under it read the same moment, so they stay together.
@MainActor
@Observable
final class DemoClock {
    private let steps: [Story.DeskCase.Step]
    /// Seconds into the demo when it last stood still, and since when it has been running.
    private var held = DemoShot.wideAt * DemoShot.stepTime
    private var since: Date?
    /// Counts the reader's own jumps: a jump is a cut, not a camera move.
    private(set) var jumps = 0

    init(steps: [Story.DeskCase.Step]) {
        self.steps = steps
    }

    var playing: Bool { since != nil }

    func shot(at date: Date = .now) -> DemoShot {
        DemoShot(steps, time: held + (since.map { max(date.timeIntervalSince($0), 0) } ?? 0))
    }

    func run(_ on: Bool) {
        guard on != playing else { return }
        if let since { held += max(Date.now.timeIntervalSince(since), 0) }
        since = on ? .now : nil
    }

    /// To a step, or to a moment within it. While nothing moves (Reduce Motion), straight to what the step shows.
    func jump(to step: Int, part: Double? = nil) {
        held = (Double(step) + (part ?? (playing ? 0 : 0.9))) * DemoShot.stepTime
        if since != nil { since = .now }
        jumps += 1
    }

    /// Back to the first moment: the whole first screen, before the camera moves in.
    func rewind() {
        held = DemoShot.wideAt * DemoShot.stepTime
        if since != nil { since = .now }
    }
}

/// A Desk screen as the camera sees it.
struct DeskFilm: View {
    let file: String
    let dark: Bool
    let camera: Camera
    let size: CGSize

    var body: some View {
        if let image = ImageCache.shared.image(Resources.screen(file, dark: dark)) {
            Image(nsImage: image).resizable().interpolation(.high)
                .frame(width: size.width / camera.w, height: size.height / camera.w)
                .offset(x: -camera.x / camera.w * size.width, y: -camera.y / camera.w * size.height)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
        } else {
            EmptyState(line: "This screenshot is missing.", hint: file)
        }
    }
}

/// The Desk window that plays its own day. The pointer stops it and shows the other appearance through a lens; a click steps inside.
struct DeskStage: View {
    @Environment(Reader.self) private var reader
    @Environment(\.theme) private var t
    @Environment(\.colorScheme) private var scheme
    @Environment(\.motionOn) private var motionOn
    @Environment(\.sceneActive) private var active
    @Environment(\.controlActiveState) private var activeState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lens: CGPoint?
    let desk: Story.DeskCase

    var body: some View {
        let size = CGSize(width: t.screenHeight * t.screenAspect, height: t.screenHeight)
        let plays = motionOn && !reduceMotion && active && activeState != .inactive && lens == nil && !reader.deskOpen
        // Read here, so a jump is drawn even while the clock stands still.
        let jumps = reader.demo.jumps
        TimelineView(.animation(paused: !reader.demo.playing)) { timeline in
            let shot = reader.demo.shot(at: timeline.date)
            VStack(alignment: .leading, spacing: t.sp8) {
                picture(shot, size, jumps)
                progress(shot)
                VStack(alignment: .leading, spacing: t.sp2) {
                    Text(verbatim: desk.demo.steps[shot.step].text).style(\.bodyStrong, \.ink).lineLimit(1).minimumScaleFactor(t.tightScale)
                    Text(verbatim: desk.screensNote).style(\.caption, \.inkMuted)
                }
            }
            .frame(width: size.width + t.sp4 * 2, alignment: .leading)
        }
        .onChange(of: plays, initial: true) { reader.demo.run(plays) }
        .onChange(of: active) { if !active { reader.demo.rewind() } }
    }

    private func picture(_ shot: DemoShot, _ size: CGSize, _ jumps: Int) -> some View {
        ZStack(alignment: .topLeading) {
            film(shot, size, dark: scheme == .dark)
            if let lens {
                film(shot, size, dark: scheme != .dark)
                    .mask { Circle().frame(width: t.lens, height: t.lens).position(lens) }
                    .overlay { Circle().strokeBorder(t.glassEdge, lineWidth: t.hairline).frame(width: t.lens, height: t.lens).position(lens) }
            }
            if let tick = shot.tick {
                DeskTick(width: size.width / shot.camera.w)
                    .scaleEffect(shot.tickSize)
                    .position(shot.camera.place(tick, in: size))
            }
            if let pointer = shot.pointer {
                let at = shot.camera.place(pointer, in: size)
                Circle().strokeBorder(t.focus, lineWidth: t.stroke)
                    .frame(width: t.ring * shot.click, height: t.ring * shot.click)
                    .opacity(shot.click > 0 ? 1 - shot.click : 0)
                    .position(at)
                PointerArrow().fill(Color.black)
                    .overlay(PointerArrow().stroke(Color.white, style: StrokeStyle(lineWidth: t.hairline + t.hairline, lineJoin: .round)))
                    .frame(width: t.pointer.width, height: t.pointer.height)
                    .scaleEffect(shot.click > 0 && shot.click < 0.4 ? t.pressScale : 1, anchor: .topLeading)
                    .offset(x: at.x, y: at.y)
                    .opacity(shot.pointerShows)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: t.radiusNav))
        .contentShape(RoundedRectangle(cornerRadius: t.radiusNav))
        .id(jumps)
        .transition(.opacity)
        .animation(reduceMotion ? nil : .easeOut(duration: t.entrance), value: jumps)
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case .active(let point): lens = point
            case .ended: lens = nil
            }
        }
        .onTapGesture { reader.openDesk() }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { reader.stage = $0 }
        .overlay(alignment: .bottomTrailing) {
            Button { reader.openDesk() } label: { Label(desk.demo.open, systemImage: "arrow.up.left.and.arrow.down.right") }
                .buttonStyle(.deskPrimary)
                .padding(t.sp12)
        }
        .padding(t.sp4)
        .glass(radius: t.radiusRow, lifts: false, liquid: false)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "A demo of Desk"))
    }

    private func film(_ shot: DemoShot, _ size: CGSize, dark: Bool) -> some View {
        ZStack {
            if shot.dissolve < 1 { DeskFilm(file: shot.before, dark: dark, camera: shot.camera, size: size) }
            DeskFilm(file: shot.screen, dark: dark, camera: shot.camera, size: size).opacity(shot.dissolve)
        }
    }

    /// One thin bar per step: it fills as the step plays, and a click goes to it.
    private func progress(_ shot: DemoShot) -> some View {
        HStack(spacing: t.sp6) {
            ForEach(Array(desk.demo.steps.enumerated()), id: \.offset) { index, step in
                Button { reader.demo.jump(to: index) } label: {
                    GeometryReader { proxy in
                        Capsule().fill(t.line)
                        Capsule().fill(t.focus).frame(width: proxy.size.width * (index < shot.step ? 1 : index == shot.step ? shot.part : 0))
                    }
                    .frame(height: t.stepBar)
                    .padding(.vertical, t.sp6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: step.text))
                .accessibilityAddTraits(index == shot.step ? .isSelected : [])
            }
        }
    }
}

/// A task ticked in Desk, over the round box it has in the list. `width` is how wide the whole screen is drawn.
struct DeskTick: View {
    @Environment(\.theme) private var t
    let width: CGFloat

    var body: some View {
        let side = width * t.tickShare
        Circle().fill(t.good)
            .overlay { Image(systemName: "checkmark").font(.system(size: side * 0.46, weight: .bold)).foregroundStyle(t.canvas) }
            .frame(width: side, height: side)
    }
}

/// The demo's pointer.
struct PointerArrow: Shape {
    func path(in rect: CGRect) -> Path {
        let corners: [(CGFloat, CGFloat)] = [(0, 0), (0, 0.88), (0.31, 0.69), (0.52, 1), (0.75, 0.93), (0.56, 0.62), (1, 0.62)]
        return Path { path in
            path.addLines(corners.map { CGPoint(x: rect.minX + $0.0 * rect.width, y: rect.minY + $0.1 * rect.height) })
            path.closeSubpath()
        }
    }
}
