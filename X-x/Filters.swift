import UIKit
import CoreImage

struct AdjustParams: Equatable {
    var brightness: Double = 0      // -0.5...0.5
    var contrast: Double = 1        // 0.5...1.5
    var saturation: Double = 1      // 0...2
    var exposure: Double = 0        // -1...1
    var warmth: Double = 0          // -1...1
    var sharpness: Double = 0       // 0...1
    var vignette: Double = 0        // 0...1
    var sepia: Double = 0           // 0...1
    var fade: Double = 0            // 0...1 褪色
    static let identity = AdjustParams()
}

struct FilterPreset: Identifiable {
    let id = UUID()
    let name: String
    let params: AdjustParams
}

enum Filters {
    private static func p(_ b: Double = 0, _ c: Double = 1, _ s: Double = 1, _ e: Double = 0,
                          _ w: Double = 0, _ sh: Double = 0, _ v: Double = 0, _ se: Double = 0, _ f: Double = 0) -> AdjustParams {
        AdjustParams(brightness: b, contrast: c, saturation: s, exposure: e, warmth: w, sharpness: sh, vignette: v, sepia: se, fade: f)
    }
    static let all: [FilterPreset] = [
        .init(name: "原图", params: .identity),
        .init(name: "清新", params: p(0.05, 1.05, 1.15, 0.15, -0.1)),
        .init(name: "胶片", params: p(0.02, 1.1, 0.85, 0, 0.25, 0, 0.35, 0.15, 0.25)),
        .init(name: "暖阳", params: p(0.04, 1.05, 1.2, 0.1, 0.55)),
        .init(name: "黑白", params: p(0, 1.15, 0, 0, 0, 0.2, 0.2)),
        .init(name: "夜景", params: p(-0.03, 1.2, 1.1, -0.1, -0.2, 0.3, 0.4)),
        .init(name: "奶油", params: p(0.08, 0.92, 0.9, 0.12, 0.2, 0, 0, 0, 0.2)),
        .init(name: "复古", params: p(0, 1.08, 0.8, 0, 0.35, 0, 0.45, 0.35, 0.3)),
        .init(name: "冷调", params: p(0.02, 1.05, 0.95, 0, -0.55)),
        .init(name: "日系", params: p(0.1, 0.9, 0.85, 0.18, -0.05, 0, 0, 0, 0.15)),
        .init(name: "港风", params: p(-0.02, 1.18, 1.05, 0, 0.3, 0.15, 0.3, 0.1, 0.1)),
        .init(name: "森系", params: p(0.03, 1.02, 1.25, 0.05, -0.15, 0.1, 0.15)),
        .init(name: "海岛", params: p(0.05, 1.08, 1.4, 0.12, -0.1, 0.2)),
        .init(name: "晚霞", params: p(0.02, 1.1, 1.35, 0.05, 0.7, 0, 0.2)),
        .init(name: "雪景", params: p(0.08, 1.0, 0.8, 0.15, -0.35)),
        .init(name: "人像柔光", params: p(0.07, 0.95, 1.05, 0.1, 0.15, 0, 0.1, 0, 0.1)),
        .init(name: "美食", params: p(0.04, 1.1, 1.45, 0.08, 0.3, 0.25)),
        .init(name: "街拍", params: p(0, 1.22, 0.9, 0, -0.05, 0.35, 0.25)),
        .init(name: "电影感", params: p(-0.02, 1.15, 0.85, -0.05, -0.1, 0.1, 0.5, 0.05, 0.15)),
        .init(name: "青橙", params: p(0, 1.12, 1.15, 0, 0.15, 0.15, 0.2)),
        .init(name: "粉嫩", params: p(0.09, 0.93, 1.1, 0.12, 0.25, 0, 0, 0, 0.12)),
        .init(name: "雾感", params: p(0.06, 0.85, 0.75, 0.1, -0.1, 0, 0, 0, 0.35)),
        .init(name: "高对比", params: p(0, 1.35, 1.1, 0, 0, 0.3)),
        .init(name: "低饱和", params: p(0.03, 0.98, 0.55, 0.05, 0, 0, 0.1, 0, 0.1)),
        .init(name: "怀旧黄", params: p(0.02, 1.05, 0.9, 0, 0.5, 0, 0.3, 0.45, 0.2)),
        .init(name: "蓝调夜", params: p(-0.04, 1.15, 1.0, -0.08, -0.7, 0.2, 0.35)),
        .init(name: "春日", params: p(0.06, 1.0, 1.3, 0.12, 0.1)),
        .init(name: "秋日", params: p(0.02, 1.08, 1.25, 0.03, 0.45, 0.1, 0.2, 0.1)),
        .init(name: "冬日", params: p(0.05, 1.02, 0.85, 0.1, -0.3, 0.1, 0.15)),
        .init(name: "夏日", params: p(0.06, 1.06, 1.35, 0.15, 0.05, 0.15)),
        .init(name: "素颜", params: p(0.05, 0.97, 0.95, 0.08, 0.05, 0, 0, 0, 0.05)),
        .init(name: "质感灰", params: p(0, 1.1, 0.45, 0, -0.05, 0.25, 0.3)),
        .init(name: "暖灰", params: p(0.02, 1.05, 0.6, 0, 0.3, 0.1, 0.25, 0.1, 0.1)),
        .init(name: "清透蓝", params: p(0.06, 1.03, 1.1, 0.12, -0.4, 0.15)),
        .init(name: "蜜桃", params: p(0.07, 0.96, 1.2, 0.1, 0.4, 0, 0, 0, 0.08)),
        .init(name: "抹茶", params: p(0.04, 0.98, 1.05, 0.06, -0.2, 0, 0.1, 0, 0.12)),
        .init(name: "焦糖", params: p(0.01, 1.1, 1.1, 0, 0.55, 0.1, 0.25, 0.2, 0.1)),
        .init(name: "星空", params: p(-0.05, 1.25, 1.2, -0.12, -0.5, 0.4, 0.5)),
        .init(name: "晨光", params: p(0.08, 1.0, 1.15, 0.18, 0.35)),
        .init(name: "黄昏", params: p(0, 1.12, 1.3, -0.02, 0.65, 0.05, 0.35, 0.1)),
        .init(name: "老照片", params: p(0.03, 0.95, 0.7, 0.02, 0.4, 0, 0.55, 0.6, 0.35)),
        .init(name: "极简白", params: p(0.12, 0.9, 0.7, 0.2, -0.05, 0, 0, 0, 0.1)),
    ]

    private static let context = CIContext()

    static func render(_ image: UIImage, _ a: AdjustParams) -> UIImage {
        guard let ci = CIImage(image: image) else { return image }
        var out = ci
        if a.exposure != 0 {
            out = out.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: a.exposure * 1.5])
        }
        out = out.applyingFilter("CIColorControls", parameters: [
            kCIInputBrightnessKey: a.brightness,
            kCIInputContrastKey: a.contrast,
            kCIInputSaturationKey: a.saturation,
        ])
        if a.warmth != 0 {
            let neutral = CIVector(x: 6500 - a.warmth * 2500, y: 0)
            out = out.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": neutral,
                "inputTargetNeutral": CIVector(x: 6500, y: 0),
            ])
        }
        if a.sepia > 0 {
            out = out.applyingFilter("CISepiaTone", parameters: [kCIInputIntensityKey: a.sepia])
        }
        if a.fade > 0 {
            // 褪色：抬黑场
            out = out.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 1 - a.fade * 0.25, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 1 - a.fade * 0.25, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 1 - a.fade * 0.25, w: 0),
                "inputBiasVector": CIVector(x: a.fade * 0.18, y: a.fade * 0.18, z: a.fade * 0.18, w: 0),
            ])
        }
        if a.sharpness > 0 {
            out = out.applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: a.sharpness * 1.2])
        }
        if a.vignette > 0 {
            out = out.applyingFilter("CIVignette", parameters: [
                kCIInputIntensityKey: a.vignette * 1.6,
                kCIInputRadiusKey: max(ci.extent.width, ci.extent.height) * 0.75,
            ])
        }
        guard let cg = context.createCGImage(out, from: ci.extent) else { return image }
        return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
    }

    static func thumbnail(_ image: UIImage, maxSide: CGFloat = 160) -> UIImage {
        let s = min(maxSide / image.size.width, maxSide / image.size.height, 1)
        let size = CGSize(width: image.size.width * s, height: image.size.height * s)
        return UIGraphicsImageRenderer(size: size).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    static func pixelated(_ image: UIImage, block: CGFloat = 18) -> UIImage {
        guard let ci = CIImage(image: image) else { return image }
        let scale = max(block / max(image.size.width, image.size.height) * 40, 4)
        let out = ci.applyingFilter("CIPixellate", parameters: [
            kCIInputScaleKey: scale,
            kCIInputCenterKey: CIVector(x: ci.extent.midX, y: ci.extent.midY),
        ]).cropped(to: ci.extent)
        guard let cg = context.createCGImage(out, from: ci.extent) else { return image }
        return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
    }
}
