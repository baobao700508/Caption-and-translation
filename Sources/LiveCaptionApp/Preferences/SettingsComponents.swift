import SwiftUI
import AppKit
import LiveCaptionCore

private struct SettingsHighlightKey:EnvironmentKey { static let defaultValue:String? = nil }
extension EnvironmentValues {
    /// 刚被搜索或“前往”按钮定位到的分组，其标题短暂高亮
    var settingsHighlight:String? {
        get { self[SettingsHighlightKey.self] }
        set { self[SettingsHighlightKey.self]=newValue }
    }
}

/// 设置页中的一个分组；anchor 供搜索结果和问题提示滚动定位
struct SettingsGroup<Content:View>:View {
    let title:String
    let detail:String?
    let anchor:String
    let content:Content
    @Environment(\.settingsHighlight) private var highlight
    init(_ title:String,detail:String?=nil,anchor:String,@ViewBuilder content:()->Content) {
        self.title=title;self.detail=detail;self.anchor=anchor;self.content=content()
    }
    var body:some View {
        Section {
            content
        } header: {
            HStack(alignment:.firstTextBaseline,spacing:8) {
                Text(title).foregroundStyle(highlight == anchor ? Color.teal:Color.primary)
                if let detail { Text(detail).font(.caption).fontWeight(.regular).foregroundStyle(.secondary) }
            }.animation(.easeInOut(duration:0.25),value:highlight)
        }.id(anchor)
    }
}

/// 分组内的说明文字
struct SettingsNote:View {
    enum Tone { case secondary,warning }
    let text:String
    let tone:Tone
    init(_ text:String,tone:Tone = .secondary) { self.text=text;self.tone=tone }
    var body:some View {
        Text(text).font(.caption).foregroundStyle(tone == .warning ? Color.orange:Color.secondary)
            .fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
    }
}

/// 一行就绪状态：已就绪或需要处理，可带一个直接处理的按钮
struct StatusRow:View {
    let ready:Bool
    let text:String
    var actionTitle:String?=nil
    var action:(()->Void)?=nil
    var body:some View {
        HStack(spacing:8) {
            Image(systemName:ready ? "checkmark.circle.fill":"exclamationmark.circle.fill")
                .foregroundStyle(ready ? Color.teal:Color.orange).accessibilityHidden(true)
            Text(text).font(.callout).fixedSize(horizontal:false,vertical:true)
            Spacer(minLength:8)
            if let actionTitle,let action { Button(actionTitle,action:action).controlSize(.small) }
        }
    }
}

/// 开始记录前缺少的条件，放在“模式与音源”最上方，按钮直接带到处理位置
struct SetupIssueBanner:View {
    @ObservedObject var session:AppSession
    let issue:SetupIssue
    var body:some View {
        HStack(spacing:10) {
            Image(systemName:"exclamationmark.triangle.fill").font(.title3).foregroundStyle(.orange).accessibilityHidden(true)
            VStack(alignment:.leading,spacing:2) {
                Text("开始记录前还差一步").font(.callout.weight(.semibold))
                Text(issue.message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            Spacer(minLength:8)
            Button(issue.actionTitle) { session.resolve(issue) }.buttonStyle(.borderedProminent).controlSize(.small)
                .accessibilityIdentifier("setup-issue-action")
        }.padding(.vertical,2)
    }
}

/// 记录中不能修改的选项统一说明原因
struct LockedWhileRecordingNote:View {
    @ObservedObject var session:AppSession
    var text="记录中不能修改，结束本次记录后再改。"
    var body:some View { if session.running { SettingsNote(text) } }
}

/// 路径：等宽、可选中，过长时中间省略
struct PathText:View {
    let path:String
    var body:some View {
        Text(path).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
            .lineLimit(1).truncationMode(.middle).help(path)
    }
}

/// 带显示／隐藏切换的凭据输入框
struct CredentialField:View {
    let title:String
    @Binding var text:String
    var prompt="粘贴 API Key"
    @State private var revealed=false
    var body:some View {
        LabeledContent(title) {
            HStack(spacing:6) {
                Group {
                    if revealed { TextField(title,text:$text,prompt:Text(prompt)) }
                    else { SecureField(title,text:$text,prompt:Text(prompt)) }
                }.labelsHidden().multilineTextAlignment(.trailing)
                Button { revealed.toggle() } label: { Image(systemName:revealed ? "eye.slash":"eye") }
                    .buttonStyle(.borderless).help(revealed ? "隐藏 Key":"显示 Key").accessibilityLabel(revealed ? "隐藏 Key":"显示 Key")
            }
        }
    }
}

/// 数值滑块：名称、滑块、当前值同一行
struct ValueSlider:View {
    let title:String
    @Binding var value:Double
    let range:ClosedRange<Double>
    var step:Double?=nil
    let format:(Double)->String
    var body:some View {
        LabeledContent(title) {
            HStack(spacing:10) {
                Group {
                    if let step { Slider(value:$value,in:range,step:step) } else { Slider(value:$value,in:range) }
                }.labelsHidden().accessibilityLabel(title)
                Text(format(value)).monospacedDigit().foregroundStyle(.secondary).frame(minWidth:46,alignment:.trailing)
            }.frame(maxWidth:320)
        }
    }
}

struct LevelMeter:View {
    let title:String
    let level:Float
    var body:some View {
        HStack { Text(title).font(.caption); ProgressView(value:min(Double(level)*4,1)).tint(.teal) }.accessibilityElement(children:.combine)
    }
}

/// 可选的音频设备与正在运行的应用；设置窗口打开时刷新，也可手动刷新
@MainActor final class AudioDeviceCatalog:ObservableObject {
    struct Application:Identifiable { let id:String;let name:String }
    @Published private(set) var inputs:[AudioDeviceChoice]=[]
    @Published private(set) var outputs:[AudioDeviceChoice]=[]
    @Published private(set) var applications:[Application]=[]
    func refresh() async {
        var seen=Set<String>()
        applications=NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }.compactMap { app in
            guard let id=app.bundleIdentifier,seen.insert(id).inserted else { return nil }
            return Application(id:id,name:app.localizedName ?? id)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let devices=await Task.detached { (availableAudioDevices(input:true),availableAudioDevices(input:false)) }.value
        inputs=devices.0;outputs=devices.1
    }
}
