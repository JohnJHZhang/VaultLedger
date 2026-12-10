import AppKit
import Foundation

// 生成 DMG 安装盘背景图（蓝白科技风，与 App 视觉一致）
// 输出 @1x 与 @2x，Finder 通过 background.png / background@2x.png 自动适配

func render(width: CGFloat, height: CGFloat, scale: CGFloat) -> Data? {
    let pxW = Int(width * scale)
    let pxH = Int(height * scale)
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                     pixelsWide: pxW, pixelsHigh: pxH,
                                     bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    guard let ctx = NSGraphicsContext.current?.cgContext else { return nil }

    ctx.scaleBy(x: scale, y: scale)
    ctx.setAllowsAntialiasing(true)
    ctx.interpolationQuality = .high

    let W = width, H = height

    // 底色：淡蓝白
    let bgColors = [
        CGColor(srgbRed: 0xF7 / 255.0, green: 0xFA / 255.0, blue: 1.0, alpha: 1),
        CGColor(srgbRed: 0xEF / 255.0, green: 0xF5 / 255.0, blue: 0xFE / 255.0, alpha: 1)
    ]
    let bgGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                            colors: bgColors as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bgGrad,
                           start: CGPoint(x: 0, y: H),
                           end: CGPoint(x: 0, y: 0),
                           options: [])

    // 顶部光晕
    let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                          colors: [CGColor(srgbRed: 0x38 / 255.0, green: 0xBD / 255.0,
                                           blue: 0xF8 / 255.0, alpha: 0.18),
                                   CGColor(srgbRed: 0x38 / 255.0, green: 0xBD / 255.0,
                                           blue: 0xF8 / 255.0, alpha: 0.0)] as CFArray,
                          locations: [0, 1])!
    ctx.drawRadialGradient(glow,
                           startCenter: CGPoint(x: W * 0.5, y: H * 0.92), startRadius: 0,
                           endCenter: CGPoint(x: W * 0.5, y: H * 0.92), endRadius: W * 0.55,
                           options: [])

    // 底部蓝色装饰条
    let barRect = CGRect(x: 0, y: 0, width: W, height: 4)
    let barGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                             colors: [CGColor(srgbRed: 0x1D / 255.0, green: 0x4E / 255.0, blue: 0xD8 / 255.0, alpha: 1),
                                      CGColor(srgbRed: 0x25 / 255.0, green: 0x63 / 255.0, blue: 0xEB / 255.0, alpha: 1),
                                      CGColor(srgbRed: 0x38 / 255.0, green: 0xBD / 255.0, blue: 0xF8 / 255.0, alpha: 1)] as CFArray,
                             locations: [0, 0.55, 1])!
    ctx.saveGState()
    ctx.clip(to: barRect)
    ctx.drawLinearGradient(barGrad,
                           start: CGPoint(x: 0, y: 0),
                           end: CGPoint(x: W, y: 0),
                           options: [])
    ctx.restoreGState()

    // ── 标题区 ──
    func draw(_ text: String, font: NSFont, color: NSColor, centerX: CGFloat, top: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let str = NSAttributedString(string: text, attributes: attrs)
        let size = str.size()
        str.draw(at: NSPoint(x: centerX - size.width / 2, y: H - top - size.height))
    }

    let ink = NSColor(srgbRed: 0x0A / 255.0, green: 0x12 / 255.0, blue: 0x22 / 255.0, alpha: 1)
    let inkSoft = NSColor(srgbRed: 0x6B / 255.0, green: 0x7A / 255.0, blue: 0x90 / 255.0, alpha: 1)
    let blue = NSColor(srgbRed: 0x25 / 255.0, green: 0x63 / 255.0, blue: 0xEB / 255.0, alpha: 1)

    draw("VaultLedger", font: .systemFont(ofSize: 25, weight: .bold), color: ink, centerX: W / 2, top: 34)
    draw("加密个人记账 · 安装向导", font: .systemFont(ofSize: 12.5, weight: .medium),
         color: inkSoft, centerX: W / 2, top: 68)

    // ── 箭头（两个图标之间）──
    let arrowY = H - 212.0
    let arrowStart = W * 0.40
    let arrowEnd = W * 0.60
    ctx.saveGState()
    ctx.setStrokeColor(CGColor(srgbRed: 0x1D / 255.0, green: 0x4E / 255.0, blue: 0xD8 / 255.0, alpha: 0.55))
    ctx.setLineWidth(3.2)
    ctx.setLineCap(.round)
    ctx.move(to: CGPoint(x: arrowStart, y: arrowY))
    ctx.addLine(to: CGPoint(x: arrowEnd - 12, y: arrowY))
    ctx.strokePath()

    ctx.setFillColor(CGColor(srgbRed: 0x1D / 255.0, green: 0x4E / 255.0, blue: 0xD8 / 255.0, alpha: 0.55))
    ctx.move(to: CGPoint(x: arrowEnd, y: arrowY))
    ctx.addLine(to: CGPoint(x: arrowEnd - 15, y: arrowY + 8))
    ctx.addLine(to: CGPoint(x: arrowEnd - 15, y: arrowY - 8))
    ctx.closePath()
    ctx.fillPath()
    ctx.restoreGState()

    // ── 图标位提示文字（放在 Finder 文件名标签下方）──
    draw("拖入右侧文件夹即可完成安装", font: .systemFont(ofSize: 11.5, weight: .medium),
         color: inkSoft, centerX: W / 2, top: H * 0.775)

    // ── 底部安全说明 ──
    draw("AES-256-GCM 全字段加密  ·  数据仅存本机  ·  ©️JohnJHZhang",
         font: .systemFont(ofSize: 10.5, weight: .medium),
         color: NSColor(srgbRed: 0x9A / 255.0, green: 0xA8 / 255.0, blue: 0xBC / 255.0, alpha: 1),
         centerX: W / 2, top: H - 34)

    // 左下角版本
    let ver = NSAttributedString(string: "版本 1.0.0", attributes: [
        .font: NSFont.monospacedSystemFont(ofSize: 9.5, weight: .regular),
        .foregroundColor: NSColor(srgbRed: 0x9A / 255.0, green: 0xA8 / 255.0, blue: 0xBC / 255.0, alpha: 1)
    ])
    ver.draw(at: NSPoint(x: 16, y: 12))

    _ = blue
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let outDir = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let w: CGFloat = 640
let h: CGFloat = 420

if let d1 = render(width: w, height: h, scale: 1) {
    try d1.write(to: outDir.appendingPathComponent("background.png"))
    print("OK background.png")
}
if let d2 = render(width: w, height: h, scale: 2) {
    try d2.write(to: outDir.appendingPathComponent("background@2x.png"))
    print("OK background@2x.png")
}
