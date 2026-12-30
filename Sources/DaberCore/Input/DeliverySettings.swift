/// What happens to the text besides being inserted at the cursor.
struct DeliverySettings: Codable, Equatable {
    /// Leaves each dictation on the clipboard, in place of what was there.
    var copyToClipboard = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        copyToClipboard = try c.decodeIfPresent(Bool.self, forKey: .copyToClipboard) ?? false
    }
}
