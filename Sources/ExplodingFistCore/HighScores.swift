import Foundation

public struct HighScoreEntry: Codable, Equatable, Sendable {
    public var name: String
    public var score: Int
    public var rankTitle: String

    public init(name: String, score: Int, rankTitle: String) {
        self.name = name
        self.score = score
        self.rankTitle = rankTitle
    }
}

public struct GamePreferences: Codable, Equatable, Sendable {
    public var soundEnabled: Bool = true
    public var musicEnabled: Bool = true
    /// Classic the first time the game is run, then as last chosen with F12.
    public var displayMode: VisualDisplayMode = .classic1985
    public var classicPalette: ClassicPaletteMode = .spectrumColor
    public var hiresFXEnabled: Bool = true
    public var controlScheme: ControlScheme = .keyboard
    public var targetFPS: Int = 120

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? true
        musicEnabled = try c.decodeIfPresent(Bool.self, forKey: .musicEnabled) ?? true
        displayMode = try c.decodeIfPresent(VisualDisplayMode.self, forKey: .displayMode) ?? .classic1985
        classicPalette = try c.decodeIfPresent(ClassicPaletteMode.self, forKey: .classicPalette) ?? .spectrumColor
        hiresFXEnabled = try c.decodeIfPresent(Bool.self, forKey: .hiresFXEnabled) ?? true
        controlScheme = try c.decodeIfPresent(ControlScheme.self, forKey: .controlScheme) ?? .keyboard
        targetFPS = try c.decodeIfPresent(Int.self, forKey: .targetFPS) ?? 120
    }
}

/// Top-10 High Score table + single 1P/2P highs & preferences stored in Application Support.
public final class HighScoreStore {
    public private(set) var entries: [HighScoreEntry]
    public private(set) var highScore1P: Int
    public private(set) var highScore2P: Int
    public var preferences: GamePreferences
    /// False for tests, traces and snapshots, which must never touch the player's own file.
    private let usesDisk: Bool

    private struct PersistBlob: Codable {
        var entries: [HighScoreEntry]
        var highScore1P: Int
        var highScore2P: Int
        var preferences: GamePreferences
    }

    public init(loadFromDisk: Bool = true) {
        let seeded = [
            HighScoreEntry(name: "GREGGH", score: 18500, rankTitle: "6TH DAN"),
            HighScoreEntry(name: "NEILBR", score: 14200, rankTitle: "4TH DAN"),
            HighScoreEntry(name: "BRUCEC", score: 11800, rankTitle: "3RD DAN"),
            HighScoreEntry(name: "OYAMAM", score: 9600, rankTitle: "3RD DAN"),
            HighScoreEntry(name: "KARATE", score: 7400, rankTitle: "2ND DAN"),
            HighScoreEntry(name: "BUSHID", score: 5200, rankTitle: "1ST DAN"),
            HighScoreEntry(name: "YAO198", score: 3800, rankTitle: "1ST DAN"),
            HighScoreEntry(name: "BEAMSW", score: 2600, rankTitle: "NOVICE"),
            HighScoreEntry(name: "MELBRN", score: 1800, rankTitle: "NOVICE"),
            HighScoreEntry(name: "SENSEI", score: 1000, rankTitle: "NOVICE")
        ]
        self.entries = seeded
        self.highScore1P = seeded.first?.score ?? 0
        self.highScore2P = 4200
        self.preferences = GamePreferences()
        self.usesDisk = loadFromDisk
        if loadFromDisk {
            load()
        }
    }

    public static func defaultURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport.appendingPathComponent("ExplodingFist/records.json")
    }

    public func qualifiesForTable(score: Int) -> Bool {
        guard score > 0 else { return false }
        if entries.count < 10 { return true }
        return score > (entries.last?.score ?? 0)
    }

    @discardableResult
    public func insert(name: String, score: Int, rankTitle: String) -> Int? {
        if score > highScore1P { highScore1P = score }
        let cleaned = String(name.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == " ") }.prefix(6))
        let padded = cleaned.isEmpty ? "FIGHTR" : cleaned
        let newEntry = HighScoreEntry(name: padded, score: score, rankTitle: rankTitle)
        entries.append(newEntry)
        entries.sort { $0.score > $1.score }
        if entries.count > 10 { entries.removeLast(entries.count - 10) }
        save()
        return entries.firstIndex(of: newEntry)
    }

    public func recordTwoPlayerHigh(score: Int) {
        if score > highScore2P {
            highScore2P = score
            save()
        }
    }

    public func load(from url: URL = defaultURL()) {
        guard let data = try? Data(contentsOf: url),
              let blob = try? JSONDecoder().decode(PersistBlob.self, from: data) else { return }
        if !blob.entries.isEmpty { entries = blob.entries }
        highScore1P = max(blob.highScore1P, entries.first?.score ?? 0)
        highScore2P = blob.highScore2P
        preferences = blob.preferences
    }

    /// Saves to the player's file, or to `url` when one is given.
    public func save(to url: URL? = nil) {
        guard let url = url ?? (usesDisk ? Self.defaultURL() : nil) else { return }
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let blob = PersistBlob(entries: entries, highScore1P: highScore1P, highScore2P: highScore2P, preferences: preferences)
        if let data = try? JSONEncoder().encode(blob) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
