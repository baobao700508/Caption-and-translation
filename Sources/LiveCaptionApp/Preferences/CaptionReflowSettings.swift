import SwiftUI
import AppKit
import LiveCaptionCore

/// SaT 段落整理：开关与参数直接作用于运行配置并自动保存；模型下载在“本地模型”，Python 路径在“高级”
struct CaptionReflowSettings:View {
    @MainActor static func enabledBinding(session:AppSession)->Binding<Bool> {
        Binding(get:{ session.config.captionReflow.enabled },set:{ session.setReflowEnabled($0) })
    }
    @MainActor static func parameterBinding<Value>(session:AppSession,_ path:WritableKeyPath<SaTReflowConfiguration,Value>)->Binding<Value> {
        Binding(get:{ session.config.captionReflow.sat[keyPath:path] },set:{ value in
            var sat=session.config.captionReflow.sat;sat[keyPath:path]=value
            session.setSaTConfiguration(sat)
        })
    }
    @ObservedObject var session:AppSession
    @ObservedObject var models:LocalModelManager
    var body:some View {
        let sat=session.config.captionReflow.sat
        SettingsGroup("段落整理",detail:"SaT · 本机",anchor:"reflow") {
            Toggle("后台整理字幕",isOn:Self.enabledBinding(session:session)).accessibilityIdentifier("reflow-enabled")
            SettingsNote("开启后在本机用 SaT 把字幕整理成段落；关闭时按服务器返回的语段显示。识别、翻译和日志都不等待整理。")
            StatusRow(ready:models.sat.ready,
                      text:models.sat.ready ? "SaT 模型 \(sat.model) 已就绪" : (models.sat.active ? "SaT 正在下载…" : "尚未下载 SaT 模型 \(sat.model)"),
                      actionTitle:models.sat.ready ? "更换模型":"前往下载") { session.showSettings(.models,anchor:"sat") }
            ValueSlider(title:"换段阈值",value:Self.parameterBinding(session:session,\.paragraphThreshold),range:0.1...0.9,step:0.05) {
                $0.formatted(.number.precision(.fractionLength(2)))
            }.accessibilityIdentifier("sat-threshold")
            SettingsNote("默认 0.20，建议低于 0.50。阈值越高越难分段；不会因文字过长而强制切分。")
            if sat.paragraphThreshold > 0.5 {
                SettingsNote("阈值超过 0.50 时，模型分数可能一直达不到要求，字幕会持续不分段。",tone:.warning)
                    .accessibilityIdentifier("sat-high-threshold-warning")
            }
            Stepper("最短段落：\(sat.minimumCharacters) 字符（双语合计）",value:Self.parameterBinding(session:session,\.minimumCharacters),in:20...2000,step:20)
                .accessibilityIdentifier("sat-minimum-characters")
            SettingsNote(session.reflowStatus)
        }
    }
}
