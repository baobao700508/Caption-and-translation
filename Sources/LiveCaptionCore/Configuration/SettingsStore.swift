import Foundation

/// 与运行配置一起保存的界面偏好：字幕字号、背景不透明度与译音音量
public struct InterfacePreferences: Codable, Equatable, Sendable {
    public static let fontSizeRange: ClosedRange<Double> = 16...44
    public static let opacityRange: ClosedRange<Double> = 0.45...1
    public var fontSize = 25.0
    public var opacity = 0.85
    public var volume = 0.7
    public init() {}
    enum CodingKeys: String, CodingKey { case fontSize, opacity, volume }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? 25
        opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? 0.85
        volume = try c.decodeIfPresent(Double.self, forKey: .volume) ?? 0.7
    }
    /// 手工编辑或旧版本留下的越界值收回到界面可调范围
    public var clamped: InterfacePreferences {
        var value = self
        value.fontSize = min(Self.fontSizeRange.upperBound, max(Self.fontSizeRange.lowerBound, fontSize.isFinite ? fontSize : 25))
        value.opacity = min(Self.opacityRange.upperBound, max(Self.opacityRange.lowerBound, opacity.isFinite ? opacity : 0.85))
        value.volume = min(1, max(0, volume.isFinite ? volume : 0.7))
        return value
    }
}

/// 设置文件中的全部内容；服务凭据不在其中
public struct SettingsSnapshot: Sendable {
    public var configuration: Configuration
    public var interface: InterfacePreferences
    public var aiSummary: AISummarySettings
    public init(configuration: Configuration = Configuration(), interface: InterfacePreferences = InterfacePreferences(), aiSummary: AISummarySettings = AISummarySettings()) {
        self.configuration = configuration; self.interface = interface; self.aiSummary = aiSummary
    }
}

/// 所有非密钥设置的唯一存放位置：应用数据目录下的一个 JSON 文件，由应用自动读写。
/// - 运行配置字段平铺在顶层，与旧版配置文件格式兼容；界面偏好与 AI 摘要各占一个分组。
/// - 写入按修订号串行进行，较早的修订不会覆盖较新的修订；文件中不认识的字段原样保留。
/// - Key 字段一律不读取、不写入；服务凭据只保存在 CredentialVault。
public final class SettingsStore: @unchecked Sendable {
    public static var defaultURL: URL { LocalModelFiles.root.appendingPathComponent("settings.json") }
    static let interfaceKey = "interface"
    static let aiSummaryKey = "aiSummary"
    static let credentialKeys = ["apiKey", "bailianAPIKey"]
    public let url: URL
    private let lock = NSLock()
    private var writtenRevision: UInt64 = 0

    public init(url: URL = SettingsStore.defaultURL) { self.url = url }

    /// 文件不存在时返回 nil；内容无法解析时抛出错误
    public func read() throws -> SettingsSnapshot? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try Self.decode(Data(contentsOf: url))
    }

    /// 也用于导入旧版配置文件：只认识的字段生效，缺少的字段使用默认值
    public static func decode(_ data: Data) throws -> SettingsSnapshot {
        var configuration = try Configuration.decode(data)
        configuration.apiKey = ""; configuration.bailianAPIKey = ""
        let document = (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        return SettingsSnapshot(configuration: configuration,
                                interface: (section(document[interfaceKey]) ?? InterfacePreferences()).clamped,
                                aiSummary: section(document[aiSummaryKey]) ?? AISummarySettings())
    }

    private static func section<T: Decodable>(_ value: Any?) -> T? {
        guard let value, JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    /// 返回 false 表示有更新的修订已经写入，本次内容被丢弃
    @discardableResult public func write(_ snapshot: SettingsSnapshot, revision: UInt64) throws -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard revision >= writtenRevision else { return false }
        var document: [String: Any] = [:]
        if let data = try? Data(contentsOf: url), let existing = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            document = existing
        }
        guard let configuration = try JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot.configuration)) as? [String: Any] else {
            throw CaptionError.message("设置内容无法编码")
        }
        document.merge(configuration) { _, new in new }
        document[Self.interfaceKey] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot.interface))
        document[Self.aiSummaryKey] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot.aiSummary))
        Self.credentialKeys.forEach { document.removeValue(forKey: $0) }
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: document, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            .write(to: url, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        writtenRevision = revision
        return true
    }

    /// 无法解析的设置文件改名保留，避免随后的自动保存覆盖手工编辑的内容
    public func setAsideUnreadableFile() -> URL? {
        let formatter = DateFormatter(); formatter.dateFormat = "yyyyMMdd-HHmmss"
        let backup = url.deletingLastPathComponent()
            .appendingPathComponent("settings-unreadable-\(formatter.string(from: Date())).json")
        return (try? FileManager.default.moveItem(at: url, to: backup)) == nil ? nil : backup
    }
}
