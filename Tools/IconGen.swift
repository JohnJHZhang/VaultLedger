import AppKit
import Foundation

// ─────────────────────────────────────────────────────────────
// VaultLedger 应用图标 v2
//
// 设计语言：财务 + IT
//   · 底色：信任蓝渐变（深海军蓝 → 科技蓝，光从右上打入）
//   · 主体：三根递增白色圆角柱 —— 财务增长 / 账目台阶
//   · 焦点：一条亮青折线，节点精确落在每根柱顶，
//           末端带数据节点与箭头向上突破 —— 趋势 + 数据链路
//   · 细节：极淡数据网格、柱底柔和投影、玻璃内描边
//
// 小尺寸（<128px）自动降级：去掉网格与高光细节，保证 16/32px 可辨识。
// ─────────────────────────────────────────────────────────────

enum Palette {
    static let deep   = CGColor(srgbRed: 0x05 / 255.0, green: 0x10 / 255.0, blue: 0x2A / 255.0, alpha: 1) // #05102A
    static let navy   = CGColor(srgbRed: 0x0C / 255.0, green: 0x25 / 255.0, blue: 0x5E / 255.0, alpha: 1) // #0C255E
    static let trust  = CGColor(srgbRed: 0x19 / 255.0, green: 0x45 / 255.0, blue: 0xC8 / 255.0, alpha: 1) // #1945C8
    static let tech   = CGColor(srgbRed: 0x2C / 255.0, green: 0x74 / 255.0, blue: 0xF2 / 255.0, alpha: 1) // #2C74F2
    static let accent = CGColor(srgbRed: 0x62 / 255.0, green: 0xE4 / 255.0, blue: 0xFF / 255.0, alpha: 1) // #62E4FF
    static let ice    = CGColor(srgbRed: 0xDD / 255.0, green: 0xEC / 255.0, blue: 0xFF / 255.0, alpha: 1) // #DDECFF

    static func white(_ a: CGFloat) -> CGColor { CGColor(gray: 1, alpha: a) }
}

func render(size: Int) -> Data? {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                     pixelsWide: size, pixelsHigh: size,
                                     bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    guard let ctx = NSGraphicsContext.current?.cgContext else { return nil }

    let s = CGFloat(size) / 1024.0
    ctx.scaleBy(x: s, y: s)
    ctx.setAllowsAntialiasing(true)
    ctx.interpolationQuality = .high
    ctx.setShouldAntialias(true)

    let detailed = size >= 128
    let compact = size <= 64      // 小尺寸：去掉细微装饰，强化对比与间距
    let tiny = size <= 16         // 极小尺寸：极限简化，只保形

    // ── 底板 squircle ──
    let inset: CGFloat = 58
    let rect = CGRect(x: inset, y: inset, width: 1024 - inset * 2, height: 1024 - inset * 2)
    let radius: CGFloat = 216
    let bg = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    ctx.saveGState()
    ctx.addPath(bg)
    ctx.clip()

    // 主渐变：左下深蓝 → 右上科技蓝
    let bgGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                            colors: [Palette.deep, Palette.navy, Palette.trust, Palette.tech] as CFArray,
                            locations: [0.0, 0.32, 0.66, 1.0])!
    ctx.drawLinearGradient(bgGrad,
                           start: CGPoint(x: rect.minX + 60, y: rect.minY + 60),
                           end: CGPoint(x: rect.maxX - 30, y: rect.maxY - 20),
                           options: [])

    // 右上科技光晕
    let halo = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                          colors: [CGColor(srgbRed: 0x86 / 255.0, green: 0xCC / 255.0, blue: 0xFF / 255.0,
                                           alpha: detailed ? 0.38 : 0.26),
                                   CGColor(srgbRed: 0x2C / 255.0, green: 0x74 / 255.0, blue: 0xF2 / 255.0,
                                           alpha: 0.0)] as CFArray,
                          locations: [0, 1])!
    ctx.drawRadialGradient(halo,
                           startCenter: CGPoint(x: rect.maxX - 130, y: rect.maxY - 100), startRadius: 0,
                           endCenter: CGPoint(x: rect.maxX - 130, y: rect.maxY - 100), endRadius: 600,
                           options: [])

    // 左下压暗，增强纵深
    let vignette = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [CGColor(srgbRed: 0x03 / 255.0, green: 0x09 / 255.0, blue: 0x1A / 255.0,
                                               alpha: 0.38),
                                       CGColor(gray: 0, alpha: 0.0)] as CFArray,
                              locations: [0, 1])!
    ctx.drawRadialGradient(vignette,
                           startCenter: CGPoint(x: rect.minX + 80, y: rect.minY + 60), startRadius: 0,
                           endCenter: CGPoint(x: rect.minX + 80, y: rect.minY + 60), endRadius: 560,
                           options: [])

    // IT 数据网格 + 交点微光
    if detailed {
        ctx.saveGState()
        ctx.setStrokeColor(Palette.white(0.05))
        ctx.setLineWidth(2)
        let step: CGFloat = 68
        var gx = rect.minX + step
        while gx < rect.maxX {
            ctx.move(to: CGPoint(x: gx, y: rect.minY))
            ctx.addLine(to: CGPoint(x: gx, y: rect.maxY))
            gx += step
        }
        var gy = rect.minY + step
        while gy < rect.maxY {
            ctx.move(to: CGPoint(x: rect.minX, y: gy))
            ctx.addLine(to: CGPoint(x: rect.maxX, y: gy))
            gy += step
        }
        ctx.strokePath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.setFillColor(Palette.white(0.09))
        for (gx, gy) in [(rect.minX + 204, rect.maxY - 204),
                         (rect.maxX - 204, rect.minY + 272),
                         (rect.minX + 272, rect.minY + 204)] {
            ctx.fillEllipse(in: CGRect(x: gx - 5, y: gy - 5, width: 10, height: 10))
        }
        ctx.restoreGState()
    }

    ctx.restoreGState()   // 结束 clip

    // ═══════════ 几何：递增柱 + 折线节点 ═══════════
    let barW: CGFloat = tiny ? 96 : (compact ? 72 : 78)
    let gap: CGFloat = tiny ? 88 : (compact ? 56 : 38)
    let heights: [CGFloat] = tiny ? [210, 380]
                              : (compact ? [176, 272, 366] : [152, 252, 356])
    let count = heights.count
    let groupW = CGFloat(count) * barW + CGFloat(count - 1) * gap
    let baseX = 512 - groupW / 2
    let baseline: CGFloat = 322

    // 每根柱的左边与中心 x
    let xs: [CGFloat] = (0..<count).map { baseX + CGFloat($0) * (barW + gap) }
    let cxs: [CGFloat] = xs.map { $0 + barW / 2 }
    // 每根柱顶的折线节点
    let nodes: [CGPoint] = (0..<count).map { CGPoint(x: cxs[$0], y: baseline + heights[$0]) }

    // ── 柱底柔和接地阴影 ──
    ctx.saveGState()
    let groundShadow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [CGColor(srgbRed: 0x02 / 255.0, green: 0x07 / 255.0, blue: 0x18 / 255.0,
                                                   alpha: 0.42),
                                           CGColor(gray: 0, alpha: 0.0)] as CFArray,
                                  locations: [0, 1])!
    ctx.saveGState()
    ctx.clip(to: CGRect(x: baseX - 70, y: baseline - 56, width: groupW + 140, height: 56))
    ctx.drawRadialGradient(groundShadow,
                           startCenter: CGPoint(x: 512, y: baseline), startRadius: 10,
                           endCenter: CGPoint(x: 512, y: baseline), endRadius: groupW * 0.78,
                           options: [])
    ctx.restoreGState()
    ctx.restoreGState()

    // ── 递增柱（白 → 冰蓝） ──

    if compact {
        // 小尺寸：纯白实心柱，最高辨识度
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        for (i, h) in heights.enumerated() {
            let barPath = CGPath(roundedRect: CGRect(x: xs[i], y: baseline, width: barW, height: h),
                                 cornerWidth: barW * 0.30, cornerHeight: barW * 0.30,
                                 transform: nil)
            ctx.addPath(barPath)
            ctx.fillPath()
        }
    } else {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 22,
                      color: CGColor(srgbRed: 0x02 / 255.0, green: 0x08 / 255.0, blue: 0x1E / 255.0, alpha: 0.38))

        let barGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [CGColor(gray: 1, alpha: 1), Palette.ice] as CFArray,
                                 locations: [0, 1])!

        for (i, h) in heights.enumerated() {
            let barPath = CGPath(roundedRect: CGRect(x: xs[i], y: baseline, width: barW, height: h),
                                 cornerWidth: barW * 0.32, cornerHeight: barW * 0.32,
                                 transform: nil)
            ctx.saveGState()
            ctx.addPath(barPath)
            ctx.clip()
            ctx.drawLinearGradient(barGrad,
                                   start: CGPoint(x: 0, y: baseline + h),
                                   end: CGPoint(x: 0, y: baseline),
                                   options: [])
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }

    // 柱体顶部高光
    if detailed {
        ctx.saveGState()
        for (i, h) in heights.enumerated() {
            let hl = CGRect(x: xs[i] + barW * 0.24, y: baseline + h - 15, width: barW * 0.30, height: 6)
            ctx.addPath(CGPath(roundedRect: hl, cornerWidth: 3, cornerHeight: 3, transform: nil))
            ctx.setFillColor(Palette.white(0.80))
            ctx.fillPath()
        }
        ctx.restoreGState()
    }

    // ── 会计基准线（两端渐隐）──
    if !compact {
    ctx.saveGState()
    let baseLine = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [Palette.white(0.0), Palette.white(0.26), Palette.white(0.0)] as CFArray,
                              locations: [0, 0.5, 1])!
    ctx.clip(to: CGRect(x: 168, y: baseline - 24, width: 688, height: 14))
    ctx.drawLinearGradient(baseLine,
                           start: CGPoint(x: 168, y: 0), end: CGPoint(x: 856, y: 0), options: [])
    ctx.restoreGState()
    }

    // ═══════════ 上升折线（节点落在柱顶） ═══════════
    // 冲出最后一根柱后的延伸段（收敛在安全区内）
    let dx: CGFloat = compact ? 92 : 104
    let dy: CGFloat = compact ? 84 : 96
    let tail = CGPoint(x: nodes[count - 1].x + dx, y: nodes[count - 1].y + dy)
    let angle = atan2(dy, dx)

    let lineWidth: CGFloat = tiny ? 46 : (compact ? 40 : (detailed ? 23 : 27))

    ctx.saveGState()
    if !compact {
        ctx.setShadow(offset: .zero, blur: 24,
                      color: CGColor(srgbRed: 0x62 / 255.0, green: 0xDC / 255.0, blue: 0xFF / 255.0, alpha: 0.55))
    }
    ctx.setStrokeColor(Palette.accent)
    ctx.setLineWidth(lineWidth)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.move(to: nodes[0])
    for p in nodes.dropFirst() { ctx.addLine(to: p) }
    ctx.addLine(to: tail)
    ctx.strokePath()
    ctx.restoreGState()

    // 数据节点（tiny 尺寸省略，避免像素粘连）
    for p in (tiny ? [] : nodes) {
        let r: CGFloat = compact ? 24 : 16
        ctx.setFillColor(Palette.accent)
        ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
        ctx.setFillColor(Palette.white(0.96))
        let ir: CGFloat = compact ? 10 : 6.6
        ctx.fillEllipse(in: CGRect(x: p.x - ir, y: p.y - ir, width: ir * 2, height: ir * 2))
    }

    // 末端箭头（沿折线方向；tiny 也省略，仅留上扬的粗线）
    if !tiny {
    ctx.saveGState()
    ctx.translateBy(x: tail.x, y: tail.y)
    ctx.rotate(by: angle - .pi / 2)
    let head: CGFloat = compact ? 62 : (detailed ? 48 : 54)
    let headPath = CGMutablePath()
    headPath.move(to: CGPoint(x: 0, y: head))
    headPath.addLine(to: CGPoint(x: -head * 0.58, y: -head * 0.06))
    headPath.addLine(to: CGPoint(x: 0, y: head * 0.26))
    headPath.addLine(to: CGPoint(x: head * 0.58, y: -head * 0.06))
    headPath.closeSubpath()
    ctx.addPath(headPath)
    ctx.setFillColor(Palette.accent)
    ctx.fillPath()
    ctx.restoreGState()
    }

    // ═══════════ 质感收尾 ═══════════
    ctx.saveGState()
    ctx.addPath(bg)
    ctx.clip()
    let gloss = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                           colors: [Palette.white(detailed ? 0.18 : (compact ? 0.0 : 0.12)), Palette.white(0.0)] as CFArray,
                           locations: [0, 1])!
    ctx.drawLinearGradient(gloss,
                           start: CGPoint(x: 0, y: rect.maxY),
                           end: CGPoint(x: 0, y: rect.midY + 110),
                           options: [])
    ctx.restoreGState()

    // 内描边（玻璃厚度）
    ctx.saveGState()
    ctx.addPath(bg)
    ctx.clip()
    ctx.addPath(bg)
    ctx.setStrokeColor(Palette.white(detailed ? 0.30 : 0.20))
    ctx.setLineWidth(7)
    ctx.strokePath()
    ctx.restoreGState()

    // 外描边
    ctx.addPath(bg)
    ctx.setStrokeColor(Palette.white(0.14))
    ctx.setLineWidth(2.5)
    ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

let variants: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024)
]
for (name, px) in variants {
    guard let data = render(size: px) else { print("fail \(name)"); continue }
    try data.write(to: dir.appendingPathComponent(name))
}
print("iconset ready")
