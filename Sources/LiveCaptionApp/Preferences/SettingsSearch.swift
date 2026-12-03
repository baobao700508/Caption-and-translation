import Foundation

/// 设置搜索的一条结果：点击后切到所在分页并滚动到对应分组
struct SettingsSearchEntry:Identifiable,Hashable {
    let title:String
    let section:SettingsSection
    let anchor:String
    let keywords:String
    var id:String { section.rawValue+"."+anchor+"."+title }
}

/// 侧栏搜索：按名称、所在分页和同义词匹配；空格分隔的多个词须同时命中
enum SettingsSearch {
    static let entries:[SettingsSearchEntry] = [
        .init(title:"记录模式",section:.session,anchor:"mode",keywords:"原文转写 书面同译 同声传译 同传 同译 转写 翻译 模式"),
        .init(title:"识别方式",section:.session,anchor:"route",keywords:"whisper google 本机 本地 在线 识别 转写服务"),
        .init(title:"翻译服务",section:.session,anchor:"route",keywords:"百炼 google qwen 翻译 供应商 provider"),
        .init(title:"翻译成（目标语言）",section:.session,anchor:"route",keywords:"目标语言 中文 英语 日语 语言"),
        .init(title:"原文语言",section:.session,anchor:"route",keywords:"whisper 英语 中文 自动检测 语言"),
        .init(title:"电脑播放声音",section:.session,anchor:"sources",keywords:"系统声音 音源 声音来源 电平"),
        .init(title:"采集范围（指定应用）",section:.session,anchor:"sources",keywords:"应用 app 浏览器 会议 音源"),
        .init(title:"麦克风",section:.session,anchor:"sources",keywords:"麦克风 输入设备 现场 讲话 音源 电平"),
        .init(title:"百炼 API Key",section:.services,anchor:"bailian",keywords:"阿里云 凭据 密钥 key 账号 qwen"),
        .init(title:"百炼工作空间 ID",section:.services,anchor:"bailian",keywords:"阿里云 workspace 工作空间 账号"),
        .init(title:"百炼服务地区",section:.services,anchor:"bailian",keywords:"新加坡 北京 地区 region"),
        .init(title:"Google API Key",section:.services,anchor:"google",keywords:"凭据 密钥 key 账号 gemini"),
        .init(title:"凭据保存方式",section:.services,anchor:"credential-storage",keywords:"加密 安全 密钥 key 钥匙串"),
        .init(title:"Whisper 模型下载",section:.models,anchor:"whisper",keywords:"本机 本地 离线 gpu 下载 安装 模型"),
        .init(title:"SaT 模型下载",section:.models,anchor:"sat",keywords:"整理 分段 下载 安装 模型"),
        .init(title:"模型存储位置",section:.models,anchor:"storage",keywords:"文件夹 磁盘 空间 目录"),
        .init(title:"字幕显示内容",section:.appearance,anchor:"layout",keywords:"原文 译文 双语 显示"),
        .init(title:"字号",section:.appearance,anchor:"style",keywords:"字体 大小 文字 阅读"),
        .init(title:"背景不透明度",section:.appearance,anchor:"style",keywords:"透明度 背景 颜色"),
        .init(title:"鼠标穿透",section:.appearance,anchor:"window",keywords:"点击 穿透 浮窗"),
        .init(title:"浮窗位置与迷你条",section:.appearance,anchor:"window",keywords:"重置位置 收起 展开 迷你条 浮窗"),
        .init(title:"后台整理字幕（SaT）",section:.appearance,anchor:"reflow",keywords:"段落 分段 整理 sat"),
        .init(title:"换段阈值与最短段落",section:.appearance,anchor:"reflow",keywords:"阈值 段落 长度 分段 sat"),
        .init(title:"降噪",section:.audio,anchor:"processing",keywords:"噪音 webrtc 声音处理 电脑声音"),
        .init(title:"麦克风语音处理",section:.audio,anchor:"processing",keywords:"语音突显 回声 voice processing"),
        .init(title:"电脑声道",section:.audio,anchor:"processing",keywords:"左声道 右声道 立体声"),
        .init(title:"译音输出设备",section:.audio,anchor:"playback",keywords:"扬声器 耳机 输出 设备 同传"),
        .init(title:"译音音量",section:.audio,anchor:"playback",keywords:"音量 声音大小 同传"),
        .init(title:"积压时自动加速",section:.audio,anchor:"playback",keywords:"追赶 语速 加速 延迟 同传"),
        .init(title:"记录保存位置",section:.records,anchor:"logs",keywords:"日志 目录 文件夹 transcript live.md"),
        .init(title:"复制 AI 接续提示",section:.records,anchor:"logs",keywords:"ai 接续 追课 提示"),
        .init(title:"录音回听",section:.records,anchor:"recordings",keywords:"录音 回听 播放 wav 音频"),
        .init(title:"AI 标题与摘要",section:.records,anchor:"ai",keywords:"ai 摘要 标题 索引 index cpa 补齐"),
        .init(title:"百炼传输方式",section:.advanced,anchor:"bailian-advanced",keywords:"webrtc websocket 传输 opus pcm 连接"),
        .init(title:"语段检测",section:.advanced,anchor:"bailian-advanced",keywords:"vad 说话人 检测 断句"),
        .init(title:"Google 模型 ID",section:.advanced,anchor:"google-advanced",keywords:"gemini 模型 转写模型 翻译模型"),
        .init(title:"Google 转写语言提示",section:.advanced,anchor:"google-advanced",keywords:"语言提示 language hints 语言"),
        .init(title:"Whisper 模型 ID 与更新间隔",section:.advanced,anchor:"whisper-advanced",keywords:"whisper 更新间隔 速度 模型目录"),
        .init(title:"SaT Python 路径与超时",section:.advanced,anchor:"sat-advanced",keywords:"python 环境 路径 超时"),
        .init(title:"译音追赶参数",section:.advanced,anchor:"catchup-advanced",keywords:"追赶 水位 缓冲 上限"),
        .init(title:"设置文件",section:.advanced,anchor:"settings-file",keywords:"配置 json 导入 重新读取 恢复默认 重置 文件")
    ]
    static func results(for query:String)->[SettingsSearchEntry] {
        let terms=query.lowercased().split(whereSeparator:\.isWhitespace).map(String.init)
        guard !terms.isEmpty else { return [] }
        return entries.filter { entry in
            let text=(entry.title+" "+entry.section.title+" "+entry.keywords).lowercased()
            return terms.allSatisfy { text.contains($0) }
        }
    }
}
