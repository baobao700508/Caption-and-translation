import AppKit
import SwiftUI

/// 与应用图标同源的小尺寸品牌标志：一个被斜线分成原文、译文两半的对话气泡。
/// 小尺寸下省略 A 与「文」字形，只保留气泡轮廓和两种语言的分区；矢量绘制，任意缩放都清晰。
enum BrandMark {
    /// 设计坐标与 Resources/LiveCaption.svg 中的气泡一致（整体平移 212,232）：本体 600×460，尾巴尖到 574。
    private static let designSize = CGSize(width: 600, height: 574)
    /// 分隔斜线：与应用图标同一条线，从右上到左下。
    private static let divider = (CGPoint(x: 557, y: -232), CGPoint(x: -13, y: 792))

    private static let bubble: CGPath = {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 120, y: 0))
        p.addArc(tangent1End: CGPoint(x: 600, y: 0), tangent2End: CGPoint(x: 600, y: 460), radius: 120)
        p.addArc(tangent1End: CGPoint(x: 600, y: 460), tangent2End: CGPoint(x: 0, y: 460), radius: 120)
        // 尾巴左缘沿分隔斜线延伸，整只尾巴属于译文半边
        p.addLine(to: CGPoint(x: 280, y: 460))
        p.addLine(to: CGPoint(x: 108.4, y: 574))
        p.addLine(to: CGPoint(x: 171.8, y: 460))
        p.addLine(to: CGPoint(x: 120, y: 460))
        p.addArc(tangent1End: CGPoint(x: 0, y: 460), tangent2End: CGPoint(x: 0, y: 0), radius: 120)
        p.addArc(tangent1End: CGPoint(x: 0, y: 0), tangent2End: CGPoint(x: 600, y: 0), radius: 120)
        p.closeSubpath()
        return p
    }()

    /// 斜线一侧的半平面，沿法线平移 offset（设计单位）以留出两半之间的缝。
    private static func halfPlane(left: Bool, offset: CGFloat) -> CGPath {
        let (a, b) = divider
        let length = hypot(b.x - a.x, b.y - a.y)
        // 指向左侧（原文一侧）的单位法线
        let normal = CGPoint(x: (b.y - a.y) / length * -1, y: (b.x - a.x) / length)
        let shift = left ? offset : -offset
        let p1 = CGPoint(x: a.x + normal.x * shift, y: a.y + normal.y * shift)
        let p2 = CGPoint(x: b.x + normal.x * shift, y: b.y + normal.y * shift)
        let far: CGFloat = 4000
        let side = left ? 1.0 : -1.0
        let path = CGMutablePath()
        path.addLines(between: [p1, p2,
                                CGPoint(x: p2.x + normal.x * far * side, y: p2.y + normal.y * far * side),
                                CGPoint(x: p1.x + normal.x * far * side, y: p1.y + normal.y * far * side)])
        path.closeSubpath()
        return path
    }

    /// 把设计坐标等比放进目标区域并居中，返回变换和每设计单位对应的点数。
    private static func fit(_ rect: CGRect) -> (CGAffineTransform, CGFloat) {
        let scale = min(rect.width / designSize.width, rect.height / designSize.height)
        let x = rect.midX - designSize.width * scale / 2
        let y = rect.midY - designSize.height * scale / 2
        return (CGAffineTransform(translationX: x, y: y).scaledBy(x: scale, y: scale), scale)
    }

    private static func halves(gap: CGFloat, scale: CGFloat) -> (source: CGPath, target: CGPath) {
        let offset = gap / 2 / scale
        return (bubble.intersection(halfPlane(left: true, offset: offset)),
                bubble.intersection(halfPlane(left: false, offset: offset)))
    }

    /// 菜单栏单色模板图标：空闲时左半实心、右半描边；采集中两半都实心。
    static func menuBarImage(running: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let (transform, scale) = fit(rect.insetBy(dx: 1, dy: 1.5))
            context.concatenate(transform)
            let (source, target) = halves(gap: 1.3, scale: scale)
            context.setFillColor(NSColor.black.cgColor)
            context.addPath(source); context.fillPath()
            if running {
                context.addPath(target); context.fillPath()
            } else {
                // 只保留路径内侧的一半描边，让轮廓不超出气泡外形
                context.saveGState()
                context.addPath(target); context.clip()
                context.setStrokeColor(NSColor.black.cgColor)
                context.setLineWidth(1.4 * 2 / scale)
                context.setLineJoin(.round)
                context.addPath(target); context.strokePath()
                context.restoreGState()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "LiveCaption"
        return image
    }

    /// 界面内使用的彩色标志：薄荷绿原文半边、深色译文半边，外圈薄荷绿描边。
    static func colorImage(size: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let (transform, scale) = fit(rect.insetBy(dx: size * 0.04, dy: size * 0.04))
            context.concatenate(transform)
            let mint = gradient("#B0FFE4", "#37CDBE")
            let glass = gradient("#315B66", "#173F4B")
            let start = CGPoint(x: 0, y: 0), end = CGPoint(x: designSize.width, y: designSize.height)
            let (source, _) = halves(gap: max(0.8, size * 0.05), scale: scale)
            context.saveGState()
            context.addPath(bubble); context.clip()
            context.drawLinearGradient(glass, start: start, end: end, options: [])
            context.addPath(source); context.clip()
            context.drawLinearGradient(mint, start: start, end: end, options: [])
            context.restoreGState()
            context.saveGState()
            context.addPath(bubble); context.clip()
            context.addPath(bubble)
            context.setLineWidth(max(1, size * 0.07) * 2 / scale)
            context.setLineJoin(.round)
            context.replacePathWithStrokedPath(); context.clip()
            context.drawLinearGradient(mint, start: start, end: end, options: [])
            context.restoreGState()
            return true
        }
    }

    private static func gradient(_ from: String, _ to: String) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                   colors: [color(from), color(to)] as CFArray, locations: [0, 1])!
    }

    private static func color(_ hex: String) -> CGColor {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        return CGColor(srgbRed: CGFloat(value >> 16 & 0xFF) / 255,
                       green: CGFloat(value >> 8 & 0xFF) / 255,
                       blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}

/// SwiftUI 中的品牌标志，用于控制面板、设置侧栏与迷你条。
struct BrandMarkView: View {
    var size: CGFloat = 16
    var body: some View {
        Image(nsImage: BrandMark.colorImage(size: size))
            .frame(width: size, height: size)
            .accessibilityLabel("LiveCaption")
    }
}
