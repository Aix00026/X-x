import SwiftUI
import UIKit
import PhotosUI

// MARK: - 历史
struct HistoryView: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        NavigationStack {
            Group {
                if app.history.items.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "clock.arrow.circlepath").font(.system(size: 44)).foregroundStyle(.secondary)
                        Text("还没有修过的图").foregroundStyle(.secondary)
                        Text("修好保存后会出现在这里，点开接着改").font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                            ForEach(app.history.items) { item in
                                if let img = app.history.image(for: item) {
                                    Image(uiImage: img).resizable().scaledToFill()
                                        .frame(height: 120).clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                        .onTapGesture {
                                            Haptics.tap()
                                            app.editorImage = img
                                            app.tab = 0
                                        }
                                        .contextMenu {
                                            Button(role: .destructive) {
                                                Haptics.warning(); app.history.delete(item)
                                            } label: { Label("删除", systemImage: "trash") }
                                        }
                                }
                            }
                        }.padding()
                    }
                }
            }
            .navigationTitle("历史")
            .onAppear { app.history.load() }
        }
    }
}

// MARK: - AI 助手
struct ChatMessage: Identifiable {
    var id = UUID()
    var fromUser: Bool
    var text: String
    var image: UIImage?
}

struct AssistantView: View {
    @EnvironmentObject var app: AppState
    @State private var messages: [ChatMessage] = [
        ChatMessage(fromUser: false, text: "我是 X-x 修图助手。发张照片给我，再告诉我怎么修，比如「去掉路人」「换成晚霞背景」「加个胶片滤镜」，我直接修好发回来。")
    ]
    @State private var input = ""
    @State private var attached: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var showPicker = false
    @State private var busy = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(messages) { m in bubble(m).id(m.id) }
                            if busy {
                                HStack { ProgressView(); Text("修图中…").foregroundStyle(.secondary) }
                            }
                        }.padding()
                    }
                    .onChange(of: messages.count) { _, _ in
                        if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                if let attached {
                    HStack {
                        Image(uiImage: attached).resizable().scaledToFill()
                            .frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 8))
                        Text("已选照片").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button { self.attached = nil } label: { Image(systemName: "xmark.circle.fill") }
                    }.padding(.horizontal)
                }
                HStack(spacing: 10) {
                    Button { Haptics.tap(); showPicker = true } label: {
                        Image(systemName: "photo.badge.plus").font(.system(size: 22))
                    }
                    TextField("告诉我怎么修…", text: $input)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.send)
                        .onSubmit { send() }
                    Button { send() } label: { Image(systemName: "arrow.up.circle.fill").font(.system(size: 28)) }
                        .disabled(busy || input.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding()
            }
            .navigationTitle("AI助手")
            .navigationBarTitleDisplayMode(.inline)
            .photosPicker(isPresented: $showPicker, selection: $pickerItem, matching: .images)
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                        await MainActor.run { attached = img }
                    }
                }
            }
        }
    }

    private func bubble(_ m: ChatMessage) -> some View {
        HStack {
            if m.fromUser { Spacer() }
            VStack(alignment: m.fromUser ? .trailing : .leading, spacing: 6) {
                if let img = m.image {
                    Image(uiImage: img).resizable().scaledToFit()
                        .frame(maxWidth: 220).clipShape(RoundedRectangle(cornerRadius: 14))
                        .onTapGesture {
                            Haptics.tap(); app.editorImage = img; app.tab = 0
                        }
                }
                if !m.text.isEmpty {
                    Text(m.text)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(m.fromUser ? Color.accentColor : Color.gray.opacity(0.18),
                                    in: RoundedRectangle(cornerRadius: 16))
                        .foregroundStyle(m.fromUser ? .white : .primary)
                }
            }
            if !m.fromUser { Spacer() }
        }
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, !busy else { return }
        Haptics.tap()
        input = ""
        let img = attached ?? app.editorImage
        messages.append(ChatMessage(fromUser: true, text: text, image: attached))
        attached = nil

        // 本地能办的先办：滤镜类指令不用后台
        if let img, let preset = Filters.all.first(where: { text.contains($0.name) && $0.name != "原图" }) {
            let out = Filters.render(img, preset.params)
            messages.append(ChatMessage(fromUser: false, text: "给你加了「\(preset.name)」滤镜，点图片可以去修图页接着改。", image: out))
            app.history.add(out)
            Notify.send(title: "X-x AI 修图完成", body: "「\(preset.name)」滤镜已加上")
            Haptics.success()
            return
        }
        guard let img else {
            messages.append(ChatMessage(fromUser: false, text: "先发一张照片给我，我才能动手修。点左下角图标选照片。"))
            return
        }
        busy = true
        Task {
            do {
                let action = text.contains("背景") ? "background" : (text.contains("扩") ? "expand" : "chat")
                let r = try await AIClient.edit(image: img, action: action, prompt: text)
                await MainActor.run {
                    busy = false
                    messages.append(ChatMessage(fromUser: false, text: r.message, image: r.image))
                    if let out = r.image {
                        app.history.add(out)
                        Notify.send(title: "X-x AI 修图完成", body: r.message)
                    }
                    Haptics.success()
                }
            } catch {
                await MainActor.run {
                    busy = false
                    messages.append(ChatMessage(fromUser: false, text: error.localizedDescription + "。滤镜类指令我本地就能办，比如说「加个胶片滤镜」。"))
                    Haptics.warning()
                }
            }
        }
    }
}

// MARK: - 素材
struct MaterialsView: View {
    @EnvironmentObject var app: AppState
    private let stickerPacks: [(String, [String])] = [
        ("表情", ["😀","😂","🥰","😎","🤩","😭","🥳","😴","🤔","🫡"]),
        ("爱心星星", ["❤️","💖","💗","✨","⭐","🌟","💫","🎀","🌸","🍀"]),
        ("食物", ["🍓","🍰","🧋","🍦","🍔","🍟","🍕","🍩","🍉","🍑"]),
        ("动物", ["🐱","🐶","🐰","🐼","🦊","🐷","🐥","🦋","🐳","🦄"]),
    ]
    private let backgrounds: [(String, [Color])] = [
        ("晚霞", [.orange, .pink]), ("海蓝", [.blue, .cyan]), ("森绿", [.green, .mint]),
        ("梦幻紫", [.purple, .pink]), ("奶油黄", [.yellow, .orange]), ("高级灰", [.gray, .black]),
    ]
    var body: some View {
        NavigationStack {
            List {
                Section("贴纸（点一下加到修图页）") {
                    ForEach(Array(stickerPacks.enumerated()), id: \.offset) { _, pack in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(pack.0).font(.subheadline).bold()
                            HStack {
                                ForEach(pack.1, id: \.self) { e in
                                    Text(e).font(.system(size: 26))
                                        .onTapGesture {
                                            Haptics.tap()
                                            app.tab = 0
                                        }
                                }
                            }
                        }.padding(.vertical, 4)
                    }
                }
                Section("背景") {
                    ForEach(Array(backgrounds.enumerated()), id: \.offset) { _, bg in
                        HStack {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(LinearGradient(colors: bg.1, startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 64, height: 40)
                            Text(bg.0)
                        }
                    }
                }
                Section("字体") {
                    Text("系统字体").font(.body)
                    Text("圆体").font(.system(.body, design: .rounded))
                    Text("衬线").font(.system(.body, design: .serif))
                    Text("等宽").font(.system(.body, design: .monospaced))
                }
                Section {
                    Text("素材为系统表情、系统字体与自制渐变，可自由使用；后续会接入免费授权素材库（Fluent Emoji、Open Peeps 等）。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("素材")
        }
    }
}

// MARK: - 我的
struct ProfileView: View {
    @AppStorage("notifyEnabled") private var notifyEnabled = true
    @State private var aiURL = AIClient.baseURL
    @State private var saved = false
    var body: some View {
        NavigationStack {
            Form {
                Section("AI 后台") {
                    TextField("接口地址，如 https://xxx.workers.dev", text: $aiURL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                    Button("保存地址") {
                        Haptics.tap(); AIClient.baseURL = aiURL; saved = true
                    }
                    Text(saved ? "已保存。密钥只放后台，手机里不存密钥。" : "AI 消除、换背景、扩图走这个后台；没填之前本地滤镜等功能照常可用。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("通知") {
                    Toggle("AI 修完发通知", isOn: $notifyEnabled)
                        .onChange(of: notifyEnabled) { _, on in
                            Haptics.selection()
                            if on { Notify.requestIfNeeded() }
                        }
                }
                Section("关于") {
                    LabeledContent("软件", value: "X-x")
                    LabeledContent("版本", value: "1.0")
                    Text("全中文修图：滤镜、调节、裁剪、文字、贴纸、涂鸦、马赛克、拼图，AI 助手一句话修图。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("我的")
        }
    }
}
