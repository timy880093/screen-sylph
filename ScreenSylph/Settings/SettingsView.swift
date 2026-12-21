import ServiceManagement
import SwiftUI

@MainActor
struct SettingsView: View {
    let settings: SettingsWindowController

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("動態桌布").font(.title2.bold())
                Spacer()
                Button(settings.controller.state.paused ? "繼續全部播放" : "暫停全部播放") {
                    settings.controller.togglePause()
                }
                .keyboardShortcut("p", modifiers: .command)
                .accessibilityIdentifier("settings.pause")
            }
            .padding()
            LoginItemSection(loginItem: settings.loginItem)
                .padding(.horizontal)
                .padding(.bottom)
            Divider()
            ScrollView {
                LazyVStack(spacing: 16) {
                    SceneSettings(settings: settings)
                    if settings.screens.isEmpty {
                        ContentUnavailableView("沒有連接的螢幕", systemImage: "display",
                                               description: Text("連接螢幕後即可設定動態桌布"))
                    }
                    ForEach(settings.screens) { screen in
                        DisplaySettingsCard(key: screen.id, name: screen.name,
                                            aspectRatio: screen.aspectRatio,
                                            settings: settings)
                    }
                }
                .padding()
            }
            HStack {
                Text("預覽為靜態縮圖，不播放聲音或影片").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("關閉") { settings.close() }
                    .keyboardShortcut("w", modifiers: .command)
            }
            .padding()
        }
        .frame(minWidth: 480, minHeight: 360)
        .onExitCommand { settings.close() }
    }
}

@MainActor
private struct LoginItemSection: View {
    let loginItem: LoginItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("登入時自動啟動", isOn: Binding(get: { loginItem.isOn },
                                              set: { loginItem.setEnabled($0) }))
                .accessibilityIdentifier("settings.launchAtLogin")
            if loginItem.status == .requiresApproval {
                HStack {
                    Text("需在系統設定的登入項目核准後才會生效").font(.caption).foregroundStyle(.secondary)
                    Button("打開系統設定") { SMAppService.openSystemSettingsLoginItems() }
                        .controlSize(.small)
                }
            }
            if let error = loginItem.error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

@MainActor
private struct DisplaySettingsCard: View {
    let key: String
    let name: String
    let aspectRatio: CGFloat
    let settings: SettingsWindowController
    private var state: AppState { settings.controller.state }

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                if state.sourceStatus[key] == nil {
                    VideoPreview(path: state.paths[key], fit: state.fits[key] == true, aspectRatio: aspectRatio)
                        .id(state.paths[key])
                        .id(state.previewRevisions[key])
                }
                Text(state.paths[key].map { URL(fileURLWithPath: $0).lastPathComponent } ?? "尚未設定影片")
                    .textSelection(.enabled)
                    .lineLimit(2)
                    .help(state.paths[key] ?? "請選擇本機 MP4")
                if state.pending[key] != nil {
                    ProgressView("正在檢查影片…").controlSize(.small)
                }
                if let status = state.sourceStatus[key] {
                    Label(status.message, systemImage: status == .failed ? "exclamationmark.triangle" : "externaldrive")
                        .foregroundStyle(status == .failed ? Color.red : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("重試原影片") { settings.controller.retrySource(for: key) }
                        .disabled(status == .checking || state.pending[key] != nil)
                        .accessibilityLabel("\(name)：重試原影片")
                        .accessibilityIdentifier("settings.retry.\(key)")
                }
                if let error = state.errors[key] {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let playlist = state.playlists[key] {
                    rotationControls(playlist)
                        .disabled(state.pending[key] != nil)
                }
                Toggle("完整顯示（不裁切）", isOn: Binding(
                    get: { state.fits[key] == true },
                    set: { value in
                        if value != (state.fits[key] == true) { settings.controller.toggleFit(key) }
                    }))
                    .disabled(state.applyingScene != nil && state.pending[key] != nil)
                    .accessibilityLabel("\(name)：完整顯示")
                HStack {
                    Button("選擇 MP4…") { settings.chooseVideo(for: key) }
                        .disabled(state.pending[key] != nil)
                        .accessibilityLabel("\(name)：選擇 MP4")
                    Button("移除動態桌布") { settings.controller.clearVideo(key) }
                        .disabled(state.paths[key] == nil && state.pending[key] == nil)
                        .accessibilityLabel("\(name)：移除動態桌布")
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label(name, systemImage: "display").font(.headline)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings.display.\(key)")
    }

    @ViewBuilder
    private func rotationControls(_ playlist: AppState.Playlist) -> some View {
        HStack {
            Picker("輪播間隔", selection: Binding(
                get: { playlist.minutes },
                set: { settings.controller.setRotationInterval($0, for: key) }
            )) {
                ForEach(AppState.Playlist.intervals, id: \.self) { Text("\($0) 分鐘").tag($0) }
            }
            .fixedSize()
            Button("下一支") { settings.controller.nextVideo(for: key) }
                .disabled(!state.shouldPlay)
                .accessibilityIdentifier("settings.next.\(key)")
            Button("停止輪播") { settings.controller.stopRotation(for: key) }
                .accessibilityIdentifier("settings.stopRotation.\(key)")
        }
        DisclosureGroup("本次輪播 · \(playlist.urls.count) 支影片") {
            ForEach(playlist.urls.indices, id: \.self) { index in
                let url = playlist.urls[index]
                Label(url.lastPathComponent, systemImage: url.path == state.paths[key] ? "play.fill" : "film")
                    .lineLimit(1)
                    .help(url.path)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        if playlist.unavailable {
            Text("沒有其他可播放的影片，請確認清單中的檔案").foregroundStyle(.red)
        }
    }
}

@MainActor
private struct SceneSettings: View {
    let settings: SettingsWindowController
    @State private var name = ""
    @State private var error: String?
    @State private var deleting: WallpaperScene?
    private var state: AppState { settings.controller.state }

    var body: some View {
        DisclosureGroup("桌布情境（\(state.scenes.count)）") {
            VStack(alignment: .leading, spacing: 10) {
                Text("保存已連線螢幕的目前影片和顯示模式。套用時只更換對應螢幕，並停止該螢幕的輪播。")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    TextField("情境名稱", text: $name)
                    Button("保存目前配置") {
                        do {
                            try settings.controller.saveScene(named: name)
                            name = ""
                            error = nil
                        } catch let failure { error = failure.localizedDescription }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if let error { Text(error).foregroundStyle(.red) }
                ForEach(state.scenes) { scene in
                    HStack {
                        Text(scene.name).lineLimit(1).help(scene.name)
                        Spacer()
                        Text("\(scene.displays.count) 台螢幕").foregroundStyle(.secondary)
                        Button("套用") { settings.applyScene(scene.id) }
                            .accessibilityLabel("套用情境 \(scene.name)")
                        Button(role: .destructive) { deleting = scene } label: {
                            Image(systemName: "trash")
                        }
                        .accessibilityLabel("刪除情境 \(scene.name)")
                    }
                }
            }
            .padding(.top, 6)
            .disabled(!state.pending.isEmpty || state.applyingScene != nil)
        }
        .alert("刪除桌布情境？", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { scene in
            Button("取消", role: .cancel) {}
            Button("刪除", role: .destructive) {
                do { try settings.controller.deleteScene(scene.id) }
                catch let failure { error = failure.localizedDescription }
            }
        } message: { scene in
            Text("刪除「\(scene.name)」會保留目前桌布及原始影片。")
        }
    }
}
