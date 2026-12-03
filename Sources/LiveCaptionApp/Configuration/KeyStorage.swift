import Foundation
import LiveCaptionCore

/// 服务凭据统一保存在本机加密文件（CredentialVault），不使用钥匙串，也不写入桌面配置文件。
enum KeyStorage {
    static func load(provider: TranslationProvider = .google) -> String? {
        load(service:"local.livecaption."+provider.rawValue)
    }
    static func load(service:String) -> String? {
        CredentialVault.shared.load(service)
    }
    @discardableResult static func save(_ key: String, provider: TranslationProvider = .google) -> Bool {
        save(key,service:"local.livecaption."+provider.rawValue)
    }
    @discardableResult static func save(_ key:String, service:String) -> Bool {
        CredentialVault.shared.save(key,for:service)
    }
}
