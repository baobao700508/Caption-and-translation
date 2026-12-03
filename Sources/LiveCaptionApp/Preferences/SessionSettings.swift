import SwiftUI
import LiveCaptionCore

/// 模式与音源：记录方式、所用的识别或翻译服务（含就绪状态）、声音来源
struct SessionSettings:View {
    @ObservedObject var session:AppSession
    @ObservedObject var models:LocalModelManager
    @ObservedObject var devices:AudioDeviceCatalog
    private let languages=[("zh-Hans","中文"),("en","英语"),("ja","日语"),("ko","韩语"),("fr","法语"),("de","德语"),("es","西班牙语")]
    private var locked:Bool { session.running || session.busy }
    var body:some View {
        Group {
            if !session.running,let issue=session.setupIssue {
                Section { SetupIssueBanner(session:session,issue:issue) }
            }
            SettingsGroup("记录模式",anchor:"mode") {
                ModeSelector(session:session).labelsHidden()
                SettingsNote(session.recordingMode.detail)
            }
            SettingsGroup(session.config.pipeline == .transcribe ? "识别服务":"翻译服务",anchor:"route") {
                if session.config.pipeline == .transcribe { transcribeRoute } else { translateRoute }
                LockedWhileRecordingNote(session:session,text:"记录中不能更换服务和语言，结束本次记录后再改。")
            }
            SettingsGroup("声音来源",anchor:"sources") { sources }
        }
    }

    @ViewBuilder private var transcribeRoute:some View {
        Picker("识别方式",selection:$session.config.transcribeProvider) {
            Text("本机 Whisper（离线 · GPU）").tag(TranscriptionProvider.whisperKit)
            Text("Google 在线识别").tag(TranscriptionProvider.google)
        }.disabled(locked)
        if session.config.transcribeProvider == .whisperKit {
            Picker("原文语言",selection:$session.config.localWhisper.language) {
                Text("英语").tag("en");Text("中文").tag("zh");Text("自动检测").tag("")
                if !["en","zh",""].contains(session.config.localWhisper.language) {
                    Text(session.config.localWhisper.language).tag(session.config.localWhisper.language)
                }
            }.disabled(locked)
            StatusRow(ready:models.whisper.ready,
                      text:models.whisper.ready ? "Whisper 模型已就绪，声音和字幕不离开本机" : (models.whisper.active ? "Whisper 正在下载与验证…" : "尚未下载 Whisper 模型（约 1.5 GB）"),
                      actionTitle:models.whisper.ready ? nil:"前往下载") { session.showSettings(.models,anchor:"whisper") }
        } else {
            credentialStatus(.google)
        }
    }

    @ViewBuilder private var translateRoute:some View {
        Picker("翻译服务",selection:$session.config.translateProvider) {
            Text("阿里云百炼").tag(TranslationProvider.bailian)
            Text("Google（仅同声传译）").tag(TranslationProvider.google)
        }.disabled(locked)
        Picker("翻译成",selection:$session.config.targetLanguage) {
            ForEach(languages,id:\.0) { Text($0.1).tag($0.0) }
            if !languages.contains(where:{ $0.0 == session.config.targetLanguage }) {
                Text(session.config.targetLanguage).tag(session.config.targetLanguage)
            }
        }.disabled(locked)
        if session.config.translateProvider == .google && session.config.translationMode == .subtitles {
            HStack {
                SettingsNote("Google 翻译只支持带译音的同声传译，书面同译无法开始。",tone:.warning)
                Spacer(minLength:8)
                Button("改用阿里云百炼") { session.config.translateProvider = .bailian }.controlSize(.small).disabled(locked)
            }
        }
        credentialStatus(session.config.translateProvider)
    }

    private func credentialStatus(_ provider:TranslationProvider)->some View {
        let config=session.config
        let name=provider == .bailian ? "阿里云百炼":"Google"
        let key=provider == .bailian ? config.bailianAPIKey:config.apiKey
        let missingWorkspace=provider == .bailian && config.bailianWorkspaceID.isEmpty
        let ready = !key.isEmpty && !missingWorkspace
        let region=provider == .bailian ? (config.bailianRegion == .beijing ? " · 北京":" · 新加坡"):""
        let text=ready ? "\(name)\(region) 凭据已保存" : (key.isEmpty ? "还没有填写\(name) API Key" : "还没有填写百炼工作空间 ID")
        return StatusRow(ready:ready,text:text,actionTitle:ready ? "修改":"前往填写") {
            session.showSettings(.services,anchor:provider == .bailian ? "bailian":"google")
        }
    }

    private func audioBinding(_ keyPath:WritableKeyPath<Configuration,Bool>)->Binding<Bool> {
        Binding(get:{ session.config[keyPath:keyPath] },set:{ session.setAudioOption(keyPath,$0) })
    }
    @ViewBuilder private var sources:some View {
        let config=session.config
        Toggle("电脑播放声音",isOn:audioBinding(\.systemAudioEnabled))
            .disabled(session.busy || (session.running && config.systemAudioEnabled && !config.microphoneEnabled))
        if config.systemAudioEnabled {
            Picker("采集范围",selection:$session.config.applicationBundleID) {
                Text("全部电脑声音").tag("")
                ForEach(devices.applications) { Text($0.name).tag($0.id) }
                if !config.applicationBundleID.isEmpty && !devices.applications.contains(where:{ $0.id == config.applicationBundleID }) {
                    Text("所选应用未运行").tag(config.applicationBundleID)
                }
            }.disabled(locked)
            if session.running { LevelMeter(title:"电脑电平",level:session.systemLevel) }
        }
        Toggle("加入麦克风",isOn:audioBinding(\.microphoneEnabled))
            .disabled(session.busy || (session.running && config.microphoneEnabled && !config.systemAudioEnabled))
        if config.microphoneEnabled {
            Picker("麦克风设备",selection:$session.config.microphoneDeviceUID) {
                Text("跟随系统输入").tag("")
                ForEach(devices.inputs) { Text($0.name).tag($0.id) }
                if !config.microphoneDeviceUID.isEmpty && !devices.inputs.contains(where:{ $0.id == config.microphoneDeviceUID }) {
                    Text("所选设备未连接").tag(config.microphoneDeviceUID)
                }
            }.disabled(session.busy).onChange(of:session.config.microphoneDeviceUID) { _,_ in Task { await session.changeInput() } }
            if session.running { LevelMeter(title:"麦克风电平",level:session.microphoneLevel) }
        }
        HStack(alignment:.firstTextBaseline) {
            SettingsNote(session.running ? "至少保留一个音源。更换采集范围需结束本次记录；更换麦克风会短暂重建采集。" : "推荐使用电脑播放声音；需要记录现场讲话时，再加入麦克风。")
            Spacer(minLength:8)
            Button("刷新应用与设备") { Task { await devices.refresh() } }.controlSize(.small)
        }
    }
}
