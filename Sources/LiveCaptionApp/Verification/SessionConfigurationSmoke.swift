import Foundation
import AVFoundation
import LiveCaptionCore

/// 隔离的偏好、设置文件与凭据文件；不调用模型，也不采集声音
@MainActor enum SessionConfigurationSmoke {
    /// 只使用临时目录的会话：设置文件、凭据文件和偏好都与真实用户数据隔离
    struct Isolated {
        let session:AppSession
        let defaults:UserDefaults
        let settingsURL:URL
        let vault:CredentialVault
        let suite:String
        func discard() { defaults.removePersistentDomain(forName:suite) }
    }
    static func isolated(in root:URL,name:String="settings.json",prepare:(UserDefaults)->Void={ _ in })->Isolated {
        let suite="LiveCaption-settings-\(UUID())"
        let defaults=UserDefaults(suiteName:suite)!
        prepare(defaults)
        let url=root.appendingPathComponent(name)
        let vault=CredentialVault(fileURL:root.appendingPathComponent("credentials.sealed"),keyMaterial:Data("verification-device".utf8))
        return Isolated(session:AppSession(defaults:defaults,settingsStore:SettingsStore(url:url),credentials:vault),defaults:defaults,settingsURL:url,vault:vault,suite:suite)
    }
    private static func document(_ url:URL)->[String:Any] {
        (try? Data(contentsOf:url)).flatMap { try? JSONSerialization.jsonObject(with:$0) as? [String:Any] } ?? [:]
    }
    private static func notificationReturnedWithoutMain(_ completed:DispatchSemaphore)->Bool {
        completed.wait(timeout:.now()+0.25) == .success
    }
    static func run() async -> [String:Bool] {
        var checks:[String:Bool]=[:]
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("LiveCaption-settings-\(UUID())")
        defer { try? FileManager.default.removeItem(at:root) }
        do {
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)

            // 新用户：直接得到不需要云端凭据的本机设置，并立即写出设置文件
            let fresh=isolated(in:root,name:"fresh.json")
            checks["first_run_needs_no_cloud_credentials"] = fresh.session.isFirstRun && fresh.session.config.provider == .whisperKit && FileManager.default.fileExists(atPath:fresh.settingsURL.path)
            fresh.discard()

            // 旧版用户：应用偏好里的运行设置、字号与 AI 摘要合并进同一个设置文件
            var legacy=Configuration();legacy.pipeline = .translate;legacy.microphoneEnabled=true;legacy.systemAudioEnabled=false
            legacy.bailianTransport = .websocket;legacy.bailianWorkspaceID="legacy-workspace"
            var ai=AISummarySettings();ai.enabled=true;ai.provider="CPA"
            let migrated=isolated(in:root,name:"migrated.json") { defaults in
                defaults.set(try? JSONEncoder().encode(legacy),forKey:"runtime-settings")
                defaults.set(31.0,forKey:"caption-font-size")
                defaults.set(try? JSONEncoder().encode(ai),forKey:"ai-summary-settings")
            }
            let migratedFile=document(migrated.settingsURL)
            checks["legacy_preferences_merge_into_one_file"] = !migrated.session.isFirstRun && migrated.session.config.microphoneEnabled
                && migrated.session.fontSize == 31 && migrated.session.aiRecords.settings.enabled
                && migratedFile["bailianTransport"] as? String == "websocket" && (migratedFile["interface"] as? [String:Any])?["fontSize"] as? Double == 31
            migrated.discard()

            // 修改自动保存；重新启动后读回；凭据只进加密文件，不进设置文件
            let first=isolated(in:root,name:"settings.json")
            first.session.setAudioOption(\.microphoneEnabled,true)
            first.session.setAudioOption(\.systemAudioEnabled,false)
            first.session.fontSize=30
            first.session.config.bailianAPIKey="verification-key-not-real"
            await first.session.waitForSettingsSave()
            let saved=document(first.settingsURL)
            checks["changes_auto_save_without_button"] = saved["microphoneEnabled"] as? Bool == true && saved["systemAudioEnabled"] as? Bool == false
            checks["credentials_saved_outside_settings_file"] = first.vault.load(KeyStorage.service(for:.bailian)) == "verification-key-not-real"
                && saved["bailianAPIKey"] == nil && saved["apiKey"] == nil
                && !(String(data:(try? Data(contentsOf:first.settingsURL)) ?? Data(),encoding:.utf8) ?? "").contains("verification-key-not-real")
            let reopened=AppSession(defaults:first.defaults,settingsStore:SettingsStore(url:first.settingsURL),credentials:first.vault)
            checks["settings_survive_restart"] = reopened.config.microphoneEnabled && !reopened.config.systemAudioEnabled && reopened.fontSize == 30
                && reopened.config.bailianAPIKey == "verification-key-not-real"

            // 手工编辑：未知字段保留，重新读取后生效
            var edited=document(first.settingsURL)
            edited["keepThisField"]="unchanged";edited["targetLanguage"]="ja"
            try JSONSerialization.data(withJSONObject:edited).write(to:first.settingsURL)
            reopened.reloadSettingsFile()
            reopened.overlayOpacity=0.6
            await reopened.waitForSettingsSave()
            let afterEdit=document(first.settingsURL)
            checks["manual_edit_reload_applies"] = reopened.config.targetLanguage == "ja"
            checks["unknown_fields_survive_auto_save"] = afterEdit["keepThisField"] as? String == "unchanged" && (afterEdit["interface"] as? [String:Any])?["opacity"] as? Double == 0.6
            first.discard()

            // 写入按修订号排序：迟到的旧修订不能覆盖新修订
            let store=SettingsStore(url:root.appendingPathComponent("ordered.json"))
            var newer=SettingsSnapshot();newer.configuration.targetLanguage="ko"
            var older=SettingsSnapshot();older.configuration.targetLanguage="fr"
            _ = try store.write(newer,revision:5)
            let rejected = try !store.write(older,revision:4)
            let kept=try store.read()?.configuration.targetLanguage
            checks["older_save_cannot_overwrite_newer"] = rejected && kept == "ko"

            // 损坏的设置文件改名保留，应用使用默认设置并说明原因
            let brokenURL=root.appendingPathComponent("broken.json")
            try Data("{ not json".utf8).write(to:brokenURL)
            let broken=isolated(in:root,name:"broken.json")
            let backups=(try? FileManager.default.contentsOfDirectory(atPath:root.path))?.filter { $0.hasPrefix("settings-unreadable-") } ?? []
            checks["unreadable_settings_file_is_preserved"] = !backups.isEmpty && broken.session.errorMessage?.contains("无法读取") == true
            broken.discard()

            // 旧版配置文件可以导入：Key 字段被忽略，缺少的字段使用默认值
            let imported=try SettingsStore.decode(Data(#"{"pipeline":"translate","bailianAPIKey":"old-plain-key","bailianRegion":"beijing"}"#.utf8))
            checks["legacy_file_import_ignores_keys"] = imported.configuration.bailianAPIKey.isEmpty && imported.configuration.bailianRegion == .beijing

            let completed=DispatchSemaphore(value:0)
            DispatchQueue.global().async {
                NotificationCenter.default.post(name:.AVAudioEngineConfigurationChange,object:nil)
                completed.signal()
            }
            // Audio engine teardown can hold the main thread while its notification is posted.
            // Posting must return without synchronously requiring that same thread.
            checks["audio_route_notification_never_waits_for_main_thread"] = notificationReturnedWithoutMain(completed)
        } catch { checks["configuration_regression_completed"]=false }
        return checks
    }
}
