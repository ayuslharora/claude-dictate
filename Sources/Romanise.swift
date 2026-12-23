import Foundation

/// Hindi script to the English letters people type, on the spot: "मैं घर जा रहा हूँ" is "main ghar ja raha hoon".
/// Used for words while you are still talking, and when Claude couldn't convert the finished text.
enum Romanise {
    /// The last guard against Hindi script, for when Claude couldn't convert it. Clumsier.
    static func lastResort(_ s: String) -> String {
        guard hasHindi(s) else { return s }
        Log.write("used the fallback conversion")
        return text(s)
    }

    static func hasHindi(_ s: String) -> Bool { s.unicodeScalars.contains { (0x0900...0x097F).contains($0.value) } }

    static func text(_ s: String) -> String {
        guard hasHindi(s) else { return s }
        var out = "", word = ""
        for c in s.decomposedStringWithCanonicalMapping.unicodeScalars {
            if (0x0900...0x097F).contains(c.value), !(0x0964...0x096F).contains(c.value) { word.unicodeScalars.append(c); continue }
            out += self.word(word); word = ""
            switch c.value {
            case 0x0964, 0x0965: out += "."
            case 0x0966...0x096F: out += String(c.value - 0x0966)
            default: out.unicodeScalars.append(c)
            }
        }
        return (out + self.word(word)).precomposedStringWithCanonicalMapping
    }

    // Short words people spell their own way.
    private static let common: [String: String] = Dictionary(uniqueKeysWithValues: [
        ("मैं", "main"), ("में", "mein"), ("है", "hai"), ("हैं", "hain"), ("हूँ", "hoon"), ("हूं", "hoon"), ("हो", "ho"),
        ("यह", "yeh"), ("ये", "ye"), ("वह", "woh"), ("वो", "wo"), ("नहीं", "nahi"), ("और", "aur"), ("कि", "ki"), ("क्या", "kya"),
        ("क्यों", "kyon"), ("बहुत", "bahut"), ("हाँ", "haan"), ("हां", "haan"), ("पहले", "pehle"), ("कहना", "kehna"), ("रहना", "rehna"),
    ].map { ($0.0.decomposedStringWithCanonicalMapping, $0.1) })

    private static let consonants: [Character: String] = [
        "क": "k", "ख": "kh", "ग": "g", "घ": "gh", "ङ": "n", "च": "ch", "छ": "chh", "ज": "j", "झ": "jh", "ञ": "n",
        "ट": "t", "ठ": "th", "ड": "d", "ढ": "dh", "ण": "n", "त": "t", "थ": "th", "द": "d", "ध": "dh", "न": "n",
        "प": "p", "फ": "ph", "ब": "b", "भ": "bh", "म": "m", "य": "y", "र": "r", "ल": "l", "ळ": "l", "व": "v",
        "श": "sh", "ष": "sh", "स": "s", "ह": "h"]
    private static let dotted: [Character: String] = ["क": "q", "ख": "kh", "ग": "g", "ज": "z", "ड": "d", "ढ": "dh", "फ": "f", "य": "y"]
    private static let vowels: [Character: String] = [
        "अ": "a", "आ": "aa", "इ": "i", "ई": "ee", "उ": "u", "ऊ": "oo", "ऋ": "ri", "ए": "e", "ऐ": "ai", "ओ": "o", "औ": "au", "ऑ": "o", "ऍ": "e"]
    private static let signs: [Character: String] = [
        "\u{093E}": "a", "\u{093F}": "i", "\u{0940}": "i", "\u{0941}": "u", "\u{0942}": "u", "\u{0943}": "ri", "\u{0947}": "e",
        "\u{0948}": "ai", "\u{094B}": "o", "\u{094C}": "au", "\u{0949}": "o", "\u{0945}": "e"]

    private static func word(_ w: String) -> String {
        if w.isEmpty { return "" }
        if let known = common[w] { return known }
        // One piece per letter: what it sounds like, and the vowel after it. "" is no vowel, nil the unwritten "a".
        var sounds: [(letter: String, vowel: String?, nasal: Bool)] = []
        let s = w.unicodeScalars.map(Character.init)
        for (i, c) in s.enumerated() {
            if let k = consonants[c] {
                let dot = i + 1 < s.count && s[i + 1] == "\u{093C}"
                sounds.append((dot ? dotted[c] ?? k : k, nil, false))
            } else if let v = vowels[c] { sounds.append(("", v, false)) }
            else if sounds.isEmpty { continue }
            else if let v = signs[c] { sounds[sounds.count - 1].vowel = v }
            else if c == "\u{094D}" { sounds[sounds.count - 1].vowel = "" }
            else if c == "\u{0902}" || c == "\u{0901}" { sounds[sounds.count - 1].nasal = true }
        }
        // The unwritten "a" is silent at the end of a word, and between two sounded syllables.
        let last = sounds.count - 1
        if last > 0, sounds[last].vowel == nil, !sounds[last].nasal { sounds[last].vowel = "" }
        if last > 1 {
            for i in stride(from: last - 1, to: 0, by: -1)
            where sounds[i].vowel == nil && !sounds[i].nasal && sounds[i - 1].vowel != "" && sounds[i + 1].vowel != "" && sounds[i + 1].vowel != nil {
                sounds[i].vowel = ""
            }
        }
        return sounds.map { $0.letter + ($0.vowel ?? "a") + ($0.nasal ? "n" : "") }.joined()
    }
}
