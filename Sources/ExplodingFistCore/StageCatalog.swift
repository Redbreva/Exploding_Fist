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

    /// ZX Spectrum background index: 0 = Great Buddha, 1 = Mt Fuji & Pagoda, 2 = Indoor Dojo.
    public var zxBackgroundIndex: Int {
        switch self {
        case .dojoCourtyard: return 2
        case .pagodaBridge, .mountFuji: return 1
        case .greatBuddha: return 0
        }
    }

    /// Judge stand X (1985 units) matching the seated judge in each ZX Spectrum backdrop.
    public var judgeX: Int {
        switch self {
        case .dojoCourtyard, .greatBuddha: return 35
        case .pagodaBridge, .mountFuji: return 144
        }
    }

    public var judgeOnRight: Bool {
        self == .pagodaBridge || self == .mountFuji
    }
}
