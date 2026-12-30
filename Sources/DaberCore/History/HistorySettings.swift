/// Whether dictations are kept in the history (ADR-006).
struct HistorySettings: Codable, Equatable {
    var enabled = true

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }
}
