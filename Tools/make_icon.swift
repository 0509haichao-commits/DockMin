import AppKit
import CoreGraphics
import Foundation

// 生成 DockMin 应用图标底图（1024x1024 PNG）
// 图形语义：窗口 + 向下箭头 + Dock 条 = 点 Dock 图标最小化窗口

let canvas: CGFloat = 1024
let boxOrigin: CGFloat = 100      // macOS 图标留白规范
let boxSide: CGFloat = 824
let corner: CGFloat = 185

guard let ctx = CGContext(
    data: nil,
    width: Int(canvas),
    height: Int(canvas),
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fatalError("无法创建绘图上下文")
}
ctx.setAllowsAntialiasing(true)
ctx.interpolationQuality = .high

// 转为左上原点坐标系，方便按设计稿坐标绘制
ctx.translateBy(x: 0, y: canvas)
ctx.scaleBy(x: 1, y: -1)

func roundedPath(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

let white = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
let box = CGRect(x: boxOrigin, y: boxOrigin, width: boxSide, height: boxSide)

// 背景：圆角方块 + 蓝紫渐变
ctx.saveGState()
ctx.addPath(roundedPath(box, corner))
ctx.clip()

let space = CGColorSpaceCreateDeviceRGB()
let bg = CGGradient(
    colorsSpace: space,
    colors: [
        CGColor(red: 0.44, green: 0.60, blue: 1.00, alpha: 1),
        CGColor(red: 0.28, green: 0.26, blue: 0.86, alpha: 1)
    ] as CFArray,
    locations: [0, 1]
)!
ctx.drawLinearGradient(
    bg,
    start: CGPoint(x: boxOrigin, y: boxOrigin),
    end: CGPoint(x: boxOrigin, y: box.minY + boxSide),
    options: []
)

// 顶部柔光高光
let glow = CGGradient(
    colorsSpace: space,
    colors: [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.28),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0)
    ] as CFArray,
    locations: [0, 1]
)!
ctx.drawLinearGradient(
    glow,
    start: CGPoint(x: 0, y: boxOrigin),
    end: CGPoint(x: 0, y: boxOrigin + boxSide * 0.55),
    options: []
)
ctx.restoreGState()

// 窗口：白色描边 + 半透明填充
let windowRect = CGRect(x: 200, y: 205, width: 624, height: 310)
ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.12))
ctx.addPath(roundedPath(windowRect, 46))
ctx.fillPath()

ctx.setStrokeColor(white)
ctx.setLineWidth(24)
ctx.addPath(roundedPath(windowRect.insetBy(dx: 12, dy: 12), 34))
ctx.strokePath()

// 窗口标题栏三个圆点
for (index, cx) in [264.0, 312.0, 360.0].enumerated() {
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: index == 0 ? 0.95 : 0.7))
    ctx.fillEllipse(in: CGRect(x: cx - 13, y: 258 - 13, width: 26, height: 26))
}

// 向下箭头（表示最小化）
ctx.setFillColor(white)
ctx.addPath(roundedPath(CGRect(x: 512 - 23, y: 552, width: 46, height: 118), 23))
ctx.fillPath()

let head = CGMutablePath()
head.move(to: CGPoint(x: 512 - 90, y: 640))
head.addLine(to: CGPoint(x: 512 + 90, y: 640))
head.addLine(to: CGPoint(x: 512, y: 762))
head.closeSubpath()
ctx.addPath(head)
ctx.fillPath()

// Dock 条
ctx.setFillColor(white)
ctx.addPath(roundedPath(CGRect(x: 302, y: 800, width: 420, height: 54), 27))
ctx.fillPath()

// Dock 条内的应用方块
let iconSide: CGFloat = 30
let iconGap: CGFloat = 12
let iconsWidth = iconSide * 4 + iconGap * 3
var iconX = 302 + (420 - iconsWidth) / 2
ctx.setFillColor(CGColor(red: 0.30, green: 0.28, blue: 0.84, alpha: 1))
for _ in 0..<4 {
    ctx.addPath(roundedPath(CGRect(x: iconX, y: 812, width: iconSide, height: iconSide), 9))
    ctx.fillPath()
    iconX += iconSide + iconGap
}

guard let image = ctx.makeImage() else { fatalError("渲染失败") }
let rep = NSBitmapImageRep(cgImage: image)
guard let data = rep.representation(using: .png, properties: [:]) else { fatalError("编码失败") }
try data.write(to: URL(fileURLWithPath: "/tmp/DockMin_1024.png"))
print("已生成 /tmp/DockMin_1024.png")
