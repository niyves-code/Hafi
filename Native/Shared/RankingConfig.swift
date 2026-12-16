// Tuning only. Order eligibility, one review per order and self-review
// prevention are invariants in Market, independent of this configuration.
enum RankingConfig {
    static let rating = 45.0, volume = 30.0, distance = 12.0, availability = 100.0
    static let distanceScaleKm = 3.0, unknownDistanceKm = 5.0
    static let priorStars = 3.5, priorCount = 5.0, volumeScale = 25.0
    static let serviceShare = 0.35
    static let newShopDays = 30, newBoost = 6.0
    static let editDays = 7, topMinimum = 5, topAverage = 4.5
    static let good = 4, bad = 2
    static let sameArea = 2.0, repeatBuyer = 3.0, caution = 5.0
    static let priceScale = 20000.0, maxPricePenalty = 5.0, underMinimum = 1.0
}
