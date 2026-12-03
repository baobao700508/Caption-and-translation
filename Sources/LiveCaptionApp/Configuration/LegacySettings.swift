import Foundation
import LiveCaptionCore

/// 旧版本把设置分散在应用偏好和桌面配置文件里。首次使用设置文件时只合并一次，旧来源不修改、不删除，
/// 退回旧版本时仍可使用。
enum LegacySettings {
    /// 旧版界面保存的运行设置、字幕外观与 AI 摘要偏好；没有任何旧数据（新用户）时返回 nil
    static func snapshot(defaults:UserDefaults) -> SettingsSnapshot? {
        var snapshot=SettingsSnapshot()
        var found=false
        // 旧版启动时以界面保存的这份运行设置为准，配置文件只在手动“重新读取”时覆盖它
        if let data=defaults.data(forKey:"runtime-settings"),let configuration=try? Configuration.decode(data) {
            snapshot.configuration=configuration;found=true
            if defaults.integer(forKey:"caption-layout-control-version")<1 && configuration.subtitleLayout == .source {
                snapshot.configuration.subtitleLayout = .bilingual
            }
        }
        if defaults.object(forKey:"caption-font-size") != nil { snapshot.interface.fontSize=defaults.double(forKey:"caption-font-size");found=true }
        if defaults.object(forKey:"caption-opacity") != nil { snapshot.interface.opacity=defaults.double(forKey:"caption-opacity");found=true }
        if let data=defaults.data(forKey:"ai-summary-settings"),let ai=try? JSONDecoder().decode(AISummarySettings.self,from:data) {
            snapshot.aiSummary=ai;found=true
        }
        guard found else { return nil }
        snapshot.configuration.apiKey="";snapshot.configuration.bailianAPIKey=""
        snapshot.interface=snapshot.interface.clamped
        return snapshot
    }
    /// 旧版使用过的配置文件，仅用于在“高级”页提示它已不再读取；新用户不会访问桌面
    static func configurationFile(defaults:UserDefaults) -> URL? {
        if let bookmark=defaults.data(forKey:"configuration-bookmark") {
            var stale=false
            if let url=try? URL(resolvingBookmarkData:bookmark,options:.withSecurityScope,relativeTo:nil,bookmarkDataIsStale:&stale) { return url }
        }
        return FileManager.default.fileExists(atPath:Configuration.desktopURL.path) ? Configuration.desktopURL : nil
    }
}
