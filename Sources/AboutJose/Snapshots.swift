import SwiftUI
import DeskKit

/// `AboutJose --render-snapshots <dir>`: every chapter, light and dark, at the design size.
@MainActor
enum Snapshots {
    static func run(directory: String) {
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        do {
            let story = try Resources.loadStory().get()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for chapter in Chapter.allCases {
                for scheme in [ColorScheme.light, .dark] {
                    let reader = Reader(story: story, chapter: chapter, isSnapshot: true)
                    let name = "\(chapter.number)-\(chapter.slug)-\(scheme == .dark ? "dark" : "light").png"
                    try Snapshot.render(StoryView().environment(reader), scheme: scheme, to: folder.appendingPathComponent(name))
                }
            }
            // The Thesis lab at each of its other stops.
            for (index, stop) in story.thesis.stations.enumerated().dropFirst() {
                for scheme in [ColorScheme.light, .dark] {
                    let reader = Reader(story: story, chapter: .thesis, isSnapshot: true)
                    reader.station = index
                    try Snapshot.render(StoryView().environment(reader), scheme: scheme,
                                        to: folder.appendingPathComponent("\(Chapter.thesis.number)-thesis-\(stop.kind)-\(scheme == .dark ? "dark" : "light").png"))
                }
            }
            // The ICAI chapter twice more: another project facing the reader, and a bench open.
            for scheme in [ColorScheme.light, .dark] {
                let tone = scheme == .dark ? "dark" : "light"
                let turned = Reader(story: story, chapter: .icai, isSnapshot: true)
                turned.project = 0
                try Snapshot.render(StoryView().environment(turned), scheme: scheme,
                                    to: folder.appendingPathComponent("\(Chapter.icai.number)-icai-turned-\(tone).png"))
                let opened = Reader(story: story, chapter: .icai, isSnapshot: true)
                opened.project = 0
                opened.projectOpen = true
                try Snapshot.render(StoryView().environment(opened), scheme: scheme,
                                    to: folder.appendingPathComponent("\(Chapter.icai.number)-icai-open-\(tone).png"))
            }
            // Inside Desk.
            for scheme in [ColorScheme.light, .dark] {
                let reader = Reader(story: story, chapter: .desk, isSnapshot: true)
                reader.openDesk()
                try Snapshot.render(StoryView().environment(reader), scheme: scheme,
                                    to: folder.appendingPathComponent("\(Chapter.desk.number)-desk-inside-\(scheme == .dark ? "dark" : "light").png"))
            }
            // "Ask the story", answered. The ad is invented and the answer picked by hand: the picture does not need the AI.
            let ad = "Biomedical signal engineer, Basel. ECG signal processing, MATLAB, German and English. Start January 2027. PLC programming is a plus."
            let facts = story.facts
            func check(_ need: String, _ part: String, isClose: Bool = false) -> Answer.Check {
                .init(need: need, fact: facts.first { $0.text.contains(part) }, isClose: isClose)
            }
            let answer = Answer(checks: [check("ECG signal processing", "Cleaning real EMG"), check("MATLAB", "Controllers for"), check("German", "German"), check("English", "English"),
                                         check("Start January 2027", "Internship", isClose: true), .init(need: "PLC programming", fact: nil)])
            for scheme in [ColorScheme.light, .dark] {
                let reader = Reader(story: story, chapter: .next, isSnapshot: true)
                reader.asking = Asking(text: ad, answer: answer) { _, _ in answer }
                reader.askOpen = true
                try Snapshot.render(StoryView().environment(reader), scheme: scheme,
                                    to: folder.appendingPathComponent("\(Chapter.next.number)-next-ask-\(scheme == .dark ? "dark" : "light").png"))
            }
            print("Rendered \(Chapter.allCases.count * 2 + 8 + (story.thesis.stations.count - 1) * 2) snapshots to \(folder.path)")
        } catch {
            fail("Snapshot failed: \((error as? StoryError)?.message ?? error.localizedDescription)")
        }
    }

    /// `AboutJose --render-icon <dir>` writes an `.iconset` for `iconutil` (see `scripts/build-about.sh`).
    static func icon(directory: String) {
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for points in [16, 32, 128, 256, 512] {
                for scale in [1, 2] {
                    let renderer = ImageRenderer(content: AboutIcon(size: CGFloat(points)))
                    renderer.scale = CGFloat(scale)
                    guard let image = renderer.cgImage,
                          let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                    else { throw CocoaError(.fileWriteUnknown) }
                    try png.write(to: folder.appendingPathComponent("icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
                }
            }
        } catch {
            fail("Icon failed: \(error.localizedDescription)")
        }
    }

    /// `AboutJose --render-card <file>` draws the picture for the web page's link preview (see `scripts/build-web.sh`).
    static func card(file: String) {
        do {
            let renderer = ImageRenderer(content: ShareCard(story: try Resources.loadStory().get()))
            guard let image = renderer.cgImage, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { throw CocoaError(.fileWriteUnknown) }
            try png.write(to: URL(fileURLWithPath: file))
        } catch {
            fail("Card failed: \((error as? StoryError)?.message ?? error.localizedDescription)")
        }
    }

    private static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("\(message)\n".utf8))
        exit(1)
    }
}

/// What a chat or a feed shows when somebody shares the page: the name, the opening line and a signal being cleaned.
struct ShareCard: View {
    let story: Story

    var body: some View {
        let t = Theme(scheme: .dark)
        Canvas { context, size in
            let (w, h) = (size.width, size.height)
            let all = Path(CGRect(origin: .zero, size: size))
            context.fill(all, with: .linearGradient(Gradient(colors: t.fieldStops), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            for (colour, radius) in [(t.tide(0.7), 0.95), (t.tideCore(0.7), 0.5)] {
                context.fill(all, with: .radialGradient(Gradient(colors: [colour, colour.opacity(0)]), center: CGPoint(x: w * 0.7, y: h * 1.2),
                                                        startRadius: 0, endRadius: h * radius))
            }
            // The opening's wire: a noisy signal goes into a filter and comes out clean.
            let floor = h * 0.8, filter = w * 0.5, out = filter + 100
            var line = Path()
            line.move(to: CGPoint(x: 0, y: floor))
            for x in stride(from: w * 0.08, through: filter - 40, by: 1.5) {
                let share = (x - w * 0.08) / (filter - 40 - w * 0.08), rim = min(1, share * 14, (1 - share) * 14)
                line.addLine(to: CGPoint(x: x, y: floor - rim * (sin(share * 3 * 2 * .pi) * 24 + BenchSignal.hiss(share * 3) * 34)))
            }
            line.addLine(to: CGPoint(x: filter, y: floor))
            for (x, y) in [(filter, floor - 56), (out, floor), (filter, floor + 56), (filter, floor)] { line.addLine(to: CGPoint(x: x, y: y)) }
            line.move(to: CGPoint(x: out, y: floor))
            for x in stride(from: out + 30, through: w, by: 1) {
                line.addLine(to: CGPoint(x: x, y: floor - sin((x - out - 30) / 150 * 2 * .pi) * 50))
            }
            context.stroke(line, with: .color(t.focus), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
        }
        .overlay(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 24) {
                Text(verbatim: story.name).font(.system(size: 88, weight: .semibold)).tracking(-2.8)
                Text(verbatim: story.opening.line).font(.system(size: 32)).lineSpacing(6).foregroundStyle(t.ink.opacity(0.82))
            }
            .foregroundStyle(t.ink)
            .padding(72)
        }
        .frame(width: 1200, height: 630)
    }
}

/// The app icon, drawn from the theme: the dark field, the tide rising from the bottom edge, and a "J".
struct AboutIcon: View {
    let size: CGFloat

    var body: some View {
        let t = Theme(scheme: .dark)
        let tile = size * t.iconTile
        ZStack {
            Rectangle().fill(LinearGradient(colors: t.fieldStops, startPoint: .top, endPoint: .bottom))
            Circle().fill(t.focus)
                .frame(width: tile, height: tile)
                .offset(y: tile * 0.72)
            Text(verbatim: "J")
                .font(.system(size: tile * 0.5, weight: .semibold))
                .foregroundStyle(t.ink)
                .offset(y: -tile * 0.08)
        }
        .frame(width: tile, height: tile)
        .clipShape(RoundedRectangle(cornerRadius: tile * t.iconCorner, style: .continuous))
        .frame(width: size, height: size)
    }
}
