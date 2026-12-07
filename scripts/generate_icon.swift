import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// ShotKit 占位图标：黑底 + 金色取景框四角 + 中心快门圆。
// 上架前可替换为正式设计，本脚本保证图标管线可用。
let size = 1024
let colorSpace = CGColorSpaceCreateDeviceRGB()
let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                        bytesPerRow: 0, space: colorSpace,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

// 黑底
context.setFillColor(CGColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 1))
context.fill(CGRect(x: 0, y: 0, width: size, height: size))

let gold = CGColor(red: 0.98, green: 0.78, blue: 0.36, alpha: 1)
context.setStrokeColor(gold)
context.setLineWidth(56)
context.setLineCap(.round)

// 四角取景框
let inset = 120
let length = 220
context.move(to: CGPoint(x: inset, y: inset + length))
context.addLine(to: CGPoint(x: inset, y: inset))
context.addLine(to: CGPoint(x: inset + length, y: inset))
context.move(to: CGPoint(x: size - inset - length, y: inset))
context.addLine(to: CGPoint(x: size - inset, y: inset))
context.addLine(to: CGPoint(x: size - inset, y: inset + length))
context.move(to: CGPoint(x: size - inset, y: size - inset - length))
context.addLine(to: CGPoint(x: size - inset, y: size - inset))
context.addLine(to: CGPoint(x: size - inset - length, y: size - inset))
context.move(to: CGPoint(x: inset + length, y: size - inset))
context.addLine(to: CGPoint(x: inset, y: size - inset))
context.addLine(to: CGPoint(x: inset, y: size - inset - length))
context.strokePath()

// 中心快门：外环 + 内圆
context.setLineWidth(40)
context.strokeEllipse(in: CGRect(x: size / 2 - 150, y: size / 2 - 150, width: 300, height: 300))
context.setFillColor(gold)
context.fillEllipse(in: CGRect(x: size / 2 - 55, y: size / 2 - 55, width: 110, height: 110))

let image = context.makeImage()!
let directory = URL(fileURLWithPath: "ShotKit/Assets.xcassets/AppIcon.appiconset")
try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
let url = directory.appendingPathComponent("icon1024.png")
let destination = CGImageDestinationCreateWithURL(url as CFURL,
                                                  UTType.png.identifier as CFString,
                                                  1, nil)!
CGImageDestinationAddImage(destination, image, nil)
CGImageDestinationFinalize(destination)
print("icon generated:", url.path)
