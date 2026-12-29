import SwiftUI
import UIKit
import PhotosUI
import Photos

struct OverlayItem: Identifiable {
    var id = UUID()
    var text: String
    var isSticker: Bool
    var x: CGFloat = 0.5
    var y: CGFloat = 0.5
    var size: CGFloat = 42
    var color: Color = .white
}

struct Stroke: Identifiable {
    var id = UUID()
    var points: [CGPoint] = []   // 归一化坐标
    var color: Color = .red
    var width: CGFloat = 0.012
}

enum Tool: String, CaseIterable {
    case filter = "滤镜", adjust = "调节", crop = "裁剪", text = "文字",
         sticker = "贴纸", doodle = "涂鸦", mosaic = "马赛克", collage = "拼图", ai = "AI"
    var icon: String {
        switch self {
        case .filter: return "camera.filters"
        case .adjust: return "slider.horizontal.3"
        case .crop: return "crop"
        case .text: return "textformat"
        case .sticker: return "face.smiling"
        case .doodle: return "pencil.tip"
        case .mosaic: return "square.grid.3x3.fill"
        case .collage: return "rectangle.split.2x2"
        case .ai: return "sparkles"
        }
    }
}

struct EditorView: View {
    @EnvironmentObject var app: AppState
    @State private var base: UIImage?
    @State private var undoStack: [UIImage] = []
    @State private var tool: Tool = .filter
    @State private var filterName = "原图"
    @State private var params = AdjustParams.identity
    @State private var overlays: [OverlayItem] = []
    @State private var doodles: [Stroke] = []
    @State private var mosaics: [Stroke] = []
    @State private var currentStroke: Stroke?
    @State private var pickerItem: PhotosPickerItem?
    @State private var collageItems: [PhotosPickerItem] = []
    @State private var showPicker = false
    @State private var showCollage = false
    @State private var newText = ""
    @State private var textColor: Color = .white
    @State private var brushColor: Color = .red
    @State private var brushWidth: Double = 0.012
    @State private var aiBusy = false
    @State private var message: String?
    @State private var shareImage: UIImage?
    @State private var filterThumbs: [String: UIImage] = [:]

    private var displayImage: UIImage? {
        guard let base else { return nil }
        return params == .identity ? base : Filters.render(base, params)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                canvas
                toolBar
                panel.frame(height: 190)
            }
            .navigationTitle("X-x 修图")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { Haptics.tap(); showPicker = true } label: { Image(systemName: "photo.on.rectangle.angled") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack {
                        Button { undo() } label: { Image(systemName: "arrow.uturn.backward") }
                            .disabled(undoStack.isEmpty)
                        Button { save() } label: { Text("保存").bold() }
                            .disabled(base == nil)
                    }
                }
            }
            .photosPicker(isPresented: $showPicker, selection: $pickerItem, matching: .images)
            .photosPicker(isPresented: $showCollage, selection: $collageItems, maxSelectionCount: 4, matching: .images)
            .onChange(of: pickerItem) { _, item in load(item) }
            .onChange(of: collageItems) { _, items in makeCollage(items) }
            .onChange(of: app.editorImage) { _, img in
                if let img { setBase(img, pushUndo: false) }
            }
            .alert("提示", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("好") { message = nil }
            } message: { Text(message ?? "") }
            .sheet(item: Binding(get: { shareImage.map { ShareBox(image: $0) } }, set: { shareImage = $0?.image })) { box in
                ShareSheet(image: box.image)
            }
        }
    }

    // MARK: 画布
    private var canvas: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.opacity(0.92)
                if let img = displayImage {
                    let rect = fittedRect(imageSize: img.size, in: geo.size)
                    Image(uiImage: img)
                        .resizable().scaledToFit()
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                    if !mosaics.isEmpty || currentStroke != nil && tool == .mosaic {
                        Image(uiImage: Filters.pixelated(img))
                            .resizable().scaledToFit()
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                            .mask(strokePath(strokes: mosaics + (tool == .mosaic ? [currentStroke].compactMap { $0 } : []), rect: rect))
                    }
                    strokeLayer(strokes: doodles + (tool == .doodle ? [currentStroke].compactMap { $0 } : []), rect: rect)
                    ForEach($overlays) { $item in
                        Text(item.text)
                            .font(.system(size: item.size, weight: .bold))
                            .foregroundStyle(item.color)
                            .shadow(radius: 2)
                            .position(x: rect.minX + item.x * rect.width, y: rect.minY + item.y * rect.height)
                            .gesture(DragGesture().onChanged { v in
                                $item.x.wrappedValue = min(max((v.location.x - rect.minX) / rect.width, 0), 1)
                                $item.y.wrappedValue = min(max((v.location.y - rect.minY) / rect.height, 0), 1)
                            }.onEnded { _ in Haptics.selection() })
                            .onLongPressGesture { Haptics.medium(); overlays.removeAll { $0.id == item.id } }
                    }
                    if tool == .doodle || tool == .mosaic {
                        Color.clear.contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 0)
                                .onChanged { v in
                                    let p = CGPoint(x: (v.location.x - rect.minX) / rect.width,
                                                    y: (v.location.y - rect.minY) / rect.height)
                                    if currentStroke == nil {
                                        currentStroke = Stroke(color: brushColor, width: tool == .mosaic ? 0.07 : brushWidth)
                                    }
                                    currentStroke?.points.append(p)
                                }
                                .onEnded { _ in
                                    guard let s = currentStroke else { return }
                                    if tool == .doodle { doodles.append(s) } else { mosaics.append(s) }
                                    currentStroke = nil
                                    Haptics.selection()
                                })
                    }
                    if aiBusy {
                        VStack { ProgressView().tint(.white); Text("AI 修图中…").foregroundStyle(.white) }
                            .padding().glassCard()
                    }
                } else {
                    VStack(spacing: 14) {
                        Image(systemName: "photo.badge.plus").font(.system(size: 52)).foregroundStyle(.white)
                        Text("点左上角导入照片").foregroundStyle(.white)
                        Button("导入照片") { Haptics.tap(); showPicker = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func fittedRect(imageSize: CGSize, in size: CGSize) -> CGRect {
        let scale = min(size.width / imageSize.width, size.height / imageSize.height)
        let w = imageSize.width * scale, h = imageSize.height * scale
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }

    private func strokePath(strokes: [Stroke], rect: CGRect) -> some View {
        Canvas { ctx, _ in
            for s in strokes where s.points.count > 1 {
                var path = Path()
                path.move(to: CGPoint(x: rect.minX + s.points[0].x * rect.width, y: rect.minY + s.points[0].y * rect.height))
                for p in s.points.dropFirst() {
                    path.addLine(to: CGPoint(x: rect.minX + p.x * rect.width, y: rect.minY + p.y * rect.height))
                }
                ctx.stroke(path, with: .color(.white),
                           style: StrokeStyle(lineWidth: s.width * rect.width, lineCap: .round, lineJoin: .round))
            }
        }
    }

    private func strokeLayer(strokes: [Stroke], rect: CGRect) -> some View {
        Canvas { ctx, _ in
            for s in strokes where s.points.count > 1 {
                var path = Path()
                path.move(to: CGPoint(x: rect.minX + s.points[0].x * rect.width, y: rect.minY + s.points[0].y * rect.height))
                for p in s.points.dropFirst() {
                    path.addLine(to: CGPoint(x: rect.minX + p.x * rect.width, y: rect.minY + p.y * rect.height))
                }
                ctx.stroke(path, with: .color(s.color),
                           style: StrokeStyle(lineWidth: s.width * rect.width, lineCap: .round, lineJoin: .round))
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: 工具栏
    private var toolBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                ForEach(Tool.allCases, id: \.self) { t in
                    Button {
                        Haptics.selection(); tool = t
                        if t == .collage { showCollage = true }
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: t.icon).font(.system(size: 20))
                            Text(t.rawValue).font(.caption2)
                        }
                        .foregroundStyle(tool == t ? Color.accentColor : Color.primary)
                    }
                }
            }
            .padding(.horizontal).padding(.vertical, 8)
        }
    }

    @ViewBuilder private var panel: some View {
        switch tool {
        case .filter: filterPanel
        case .adjust: adjustPanel
        case .crop: cropPanel
        case .text: textPanel
        case .sticker: stickerPanel
        case .doodle, .mosaic: brushPanel
        case .collage:
            VStack(spacing: 10) {
                Text("选 2 到 4 张照片拼成一张").foregroundStyle(.secondary)
                Button("选照片拼图") { Haptics.tap(); showCollage = true }.buttonStyle(.borderedProminent)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        case .ai: aiPanel
        }
    }

    private var filterPanel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(Filters.all) { f in
                    Button {
                        Haptics.selection(); filterName = f.name; params = f.params
                    } label: {
                        VStack(spacing: 4) {
                            if let thumb = filterThumbs[f.name] {
                                Image(uiImage: thumb).resizable().scaledToFill()
                                    .frame(width: 62, height: 62).clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay(RoundedRectangle(cornerRadius: 10)
                                        .stroke(filterName == f.name ? Color.accentColor : .clear, lineWidth: 3))
                            } else {
                                RoundedRectangle(cornerRadius: 10).fill(.gray.opacity(0.3)).frame(width: 62, height: 62)
                            }
                            Text(f.name).font(.caption2).foregroundStyle(.primary)
                        }
                    }
                }
            }.padding()
        }
        .onAppear { makeThumbs() }
        .onChange(of: base) { _, _ in makeThumbs() }
    }

    private func makeThumbs() {
        guard let base else { return }
        let small = Filters.thumbnail(base)
        DispatchQueue.global(qos: .userInitiated).async {
            var dict: [String: UIImage] = [:]
            for f in Filters.all { dict[f.name] = Filters.render(small, f.params) }
            DispatchQueue.main.async { filterThumbs = dict }
        }
    }

    private var adjustPanel: some View {
        ScrollView {
            VStack(spacing: 6) {
                slider("亮度", $params.brightness, -0.5...0.5)
                slider("对比度", $params.contrast, 0.5...1.5)
                slider("饱和度", $params.saturation, 0...2)
                slider("曝光", $params.exposure, -1...1)
                slider("色温", $params.warmth, -1...1)
                slider("锐化", $params.sharpness, 0...1)
                slider("暗角", $params.vignette, 0...1)
                Button("重置调节") { Haptics.tap(); params = .identity; filterName = "原图" }
                    .font(.caption)
            }.padding(.horizontal)
        }
    }

    private func slider(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack {
            Text(name).font(.caption).frame(width: 44, alignment: .leading)
            Slider(value: value, in: range) { editing in if !editing { Haptics.selection() } }
        }
    }

    private var cropPanel: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                ForEach(Array([("原图", 0.0), ("1:1", 1.0), ("4:3", 4.0/3), ("3:4", 3.0/4), ("16:9", 16.0/9), ("9:16", 9.0/16)].enumerated()), id: \.offset) { _, pair in
                    let name = pair.0; let ratio = pair.1
                    Button(name) { Haptics.tap(); if ratio > 0 { crop(ratio: ratio) } }
                        .buttonStyle(.bordered)
                }
            }
            HStack(spacing: 16) {
                Button { rotate() } label: { Label("旋转", systemImage: "rotate.right") }
                Button { flip() } label: { Label("翻转", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right") }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var textPanel: some View {
        VStack(spacing: 12) {
            HStack {
                TextField("输入文字", text: $newText).textFieldStyle(.roundedBorder)
                ColorPicker("", selection: $textColor).labelsHidden()
                Button("添加") {
                    guard !newText.isEmpty else { return }
                    Haptics.tap()
                    overlays.append(OverlayItem(text: newText, isSticker: false, color: textColor))
                    newText = ""
                }.buttonStyle(.borderedProminent)
            }
            Text("文字可拖动，长按删除").font(.caption).foregroundStyle(.secondary)
        }.padding()
    }

    private var stickerPanel: some View {
        let emojis = ["😀","😂","🥰","😎","🤩","😭","🔥","❤️","✨","⭐","🌸","🍀","🎉","👍","💯","🌈","☀️","🌙","🐱","🐶","🍓","🧋","🎀","💖"]
        return ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 12) {
                ForEach(emojis, id: \.self) { e in
                    Button(e) {
                        Haptics.tap()
                        overlays.append(OverlayItem(text: e, isSticker: true, size: 56))
                    }.font(.system(size: 32))
                }
            }.padding()
        }
    }

    private var brushPanel: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                ForEach([Color.red, .orange, .yellow, .green, .blue, .purple, .white, .black], id: \.self) { c in
                    Circle().fill(c).frame(width: 30, height: 30)
                        .overlay(Circle().stroke(brushColor == c ? Color.accentColor : .gray.opacity(0.4), lineWidth: 3))
                        .onTapGesture { Haptics.selection(); brushColor = c }
                }
            }
            if tool == .doodle {
                HStack { Text("粗细").font(.caption); Slider(value: $brushWidth, in: 0.004...0.04) }
                    .padding(.horizontal)
            }
            HStack(spacing: 16) {
                Button("撤销一笔") {
                    Haptics.tap()
                    if tool == .doodle { _ = doodles.popLast() } else { _ = mosaics.popLast() }
                }
                Button("清空") {
                    Haptics.tap()
                    if tool == .doodle { doodles = [] } else { mosaics = [] }
                }
            }
            Text(tool == .doodle ? "在照片上涂画" : "在照片上涂抹要打马赛克的地方")
                .font(.caption).foregroundStyle(.secondary)
        }.padding(.top)
    }

    private var aiPanel: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                aiButton("AI消除", "wand.and.stars", "remove", "去掉画面里多余的人和杂物，保持背景自然")
                aiButton("去人物", "person.crop.circle.badge.minus", "remove", "去掉画面中的路人，只保留主体")
            }
            HStack(spacing: 12) {
                aiButton("换背景", "photo.on.rectangle", "background", "换成干净好看的背景，主体不变")
                aiButton("AI扩图", "arrow.up.left.and.arrow.down.right", "expand", "向四周扩展画面，补全场景")
            }
            if !AIClient.configured {
                Text("AI 后台还没配置，去「我的」填接口地址").font(.caption).foregroundStyle(.orange)
            }
        }.padding().frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func aiButton(_ name: String, _ icon: String, _ action: String, _ prompt: String) -> some View {
        Button {
            Haptics.medium(); runAI(action: action, prompt: prompt)
        } label: {
            Label(name, systemImage: icon).frame(maxWidth: .infinity).padding(.vertical, 10)
        }
        .buttonStyle(.borderedProminent)
        .disabled(base == nil || aiBusy)
    }

    // MARK: 动作
    private func setBase(_ img: UIImage, pushUndo: Bool = true) {
        if pushUndo, let base { undoStack.append(base) }
        base = img
        app.editorImage = img
    }
    private func undo() {
        guard let last = undoStack.popLast() else { return }
        Haptics.tap(); base = last; app.editorImage = last
    }
    private func load(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                await MainActor.run {
                    setBase(img, pushUndo: false)
                    overlays = []; doodles = []; mosaics = []; params = .identity; filterName = "原图"
                    Haptics.success()
                }
            }
        }
    }
    private func makeCollage(_ items: [PhotosPickerItem]) {
        guard items.count >= 2 else { return }
        Task {
            var imgs: [UIImage] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    imgs.append(img)
                }
            }
            guard imgs.count >= 2 else { return }
            let side: CGFloat = 900
            let cols = imgs.count == 2 ? 2 : 2
            let rows = (imgs.count + cols - 1) / cols
            let cell = CGSize(width: side / CGFloat(cols), height: side / CGFloat(rows))
            let out = UIGraphicsImageRenderer(size: CGSize(width: side, height: cell.height * CGFloat(rows))).image { _ in
                for (i, img) in imgs.enumerated() {
                    let r = CGRect(x: CGFloat(i % cols) * cell.width, y: CGFloat(i / cols) * cell.height,
                                   width: cell.width, height: cell.height)
                    let scale = max(cell.width / img.size.width, cell.height / img.size.height)
                    let w = img.size.width * scale, h = img.size.height * scale
                    img.draw(in: CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h))
                }
            }
            await MainActor.run { setBase(out); Haptics.success() }
        }
    }
    private func crop(ratio: Double) {
        guard let base else { return }
        let w = base.size.width, h = base.size.height
        var cw = w, ch = w / ratio
        if ch > h { ch = h; cw = h * ratio }
        let rect = CGRect(x: (w - cw) / 2, y: (h - ch) / 2, width: cw, height: ch)
        let out = UIGraphicsImageRenderer(size: rect.size).image { _ in
            base.draw(at: CGPoint(x: -rect.minX, y: -rect.minY))
        }
        setBase(out)
    }
    private func rotate() {
        guard let base else { return }
        Haptics.tap()
        let out = UIGraphicsImageRenderer(size: CGSize(width: base.size.height, height: base.size.width)).image { ctx in
            ctx.cgContext.translateBy(x: base.size.height, y: 0)
            ctx.cgContext.rotate(by: .pi / 2)
            base.draw(at: .zero)
        }
        setBase(out)
    }
    private func flip() {
        guard let base else { return }
        Haptics.tap()
        let out = UIGraphicsImageRenderer(size: base.size).image { ctx in
            ctx.cgContext.translateBy(x: base.size.width, y: 0)
            ctx.cgContext.scaleBy(x: -1, y: 1)
            base.draw(at: .zero)
        }
        setBase(out)
    }
    private func runAI(action: String, prompt: String) {
        guard let img = flattened() else { return }
        aiBusy = true
        Task {
            do {
                let r = try await AIClient.edit(image: img, action: action, prompt: prompt)
                await MainActor.run {
                    aiBusy = false
                    if let out = r.image {
                        setBase(out); overlays = []; doodles = []; mosaics = []; params = .identity
                        app.history.add(out)
                        Notify.send(title: "X-x AI 修图完成", body: r.message)
                        Haptics.success()
                    } else { message = r.message }
                }
            } catch {
                await MainActor.run { aiBusy = false; message = error.localizedDescription; Haptics.warning() }
            }
        }
    }
    private func flattened() -> UIImage? {
        guard let img = displayImage else { return nil }
        let size = img.size
        return UIGraphicsImageRenderer(size: size).image { ctx in
            img.draw(in: CGRect(origin: .zero, size: size))
            if !mosaics.isEmpty {
                let pix = Filters.pixelated(img)
                ctx.cgContext.saveGState()
                let path = CGMutablePath()
                for s in mosaics where s.points.count > 1 {
                    path.move(to: CGPoint(x: s.points[0].x * size.width, y: s.points[0].y * size.height))
                    for p in s.points.dropFirst() { path.addLine(to: CGPoint(x: p.x * size.width, y: p.y * size.height)) }
                }
                ctx.cgContext.addPath(path)
                ctx.cgContext.setLineWidth(0.07 * size.width)
                ctx.cgContext.setLineCap(.round); ctx.cgContext.setLineJoin(.round)
                ctx.cgContext.replacePathWithStrokedPath()
                ctx.cgContext.clip()
                pix.draw(in: CGRect(origin: .zero, size: size))
                ctx.cgContext.restoreGState()
            }
            for s in doodles where s.points.count > 1 {
                let path = UIBezierPath()
                path.move(to: CGPoint(x: s.points[0].x * size.width, y: s.points[0].y * size.height))
                for p in s.points.dropFirst() { path.addLine(to: CGPoint(x: p.x * size.width, y: p.y * size.height)) }
                UIColor(s.color).setStroke()
                path.lineWidth = s.width * size.width
                path.lineCapStyle = .round; path.lineJoinStyle = .round
                path.stroke()
            }
            for item in overlays {
                let font = UIFont.boldSystemFont(ofSize: item.size * size.width / 390)
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor(item.color)]
                let textSize = (item.text as NSString).size(withAttributes: attrs)
                (item.text as NSString).draw(
                    at: CGPoint(x: item.x * size.width - textSize.width / 2, y: item.y * size.height - textSize.height / 2),
                    withAttributes: attrs)
            }
        }
    }
    private func save() {
        guard let img = flattened() else { return }
        Haptics.medium()
        app.history.add(img)
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            if status == .authorized || status == .limited {
                PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.creationRequestForAsset(from: img)
                } completionHandler: { ok, _ in
                    DispatchQueue.main.async {
                        if ok { message = "已保存到相册和历史"; Haptics.success() }
                        else { shareImage = img }
                    }
                }
            } else {
                DispatchQueue.main.async { shareImage = img }
            }
        }
    }
}

struct ShareBox: Identifiable { var id = UUID(); var image: UIImage }
struct ShareSheet: UIViewControllerRepresentable {
    var image: UIImage
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [image], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
