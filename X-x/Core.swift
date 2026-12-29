import SwiftUI
import UIKit
import UserNotifications

// MARK: - 触感反馈
enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func medium() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
    static func selection() { UISelectionFeedbackGenerator().selectionChanged() }
}

// MARK: - 通知
enum Notify {
    static func requestIfNeeded() {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { s in
            if s.authorizationStatus == .notDetermined {
                center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
            }
        }
    }
    static func send(title: String, body: String) {
        guard UserDefaults.standard.bool(forKey: "notifyEnabled") || UserDefaults.standard.object(forKey: "notifyEnabled") == nil else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }
}

// MARK: - AI 后台接口（密钥只放后台，手机只存接口地址）
enum AIClient {
    static var baseURL: String {
        get { UserDefaults.standard.string(forKey: "aiBaseURL") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "aiBaseURL") }
    }
    static var configured: Bool { !baseURL.trimmingCharacters(in: .whitespaces).isEmpty }

    struct Result { var image: UIImage?; var message: String }

    /// action: remove(消除/去人物) / background(换背景) / expand(扩图) / chat(助手对话修图)
    static func edit(image: UIImage, action: String, prompt: String) async throws -> Result {
        let base = baseURL.trimmingCharacters(in: .whitespaces)
        guard !base.isEmpty, let url = URL(string: base.hasSuffix("/") ? base + "edit" : base + "/edit") else {
            throw NSError(domain: "X-x", code: 1, userInfo: [NSLocalizedDescriptionKey: "还没配置 AI 后台地址，去「我的」里填一下"])
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(UIDevice.current.identifierForVendor?.uuidString ?? "unknown", forHTTPHeaderField: "X-Device-ID")
        req.timeoutInterval = 120
        let jpeg = image.jpegData(compressionQuality: 0.85)?.base64EncodedString() ?? ""
        let body: [String: Any] = ["action": action, "prompt": prompt, "image_base64": jpeg]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw NSError(domain: "X-x", code: 2, userInfo: [NSLocalizedDescriptionKey: "AI 后台返回异常，稍后再试"])
        }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "X-x", code: 3, userInfo: [NSLocalizedDescriptionKey: "AI 后台返回看不懂"])
        }
        var img: UIImage?
        if let b64 = obj["image_base64"] as? String, let d = Data(base64Encoded: b64) { img = UIImage(data: d) }
        return Result(image: img, message: obj["message"] as? String ?? "修好了")
    }
}

// MARK: - 历史记录
struct HistoryItem: Identifiable, Codable {
    var id: String
    var date: Date
    var file: String
}

final class HistoryStore: ObservableObject {
    @Published var items: [HistoryItem] = []
    private var dir: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("History")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    init() { load() }
    func load() {
        let f = dir.appendingPathComponent("index.json")
        if let data = try? Data(contentsOf: f),
           let list = try? JSONDecoder().decode([HistoryItem].self, from: data) {
            items = list.sorted { $0.date > $1.date }
        }
    }
    private func saveIndex() {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: dir.appendingPathComponent("index.json"))
        }
    }
    func add(_ image: UIImage) {
        let id = UUID().uuidString
        let file = id + ".jpg"
        guard let data = image.jpegData(compressionQuality: 0.9) else { return }
        try? data.write(to: dir.appendingPathComponent(file))
        items.insert(HistoryItem(id: id, date: Date(), file: file), at: 0)
        saveIndex()
    }
    func image(for item: HistoryItem) -> UIImage? {
        UIImage(contentsOfFile: dir.appendingPathComponent(item.file).path)
    }
    func delete(_ item: HistoryItem) {
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(item.file))
        items.removeAll { $0.id == item.id }
        saveIndex()
    }
}

// MARK: - 全局状态
final class AppState: ObservableObject {
    @Published var tab: Int = 0
    @Published var editorImage: UIImage?
    let history = HistoryStore()
}

// MARK: - 液态玻璃（iOS 26 系统材质，低版本毛玻璃兜底）
struct GlassCard: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18))
        } else {
            content.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
        }
    }
}
extension View {
    func glassCard() -> some View { modifier(GlassCard()) }
}
