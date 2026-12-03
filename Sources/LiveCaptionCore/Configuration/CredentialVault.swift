import CryptoKit
import Foundation
import IOKit

/// 服务凭据的本机加密存储：所有 API Key 用 AES-GCM 加密后写入一个文件（目录 700、文件 600）。
/// 加密密钥由本机硬件 UUID 经 HKDF 派生，不落盘，也不使用钥匙串；文件拷到别的 Mac 上无法解密。
/// 它防的是明文泄露（误分享、备份、搜索文件），挡不住能以当前用户身份运行任意程序的人。
public final class CredentialVault: @unchecked Sendable {
    public let fileURL: URL
    private let key: SymmetricKey
    private let lock = NSLock()

    public init(fileURL: URL, keyMaterial: Data) {
        self.fileURL = fileURL
        key = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: keyMaterial),
                                     salt: Data("LiveCaption.credentials".utf8),
                                     info: Data("v1".utf8), outputByteCount: 32)
    }

    /// 正式位置：应用数据目录下的 credentials.sealed；LIVECAPTION_MODEL_HOME 隔离测试时随之移动。
    public static let shared = CredentialVault(fileURL: LocalModelFiles.root.appendingPathComponent("credentials.sealed"),
                                               keyMaterial: Data(deviceIdentifier().utf8))

    public func load(_ name: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        let value = readAll()[name]?.trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value : nil
    }

    /// 传入空字符串表示删除这一项
    @discardableResult public func save(_ value: String, for name: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        var all = readAll()
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { all.removeValue(forKey: name) } else { all[name] = trimmed }
        do {
            let fm = FileManager.default
            let directory = fileURL.deletingLastPathComponent()
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
            let sealed = try AES.GCM.seal(JSONEncoder().encode(all), using: key).combined!
            try sealed.write(to: fileURL, options: [.atomic])
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
            return true
        } catch {
            return false
        }
    }

    private func readAll() -> [String: String] {
        guard let data = try? Data(contentsOf: fileURL),
              let box = try? AES.GCM.SealedBox(combined: data),
              let plain = try? AES.GCM.open(box, using: key),
              let all = try? JSONDecoder().decode([String: String].self, from: plain) else { return [:] }
        return all
    }

    /// 本机硬件 UUID；读不到时退回固定值（仍然加密，只是不再绑定本机）
    static func deviceIdentifier() -> String {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        defer { IOObjectRelease(service) }
        let value = IORegistryEntryCreateCFProperty(service, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)
        return (value?.takeRetainedValue() as? String) ?? "LiveCaption.local"
    }
}
