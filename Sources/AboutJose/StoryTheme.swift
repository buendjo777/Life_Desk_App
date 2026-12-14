import SwiftUI
import DeskKit

/// The tokens only this app needs. Colours, glass and the rest come from DeskKit's `Theme`.
extension Theme {
    // MARK: Type

    var hero: TextStyle { .init(size: 68, weight: .semibold, tracking: -2) }
    var headline: TextStyle { .init(size: 32, weight: .semibold, tracking: -0.8) }
    var lead: TextStyle { .init(size: 21, weight: .regular, tracking: -0.2) }
    /// A title over a group, and a note or a number's caption. The story uses no small capitals (DECISIONS 148).
    var groupTitle: TextStyle { .init(size: 13, weight: .semibold) }
    var note: TextStyle { .init(size: 11.5, weight: .medium) }
    var stepNumber: TextStyle { .init(size: 13, weight: .bold, monoDigits: true) }

    // MARK: Layout

    /// The widest a scene's content grows.
    var storyWidth: CGFloat { 1060 }
    var storyRail: CGFloat { 156 }
    var storyInset: CGFloat { 24 }
    /// Room above a scene for the window's lights and the controls, and below it for the hint.
    var sceneTop: CGFloat { 64 }
    var sceneBottom: CGFloat { 52 }
    var leadWidth: CGFloat { 760 }
    var languagesWidth: CGFloat { 330 }
    var swatch: CGFloat { 26 }
    var swatchCore: CGFloat { 10 }
    var stepBadge: CGFloat { 28 }
    var ecgHeight: CGFloat { 150 }
    var screenHeight: CGFloat { 338 }
    /// The smallest window, and the size the story is laid out at: a smaller window shows it scaled down, whole.
    var storyMinWindow: CGSize { CGSize(width: 960, height: 600) }
    var stageSize: CGSize { CGSize(width: 1280, height: 800) }
    /// Desk is drawn at 1440 × 900.
    var screenAspect: CGFloat { designSize.width / designSize.height }
    var stepHeight: CGFloat { 96 }
    var contactWidth: CGFloat { 560 }
    var tutoringCard: CGFloat { 300 }
    var goalHeight: CGFloat { 168 }

    // MARK: ICAI carousel

    var projectCard: CGSize { CGSize(width: 440, height: 400) }
    var carouselHeight: CGFloat { 470 }
    /// How far apart the cards stand, how much a side card turns away and shrinks, and how see-through it is.
    var carouselStep: CGFloat { 372 }
    var carouselTurn: Double { 42 }
    var carouselSideScale: CGFloat { 0.8 }
    var carouselSideOpacity: Double { 0.62 }
    var carouselPerspective: CGFloat { 0.55 }
    /// Before the reader arrives the cards lie stacked, tipped back; they swing out sideways on arrival.
    var carouselTilt: Double { 58 }
    var carouselStack: CGFloat { 54 }
    var carouselSpring: Double { 0.62 }
    /// The carousel behind an open bench: smaller, dim and out of focus.
    var carouselBack: CGFloat { 0.86 }
    var carouselBackOpacity: Double { 0.28 }
    var depthShadow: CGFloat { 34 }
    var depthShadowY: CGFloat { 18 }
    var depthShadowOpacity: Double { 0.34 }
    var previewHeight: CGFloat { 118 }
    var deepWords: CGFloat { 360 }
    var benchHeight: CGFloat { 250 }
    var dotWide: CGFloat { 22 }

    // MARK: Thesis lab

    var labHeight: CGFloat { 292 }
    var labWords: CGFloat { 250 }
    var stationHeight: CGFloat { 84 }
    var wipeHandle: CGFloat { 30 }
    var scrubDot: CGFloat { 14 }
    var scrubStep: Double { 1.1 }
    var metricName: CGFloat { 84 }
    var metricValue: CGFloat { 52 }

    // MARK: Desk demo

    var stepBar: CGFloat { 3 }
    var pointer: CGSize { CGSize(width: 15, height: 23) }
    var pressScale: CGFloat { 0.86 }
    /// The ring a click leaves.
    var ring: CGFloat { 54 }
    /// Sizes in Desk's own screens, as shares of the screen: a task's round box, and an icon of its sidebar.
    var tickShare: CGFloat { 0.0236 }
    var tabShare: CGSize { CGSize(width: 0.0361, height: 0.04) }
    /// How much of a Desk screen is not its sidebar.
    var deskRoom: Double { 0.93 }
    /// The arrows of the diagram: their length, the way back's depth, how strongly they show at rest, and the signal.
    var wire: CGFloat { 84 }
    var wayBack: CGFloat { 30 }
    var wireRest: Double { 0.45 }
    /// The share of a step the signal takes to travel.
    var wireShare: Double { 0.26 }
    var signalDot: CGFloat { 4 }
    var signalGlow: CGFloat { 14 }
    /// Desk filling the window: the room under it for its words, and how far the page behind it dims.
    var insideFoot: CGFloat { 72 }
    var insideDim: Double { 0.97 }
    var insideSpring: Double { 0.55 }
    var spot: CGFloat { 34 }
    var spotNote: CGFloat { 236 }
    var beaconTime: Double { 1.6 }

    // MARK: Pointer trail

    /// How long a piece of the ribbon lasts, in seconds; how wide it and its glow are at the pointer; and how close together the glow is drawn.
    static var trailLife: Double { 0.55 }
    var trailWidth: CGFloat { 6 }
    var trailGlow: CGFloat { 26 }
    var trailStep: CGFloat { 9 }

    // MARK: Small tricks

    var mapSize: CGSize { CGSize(width: 300, height: 190) }
    var mapDot: CGFloat { 9 }
    var mapPad: CGFloat { 34 }
    var lens: CGFloat { 170 }
    var tiltDegrees: Double { 9 }
    var timelineHeight: CGFloat { 64 }
    var timelineBar: CGFloat { 22 }

    // MARK: Story

    /// The tide on the first scene; it reaches 1 on the last.
    var tideStart: Double { 0.14 }
    var pageTurn: Double { 0.55 }
    /// How long the scroll view must stand still on a scene before that scene becomes the chapter.
    var pageRest: Double { 0.12 }
    var revealStagger: Double { 0.08 }

    // MARK: ECG strip

    var ecgSeconds: Double { 6 }
    var ecgFPS: Double { 30 }
    /// One square of ECG paper, in seconds.
    var ecgGrid: Double { 0.2 }
    var ecgBaseline: CGFloat { 0.66 }
    var ecgGain: CGFloat { 0.5 }
    var ecgTick: CGFloat { 8 }
}
