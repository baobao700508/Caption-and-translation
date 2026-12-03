import SwiftUI
import AppKit
import LiveCaptionCore

/// 本地模型：按需下载 Whisper 与 SaT，显示进度、可用状态和存储位置
struct LocalModelsSettings:View {
    @ObservedObject var session:AppSession
    @ObservedObject var models:LocalModelManager
    var body:some View {
        Group {
            SettingsGroup("Whisper",detail:"本机原文转写",anchor:"whisper") {
                LabeledContent("模型",value:session.config.localWhisper.model == LocalWhisperConfiguration().model ? "Whisper Turbo（large-v3）":session.config.localWhisper.model)
                ModelDownloadControls(state:models.whisper,id:"whisper",install:{ models.installWhisper(session.config.localWhisper) },cancel:models.cancelWhisper)
                    .disabled(session.running || session.busy)
                SettingsNote("Turbo 模型安装后约 1.5 GB，建议预留 3 GB；不需要 Python。下载包含分词器，完成后验证本机 GPU 识别。")
                if models.whisper.ready && !(session.config.pipeline == .transcribe && session.config.transcribeProvider == .whisperKit) {
                    StatusRow(ready:true,text:"在原文转写模式中选择“本机 Whisper”即可使用",actionTitle:"前往选择") { session.showSettings(.session,anchor:"route") }
                }
            }
            SettingsGroup("SaT",detail:"本机段落整理",anchor:"sat") {
                Picker("模型",selection:CaptionReflowSettings.parameterBinding(session:session,\.model)) {
                    ForEach(SaTReflowConfiguration.models,id:\.self) { Text($0).tag($0) }
                }.disabled(models.sat.active || session.running).accessibilityIdentifier("sat-model")
                ModelDownloadControls(state:models.sat,id:"sat",install:{ models.installSaT(session.config.captionReflow.sat) },cancel:models.cancelSaT)
                    .disabled(session.running || session.busy)
                SettingsNote("首次下载同时准备 Python、依赖、模型和分词器。默认 sat-3l 的模型约 428 MB，分词器约 14 MB，建议预留 2 GB；不同 SaT 模型共用运行环境。")
                if models.sat.ready && !session.config.captionReflow.enabled {
                    StatusRow(ready:true,text:"模型已就绪，后台整理字幕尚未开启",actionTitle:"开启整理") { session.setReflowEnabled(true) }
                }
            }
            SettingsGroup("存储位置",anchor:"storage") {
                PathText(path:LocalModelFiles.root.path)
                Button("打开模型文件夹") {
                    try? FileManager.default.createDirectory(at:LocalModelFiles.root,withIntermediateDirectories:true)
                    NSWorkspace.shared.open(LocalModelFiles.root)
                }
                SettingsNote("App 不附带模型；不使用本地功能时无需下载。文件保存在用户资料目录，更新或移动 App 不会重复下载。只有文件完整且实际运行验证通过后才显示为可用。")
            }
        }
    }
}

private struct ModelDownloadControls:View {
    let state:ModelDownloadState
    let id:String
    let install:()->Void
    let cancel:()->Void
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack(spacing:8) {
                Label(state.message,systemImage:state.ready ? "checkmark.circle.fill":(state.active ? "arrow.down.circle":"externaldrive"))
                    .foregroundStyle(state.ready ? Color.teal:Color.primary)
                    .font(.callout).textSelection(.enabled).accessibilityIdentifier(id+"-download-status")
                Spacer(minLength:8)
                if let log=state.log { Button("安装日志") { NSWorkspace.shared.open(log) }.controlSize(.small) }
                if state.active { Button("取消",action:cancel).accessibilityIdentifier(id+"-download-cancel") }
                else if state.ready { Button("检查并修复",action:install).accessibilityIdentifier(id+"-download") }
                else { Button("下载并准备",action:install).buttonStyle(.borderedProminent).accessibilityIdentifier(id+"-download") }
            }
            if state.active {
                if let fraction=state.fraction { ProgressView(value:fraction) }
                else { ProgressView().controlSize(.small) }
            }
        }
    }
}
