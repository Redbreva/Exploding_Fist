import Foundation

/// The four classic 1985 Beam Software tournament backdrops (plus a dramatic Bull-Bonus focus).
public enum StageID: Int, CaseIterable, Codable, Sendable {
    case dojoCourtyard = 0
    case pagodaBridge = 1
    case mountFuji = 2
    case greatBuddha = 3

    public var title: String {
        switch self {
        case .dojoCourtyard: return "Dojo Courtyard"
        case .pagodaBridge: return "Pagoda Bridge"
        case .mountFuji: return "Mount Fuji Vista"
        case .greatBuddha: return "Great Buddha Temple"
        }
    }

    /// Judge stand X (1985 units) matching `judge_x_by_scene`.
    public var judgeX: Int {
        switch self {
        case .dojoCourtyard: return 137
        case .pagodaBridge: return 144
        case .mountFuji: return 44
        case .greatBuddha: return 35
        }
    }

    public var judgeOnRight: Bool {
        self == .dojoCourtyard || self == .pagodaBridge
    }
}
