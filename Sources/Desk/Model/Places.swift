import Foundation

/// Place names from GeoNames (CC BY 4.0), built by `scripts/build-places.swift` into `data/places.txt`:
/// what makes an all-day event a trip. Read from disk once; Desk never looks a place up online.
enum Places {
    static let names: Set<String> = {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return Set(text.split(separator: "\n").map(String.init))
    }()

    /// Inside `Desk.app`, or the repo when run with `swift run` or tested.
    static let url: URL = {
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("places.txt"),
           FileManager.default.fileExists(atPath: bundled.path) {
            return bundled
        }
        // Sources/Desk/Model/Places.swift → the repo root.
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("data/places.txt")
    }()

    /// Upper case, accents dropped, anything but letters a space: the form the list is written in.
    static func normalize(_ text: String) -> [Substring] {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US")).uppercased()
        let letters = folded.unicodeScalars.map { ("A"..."Z").contains($0) ? Character($0) : " " }
        return String(letters).split(separator: " ")
    }

    /// Whether the text names a place: any run of one to four of its words ("MEGEVE", "Ski in Val Thorens").
    static func named(in text: String, among names: Set<String> = Places.names) -> Bool {
        let words = normalize(text)
        for start in words.indices {
            for length in 1...4 where start + length <= words.count {
                if names.contains(words[start..<start + length].joined(separator: " ")) { return true }
            }
        }
        return false
    }
}
