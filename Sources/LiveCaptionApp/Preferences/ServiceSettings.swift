import SwiftUI
import LiveCaptionCore

/// 服务账号：所有云端语音服务的凭据集中在这一页，输入即自动加密保存
struct ServiceSettings:View {
    @ObservedObject var session:AppSession
    private var locked:Bool { session.running || session.busy }
    var body:some View {
        Group {
            SettingsGroup("阿里云百炼",detail:"书面同译 · 同声传译",anchor:"bailian") {
                StatusRow(ready:bailianProblem == nil,text:bailianProblem ?? "已就绪，凭据已加密保存在本机")
                Picker("服务地区",selection:$session.config.bailianRegion) {
                    Text("新加坡").tag(BailianRegion.singapore);Text("北京").tag(BailianRegion.beijing)
                }
                TextField("工作空间 ID",text:trimmed(\.bailianWorkspaceID),prompt:Text("工作空间 ID，不是显示名称"))
                    .accessibilityIdentifier("bailian-workspace")
                CredentialField(title:"API Key",text:trimmed(\.bailianAPIKey)).accessibilityIdentifier("bailian-key")
                SettingsNote("API Key 与工作空间必须属于所选地区。书面同译只请求文字；同声传译另请求译音。")
            }.disabled(locked)
            SettingsGroup("Google",detail:"在线原文转写 · 同声传译",anchor:"google") {
                StatusRow(ready:!session.config.apiKey.isEmpty,text:session.config.apiKey.isEmpty ? "还没有填写 API Key" : "已就绪，凭据已加密保存在本机")
                CredentialField(title:"API Key",text:trimmed(\.apiKey)).accessibilityIdentifier("google-key")
            }.disabled(locked)
            SettingsGroup("凭据保存方式",anchor:"credential-storage") {
                SettingsNote("修改后自动加密保存在本机（credentials.sealed，只有这台 Mac 能解密），不写入设置文件、字幕或日志；清空输入框即删除。本机 Whisper 转写和本地模型下载不需要任何 Key。")
                SettingsNote("AI 标题与摘要使用独立的服务和 Key，在“记录与回听”中设置。")
                LockedWhileRecordingNote(session:session,text:"记录中不能修改服务凭据，结束本次记录后再改。")
            }
        }
    }
    private var bailianProblem:String? {
        let config=session.config
        if config.bailianWorkspaceID.isEmpty && config.bailianAPIKey.isEmpty { return "还没有填写工作空间 ID 和 API Key" }
        if config.bailianWorkspaceID.isEmpty { return "还没有填写工作空间 ID" }
        if config.bailianWorkspaceID.range(of:"^[a-zA-Z0-9][a-zA-Z0-9-]{0,62}$",options:.regularExpression) == nil { return "工作空间 ID 只能包含字母、数字和连字符" }
        if config.bailianAPIKey.isEmpty { return "还没有填写 API Key" }
        return nil
    }
    /// 粘贴时常带首尾空格或换行，写入前去掉
    private func trimmed(_ keyPath:WritableKeyPath<Configuration,String>)->Binding<String> {
        Binding(get:{ session.config[keyPath:keyPath] },set:{ session.config[keyPath:keyPath]=$0.trimmingCharacters(in:.whitespacesAndNewlines) })
    }
}
