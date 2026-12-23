import Foundation

public struct ScenarioSummary: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let minPlayers: Int
    public let maxPlayers: Int
    public let idealPlayers: Int
    public let matchDurationSec: Double
    public let taskCount: Int
    public let coverURL: URL?

    public init(
        id: String,
        title: String,
        subtitle: String,
        minPlayers: Int,
        maxPlayers: Int,
        idealPlayers: Int,
        matchDurationSec: Double,
        taskCount: Int,
        coverURL: URL?
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.minPlayers = minPlayers
        self.maxPlayers = maxPlayers
        self.idealPlayers = idealPlayers
        self.matchDurationSec = matchDurationSec
        self.taskCount = taskCount
        self.coverURL = coverURL
    }
}

public enum ScenarioLoaderError: Error, LocalizedError, Sendable {
    case directoryNotFound(String)
    case missingFile(String)
    case decodingFailed(String, String)

    public var errorDescription: String? {
        switch self {
        case .directoryNotFound(let id):
            return "未找到剧本目录: \(id)"
        case .missingFile(let path):
            return "缺少剧本文件: \(path)"
        case .decodingFailed(let file, let msg):
            return "解析 \(file) 失败: \(msg)"
        }
    }
}

public enum ScenarioLoader {
    public static func defaultScenariosRootURL() -> URL {
        let fm = FileManager.default
        let candidates: [URL] = [
            URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Scenarios"),
            URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent() // Scenario
                .deletingLastPathComponent() // GameCore
                .deletingLastPathComponent() // Sources
                .deletingLastPathComponent() // GameCore
                .deletingLastPathComponent() // Packages
                .deletingLastPathComponent() // Repo root
                .appendingPathComponent("Scenarios"),
            Bundle.main.resourceURL?.appendingPathComponent("Scenarios")
        ].compactMap { $0 }

        for url in candidates where fm.fileExists(atPath: url.path) {
            return url
        }
        return candidates[0]
    }

    public static func listAvailableScenarioIDs(rootURL: URL? = nil) -> [String] {
        let root = rootURL ?? defaultScenariosRootURL()
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey]) else {
            return []
        }
        return entries
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .filter { fm.fileExists(atPath: $0.appendingPathComponent("scenario.json").path) }
            .map { $0.lastPathComponent }
            .sorted()
    }

    public static func loadScenarioSummaries(rootURL: URL? = nil) -> [ScenarioSummary] {
        let root = rootURL ?? defaultScenariosRootURL()
        let fm = FileManager.default
        let decoder = JSONDecoder()
        return listAvailableScenarioIDs(rootURL: root).compactMap { id in
            let dir = root.appendingPathComponent(id)
            let metaURL = dir.appendingPathComponent("scenario.json")
            guard let data = try? Data(contentsOf: metaURL),
                  let meta = try? decoder.decode(ScenarioMeta.self, from: data) else {
                return nil
            }
            let coverCandidates = ["cover.png", "cover.jpg", "cover.jpeg"]
            let coverURL = coverCandidates
                .map { dir.appendingPathComponent($0) }
                .first { fm.fileExists(atPath: $0.path) }
            return ScenarioSummary(
                id: meta.id,
                title: meta.title,
                subtitle: meta.subtitle,
                minPlayers: meta.minPlayers,
                maxPlayers: meta.maxPlayers,
                idealPlayers: meta.idealPlayers,
                matchDurationSec: meta.matchDurationSec,
                taskCount: meta.randomTaskPool?.count ?? meta.roles.count,
                coverURL: coverURL
            )
        }
    }

    public static func loadScenario(id: String, rootURL: URL? = nil) throws -> ScenarioPack {
        let root = rootURL ?? defaultScenariosRootURL()
        let dir = root.appendingPathComponent(id)
        return try loadScenario(from: dir)
    }

    public static func loadScenario(from directory: URL) throws -> ScenarioPack {
        let fm = FileManager.default
        guard fm.fileExists(atPath: directory.path) else {
            throw ScenarioLoaderError.directoryNotFound(directory.path)
        }

        let decoder = JSONDecoder()

        func decode<T: Decodable>(_ fileName: String, as type: T.Type) throws -> T {
            let url = directory.appendingPathComponent(fileName)
            guard fm.fileExists(atPath: url.path) else {
                throw ScenarioLoaderError.missingFile(url.path)
            }
            let data = try Data(contentsOf: url)
            do {
                return try decoder.decode(T.self, from: data)
            } catch {
                throw ScenarioLoaderError.decodingFailed(fileName, error.localizedDescription)
            }
        }

        let meta = try decode("scenario.json", as: ScenarioMeta.self)
        let map = try decode("map.json", as: MapDef.self)
        let eventsFile = try decode("events.json", as: EventsFile.self)
        let dialogues = try decode("dialogues.json", as: DialoguesDef.self)
        return ScenarioPack(meta: meta, map: map, events: eventsFile.events, dialogues: dialogues)
    }
}
