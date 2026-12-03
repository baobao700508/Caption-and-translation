import AppKit
import SwiftUI
import LiveCaptionCore

enum RecordingMode: String, CaseIterable, Identifiable {
    case transcribe, subtitles, interpretation
    var id: String { rawValue }
    var title: String { switch self { case .transcribe: "原文转写"; case .subtitles: "书面同译"; case .interpretation: "同声传译" } }
    var shortTitle: String { switch self { case .transcribe: "转写"; case .subtitles: "同译"; case .interpretation: "同传" } }
    var detail: String { switch self { case .transcribe: "只记录原文，不翻译、不播放声音"; case .subtitles: "只生成原文和译文字幕，不生成译音"; case .interpretation: "实时翻译成字幕，并播放译音" } }
}
enum CaptionPresentation: String { case expanded, compact, hidden }
/// 设置窗口的分页，按“开始一次记录要做的事”排序：先选方式和声音，再准备服务与模型，最后是阅读、记录和高级选项
enum SettingsSection: String, CaseIterable, Identifiable {
    case session, services, models, appearance, audio, records, advanced
    var id: String { rawValue }
    var title: String {
        switch self {
        case .session: "模式与音源"; case .services: "服务账号"; case .models: "本地模型"; case .appearance: "字幕与外观"
        case .audio: "音频与译音"; case .records: "记录与回听"; case .advanced: "高级"
        }
    }
    var icon: String {
        switch self {
        case .session: "waveform"; case .services: "key"; case .models: "arrow.down.circle"; case .appearance: "textformat.size"
        case .audio: "speaker.wave.2"; case .records: "folder"; case .advanced: "gearshape.2"
        }
    }
    var summary: String {
        switch self {
        case .session: "选择记录方式、识别或翻译服务，以及要听到的声音。"
        case .services: "填写云端语音服务的凭据；修改后自动加密保存在本机。"
        case .models: "本机识别和字幕整理所需的模型，按需下载，完成后可离线使用。"
        case .appearance: "调整字幕显示内容、阅读样式、浮窗操作与段落整理。"
        case .audio: "声音处理、译音输出设备、音量与积压时的自动加速。"
        case .records: "会话记录的保存位置、录音回听，以及 AI 标题与摘要。"
        case .advanced: "连接方式、模型 ID 与运行参数；一般无需修改。所有设置都保存在一个文件里。"
        }
    }
}

/// 开始记录前缺少的条件；每一项都带着“去哪里处理”，界面据此给出直接跳转或一键修复
enum SetupIssue: Equatable {
    case noAudioSource
    case googleTextOnly
    case missingKey(TranslationProvider)
    case missingWorkspace
    case invalid(String)
    var message: String {
        switch self {
        case .noAudioSource: "至少开启一个声音来源：电脑播放声音或麦克风。"
        case .googleTextOnly: "Google 翻译只支持带译音的同声传译；书面同译请改用阿里云百炼。"
        case .missingKey(let provider): provider == .bailian ? "还没有填写阿里云百炼 API Key。" : "还没有填写 Google API Key。"
        case .missingWorkspace: "还没有填写百炼工作空间 ID。"
        case .invalid(let text): text
        }
    }
    var actionTitle: String {
        switch self {
        case .noAudioSource: "选择声音来源"
        case .googleTextOnly: "改用阿里云百炼"
        case .missingKey, .missingWorkspace: "前往填写"
        case .invalid: "查看设置"
        }
    }
    var section: SettingsSection {
        switch self {
        case .noAudioSource, .googleTextOnly: .session
        case .missingKey, .missingWorkspace: .services
        case .invalid: .advanced
        }
    }
    var anchor: String? {
        switch self {
        case .noAudioSource: "sources"
        case .googleTextOnly: "route"
        case .missingKey(let provider): provider == .bailian ? "bailian" : "google"
        case .missingWorkspace: "bailian"
        case .invalid: nil
        }
    }
}

@MainActor final class PreferencesWindowController:NSObject,NSWindowDelegate {
    private let window: NSWindow
    init(session: AppSession) {
        window = NSWindow(contentRect:NSRect(x:0,y:0,width:880,height:660),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.title = "LiveCaption 设置"; window.isReleasedWhenClosed = false
        let hosting=NSHostingView(rootView:PreferencesView(session:session))
        hosting.sizingOptions=[] // AppKit owns resizing; SwiftUI must not replace window limits.
        window.contentView=hosting
        super.init()
        window.delegate=self
        window.contentMinSize=NSSize(width:740,height:540)
        window.setFrameAutosaveName("LiveCaptionPreferences")
        if !window.setFrameUsingName("LiveCaptionPreferences") { window.center() }
    }
    func windowWillResize(_ sender:NSWindow,to size:NSSize)->NSSize {
        NSSize(width:max(size.width,sender.minSize.width),height:max(size.height,sender.minSize.height))
    }
    func show() {
        let minimum=window.minSize
        if window.frame.width<minimum.width || window.frame.height<minimum.height {
            var frame=window.frame;frame.size=windowWillResize(window,to:frame.size);window.setFrame(frame,display:true)
        }
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(window.frame) }) { window.center() }
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps:true); window.makeKeyAndOrderFront(nil)
    }
    func close() { window.close() }
    var isVisible: Bool { window.isVisible && !window.isMiniaturized }
}

extension AppSession {
    var recordingMode: RecordingMode { config.pipeline == .transcribe ? .transcribe : (config.translationMode == .speech ? .interpretation : .subtitles) }
    var setupIssue: SetupIssue? {
        if !config.systemAudioEnabled && !config.microphoneEnabled { return .noAudioSource }
        if config.pipeline == .translate && config.translationMode == .subtitles && config.translateProvider == .google { return .googleTextOnly }
        let key = config.activeAPIKey.trimmingCharacters(in:.whitespacesAndNewlines)
        if config.provider != .whisperKit && (key.isEmpty || key.contains("YOUR_")) { return .missingKey(config.provider) }
        if config.provider == .bailian && (config.bailianWorkspaceID.contains("YOUR_")
            || config.bailianWorkspaceID.range(of:"^[a-zA-Z0-9][a-zA-Z0-9-]{0,62}$",options:.regularExpression) == nil) { return .missingWorkspace }
        do { try config.validate(); return nil } catch { return .invalid(config.redacted(error.localizedDescription)) }
    }
    var configurationProblem: String? { setupIssue?.message }
    /// 所选线路需要但尚未下载的本地模型；不阻止开始按钮，开始时会再次检查
    var missingLocalModel: SettingsSection? {
        if config.provider == .whisperKit && !localModels.whisper.ready { return .models }
        if config.captionReflow.enabled && !localModels.sat.ready { return .models }
        return nil
    }
    /// 侧栏中需要用户注意的分页（显示橙色圆点）
    var attentionSections: Set<SettingsSection> {
        var sections = Set<SettingsSection>()
        if let issue = setupIssue { sections.insert(issue.section) }
        if let models = missingLocalModel { sections.insert(models) }
        return sections
    }
    func resolve(_ issue: SetupIssue) {
        if issue == .googleTextOnly { config.translateProvider = .bailian; feedback = "翻译服务已改为阿里云百炼。"; return }
        showSettings(issue.section, anchor:issue.anchor)
    }
    var canToggleRecording: Bool { (running && reconnecting) || (!busy && (running || configurationProblem == nil)) }
    var primaryActionTitle: String { running && reconnecting ? "结束记录" : (busy ? (running ? "处理中…" : "正在准备…") : (running ? "结束记录" : "开始记录")) }
    var sourceSummary: String {
        if config.systemAudioEnabled {
            if !config.applicationBundleID.isEmpty { return config.microphoneEnabled ? "指定应用声音＋麦克风" : "指定应用声音" }
            return config.microphoneEnabled ? "电脑声音＋麦克风" : "电脑播放声音"
        }
        return config.microphoneEnabled ? "麦克风" : "未选择音源"
    }
    var connectionSummary: String {
        let region = config.bailianRegion == .beijing ? "北京" : "新加坡"
        return config.providerName + (config.provider == .bailian ? " · "+region : "")
    }
    func selectMode(_ mode: RecordingMode) async {
        guard !busy else { return }
        if mode == .transcribe { await changePipeline(.transcribe) }
        else if config.pipeline == .translate { await changeMode(mode == .interpretation ? .speech : .subtitles) }
        else {
            let previous = config.translationMode
            config.translationMode = mode == .interpretation ? .speech : .subtitles
            await changePipeline(.translate)
            if config.pipeline != .translate { config.translationMode = previous }
        }
    }
    func toggleRecording() { menuBar?.close(); Task { if running { await stop() } else { await start() } } }
    func showSettings(_ section: SettingsSection? = nil, anchor: String? = nil) {
        menuBar?.close()
        if let section { settingsSection = section }
        settingsAnchor = anchor
        if preferencesWindow == nil { preferencesWindow = PreferencesWindowController(session:self) }
        preferencesWindow?.show()
    }
    func showSubtitles() {
        menuBar?.close()
        if overlay == nil { overlay = OverlayController(session:self) }
        overlay?.show()
    }
    func collapseSubtitles() {
        menuBar?.close()
        if overlay == nil { overlay = OverlayController(session:self) }
        overlay?.collapse()
    }
    func revealLogs() {
        let directory = currentDirectory ?? URL(fileURLWithPath:(config.logDirectory as NSString).expandingTildeInPath)
        if FileManager.default.fileExists(atPath:directory.path) { NSWorkspace.shared.open(directory) }
        else { showSettings(.records); announce("首次开始记录时，会自动创建日志目录。") }
    }
    func announce(_ message: String) {
        feedback = message
    }
}
