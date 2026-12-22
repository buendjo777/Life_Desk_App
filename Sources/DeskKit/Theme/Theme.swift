import SwiftUI

/// Every colour, font size, radius and spacing value in the app lives here.
/// Views read tokens through `@Environment(\.theme)`; they never hold literals.
/// To restyle Desk, edit this file.
public struct Theme {
    public var scheme: ColorScheme = .light
    public var density: Density = .compact
    public var palette: Palette = .ember
    /// Opaque surfaces instead of glass: Reduce Transparency or Increase Contrast is on.
    public var solid = false
    public var look: Look = .glass

    public init(scheme: ColorScheme = .light, density: Density = .compact, palette: Palette = .ember, solid: Bool = false, look: Look = .glass) {
        self.scheme = scheme
        self.density = density
        self.palette = palette
        self.solid = solid
        self.look = look
    }

    /// The same theme in dark mode, for a strip that is dark in both modes.
    public var dark: Theme {
        var copy = self
        copy.scheme = .dark
        return copy
    }

    /// The instrument look (Desk): one matte sheet, hairlines, one hot colour. DESIGN.md explains it.
    public var isInstrument: Bool { look == .instrument }
    /// A token's value in each look. About Jose keeps the glass one.
    private func by<Value>(_ glass: @autoclosure () -> Value, _ instrument: @autoclosure () -> Value) -> Value {
        look == .glass ? glass() : instrument()
    }

    private var c: Palette.Colors { palette.colors }
    private var isDark: Bool { scheme == .dark }

    private func pick(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(hex: isDark ? dark : light)
    }

    /// A signal colour, given as (dark mode, light mode).
    private func signal(_ pair: (UInt32, UInt32), shade: Double = 1) -> Color {
        Color(hex: (isDark ? pair.0 : pair.1).shaded(shade))
    }

    // MARK: Palette (Palette.swift holds the hex values; DESIGN.md explains the roles)

    /// The flat colour under the backdrop, and behind sheets.
    public var canvas: Color { by(pick(c.fieldLight[0], c.field[0]), pick(palette.sheet.light, palette.sheet.dark)) }
    public var panel: Color { by(Color(hex: isDark ? c.field[0] : c.deep).opacity(solid ? 1 : isDark ? panelGlassDark : panelGlassLight), floating) }
    /// The slim sidebar while it is open over the page: nearly solid, so the text behind does not show through.
    public var panelOpen: Color { Color(hex: isDark ? c.field[0] : c.deep).opacity(solid ? 1 : sidebarOpenGlass) }
    /// The main button: a white pill on the dark field, a dark one on the light field.
    public var primary: Color { ink }
    public var onPrimary: Color { by(pick(0xFFFFFF, c.field[0]), canvas) }
    public var control: Color { by(isDark ? Color(hex: c.field[2]).opacity(solid ? 1 : raisedGlass) : Color(hex: c.deep), raised) }
    /// A selected row: lighter in light mode, where a strong wash would read as an error.
    private var selectionStrength: Double { isDark ? selectionWash : selectionWash * 0.6 }
    public var panelText: Color { by(Color(hex: c.ink), ink) }
    public var panelMuted: Color { by(Color(hex: c.muted).opacity(captionOpacity), inkMuted) }
    /// Glass: a card or row over the backdrop.
    public var surface: Color {
        if isInstrument { return ink.opacity(solid ? wellFill * 2 : wellFill) }
        if solid { return pick(0xFFFFFF, c.field[1]) }
        // Dark glass is smoked, not frosted: it keeps text legible where the glow sits behind a card.
        return isDark ? Color(hex: c.field[0]).opacity(surfaceGlassDark) : Color.white.opacity(surfaceGlassLight)
    }
    /// Brighter glass: search field, event cards, hover.
    public var raised: Color {
        if isInstrument { return ink.opacity(solid ? hoverFill * 2 : hoverFill) }
        if solid { return pick(0xFFFFFF, c.field[2]) }
        return isDark ? Color(hex: c.field[1].mixed(with: c.field[2], 0.6)).opacity(raisedGlass) : Color.white.opacity(raisedGlassLight)
    }
    /// Opaque: panels that float over other content (the inspector, search results, popovers).
    public var floating: Color { by(pick(0xFFFFFF, c.field[1].mixed(with: c.field[2], 0.5)), pick(0xFFFFFF, palette.sheet.dark.mixed(with: 0xFFFFFF, 0.06))) }
    public var line: Color { by(isDark ? Color.white.opacity(lineGlass) : Color(hex: c.inkLight).opacity(lineGlass), ink.opacity(solid ? lineGlass * 3 : lineGlass)) }
    /// The light edge on glass: brighter at the top, as if lit from above.
    public var glassEdge: Color { Color.white.opacity(isDark ? edgeGlassDark : edgeGlassLight) }
    public var ink: Color { by(pick(c.inkLight, c.ink), pick(0x0B0B0D, 0xF7F7F8)) }
    public var inkMuted: Color { by(pick(c.mutedLight, c.muted), solid ? pick(0x3E3E44, 0xC9C9CF) : pick(0x5C5C64, 0xA1A1A8)) }
    /// The gauge's unlit parts and other marks that are not text.
    public var inkFaint: Color { ink.opacity(solid ? faintInk * 2 : faintInk) }
    /// Text on a tinted glass card: the same ink as everywhere else.
    public var onAccent: Color { ink }
    /// The bright accent: today, selection, the one thing to look at.
    public var focus: Color { by(pick(c.focusLight, c.bright), pick(palette.needle.light, palette.needle.dark)) }
    public var focusDeep: Color { by(pick(c.focusLight.shaded(deepShade), c.bright.shaded(deepShade)), focus) }
    /// Text on a solid `focus` fill.
    public var onFocus: Color { by(pick(0xFFFFFF, c.field[0]), pick(0xFFFFFF, palette.sheet.dark)) }
    /// A selected row: glass washed with the accent.
    public var selection: Color { by(focus.opacity(selectionStrength), ink) }
    /// Text on a selected row: on the instrument's inverted plate it takes the sheet's colour.
    public var onSelection: Color { by(onAccent, canvas) }
    public var caution: Color { signal(c.caution) }
    public var cautionDeep: Color { signal(c.caution, shade: deepShade) }
    public var info: Color { by(signal(c.info), inkMuted) }
    public var infoDeep: Color { by(signal(c.info, shade: deepShade), inkMuted) }
    public var good: Color { signal(c.good) }
    public var goodDeep: Color { signal(c.good, shade: deepShade) }
    public var deep: Color { by(pick(c.deep, c.field[2]), ink) }
    public var deepDeep: Color { by(pick(c.deep.shaded(deepShade), c.field[1]), ink) }
    public var alert: Color { signal(c.alert) }
    /// Behind white text (the banner), in both modes: the dark mode's own red is too light for that.
    public var alertFill: Color { Color(hex: c.alert.1) }
    /// Caution on the sidebar, which is dark in both modes.
    public var panelCaution: Color { by(Color(hex: c.caution.0), caution) }
    /// The sidebar and the round buttons get a hairline border.
    public var panelBorder: Color { isDark ? line : .clear }
    /// The window's traffic lights, drawn only in offscreen snapshots.
    public var lights: [Color] { [Color(hex: 0xFF5F57), Color(hex: 0xFEBC2E), Color(hex: 0x28C840)] }

    /// Colours for categories (Finance), as (light, dark). Each reads on the glass in its mode.
    public static let hues: [(UInt32, UInt32)] = [
        (0xD85A30, 0xF0997B), (0x639922, 0x97C459), (0x378ADD, 0x85B7EB), (0xD4537E, 0xED93B1), (0x7F77DD, 0xAFA9EC), (0x1D9E75, 0x5DCAA5),
        (0xBA7517, 0xEF9F27), (0xE24B4A, 0xF09595), (0x534AB7, 0xCECBF6), (0x888780, 0xB4B2A9), (0x0F6E56, 0x9FE1CB),
    ]

    public func hue(_ index: Int) -> Color {
        if isInstrument { return ink }
        let pair = Self.hues[((index % Self.hues.count) + Self.hues.count) % Self.hues.count]
        return pick(pair.0, pair.1)
    }

    public func fill(_ accent: Accent) -> Color {
        switch accent {
        case .caution: caution
        case .focus: focus
        case .info: info
        case .good: good
        case .deep: deep
        case .alert: alert
        case .neutral: surface
        }
    }

    public func deep(_ accent: Accent) -> Color {
        switch accent {
        case .caution: cautionDeep
        case .focus: focusDeep
        case .info: infoDeep
        case .good: goodDeep
        case .deep: deepDeep
        case .alert: alert
        case .neutral: line
        }
    }

    /// The soft tint behind chips and icon badges.
    public func tint(_ accent: Accent) -> Color {
        if isInstrument { return raised }
        return accent == .neutral ? line.opacity(tintOpacity + tintOpacity) : fill(accent).opacity(tintOpacity)
    }

    /// Text colour on a card washed with the accent.
    public func on(_ accent: Accent) -> Color { ink }

    /// The wash of a stat card: the accent fading across the glass, top left to bottom right.
    public func wash(_ accent: Accent) -> [Color] {
        accent == .neutral ? [.clear, .clear] : [fill(accent).opacity(isDark ? washStrongDark : washStrong), .clear]
    }

    /// The big shape in a stat card: a watermark in the ink, the same on every card.
    /// The light resting on a stat card's glass.
    public var cardLight: Color { Color.white.opacity(solid ? 0 : isDark ? cardLightDark : cardLightLight) }
    /// The shade towards a stat card's foot: thickness.
    public var cardShade: Color { Color.black.opacity(isDark ? cardShadeDark : cardShadeLight) }
    /// A stat card's rim light, in its signal colour (the accent on a neutral card).
    public func rim(_ accent: Accent) -> Color {
        fill(accent == .neutral || accent == .deep ? .focus : accent).opacity(isDark ? rimDark : rimLight)
    }

    public func shape(_ accent: Accent) -> Color {
        ink.opacity(shapeWash)
    }

    // MARK: Backdrop (Shell/Backdrop.swift)

    public var fieldStops: [Color] { by((isDark ? c.field : c.fieldLight).map { Color(hex: $0) }, [pick(palette.sheet.light.mixed(with: 0xFFFFFF, 0.7), palette.sheet.dark.mixed(with: 0xFFFFFF, 0.035)), canvas]) }
    /// Two slow drifts of colour in the field.
    public var auroraCool: Color { Color(hex: isDark ? c.field[2].mixed(with: c.info.0, 0.45) : c.info.0).opacity(isDark ? 0.42 : 0.22) }
    public var auroraWarm: Color { Color(hex: isDark ? c.glow : c.glowLight).opacity(isDark ? 0.07 : 0.22) }
    /// The day's tide: the second strong colour, rising and brightening as today's work gets done.
    public func tide(_ progress: Double) -> Color {
        Color(hex: isDark ? c.glow : c.glowLight).opacity(tideFloor + tideGain * progress)
    }
    /// The tide's core: the bright accent, a sun on the horizon that only shows once work is being done.
    public func tideCore(_ progress: Double) -> Color {
        Color(hex: isDark ? c.bright : c.focusLight.mixed(with: c.glowLight, 0.4)).opacity(tideCoreGain * progress)
    }
    // MARK: Glass

    public let surfaceGlassDark = 0.50
    public let surfaceGlassLight = 0.66
    public let raisedGlass = 0.72
    public let raisedGlassLight = 0.88
    public let panelGlassDark = 0.55
    public let panelGlassLight = 0.94
    public let lineGlass = 0.13
    public let edgeGlassDark = 0.24
    public let edgeGlassLight = 0.95
    public let selectionWash = 0.20
    /// A whisper of the card's accent in one corner; the cards are otherwise the same neutral glass.
    public let washStrong = 0.10
    public let washStrongDark = 0.06
    public let shapeWash = 0.04
    public let cardLightDark = 0.10
    public let cardLightLight = 0.70
    public let cardShadeDark = 0.22
    public let cardShadeLight = 0.035
    public let rimDark = 0.75
    public let rimLight = 0.55
    public let rimWidth: CGFloat = 1
    /// The light's resting place on a card, its travel under the pointer and its reach (in card sizes).
    public let lightRest = UnitPoint(x: 0.12, y: 0)
    public let lightTravel = 0.38
    public let lightReach = 0.85
    public let deepShade = 0.78
    public let tideFloor = 0.34
    public let tideGain = 0.30
    public let tideCoreGain = 0.40

    // MARK: Opacity

    public let tintOpacity = 0.32
    // The instrument look, as shares of the ink.
    public let wellFill = 0.05
    public let hoverFill = 0.08
    public let faintInk = 0.16
    public let dimInk = 0.38
    /// Behind a category symbol: light enough for the symbol in the same colour to read.
    public let hueWash = 0.2
    public let shapeOpacity = 0.55
    public var pastOpacity: Double { by(0.6, 0.5) }
    public let captionOpacity = 0.72
    public let outOfMonthOpacity = 0.32
    public let navIdleOpacity = 0.74
    public let navSelectedFill = 0.07
    public let panelBoxFill = 0.05
    public let onAccentWash = 0.12
    public let onAccentBlock = 0.82
    public let onAccentTrack = 0.35
    /// How far a one-line label may shrink before it truncates (Comfortable density).
    public let tightScale = 0.8

    // MARK: Type (DESIGN.md)

    public var display: TextStyle { by(.init(size: 40, weight: .semibold, tracking: -1.1), .init(size: 42, weight: .semibold, tracking: -1, width: .expanded)) }
    public var title: TextStyle { by(.init(size: 28, weight: .semibold, tracking: -0.7), display) }
    public var section: TextStyle { by(.init(size: 20, weight: .semibold, tracking: -0.2), .init(size: 16, weight: .semibold, tracking: -0.1)) }
    public var brand: TextStyle { by(.init(size: 24, weight: .semibold, tracking: -0.6), .init(size: 24, weight: .semibold, tracking: -0.6, width: .expanded)) }
    public var cardTitle: TextStyle { by(.init(size: 17, weight: .semibold), .init(size: 14, weight: .semibold)) }
    public var figure: TextStyle { by(.init(size: 26, weight: .bold, tracking: -0.4, monoDigits: true), .init(size: 27, weight: .semibold, tracking: -0.8, monoDigits: true, width: .expanded)) }
    public var figureUnit: TextStyle { by(.init(size: 15, weight: .semibold), .init(size: 14, weight: .medium)) }
    public var bigFigure: TextStyle { by(.init(size: 44, weight: .bold, tracking: -1, monoDigits: true), .init(size: 46, weight: .semibold, tracking: -2, monoDigits: true, width: .expanded)) }
    /// The figure of a spec-sheet line, and the gauge's clock.
    public var readout: TextStyle { .init(size: 21, weight: .semibold, tracking: -0.7, monoDigits: true, width: .expanded) }
    /// The number at the end of a row.
    public var rowFigure: TextStyle { by(bodyStrong, .init(size: 16, weight: .semibold, tracking: -0.4, monoDigits: true, width: .expanded)) }
    public var body: TextStyle { .init(size: 14, weight: .regular) }
    public var bodyStrong: TextStyle { .init(size: 14, weight: .semibold) }
    public var rowTitle: TextStyle { by(.init(size: 13.5, weight: .semibold), .init(size: 14, weight: .medium)) }
    public var nav: TextStyle { by(.init(size: 14, weight: .medium), .init(size: 13, weight: .medium)) }
    public var small: TextStyle { by(.init(size: 12, weight: .medium), .init(size: 12.5, weight: .regular)) }
    public var smallStrong: TextStyle { by(.init(size: 12, weight: .semibold), .init(size: 12.5, weight: .medium)) }
    public var chip: TextStyle { by(.init(size: 11.5, weight: .semibold), .init(size: 12.5, weight: .medium, monoDigits: true)) }
    public var caption: TextStyle { by(.init(size: 10, weight: .semibold, tracking: 0.7, uppercase: true), small) }
    public var label: TextStyle { by(.init(size: 10.5, weight: .semibold, tracking: 0.9, uppercase: true), cardTitle) }
    public var micro: TextStyle { by(.init(size: 10, weight: .semibold, monoDigits: true), .init(size: 11, weight: .medium, monoDigits: true)) }
    public var mono: TextStyle { .init(size: 12, weight: .regular, monospaced: true) }
    public var symbol: CGFloat { 15 }
    public var symbolSmall: CGFloat { 12 }
    public var symbolLarge: CGFloat { 18 }

    // MARK: Spacing (8-point grid; Comfortable multiplies by 1.25)

    private func scaled(_ value: CGFloat) -> CGFloat { (value * density.scale).rounded() }
    public var sp2: CGFloat { 2 }
    public var sp4: CGFloat { scaled(4) }
    public var sp6: CGFloat { scaled(6) }
    public var sp8: CGFloat { scaled(8) }
    public var sp10: CGFloat { scaled(10) }
    public var sp12: CGFloat { scaled(12) }
    public var sp16: CGFloat { scaled(16) }
    public var sp20: CGFloat { scaled(20) }
    public var sp24: CGFloat { scaled(24) }
    public var sp32: CGFloat { scaled(32) }

    // MARK: Finance (category rows, insight cards, the spending calendar)

    public var financeLabel: CGFloat { scaled(104) }
    public var financeAmount: CGFloat { scaled(72) }
    public var financeChange: CGFloat { scaled(56) }
    public var insightHeight: CGFloat { scaled(80) }
    public var dayCell: CGFloat { scaled(40) }

    // MARK: Radii

    public var radiusCard: CGFloat { by(24, 16) }
    public var radiusPanel: CGFloat { by(20, 14) }
    public var radiusRow: CGFloat { by(18, 10) }
    public var radiusEvent: CGFloat { by(15, 10) }
    public var radiusNav: CGFloat { by(12, 8) }
    public let radiusSmall: CGFloat = 6
    public let radiusBar: CGFloat = 3

    // Feedback: one turn of a working button, how long a "done" stays, and how small the inspector starts.
    public let turn = 0.9
    public let doneStays = 1.6
    /// The box a message to a parent is edited in, in the side panel.
    public let messageBox: CGFloat = 340
    public let growFrom: CGFloat = 0.08
    public let growResponse = 0.34
    public let growDamping = 0.88

    // MARK: Sizes

    public let designSize = CGSize(width: 1440, height: 900)
    /// Desk's smallest window: fits a 13-inch screen with the Dock showing. Columns and the sidebar scroll below their full height.
    public let minWindow = CGSize(width: 1100, height: 600)
    public let sidebarWidth: CGFloat = 232
    /// The slim sidebar: icons only, until the pointer is over it.
    public let sidebarSlim: CGFloat = 76
    public let sidebarOpenGlass = 0.94
    public let sidebarDamping = 0.86
    public let sidebarInset: CGFloat = 12
    public let railWidth: CGFloat = 336
    public let columnGap: CGFloat = 24
    public let navRow: CGFloat = 36
    /// Fixed in both densities: the sidebar keeps its width, so its insets do not scale.
    public let navGap: CGFloat = 12
    public let navIcon: CGFloat = 20
    public let sidebarPadding: CGFloat = 12
    /// The slim rail's inner width: an icon cell, and exactly the span of the three traffic lights.
    public var navCell: CGFloat { sidebarSlim - 2 * sidebarPadding }
    public let navBar: CGFloat = 3
    public var searchHeight: CGFloat { by(46, 32) }
    /// The search field never gets narrower than this; its scopes fold into a menu first.
    public let searchField: CGFloat = 150
    public var iconButton: CGFloat { by(44, 32) }
    public var statusChip: CGFloat { by(36, 32) }
    public var badge: CGFloat { by(34, 28) }
    public var badgeSmall: CGFloat { by(30, 24) }
    public let dot: CGFloat = 7
    public let calendarDot: CGFloat = 5
    public let calendarCell: CGFloat = 33
    public var calendarToday: CGFloat { by(31, 28) }
    public let weekColumn: CGFloat = 40
    public let eventCard: CGFloat = 47
    public let timeColumn: CGFloat = 44
    public var track: CGFloat { by(8, 3) }
    public let hairline: CGFloat = 1
    public let stroke: CGFloat = 2
    public var runwayDot: CGFloat { by(12, 9) }
    public let stripBar: CGFloat = 18
    public var streakCell: CGFloat { by(34, 28) }
    public let donut: CGFloat = 132
    public var donutLine: CGFloat { by(22, 10) }
    public let ring: CGFloat = 104
    public var ringLine: CGFloat { by(12, 6) }
    public let chartHeight: CGFloat = 150
    public var boardCardMin: CGFloat { by(96, 76) }
    public let lightSize: CGFloat = 12
    public let lightGap: CGFloat = 8
    public let summaryWidth: CGFloat = 700
    public let settingsWidth: CGFloat = 520
    public let customiseWidth: CGFloat = 372
    public let welcomeText: CGFloat = 460
    public let swatch: CGFloat = 18

    // MARK: The instrument (Desk/Shell/Gauge.swift, TopBar.swift)

    /// The bar across the top: the window's lights, the tabs, the last run and the buttons.
    public let barHeight: CGFloat = 52
    public let barLights: CGFloat = 20
    public let barGroupGap: CGFloat = 14
    /// The page: its side margins, the gap between its columns and between its sections, the widest it gets,
    /// and the width under which two columns take the place of three.
    public let margin: CGFloat = 40
    public let gutter: CGFloat = 40
    public let columnMax: CGFloat = 28
    public let programmeMin: CGFloat = 260
    public let sectionGap: CGFloat = 36
    public let pageMax: CGFloat = 1680
    public let narrowPage: CGFloat = 1240
    public let inspectorWidth: CGFloat = 400
    public let searchPanel: CGFloat = 640
    /// The gauge takes this share of the window's height, within these sizes; its type is set for `gauge`.
    public let gaugeShare: CGFloat = 0.385
    public let gaugeMin: CGFloat = 256
    public let gaugeMax: CGFloat = 348
    public let gauge: CGFloat = 312
    /// Where the scale starts (clockwise from 3 o'clock) and how far it runs: open at the bottom, like a car's.
    public let gaugeStart = 135.0
    public let gaugeSweep = 270.0
    /// How far behind the needle its light reaches, in degrees.
    public let gaugeTail = 78.0
    public let gaugeStepGap = 1.6
    public let tailOpacity = 0.42
    public var needleGlow: Double { isDark ? 0.7 : 0 }
    /// The needle swings to a new reading with a little overshoot, as a heavy one does.
    public let needleResponse = 0.75
    public let needleDamping = 0.72
    public let ignition = 0.65
    /// The gauge's face, lit from above, and the light and the shade on its bezel.
    public var dial: [Color] { isDark ? [Color.white.opacity(0.06), Color.white.opacity(0.012)] : [.white, Color.white.opacity(0.5)] }
    public var dialShadow: Double { isDark ? 0 : 0.07 }
    public var bezelLight: Color { isDark ? Color.white.opacity(0.62) : Color.black.opacity(0.4) }
    public var bezelShade: Color { isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.09) }
    /// The icon tile as a share of the canvas, and its corner as a share of the tile (macOS icon grid).
    public let iconTile: CGFloat = 0.8
    public let iconCorner: CGFloat = 0.225
    public let shadowRadius: CGFloat = 18
    public let shadowY: CGFloat = 6
    public let shadowOpacity = 0.18

    public var rowHeight: CGFloat { density == .compact ? by(52, 50) : by(60, 60) }
    /// Between the rows of a list: glass rows stand apart, the instrument's rows share a hairline.
    public var rowGap: CGFloat { by(sp8, 0) }
    public var cardTall: CGFloat { by(scaled(214), 0) }
    public var cardShort: CGFloat { by(scaled(136), 0) }
    /// Rows shown before "show all": Comfortable shows up to two fewer.
    public var listRows: Int { density == .compact ? 6 : 4 }
    public var todayRows: Int { density == .compact ? 3 : 2 }

    // MARK: Motion

    public let motion: Double = 0.18
    /// Hover: a card rises a little and its shadow grows.
    public let liftScale = 1.012
    public let liftRise: CGFloat = 2
    public let liftResponse = 0.3
    public let liftDamping = 0.8
    /// The shape inside a stat card drifts this far towards the pointer.
    /// Sections fade up one after another when a tab opens.
    public let entranceRise: CGFloat = 12
    public let entrance = 0.36
    public let entranceStagger = 0.045
    public let entranceMaxDelay = 0.27
    /// Bars and rings fill when they appear.
    public let fillIn = 0.7
    /// A tick: eight sparks fly out.
    public let sparks = 8
    public let sparkSize: CGFloat = 4
    public let sparkReach: CGFloat = 20
    public let sparkTime = 0.5
    /// The backdrop: frames per second, and how fast the colours drift.
    public let backdropFPS = 20.0
    public let drift = 1.0
    public let driftUrgent = 1.7
    /// The tide a snapshot is drawn with (the demo has no ticks made "today").
    public let showcaseTide = 0.6
    public let tideSettle = 1.4

    // MARK: Timing

    public let clockTick = 60
    public let syncMinutes = 15
}

public enum Density: String, CaseIterable, Codable, Identifiable {
    case compact, comfortable
    public var id: String { rawValue }
    public var scale: CGFloat { self == .compact ? 1 : 1.25 }
    public var title: String { self == .compact ? "Compact" : "Comfortable" }
}

public enum Accent: String, CaseIterable {
    case caution, focus, info, good, deep, alert, neutral
}

/// Which design the tokens describe. The look is code, not a preference: each app sets its own.
public enum Look { case glass, instrument }

public struct TextStyle {
    public var size: CGFloat
    public var weight: Font.Weight
    public var tracking: CGFloat = 0
    public var uppercase = false
    public var monoDigits = false
    public var monospaced = false
    /// SF Pro's own wide cut, for titles and numbers.
    public var width: Font.Width = .standard

    public init(size: CGFloat, weight: Font.Weight, tracking: CGFloat = 0, uppercase: Bool = false,
                monoDigits: Bool = false, monospaced: Bool = false, width: Font.Width = .standard) {
        self.size = size
        self.weight = weight
        self.tracking = tracking
        self.uppercase = uppercase
        self.monoDigits = monoDigits
        self.monospaced = monospaced
        self.width = width
    }

    public var font: Font {
        var base = Font.system(size: size, weight: weight, design: monospaced ? .monospaced : .default)
        if width != .standard { base = base.width(width) }
        return monoDigits ? base.monospacedDigit() : base
    }
}

public extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme()
}

public extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

private struct Styled: ViewModifier {
    @Environment(\.theme) private var t
    let style: KeyPath<Theme, TextStyle>
    let color: KeyPath<Theme, Color>?

    func body(content: Content) -> some View {
        let s = t[keyPath: style]
        let styled = content
            .font(s.font)
            .tracking(s.tracking)
            .textCase(s.uppercase ? .uppercase : nil)
        if let color {
            styled.foregroundStyle(t[keyPath: color])
        } else {
            styled
        }
    }
}

public extension View {
    /// Applies a type token and, optionally, a colour token.
    /// Without a colour the text inherits the foreground of its card.
    func style(_ style: KeyPath<Theme, TextStyle>, _ color: KeyPath<Theme, Color>? = nil) -> some View {
        modifier(Styled(style: style, color: color))
    }

    /// Whether the chosen row's details are open (or about to be): then its plate is inverted. Otherwise the row is
    /// only where the keyboard stands, and its plate stays soft. The instrument look alone tells them apart.
    func selectionOpen(_ open: Bool) -> some View { environment(\.selectionOpen, open) }

    /// 180 ms ease-out on selection changes; nothing when Reduce Motion is on.
    func deskAnimation<V: Equatable>(_ value: V) -> some View {
        modifier(DeskAnimation(value: value))
    }
}

private struct DeskAnimation<V: Equatable>: ViewModifier {
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let value: V

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : .easeOut(duration: t.motion), value: value)
    }
}

private struct SelectionOpenKey: EnvironmentKey { static let defaultValue = true }

public extension EnvironmentValues {
    var selectionOpen: Bool {
        get { self[SelectionOpenKey.self] }
        set { self[SelectionOpenKey.self] = newValue }
    }
}

/// Which row the open details came from. Two rows can stand for one thing; only the one that was clicked is drawn open.
@Observable @MainActor public final class OpenRow {
    public var id: UUID?
    nonisolated public init() {}
}

private struct OpenRowKey: EnvironmentKey { static let defaultValue: OpenRow? = nil }
private struct InvertedKey: EnvironmentKey { static let defaultValue = false }

public extension EnvironmentValues {
    var openRow: OpenRow? {
        get { self[OpenRowKey.self] }
        set { self[OpenRowKey.self] = newValue }
    }
    /// On an open row's plate, where text and buttons take the sheet's colour.
    var inverted: Bool {
        get { self[InvertedKey.self] }
        set { self[InvertedKey.self] = newValue }
    }
}

/// Where the open row is on the page, so that its details can stand beside it.
public struct OpenRowFrame: PreferenceKey {
    public static let defaultValue: [Anchor<CGRect>] = []
    public static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) { value += nextValue() }
}

public extension View {
    /// The details of what is open stand beside this view.
    func detailsStandBeside(_ open: Bool) -> some View {
        anchorPreference(key: OpenRowFrame.self, value: .bounds) { open ? [$0] : [] }
    }
}
