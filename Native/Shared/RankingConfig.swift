import HafiKernel

// Tuning only. Order eligibility, one review per order and self-review
// prevention are invariants in Market, independent of this configuration.
enum RankingConfig {
    static let distance = 40.0
    static let reputation = 35.0
    static let budget = 25.0
    static let radiusKm = 5.0
    static let sameAreaFit = 0.5
    static let priorStars = 3.5
    static let priorCount = 5.0
    static let introductorySales = 5
    static let newBoost = 5.0
    static let newShopDays = 30  // Profile age badge only.
    static let editDays = 7, topMinimum = 5, topAverage = 4.5
    static let good = 4, bad = 2
}
