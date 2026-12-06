import AppKit
import CoreGraphics
import Foundation
import SceneKit
import SwiftUI

struct CharacterColors: Equatable, Sendable {
    let skin: PixelColor
    let skinShade: PixelColor
    let hair: PixelColor
    let hairShade: PixelColor
    let top: PixelColor
    let topShade: PixelColor
    let sleeve: PixelColor
    let accent: PixelColor
    let bottom: PixelColor
    let bottomShade: PixelColor
    let shoe: PixelColor
    let accessory: PixelColor
    let accessoryShade: PixelColor
}

enum CharacterRenderer {
    static func colors(for appearance: CharacterAppearance) -> CharacterColors {
        let skin = skinColors(for: appearance.skin)
        let hair = hairColors(for: appearance.hairColor)
        let top = topColors(for: appearance.top)
        let bottom = bottomColors(for: appearance.bottom)
        let accessory = accessoryColors(for: appearance.accessory)

        return CharacterColors(
            skin: skin.light,
            skinShade: skin.shade,
            hair: hair.light,
            hairShade: hair.shade,
            top: top.light,
            topShade: top.shade,
            sleeve: top.sleeve,
            accent: top.accent,
            bottom: bottom.light,
            bottomShade: bottom.shade,
            shoe: PixelColor(hex: 0x4A3528),
            accessory: accessory.light,
            accessoryShade: accessory.shade
        )
    }

    static func skinColors(for tone: SkinTone) -> (light: PixelColor, shade: PixelColor) {
        switch tone {
        case .porcelain: (PixelColor(hex: 0xF4D6C2), PixelColor(hex: 0xD7AE97))
        case .peach: (PixelColor(hex: 0xE8B48F), PixelColor(hex: 0xC98F6C))
        case .honey: (PixelColor(hex: 0xD9A06C), PixelColor(hex: 0xB57C4D))
        case .amber: (PixelColor(hex: 0xC98A5C), PixelColor(hex: 0xA0683F))
        case .umber: (PixelColor(hex: 0xA66C48), PixelColor(hex: 0x7F4E33))
        case .cocoa: (PixelColor(hex: 0x7E4F35), PixelColor(hex: 0x5C3524))
        }
    }

    static func hairColors(for color: HairColor) -> (light: PixelColor, shade: PixelColor) {
        switch color {
        case .ink: (PixelColor(hex: 0x3B2B22), PixelColor(hex: 0x241811))
        case .chestnut: (PixelColor(hex: 0x7A4B2F), PixelColor(hex: 0x55321F))
        case .auburn: (PixelColor(hex: 0xA85A3C), PixelColor(hex: 0x7A3B26))
        case .honey: (PixelColor(hex: 0xD9A45B), PixelColor(hex: 0xA87635))
        case .silver: (PixelColor(hex: 0xC9C6C0), PixelColor(hex: 0x9A968F))
        case .rose: (PixelColor(hex: 0xC98A8A), PixelColor(hex: 0x9C6262))
        }
    }

    static func topColors(
        for style: TopStyle
    ) -> (light: PixelColor, shade: PixelColor, sleeve: PixelColor, accent: PixelColor) {
        switch style {
        case .sweater:
            (PixelColor(hex: 0xC96F5A), PixelColor(hex: 0xA35545), PixelColor(hex: 0xC96F5A), HomePalette.cream)
        case .shirt:
            (PixelColor(hex: 0xF0E3C7), PixelColor(hex: 0xD8C6A6), PixelColor(hex: 0xF0E3C7), PixelColor(hex: 0xC96F5A))
        case .hoodie:
            (PixelColor(hex: 0x8FA86A), PixelColor(hex: 0x5E7A46), PixelColor(hex: 0x8FA86A), PixelColor(hex: 0xDDE6C8))
        case .pinafore:
            (PixelColor(hex: 0x6F8554), PixelColor(hex: 0x4F633C), PixelColor(hex: 0xF0E3C7), HomePalette.cream)
        case .overalls:
            (PixelColor(hex: 0xF0E3C7), PixelColor(hex: 0xD8C6A6), PixelColor(hex: 0xF0E3C7), PixelColor(hex: 0x6F8554))
        case .cardigan:
            (PixelColor(hex: 0xD8B98A), PixelColor(hex: 0xB99868), PixelColor(hex: 0xD8B98A), HomePalette.cream)
        }
    }

    static func bottomColors(for style: BottomStyle) -> (light: PixelColor, shade: PixelColor) {
        switch style {
        case .trousers: (PixelColor(hex: 0x4B5D68), PixelColor(hex: 0x37464F))
        case .skirt: (PixelColor(hex: 0xC06A58), PixelColor(hex: 0x9C4F45))
        case .shorts: (PixelColor(hex: 0x748853), PixelColor(hex: 0x5E7A46))
        case .leggings: (PixelColor(hex: 0x6B5B4A), PixelColor(hex: 0x4F4235))
        }
    }

    static func accessoryColors(
        for style: AccessoryStyle
    ) -> (light: PixelColor, shade: PixelColor) {
        switch style {
        case .none: (PixelColor.clear, PixelColor.clear)
        case .beret: (PixelColor(hex: 0xD96F61), PixelColor(hex: 0xA94F46))
        case .glasses: (PixelColor(hex: 0x3A2B22), PixelColor(hex: 0xD9A441))
        case .scarf: (PixelColor(hex: 0x7E9A5E), PixelColor(hex: 0x5E7A46))
        case .headphones: (PixelColor(hex: 0x3A2B22), PixelColor(hex: 0xD9A441))
        case .bow: (PixelColor(hex: 0xE8A0A5), PixelColor(hex: 0xC06A72))
        }
    }
}

// MARK: - 3D Articulated Character Model

private extension PixelColor {
    var nsColor: NSColor {
        NSColor(
            srgbRed: CGFloat(red) / 255.0,
            green: CGFloat(green) / 255.0,
            blue: CGFloat(blue) / 255.0,
            alpha: CGFloat(alpha) / 255.0
        )
    }
}

// MARK: - Procedural Anime Geometry Utilities

enum AnimeGeo {
    /// 放样平滑肢体网格（如大腿、小腿、手臂、躯干）
    static func loftLimb(
        points: [(pos: SIMD3<Float>, rx: Float, rz: Float)],
        radialSegments: Int = 20
    ) -> SCNGeometry {
        guard points.count >= 2 else { return SCNGeometry() }
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []

        let nPoints = points.count
        for i in 0..<nPoints {
            let curr = points[i]
            let v = Float(i) / Float(nPoints - 1)

            let tangent: SIMD3<Float>
            if i == 0 {
                tangent = normalize(points[1].pos - curr.pos)
            } else if i == nPoints - 1 {
                tangent = normalize(curr.pos - points[i - 1].pos)
            } else {
                tangent = normalize(points[i + 1].pos - points[i - 1].pos)
            }

            var up = SIMD3<Float>(0, 0, 1)
            if abs(dot(tangent, up)) > 0.95 { up = SIMD3<Float>(1, 0, 0) }
            let right = normalize(cross(tangent, up))
            let normalVec = normalize(cross(right, tangent))

            for j in 0...radialSegments {
                let u = Float(j) / Float(radialSegments)
                let angle = u * 2.0 * Float.pi
                let cosA = cos(angle)
                let sinA = sin(angle)

                let localOffset = (right * cosA * curr.rx) + (normalVec * sinA * curr.rz)
                let p = curr.pos + localOffset
                let n = normalize((right * cosA / curr.rx) + (normalVec * sinA / curr.rz))

                vertices.append(SCNVector3(p.x, p.y, p.z))
                normals.append(SCNVector3(n.x, n.y, n.z))
                uvs.append(CGPoint(x: CGFloat(u), y: CGFloat(v)))
            }
        }

        var indices: [UInt32] = []
        let rowStride = UInt32(radialSegments + 1)
        for i in 0..<(nPoints - 1) {
            let rowA = UInt32(i) * rowStride
            let rowB = UInt32(i + 1) * rowStride
            for j in 0..<radialSegments {
                let a = rowA + UInt32(j)
                let b = rowB + UInt32(j)
                indices.append(contentsOf: [a, b, a + 1, a + 1, b, b + 1])
            }
        }

        let geoSource = SCNGeometrySource(vertices: vertices)
        let normSource = SCNGeometrySource(normals: normals)
        let uvSource = SCNGeometrySource(textureCoordinates: uvs)
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        return SCNGeometry(sources: [geoSource, normSource, uvSource], elements: [element])
    }

    /// 经典二次元柳叶型发束（中段饱满蓬松，发梢收束成极尖锐针尖）
    static func animeHairStrand(
        controlPoints: [SIMD3<Float>],
        maxWidth: Float,
        thickness: Float = 0.008,
        steps: Int = 16,
        isFlatFringe: Bool = false
    ) -> SCNGeometry {
        guard controlPoints.count >= 2 else { return SCNGeometry() }
        var sampled: [(pos: SIMD3<Float>, rx: Float, rz: Float)] = []

        for s in 0...steps {
            let t = Float(s) / Float(steps)

            let pos: SIMD3<Float>
            if controlPoints.count == 3 {
                let p01 = mix(controlPoints[0], controlPoints[1], t: t)
                let p12 = mix(controlPoints[1], controlPoints[2], t: t)
                pos = mix(p01, p12, t: t)
            } else if controlPoints.count == 4 {
                let p01 = mix(controlPoints[0], controlPoints[1], t: t)
                let p12 = mix(controlPoints[1], controlPoints[2], t: t)
                let p23 = mix(controlPoints[2], controlPoints[3], t: t)
                let p012 = mix(p01, p12, t: t)
                let p123 = mix(p12, p23, t: t)
                pos = mix(p012, p123, t: t)
            } else if controlPoints.count == 5 {
                let p01 = mix(controlPoints[0], controlPoints[1], t: t)
                let p12 = mix(controlPoints[1], controlPoints[2], t: t)
                let p23 = mix(controlPoints[2], controlPoints[3], t: t)
                let p34 = mix(controlPoints[3], controlPoints[4], t: t)
                let q0 = mix(p01, p12, t: t)
                let q1 = mix(p12, p23, t: t)
                let q2 = mix(p23, p34, t: t)
                let r0 = mix(q0, q1, t: t)
                let r1 = mix(q1, q2, t: t)
                pos = mix(r0, r1, t: t)
            } else {
                pos = mix(controlPoints[0], controlPoints[1], t: t)
            }

            let w: Float
            let th: Float
            if isFlatFringe {
                w = maxWidth * max(0.04, pow(1.0 - t, 0.65))
                th = thickness * max(0.12, pow(1.0 - t, 0.80))
            } else {
                w = maxWidth * (sin(t * Float.pi * 0.85) * 0.82 + pow(1.0 - t, 1.2) * 0.35)
                th = thickness * (sin(t * Float.pi) * 0.55 + pow(1.0 - t, 0.8) * 0.45)
            }
            sampled.append((pos, max(0.002, w), max(0.001, th)))
        }

        return loftLimb(points: sampled, radialSegments: 12)
    }

    /// 双面立体百褶裙（伞裙折痕棱线，向外自然飞扬）
    static func animePleatedSkirt(
        topY: Float,
        bottomY: Float,
        topRadius: Float,
        bottomRadius: Float,
        pleatCount: Int = 16,
        pleatDepth: Float = 0.014
    ) -> SCNGeometry {
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []
        var indices: [UInt32] = []

        let segments = pleatCount * 2
        for i in 0...segments {
            let u = Float(i) / Float(segments)
            let angle = u * 2.0 * Float.pi
            let cosA = cos(angle)
            let sinA = sin(angle)
            let isRidge = (i % 2 == 0)

            let rTop = topRadius + (isRidge ? pleatDepth * 0.35 : -pleatDepth * 0.15)
            let rBottom = bottomRadius + (isRidge ? pleatDepth : -pleatDepth * 0.35)

            let topPos = SIMD3<Float>(cosA * rTop, topY, sinA * rTop)
            let bottomPos = SIMD3<Float>(cosA * rBottom, bottomY, sinA * rBottom)

            let normVec = normalize(SIMD3<Float>(cosA, 0.35, sinA))
            vertices.append(SCNVector3(topPos.x, topPos.y, topPos.z))
            normals.append(SCNVector3(normVec.x, normVec.y, normVec.z))
            uvs.append(CGPoint(x: CGFloat(u), y: 0))

            vertices.append(SCNVector3(bottomPos.x, bottomPos.y, bottomPos.z))
            normals.append(SCNVector3(normVec.x, normVec.y, normVec.z))
            uvs.append(CGPoint(x: CGFloat(u), y: 1))
        }

        for i in 0..<segments {
            let idx = UInt32(i * 2)
            let a = idx
            let b = idx + 1
            let c = idx + 2
            let d = idx + 3
            indices.append(contentsOf: [a, c, b, c, d, b])
        }

        let geoSource = SCNGeometrySource(vertices: vertices)
        let normSource = SCNGeometrySource(normals: normals)
        let uvSource = SCNGeometrySource(textureCoordinates: uvs)
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        return SCNGeometry(sources: [geoSource, normSource, uvSource], elements: [element])
    }

    /// 丝带蝴蝶结模型（中心结 + 双环 + 飘带）
    static func animeBow(width: Float, height: Float, ribbonMat: SCNMaterial) -> SCNNode {
        let node = SCNNode()
        let knot = SCNSphere(radius: CGFloat(height * 0.22))
        knot.firstMaterial = ribbonMat
        let knotNode = SCNNode(geometry: knot)
        knotNode.scale = SCNVector3(1.1, 0.9, 0.8)
        node.addChildNode(knotNode)

        for side: Float in [-1, 1] {
            let loopGeom = loftLimb(points: [
                (SIMD3<Float>(0, 0, 0), height * 0.12, height * 0.06),
                (SIMD3<Float>(side * width * 0.32, height * 0.30, height * 0.08), height * 0.25, height * 0.09),
                (SIMD3<Float>(side * width * 0.48, 0, height * 0.06), height * 0.28, height * 0.08),
                (SIMD3<Float>(side * width * 0.30, -height * 0.22, 0), height * 0.20, height * 0.06),
                (SIMD3<Float>(0, 0, 0), height * 0.12, height * 0.06)
            ], radialSegments: 12)
            loopGeom.firstMaterial = ribbonMat
            node.addChildNode(SCNNode(geometry: loopGeom))

            let tailGeom = animeHairStrand(controlPoints: [
                SIMD3<Float>(side * width * 0.08, -height * 0.12, 0),
                SIMD3<Float>(side * width * 0.22, -height * 0.55, height * 0.04),
                SIMD3<Float>(side * width * 0.28, -height * 0.95, 0)
            ], maxWidth: width * 0.20, thickness: height * 0.04, steps: 10, isFlatFringe: true)
            tailGeom.firstMaterial = ribbonMat
            node.addChildNode(SCNNode(geometry: tailGeom))
        }
        return node
    }
}

// MARK: - Anime Face & Head Geometry

enum AnimeFace {
    static let half: CGFloat = 0.092
    static let centerY: CGFloat = 0.005

    /// 绘制纯正二次元美少女面部贴图
    static func texture(
        skin: NSColor,
        hair: NSColor,
        eyeStyle: EyeStyle,
        hairColor: HairColor
    ) -> NSImage {
        let size = 1024
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return NSImage(size: NSSize(width: 8, height: 8)) }

        ctx.translateBy(x: 0, y: CGFloat(size))
        ctx.scaleBy(x: 1, y: -1)

        let skinRGB = skin.usingColorSpace(.sRGB) ?? skin
        let hairRGB = hair.usingColorSpace(.sRGB) ?? hair
        func cg(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
            CGColor(colorSpace: cs, components: [r, g, b, a])!
        }

        // 底色
        ctx.setFillColor(skinRGB.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))

        let ppm = CGFloat(size) / (half * 2)
        func px(_ x: CGFloat) -> CGFloat { CGFloat(size) / 2 + x * ppm }
        func py(_ y: CGFloat) -> CGFloat { CGFloat(size) / 2 - (y - centerY) * ppm }

        // 软萌腮红 (晕染渐变 + 萌系高光条)
        for side: CGFloat in [-1, 1] {
            let cx = px(side * 0.044)
            let cy = py(-0.018)
            let grad = CGGradient(
                colorsSpace: cs,
                colors: [cg(1.0, 0.44, 0.58, 0.65), cg(1.0, 0.55, 0.65, 0.0)] as CFArray,
                locations: [0, 1]
            )!
            ctx.saveGState()
            ctx.translateBy(x: cx, y: cy)
            ctx.scaleBy(x: 1.5, y: 0.8)
            ctx.drawRadialGradient(grad, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 0.026 * ppm, options: [])
            ctx.restoreGState()

            ctx.setStrokeColor(cg(1.0, 0.96, 0.98, 0.85))
            ctx.setLineWidth(0.0016 * ppm)
            ctx.setLineCap(.round)
            for i in -1...1 {
                let lx = cx + CGFloat(i) * 0.0042 * ppm
                ctx.strokeLineSegments(between: [
                    CGPoint(x: lx - 0.0032 * ppm, y: cy + 0.0032 * ppm),
                    CGPoint(x: lx + 0.0032 * ppm, y: cy - 0.0032 * ppm)
                ])
            }
        }

        // 眼睛参数与样式（Q 版：大而低垂）
        var eyeW: CGFloat = 0.045 * ppm
        var eyeH: CGFloat = 0.058 * ppm
        var lidDrop: CGFloat = 0.0
        var flick: CGFloat = 0.009 * ppm

        switch eyeStyle {
        case .almond:
            eyeH *= 0.88
            flick *= 1.6
        case .sleepy:
            lidDrop = 0.28
            eyeH *= 0.94
        case .sparkle:
            eyeH *= 1.05
        case .round:
            break
        }

        let eyeY = py(-0.004)

        // 根据发色搭配灵动眼珠渐变
        let irisTopColor: CGColor
        let irisMidColor: CGColor
        let irisBottomColor: CGColor

        switch hairColor {
        case .rose:
            irisTopColor = cg(0.18, 0.08, 0.28)
            irisMidColor = cg(0.48, 0.22, 0.62)
            irisBottomColor = cg(0.98, 0.75, 0.90)
        case .ink:
            irisTopColor = cg(0.08, 0.08, 0.16)
            irisMidColor = cg(0.24, 0.22, 0.45)
            irisBottomColor = cg(0.68, 0.72, 0.95)
        case .chestnut:
            irisTopColor = cg(0.18, 0.10, 0.06)
            irisMidColor = cg(0.55, 0.32, 0.18)
            irisBottomColor = cg(0.95, 0.78, 0.52)
        case .auburn:
            irisTopColor = cg(0.08, 0.18, 0.12)
            irisMidColor = cg(0.18, 0.52, 0.35)
            irisBottomColor = cg(0.65, 0.95, 0.78)
        case .honey:
            irisTopColor = cg(0.10, 0.16, 0.28)
            irisMidColor = cg(0.25, 0.48, 0.82)
            irisBottomColor = cg(0.72, 0.88, 1.00)
        case .silver:
            irisTopColor = cg(0.16, 0.14, 0.24)
            irisMidColor = cg(0.45, 0.40, 0.68)
            irisBottomColor = cg(0.85, 0.82, 0.98)
        }

        for side: CGFloat in [-1, 1] {
            let cx = px(side * 0.034)
            let cy = eyeY
            let rect = CGRect(x: cx - eyeW / 2, y: cy - eyeH / 2, width: eyeW, height: eyeH)

            ctx.saveGState()
            ctx.addEllipse(in: rect)
            ctx.clip()

            let whiteGrad = CGGradient(
                colorsSpace: cs,
                colors: [cg(0.86, 0.83, 0.90), cg(0.99, 0.98, 1.0)] as CFArray,
                locations: [0, 0.45]
            )!
            ctx.drawLinearGradient(whiteGrad, start: CGPoint(x: cx, y: rect.minY), end: CGPoint(x: cx, y: rect.maxY), options: [])

            let irisRect = CGRect(x: cx - eyeW * 0.38, y: cy - eyeH * 0.48, width: eyeW * 0.76, height: eyeH * 1.0)
            ctx.saveGState()
            ctx.addEllipse(in: irisRect)
            ctx.clip()

            let irisGrad = CGGradient(
                colorsSpace: cs,
                colors: [irisTopColor, irisMidColor, irisBottomColor] as CFArray,
                locations: [0, 0.50, 1.0]
            )!
            ctx.drawLinearGradient(irisGrad, start: CGPoint(x: cx, y: irisRect.minY), end: CGPoint(x: cx, y: irisRect.maxY), options: [])

            ctx.setFillColor(cg(0.10, 0.04, 0.14))
            ctx.fillEllipse(in: CGRect(x: cx - eyeW * 0.15, y: cy - eyeH * 0.20, width: eyeW * 0.30, height: eyeH * 0.44))

            ctx.setFillColor(cg(1.0, 0.92, 0.98, 0.55))
            ctx.fillEllipse(in: CGRect(x: cx - eyeW * 0.25, y: cy + eyeH * 0.16, width: eyeW * 0.50, height: eyeH * 0.28))

            ctx.restoreGState()

            // 困困眼眼睑遮罩
            if lidDrop > 0 {
                ctx.saveGState()
                ctx.setFillColor(skinRGB.cgColor)
                ctx.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * lidDrop))
                ctx.restoreGState()
            }

            // 眼神高光
            ctx.setFillColor(cg(1.0, 1.0, 1.0, 0.98))
            ctx.fillEllipse(in: CGRect(x: cx - eyeW * 0.26, y: cy - eyeH * 0.28, width: eyeW * 0.26, height: eyeW * 0.26))
            ctx.fillEllipse(in: CGRect(x: cx + eyeW * 0.10, y: cy + eyeH * 0.10, width: eyeW * 0.13, height: eyeW * 0.13))
            ctx.fillEllipse(in: CGRect(x: cx - eyeW * 0.14, y: cy + eyeH * 0.26, width: eyeW * 0.08, height: eyeW * 0.08))

            if eyeStyle == .sparkle {
                ctx.fillEllipse(in: CGRect(x: cx + eyeW * 0.14, y: cy - eyeH * 0.16, width: eyeW * 0.08, height: eyeW * 0.08))
            }

            ctx.restoreGState()

            let outer = side
            let topY = rect.minY + (lidDrop > 0 ? rect.height * (lidDrop - 0.02) : 0.0015 * ppm)
            let innerPt = CGPoint(x: cx - outer * eyeW * 0.52, y: cy - eyeH * 0.02)
            let outerPt = CGPoint(x: cx + outer * eyeW * 0.58, y: cy - eyeH * 0.12)
            let wingPt = CGPoint(x: outerPt.x + outer * flick, y: outerPt.y - flick * 0.85)

            let lashPath = CGMutablePath()
            lashPath.move(to: innerPt)
            lashPath.addCurve(to: outerPt, control1: CGPoint(x: cx - outer * eyeW * 0.22, y: topY - 0.004 * ppm), control2: CGPoint(x: cx + outer * eyeW * 0.32, y: topY - 0.006 * ppm))
            lashPath.addLine(to: wingPt)

            ctx.setStrokeColor(cg(0.12, 0.06, 0.10))
            ctx.setLineWidth(0.0040 * ppm)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.addPath(lashPath)
            ctx.strokePath()

            let crease = CGMutablePath()
            crease.move(to: CGPoint(x: cx - outer * eyeW * 0.36, y: topY - 0.006 * ppm))
            crease.addQuadCurve(to: CGPoint(x: cx + outer * eyeW * 0.44, y: topY - 0.004 * ppm), control: CGPoint(x: cx, y: topY - 0.011 * ppm))
            ctx.setStrokeColor(cg(0.55, 0.32, 0.38, 0.65))
            ctx.setLineWidth(0.0015 * ppm)
            ctx.addPath(crease)
            ctx.strokePath()

            let lower = CGMutablePath()
            lower.move(to: CGPoint(x: cx - outer * eyeW * 0.25, y: rect.maxY - 0.001 * ppm))
            lower.addQuadCurve(to: CGPoint(x: cx + outer * eyeW * 0.42, y: rect.maxY - 0.007 * ppm), control: CGPoint(x: cx + outer * eyeW * 0.10, y: rect.maxY + 0.003 * ppm))
            ctx.setStrokeColor(cg(0.52, 0.35, 0.40, 0.60))
            ctx.setLineWidth(0.0015 * ppm)
            ctx.addPath(lower)
            ctx.strokePath()

            let browY = cy - eyeH * 0.85
            let brow = CGMutablePath()
            brow.move(to: CGPoint(x: cx - outer * eyeW * 0.46, y: browY + 0.003 * ppm))
            brow.addQuadCurve(to: CGPoint(x: cx + outer * eyeW * 0.50, y: browY - 0.001 * ppm), control: CGPoint(x: cx, y: browY - 0.006 * ppm))
            ctx.setStrokeColor(cg(hairRGB.redComponent * 0.8, hairRGB.greenComponent * 0.8, hairRGB.blueComponent * 0.8, 0.85))
            ctx.setLineWidth(0.0025 * ppm)
            ctx.addPath(brow)
            ctx.strokePath()
        }

        // 鼻
        ctx.setFillColor(cg(0.92, 0.58, 0.52, 0.65))
        ctx.fillEllipse(in: CGRect(x: px(0) - 0.0018 * ppm, y: py(-0.014) - 0.0014 * ppm, width: 0.0036 * ppm, height: 0.0028 * ppm))

        // 嘴
        let mouth = CGMutablePath()
        mouth.move(to: CGPoint(x: px(-0.008), y: py(-0.034)))
        mouth.addQuadCurve(to: CGPoint(x: px(0.008), y: py(-0.034)), control: CGPoint(x: px(0), y: py(-0.039)))
        ctx.setStrokeColor(cg(0.75, 0.30, 0.38))
        ctx.setLineWidth(0.0020 * ppm)
        ctx.setLineCap(.round)
        ctx.addPath(mouth)
        ctx.strokePath()

        ctx.setFillColor(cg(1.0, 0.65, 0.72, 0.75))
        ctx.fillEllipse(in: CGRect(x: px(0) - 0.0032 * ppm, y: py(-0.036) - 0.0011 * ppm, width: 0.0064 * ppm, height: 0.0022 * ppm))

        guard let img = ctx.makeImage() else { return NSImage(size: NSSize(width: 8, height: 8)) }
        return NSImage(cgImage: img, size: NSSize(width: size, height: size))
    }

    /// 动漫心形尖下巴头雕网格
    static func headGeometry() -> SCNGeometry {
        let rx: Double = 0.092
        let ry: Double = 0.092
        let rz: Double = 0.088
        let rings = 64
        let segs = 72

        func position(_ phi: Double, _ theta: Double) -> SIMD3<Double> {
            let yu = cos(phi)
            let rho = sin(phi)
            var taper = 1.0
            if yu < 0 {
                let t = pow(-yu, 1.3)
                taper = 1.0 - 0.32 * t
            }
            let x = rx * rho * sin(theta) * taper
            var z = rz * rho * cos(theta) * taper
            if yu < -0.2 && cos(theta) > 0 {
                z += 0.005 * pow(-yu - 0.2, 1.2)
            }
            let y = ry * yu * (yu < 0 ? 0.88 : 1.0)
            return SIMD3<Double>(x, y, z)
        }

        var verts: [SCNVector3] = []
        var norms: [SCNVector3] = []
        var uvs: [CGPoint] = []
        let eps = 0.0008

        for i in 0...rings {
            let phi = Double(i) / Double(rings) * Double.pi
            let phiC = min(max(phi, 0.002), Double.pi - 0.002)
            for j in 0...segs {
                let theta = Double(j) / Double(segs) * 2 * Double.pi
                let p = position(phiC, theta)
                let dphi = position(phiC + eps, theta) - position(phiC - eps, theta)
                let dth = position(phiC, theta + eps) - position(phiC, theta - eps)
                let nx = dphi.y * dth.z - dphi.z * dth.y
                let ny = dphi.z * dth.x - dphi.x * dth.z
                let nz = dphi.x * dth.y - dphi.y * dth.x
                let len = max((nx * nx + ny * ny + nz * nz).squareRoot(), 1e-9)
                var n = SIMD3<Double>(nx / len, ny / len, nz / len)
                let dot = n.x * p.x + n.y * p.y + n.z * p.z
                if dot < 0 { n = -n }

                verts.append(SCNVector3(CGFloat(p.x), CGFloat(p.y), CGFloat(p.z)))
                norms.append(SCNVector3(CGFloat(n.x), CGFloat(n.y), CGFloat(n.z)))

                let u = 0.5 + p.x / (Double(half) * 2.0)
                let v = 0.5 - (p.y - Double(centerY)) / (Double(half) * 2.0)
                uvs.append(CGPoint(x: CGFloat(u), y: CGFloat(v)))
            }
        }

        var indices: [UInt32] = []
        for i in 0..<rings {
            for j in 0..<segs {
                let a = UInt32(i * (segs + 1) + j)
                let b = UInt32((i + 1) * (segs + 1) + j)
                indices.append(contentsOf: [a, b, a + 1, a + 1, b, b + 1])
            }
        }

        return SCNGeometry(
            sources: [
                SCNGeometrySource(vertices: verts),
                SCNGeometrySource(normals: norms),
                SCNGeometrySource(textureCoordinates: uvs)
            ],
            elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
        )
    }
}

// MARK: - Chibi Rig Metrics

/// Q 版粘土人风骨架常数（总高约 1.26 m，约 2.9 头身）。
/// 头部（含发型）约占身高 40%；肩宽约 0.8 头宽；四肢为胶囊，
/// 手为手套状圆团；无可见颈部，头直接坐在躯干上。
/// 房间是真人尺寸家具：坐在 0.46 椅面上双脚悬空摆动，
/// 打字时身体前倾、双手扒在 0.86 桌沿 —— 小不点专注的神态。
enum CharacterRigMetrics {
    static let hipHeight: Float = 0.40
    static let thighLength: Float = 0.17
    static let shinLength: Float = 0.17
    static let ankleHeight: Float = 0.06
    static let shoulderHeight: Float = 0.20
    static let shoulderHalfWidth: Float = 0.150
    static let hipHalfWidth: Float = 0.068
    static let upperArmLength: Float = 0.15
    static let forearmLength: Float = 0.14
    static let handRadius: Float = 0.066
    static let torsoLength: Float = 0.26
    static let neckBaseHeight: Float = 0.30

    /// 头骨缩放：AnimeFace 网格基准半径 0.092 × 2.3 ≈ 0.21
    static let skullScale: Float = 2.3

    /// 落座时 HomeSceneKitView 把角色节点抬到椅面上方 0.08，
    /// 世界髋高 = 0.08 + 0.38 = 0.46 = 电竞椅座面。
    static let seatedHipHeight: Float = 0.38

    /// 步态幅度常数（Q 版 toddle：大步幅、高弹跳）
    static let walkHipSwing: CGFloat = 0.50
    static let walkArmSwing: CGFloat = 0.45
}

// MARK: - 3D Character Rig (Chibi Clay Figurine)

final class Character3DRig {
    let rootNode = SCNNode()

    /// 骨盆枢轴：躯干、头、手臂挂在它上面；行走时整体起伏。
    let bodyPivot = SCNNode()

    /// 颅底枢轴：点头绕颈根。
    let headPivot = SCNNode()

    /// 头骨节点：头部网格与全部发型/饰品挂点。
    let skullNode = SCNNode()

    // 肩关节与肘关节
    let leftArmPivot = SCNNode()
    let rightArmPivot = SCNNode()
    let leftElbowPivot = SCNNode()
    let rightElbowPivot = SCNNode()

    // 髋关节（挂在 rootNode 下，行走时不随骨盆起伏，避免脚穿地）
    let leftLegPivot = SCNNode()
    let rightLegPivot = SCNNode()
    let leftKneePivot = SCNNode()
    let rightKneePivot = SCNNode()
    let leftFootPivot = SCNNode()
    let rightFootPivot = SCNNode()

    let appearance: CharacterAppearance

    init(appearance: CharacterAppearance) {
        self.appearance = appearance
        buildGeometry()
    }

    /// 卡通渲染：MToon 双色阶（部位分档，VRoid 官方基准参数）+ rim 边缘光。
    /// PBR 物理光照会把 Q 版模型照成塑料玩具；toon 色阶才出动漫感。
    /// 脸部 _ShadeShift -0.9 近乎无影（VRoid 脸干净的秘密），衣物 -0.3 阴影偏蓝。
    ///
    /// **必须走 `.fragment`**：`.lightingModel` 修饰符在本机编译失败，
    /// 整个角色会被渲染成纯品红（详见 `MToonShading` 顶部注释）。
    private static func toonShader(for part: MToonPart) -> String {
        MToonShading.fragmentModifier(for: part)
    }

    private func clayMat(
        _ color: NSColor,
        roughness: CGFloat = 0.78,
        metalness: CGFloat = 0.0,
        isDoubleSided: Bool = false,
        part: MToonPart = .cloth
    ) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .lambert
        m.diffuse.contents = color
        m.roughness.contents = roughness
        m.metalness.contents = metalness
        m.isDoubleSided = isDoubleSided
        m.shaderModifiers = [SCNShaderModifierEntryPoint.fragment: Self.toonShader(for: part)]
        return m
    }

    private func buildGeometry() {
        let palette = CharacterRenderer.colors(for: appearance)
        let m = CharacterRigMetrics.self

        let skinColor = palette.skin.nsColor
        let hairColor = palette.hair.nsColor
        let hairShadeColor = palette.hairShade.nsColor

        // 粘土质感：高粗糙度、全漫反射；皮肤走 face 档（近乎无影）、头发 hair 档、衣物 cloth 档
        let pureSkinMat = clayMat(skinColor, roughness: 0.72, part: .face)
        let hairMat = clayMat(hairColor, roughness: 0.60, isDoubleSided: true, part: .hair)
        let hairShadeMat = clayMat(hairShadeColor, roughness: 0.64, isDoubleSided: true, part: .hair)

        // 双色马卡龙发色反衬
        let accentHairColor: NSColor
        switch appearance.hairColor {
        case .rose: accentHairColor = NSColor(srgbRed: 0.65, green: 0.88, blue: 0.98, alpha: 1.0)
        case .ink: accentHairColor = NSColor(srgbRed: 0.45, green: 0.45, blue: 0.70, alpha: 1.0)
        case .chestnut: accentHairColor = NSColor(srgbRed: 0.95, green: 0.80, blue: 0.65, alpha: 1.0)
        case .auburn: accentHairColor = NSColor(srgbRed: 1.00, green: 0.72, blue: 0.48, alpha: 1.0)
        case .honey: accentHairColor = NSColor(srgbRed: 1.00, green: 0.95, blue: 0.75, alpha: 1.0)
        case .silver: accentHairColor = NSColor(srgbRed: 0.85, green: 0.82, blue: 0.98, alpha: 1.0)
        }
        let hairAccentMat = clayMat(accentHairColor, roughness: 0.60, isDoubleSided: true)

        let topMat = clayMat(palette.top.nsColor, roughness: 0.82, isDoubleSided: true)
        let accentMat = clayMat(palette.accent.nsColor, roughness: 0.78, isDoubleSided: true)
        let sleeveMat = clayMat(palette.sleeve.nsColor, roughness: 0.82, isDoubleSided: true)
        let bottomMat = clayMat(palette.bottom.nsColor, roughness: 0.80, isDoubleSided: true)
        let whiteMat = clayMat(NSColor(srgbRed: 0.98, green: 0.98, blue: 0.99, alpha: 1.0), roughness: 0.80, isDoubleSided: true)
        let navyMat = clayMat(NSColor(srgbRed: 0.18, green: 0.18, blue: 0.30, alpha: 1.0), roughness: 0.78, isDoubleSided: true)
        let pinkRibbonMat = clayMat(NSColor(srgbRed: 0.98, green: 0.60, blue: 0.74, alpha: 1.0), roughness: 0.55, isDoubleSided: true)
        let goldMat = clayMat(NSColor(srgbRed: 0.96, green: 0.82, blue: 0.38, alpha: 1.0), roughness: 0.30, metalness: 0.70)
        let shoeMat = clayMat(palette.shoe.nsColor, roughness: 0.42)
        let soleMat = clayMat(NSColor(srgbRed: 0.93, green: 0.89, blue: 0.84, alpha: 1.0), roughness: 0.70)
        let stockingMat = clayMat(NSColor(srgbRed: 0.15, green: 0.15, blue: 0.24, alpha: 1.0), roughness: 0.75)
        let accMat = clayMat(palette.accessory.nsColor, roughness: 0.50, metalness: 0.10, isDoubleSided: true)
        let accShadeMat = clayMat(palette.accessoryShade.nsColor, roughness: 0.45, metalness: 0.25, isDoubleSided: true)

        // -------------------------------------------------------------------
        // 1. 骨盆与躯干（bodyPivot 原点 = 髋关节连线中点）
        // -------------------------------------------------------------------
        bodyPivot.position = SCNVector3(0, m.hipHeight, 0)
        rootNode.addChildNode(bodyPivot)

        // 圆滚滚骨盆球
        let pelvis = SCNSphere(radius: 0.118)
        pelvis.segmentCount = 32
        pelvis.firstMaterial = (appearance.bottom == .skirt || appearance.bottom == .shorts) ? navyMat : bottomMat
        let pelvisNode = SCNNode(geometry: pelvis)
        pelvisNode.position = SCNVector3(0, 0.01, 0)
        bodyPivot.addChildNode(pelvisNode)

        // 豆形躯干（上下同宽、颈根收口，Q 版无腰线）
        let torsoGeom = AnimeGeo.loftLimb(points: [
            (SIMD3<Float>(0, -0.02, 0.002), 0.114, 0.100),
            (SIMD3<Float>(0, 0.08, 0.004), 0.118, 0.104),
            (SIMD3<Float>(0, 0.17, 0.004), 0.114, 0.100),
            (SIMD3<Float>(0, 0.24, 0.000), 0.090, 0.078),
            (SIMD3<Float>(0, 0.28, 0.000), 0.050, 0.044)
        ], radialSegments: 24)
        torsoGeom.materials = [(appearance.top == .pinafore || appearance.top == .overalls) ? accentMat : topMat]
        bodyPivot.addChildNode(SCNNode(geometry: torsoGeom))

        // 短粗颈（被大头藏住）
        let neckGeom = AnimeGeo.loftLimb(points: [
            (SIMD3<Float>(0, 0.24, 0), 0.046, 0.046),
            (SIMD3<Float>(0, 0.33, 0.004), 0.048, 0.048)
        ], radialSegments: 12)
        neckGeom.materials = [pureSkinMat]
        bodyPivot.addChildNode(SCNNode(geometry: neckGeom))

        // 小翻领
        let collarNode = SCNNode()
        let backCollar = SCNBox(width: 0.14, height: 0.07, length: 0.008, chamferRadius: 0.003)
        backCollar.firstMaterial = (appearance.top == .sweater ? accentMat : navyMat)
        let bcNode = SCNNode(geometry: backCollar)
        bcNode.position = SCNVector3(0, 0.245, -0.088)
        bcNode.eulerAngles = SCNVector3(-0.15, 0, 0)
        collarNode.addChildNode(bcNode)

        for side: Float in [-1, 1] {
            let lapel = SCNBox(width: 0.040, height: 0.075, length: 0.008, chamferRadius: 0.003)
            lapel.firstMaterial = (appearance.top == .sweater ? accentMat : navyMat)
            let lpNode = SCNNode(geometry: lapel)
            lpNode.position = SCNVector3(side * 0.036, 0.235, 0.092)
            lpNode.eulerAngles = SCNVector3(0.18, side * 0.35, -side * 0.25)
            collarNode.addChildNode(lpNode)
        }
        bodyPivot.addChildNode(collarNode)

        // 胸前小蝴蝶结
        let chestBow = AnimeGeo.animeBow(width: 0.085, height: 0.052, ribbonMat: pinkRibbonMat)
        chestBow.position = SCNVector3(0, 0.205, 0.105)
        bodyPivot.addChildNode(chestBow)

        // -------------------------------------------------------------------
        // 2. 手臂（肩关节 → 肘关节 → 手套式圆手）
        // -------------------------------------------------------------------
        leftArmPivot.position = SCNVector3(-m.shoulderHalfWidth, m.shoulderHeight, 0.004)
        rightArmPivot.position = SCNVector3(m.shoulderHalfWidth, m.shoulderHeight, 0.004)
        bodyPivot.addChildNode(leftArmPivot)
        bodyPivot.addChildNode(rightArmPivot)

        for (idx, armPivot) in [leftArmPivot, rightArmPivot].enumerated() {
            let side: Float = idx == 0 ? -1 : 1

            // 肩头封口球（袖子一部分，圆润融入躯干）
            let shoulderCap = SCNSphere(radius: 0.060)
            shoulderCap.segmentCount = 24
            shoulderCap.firstMaterial = sleeveMat
            let capNode = SCNNode(geometry: shoulderCap)
            capNode.position = SCNVector3(0, 0.005, 0)
            armPivot.addChildNode(capNode)

            // 泡泡短袖
            let sleeve = AnimeGeo.loftLimb(points: [
                (SIMD3<Float>(0, 0.01, 0), 0.054, 0.054),
                (SIMD3<Float>(side * 0.006, -0.055, 0.000), 0.060, 0.060),
                (SIMD3<Float>(side * 0.010, -0.115, 0.002), 0.046, 0.046)
            ], radialSegments: 16)
            sleeve.materials = [sleeveMat]
            armPivot.addChildNode(SCNNode(geometry: sleeve))

            // 袖口饰圈（奶油色，贴袖口不突兀）
            let cuff = SCNTorus(ringRadius: 0.046, pipeRadius: 0.0045)
            cuff.firstMaterial = accentMat
            let cuffNode = SCNNode(geometry: cuff)
            cuffNode.position = SCNVector3(side * 0.010, -0.118, 0.002)
            cuffNode.eulerAngles = SCNVector3(Float.pi / 2, 0, side * 0.10)
            armPivot.addChildNode(cuffNode)

            // 上臂胶囊（皮肤）
            let upperArm = AnimeGeo.loftLimb(points: [
                (SIMD3<Float>(0, -0.01, 0), 0.040, 0.040),
                (SIMD3<Float>(side * 0.008, -0.075, 0.004), 0.038, 0.038),
                (SIMD3<Float>(side * 0.012, -m.upperArmLength, 0.006), 0.036, 0.036)
            ], radialSegments: 16)
            upperArm.materials = [pureSkinMat]
            armPivot.addChildNode(SCNNode(geometry: upperArm))

            // 肘关节 + 封口球
            let elbowPivot = idx == 0 ? leftElbowPivot : rightElbowPivot
            elbowPivot.position = SCNVector3(side * 0.012, -m.upperArmLength, 0.006)
            armPivot.addChildNode(elbowPivot)

            let elbowCap = SCNSphere(radius: 0.037)
            elbowCap.firstMaterial = pureSkinMat
            elbowPivot.addChildNode(SCNNode(geometry: elbowCap))

            // 前臂胶囊
            let forearm = AnimeGeo.loftLimb(points: [
                (SIMD3<Float>(0, -0.01, 0), 0.036, 0.036),
                (SIMD3<Float>(side * 0.004, -0.07, 0.008), 0.032, 0.032),
                (SIMD3<Float>(side * 0.006, -m.forearmLength, 0.010), 0.030, 0.030)
            ], radialSegments: 16)
            forearm.materials = [pureSkinMat]
            elbowPivot.addChildNode(SCNNode(geometry: forearm))

            // 手套式圆手（球 + 拇指小胶囊）
            let hand = SCNSphere(radius: CGFloat(m.handRadius))
            hand.segmentCount = 24
            hand.firstMaterial = pureSkinMat
            let handNode = SCNNode(geometry: hand)
            handNode.position = SCNVector3(side * 0.008, -m.forearmLength - 0.025, 0.016)
            handNode.scale = SCNVector3(0.9, 1.05, 1.0)
            elbowPivot.addChildNode(handNode)

            let thumb = AnimeGeo.loftLimb(points: [
                (SIMD3<Float>(-side * 0.010, -m.forearmLength - 0.010, 0.022), 0.012, 0.012),
                (SIMD3<Float>(-side * 0.020, -m.forearmLength - 0.030, 0.032), 0.009, 0.009)
            ], radialSegments: 8)
            thumb.materials = [pureSkinMat]
            elbowPivot.addChildNode(SCNNode(geometry: thumb))
        }

        // -------------------------------------------------------------------
        // 3. 腰封与裙装
        // -------------------------------------------------------------------
        let waistBand = SCNCylinder(radius: 0.118, height: 0.045)
        waistBand.radialSegmentCount = 32
        waistBand.firstMaterial = (appearance.bottom == .skirt ? navyMat : bottomMat)
        let wbNode = SCNNode(geometry: waistBand)
        wbNode.position = SCNVector3(0, 0.020, 0)
        bodyPivot.addChildNode(wbNode)

        for side: Float in [-1, 1] {
            let btn = SCNSphere(radius: 0.008)
            btn.firstMaterial = goldMat
            let btnNode = SCNNode(geometry: btn)
            btnNode.position = SCNVector3(side * 0.040, 0.030, 0.108)
            bodyPivot.addChildNode(btnNode)
        }

        switch appearance.bottom {
        case .skirt:
            // 伞状A字百褶裙
            let skirtGeom = AnimeGeo.animePleatedSkirt(
                topY: 0.03,
                bottomY: -0.17,
                topRadius: 0.118,
                bottomRadius: 0.27,
                pleatCount: 18,
                pleatDepth: 0.022
            )
            skirtGeom.materials = [navyMat]
            bodyPivot.addChildNode(SCNNode(geometry: skirtGeom))

            let skirtHemStripe = SCNTorus(ringRadius: 0.263, pipeRadius: 0.006)
            skirtHemStripe.firstMaterial = pinkRibbonMat
            let shNode = SCNNode(geometry: skirtHemStripe)
            shNode.position = SCNVector3(0, -0.16, 0)
            shNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            bodyPivot.addChildNode(shNode)

            // 蕾丝衬裙
            let petticoatGeom = AnimeGeo.animePleatedSkirt(
                topY: -0.08,
                bottomY: -0.20,
                topRadius: 0.17,
                bottomRadius: 0.285,
                pleatCount: 26,
                pleatDepth: 0.012
            )
            petticoatGeom.materials = [whiteMat]
            bodyPivot.addChildNode(SCNNode(geometry: petticoatGeom))

            // 背后蝴蝶结
            let backBigBow = AnimeGeo.animeBow(width: 0.20, height: 0.115, ribbonMat: pinkRibbonMat)
            backBigBow.position = SCNVector3(0, 0.030, -0.105)
            backBigBow.eulerAngles = SCNVector3(0, Float.pi, 0)
            bodyPivot.addChildNode(backBigBow)

        case .shorts:
            let shortGeom = AnimeGeo.animePleatedSkirt(
                topY: 0.03,
                bottomY: -0.11,
                topRadius: 0.118,
                bottomRadius: 0.155,
                pleatCount: 16,
                pleatDepth: 0.010
            )
            shortGeom.materials = [bottomMat]
            bodyPivot.addChildNode(SCNNode(geometry: shortGeom))

        case .trousers, .leggings:
            break
        }

        // -------------------------------------------------------------------
        // 4. 腿（髋 → 膝 → 踝）：粗胶囊 + 圆头大鞋
        // -------------------------------------------------------------------
        leftLegPivot.position = SCNVector3(-m.hipHalfWidth, m.hipHeight, 0)
        rightLegPivot.position = SCNVector3(m.hipHalfWidth, m.hipHeight, 0)
        rootNode.addChildNode(leftLegPivot)
        rootNode.addChildNode(rightLegPivot)

        for (idx, legPivot) in [leftLegPivot, rightLegPivot].enumerated() {
            let side: Float = idx == 0 ? -1 : 1
            let inward: Float = -side

            // 大腿胶囊（粗短，裤装为裤管，裙/短裤为皮肤）
            let thigh: SCNGeometry
            if appearance.bottom == .trousers || appearance.bottom == .leggings {
                thigh = AnimeGeo.loftLimb(points: [
                    (SIMD3<Float>(0, 0.02, 0.000), 0.076, 0.076),
                    (SIMD3<Float>(inward * 0.004, -0.07, 0.002), 0.070, 0.070),
                    (SIMD3<Float>(inward * 0.006, -0.14, 0.004), 0.064, 0.064),
                    (SIMD3<Float>(inward * 0.007, -0.185, 0.006), 0.060, 0.060)
                ], radialSegments: 18)
                thigh.materials = [bottomMat]
            } else {
                thigh = AnimeGeo.loftLimb(points: [
                    (SIMD3<Float>(0, 0.02, 0.000), 0.072, 0.072),
                    (SIMD3<Float>(inward * 0.004, -0.07, 0.002), 0.066, 0.066),
                    (SIMD3<Float>(inward * 0.006, -0.14, 0.004), 0.061, 0.061),
                    (SIMD3<Float>(inward * 0.007, -0.185, 0.006), 0.057, 0.057)
                ], radialSegments: 18)
                thigh.materials = [pureSkinMat]
            }
            legPivot.addChildNode(SCNNode(geometry: thigh))

            // 膝关节 + 圆膝盖
            let kneePivot = idx == 0 ? leftKneePivot : rightKneePivot
            kneePivot.position = SCNVector3(inward * 0.007, -m.thighLength, 0.006)
            legPivot.addChildNode(kneePivot)

            let kneeCap = SCNSphere(radius: 0.058)
            kneeCap.firstMaterial = (appearance.bottom == .trousers || appearance.bottom == .leggings) ? bottomMat : pureSkinMat
            kneePivot.addChildNode(SCNNode(geometry: kneeCap))

            if appearance.bottom == .skirt || appearance.bottom == .shorts {
                // 过膝袜口蕾丝 + 小蝴蝶结
                let sockTopCuff = SCNTorus(ringRadius: 0.056, pipeRadius: 0.007)
                sockTopCuff.firstMaterial = whiteMat
                let cuffNode = SCNNode(geometry: sockTopCuff)
                cuffNode.position = SCNVector3(0, -0.005, 0)
                cuffNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                kneePivot.addChildNode(cuffNode)

                let sockRibbon = AnimeGeo.animeBow(width: 0.042, height: 0.028, ribbonMat: pinkRibbonMat)
                sockRibbon.position = SCNVector3(side * 0.058, -0.005, 0)
                sockRibbon.eulerAngles = SCNVector3(0, side * Float.pi / 2, 0)
                kneePivot.addChildNode(sockRibbon)
            }

            // 小腿胶囊（粗短，裤装为裤管；袜/打底为深色）
            let shinStart: Float = (appearance.bottom == .skirt || appearance.bottom == .shorts) ? -0.005 : -0.015
            let shin: SCNGeometry
            if appearance.bottom == .trousers {
                shin = AnimeGeo.loftLimb(points: [
                    (SIMD3<Float>(0, shinStart, 0), 0.060, 0.060),
                    (SIMD3<Float>(0, -0.07, 0.002), 0.056, 0.056),
                    (SIMD3<Float>(0, -0.14, -0.002), 0.050, 0.050),
                    (SIMD3<Float>(0, -m.shinLength, 0), 0.046, 0.046)
                ], radialSegments: 18)
                shin.materials = [bottomMat]
            } else {
                shin = AnimeGeo.loftLimb(points: [
                    (SIMD3<Float>(0, shinStart, 0), 0.057, 0.057),
                    (SIMD3<Float>(0, -0.07, -0.004), 0.054, 0.054),
                    (SIMD3<Float>(0, -0.14, -0.002), 0.048, 0.048),
                    (SIMD3<Float>(0, -m.shinLength, 0), 0.044, 0.044)
                ], radialSegments: 20)
                shin.materials = [appearance.bottom == .leggings ? bottomMat : stockingMat]
            }
            kneePivot.addChildNode(SCNNode(geometry: shin))

            // 踝与圆头大鞋（鞋底平、鞋头圆钝）
            let footPivot = idx == 0 ? leftFootPivot : rightFootPivot
            footPivot.position = SCNVector3(0, -m.shinLength, 0)
            kneePivot.addChildNode(footPivot)

            let shoeBody = AnimeGeo.loftLimb(points: [
                (SIMD3<Float>(0, -0.008, 0.010), 0.055, 0.055),
                (SIMD3<Float>(0, -0.052, 0.036), 0.062, 0.080),
                (SIMD3<Float>(0, -0.066, 0.100), 0.058, 0.076),
                (SIMD3<Float>(0, -0.068, 0.135), 0.034, 0.048)
            ], radialSegments: 16)
            shoeBody.materials = [shoeMat]
            footPivot.addChildNode(SCNNode(geometry: shoeBody))

            let strap = SCNCylinder(radius: 0.062, height: 0.012)
            strap.radialSegmentCount = 18
            strap.firstMaterial = pinkRibbonMat
            let strapNode = SCNNode(geometry: strap)
            strapNode.position = SCNVector3(0, -0.034, 0.022)
            strapNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            strapNode.scale = SCNVector3(1.0, 1.0, 0.85)
            footPivot.addChildNode(strapNode)

            let shoeSole = SCNBox(width: 0.115, height: 0.024, length: 0.21, chamferRadius: 0.012)
            shoeSole.firstMaterial = soleMat
            let soleNode = SCNNode(geometry: shoeSole)
            soleNode.position = SCNVector3(0, -0.068, 0.066)
            footPivot.addChildNode(soleNode)
        }

        // -------------------------------------------------------------------
        // 5. 大头与发型（头骨整体放大 2.3 倍，发型随 skullNode 等比）
        // -------------------------------------------------------------------
        headPivot.position = SCNVector3(0, m.neckBaseHeight, 0.008)
        bodyPivot.addChildNode(headPivot)

        skullNode.position = SCNVector3(0, 0.135, 0)
        skullNode.scale = SCNVector3(m.skullScale, m.skullScale, m.skullScale)
        headPivot.addChildNode(skullNode)

        let faceTex = AnimeFace.texture(
            skin: skinColor,
            hair: hairColor,
            eyeStyle: appearance.eyes,
            hairColor: appearance.hairColor
        )
        let faceMat = clayMat(NSColor.white, roughness: 0.55, isDoubleSided: true)
        faceMat.diffuse.contents = faceTex

        let headGeo = AnimeFace.headGeometry()
        headGeo.materials = [faceMat]
        skullNode.addChildNode(SCNNode(geometry: headGeo))

        let hairRoot = SCNNode()
        skullNode.addChildNode(hairRoot)

        // 发盖 (贴紧头骨，仅覆盖颅顶与后脑)
        let scalp = SCNSphere(radius: 0.088)
        scalp.segmentCount = 48
        scalp.firstMaterial = hairMat
        let scalpNode = SCNNode(geometry: scalp)
        scalpNode.position = SCNVector3(0, 0.028, -0.030)
        scalpNode.scale = SCNVector3(1.00, 0.95, 0.95)
        hairRoot.addChildNode(scalpNode)

        // 经典M型扁平刘海
        let bangConfigs: [(x: Float, rotZ: Float, len: Float, curZ: Float)] = [
            (-0.062,  0.30, 0.046, 0.003),
            (-0.036,  0.18, 0.052, 0.006),
            (-0.014,  0.08, 0.046, 0.007),
            ( 0.012, -0.08, 0.042, 0.007),
            ( 0.034, -0.18, 0.050, 0.006),
            ( 0.058, -0.30, 0.045, 0.003)
        ]
        for b in bangConfigs {
            let strand = AnimeGeo.animeHairStrand(controlPoints: [
                SIMD3<Float>(b.x, 0.072, 0.058),
                SIMD3<Float>(b.x * 1.05, 0.048, 0.082 + b.curZ),
                SIMD3<Float>(b.x * 1.10, 0.072 - b.len, 0.086)
            ], maxWidth: 0.024, thickness: 0.007, steps: 10, isFlatFringe: true)
            strand.firstMaterial = hairMat
            hairRoot.addChildNode(SCNNode(geometry: strand))
        }

        // 蓝色小发夹
        for i in 0...1 {
            let clipBox = SCNBox(width: 0.020, height: 0.004, length: 0.005, chamferRadius: 0.0015)
            clipBox.firstMaterial = hairAccentMat
            let clipNode = SCNNode(geometry: clipBox)
            clipNode.position = SCNVector3(0.044, 0.056 + Float(i) * 0.008, 0.083)
            clipNode.eulerAngles = SCNVector3(0.12, -0.28, -0.25)
            hairRoot.addChildNode(clipNode)
        }

        // 两颊鬓发（短）
        for side: Float in [-1, 1] {
            let sideLock = AnimeGeo.animeHairStrand(controlPoints: [
                SIMD3<Float>(side * 0.072, 0.055, 0.038),
                SIMD3<Float>(side * 0.083, 0.010, 0.058),
                SIMD3<Float>(side * 0.074, -0.038, 0.048),
                SIMD3<Float>(side * 0.060, -0.082, 0.036)
            ], maxWidth: 0.022, thickness: 0.008, steps: 14, isFlatFringe: true)
            sideLock.firstMaterial = hairMat
            hairRoot.addChildNode(SCNNode(geometry: sideLock))
        }

        // 呆毛
        let ahoge = AnimeGeo.animeHairStrand(controlPoints: [
            SIMD3<Float>(0.005, 0.095, 0.018),
            SIMD3<Float>(-0.020, 0.128, 0.030),
            SIMD3<Float>(0.024, 0.148, 0.016),
            SIMD3<Float>(0.038, 0.132, -0.004)
        ], maxWidth: 0.009, thickness: 0.0035, steps: 12, isFlatFringe: true)
        ahoge.firstMaterial = hairMat
        hairRoot.addChildNode(SCNNode(geometry: ahoge))

        // 发型变体
        switch appearance.hairStyle {
        case .waves, .curls:
            // 华丽双马尾
            for side: Float in [-1, 1] {
                let twinRoot = SCNNode()
                twinRoot.position = SCNVector3(side * 0.078, 0.060, -0.015)
                hairRoot.addChildNode(twinRoot)

                let hairBow = AnimeGeo.animeBow(width: 0.042, height: 0.030, ribbonMat: hairAccentMat)
                hairBow.position = SCNVector3(0, 0, 0.010)
                hairBow.eulerAngles = SCNVector3(0, side * 0.30, side * 0.35)
                twinRoot.addChildNode(hairBow)

                let mainTail = AnimeGeo.animeHairStrand(controlPoints: [
                    SIMD3<Float>(0, 0, 0),
                    SIMD3<Float>(side * 0.040, 0.030, -0.010),
                    SIMD3<Float>(side * 0.085, -0.045, -0.010),
                    SIMD3<Float>(side * 0.080, -0.150, 0.015),
                    SIMD3<Float>(side * 0.040, -0.270, 0.010)
                ], maxWidth: 0.056, thickness: 0.020, steps: 20)
                mainTail.firstMaterial = hairMat
                twinRoot.addChildNode(SCNNode(geometry: mainTail))

                let innerTail = AnimeGeo.animeHairStrand(controlPoints: [
                    SIMD3<Float>(0, -0.015, 0.008),
                    SIMD3<Float>(side * 0.050, -0.025, 0.005),
                    SIMD3<Float>(side * 0.072, -0.115, 0.015),
                    SIMD3<Float>(side * 0.045, -0.220, 0.020)
                ], maxWidth: 0.038, thickness: 0.015, steps: 16)
                innerTail.firstMaterial = hairAccentMat
                twinRoot.addChildNode(SCNNode(geometry: innerTail))
            }

        case .ponytail:
            let ponyRoot = SCNNode()
            ponyRoot.position = SCNVector3(0, 0.080, -0.055)
            hairRoot.addChildNode(ponyRoot)

            let pBow = AnimeGeo.animeBow(width: 0.055, height: 0.038, ribbonMat: pinkRibbonMat)
            ponyRoot.addChildNode(pBow)

            let tail = AnimeGeo.animeHairStrand(controlPoints: [
                SIMD3<Float>(0, 0, 0),
                SIMD3<Float>(0.02, 0.05, -0.04),
                SIMD3<Float>(0.04, -0.08, -0.08),
                SIMD3<Float>(0.02, -0.24, -0.05),
                SIMD3<Float>(-0.01, -0.36, -0.02)
            ], maxWidth: 0.062, thickness: 0.024, steps: 20)
            tail.firstMaterial = hairMat
            ponyRoot.addChildNode(SCNNode(geometry: tail))

        case .buns:
            for side: Float in [-1, 1] {
                let bunNode = SCNNode()
                bunNode.position = SCNVector3(side * 0.082, 0.075, -0.010)
                hairRoot.addChildNode(bunNode)

                let bunSphere = SCNSphere(radius: 0.038)
                bunSphere.firstMaterial = hairMat
                bunNode.addChildNode(SCNNode(geometry: bunSphere))

                let bunBow = AnimeGeo.animeBow(width: 0.038, height: 0.026, ribbonMat: pinkRibbonMat)
                bunBow.position = SCNVector3(0, -0.022, 0.015)
                bunNode.addChildNode(bunBow)
            }

        case .bob:
            for side: Float in [-1, 1] {
                let bobStrand = AnimeGeo.animeHairStrand(controlPoints: [
                    SIMD3<Float>(side * 0.075, 0.040, 0.010),
                    SIMD3<Float>(side * 0.086, -0.012, 0.020),
                    SIMD3<Float>(side * 0.078, -0.068, 0.015),
                    SIMD3<Float>(side * 0.055, -0.102, 0.005)
                ], maxWidth: 0.040, thickness: 0.015, steps: 16)
                bobStrand.firstMaterial = hairMat
                hairRoot.addChildNode(SCNNode(geometry: bobStrand))
            }
            let backBob = SCNSphere(radius: 0.078)
            backBob.firstMaterial = hairShadeMat
            let bbNode = SCNNode(geometry: backBob)
            bbNode.position = SCNVector3(0, -0.020, -0.045)
            bbNode.scale = SCNVector3(1.10, 0.85, 0.85)
            hairRoot.addChildNode(bbNode)

        case .crop:
            for i in -2...2 {
                let cropStrand = AnimeGeo.animeHairStrand(controlPoints: [
                    SIMD3<Float>(Float(i) * 0.028, 0.085, 0.040),
                    SIMD3<Float>(Float(i) * 0.035, 0.050, 0.070),
                    SIMD3<Float>(Float(i) * 0.040, 0.015, 0.065)
                ], maxWidth: 0.022, thickness: 0.006, steps: 10, isFlatFringe: true)
                cropStrand.firstMaterial = (abs(i) % 2 == 0) ? hairMat : hairShadeMat
                hairRoot.addChildNode(SCNNode(geometry: cropStrand))
            }
        }

        // -------------------------------------------------------------------
        // 6. 饰品
        // -------------------------------------------------------------------
        switch appearance.accessory {
        case .none:
            break

        case .bow:
            let headBow = AnimeGeo.animeBow(width: 0.090, height: 0.062, ribbonMat: accMat)
            headBow.position = SCNVector3(0.055, 0.092, 0.035)
            headBow.eulerAngles = SCNVector3(0.15, 0.35, -0.25)
            skullNode.addChildNode(headBow)

        case .glasses:
            for side: Float in [-1, 1] {
                let rim = SCNTorus(ringRadius: 0.022, pipeRadius: 0.002)
                rim.firstMaterial = accMat
                let rimNode = SCNNode(geometry: rim)
                rimNode.position = SCNVector3(side * 0.036, 0.012, 0.088)
                rimNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                skullNode.addChildNode(rimNode)
            }
            let bridge = SCNCylinder(radius: 0.0015, height: 0.018)
            bridge.firstMaterial = accMat
            let bNode = SCNNode(geometry: bridge)
            bNode.position = SCNVector3(0, 0.012, 0.088)
            bNode.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
            skullNode.addChildNode(bNode)

        case .beret:
            let beret = SCNSphere(radius: 0.088)
            beret.firstMaterial = accMat
            let beretNode = SCNNode(geometry: beret)
            beretNode.position = SCNVector3(0.025, 0.075, -0.015)
            beretNode.scale = SCNVector3(1.15, 0.52, 1.15)
            beretNode.eulerAngles = SCNVector3(0.15, 0, -0.32)
            skullNode.addChildNode(beretNode)

        case .headphones:
            let band = SCNTorus(ringRadius: 0.092, pipeRadius: 0.006)
            band.firstMaterial = accShadeMat
            let bandNode = SCNNode(geometry: band)
            bandNode.position = SCNVector3(0, 0.045, -0.005)
            skullNode.addChildNode(bandNode)

            for side: Float in [-1, 1] {
                let cup = SCNCylinder(radius: 0.032, height: 0.022)
                cup.firstMaterial = accMat
                let cupNode = SCNNode(geometry: cup)
                cupNode.position = SCNVector3(side * 0.094, 0.010, -0.005)
                cupNode.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
                skullNode.addChildNode(cupNode)
            }

        case .scarf:
            let scarfRing = SCNTorus(ringRadius: 0.105, pipeRadius: 0.030)
            scarfRing.firstMaterial = accMat
            let srNode = SCNNode(geometry: scarfRing)
            srNode.position = SCNVector3(0, 0.235, 0.006)
            srNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            bodyPivot.addChildNode(srNode)

            let scarfTail = AnimeGeo.animeHairStrand(controlPoints: [
                SIMD3<Float>(0.055, 0.225, 0.100),
                SIMD3<Float>(0.070, 0.12, 0.112),
                SIMD3<Float>(0.060, 0.02, 0.105)
            ], maxWidth: 0.040, thickness: 0.014, steps: 10, isFlatFringe: true)
            scarfTail.firstMaterial = accShadeMat
            bodyPivot.addChildNode(SCNNode(geometry: scarfTail))
        }
    }

    // MARK: - Animation (Chibi Poses)

    /// 平面二骨骼逆运动学（矢状面，肩原点，+Y 上 +Z 前）
    private static func solveArmIK(
        reachY: CGFloat,
        reachZ: CGFloat,
        l1: CGFloat,
        l2: CGFloat
    ) -> (shoulderPitch: CGFloat, elbowFlex: CGFloat) {
        let ty = max(reachY, -l1 - l2 + 0.05)
        var d = sqrt(ty * ty + reachZ * reachZ)
        let minD = abs(l1 - l2) + 0.02
        let maxD = l1 + l2 - 0.02
        d = min(max(d, minD), maxD)

        let cosE = min(max((l1 * l1 + l2 * l2 - d * d) / (2 * l1 * l2), -1), 1)
        let elbowFlex = CGFloat.pi - acos(cosE)

        let cosG = min(max((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), -1), 1)
        let gamma = acos(cosG)
        let beta = atan2(reachZ, ty)
        let shoulderPitch = CGFloat.pi - (beta + gamma)
        return (shoulderPitch, elbowFlex)
    }

    func updateAnimation(
        isWalking: Bool,
        isSitting: Bool,
        isWorking: Bool,
        walkPhase: Double,
        time: Double
    ) {
        if isSitting {
            applySeatedPose(isWorking: isWorking, time: time)
        } else if isWalking {
            applyWalkingPose(phase: CGFloat(walkPhase))
        } else {
            applyIdlePose(time: time)
        }
    }

    /// 坐姿：小不点坐在成人尺寸椅面上，双脚悬空自然摆动；
    /// 工作时身体前倾、双手扒住桌沿打字（IK）；休息时手放大腿。
    private func applySeatedPose(isWorking: Bool, time: Double) {
        let m = CharacterRigMetrics.self
        let breath = CGFloat(sin(time * 2.0)) * 0.005
        let typeWave = isWorking ? CGFloat(sin(time * 9.5)) * 0.06 : 0
        let headNod = isWorking ? CGFloat(sin(time * 2.4)) * 0.05 : CGFloat(sin(time * 1.6)) * 0.03

        // 骨盆坐上椅面；工作时大幅前倾向桌面
        let lean: CGFloat = isWorking ? 0.42 : 0.06
        bodyPivot.position = SCNVector3(0, CGFloat(m.seatedHipHeight) + breath, isWorking ? 0.05 : 0)
        bodyPivot.eulerAngles = SCNVector3(-lean, 0, 0)

        // 头部抬起看屏幕（补偿躯干前倾）
        headPivot.eulerAngles = SCNVector3(lean * 0.75 + 0.06 + headNod, 0, 0)

        // 大腿前伸，小腿垂直悬空并像钟摆一样轻晃
        let hipFlex: CGFloat = CGFloat.pi / 2 + 0.10
        let swingL = CGFloat(sin(time * 2.6)) * (isWorking ? 0.10 : 0.22)
        let swingR = CGFloat(sin(time * 2.6 + 1.4)) * (isWorking ? 0.10 : 0.22)
        for (leg, swing) in [(leftLegPivot, swingL), (rightLegPivot, swingR)] {
            leg.position = SCNVector3(leg.position.x, CGFloat(m.seatedHipHeight), leg.position.z)
            leg.eulerAngles = SCNVector3(-hipFlex, 0, 0)
        }
        leftKneePivot.eulerAngles = SCNVector3(hipFlex + swingL, 0, 0)
        rightKneePivot.eulerAngles = SCNVector3(hipFlex + swingR, 0, 0)
        // 踝放松微垂
        leftFootPivot.eulerAngles = SCNVector3(0.18 + swingL * 0.5, 0, 0)
        rightFootPivot.eulerAngles = SCNVector3(0.18 + swingR * 0.5, 0, 0)

        // 手臂：工作 = 扒桌沿（IK 到桌前缘）；休息 = 手放大腿
        let l1 = CGFloat(m.upperArmLength)
        let l2 = CGFloat(m.forearmLength) + CGFloat(m.handRadius) * 0.9
        let reachY: CGFloat = isWorking ? 0.17 : -0.13
        let reachZ: CGFloat = isWorking ? 0.19 : 0.20
        let splay: CGFloat = isWorking ? 0.14 : 0.16

        let ik = Self.solveArmIK(reachY: reachY, reachZ: reachZ, l1: l1, l2: l2)
        leftArmPivot.eulerAngles = SCNVector3(-ik.shoulderPitch, 0, -(splay))
        rightArmPivot.eulerAngles = SCNVector3(-ik.shoulderPitch, 0, splay)
        leftElbowPivot.eulerAngles = SCNVector3(-ik.elbowFlex + typeWave, 0, 0)
        rightElbowPivot.eulerAngles = SCNVector3(-ik.elbowFlex - typeWave, 0, 0)
    }

    /// 行走：Q 版 toddle —— 大步幅、高弹跳、双臂大开摆动。
    private func applyWalkingPose(phase p: CGFloat) {
        let m = CharacterRigMetrics.self
        let s = sin(p)

        let bob = 0.030 * cos(2 * p)
        bodyPivot.position = SCNVector3(0, CGFloat(m.hipHeight) + bob, 0)
        bodyPivot.eulerAngles = SCNVector3(-0.10, s * 0.06, 0)

        headPivot.eulerAngles = SCNVector3(0.06, -s * 0.05, 0)

        let leftHip = -s * m.walkHipSwing
        let rightHip = s * m.walkHipSwing
        let leftKnee = 0.15 + 0.95 * pow(max(0, cos(p)), 1.4)
        let rightKnee = 0.15 + 0.95 * pow(max(0, -cos(p)), 1.4)
        let leftAnkle = min(max(leftHip * 0.6 + 0.05, -0.35), 0.5)
        let rightAnkle = min(max(rightHip * 0.6 + 0.05, -0.35), 0.5)

        let legLift = bob * 0.6
        leftLegPivot.position = SCNVector3(leftLegPivot.position.x, CGFloat(m.hipHeight) + legLift, leftLegPivot.position.z)
        rightLegPivot.position = SCNVector3(rightLegPivot.position.x, CGFloat(m.hipHeight) + legLift, rightLegPivot.position.z)
        leftLegPivot.eulerAngles = SCNVector3(leftHip, 0, 0)
        rightLegPivot.eulerAngles = SCNVector3(rightHip, 0, 0)
        leftKneePivot.eulerAngles = SCNVector3(leftKnee, 0, 0)
        rightKneePivot.eulerAngles = SCNVector3(rightKnee, 0, 0)
        leftFootPivot.eulerAngles = SCNVector3(leftAnkle, 0, 0)
        rightFootPivot.eulerAngles = SCNVector3(rightAnkle, 0, 0)

        let leftElbow = 0.40 + 0.30 * max(0, -s)
        let rightElbow = 0.40 + 0.30 * max(0, s)
        leftArmPivot.eulerAngles = SCNVector3(s * m.walkArmSwing, 0, -0.14)
        rightArmPivot.eulerAngles = SCNVector3(-s * m.walkArmSwing, 0, 0.14)
        leftElbowPivot.eulerAngles = SCNVector3(-leftElbow, 0, 0)
        rightElbowPivot.eulerAngles = SCNVector3(-rightElbow, 0, 0)
    }

    /// 站立体闲：弹跳呼吸、重心微移、圆手自然垂在体侧。
    private func applyIdlePose(time t: Double) {
        let m = CharacterRigMetrics.self
        let breath = CGFloat(sin(t * 2.4)) * 0.010
        let shift = CGFloat(sin(t * 0.7)) * 0.03

        bodyPivot.position = SCNVector3(0, CGFloat(m.hipHeight) + breath, 0)
        bodyPivot.eulerAngles = SCNVector3(0.03, shift * 0.6, 0)

        headPivot.eulerAngles = SCNVector3(0.02 + breath * 1.5, CGFloat(sin(t * 0.9)) * 0.08, 0)

        for leg in [leftLegPivot, rightLegPivot] {
            leg.position = SCNVector3(leg.position.x, CGFloat(m.hipHeight), leg.position.z)
            leg.eulerAngles = SCNVector3(0, 0, 0)
        }
        for knee in [leftKneePivot, rightKneePivot] {
            knee.eulerAngles = SCNVector3(0.08, 0, 0)
        }
        for foot in [leftFootPivot, rightFootPivot] {
            foot.eulerAngles = SCNVector3(0, 0, 0)
        }

        leftArmPivot.eulerAngles = SCNVector3(0.05, 0, -(0.13 + breath * 0.5))
        rightArmPivot.eulerAngles = SCNVector3(0.05, 0, 0.13 + breath * 0.5)
        leftElbowPivot.eulerAngles = SCNVector3(-0.30, 0, 0)
        rightElbowPivot.eulerAngles = SCNVector3(-0.30, 0, 0)
    }
}

// MARK: - 3D Character Mirror Preview View (Used in CharacterCreatorView & Wardrobe)

enum PreviewCameraMode: String, CaseIterable, Identifiable, Sendable {
    case fullBody = "全身"
    case upperBody = "上身"
    case face = "面容"

    var id: String { rawValue }

    var cameraPosition: SCNVector3 {
        switch self {
        case .fullBody: SCNVector3(0, 0.68, 3.5)
        case .upperBody: SCNVector3(0, 0.88, 3.5)
        case .face: SCNVector3(0, 1.12, 3.5)
        }
    }

    var orthographicScale: Double {
        switch self {
        case .fullBody: 0.85
        case .upperBody: 0.52
        case .face: 0.32
        }
    }
}

struct Character3DPreviewView: NSViewRepresentable {
    var appearance: CharacterAppearance
    var cameraMode: PreviewCameraMode = .fullBody

    func makeNSView(context: Context) -> Character3DPreviewNSView {
        let view = Character3DPreviewNSView(frame: .zero)
        view.updateAppearance(appearance)
        view.setCameraMode(cameraMode, animated: false)
        return view
    }

    func updateNSView(_ nsView: Character3DPreviewNSView, context: Context) {
        nsView.updateAppearance(appearance)
        nsView.setCameraMode(cameraMode, animated: true)
    }
}

final class Character3DPreviewNSView: SCNView {
    private let previewScene = SCNScene()
    private let rigHolder = SCNNode()
    private var currentAppearance: CharacterAppearance?
    private var currentRig: (any AvatarRig)?
    private var currentCameraMode: PreviewCameraMode = .fullBody
    private var lastDragPoint: NSPoint?

    override init(frame: NSRect, options: [String: Any]? = nil) {
        super.init(frame: frame, options: options)
        setupPreview()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupPreview()
    }

    private func setupPreview() {
        scene = previewScene
        backgroundColor = .clear
        antialiasingMode = .multisampling4X
        autoenablesDefaultLighting = false
        previewScene.lightingEnvironment.contents = MDSStudioEnvironment.sharedTexture
        previewScene.lightingEnvironment.intensity = 0.85

        let cam = SCNCamera()
        cam.usesOrthographicProjection = true
        cam.orthographicScale = 0.85
        cam.zNear = 0.1
        cam.zFar = 20.0
        let camNode = SCNNode()
        camNode.camera = cam
        camNode.position = SCNVector3(0, 0.68, 3.5)
        camNode.eulerAngles = SCNVector3(-0.05, 0, 0)
        previewScene.rootNode.addChildNode(camNode)
        pointOfView = camNode

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = NSColor(srgbRed: 0.96, green: 0.94, blue: 0.98, alpha: 1.0)
        ambient.intensity = 380
        let ambNode = SCNNode()
        ambNode.light = ambient
        previewScene.rootNode.addChildNode(ambNode)

        let keyLight = SCNLight()
        keyLight.type = .directional
        keyLight.color = NSColor(srgbRed: 1.0, green: 0.98, blue: 0.96, alpha: 1.0)
        keyLight.intensity = 820
        let keyNode = SCNNode()
        keyNode.light = keyLight
        keyNode.eulerAngles = SCNVector3(-0.35, 0.25, 0)
        previewScene.rootNode.addChildNode(keyNode)

        let rimLight = SCNLight()
        rimLight.type = .omni
        rimLight.color = NSColor(srgbRed: 0.90, green: 0.85, blue: 1.0, alpha: 1.0)
        rimLight.intensity = 300
        let rimNode = SCNNode()
        rimNode.light = rimLight
        rimNode.position = SCNVector3(-1.2, 1.4, -1.0)
        previewScene.rootNode.addChildNode(rimNode)

        previewScene.rootNode.addChildNode(rigHolder)

        let sway = SCNAction.repeatForever(
            SCNAction.sequence([
                SCNAction.rotateTo(x: 0, y: 0.28, z: 0, duration: 2.8, usesShortestUnitArc: true),
                SCNAction.rotateTo(x: 0, y: -0.28, z: 0, duration: 2.8, usesShortestUnitArc: true)
            ])
        )
        rigHolder.runAction(sway, forKey: "sway")
    }

    // MARK: - 360° 鼠标拖拽互动旋转

    override func mouseDown(with event: NSEvent) {
        lastDragPoint = convert(event.locationInWindow, from: nil)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let last = lastDragPoint else { return }
        let current = convert(event.locationInWindow, from: nil)
        let dx = current.x - last.x
        rigHolder.removeAction(forKey: "sway")
        rigHolder.eulerAngles.y += CGFloat(dx * 0.012)
        lastDragPoint = current
    }

    override func mouseUp(with event: NSEvent) {
        lastDragPoint = nil
    }

    func resetRotation() {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.3
        rigHolder.eulerAngles.y = 0
        SCNTransaction.commit()
    }

    /// 正交取景尺度 = 机位档位 × 身高系数。
    ///
    /// 相机是正交投影，`orthographicScale` 就是视野半高，`fullBody` 的 0.85 正好
    /// 框住 1.7m。体型选了「高挑」（×1.06）就得同步放大到 0.90，否则切头切脚；
    /// 选了「娇小」不缩小的话，脚下会多出一段空白。
    private func framedScale(_ mode: PreviewCameraMode) -> Double {
        mode.orthographicScale * Double(currentAppearance?.bodyHeight.scale ?? 1)
    }

    func setCameraMode(_ mode: PreviewCameraMode, animated: Bool = true) {
        guard currentCameraMode != mode else {
            // 档位没变，但身高可能变了 —— 只更新取景，不动机位
            pointOfView?.camera?.orthographicScale = framedScale(currentCameraMode)
            return
        }
        currentCameraMode = mode
        guard let camNode = pointOfView, let cam = camNode.camera else { return }

        if animated {
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.32
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            camNode.position = mode.cameraPosition
            cam.orthographicScale = framedScale(mode)
            SCNTransaction.commit()
        } else {
            camNode.position = mode.cameraPosition
            cam.orthographicScale = framedScale(mode)
        }
    }

    func updateAppearance(_ appearance: CharacterAppearance) {
        guard currentAppearance != appearance else { return }
        currentAppearance = appearance
        // 体型变了要重新框一次（`setCameraMode` 会因为档位没变而早退，这里兜住）
        pointOfView?.camera?.orthographicScale = framedScale(currentCameraMode)

        // 镜子里显示的必须是第三人称操纵的同一个模型：优先用 VRM。
        // 已经有实例就只换装 —— 重载 18MB 的 VRM 会明显卡，而零件本来就绑在同一套骨架上。
        if let vrmRig = currentRig as? VRMAvatarRig {
            vrmRig.applyAppearance(appearance)
            return
        }

        rigHolder.childNodes.forEach { $0.removeFromParentNode() }

        let rig: any AvatarRig
        if let url = VRMAvatarRig.resolveBundledVRMURL(),
           let vrmRig = VRMAvatarRig(vrmURL: url) {
            vrmRig.applyAppearance(appearance)
            rig = vrmRig
        } else {
            let qRig = Character3DRig(appearance: appearance)
            qRig.updateAnimation(isWalking: false, isSitting: false, isWorking: false, walkPhase: 0, time: 0)
            rig = qRig
        }

        rigHolder.addChildNode(rig.rootNode)
        Self.fitToPreviewHeight(rig.rootNode)
        currentRig = rig
    }

    /// 把角色缩放并落位到预览相机的取景范围内。
    ///
    /// Q 版大约 0.9 米、VRM 真模型 1.6 米，同一台相机没法同时框住两个，
    /// 所以统一归一到固定身高，相机参数就不用跟着模型换。
    private static func fitToPreviewHeight(_ node: SCNNode, target: CGFloat = 0.98) {
        var low = CGFloat.greatestFiniteMagnitude
        var high = -CGFloat.greatestFiniteMagnitude

        func walk(_ n: SCNNode) {
            if let geometry = n.geometry {
                let (mn, mx) = geometry.boundingBox
                for x in [mn.x, mx.x] {
                    for y in [mn.y, mx.y] {
                        for z in [mn.z, mx.z] {
                            let p = n.convertPosition(SCNVector3(x, y, z), to: node)
                            low = min(low, CGFloat(p.y))
                            high = max(high, CGFloat(p.y))
                        }
                    }
                }
            }
            n.childNodes.forEach(walk)
        }
        walk(node)

        let height = high - low
        guard height > 0.05, height.isFinite else { return }
        let scale = target / height
        node.scale = SCNVector3(scale, scale, scale)
        node.position.y = -low * scale
    }
}
