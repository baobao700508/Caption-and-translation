import SwiftUI
import LiveCaptionCore

/// 音频与译音：发给模型前的声音处理，以及同传译音的输出、音量与积压加速
struct AudioSettings:View {
    @ObservedObject var session:AppSession
    @ObservedObject var devices:AudioDeviceCatalog
    var body:some View {
        Group {
            SettingsGroup("声音处理",anchor:"processing") {
                Toggle("电脑声音轻度降噪",isOn:audioBinding(\.systemNoiseSuppression)).disabled(session.busy)
                SettingsNote("WebRTC 轻度降噪只处理发给模型的副本，不改变电脑原声播放。")
                Toggle("麦克风自动语音处理",isOn:audioBinding(\.microphoneVoiceProcessing)).disabled(session.busy)
                SettingsNote("麦克风启用时使用 Apple Voice Processing，无需在系统菜单开启“语音突显”。")
                Picker("电脑声道",selection:$session.config.systemChannelMode) {
                    Text("自动合并（推荐）").tag(ChannelSelection.auto);Text("仅左声道").tag(ChannelSelection.left);Text("仅右声道").tag(ChannelSelection.right)
                }.disabled(session.busy).onChange(of:session.config.systemChannelMode) { _,_ in Task { await session.changeInput() } }
                if session.running { SettingsNote("记录中修改会重建采集，日志会标记这段短暂缺口。") }
            }
            SettingsGroup("译音播放",detail:"仅同声传译",anchor:"playback") {
                Picker("输出设备",selection:$session.config.outputDeviceUID) {
                    Text("跟随系统输出").tag("")
                    ForEach(devices.outputs) { Text($0.name).tag($0.id) }
                    if !session.config.outputDeviceUID.isEmpty && !devices.outputs.contains(where:{ $0.id == session.config.outputDeviceUID }) {
                        Text("所选设备未连接").tag(session.config.outputDeviceUID)
                    }
                }.disabled(session.busy).onChange(of:session.config.outputDeviceUID) { _,_ in Task { await session.changeInput() } }
                ValueSlider(title:"音量",value:Binding(get:{ Double(session.volume) },set:{ session.volume=Float($0) }),range:0...1) { "\(Int(($0*100).rounded()))%" }
                Toggle("积压时自动加速播放",isOn:$session.config.playbackCatchUp.enabled).disabled(session.running || session.busy)
                if session.config.playbackCatchUp.enabled {
                    ValueSlider(title:"最高语速",value:$session.config.playbackCatchUp.maximumRate,range:1...2,step:0.05) { String(format:"%.2f×",$0) }
                        .disabled(session.running || session.busy)
                }
                SettingsNote(session.recordingMode == .interpretation ? "同声传译正在使用以上设置。加速时保持音调，不跳过任何译音。" : "只有同声传译模式会播放译音；加速时保持音调，不跳过任何译音。")
                HStack {
                    LockedWhileRecordingNote(session:session,text:"自动加速的设置在下次开始记录时生效。")
                    Spacer(minLength:8)
                    Button("刷新设备列表") { Task { await devices.refresh() } }.controlSize(.small)
                }
            }
        }
    }
    private func audioBinding(_ keyPath:WritableKeyPath<Configuration,Bool>)->Binding<Bool> {
        Binding(get:{ session.config[keyPath:keyPath] },set:{ session.setAudioOption(keyPath,$0) })
    }
}
