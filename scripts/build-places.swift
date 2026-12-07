// Builds data/places.txt, the place names Desk looks for in trip titles, from GeoNames' cities1000.txt
// (https://download.geonames.org/export/dump/, CC BY 4.0). Run: swift scripts/build-places.swift cities1000.txt data/places.txt
// Towns of 15,000+ keep their names in other languages too (Lisboa, Ginebra). Smaller towns keep their own name only.
// Names that are ordinary words in English, Spanish, French, German, Italian or Portuguese are mostly left out (see below).
import AppKit

func normalize(_ s: String) -> String {
    let folded = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US")).uppercased()
    let letters = folded.unicodeScalars.map { ("A"..."Z").contains($0) ? Character($0) : " " }
    return String(letters).split(separator: " ").joined(separator: " ")
}

let latin = CharacterSet.letters.subtracting(CharacterSet(charactersIn: "\u{0370}"..."\u{FFFF}")).union(CharacterSet(charactersIn: "ÀÁÂÃÄÅÆÇÈÉÊËÌÍÎÏÑÒÓÔÕÖØÙÚÛÜÝàáâãäåæçèéêëìíîïñòóôõöøùúûüýÿœŒß' -."))
let checker = NSSpellChecker.shared
let languages = ["en", "es", "fr", "de", "it", "pt_PT"].filter { checker.availableLanguages.contains($0) }
/// The languages in which the name is an ordinary word.
func wordIn(_ name: String) -> Set<String> {
    let lower = name.lowercased()
    return Set(languages.filter { lang in
        checker.checkSpelling(of: lower, startingAt: 0, language: lang, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
    })
}
func usable(_ raw: String) -> String? {
    guard raw.unicodeScalars.allSatisfy({ latin.contains($0) }) else { return nil }
    let n = normalize(raw)
    let words = n.split(separator: " ")
    guard n.replacingOccurrences(of: " ", with: "").count >= 4, words.count <= 4 else { return nil }
    return n
}

let args = CommandLine.arguments
let text = try String(contentsOfFile: args[1], encoding: .utf8)
var names = Set<String>()
var checked: [String: Set<String>] = [:]
for line in text.split(separator: "\n") {
    let f = line.split(separator: "\t", omittingEmptySubsequences: false)
    guard f.count > 14 else { continue }
    let population = Int(f[14]) ?? 0
    // Its own name, the first part of a joined one (Chamonix of Chamonix-Mont-Blanc), then its names in other languages.
    let own = [String(f[1]), String(f[2])]
    let parts = own.compactMap { $0.contains("-") ? String($0.split(separator: "-")[0]) : nil }
    let others = population >= 15000 ? f[3].split(separator: ",").map(String.init) : []
    for (c, kind) in own.map({ ($0, 0) }) + parts.map({ ($0, 1) }) + others.map({ ($0, 2) }) {
        guard let n = usable(c) else { continue }
        // When a name that is also an ordinary word stays:
        // - a city of 1,000,000+ keeps its own name whatever it means;
        // - a town of 15,000+ keeps its own name unless it is an English or Spanish word, the languages his titles are in
        //   (Holiday, Spring and Pueblo go);
        // - a city of 100,000+ keeps a foreign name that is a word in one language only, not English (Ginebra, Spanish for gin);
        // - everything else must be no word at all (Puente of Puente-Genil, Casa for Chas, a town called Feria).
        if !(kind == 0 && population >= 1_000_000) {
            // Checked in its plain form, so a spelling variant (Spríng) cannot let a word through.
            if checked[n] == nil { checked[n] = wordIn(n) }
            let word = checked[n]!
            let keep = kind == 0 && population >= 15000 ? word.isDisjoint(with: ["en", "es"])
                : kind == 2 && population >= 100_000 ? word.count <= 1 && !word.contains("en")
                : word.isEmpty
            if !keep { continue }
        }
        names.insert(n)
    }
}
try (names.sorted().joined(separator: "\n") + "\n").write(toFile: args[2], atomically: true, encoding: .utf8)
print("\(names.count) names, languages: \(languages)")
