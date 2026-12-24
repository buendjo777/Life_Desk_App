import Foundation

/// The words of the story, read from `about/story.json`. The layout is code; every sentence is in that file.
struct Story: Decodable {
    /// The launch sequence: the line under the flight, and the word that rises in liquid metal.
    struct Intro: Decodable {
        let line: String
        let word: String
        /// The picture it flies over, in `about/`.
        let picture: String?
    }

    let name: String
    let hint: String
    /// Shown where a contact field is still empty.
    let placeholder: String
    let intro: Intro
    let opening: Opening
    let thesis: Thesis
    let icai: Icai
    let desk: DeskCase
    let tutoring: Tutoring
    let next: Next
    let ask: Ask

    /// The words around "Ask the story". The answers themselves are lines of the story.
    struct Ask: Decodable {
        let button: String
        let title: String
        let note: String
        /// Shown only where questions are kept.
        let saved: String
        let prompt: String
        let send: String
        let reading: String
        let found: String
        let near: String
        let absent: String
        let closest: String
        let missing: String
        let nothing: String
        let failed: String
        let long: String
        let close: String
    }

    struct Figure: Decodable, Hashable {
        let value: String
        var unit: String?
        let caption: String
    }

    struct Item: Decodable, Hashable {
        let title: String
        let detail: String
        var symbol: String?
    }

    struct Opening: Decodable {
        let rail: String
        let line: String
        let degree: String
        let livedTitle: String
        let lived: [Place]
        let languagesTitle: String
        let languages: [Language]
        let mapNote: String

        struct Place: Decodable, Hashable {
            let place: String
            let value: String
            var unit: String?
            let caption: String
            /// Where it is, for the small map.
            let lat: Double
            let lon: Double
        }

        struct Language: Decodable, Hashable {
            let code: String
            let name: String
            let level: String
        }
    }

    struct Thesis: Decodable {
        let rail: String
        let headline: String
        let context: String
        let strip: Strip
        let stations: [Station]
        let transform: Transform
        let generator: Generator
        let classifier: Classifier
        let resultTitle: String
        let figures: [Figure]
        let finding: String
        let repoLabel: String
        let repoUrl: String

        /// One stop of the pipeline: "signal", "transform", "generator" or "classifier".
        struct Station: Decodable, Hashable {
            let kind: String
            let title: String
            let detail: String
        }

        /// Two real scalograms to compare. `images` are names in `about/thesis/`, without ".jpg".
        struct Transform: Decodable {
            let left: String
            let right: String
            let hint: String
            let caption: String
            let figures: [Figure]
            let images: [String]
        }

        /// The generator's output at a few epochs of training.
        struct Generator: Decodable {
            let epochs: [Epoch]
            let play: String
            let hint: String
            let caption: String
            let finding: String
            let figures: [Figure]

            struct Epoch: Decodable, Hashable {
                let label: String
                let file: String
            }
        }

        /// The augmentation experiment: each metric with real data only and with synthetic data added.
        struct Classifier: Decodable {
            let real: String
            let synthetic: String
            let metrics: [Metric]
            let caption: String
            let baselineTitle: String
            let baseline: String

            struct Metric: Decodable, Hashable {
                let name: String
                let real: Double
                let synthetic: Double
            }
        }

        struct Strip: Decodable {
            let normal: String
            let af: String
            let normalNote: String
            let afNote: String
            let disclaimer: String
        }
    }

    struct Icai: Decodable {
        let rail: String
        let headline: String
        let note: String
        let hint: String
        let openLabel: String
        let closeLabel: String
        let projects: [Project]

        struct Project: Decodable, Hashable {
            /// Which bench the project opens: "ultrasound", "biosignal" or "balance".
            let kind: String
            let course: String
            let title: String
            let summary: String
            let tools: [String]
            var figure: Figure?
            let facts: [Item]
            let bench: Bench
        }

        /// The words on a project's bench: one label per control, one caption per label.
        struct Bench: Decodable, Hashable {
            let labels: [String]
            let captions: [String]
            /// Shown while no control is on.
            var idle: String?
            let note: String
        }
    }

    struct DeskCase: Decodable {
        let rail: String
        let headline: String
        let summary: String
        let figures: [Figure]
        let screensNote: String
        let demo: Demo
        let screens: [Screen]
        let architectureTitle: String
        let architectureNote: String
        let architecture: [Part]
        /// The line from the last box back to the first.
        let loop: String
        let platformNote: String
        let repoLabel: String
        let repoUrl: String

        // Places on a screen are fractions of it: across, then down.

        /// The demo that plays by itself: one step per box of the diagram under it, and one for the line back.
        struct Demo: Decodable {
            let open: String
            let close: String
            let hint: String
            let steps: [Step]
        }

        struct Step: Decodable, Hashable {
            let text: String
            let screen: String
            /// What the camera shows: its left edge, top edge and width.
            let look: [Double]
            /// Where the pointer clicks, and whether that leaves a tick.
            var tap: [Double]?
            var tick: Bool?
        }

        struct Screen: Decodable, Hashable {
            let label: String
            /// The tab's snapshot name in `design/screenshots/`, without "-light.png" or "-dark.png". A tab that stays closed has none.
            var file: String?
            /// Its icon in Desk's own sidebar.
            let tab: [Double]
            let text: String
            var spots: [Spot]?
        }

        /// A glowing dot on a screen: what it says when clicked, and whether the click leaves a tick.
        struct Spot: Decodable, Hashable {
            let at: [Double]
            let text: String
            var tick: Bool?
        }

        struct Part: Decodable, Hashable {
            let title: String
            let detail: String
            let symbol: String
            /// What travels along the arrow to the next box.
            var sends: String?
        }
    }

    struct Tutoring: Decodable {
        let rail: String
        let headline: String
        let figures: [Figure]
        let subjects: [Subject]
        let factsTitle: String
        let facts: [Item]

        struct Subject: Decodable, Hashable {
            let name: String
            var detail: String?
            let symbol: String
        }
    }

    struct Next: Decodable {
        let rail: String
        let headline: String
        let goals: [Goal]
        let contactTitle: String
        let timeline: Timeline
        let contact: [Contact]

        /// Months as "2026-12". A span marked `open` has no end yet: it fades out.
        struct Timeline: Decodable {
            let from: String
            let to: String
            let today: String
            let spans: [Span]

            struct Span: Decodable, Hashable {
                let label: String
                let from: String
                let to: String
                var open: Bool?
            }
        }

        struct Goal: Decodable, Hashable {
            let title: String
            let value: String
            let detail: String
        }

        struct Contact: Decodable, Hashable {
            let label: String
            /// Empty until Jose fills it in: the row then shows the placeholder.
            let value: String
            let url: String
            let symbol: String
        }
    }

    func rail(_ chapter: Chapter) -> String {
        switch chapter {
        case .opening: opening.rail
        case .icai: icai.rail
        case .thesis: thesis.rail
        case .desk: desk.rail
        case .tutoring: tutoring.rail
        case .next: next.rail
        }
    }
}

/// The scenes, in reading order.
enum Chapter: Int, CaseIterable, Identifiable {
    case opening, icai, thesis, desk, tutoring, next

    var id: Int { rawValue }
    var number: String { String(format: "%02d", rawValue + 1) }
    var slug: String { String(describing: self) }
}

/// Where the story and the Desk screenshots live: inside the installed app, or in the repo when run from source.
enum Resources {
    /// Sources/AboutJose/Story.swift → the repo root.
    private static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private static func find(bundled: String, repo path: String) -> URL {
        if let url = Bundle.main.resourceURL?.appendingPathComponent(bundled), FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        return repo.appendingPathComponent(path)
    }

    static var story: URL { find(bundled: "story.json", repo: "about/story.json") }

    /// A figure from the thesis, kept in `about/thesis/`.
    static func thesis(_ file: String) -> URL {
        find(bundled: "thesis/\(file).jpg", repo: "about/thesis/\(file).jpg")
    }

    /// The picture the launch sequence flies over.
    static func picture(_ file: String) -> URL { find(bundled: "\(file).jpg", repo: "about/\(file).jpg") }

    /// The launch sequence, shared with the web copy. Its shader sits beside it in `vendor/`.
    static var intro: URL { find(bundled: "web/intro.html", repo: "web/intro.html") }

    /// The website's page version, as `scripts/build-web.sh` made it.
    static var site: URL { find(bundled: "site", repo: "docs/page") }

    /// Each is looked for once: the demo asks for its pictures on every frame.
    @MainActor private static var screens: [String: URL] = [:]
    @MainActor static func screen(_ file: String, dark: Bool) -> URL {
        let name = "\(file)-\(dark ? "dark" : "light")"
        if let url = screens[name] { return url }
        let url = find(bundled: "screens/\(name).avif", repo: "design/screenshots/\(name).png")
        screens[name] = url
        return url
    }

    /// The story, or a sentence saying what is wrong with the file.
    static func loadStory() -> Result<Story, StoryError> {
        do {
            return .success(try JSONDecoder().decode(Story.self, from: Data(contentsOf: story)))
        } catch let error as DecodingError {
            return .failure(StoryError(message: describe(error)))
        } catch {
            return .failure(StoryError(message: error.localizedDescription))
        }
    }

    private static func describe(_ error: DecodingError) -> String {
        func path(_ context: DecodingError.Context) -> String {
            context.codingPath.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }.joined(separator: ".")
        }
        switch error {
        case .keyNotFound(let key, let context): return "Missing \"\(key.stringValue)\" in \(path(context).isEmpty ? "the top level" : path(context))."
        case .typeMismatch(_, let context), .valueNotFound(_, let context): return "Wrong kind of value at \(path(context))."
        case .dataCorrupted(let context): return "The file is not valid JSON. \(context.debugDescription)"
        @unknown default: return error.localizedDescription
        }
    }
}

struct StoryError: Error {
    let message: String
}
