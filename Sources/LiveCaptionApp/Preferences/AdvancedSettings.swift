import SwiftUI
import AppKit
import LiveCaptionCore

/// 高级：以前只能手改配置文件的连接方式、模型 ID 和运行参数，以及设置文件本身的管理
struct AdvancedSettings:View {
    @ObservedObject var session:AppSession
    @State private var hintsDraft=""
    @State private var confirmingReset=false
    private var locked:Bool { session.running || session.busy }
    var body:some View {
        Group {
            if session.running { Section { SettingsNote("记录中不能修改以下选项，结束本次记录后再改。") } }
            SettingsGroup("阿里云百炼连接",anchor:"bailian-advanced") {
                Picker("传输方式",selection:$session.config.bailianTransport) {
                    Text("WebRTC（原生 Opus）").tag(BailianTransport.webrtc)
                    Text("WebSocket（PCM16）").tag(BailianTransport.websocket)
                }
                Picker("语段检测",selection:$session.config.bailianTurnDetection) {
                    Text("自动（服务端 VAD）").tag(BailianTurnDetection.automatic)
                    Text("服务端 VAD").tag(BailianTurnDetection.serverVAD)
                    Text("说话人检测").tag(BailianTurnDetection.speakerDetection)
                }
                LabeledContent("翻译模型") { Text(session.config.bailianTranslateModel).font(.body.monospaced()).foregroundStyle(.secondary).textSelection(.enabled) }
                SettingsNote("传输方式不改变文字或译音输出。说话人检测须显式选择，阈值固定为 0.5。")
            }.disabled(locked)
            SettingsGroup("Google",anchor:"google-advanced") {
                TextField("转写模型",text:$session.config.transcribeModel).font(.body.monospaced())
                TextField("翻译模型",text:$session.config.translateModel).font(.body.monospaced())
                TextField("转写语言提示",text:$hintsDraft,prompt:Text("如 en, zh；留空自动识别"))
                SettingsNote("语言提示只用于 Google 在线原文转写，多个语言用逗号分隔。")
            }.disabled(locked)
            SettingsGroup("本机 Whisper",anchor:"whisper-advanced") {
                TextField("模型 ID",text:$session.config.localWhisper.model).font(.body.monospaced())
                ValueSlider(title:"更新间隔",value:$session.config.localWhisper.updateIntervalSeconds,range:0.4...3,step:0.1) { String(format:"%.1f 秒",$0) }
                LabeledContent("模型目录") {
                    HStack(spacing:8) {
                        if session.config.localWhisper.modelDirectory.isEmpty { Text("使用应用下载的模型").foregroundStyle(.secondary) }
                        else { PathText(path:session.config.localWhisper.modelDirectory) }
                        Button("选择…",action:chooseWhisperDirectory).controlSize(.small)
                        if !session.config.localWhisper.modelDirectory.isEmpty {
                            Button("清除") { session.config.localWhisper.modelDirectory="" }.controlSize(.small)
                        }
                    }
                }
                SettingsNote("更换模型 ID 或目录后，须在“本地模型”重新下载或验证。更新间隔越短字幕出现越快，GPU 占用也越高；默认 0.8 秒。")
            }.disabled(locked)
            SettingsGroup("SaT 运行环境",anchor:"sat-advanced") {
                TextField("Python 路径",text:CaptionReflowSettings.parameterBinding(session:session,\.pythonExecutable))
                    .font(.body.monospaced()).accessibilityIdentifier("sat-python")
                Stepper("单次整理超时：\(Int(session.config.captionReflow.sat.timeoutSeconds)) 秒",
                        value:CaptionReflowSettings.parameterBinding(session:session,\.timeoutSeconds),in:5...600,step:5)
                SettingsNote("默认自动使用 App 管理并验证过的环境；只有使用自行安装的依赖时才修改，填写路径不会安装依赖。")
                Button("恢复默认 Python 路径") { CaptionReflowSettings.parameterBinding(session:session,\.pythonExecutable).wrappedValue=SaTReflowConfiguration().pythonExecutable }
                    .disabled(session.config.captionReflow.sat.pythonExecutable == SaTReflowConfiguration().pythonExecutable)
            }.disabled(locked)
            catchUp.disabled(locked)
            SettingsGroup("设置文件",anchor:"settings-file") {
                LabeledContent("位置") { PathText(path:session.settingsStore.url.path) }
                HStack {
                    Button("在 Finder 中显示",action:session.revealSettingsFile)
                    Button("重新读取",action:session.reloadSettingsFile).disabled(locked)
                    Button("导入…",action:session.importSettings).disabled(locked)
                }
                SettingsNote("界面里的所有修改都会自动保存到这个文件（服务凭据除外）。手动编辑文件后点“重新读取”；也可以导入旧版配置文件或其他 Mac 的设置文件，文件里的 Key 会被忽略。")
                if let legacy=session.legacyConfigurationFile {
                    SettingsNote("旧版配置文件 \(legacy.path) 中的设置已在升级时合并，之后不再读取，可以删除。")
                }
                Button("恢复默认设置…",role:.destructive) { confirmingReset=true }.disabled(locked)
            }
        }
        .alert("恢复默认设置？",isPresented:$confirmingReset) {
            Button("取消",role:.cancel) {}
            Button("恢复默认",role:.destructive,action:session.resetSettings)
        } message: {
            Text("记录方式、音源、字幕、音频和高级选项恢复为默认值；服务凭据和记录保存位置保持不变。")
        }
        .onAppear { hintsDraft=session.config.languageHints.joined(separator:", ") }
        .onChange(of:hintsDraft) { _,draft in
            let hints=Self.languageHints(draft)
            if hints != session.config.languageHints { session.config.languageHints=hints }
        }
        .onChange(of:session.config.languageHints) { _,hints in
            if Self.languageHints(hintsDraft) != hints { hintsDraft=hints.joined(separator:", ") }
        }
    }

    private var catchUp:some View {
        let value=session.config.playbackCatchUp
        let binding=$session.config.playbackCatchUp
        return SettingsGroup("译音追赶",anchor:"catchup-advanced") {
            Stepper("积压超过 \(seconds(value.enterSeconds)) 时开始加速",value:binding.enterSeconds,in:Self.range(value.exitSeconds+0.25,10),step:0.25)
            Stepper("积压低于 \(seconds(value.exitSeconds)) 时恢复原速",value:binding.exitSeconds,in:Self.range(0,value.enterSeconds-0.25),step:0.25)
            Stepper("加速平滑窗口：\(seconds(value.recoveryWindowSeconds))",value:binding.recoveryWindowSeconds,in:1...120,step:1)
            Stepper("缓冲上限：\(seconds(value.maximumBufferedSeconds))",value:binding.maximumBufferedSeconds,in:Self.range(max(10,value.enterSeconds),600),step:10)
            SettingsNote("开关和最高语速在“音频与译音”。积压超过缓冲上限时暂停播放并提示，原始译音仍完整保存。")
        }
    }
    private func seconds(_ value:Double)->String { value.formatted(.number.precision(.fractionLength(0...2)))+" 秒" }
    /// 手工编辑的数值可能超出界面范围，范围端点颠倒时仍保证合法
    private static func range(_ a:Double,_ b:Double)->ClosedRange<Double> { min(a,b)...max(a,b) }
    private static func languageHints(_ text:String)->[String] {
        text.split(whereSeparator:{ $0 == "," || $0 == "，" || $0.isWhitespace }).map(String.init)
    }
    private func chooseWhisperDirectory() {
        let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false
        panel.message="选择包含 Whisper Core ML 模型的文件夹"
        guard panel.runModal() == .OK,let url=panel.url else { return }
        session.config.localWhisper.modelDirectory=url.path
    }
}
