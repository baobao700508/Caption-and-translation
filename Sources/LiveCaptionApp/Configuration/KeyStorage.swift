import Foundation
import LiveCaptionCore

/// 服务凭据统一保存在本机加密文件（CredentialVault），不使用钥匙串，也不写入设置文件。
enum KeyStorage {
    static func service(for provider: TranslationProvider) -> String { "local.livecaption."+provider.rawValue }
    static func load(provider: TranslationProvider = .google) -> String? {
        load(service:service(for:provider))
    }
    static func load(service:String) -> String? {
        CredentialVault.shared.load(service)
    }
    @discardableResult static func save(_ key: String, provider: TranslationProvider = .google) -> Bool {
        save(key,service:service(for:provider))
    }
    @discardableResult static func save(_ key:String, service:String) -> Bool {
        CredentialVault.shared.save(key,for:service)
    }
}
