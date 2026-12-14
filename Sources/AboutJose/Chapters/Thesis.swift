import SwiftUI
import DeskKit

/// 02: the atrial fibrillation thesis as a small lab. The pipeline is the navigation: pick a stop and try it.
/// The signal is drawn by the app; the scalograms and the generator's output are real figures from the work.
struct ThesisChapter: View {
    @Environment(Reader.self) private var reader
    @Environment(\.theme) private var t
    let thesis: Story.Thesis

    var body: some View {
        let station = reader.station
        VStack(alignment: .leading, spacing: t.sp12) {
            ChapterHeader(headline: thesis.headline, note: thesis.context).reveal(0)
            stations.reveal(1)
            Group {
                switch thesis.stations.indices.contains(station) ? thesis.stations[station].kind : "" {
                case "transform": TransformStation(words: thesis.transform)
                case "generator": GeneratorStation(words: thesis.generator)
                case "classifier": ClassifierStation(words: thesis.classifier)
                default: SignalStation(strip: thesis.strip)
                }
            }
            .padding(t.sp16)
            .frame(maxWidth: .infinity)
            .frame(height: t.labHeight)
            .glass(lifts: false, liquid: false)
            .id(station)
            .transition(.opacity)
            .reveal(2)
            result.reveal(3)
        }
        .deskAnimation(station)
    }

    /// The pipeline, and the way around the lab.
    private var stations: some View {
        let station = reader.station
        return         HStack(spacing: t.sp8) {
            ForEach(Array(thesis.stations.enumerated()), id: \.offset) { index, stop in
                if index > 0 {
                    Image(systemName: "arrow.right").font(.system(size: t.symbol, weight: .bold)).foregroundStyle(t.inkMuted)
                        .accessibilityHidden(true)
                }
                let chosen = index == station
                Button {
                    reader.station = index
                } label: {
                    VStack(alignment: .leading, spacing: t.sp4) {
                        HStack(spacing: t.sp8) {
                            Text(verbatim: String(index + 1)).style(\.stepNumber, chosen ? \.onFocus : \.ink)
                                .frame(width: t.stepBadge, height: t.stepBadge)
                                .background(chosen ? t.focus : t.tint(.neutral), in: Circle())
                            Text(verbatim: stop.title).style(\.cardTitle, \.ink).lineLimit(1).minimumScaleFactor(t.tightScale)
                        }
                        Text(verbatim: stop.detail).style(\.small, \.inkMuted).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(t.sp12)
                    .frame(maxWidth: .infinity, minHeight: t.stationHeight, maxHeight: .infinity, alignment: .topLeading)
                    .glass(radius: t.radiusRow, fill: chosen ? t.raised : t.surface, tint: chosen ? t.focus.opacity(0.2) : nil)
                    .overlay(RoundedRectangle(cornerRadius: t.radiusRow).strokeBorder(chosen ? t.focus : .clear, lineWidth: t.hairline))
                    .contentShape(RoundedRectangle(cornerRadius: t.radiusRow))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var result: some View {
        HStack(alignment: .center, spacing: t.sp24) {
            Text(verbatim: thesis.resultTitle).style(\.groupTitle, \.ink)
            ForEach(thesis.figures, id: \.self) { figure in
                Figure(figure.value, unit: figure.spacedUnit, caption: figure.caption, captionStyle: \.note)
            }
            Text(verbatim: thesis.finding).style(\.bodyStrong, \.ink).lineSpacing(t.sp2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let url = Web.url(thesis.repoUrl) {
                Button(thesis.repoLabel) { Web.open(url) }.buttonStyle(.deskPrimary)
            }
        }
        .foregroundStyle(t.ink)
        .padding(.horizontal, t.sp20)
        .padding(.vertical, t.sp12)
        .glass(liquid: false)
    }
}

/// Stop 1: the ECG strip, normal or in atrial fibrillation. Drawn by the app.
private struct SignalStation: View {
    @Environment(\.theme) private var t
    @State private var rhythm = Rhythm.af
    let strip: Story.Thesis.Strip

    var body: some View {
        VStack(alignment: .leading, spacing: t.sp10) {
            HStack(spacing: t.sp12) {
                CountedTabs(items: [.init(id: Rhythm.normal, title: strip.normal), .init(id: Rhythm.af, title: strip.af)], selection: $rhythm)
                Text(verbatim: rhythm == .normal ? strip.normalNote : strip.afNote).style(\.small, \.ink).lineLimit(1)
                Spacer(minLength: t.sp8)
                Text(verbatim: strip.disclaimer).style(\.note, \.inkMuted).lineLimit(1)
            }
            ECGStrip(rhythm: rhythm).frame(maxHeight: .infinity)
        }
    }
}

/// The words beside a station's picture.
private struct StationWords: View {
    @Environment(\.theme) private var t
    let caption: String
    var strong: String?
    let figures: [Story.Figure]
    let hint: String

    var body: some View {
        VStack(alignment: .leading, spacing: t.sp10) {
            if let strong {
                Text(verbatim: strong).style(\.smallStrong, \.ink).lineSpacing(t.sp2).fixedSize(horizontal: false, vertical: true)
            }
            Text(verbatim: caption).style(\.small, \.inkMuted).lineSpacing(t.sp2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(alignment: .top, spacing: t.sp20) {
                ForEach(figures, id: \.self) { Figure($0.value, unit: $0.spacedUnit, caption: $0.caption, captionStyle: \.note) }
            }
            .foregroundStyle(t.ink)
            Text(verbatim: hint).style(\.note, \.focus)
        }
        .frame(width: t.labWords, alignment: .leading)
    }
}

/// Stop 2: two real scalograms under one dividing line. Drag it to see regular beats turn irregular.
private struct TransformStation: View {
    @Environment(\.theme) private var t
    @State private var split = 0.5
    let words: Story.Thesis.Transform

    var body: some View {
        HStack(alignment: .top, spacing: t.sp16) {
            GeometryReader { proxy in
                let edge = proxy.size.width * split
                ZStack(alignment: .topLeading) {
                    picture(words.images.last, size: proxy.size)
                    picture(words.images.first, size: proxy.size)
                        .mask(alignment: .leading) { Rectangle().frame(width: edge) }
                    Rectangle().fill(t.glassEdge).frame(width: t.stroke).offset(x: edge - t.stroke / 2)
                    Image(systemName: "arrow.left.and.right")
                        .font(.system(size: t.symbolSmall, weight: .bold)).foregroundStyle(t.onFocus)
                        .frame(width: t.wipeHandle, height: t.wipeHandle)
                        .background(t.focus, in: Circle())
                        .offset(x: edge - t.wipeHandle / 2, y: proxy.size.height / 2 - t.wipeHandle / 2)
                    HStack {
                        Chip(text: words.left).opacity(split > 0.18 ? 1 : 0)
                        Spacer()
                        Chip(text: words.right).opacity(split < 0.82 ? 1 : 0)
                    }
                    .padding(t.sp8)
                    .environment(\.theme, Theme(scheme: .dark, palette: t.palette, solid: true))
                }
                .clipShape(RoundedRectangle(cornerRadius: t.radiusEvent))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { split = max(0.04, min(0.96, $0.location.x / max(proxy.size.width, 1))) })
            }
            .accessibilityLabel(Text(verbatim: "\(words.left), \(words.right)"))
            StationWords(caption: words.caption, figures: words.figures, hint: words.hint)
        }
    }

    @ViewBuilder private func picture(_ name: String?, size: CGSize) -> some View {
        if let name, let image = ImageCache.shared.image(Resources.thesis(name)) {
            Image(nsImage: image).resizable().interpolation(.high).frame(width: size.width, height: size.height)
        } else {
            Rectangle().fill(t.line).frame(width: size.width, height: size.height)
        }
    }
}

/// Stop 3: the generator's own pictures, scrubbed through training.
private struct GeneratorStation: View {
    @Environment(\.theme) private var t
    @State private var epoch: Int
    @State private var playing: Task<Void, Never>?
    let words: Story.Thesis.Generator

    init(words: Story.Thesis.Generator) {
        self.words = words
        _epoch = State(initialValue: max(words.epochs.count - 1, 0))
    }

    var body: some View {
        HStack(alignment: .top, spacing: t.sp16) {
            VStack(alignment: .leading, spacing: t.sp10) {
                ZStack {
                    if words.epochs.indices.contains(epoch), let image = ImageCache.shared.image(Resources.thesis(words.epochs[epoch].file)) {
                        Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: t.radiusNav))
                            .id(epoch)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                HStack(spacing: t.sp12) {
                    Button(words.play, action: play).buttonStyle(.deskSecondary)
                    scrubber
                }
            }
            StationWords(caption: words.caption, strong: words.finding, figures: words.figures, hint: words.hint)
        }
        .deskAnimation(epoch)
        .onDisappear { playing?.cancel() }
    }

    /// A track with one stop per saved epoch; drag along it, or click a stop.
    private var scrubber: some View {
        GeometryReader { proxy in
            let last = max(words.epochs.count - 1, 1)
            let step = (proxy.size.width - t.scrubDot) / CGFloat(last)
            ZStack(alignment: .topLeading) {
                Capsule().fill(t.line).frame(height: t.stroke).offset(y: t.scrubDot / 2 - t.stroke / 2).padding(.horizontal, t.scrubDot / 2)
                Capsule().fill(t.focus).frame(width: CGFloat(epoch) * step, height: t.stroke)
                    .offset(x: t.scrubDot / 2, y: t.scrubDot / 2 - t.stroke / 2)
                ForEach(Array(words.epochs.enumerated()), id: \.offset) { index, stop in
                    VStack(spacing: t.sp4) {
                        Circle().fill(index <= epoch ? t.focus : t.raised)
                            .overlay(Circle().strokeBorder(index <= epoch ? .clear : t.line, lineWidth: t.hairline))
                            .frame(width: t.scrubDot, height: t.scrubDot)
                            .scaleEffect(index == epoch ? 1.3 : 1)
                        Text(verbatim: stop.label).style(\.micro, index == epoch ? \.ink : \.inkMuted).fixedSize()
                    }
                    .frame(width: t.scrubDot)
                    .offset(x: CGFloat(index) * step)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                playing?.cancel()
                epoch = max(0, min(last, Int(((drag.location.x - t.scrubDot / 2) / max(step, 1)).rounded())))
            })
        }
        .frame(height: t.sp32)
    }

    private func play() {
        playing?.cancel()
        playing = Task {
            for index in words.epochs.indices {
                guard !Task.isCancelled else { return }
                epoch = index
                try? await Task.sleep(for: .seconds(t.scrubStep))
            }
        }
    }
}

/// Stop 4: the augmentation experiment as bars. Switch the synthetic data in and watch how little moves.
private struct ClassifierStation: View {
    @Environment(\.theme) private var t
    @State private var synthetic = false
    let words: Story.Thesis.Classifier

    var body: some View {
        HStack(alignment: .top, spacing: t.sp24) {
            VStack(alignment: .leading, spacing: t.sp10) {
                CountedTabs(items: [.init(id: false, title: words.real), .init(id: true, title: words.synthetic)], selection: $synthetic)
                ForEach(words.metrics, id: \.self) { metric in
                    let value = synthetic ? metric.synthetic : metric.real
                    let change = metric.synthetic - metric.real
                    HStack(spacing: t.sp10) {
                        Text(verbatim: metric.name).style(\.smallStrong, \.ink).frame(width: t.metricName, alignment: .leading)
                        ProgressBar(value: value, accent: .focus)
                        Text(verbatim: String(format: "%.3f", value)).style(\.micro, \.ink).contentTransition(.numericText())
                            .frame(width: t.metricValue, alignment: .trailing)
                        Chip(text: String(format: "%+.3f", change), accent: .neutral)
                            .opacity(synthetic ? 1 : 0)
                    }
                    .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 0)
                Text(verbatim: words.caption).style(\.small, \.inkMuted).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: t.sp8) {
                Text(verbatim: words.baselineTitle).style(\.groupTitle, \.ink)
                Text(verbatim: words.baseline).style(\.body, \.ink).lineSpacing(t.sp2).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(t.sp16)
            .frame(width: t.labWords + t.sp32, alignment: .leading)
            .frame(maxHeight: .infinity)
            .glass(radius: t.radiusRow, fill: t.raised, liquid: false)
        }
        .deskAnimation(synthetic)
    }
}
