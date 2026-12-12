import Foundation

nonisolated struct ScreenshotFields: Codable, Hashable, Sendable {
    var title = "截图待办"
    var notes: String?
    var time: Date?

    static func localSuggestion(text: String, today: Date, calendar: Calendar) -> Self? {
        let source = text.folding(options: .widthInsensitive, locale: nil)
        let cabinet = source.firstMatch(of: #/([0-9]+)\s*[号號]\s*[柜櫃]\s*[:：]?\s*([0-9]{4,8})(?![0-9])/#)
        let explicit = source.firstMatch(of: #/(?:取件码|取件碼|提货码)\s*[:：]?\s*([0-9]{4,8})(?![0-9])/#)
        if let code = cabinet?.output.2 ?? explicit?.output.1 {
            let locker = cabinet?.output.1 ?? source.firstMatch(of: #/([0-9]+)\s*[号號]\s*[柜櫃]/#)?.output.1
            var lines = [(locker.map { "\($0)号柜 · " } ?? "") + "取件码 " + code]
            let stationLines = source.split(whereSeparator: \.isNewline).map {
                $0.trimmingCharacters(in: CharacterSet(charactersIn: " >›〉》"))
            }
            if let station = stationLines.first(where: {
                $0.contains("店") && ($0.contains("兔喜") || $0.contains("驿站") || $0.hasSuffix("店"))
            }) {
                lines.append(station)
            }
            return Self(title: "取快递", notes: lines.joined(separator: "\n"))
        }
        for line in source.split(whereSeparator: \.isNewline) {
            guard line.range(of: "吃饭|吃晚饭|聚餐|晚餐", options: .regularExpression) != nil,
                  line.range(of: "取消|不用|不去|不吃|吃过|吃完", options: .regularExpression) == nil else { continue }
            let clock = line.firstMatch(of: #/(?:(今晚|晚上|下午|上午|早上|中午)\s*)?([0-9]{1,2})(?::([0-9]{2})|点(半|[0-9]{1,2}分?)?)/#)
            var time: Date?
            if let clock, let hour = Int(clock.output.2), hour < 24 {
                let period = clock.output.1
                let minute = clock.output.3.flatMap { Int($0) } ?? clock.output.4.map { $0 == "半" ? 30 : Int($0.filter(\.isNumber)) ?? 0 } ?? 0
                if minute < 60 {
                    let pm = ["今晚", "晚上", "下午", "中午"].contains(String(period ?? ""))
                    let resolvedHour = period == nil || hour > 12 ? hour : hour % 12 + (pm ? 12 : 0)
                    time = calendar.date(bySettingHour: resolvedHour, minute: minute, second: 0, of: today)
                }
            }
            let evening = line.contains("晚")
            return Self(title: evening ? "晚上吃饭" : "吃饭", notes: String(line), time: time)
        }
        return nil
    }
}

nonisolated struct ScreenshotImage: Hashable, Codable, Sendable {
    let image: Data
    let thumbnail: Data
}

nonisolated struct SharedScreenshot: Codable, Sendable {
    let id: UUID
    let date: Date
    let fields: ScreenshotFields
    let attachment: ScreenshotImage

    static let inboxName = "ScreenshotInbox"

    static func inbox() throws -> URL {
        guard let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: TogetherBuildIdentity.appGroupIdentifier)
        else { throw CocoaError(.fileNoSuchFile) }
        return root.appending(path: inboxName, directoryHint: .isDirectory)
    }

    func enqueue(in directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try PropertyListEncoder().encode(self)
        try data.write(to: directory.appending(path: id.uuidString).appendingPathExtension("plist"),
                       options: [.atomic, .completeFileProtection])
    }

    static func pending(in directory: URL) throws -> [URL] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil,
                                                           options: .skipsHiddenFiles).filter { $0.pathExtension == "plist" }
    }

    static func read(_ url: URL) throws -> Self {
        try PropertyListDecoder().decode(Self.self, from: Data(contentsOf: url))
    }
}
