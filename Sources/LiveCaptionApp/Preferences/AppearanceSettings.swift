import SwiftUI
import LiveCaptionCore

/// 字幕与外观：显示内容、阅读样式、浮窗操作与段落整理
struct AppearanceSettings:View {
    @ObservedObject var session:AppSession
    @ObservedObject var models:LocalModelManager
    var body:some View {
        Group {
            SettingsGroup("显示内容",anchor:"layout") {
                if session.config.pipeline == .translate {
                    LayoutSelector(session:session).labelsHidden()
                    if session.config.subtitleLayout == .source {
                        SettingsNote("当前只显示原文，译文仍写入日志。选择“译文”或“双语”即可显示翻译。",tone:.warning)
                    } else { SettingsNote("字幕窗的更多菜单和菜单栏也可以随时切换。") }
                } else {
                    SettingsNote("原文转写只显示原文；切换到书面同译或同声传译后，可选原文、译文或双语。")
                }
            }
            SettingsGroup("阅读样式",anchor:"style") {
                ValueSlider(title:"字号",value:$session.fontSize,range:InterfacePreferences.fontSizeRange,step:1) { "\(Int($0)) pt" }
                ValueSlider(title:"背景不透明度",value:$session.overlayOpacity,range:InterfacePreferences.opacityRange) { "\(Int(($0*100).rounded()))%" }
                Text("字幕预览 · 今天我们将讨论储能。").font(.system(size:session.fontSize)).lineLimit(2)
                    .frame(maxWidth:.infinity,alignment:.leading).padding(12).foregroundStyle(.white)
                    .background(.black.opacity(session.overlayOpacity),in:RoundedRectangle(cornerRadius:10))
                    .accessibilityLabel("字幕预览")
                Button("恢复默认样式") { session.fontSize=25;session.overlayOpacity=0.85 }
                    .disabled(session.fontSize == 25 && session.overlayOpacity == 0.85)
            }
            SettingsGroup("字幕浮窗",anchor:"window") {
                Toggle("鼠标穿透",isOn:$session.passthrough)
                SettingsNote("开启后点击会穿过完整字幕窗；迷你控制条和菜单栏始终可以操作。重启应用后自动关闭。")
                HStack {
                    Button("展开字幕",action:session.showSubtitles)
                    Button("收起为迷你条",action:session.collapseSubtitles)
                    Button("重置位置") { session.overlay?.resetPosition() }
                }
            }
            CaptionReflowSettings(session:session,models:models)
        }
    }
}
