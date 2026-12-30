/// Nearest-rank percentile. Pure, so it is tested.
enum Percentile {
    /// The `p`th percentile of `values` (0 < p ≤ 100), or 0 when empty.
    static func of(_ values: [Double], _ p: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let rank = Int((p / 100 * Double(sorted.count)).rounded(.up))
        return sorted[min(max(rank, 1), sorted.count) - 1]
    }
}
