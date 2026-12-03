import SwiftUI
import LiveCaptionCore

/// 记录与回听：会话记录保存在哪里、怎么回听录音、是否生成 AI 标题与摘要
struct RecordSettings:View {
    @ObservedObject var session:AppSession
    var body:some View {
        Group {
            SettingsGroup("保存位置",anchor:"logs") {
                LabeledContent(session.currentDirectory == nil ? "记录文件夹":"本次记录") {
                    PathText(path:session.currentDirectory?.path ?? (session.config.logDirectory as NSString).expandingTildeInPath)
                }
                HStack {
                    Button("打开记录文件夹",action:session.revealLogs)
                    Button("更改保存位置…",action:session.chooseLogDirectory).disabled(session.running || session.busy)
                    Button("复制 AI 接续提示",action:session.copyCatchUpPrompt).disabled(session.currentDirectory == nil)
                }
                SettingsNote("开始后持续保存，收起字幕不影响记录。live.md 是随时可读的最近内容，transcript.md 保存整场；更改保存位置需先结束记录。")
            }
            SettingsGroup("录音回听",anchor:"recordings") {
                if session.running {
                    Button("结束记录并回听上传音频") { Task { await session.endAndListen() } }.disabled(session.busy)
                    SettingsNote("结束后再回听，避免播放的录音再次被采集。")
                } else {
                    ForEach(RecordingTrack.allCases) { track in
                        HStack {
                            Text(track.title)
                            Spacer()
                            if session.recordingPlayback == track.rawValue { Label("播放中",systemImage:"speaker.wave.2.fill").font(.caption).foregroundStyle(.teal) }
                            Button(session.recordingPlayback == track.rawValue ? "停止":"播放") {
                                if session.recordingPlayback == track.rawValue { session.stopRecordingPlayback() } else { session.playRecording(track) }
                            }.disabled(!session.hasRecording(track) || session.busy)
                        }
                    }
                }
                HStack {
                    Button("打开录音文件夹",action:session.revealAudio).disabled(session.currentDirectory == nil)
                    Button("选择历史录音…",action:session.chooseAudioSession).disabled(session.running || session.busy)
                }
                DisclosureGroup("关于录音文件") {
                    VStack(alignment:.leading,spacing:6) {
                        SettingsNote("每次记录自动保存上传音频，以及降噪前的系统声／麦克风输入，与文字日志放在同一会话目录。")
                        SettingsNote("模型输入录音保留交给客户端连接的 16 kHz 单声道 PCM16，不做回听增强。百炼连接随后编码为 Opus 传输，因此该录音不是服务端解码回传；原生编码器的输入另存为对照轨。同传另存返回的译音。麦克风对比轨可能已经过 Apple 语音处理；缺口见日志。")
                        SettingsNote("WAV 保存在本机；上传轨约 115 MB／小时，每条对比轨约 346 MB／小时；麦克风有对齐前后两条对比轨。旧会话未保存的录音无法恢复。")
                    }.padding(.top,4)
                }.font(.callout)
            }
            AIRecordSettings(controller:session.aiRecords,root:URL(fileURLWithPath:(session.config.logDirectory as NSString).expandingTildeInPath))
        }
    }
}
