import SwiftUI
import DeskKit

/// Desk, grown from its place on the page until it fills the window. The reader walks around in it:
/// its own sidebar changes the screen, and the glowing dots say what happens there.
struct DeskInside: View, Animatable {
    @Environment(Reader.self) private var reader
    @Environment(\.theme) private var t
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 0 on the page, 1 filling the window.
    var grown: Double

    var animatableData: Double {
        get { grown }
        set { grown = newValue }
    }

    var body: some View {
        GeometryReader { proxy in
            if grown > 0.001 {
                let desk = reader.story.desk
                let screen = desk.screens[reader.deskScreen]
                let origin = proxy.frame(in: .global).origin
                let rect = rect(from: reader.stage.offsetBy(dx: -origin.x, dy: -origin.y), in: proxy.size)
                let open = min(max(grown, 0), 1)
                ZStack {
                    t.canvas.opacity(t.insideDim * open)
                        .contentShape(Rectangle())
                        .onTapGesture { reader.deskOpen = false }
                    // A closed tab has no picture of its own: the first screen stands behind its frosted pane.
                    DeskFilm(file: screen.file ?? desk.screens.lazy.compactMap(\.file).first ?? "", dark: scheme == .dark,
                             camera: reader.demo.shot().camera.towards(.wide, open), size: rect.size)
                        .id(screen.label)
                        .transition(.opacity)
                        .overlay(alignment: .trailing) { if screen.file == nil { closed.frame(width: rect.width * t.deskRoom) } }
                        .overlay { if open > 0.9 { InsideControls(screen: screen, size: rect.size).id(screen.label) } }
                        .clipShape(RoundedRectangle(cornerRadius: t.radiusCard))
                        .overlay(RoundedRectangle(cornerRadius: t.radiusCard).strokeBorder(t.glassEdge, lineWidth: t.hairline))
                        .shadow(color: .black.opacity(scheme == .dark ? t.depthShadowOpacity : t.depthShadowOpacity / 2), radius: t.depthShadow, y: t.depthShadowY)
                        .animation(reduceMotion ? nil : .easeOut(duration: t.entrance), value: screen.label)
                        // The copy on the page takes over at the very end of the way back.
                        .opacity(min(open * 8, 1))
                        .position(x: rect.midX, y: rect.midY)
                    words(desk, screen)
                        .frame(width: rect.width)
                        .opacity(max(open * 2 - 1, 0))
                        .position(x: proxy.size.width / 2, y: proxy.size.height - t.insideFoot / 2)
                }
            }
        }
        .allowsHitTesting(reader.deskOpen)
        .accessibilityAddTraits(reader.deskOpen ? .isModal : [])
    }

    /// Between the stage on the page and as much of the window as the shape of Desk allows.
    private func rect(from stage: CGRect, in room: CGSize) -> CGRect {
        let height = min(room.height - t.sceneTop - t.insideFoot, (room.width - t.sp32 * 2) / t.screenAspect)
        let full = CGRect(x: (room.width - height * t.screenAspect) / 2, y: t.sceneTop, width: height * t.screenAspect, height: height)
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * grown }
        return CGRect(x: mix(stage.minX, full.minX), y: mix(stage.minY, full.minY), width: mix(stage.width, full.width), height: mix(stage.height, full.height))
    }

    private var closed: some View {
        ZStack {
            Rectangle().fill(.regularMaterial)
            Image(systemName: "lock.fill").font(.system(size: t.sp32, weight: .semibold)).foregroundStyle(t.inkMuted)
        }
        .accessibilityHidden(true)
    }

    private func words(_ desk: Story.DeskCase, _ screen: Story.DeskCase.Screen) -> some View {
        HStack(spacing: t.sp16) {
            VStack(alignment: .leading, spacing: t.sp2) {
                HStack(alignment: .firstTextBaseline, spacing: t.sp8) {
                    Text(verbatim: screen.label).style(\.bodyStrong, \.focus)
                    Text(verbatim: screen.text).style(\.bodyStrong, \.ink)
                }
                Text(verbatim: "\(desk.demo.hint) \(desk.screensNote)").style(\.small, \.inkMuted)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            Button(desk.demo.close) { reader.deskOpen = false }.buttonStyle(.deskSecondary)
        }
    }
}

/// What can be clicked on one screen: the nine icons of Desk's own sidebar, and the glowing dots.
private struct InsideControls: View {
    @Environment(Reader.self) private var reader
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered: String?
    @State private var chosen: Story.DeskCase.Spot?
    @State private var ticked: Set<Story.DeskCase.Spot> = []
    let screen: Story.DeskCase.Screen
    let size: CGSize

    var body: some View {
        ZStack {
            ForEach(Array(reader.story.desk.screens.enumerated()), id: \.offset) { index, tab in
                let at = Camera.wide.place(tab.tab, in: size)
                Button { reader.deskScreen = index } label: {
                    RoundedRectangle(cornerRadius: t.radiusNav * size.height / t.designSize.height)
                        .strokeBorder(hovered == tab.label || (tab == screen && tab.file == nil) ? t.focus : .clear, lineWidth: t.stroke)
                        .frame(width: size.width * t.tabShare.width, height: size.height * t.tabShare.height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovered = $0 ? tab.label : hovered == tab.label ? nil : hovered }
                .accessibilityLabel(Text(verbatim: tab.label))
                .accessibilityAddTraits(tab == screen ? .isSelected : [])
                .position(at)
                if hovered == tab.label {
                    note(tab.label)
                        .fixedSize()
                        .frame(width: 0, alignment: .leading)
                        .position(x: at.x + size.width * t.tabShare.width / 2 + t.sp8, y: at.y)
                        .allowsHitTesting(false)
                }
            }
            ForEach(screen.spots ?? [], id: \.self) { spot in
                let at = Camera.wide.place(spot.at, in: size)
                Button { choose(spot) } label: {
                    ZStack {
                        if ticked.contains(spot) {
                            DeskTick(width: size.width).transition(.scale)
                        } else {
                            Beacon(still: reduceMotion)
                        }
                        if !reduceMotion { Sparks(trigger: ticked.contains(spot) ? 1 : 0) }
                    }
                    .frame(width: t.spot, height: t.spot)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: spot.text))
                .position(at)
            }
            if let chosen {
                let at = Camera.wide.place(chosen.at, in: size)
                let half = t.spotNote / 2 + t.sp12
                note(chosen.text)
                    .frame(width: t.spotNote)
                    .position(x: min(max(at.x, half), size.width - half), y: at.y + t.spot + t.sp12)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .deskAnimation(hovered)
        .deskAnimation(chosen)
    }

    private func choose(_ spot: Story.DeskCase.Spot) {
        chosen = chosen == spot ? nil : spot
        if spot.tick == true { ticked.insert(spot) }
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text).style(\.small, \.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, t.sp12)
            .padding(.vertical, t.sp8)
            .background(t.floating, in: RoundedRectangle(cornerRadius: t.radiusNav))
            .overlay(RoundedRectangle(cornerRadius: t.radiusNav).strokeBorder(t.focus, lineWidth: t.hairline))
    }
}

/// A glowing dot that breathes until it is clicked.
private struct Beacon: View {
    @Environment(\.theme) private var t
    let still: Bool

    var body: some View {
        ZStack {
            if still {
                halo.opacity(t.tintOpacity)
            } else {
                halo.phaseAnimator([0.0, 1.0]) { halo, phase in
                    halo.scaleEffect(0.4 + 0.6 * phase).opacity((1 - phase) * t.wireRest * 2)
                } animation: { phase in phase == 0 ? .linear(duration: 0.01) : .easeOut(duration: t.beaconTime) }
            }
            Circle().fill(t.focus).overlay(Circle().strokeBorder(t.onFocus, lineWidth: t.hairline)).frame(width: t.mapDot + t.sp2, height: t.mapDot + t.sp2)
        }
    }

    private var halo: some View {
        Circle().fill(t.focus).frame(width: t.spot, height: t.spot)
    }
}
