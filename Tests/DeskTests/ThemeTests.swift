import SwiftUI
import XCTest
@testable import Desk

final class ThemeTests: XCTestCase {
    /// Every text of the instrument look reads at 4.5:1 or better on what it stands on, and every lamp at 3:1, in each colourway.
    func testEveryTextCanBeRead() {
        typealias RGB = (r: Double, g: Double, b: Double)
        func parts(_ color: Color) -> (RGB, alpha: Double) {
            guard let c = NSColor(color).usingColorSpace(.sRGB) else { return ((0, 0, 0), 1) }
            return ((c.redComponent, c.greenComponent, c.blueComponent), c.alphaComponent)
        }
        /// What is seen with `top` over `base`.
        func over(_ top: Color, _ base: RGB, opacity: Double = 1) -> RGB {
            let (c, alpha) = parts(top), a = alpha * opacity
            return (c.r * a + base.r * (1 - a), c.g * a + base.g * (1 - a), c.b * a + base.b * (1 - a))
        }
        func light(_ c: RGB) -> Double {
            func line(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * line(c.r) + 0.7152 * line(c.g) + 0.0722 * line(c.b)
        }
        func ratio(_ text: RGB, _ base: RGB) -> Double {
            let a = light(text), b = light(base)
            return (max(a, b) + 0.05) / (min(a, b) + 0.05)
        }
        for palette in Palette.allCases {
            for scheme in [ColorScheme.light, .dark] {
                for solid in [false, true] {
                    let t = Theme(scheme: scheme, palette: palette, solid: solid, look: .instrument), place = "\(palette.rawValue), \(scheme), solid \(solid)"
                    let sheet = parts(t.canvas).0, panel = parts(t.floating).0
                    for base in [sheet, panel] {
                        for (name, plate) in [("bare", base), ("well", over(t.surface, base)), ("lit", over(t.raised, base))] {
                            for (words, color) in [("ink", t.ink), ("muted", t.inkMuted)] {
                                XCTAssertGreaterThanOrEqual(ratio(over(color, plate), plate), 4.5, "\(words) on \(name), \(place)")
                            }
                        }
                        for (lamp, color) in [("now", t.focus), ("caution", t.caution), ("alert", t.alert), ("good", t.good)] {
                            XCTAssertGreaterThanOrEqual(ratio(over(color, base), base), 3, "\(lamp), \(place)")
                        }
                    }
                    // The clock by the needle, and the row whose details are open.
                    XCTAssertGreaterThanOrEqual(ratio(over(t.focus, sheet), sheet), 4.5, "the clock, \(place)")
                    let open = over(t.selection, sheet)
                    XCTAssertGreaterThanOrEqual(ratio(over(t.onSelection, open), open), 4.5, "open row, \(place)")
                    XCTAssertGreaterThanOrEqual(ratio(over(t.onSelection, open, opacity: t.captionOpacity), open), 4.5, "open row's second line, \(place)")
                    let banner = parts(t.alertFill).0
                    XCTAssertGreaterThanOrEqual(ratio((1, 1, 1), banner), 4.5, "the banner, \(place)")
                }
            }
        }
    }
}
