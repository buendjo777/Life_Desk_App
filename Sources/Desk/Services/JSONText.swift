import Foundation

/// JSON that keeps what Foundation loses, the order of the keys and the spelling of a number, so that a file put
/// together from two versions still reads like the file it was.
enum JSONText {
    struct Member {
        var key: String
        var value: JSONText
    }

    case object([Member])
    case list([JSONText])
    case string(String)
    /// A number, `true`, `false` or `null`, as it is written.
    case plain(String)

    /// `nil` when the text is not JSON.
    init?(_ text: String) {
        // Foundation is the judge of what is JSON (and of how deep it may go), so the reader below can trust the text.
        guard (try? JSONSerialization.jsonObject(with: Data(text.utf8), options: .fragmentsAllowed)) != nil else { return nil }
        var reader = Reader(bytes: Array(text.utf8))
        guard let value = reader.value(), reader.isAtEnd() else { return nil }
        self = value
    }

    func member(_ key: String) -> JSONText? {
        guard case .object(let members) = self else { return nil }
        return members.first { $0.key == key }?.value
    }

    var text: String? {
        guard case .string(let text) = self else { return nil }
        return text
    }

    /// As the vault's scripts write it: Python's `json.dumps(indent=2, ensure_ascii=False)`.
    func written(sortedKeys: Bool, indent: Int = 0) -> String {
        let outer = String(repeating: " ", count: indent), inner = outer + "  "
        func block(_ open: String, _ rows: [String], _ close: String) -> String {
            rows.isEmpty ? open + close : "\(open)\n\(rows.map { inner + $0 }.joined(separator: ",\n"))\n\(outer)\(close)"
        }
        switch self {
        case .plain(let raw): return raw
        case .string(let text): return Self.quoted(text)
        case .list(let items): return block("[", items.map { $0.written(sortedKeys: sortedKeys, indent: indent + 2) }, "]")
        case .object(let members):
            let ordered = sortedKeys ? members.sorted { $0.key.unicodeScalars.lexicographicallyPrecedes($1.key.unicodeScalars) } : members
            return block("{", ordered.map { "\(Self.quoted($0.key)): \($0.value.written(sortedKeys: sortedKeys, indent: indent + 2))" }, "}")
        }
    }

    private static func quoted(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\u{8}": out += "\\b"
            case "\u{C}": out += "\\f"
            case _ where scalar.value < 0x20: out += String(format: "\\u%04x", scalar.value)
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out + "\""
    }

    private struct Reader {
        let bytes: [UInt8]
        var at = 0

        mutating func isAtEnd() -> Bool {
            skipSpace()
            return at == bytes.count
        }

        mutating func value() -> JSONText? {
            if take("{") {
                var members: [Member] = []
                if take("}") { return .object([]) }
                repeat {
                    guard let key = value()?.text, take(":"), let value = value() else { return nil }
                    // A key written twice: the last one counts, as in Python.
                    members.removeAll { $0.key == key }
                    members.append(Member(key: key, value: value))
                } while take(",")
                return take("}") ? .object(members) : nil
            }
            if take("[") {
                var items: [JSONText] = []
                if take("]") { return .list([]) }
                repeat {
                    guard let item = value() else { return nil }
                    items.append(item)
                } while take(",")
                return take("]") ? .list(items) : nil
            }
            let start = at
            if take("\"") {
                while at < bytes.count, bytes[at] != UInt8(ascii: "\"") { at += bytes[at] == UInt8(ascii: "\\") ? 2 : 1 }
                at += 1
                guard at <= bytes.count,
                      let text = try? JSONSerialization.jsonObject(with: Data(bytes[start..<at]), options: .fragmentsAllowed) as? String else { return nil }
                return .string(text)
            }
            while at < bytes.count, !",]}: \n\r\t".utf8.contains(bytes[at]) { at += 1 }
            return at > start ? .plain(String(decoding: bytes[start..<at], as: UTF8.self)) : nil
        }

        private mutating func skipSpace() {
            while at < bytes.count, " \n\r\t".utf8.contains(bytes[at]) { at += 1 }
        }

        private mutating func take(_ character: Unicode.Scalar) -> Bool {
            skipSpace()
            guard at < bytes.count, bytes[at] == UInt8(ascii: character) else { return false }
            at += 1
            return true
        }
    }
}

extension JSONText: Equatable {
    /// The order of the keys says nothing.
    static func == (one: JSONText, other: JSONText) -> Bool {
        switch (one, other) {
        case let (.object(a), .object(b)): a.count == b.count && a.allSatisfy { mine in b.first { $0.key == mine.key }?.value == mine.value }
        case let (.list(a), .list(b)): a == b
        case let (.string(a), .string(b)), let (.plain(a), .plain(b)): a == b
        default: false
        }
    }
}
