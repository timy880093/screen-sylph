import ServiceManagement
import SwiftUI

private extension EnvironmentValues {
    @Entry var scrollTo: (UUID) -> Void = { _ in }
}

// SwiftUI 不會把鍵盤焦點所在的控制項捲進可見範圍，可能在看不到時誤觸
private struct ScrollOnFocus: ViewModifier {
    @Environment(\.scrollTo) private var scrollTo
    @State private var id = UUID()
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .focused($focused)
            .onChange(of: focused) { if focused { scrollTo(id) } }
            .id(id)
    }
}

private extension View {
    func scrollsOnFocus() -> some View { modifier(ScrollOnFocus()) }
}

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
            ScrollViewReader { proxy in ScrollView {
                // LazyVStack 會卸載畫面外的項目，Tab 因此走不到
                VStack(spacing: 16) {
                    SceneSettings(settings: settings)
                    DailyScheduleSettings(controller: settings.controller)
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
            .environment(\.scrollTo) { proxy.scrollTo($0) }
            // 讓 Tab 先走完捲動區，再到「關閉」
            .focusSection() }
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
                        .scrollsOnFocus()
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
                    .scrollsOnFocus()
                HStack {
                    Button("選擇 MP4…") { settings.chooseVideo(for: key) }
                        .disabled(state.pending[key] != nil)
                        .accessibilityLabel("\(name)：選擇 MP4")
                        .scrollsOnFocus()
                    Button("移除動態桌布") { settings.controller.clearVideo(key) }
                        .disabled(state.paths[key] == nil && state.pending[key] == nil)
                        .accessibilityLabel("\(name)：移除動態桌布")
                        .scrollsOnFocus()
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
        .scrollsOnFocus()
        DisclosureGroup("本次輪播 · \(playlist.urls.count) 支影片") {
            ForEach(playlist.urls.indices, id: \.self) { index in
                let url = playlist.urls[index]
                Label(url.lastPathComponent, systemImage: url.path == state.paths[key] ? "play.fill" : "film")
                    .lineLimit(1)
                    .help(url.path)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .scrollsOnFocus()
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
    @FocusState private var nameFocused: Bool
    private var state: AppState { settings.controller.state }

    var body: some View {
        DisclosureGroup("桌布情境（\(state.scenes.count)）") {
            VStack(alignment: .leading, spacing: 10) {
                Text("保存已連線螢幕的目前影片和顯示模式。套用時只更換對應螢幕，並停止該螢幕的輪播。")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    TextField("情境名稱", text: $name).focused($nameFocused)
                    Button("保存目前配置") {
                        do {
                            try settings.controller.saveScene(named: name)
                            name = ""
                            error = nil
                            // 按鈕隨後停用，不移走焦點會讓 Tab 從視窗開頭重來
                            nameFocused = true
                        } catch let failure { error = failure.localizedDescription }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .scrollsOnFocus()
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
                    .scrollsOnFocus()
                }
            }
            .padding(.top, 6)
            .disabled(!state.pending.isEmpty || state.applyingScene != nil)
        }
        .scrollsOnFocus()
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

@MainActor
private struct DailyScheduleSettings: View {
    let controller: WallpaperController
    @State private var hour = 9
    @State private var minute = 0
    @State private var sceneID: UUID?
    @State private var error: String?
    private var state: AppState { controller.state }

    private func update(_ change: (inout DailySchedule) -> Void) {
        var schedule = state.schedule
        change(&schedule)
        do {
            try controller.setSchedule(schedule)
            error = nil
        } catch let failure { error = failure.localizedDescription }
    }

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 10) {
                if state.scenes.isEmpty {
                    Text("請先在「桌布情境」保存一組影片").foregroundStyle(.secondary)
                } else {
                    Toggle("啟用每日切換", isOn: Binding(
                        get: { state.schedule.enabled },
                        set: { enabled in update { $0.enabled = enabled } }
                    ))
                    .disabled(state.schedule.rules.isEmpty)
                    .scrollsOnFocus()
                    Text("啟用時依本地時間切換已有桌布的螢幕。手動換片會保留到下一次切換。")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(state.schedule.rules) { rule in
                        HStack {
                            Text(rule.time).monospacedDigit()
                            Text(state.scenes.first { $0.id == rule.sceneID }?.name ?? "").lineLimit(1)
                            Spacer()
                            Button("移除") {
                                update { schedule in
                                    schedule.rules.removeAll { $0.id == rule.id }
                                    if schedule.rules.isEmpty { schedule.enabled = false }
                                }
                            }
                            .accessibilityLabel("移除每日 \(rule.time) 的切換")
                        }
                        .scrollsOnFocus()
                    }
                    HStack {
                        Picker("時", selection: $hour) {
                            ForEach(0..<24, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                        }.labelsHidden().fixedSize()
                        Text(":")
                        Picker("分", selection: $minute) {
                            ForEach(0..<60, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                        }.labelsHidden().fixedSize()
                        Picker("情境", selection: $sceneID) {
                            Text("選擇情境").tag(UUID?.none)
                            ForEach(state.scenes) { Text($0.name).tag(Optional($0.id)) }
                        }.labelsHidden()
                        Button("新增時段") {
                            guard let sceneID else { return }
                            update { $0.rules.append(.init(minute: hour * 60 + minute, sceneID: sceneID)) }
                        }
                        .disabled(sceneID == nil)
                    }
                    .scrollsOnFocus()
                    .onChange(of: state.scenes) {
                        if !state.scenes.contains(where: { $0.id == sceneID }) { sceneID = nil }
                    }
                    if let error { Text(error).foregroundStyle(.red) }
                }
            }
            .padding(.top, 6)
        } label: {
            HStack {
                Text("每日切換")
                Spacer()
                if let next = state.nextChange {
                    Text("下次 \(next.rule.time)").foregroundStyle(.secondary)
                } else {
                    Text(state.schedule.enabled ? "已啟用" : "未啟用").foregroundStyle(.secondary)
                }
            }
        }
        .scrollsOnFocus()
        if let message = state.scheduleError {
            Text("每日切換失敗，\(message)").foregroundStyle(.red)
        }
    }
}
