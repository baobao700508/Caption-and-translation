import Foundation
import LiveCaptionCore

/// 整理开关与参数：运行状态立即生效，并随设置文件自动保存；使用隔离的会话与设置文件
@MainActor enum CaptionReflowControlSmoke {
    static func run() async -> [String:Bool] {
        var checks:[String:Bool]=[:]
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("reflow-control-\(UUID())")
        defer { try? FileManager.default.removeItem(at:root) }
        do {
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
            let url=root.appendingPathComponent("settings.json")
            try Data(#"{"pipeline":"transcribe","untouched":"keep"}"#.utf8).write(to:url)
            let isolated=SessionConfigurationSmoke.isolated(in:root)
            defer { isolated.discard() }
            let session=isolated.session
            func saved() throws -> CaptionReflowConfiguration { try Configuration.load(from:url).captionReflow }

            session.config.captionReflow.enabled=true
            session.config.captionReflow.sat.pythonExecutable="" // Disabling must work even with invalid model parameters.
            let binding=CaptionReflowSettings.enabledBinding(session:session)
            binding.wrappedValue=false
            checks["reflow_switch_off_without_save_stops_runtime_immediately"] = !session.config.captionReflow.enabled && !session.captionReflow.pending && session.reflowStatus.hasPrefix("未启用")
            await session.waitForSettingsSave()
            checks["reflow_switch_off_auto_saved"] = try saved().enabled == false
            checks["reflow_reopened_switch_reads_runtime"] = !CaptionReflowSettings.enabledBinding(session:session).wrappedValue

            session.config.captionReflow.sat=SaTReflowConfiguration()
            binding.wrappedValue=true
            binding.wrappedValue=false
            await session.waitForSettingsSave()
            checks["reflow_rapid_on_off_cannot_restore_old_state"] = try !session.config.captionReflow.enabled && !saved().enabled
            let stored=try JSONSerialization.jsonObject(with:Data(contentsOf:url)) as? [String:Any]
            checks["reflow_auto_save_preserves_other_configuration"] = stored?["untouched"] as? String == "keep" && stored?["pipeline"] as? String == "transcribe"

            CaptionReflowSettings.parameterBinding(session:session,\.paragraphThreshold).wrappedValue=0.65
            CaptionReflowSettings.parameterBinding(session:session,\.minimumCharacters).wrappedValue=180
            await session.waitForSettingsSave()
            let parameters=try saved()
            checks["sat_parameters_auto_saved_without_button"] = parameters.sat.paragraphThreshold == 0.65 && parameters.sat.minimumCharacters == 180 && !parameters.enabled
            // A delayed parameter save cannot re-enable the feature after the user turns it off.
            binding.wrappedValue=true
            CaptionReflowSettings.parameterBinding(session:session,\.minimumCharacters).wrappedValue=200
            binding.wrappedValue=false
            await session.waitForSettingsSave()
            let disabled=try saved()
            checks["sat_parameter_save_then_off_stays_off"] = !disabled.enabled && disabled.sat.minimumCharacters == 200

            var transcript=Transcript()
            _=transcript.apply(TextUpdate(track:"source",text:"The lesson continues after disabling layout.",replace:true,finality:.final,boundary:true,providerID:"off-source"),epoch:1,pipeline:.transcribe)
            session.verificationInProgress=true // 显示路径与真实会话一致；此后不再写盘
            session.displayTranscript(transcript,epoch:1,pipeline:.transcribe)
            let attempts=session.captionReflow.attemptCount
            try await Task.sleep(nanoseconds:450_000_000)
            checks["reflow_off_keeps_new_text_without_new_jobs"] = !session.captionReflow.pending && session.captionReflow.attemptCount == attempts && session.captionParagraphs.map(\.source).joined().contains("lesson continues")
            session.captionReflow.reset()

            // Disk failure must not roll runtime back to enabled.
            let blocker=root.appendingPathComponent("not-a-folder")
            try Data().write(to:blocker)
            let unwritable=AppSession(defaults:isolated.defaults,settingsStore:SettingsStore(url:blocker.appendingPathComponent("settings.json")),credentials:isolated.vault)
            unwritable.config.captionReflow.enabled=true
            unwritable.setReflowEnabled(false)
            await unwritable.waitForSettingsSave()
            checks["reflow_save_failure_stays_off_and_reports_failure"] = !unwritable.config.captionReflow.enabled && !unwritable.captionReflow.pending && unwritable.errorMessage?.contains("自动保存失败") == true
        } catch { checks["reflow_control_smoke_completed"]=false }
        return checks
    }
}
