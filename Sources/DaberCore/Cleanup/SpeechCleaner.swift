import Foundation

/// Removes the sounds and stutters of speech from a transcript, in English
/// and Hebrew. Pure and instant.
///
/// Takes out only what is never meant: filler sounds that aren't words ("um",
/// "אממ"), and a small word said twice in a row ("the the"). Words that are
/// sometimes meant, such as "like", "כאילו", "very very" or "לאט לאט", stay.
enum SpeechCleaner {
    /// Sounds, never words. The Hebrew ones end in a plain מ or a doubled one,
    /// because "אם" (if) and "אמם" (their mother) are words.
    private static let filler = try! NSRegularExpression(
        pattern: "^(?:u+m+|u+h+m*|e+r+m+|h+m+|אה+|אמ+|אממ+ם|אהמ+|הממ+|ממ+)$", options: [.caseInsensitive]
    )

    /// Words nobody doubles on purpose. Not "is" ("what it is is"), "in"
    /// ("log in in the morning") or "that".
    private static let stutters: Set<String> = [
        "i", "a", "an", "the", "and", "but", "or", "to", "of", "we", "he", "she", "they", "my", "your", "our", "if", "because",
        "אני", "אנחנו", "של", "עם", "אבל", "כי", "אם", "או", "אז", "כדי", "שאני", "יש",
    ]

    /// A word and the punctuation around it.
    private struct Token {
        var lead: String
        var word: String
        var trail: String

        init(_ text: Substring) {
            let isWord: (Character) -> Bool = { $0.isLetter || $0.isNumber }
            guard let first = text.firstIndex(where: isWord), let last = text.lastIndex(where: isWord) else {
                (lead, word, trail) = ("", "", String(text))
                return
            }
            lead = String(text[..<first])
            word = String(text[first...last])
            trail = String(text[text.index(after: last)...])
        }

        var text: String { lead + word + trail }
        /// "." "!" or "?", but not "...", which is a pause.
        var sentenceEnd: Character? {
            guard let end = trail.last(where: { ".!?".contains($0) }), !trail.hasSuffix("..") else { return nil }
            return end
        }
    }

    static func clean(_ text: String) -> String {
        var out: [Token] = []
        // A removed filler began a sentence; the next word begins it instead.
        var capitalizeNext = false

        for piece in text.split(whereSeparator: \.isWhitespace) {
            var token = Token(piece)
            if isFiller(token.word) {
                if token.word.first?.isUppercase == true { capitalizeNext = true }
                guard let last = out.indices.last else { continue }
                if let end = token.sentenceEnd {
                    if out[last].sentenceEnd == nil {
                        if out[last].trail.hasSuffix(",") { out[last].trail.removeLast() }
                        out[last].trail.append(end)
                    }
                } else if token.trail == ",", out[last].trail == "," {
                    // "I, um, think": the commas were the filler's.
                    out[last].trail = ""
                }
                continue
            }
            if capitalizeNext, !token.word.isEmpty {
                token.word = token.word.prefix(1).uppercased() + token.word.dropFirst()
                capitalizeNext = false
            }
            if let last = out.last, last.word.lowercased() == token.word.lowercased(),
               stutters.contains(token.word.lowercased()), token.lead.isEmpty,
               ["", ",", "-", "–", "...", "…"].contains(last.trail) {
                // Keep the first one's capital and the second one's punctuation.
                token.word = last.word
                token.lead = last.lead
                out[out.count - 1] = token
                continue
            }
            out.append(token)
        }
        return out.map(\.text).joined(separator: " ")
    }

    private static func isFiller(_ word: String) -> Bool {
        filler.firstMatch(in: word, range: NSRange(location: 0, length: (word as NSString).length)) != nil
    }
}
