import Foundation
import AppKit
import SwiftUI
import Vision
import LiveCaptionCore

/// Exercises actual native window controllers without calling a model or starting audio capture.
@MainActor enum InterfaceSmoke {
    static func run(output:String,session:AppSession) async {
        session.verificationInProgress = true
        var config = Configuration(); config.pipeline = .translate
        config.bailianWorkspaceID = "interface-check"; config.bailianAPIKey = "interface-test-not-a-real-key"
        session.config = config
        let initialRun = session.running
        var results:[String:Bool] = [:]
        results.merge(await CaptionReflowControlSmoke.run()) { _,new in new }
        results.merge(await SessionConfigurationSmoke.run()) { _,new in new }
        session.captionParagraphs=[]
        session.config=config
        session.showSubtitles()
        try? await Task.sleep(nanoseconds:100_000_000)
        let fullFrame = session.overlay?.frame ?? .zero
        if let window=NSApp.windows.first(where:{$0.title == "LiveCaption 字幕"}) {
            let bounded=window.delegate?.windowWillResize?(window,to:NSSize(width:80,height:40)) ?? .zero
            results["caption_resize_keeps_controls_reachable"] = bounded.width>=560 && bounded.height>=140
            var tiny=window.frame;tiny.size=NSSize(width:80,height:40);window.setFrame(tiny,display:true)
            try? await Task.sleep(nanoseconds:100_000_000)
            results["caption_actual_resize_keeps_controls_reachable"] = window.frame.width>=560 && window.frame.height>=140
            window.setFrame(fullFrame,display:true)
        }
        results["expanded_visible"] = session.presentation == .expanded && session.overlay?.isVisible == true
        session.passthrough = true
        results["expanded_passthrough"] = session.overlay?.isInteractive == false
        results["passthrough_retains_clickable_controls"] = session.overlay?.passthroughControlsVisible == true
        session.collapseSubtitles()
        results["mini_visible_and_interactive"] = session.presentation == .compact && session.overlay?.isVisible == true && session.overlay?.isInteractive == true
        results["mini_hides_auxiliary_controls"] = session.overlay?.passthroughControlsVisible == false
        results["mini_is_smaller"] = (session.overlay?.frame.height ?? 0) < fullFrame.height
        try? await Task.sleep(nanoseconds:300_000_000)
        if let window=NSApp.windows.first(where:{$0.title == "LiveCaption 字幕"}) {
            results["mini_retains_its_own_minimum"] = window.minSize.width == 510 && window.minSize.height == 64 && window.frame.size == NSSize(width:510,height:64)
            session.showSubtitles()
            try? await Task.sleep(nanoseconds:100_000_000)
            let bounded=window.delegate?.windowWillResize?(window,to:NSSize(width:80,height:40)) ?? .zero
            results["expanded_minimum_survives_mini_transition"] = bounded.width>=560 && bounded.height>=140
            var tiny=window.frame;tiny.size=NSSize(width:80,height:40);window.setFrame(tiny,display:true)
            try? await Task.sleep(nanoseconds:100_000_000)
            results["expanded_actual_resize_survives_mini_transition"] = window.frame.width>=560 && window.frame.height>=140
            window.setFrame(fullFrame,display:true)
            session.collapseSubtitles()
            try? await Task.sleep(nanoseconds:100_000_000)
        }
        session.menuBar?.show()
        try? await Task.sleep(nanoseconds:100_000_000)
        results["menu_bar_can_open"] = session.menuBar?.isShown == true
        session.showSettings(.appearance)
        results["settings_dismisses_menu_bar"] = session.menuBar?.isShown == false
        if let window=NSApp.windows.first(where:{$0.title == "LiveCaption 设置"}) {
            let bounded=window.delegate?.windowWillResize?(window,to:NSSize(width:80,height:40)) ?? .zero
            results["settings_resize_keeps_controls_reachable"] = bounded.width>=740 && bounded.height>=540
            var tiny=window.frame;tiny.size=NSSize(width:80,height:40);window.setFrame(tiny,display:true)
            session.showSettings(.appearance)
            results["settings_recovers_tiny_restored_frame"] = window.frame.width>=740 && window.frame.height>=540
        }
        results["mini_opens_settings"] = session.preferencesWindow?.isVisible == true && session.settingsSection == .appearance
        session.menuBar?.showDetached()
        results["menu_controls_open_without_status_item_anchor"] = session.menuBar?.detachedIsVisible == true
        session.showSettings(.appearance)
        results["settings_closes_detached_controls"] = session.menuBar?.detachedIsVisible == false && session.preferencesWindow?.isVisible == true
        let savedOpacity=session.overlayOpacity
        session.overlayOpacity=0.6
        results["opacity_remains_adjustable"] = session.overlayOpacity == 0.6
        session.overlayOpacity=savedOpacity
        session.overlay?.hide()
        results["hidden_state_explicit"] = session.presentation == .hidden && session.overlay?.isVisible == false
        session.showSettings(.records)
        results["hidden_can_open_settings"] = session.preferencesWindow?.isVisible == true && session.settingsSection == .records
        session.showSubtitles()
        results["expanded_can_be_restored"] = session.presentation == .expanded && session.overlay?.isVisible == true && session.overlay?.frame.height == fullFrame.height
        session.passthrough = false
        results["passthrough_can_be_recovered"] = session.overlay?.isInteractive == true
        await session.selectMode(.transcribe)
        results["transcribe_selects_independent_route"] = session.config.pipeline == .transcribe && session.recordingMode == .transcribe
        await session.selectMode(.interpretation)
        results["interpretation_selects_speech"] = session.config.pipeline == .translate && session.config.translationMode == .speech
        await session.selectMode(.subtitles)
        results["translation_selects_text_only"] = session.config.pipeline == .translate && session.config.translationMode == .subtitles
        session.busy = true; results["busy_disables_record_button"] = !session.canToggleRecording; session.busy = false
        session.config.bailianAPIKey = ""
        results["missing_credentials_explained"] = session.configurationProblem != nil && !session.canToggleRecording
        session.config.bailianAPIKey = "interface-test-not-a-real-key"
        session.config.systemAudioEnabled = false; session.config.microphoneEnabled = false
        results["missing_source_explained"] = session.configurationProblem != nil && !session.canToggleRecording
        results["navigation_never_starts_recording"] = session.running == initialRun && !session.running && session.currentDirectory == nil
        session.config.systemAudioEnabled = true
        session.sessionStartedAt = Date(); session.sourceText = "At best, it leaves you with a bunch of asymmetric relationships."
        session.translatedText = "充其量，这只会给你留下一堆不对称的关系。"
        let imageRoot = URL(fileURLWithPath:output).deletingLastPathComponent().appendingPathComponent("caption-renders")
        try? FileManager.default.createDirectory(at:imageRoot,withIntermediateDirectories:true)
        for mode in RecordingMode.allCases {
            session.config.pipeline = mode == .transcribe ? .transcribe : .translate
            session.config.translationMode = mode == .interpretation ? .speech : .subtitles
            session.config.subtitleLayout = .bilingual
            let window = NSWindow(contentRect:NSRect(x:0,y:0,width:820,height:300),styleMask:.borderless,backing:.buffered,defer:false)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView:CaptionView(session:session)); window.contentView = view
            view.frame = NSRect(x:0,y:0,width:820,height:300); view.layoutSubtreeIfNeeded()
            try? await Task.sleep(nanoseconds:100_000_000)
            view.displayIfNeeded()
            if let bitmap = view.bitmapImageRepForCachingDisplay(in:view.bounds) {
                view.cacheDisplay(in:view.bounds,to:bitmap)
                if let png = bitmap.representation(using:.png,properties:[:]) { try? png.write(to:imageRoot.appendingPathComponent(mode.rawValue+".png")) }
                let request = VNRecognizeTextRequest(); request.recognitionLanguages = ["zh-Hans","en-US"]; request.recognitionLevel = .accurate
                if let cgImage = bitmap.cgImage { try? VNImageRequestHandler(cgImage:cgImage).perform([request]) }
                let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined().replacingOccurrences(of:" ",with:"")
                let sourceVisible = text.localizedCaseInsensitiveContains("asymmetric")
                let translationVisible = text.contains("充其量") || text.contains("不对称")
                results["caption_render_"+mode.rawValue] = sourceVisible && (mode == .transcribe ? !translationVisible : translationVisible)
            } else { results["caption_render_"+mode.rawValue] = false }
            window.close()
        }
        session.config.pipeline = .transcribe
        session.config.transcribeProvider = .whisperKit
        session.config.apiKey="";session.config.bailianAPIKey=""
        results["whisper_no_cloud_key_needed"] = session.configurationProblem == nil && session.canToggleRecording
        results["whisper_gpu_named_in_status"] = session.connectionSummary.contains("GPU")
        session.showSettings(.session)
        try? await Task.sleep(nanoseconds:200_000_000)
        if let window=NSApp.windows.first(where:{$0.title == "LiveCaption 设置"}),let view=window.contentView {
            view.layoutSubtreeIfNeeded();view.displayIfNeeded()
            if let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds) {
                view.cacheDisplay(in:view.bounds,to:bitmap)
                try? bitmap.representation(using:.png,properties:[:])?.write(to:imageRoot.appendingPathComponent("whisper-settings.png"))
            }
        }
        session.config.transcribeProvider = .google
        results["google_still_requires_its_key"] = session.configurationProblem != nil && !session.canToggleRecording
        session.showSettings(.models)
        results["model_download_page_can_open"] = session.settingsSection == .models && session.preferencesWindow?.isVisible == true
        var pagesOpen=true
        for section in SettingsSection.allCases {
            session.showSettings(section)
            try? await Task.sleep(nanoseconds:120_000_000)
            pagesOpen = pagesOpen && session.settingsSection == section && session.preferencesWindow?.isVisible == true
            if let window=NSApp.windows.first(where:{$0.title == "LiveCaption 设置"}),let view=window.contentView,
               let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds) {
                view.cacheDisplay(in:view.bounds,to:bitmap)
                try? bitmap.representation(using:.png,properties:[:])?.write(to:imageRoot.appendingPathComponent("settings-\(section.rawValue).png"))
            }
        }
        results["every_settings_page_opens"] = pagesOpen
        // 以前只能手改配置文件的选项，现在都能从搜索找到对应分页
        func found(_ query:String,_ section:SettingsSection)->Bool { SettingsSearch.results(for:query).contains { $0.section == section } }
        results["search_finds_options_by_everyday_words"] = found("密钥",.services) && found("降噪",.audio) && found("字号",.appearance)
            && found("websocket",.advanced) && found("语段检测",.advanced) && found("导入",.advanced) && SettingsSearch.results(for:"不存在的设置").isEmpty
        results["search_entries_point_to_real_pages"] = SettingsSearch.entries.allSatisfy { !$0.anchor.isEmpty }
        session.showSettings(.records,anchor:"ai")
        results["anchor_navigation_selects_page"] = session.settingsSection == .records
        // 缺少条件时给出去处：缺 Key 去服务账号；Google 书面同译一键改用百炼
        session.config.pipeline = .translate;session.config.translationMode = .subtitles;session.config.translateProvider = .bailian
        session.config.bailianAPIKey=""
        results["missing_key_routes_to_services"] = session.setupIssue == .missingKey(.bailian) && session.setupIssue?.section == .services && session.attentionSections.contains(.services)
        session.config.bailianAPIKey="interface-test-not-a-real-key"
        session.config.translateProvider = .google
        results["google_text_only_explained"] = session.setupIssue == .googleTextOnly && !session.canToggleRecording
        session.resolve(.googleTextOnly)
        results["google_text_only_one_click_fix"] = session.config.translateProvider == .bailian && session.setupIssue == nil
        results["first_run_defaults_need_no_cloud_credentials"] = AppSession.firstRunSnapshot.configuration.provider == .whisperKit
        session.preferencesWindow?.close()
        let report:[String:Any] = ["scope":"实际AppKit窗口控制器与界面状态检查；不启动采集或调用云模型，不代替截图与点击验收","tested_at":SessionLog.timestamp(),"menu_bar_diagnostics":session.menuBar?.diagnostics as Any? ?? [:],"checks":results,"success":results.values.allSatisfy{$0}]
        let url = URL(fileURLWithPath:output)
        try? FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
        if let data = try? JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]) { try? data.write(to:url,options:.atomic) }
        // 隔离包的交互验收状态；不启动声音设备、网络或真实会话。
        if CommandLine.arguments.contains("--interface-preview") {
            session.config=config;session.errorMessage=nil;session.feedback=nil
            session.captionParagraphs=[];session.sourceText="What matters is whether the next sentence completes the explanation."
            session.translatedText="关键在于，后面的一句话是否还在补充同一个解释。"
            session.running=true;session.status="界面验收 · 未采集声音"
            session.showSubtitles()
        }
    }
}
