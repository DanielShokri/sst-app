import Foundation

/// Whether a language model's rewrite of a dictation can stand in for it.
/// Pure, so it is tested.
///
/// A small model sometimes answers a dictated question, refuses, or invents.
/// Such a text shares few words with the dictation, or is much shorter or
/// longer, and then the dictation is used as it was.
enum RewriteCheck {
    static func accept(_ rewrite: String, of original: String) -> String? {
        var text = rewrite.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.count > 1, "\"“".contains(text.first!), "\"”".contains(text.last!), !"\"“".contains(original.first ?? " ") {
            text = String(text.dropFirst().dropLast())
        }
        let before = words(original), after = words(text)
        guard !after.isEmpty,
              Double(after.count) >= 0.4 * Double(before.count),
              Double(after.count) <= 1.25 * Double(before.count) + 1
        else { return nil }

        // In order: "The capital of France is Paris" has the words of "what is
        // the capital of France", but not in its order.
        guard Double(inOrder(before, after)) >= 0.75 * Double(after.count) else { return nil }
        // Losing or gaining a "not" turns the meaning around.
        guard before.contains(where: isNegation) == after.contains(where: isNegation) else { return nil }
        return text
    }

    /// How many words the two share in the same order (longest common
    /// subsequence).
    private static func inOrder(_ a: [String], _ b: [String]) -> Int {
        var row = [Int](repeating: 0, count: b.count + 1)
        for word in a {
            var diagonal = 0
            for i in b.indices {
                let above = row[i + 1]
                row[i + 1] = word == b[i] ? diagonal + 1 : max(above, row[i])
                diagonal = above
            }
        }
        return row[b.count]
    }

    static func words(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: "’", with: "'")
            .split { !($0.isLetter || $0.isNumber || $0 == "'") }
            .map(String.init)
    }

    private static func isNegation(_ word: String) -> Bool {
        word.hasSuffix("n't") || ["not", "never", "cannot", "לא", "אל", "אין"].contains(word)
    }
}
