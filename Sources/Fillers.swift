import Foundation

/// Drops "um", "uh", "ah" and "er", with the commas around them: "Um, I think, uh, we should go" is "I think we should go".
/// Words that only look alike stay: "uh-huh", "uh oh", "ER", "umbrella", "hum".
enum Fillers {
    private static let sound = #"(?<![\p{L}\p{N}'’\-./@])(?:[Uu]m+|[Uu]h+m*|[Aa]+h+|[Ee]rm?)(?![\p{L}\p{N}'’\-/@]|\.\p{L}|\s+(?:oh|huh)\b)"#
    private static let gap = #"(?:[\s,;…—–]|\.{2,}|-(?=\s))*"#
    private static let run = try! NSRegularExpression(pattern: "(\(gap))(\(sound)(?:\(gap)[.?!]?\(gap)\(sound))*)\(gap)([.?!]?)\\s*")

    static func removed(from s: String) -> String {
        var out = "", rest = s.startIndex, capital = false
        func add(_ part: Substring) {
            guard let first = part.first else { return }
            out += capital ? first.uppercased() + part.dropFirst() : String(part)
            capital = false
        }
        for m in run.matches(in: s, range: NSRange(s.startIndex..., in: s)) {
            guard let all = Range(m.range, in: s), let word = Range(m.range(at: 2), in: s), let end = Range(m.range(at: 3), in: s) else { continue }
            add(s[rest..<all.lowerBound])
            rest = all.upperBound
            if out.isEmpty || ".?!।".contains(out.last!) {
                // It opened the sentence: the next word does now.
                capital = capital || s[word].first!.isUppercase
                if !out.isEmpty { out += " " }
            } else { out += s[end].isEmpty ? " " : s[end] + " " }
        }
        add(s[rest...])
        return out.trimmingCharacters(in: .whitespaces)
    }
}
