import SwiftUI
import AppKit
import LiveCaptionCore

/// 设置窗口：左侧搜索与分页，右侧分组内容；底部固定显示状态与开始／结束按钮
struct PreferencesView:View {
    @ObservedObject var session:AppSession
    @ObservedObject private var models:LocalModelManager
    @StateObject private var devices=AudioDeviceCatalog()
    @State private var query=""
    @State private var highlight:String?
    @FocusState private var searchFocused:Bool
    init(session:AppSession) {
        self.session=session
        _models=ObservedObject(wrappedValue:session.localModels)
    }
    var body:some View {
        HStack(spacing:0) {
            sidebar
            Divider()
            VStack(spacing:0) {
                header
                Divider()
                ScrollViewReader { proxy in
                    Form { page }.formStyle(.grouped)
                        .environment(\.settingsHighlight,highlight)
                        .id(session.settingsSection)
                        .onAppear { reveal(session.settingsAnchor,proxy) }
                        .onChange(of:session.settingsAnchor) { _,anchor in reveal(anchor,proxy) }
                }
                Divider()
                footer
            }
        }.frame(minWidth:740,minHeight:540).tint(.teal)
            .task { await devices.refresh() }
            .onAppear { models.refresh(session.config) }
            .onChange(of:modelSelection) { _,_ in models.refresh(session.config) }
    }

    @ViewBuilder private var page:some View {
        switch session.settingsSection {
        case .session: SessionSettings(session:session,models:models,devices:devices)
        case .services: ServiceSettings(session:session)
        case .models: LocalModelsSettings(session:session,models:models)
        case .appearance: AppearanceSettings(session:session,models:models)
        case .audio: AudioSettings(session:session,devices:devices)
        case .records: RecordSettings(session:session)
        case .advanced: AdvancedSettings(session:session)
        }
    }
    /// 模型选择变化后重新检查本地文件是否就绪
    private var modelSelection:String {
        let config=session.config
        return [config.captionReflow.sat.model,config.localWhisper.model,config.localWhisper.modelDirectory].joined(separator:"|")
    }
    private func reveal(_ anchor:String?,_ proxy:ScrollViewProxy) {
        guard let anchor else { return }
        // 等切换后的分页完成布局再滚动
        DispatchQueue.main.asyncAfter(deadline:.now()+0.08) {
            withAnimation(.easeInOut(duration:0.3)) { proxy.scrollTo(anchor,anchor:.top) }
            highlight=anchor
            if session.settingsAnchor == anchor { session.settingsAnchor=nil }
            DispatchQueue.main.asyncAfter(deadline:.now()+1.6) { if highlight == anchor { highlight=nil } }
        }
    }
    private func open(_ entry:SettingsSearchEntry) {
        session.settingsSection=entry.section
        session.settingsAnchor=entry.anchor
    }

    // MARK: 侧栏
    private var sidebar:some View {
        VStack(alignment:.leading,spacing:4) {
            Label { Text("LiveCaption") } icon: { BrandMarkView() }.font(.headline).padding(.horizontal,10).padding(.bottom,8)
            searchField.padding(.bottom,8)
            if query.isEmpty { navigation } else { searchResults }
            Spacer(minLength:8)
            UpdateControls(session:session,updater:AppUpdater.shared)
        }.padding(14).frame(width:208).background(.quaternary.opacity(0.4))
            .background { Button("") { searchFocused=true }.keyboardShortcut("f").opacity(0).accessibilityHidden(true) }
    }
    private var searchField:some View {
        HStack(spacing:6) {
            Image(systemName:"magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("搜索设置",text:$query).textFieldStyle(.plain).focused($searchFocused)
                .onSubmit { if let first=SettingsSearch.results(for:query).first { open(first) } }
                .onExitCommand { query="" }
                .accessibilityIdentifier("settings-search")
            if !query.isEmpty {
                Button { query="" } label: { Image(systemName:"xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(.secondary)
                    .help("清除搜索").accessibilityLabel("清除搜索")
            }
        }.padding(.horizontal,8).padding(.vertical,6)
            .background(Color(nsColor:.textBackgroundColor).opacity(0.6),in:RoundedRectangle(cornerRadius:7))
            .overlay(RoundedRectangle(cornerRadius:7).strokeBorder(.separator))
            .help("搜索设置（⌘F）")
    }
    private var navigation:some View {
        let attention=session.attentionSections
        return VStack(alignment:.leading,spacing:2) {
            ForEach(SettingsSection.allCases) { section in
                let selected=session.settingsSection == section
                Button { session.settingsSection=section } label: {
                    HStack(spacing:9) {
                        Image(systemName:section.icon).font(.system(size:13,weight:.medium))
                            .foregroundStyle(selected ? Color.teal:Color.secondary).frame(width:20)
                        Text(section.title)
                        Spacer(minLength:0)
                        if attention.contains(section) {
                            Circle().fill(.orange).frame(width:7,height:7).help("这里有需要处理的设置")
                        }
                    }.padding(.horizontal,10).padding(.vertical,7).frame(maxWidth:.infinity,alignment:.leading)
                        .background(selected ? Color.teal.opacity(0.15):.clear,in:RoundedRectangle(cornerRadius:7))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityValue(selected ? "已选中":(attention.contains(section) ? "需要处理":""))
                    .accessibilityIdentifier("settings-nav-"+section.rawValue)
            }
        }
    }
    private var searchResults:some View {
        let results=SettingsSearch.results(for:query)
        return ScrollView {
            VStack(alignment:.leading,spacing:2) {
                if results.isEmpty {
                    Text("没有找到“\(query)”。试试其他说法，例如“密钥”“降噪”“字号”。").font(.caption).foregroundStyle(.secondary).padding(10)
                }
                ForEach(results) { entry in
                    Button { open(entry) } label: {
                        VStack(alignment:.leading,spacing:1) {
                            Text(entry.title)
                            Text(entry.section.title).font(.caption).foregroundStyle(.secondary)
                        }.padding(.horizontal,10).padding(.vertical,6).frame(maxWidth:.infinity,alignment:.leading)
                            .background(session.settingsSection == entry.section ? Color.teal.opacity(0.08):.clear,in:RoundedRectangle(cornerRadius:7))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 标题与底栏
    private var header:some View {
        HStack(alignment:.top) {
            VStack(alignment:.leading,spacing:4) {
                Text(session.settingsSection.title).font(.title2.weight(.semibold))
                Text(session.settingsSection.summary).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("显示字幕",action:session.showSubtitles).controlSize(.small)
        }.padding(.horizontal,22).padding(.vertical,16)
    }
    private var footer:some View {
        VStack(alignment:.leading,spacing:8) {
            if let feedback=session.feedback { Text(feedback).font(.caption).foregroundStyle(.teal) }
            if let error=session.errorMessage {
                HStack(alignment:.top,spacing:6) {
                    Image(systemName:"exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityHidden(true)
                    Text(error).foregroundStyle(.orange).textSelection(.enabled).lineLimit(3).fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:4)
                    Button { session.errorMessage=nil } label: { Image(systemName:"xmark") }.buttonStyle(.borderless)
                        .help("关闭提示").accessibilityLabel("关闭提示")
                }.font(.caption)
            }
            HStack {
                VStack(alignment:.leading,spacing:3) {
                    StatusIndicator(session:session)
                    if !session.running,let issue=session.setupIssue {
                        Button { session.resolve(issue) } label: {
                            Text(issue.message+" "+issue.actionTitle+" ›").lineLimit(1)
                        }.buttonStyle(.plain).font(.caption2).foregroundStyle(.orange).accessibilityIdentifier("footer-setup-issue")
                    } else {
                        Text(session.connectionSummary).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                RecordingButton(session:session)
            }
        }.padding(.horizontal,22).padding(.vertical,12)
    }
}
