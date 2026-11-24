#!/usr/bin/env swift
// Generates GoTodo's app icon (all macOS sizes) into
// GoTodo/Assets.xcassets/AppIcon.appiconset.
//
// Usage (from the repo root): swift scripts/make-icon.swift
//
// Original artwork drawn with Core Graphics (SF Symbols may not be used in
// app icons). Follows the macOS icon grid: a 824pt rounded square centred on
// a 1024pt canvas, with a soft drop shadow in the margin.

import AppKit

let outputDir = URL(fileURLWithPath: "GoTodo/Assets.xcassets/AppIcon.appiconset", isDirectory: true)

// MARK: - Palette (matches Theme.addButtonColor)

let gradientTop = NSColor(srgbRed: 0.30, green: 0.78, blue: 0.43, alpha: 1)
let gradientBottom = NSColor(srgbRed: 0.08, green: 0.55, blue: 0.23, alpha: 1)

// MARK: - Drawing (1024×1024 master, y axis up)

func drawIcon(in ctx: CGContext) {
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // Drop shadow beneath the tile.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28,
                  color: NSColor.black.withAlphaComponent(0.30).cgColor)
    ctx.addPath(tilePath)
    ctx.setFillColor(gradientBottom.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Tile: vertical gradient, clipped to the rounded square.
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: [gradientTop.cgColor, gradientBottom.cgColor] as CFArray,
                              locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.minY), options: [])

    // Subtle top highlight for depth.
    let highlight = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                               colors: [NSColor.white.withAlphaComponent(0.18).cgColor,
                                        NSColor.white.withAlphaComponent(0).cgColor] as CFArray,
                               locations: [0, 1])!
    ctx.drawLinearGradient(highlight, start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.midY), options: [])
    ctx.restoreGState()

    // Glyph: three checklist rows. Top row ticked, others open.
    let white = NSColor.white.cgColor
    let rowYs: [CGFloat] = [664, 512, 360]     // top → bottom
    let bulletX: CGFloat = 338
    let bulletRadius: CGFloat = 50
    let lineStart: CGFloat = 448
    let lineEnd: CGFloat = 724
    let stroke: CGFloat = 46

    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setLineWidth(stroke)

    for (index, y) in rowYs.enumerated() {
        if index == 0 {
            // Tick in place of the bullet.
            ctx.setStrokeColor(white)
            ctx.move(to: CGPoint(x: bulletX - 52, y: y + 2))
            ctx.addLine(to: CGPoint(x: bulletX - 12, y: y - 38))
            ctx.addLine(to: CGPoint(x: bulletX + 58, y: y + 52))
            ctx.strokePath()
            // Completed line, slightly dimmed.
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.70).cgColor)
        } else {
            ctx.setStrokeColor(white)
            ctx.setLineWidth(stroke * 0.62)
            ctx.strokeEllipse(in: CGRect(x: bulletX - bulletRadius, y: y - bulletRadius,
                                         width: bulletRadius * 2, height: bulletRadius * 2))
            ctx.setLineWidth(stroke)
        }
        ctx.move(to: CGPoint(x: lineStart, y: y))
        ctx.addLine(to: CGPoint(x: lineEnd, y: y))
        ctx.strokePath()
    }
}

func renderPNG(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let gctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = gctx
    let ctx = gctx.cgContext
    ctx.interpolationQuality = .high
    let scale = CGFloat(pixels) / 1024
    ctx.scaleBy(x: scale, y: scale)
    drawIcon(in: ctx)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

// MARK: - Write the asset catalog

let entries: [(points: Int, scale: Int)] = [
    (16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2),
]

try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

var images: [[String: String]] = []
for entry in entries {
    let pixels = entry.points * entry.scale
    let name = "icon_\(entry.points)x\(entry.points)\(entry.scale == 2 ? "@2x" : "").png"
    try renderPNG(pixels: pixels).write(to: outputDir.appendingPathComponent(name))
    images.append([
        "filename": name, "idiom": "mac",
        "scale": "\(entry.scale)x", "size": "\(entry.points)x\(entry.points)",
    ])
}

let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try json.write(to: outputDir.appendingPathComponent("Contents.json"))

let catalogContents = outputDir.deletingLastPathComponent().appendingPathComponent("Contents.json")
if !FileManager.default.fileExists(atPath: catalogContents.path) {
    try Data(#"{ "info" : { "author" : "xcode", "version" : 1 } }"#.utf8).write(to: catalogContents)
}

print("Wrote \(entries.count) icon images to \(outputDir.path)")
