import CoreGraphics
import Foundation

enum FurnitureRenderer {
    /// 木料与织物的换色表：同一张精灵通过改调色板得到不同款式。
    static let walnutOverrides: [Character: PixelColor] = [
        "1": PixelColor(hex: 0xB07A4C),
        "2": PixelColor(hex: 0x8B5C36),
        "3": PixelColor(hex: 0x6B4327),
        "4": PixelColor(hex: 0x4E2F1C),
        "5": PixelColor(hex: 0x35200F),
        "6": PixelColor(hex: 0x241408)
    ]

    static let linenOverrides: [Character: PixelColor] = [
        "9": PixelColor(hex: 0x9FB7B2),
        "0": PixelColor(hex: 0x6D8783),
        "m": PixelColor(hex: 0xEFE7D6),
        "r": PixelColor(hex: 0xC9DCD7)
    ]

    static let paintedOverrides: [Character: PixelColor] = [
        "1": PixelColor(hex: 0xF8EFDC),
        "2": PixelColor(hex: 0xE9D9BC),
        "3": PixelColor(hex: 0xCDB99A),
        "4": PixelColor(hex: 0xA9906F),
        "5": PixelColor(hex: 0x8A7154),
        "6": PixelColor(hex: 0x6B563F)
    ]

    static func drawFloorItem(
        _ item: FurnitureItem,
        anchor: WorldPoint,
        time: Double,
        isNight: Bool,
        into canvas: inout PixelCanvas,
        camera: HomeCamera,
        useSprites: Bool = true
    ) {
        switch item.sprite {
        case .deskOak:
            if useSprites {
                HomeFurnitureArt.deskOak.draw(into: &canvas, anchor: anchor, camera: camera)
            } else {
                drawDesk(into: &canvas, anchor: anchor, isWalnut: false, camera: camera)
            }
        case .deskWalnut:
            if useSprites {
                HomeFurnitureArt.deskOak.draw(
                    into: &canvas,
                    anchor: anchor,
                    camera: camera,
                    overrides: walnutOverrides
                )
            } else {
                drawDesk(into: &canvas, anchor: anchor, isWalnut: true, camera: camera)
            }
        case .bedQuilt:
            if useSprites {
                HomeFurnitureArt.bedQuilt.draw(into: &canvas, anchor: anchor, camera: camera)
            } else {
                drawBed(into: &canvas, anchor: anchor, isLinen: false, camera: camera)
            }
        case .bedLinen:
            if useSprites {
                HomeFurnitureArt.bedQuilt.draw(
                    into: &canvas,
                    anchor: anchor,
                    camera: camera,
                    overrides: linenOverrides
                )
            } else {
                drawBed(into: &canvas, anchor: anchor, isLinen: true, camera: camera)
            }
        case .shelfOak:
            if useSprites {
                HomeFurnitureArt.bookshelfOak.draw(into: &canvas, anchor: anchor, camera: camera)
            } else {
                drawBookshelf(into: &canvas, anchor: anchor, isPainted: false, camera: camera)
            }
        case .shelfPainted:
            if useSprites {
                HomeFurnitureArt.bookshelfOak.draw(
                    into: &canvas,
                    anchor: anchor,
                    camera: camera,
                    overrides: paintedOverrides
                )
            } else {
                drawBookshelf(into: &canvas, anchor: anchor, isPainted: true, camera: camera)
            }
        case .rugWoven:
            drawWovenRug(into: &canvas, anchor: anchor, camera: camera)
        case .rugRound:
            drawRoundRug(into: &canvas, anchor: anchor, camera: camera)
        case .plantFern:
            drawPlant(into: &canvas, anchor: anchor, blooming: false, camera: camera)
        case .plantBloom:
            drawPlant(into: &canvas, anchor: anchor, blooming: true, camera: camera)
        case .lampFloor:
            drawLamp(into: &canvas, anchor: anchor, isPaper: false, isNight: isNight, time: time, camera: camera)
        case .lampPaper:
            drawLamp(into: &canvas, anchor: anchor, isPaper: true, isNight: isNight, time: time, camera: camera)
        case .seatCushion:
            drawWindowSeat(into: &canvas, anchor: anchor, isCrate: false, camera: camera)
        case .seatCrate:
            drawWindowSeat(into: &canvas, anchor: anchor, isCrate: true, camera: camera)
        case .potHerb:
            drawHearthPot(into: &canvas, anchor: anchor, isFern: false, camera: camera)
        case .potFern:
            drawHearthPot(into: &canvas, anchor: anchor, isFern: true, camera: camera)
        case .artSun, .artBotanical, .shelfWallOak, .shelfWallSpice, .clockRound, .clockSquare:
            break
        }
    }

    static func drawWallItem(
        _ item: FurnitureItem,
        placement: HomeWallPlacement,
        time: Double,
        into canvas: inout PixelCanvas,
        camera: HomeCamera
    ) {
        switch item.sprite {
        case .artSun:
            drawWallArt(into: &canvas, placement: placement, isBotanical: false, camera: camera)
        case .artBotanical:
            drawWallArt(into: &canvas, placement: placement, isBotanical: true, camera: camera)
        case .shelfWallOak:
            drawWallShelf(into: &canvas, placement: placement, isSpice: false, camera: camera)
        case .shelfWallSpice:
            drawWallShelf(into: &canvas, placement: placement, isSpice: true, camera: camera)
        case .clockRound:
            drawWallClock(into: &canvas, placement: placement, isSquare: false, camera: camera)
        case .clockSquare:
            drawWallClock(into: &canvas, placement: placement, isSquare: true, camera: camera)
        default:
            break
        }
    }

    static func thumbnail(
        for item: FurnitureItem,
        size: CGSize = CGSize(width: 108, height: 92)
    ) -> CGImage? {
        let width = Int(size.width)
        let height = Int(size.height)
        var canvas = PixelCanvas(width: width, height: height, fill: PixelColor(hex: 0x2B211B))
        canvas.fillRect(x: 1, y: 1, width: width - 2, height: height - 2, color: PixelColor(hex: 0x3A2C22))
        canvas.fillRect(x: 2, y: 2, width: width - 4, height: height - 4, color: PixelColor(hex: 0x49372A))

        if let placement = HomeWorld.wallPlacement(for: item.slot) {
            drawWallItemThumbnail(
                item: item,
                placement: placement,
                into: &canvas
            )
        } else {
            let camera = HomeCamera(originX: Double(width) / 2, originY: 60, scale: 0.62)
            IsoPrimitives.drawDiamond(
                canvas: &canvas,
                center: WorldPoint(x: 0, y: 0),
                width: 3.4,
                depth: 3.0,
                color: PixelColor(hex: 0x5C4633),
                camera: camera
            )
            if let descriptor = spriteDescriptor(for: item) {
                drawScaledSprite(descriptor, into: &canvas, size: size)
            } else {
                drawFloorItem(
                    item,
                    anchor: .zero,
                    time: 0,
                    isNight: false,
                    into: &canvas,
                    camera: camera,
                    useSprites: false
                )
            }
        }

        canvas.strokePolygon(
            [
                PixelPoint(x: 1, y: 1),
                PixelPoint(x: width - 2, y: 1),
                PixelPoint(x: width - 2, y: height - 2),
                PixelPoint(x: 1, y: height - 2)
            ],
            color: PixelColor(hex: 0x6B5138)
        )
        return canvas.image()
    }

    /// 家具对应的精灵与换色表；没有精灵的家具走程序化绘制。
    static func spriteDescriptor(
        for item: FurnitureItem
    ) -> (sprite: HomeFurnitureSprite, overrides: [Character: PixelColor])? {
        switch item.sprite {
        case .deskOak:
            return (HomeFurnitureArt.deskOak, [:])
        case .deskWalnut:
            return (HomeFurnitureArt.deskOak, walnutOverrides)
        case .bedQuilt:
            return (HomeFurnitureArt.bedQuilt, [:])
        case .bedLinen:
            return (HomeFurnitureArt.bedQuilt, linenOverrides)
        case .shelfOak:
            return (HomeFurnitureArt.bookshelfOak, [:])
        case .shelfPainted:
            return (HomeFurnitureArt.bookshelfOak, paintedOverrides)
        default:
            return nil
        }
    }

    private static func drawScaledSprite(
        _ descriptor: (sprite: HomeFurnitureSprite, overrides: [Character: PixelColor]),
        into canvas: inout PixelCanvas,
        size: CGSize
    ) {
        guard let sprite = descriptor.sprite.sprite else {
            return
        }
        var temp = PixelCanvas(width: sprite.width, height: sprite.height)
        sprite.draw(into: &temp, at: PixelPoint(x: 0, y: 0), overrides: descriptor.overrides)
        let scale = 0.62
        let scaledWidth = max(1, Int((Double(temp.width) * scale).rounded()))
        let scaledHeight = max(1, Int((Double(temp.height) * scale).rounded()))
        canvas.blitNearest(
            temp,
            x: Int(size.width) / 2 - scaledWidth / 2,
            y: Int(size.height) - scaledHeight - 8,
            scale: scale
        )
    }

    private static func drawWallItemThumbnail(
        item: FurnitureItem,
        placement: HomeWallPlacement,
        into canvas: inout PixelCanvas
    ) {
        canvas.fillRect(x: 4, y: 4, width: 100, height: 78, color: HomePalette.wallMid)
        canvas.fillRect(x: 4, y: 68, width: 100, height: 14, color: HomePalette.floorMid)
        let camera = HomeCamera(originX: 54, originY: 86, scale: 0.95)
        let adjusted = HomeWallPlacement(
            axis: placement.axis,
            along: 0,
            height: 1.15,
            width: min(placement.width, 1.6),
            heightOnWall: placement.heightOnWall
        )
        drawWallItem(item, placement: adjusted, time: 0, into: &canvas, camera: camera)
    }

    private static func drawDesk(
        into canvas: inout PixelCanvas,
        anchor: WorldPoint,
        isWalnut: Bool,
        camera: HomeCamera
    ) {
        let wood = isWalnut ? PixelColor(hex: 0x6B4327) : HomePalette.wood
        let woodMid = isWalnut ? PixelColor(hex: 0x4E2F1C) : HomePalette.woodMid
        let woodDark = isWalnut ? PixelColor(hex: 0x35200F) : HomePalette.woodDark
        let width = 1.55
        let depth = 1.05
        let x0 = anchor.x - width / 2
        let y0 = anchor.y - depth / 2

        for legX in [x0 + 0.12, x0 + width - 0.22] {
            for legY in [y0 + 0.1, y0 + depth - 0.2] {
                IsoPrimitives.drawIsoBox(
                    canvas: &canvas,
                    x: legX,
                    y: legY,
                    width: 0.1,
                    depth: 0.1,
                    zBase: 0,
                    height: 0.52,
                    colors: IsoBoxColors(top: woodMid, left: woodMid, right: woodDark),
                    camera: camera,
                    outlineVisibleEdges: false
                )
            }
        }

        IsoPrimitives.drawIsoBox(
            canvas: &canvas,
            x: x0,
            y: y0,
            width: width,
            depth: depth,
            zBase: 0.52,
            height: 0.11,
            colors: IsoBoxColors(top: wood, left: woodMid, right: woodDark),
            camera: camera
        )

        let top = IsoPrimitives.polygon(
            [
                WorldPoint(x: x0, y: y0),
                WorldPoint(x: x0 + width, y: y0),
                WorldPoint(x: x0 + width, y: y0 + depth),
                WorldPoint(x: x0, y: y0 + depth)
            ],
            z: 0.63,
            camera: camera
        )
        IsoPrimitives.speckle(canvas: &canvas, polygon: top, colors: [woodMid.withAlpha(120)], spacing: 6, seed: 11)
        IsoPrimitives.drawWoodGrain(canvas: &canvas, polygon: top, color: woodMid.withAlpha(65), seed: 4, spacing: 4)

        drawDeskDrawer(canvas: &canvas, x0: x0, y0: y0 + depth, width: width, camera: camera, wood: woodMid, dark: woodDark)
        drawDeskTopObjects(canvas: &canvas, anchor: anchor, camera: camera)
    }

    static func drawDeskStool(
        into canvas: inout PixelCanvas,
        anchor: WorldPoint,
        isWalnut: Bool,
        camera: HomeCamera
    ) {
        drawStool(
            canvas: &canvas,
            anchor: anchor,
            camera: camera,
            wood: isWalnut ? PixelColor(hex: 0x4E2F1C) : HomePalette.woodMid,
            dark: isWalnut ? PixelColor(hex: 0x35200F) : HomePalette.woodDark
        )
    }

    private static func drawDeskDrawer(
        canvas: inout PixelCanvas,
        x0: Double,
        y0: Double,
        width: Double,
        camera: HomeCamera,
        wood: PixelColor,
        dark: PixelColor
    ) {
        let bottomStart = IsoPrimitives.pixel(WorldPoint(x: x0 + 0.25, y: y0), z: 0.22, camera: camera)
        let bottomEnd = IsoPrimitives.pixel(WorldPoint(x: x0 + width - 0.25, y: y0), z: 0.22, camera: camera)
        let topStart = IsoPrimitives.pixel(WorldPoint(x: x0 + 0.25, y: y0), z: 0.46, camera: camera)
        let topEnd = IsoPrimitives.pixel(WorldPoint(x: x0 + width - 0.25, y: y0), z: 0.46, camera: camera)
        let drawer = [bottomStart, bottomEnd, topEnd, topStart]
        canvas.fillPolygon(drawer, color: wood)
        canvas.strokePolygon(drawer, color: dark)
        let knob = IsoPrimitives.pixel(
            WorldPoint(x: x0 + width / 2, y: y0),
            z: 0.34,
            camera: camera
        )
        canvas.fillRect(x: knob.x - 1, y: knob.y, width: 3, height: 2, color: HomePalette.brassMid)
    }

    private static func drawDeskTopObjects(
        canvas: inout PixelCanvas,
        anchor: WorldPoint,
        camera: HomeCamera
    ) {
        // 1. 展开的羊皮纸笔记本 (Open journal/book)
        IsoPrimitives.drawIsoBox(
            canvas: &canvas,
            x: anchor.x - 0.52,
            y: anchor.y - 0.22,
            width: 0.44,
            depth: 0.32,
            zBase: 0.63,
            height: 0.03,
            colors: IsoBoxColors(top: HomePalette.cream, left: HomePalette.creamShade, right: HomePalette.creamShade),
            camera: camera
        )
        let bookCenter = IsoPrimitives.pixel(WorldPoint(x: anchor.x - 0.30, y: anchor.y - 0.06), z: 0.66, camera: camera)
        for lineOffset in [-4, -1, 2] {
            canvas.line(
                from: PixelPoint(x: bookCenter.x - 8, y: bookCenter.y + lineOffset),
                to: PixelPoint(x: bookCenter.x + 6, y: bookCenter.y + lineOffset),
                color: HomePalette.ink.withAlpha(180)
            )
        }

        // 2. 墨水瓶与羽毛笔 (Inkwell & Quill)
        IsoPrimitives.drawCylinder(
            canvas: &canvas,
            center: WorldPoint(x: anchor.x - 0.58, y: anchor.y + 0.12),
            radius: 0.08,
            zBase: 0.63,
            height: 0.12,
            topColor: HomePalette.deepInk,
            sideColor: HomePalette.ink,
            shadeColor: HomePalette.deepInk,
            camera: camera
        )
        let quillBase = IsoPrimitives.pixel(WorldPoint(x: anchor.x - 0.58, y: anchor.y + 0.12), z: 0.75, camera: camera)
        canvas.line(from: quillBase, to: PixelPoint(x: quillBase.x - 4, y: quillBase.y - 12), color: HomePalette.highlight, thickness: 2)
        canvas.setPixel(x: quillBase.x - 5, y: quillBase.y - 13, color: HomePalette.cream)

        // 3. 黄铜烛台与摇曳烛光 (Brass candle with warm flame)
        IsoPrimitives.drawCylinder(
            canvas: &canvas,
            center: WorldPoint(x: anchor.x + 0.44, y: anchor.y - 0.18),
            radius: 0.11,
            zBase: 0.63,
            height: 0.18,
            topColor: HomePalette.brassMid,
            sideColor: HomePalette.brassDark,
            shadeColor: HomePalette.woodDark,
            camera: camera
        )
        let candleTop = IsoPrimitives.pixel(WorldPoint(x: anchor.x + 0.44, y: anchor.y - 0.18), z: 0.81, camera: camera)
        canvas.fillRect(x: candleTop.x - 1, y: candleTop.y - 6, width: 3, height: 6, color: HomePalette.cream)
        canvas.ellipse(cx: candleTop.x, cy: candleTop.y - 9, rx: 7, ry: 5, color: HomePalette.lamp.withAlpha(45))
        canvas.fillRect(x: candleTop.x, y: candleTop.y - 10, width: 1, height: 3, color: HomePalette.fire)
        canvas.setPixel(x: candleTop.x, y: candleTop.y - 9, color: HomePalette.highlight)

        // 4. 小花瓶与野花 (Vase with flowers)
        IsoPrimitives.drawCylinder(
            canvas: &canvas,
            center: WorldPoint(x: anchor.x + 0.42, y: anchor.y + 0.18),
            radius: 0.10,
            zBase: 0.63,
            height: 0.20,
            topColor: HomePalette.stone,
            sideColor: HomePalette.stoneMid,
            shadeColor: HomePalette.stoneDark,
            camera: camera
        )
        let vaseTop = IsoPrimitives.pixel(WorldPoint(x: anchor.x + 0.42, y: anchor.y + 0.18), z: 0.83, camera: camera)
        canvas.line(from: vaseTop, to: PixelPoint(x: vaseTop.x - 3, y: vaseTop.y - 8), color: HomePalette.mossDark)
        canvas.line(from: vaseTop, to: PixelPoint(x: vaseTop.x + 4, y: vaseTop.y - 7), color: HomePalette.mossDark)
        canvas.setPixel(x: vaseTop.x - 3, y: vaseTop.y - 9, color: HomePalette.skyDeep)
        canvas.setPixel(x: vaseTop.x + 4, y: vaseTop.y - 8, color: HomePalette.petal)
        canvas.setPixel(x: vaseTop.x, y: vaseTop.y - 10, color: HomePalette.brass)
    }

    private static func drawStool(
        canvas: inout PixelCanvas,
        anchor: WorldPoint,
        camera: HomeCamera,
        wood: PixelColor,
        dark: PixelColor
    ) {
        let size = 0.55
        let x0 = anchor.x - size / 2
        let y0 = anchor.y - size / 2
        for legX in [x0 + 0.05, x0 + size - 0.12] {
            for legY in [y0 + 0.05, y0 + size - 0.12] {
                IsoPrimitives.drawIsoBox(
                    canvas: &canvas,
                    x: legX,
                    y: legY,
                    width: 0.07,
                    depth: 0.07,
                    zBase: 0,
                    height: 0.32,
                    colors: IsoBoxColors(top: dark, left: dark, right: dark),
                    camera: camera,
                    outlineVisibleEdges: false
                )
            }
        }
        IsoPrimitives.drawIsoBox(
            canvas: &canvas,
            x: x0,
            y: y0,
            width: size,
            depth: size,
            zBase: 0.32,
            height: 0.08,
            colors: IsoBoxColors(top: wood, left: wood, right: dark),
            camera: camera
        )
        IsoPrimitives.drawIsoBox(
            canvas: &canvas,
            x: x0 + 0.04,
            y: y0 + 0.04,
            width: size - 0.08,
            depth: size - 0.08,
            zBase: 0.40,
            height: 0.05,
            colors: IsoBoxColors(top: HomePalette.moss, left: HomePalette.mossDark, right: HomePalette.mossDark),
            camera: camera,
            outlineVisibleEdges: false
        )
        let backY = y0 + 0.04
        for postX in [x0 + 0.05, x0 + size - 0.12] {
            IsoPrimitives.drawIsoBox(
                canvas: &canvas,
                x: postX,
                y: backY,
                width: 0.065,
                depth: 0.065,
                zBase: 0.40,
                height: 0.42,
                colors: IsoBoxColors(top: HomePalette.woodHi, left: wood, right: dark),
                camera: camera,
                outlineVisibleEdges: false
            )
        }
        IsoPrimitives.drawIsoBox(
            canvas: &canvas,
            x: x0 + 0.04,
            y: backY,
            width: size - 0.08,
            depth: 0.065,
            zBase: 0.76,
            height: 0.08,
            colors: IsoBoxColors(top: wood, left: wood, right: dark),
            camera: camera
        )
    }

    private static func drawBed(
        into canvas: inout PixelCanvas,
        anchor: WorldPoint,
        isLinen: Bool,
        camera: HomeCamera
    ) {
        let width = 1.5
        let depth = 2.6
        let x0 = anchor.x - width / 2
        let y0 = anchor.y - depth / 2
        let frame = isLinen ? HomePalette.wood : PixelColor(hex: 0x8A5E3C)
        let frameDark = isLinen ? HomePalette.woodDark : PixelColor(hex: 0x5E3E25)
        let bedding = isLinen ? PixelColor(hex: 0xE9E4D8) : HomePalette.cream
        let beddingShade = isLinen ? PixelColor(hex: 0xC9C2B2) : HomePalette.creamShade
        let quilt = isLinen ? PixelColor(hex: 0x8FA7A2) : PixelColor(hex: 0xD98B72)
        let quiltDark = isLinen ? PixelColor(hex: 0x6D8783) : PixelColor(hex: 0xA85C4D)

        IsoPrimitives.drawIsoBox(
            canvas: &canvas,
            x: x0,
            y: y0,
            width: width,
            depth: depth,
            zBase: 0,
            height: 0.3,
            colors: IsoBoxColors(top: frame, left: frameDark, right: frameDark),
            camera: camera
        )

        IsoPrimitives.drawIsoBox(
            canvas: &canvas,
            x: x0 - 0.04,
            y: y0 - 0.16,
            width: width + 0.08,
            depth: 0.16,
            zBase: 0,
            height: 1.05,
            colors: IsoBoxColors(top: frame, left: frame, right: frameDark),
            camera: camera
        )

        IsoPrimitives.drawIsoBox(
            canvas: &canvas,
            x: x0 + 0.08,
            y: y0 + 0.12,
            width: width - 0.16,
            depth: depth - 0.2,
            zBase: 0.3,
            height: 0.2,
            colors: IsoBoxColors(top: bedding, left: beddingShade, right: beddingShade),
            camera: camera
        )

        IsoPrimitives.drawIsoBox(
            canvas: &canvas,
            x: x0 + 0.16,
            y: y0 + 0.24,
            width: width - 0.32,
            depth: 0.52,
            zBase: 0.5,
            height: 0.16,
            colors: IsoBoxColors(top: bedding, left: beddingShade, right: beddingShade),
            camera: camera
        )

        let quiltX0 = x0 + 0.06
        let quiltY0 = y0 + 0.88
        let quiltWidth = width - 0.12
        let quiltDepth = depth - 0.98
        IsoPrimitives.drawIsoBox(
            canvas: &canvas,
            x: quiltX0,
            y: quiltY0,
            width: quiltWidth,
            depth: quiltDepth,
            zBase: 0.48,
            height: 0.1,
            colors: IsoBoxColors(top: quilt, left: quiltDark, right: quiltDark),
            camera: camera
        )

        let z = 0.58
        for index in 1..<5 {
            let x = quiltX0 + quiltWidth * Double(index) / 5
            let start = IsoPrimitives.pixel(WorldPoint(x: x, y: quiltY0), z: z, camera: camera)
            let end = IsoPrimitives.pixel(WorldPoint(x: x, y: quiltY0 + quiltDepth), z: z, camera: camera)
            canvas.line(from: start, to: end, color: quiltDark.withAlpha(150))
        }
        for index in 1..<6 {
            let y = quiltY0 + quiltDepth * Double(index) / 6
            let start = IsoPrimitives.pixel(WorldPoint(x: quiltX0, y: y), z: z, camera: camera)
            let end = IsoPrimitives.pixel(WorldPoint(x: quiltX0 + quiltWidth, y: y), z: z, camera: camera)
            canvas.line(from: start, to: end, color: quiltDark.withAlpha(120))
        }

        IsoPrimitives.drawIsoBox(
            canvas: &canvas,
            x: x0 - 0.04,
            y: y0 - 0.16,
            width: width + 0.08,
            depth: 0.14,
            zBase: 1.05,
            height: 0.08,
            colors: IsoBoxColors(top: frame, left: frame, right: frameDark),
            camera: camera
        )
    }

    private static func drawBookshelf(
        into canvas: inout PixelCanvas,
        anchor: WorldPoint,
        isPainted: Bool,
        camera: HomeCamera
    ) {
        let width = 1.25
        let depth = 0.75
        let height = 1.75
        let x0 = anchor.x - width / 2
        let y0 = anchor.y - depth / 2
        let frame = isPainted ? PixelColor(hex: 0xE9D9BC) : HomePalette.wood
        let frameMid = isPainted ? PixelColor(hex: 0xCDB99A) : HomePalette.woodMid
        let frameDark = isPainted ? PixelColor(hex: 0xA9906F) : HomePalette.woodDark

        IsoPrimitives.drawIsoBox(
            canvas: &canvas,
            x: x0,
            y: y0,
            width: width,
            depth: depth,
            zBase: 0,
            height: height,
            colors: IsoBoxColors(top: frame, left: frameMid, right: frameDark),
            camera: camera
        )

        let frontY = y0 + depth
        for shelfZ in [0.58, 1.02, 1.46] {
            IsoPrimitives.drawIsoBox(
                canvas: &canvas,
                x: x0 + 0.04,
                y: frontY - 0.04,
                width: width - 0.08,
                depth: 0.05,
                zBase: shelfZ,
                height: 0.035,
                colors: IsoBoxColors(top: frameMid, left: frameMid, right: frameDark),
                camera: camera,
                outlineVisibleEdges: false
            )
            drawBooks(
                canvas: &canvas,
                x0: x0 + 0.12,
                y: frontY + 0.005,
                width: width - 0.24,
                zBase: shelfZ + 0.035,
                seed: UInt32(shelfZ * 100),
                camera: camera,
                painted: isPainted
            )
        }
    }

    private static func drawBooks(
        canvas: inout PixelCanvas,
        x0: Double,
        y: Double,
        width: Double,
        zBase: Double,
        seed: UInt32,
        camera: HomeCamera,
        painted: Bool
    ) {
        let colors = painted
            ? [PixelColor(hex: 0x8FA86A), PixelColor(hex: 0xE07D6E), PixelColor(hex: 0xD9A441), PixelColor(hex: 0x6D8783)]
            : [PixelColor(hex: 0x9C4F45), PixelColor(hex: 0x5E7A46), PixelColor(hex: 0xD9A441), PixelColor(hex: 0x5C7F7A)]
        var cursor = x0
        var index: UInt32 = 0
        while cursor < x0 + width - 0.08 {
            let hash = IsoPrimitives.hash(x: Int(cursor * 100), y: Int(zBase * 100), seed: seed &+ index)
            let bookWidth = 0.09 + Double(hash % 5) * 0.012
            let bookHeight = 0.22 + Double(hash % 3) * 0.06
            let color = colors[Int(hash % UInt32(colors.count))]
            let tilt = hash % 7 == 0 ? 0.025 : 0
            IsoPrimitives.drawIsoBox(
                canvas: &canvas,
                x: cursor,
                y: y,
                width: bookWidth,
                depth: 0.035,
                zBase: zBase + tilt,
                height: bookHeight,
                colors: IsoBoxColors(top: color.mixed(with: HomePalette.cream, amount: 0.18), left: color, right: color.mixed(with: HomePalette.deepInk, amount: 0.18)),
                camera: camera,
                outlineVisibleEdges: false
            )
            cursor += bookWidth + 0.018
            index += 1
        }
    }

    private static func drawWovenRug(
        into canvas: inout PixelCanvas,
        anchor: WorldPoint,
        camera: HomeCamera
    ) {
        let width = 3.8
        let depth = 2.8
        IsoPrimitives.drawDiamond(
            canvas: &canvas,
            center: anchor,
            width: width + 0.1,
            depth: depth + 0.05,
            color: HomePalette.shadow.withAlpha(45),
            camera: camera
        )
        IsoPrimitives.drawDiamond(
            canvas: &canvas,
            center: anchor,
            width: width,
            depth: depth,
            color: HomePalette.rugDark,
            camera: camera
        )
        IsoPrimitives.drawDiamond(
            canvas: &canvas,
            center: anchor,
            width: width - 0.25,
            depth: depth - 0.25,
            color: HomePalette.rugMid,
            camera: camera
        )
        IsoPrimitives.drawDiamond(
            canvas: &canvas,
            center: anchor,
            width: width - 0.50,
            depth: depth - 0.50,
            color: HomePalette.rug,
            camera: camera
        )
        IsoPrimitives.outlineDiamond(
            canvas: &canvas,
            center: anchor,
            width: width - 0.80,
            depth: depth - 0.80,
            color: HomePalette.cream.withAlpha(190),
            camera: camera
        )
        IsoPrimitives.drawDiamond(
            canvas: &canvas,
            center: anchor,
            width: 1.4,
            depth: 1.0,
            color: HomePalette.rugDark,
            camera: camera
        )
        IsoPrimitives.drawDiamond(
            canvas: &canvas,
            center: anchor,
            width: 0.9,
            depth: 0.65,
            color: HomePalette.rugMid,
            camera: camera
        )
        IsoPrimitives.outlineDiamond(
            canvas: &canvas,
            center: anchor,
            width: 0.5,
            depth: 0.35,
            color: HomePalette.cream,
            camera: camera
        )

        // 织毯两侧流苏 (Fringed tassels on short ends)
        let center = IsoPrimitives.pixel(anchor, camera: camera)
        for offset in stride(from: -42, through: 42, by: 7) {
            canvas.line(
                from: PixelPoint(x: center.x + offset, y: center.y + 24),
                to: PixelPoint(x: center.x + offset, y: center.y + 28),
                color: HomePalette.linenLight
            )
            canvas.line(
                from: PixelPoint(x: center.x + offset + 4, y: center.y - 24),
                to: PixelPoint(x: center.x + offset + 4, y: center.y - 28),
                color: HomePalette.linenLight
            )
        }
    }

    private static func drawRoundRug(
        into canvas: inout PixelCanvas,
        anchor: WorldPoint,
        camera: HomeCamera
    ) {
        let center = IsoPrimitives.pixel(anchor, camera: camera)
        let rx = Int((2.65 * 32 * camera.scale).rounded())
        let ry = Int((2.65 * 16 * camera.scale).rounded())

        // 1. 地板接触柔和阴影
        canvas.ellipse(cx: center.x, cy: center.y + 1, rx: rx + 4, ry: ry + 2, color: HomePalette.shadow.withAlpha(45))

        // 2. 外缘放射状编织流苏 (Radiating linen tassels)
        let tasselCount = 36
        for i in 0..<tasselCount {
            let angle = Double(i) / Double(tasselCount) * Double.pi * 2.0
            let cosA = cos(angle)
            let sinA = sin(angle)
            let x0 = center.x + Int(cosA * Double(rx - 2))
            let y0 = center.y + Int(sinA * Double(ry - 1))
            let x1 = center.x + Int(cosA * Double(rx + 4))
            let y1 = center.y + Int(sinA * Double(ry + 2))
            canvas.line(from: PixelPoint(x: x0, y: y0), to: PixelPoint(x: x1, y: y1), color: HomePalette.linenLight)
        }

        // 3. 陶土红色外圈 (Outer Terracotta Ring)
        canvas.ellipse(cx: center.x, cy: center.y, rx: rx - 2, ry: ry - 1, color: HomePalette.woodOutline)
        canvas.ellipse(cx: center.x, cy: center.y, rx: rx - 4, ry: ry - 2, color: HomePalette.rugDark)

        // 外圈陶土色上的民俗几何十字针脚点 (Cross-stitch dots)
        for i in 0..<24 {
            let angle = Double(i) / 24.0 * Double.pi * 2.0
            let dotX = center.x + Int(cos(angle) * Double(rx - 9))
            let dotY = center.y + Int(sin(angle) * Double(ry - 5))
            canvas.setPixel(x: dotX, y: dotY, color: HomePalette.cream)
            if i % 2 == 0 {
                canvas.setPixel(x: dotX + 1, y: dotY, color: HomePalette.brass)
            }
        }

        // 4. 苔绿环带 (Moss Green Band)
        let mossRx = rx - 14
        let mossRy = ry - 7
        canvas.ellipse(cx: center.x, cy: center.y, rx: mossRx, ry: mossRy, color: HomePalette.woodDark)
        canvas.ellipse(cx: center.x, cy: center.y, rx: mossRx - 2, ry: mossRy - 1, color: HomePalette.mossDark)
        canvas.ellipse(cx: center.x, cy: center.y, rx: mossRx - 4, ry: mossRy - 2, color: HomePalette.moss)

        // 苔绿环带上的 16 颗金色几何星斑 (Golden star diamonds)
        for i in 0..<16 {
            let angle = Double(i) / 16.0 * Double.pi * 2.0
            let starX = center.x + Int(cos(angle) * Double(mossRx - 8))
            let starY = center.y + Int(sin(angle) * Double(mossRy - 4))
            canvas.fillRect(x: starX - 1, y: starY, width: 3, height: 1, color: HomePalette.brass)
            canvas.fillRect(x: starX, y: starY - 1, width: 1, height: 3, color: HomePalette.brassMid)
            canvas.setPixel(x: starX, y: starY, color: HomePalette.highlight)
        }

        // 5. 内圈陶土与琥珀色过渡 (Inner Terracotta Transition)
        let innerRx = mossRx - 15
        let innerRy = mossRy - 8
        canvas.ellipse(cx: center.x, cy: center.y, rx: innerRx, ry: innerRy, color: HomePalette.rugDark)
        canvas.ellipse(cx: center.x, cy: center.y, rx: innerRx - 2, ry: innerRy - 1, color: HomePalette.rugMid)
        canvas.ellipse(cx: center.x, cy: center.y, rx: innerRx - 4, ry: innerRy - 2, color: HomePalette.cream.withAlpha(140))

        // 6. 中心民俗花蕊大奖章 (Center Rosette Medallion)
        let medRx = innerRx - 8
        let medRy = innerRy - 4
        canvas.ellipse(cx: center.x, cy: center.y, rx: medRx, ry: medRy, color: HomePalette.rugDark)
        canvas.ellipse(cx: center.x, cy: center.y, rx: medRx - 3, ry: medRy - 2, color: HomePalette.brassMid)
        canvas.ellipse(cx: center.x, cy: center.y, rx: medRx - 6, ry: medRy - 3, color: HomePalette.brass)
        canvas.ellipse(cx: center.x, cy: center.y, rx: medRx - 9, ry: medRy - 5, color: HomePalette.highlight)
    }

    private static func drawPlant(
        into canvas: inout PixelCanvas,
        anchor: WorldPoint,
        blooming: Bool,
        camera: HomeCamera
    ) {
        IsoPrimitives.drawCylinder(
            canvas: &canvas,
            center: anchor,
            radius: 0.28,
            zBase: 0,
            height: 0.40,
            topColor: HomePalette.rugMid,
            sideColor: HomePalette.rug,
            shadeColor: HomePalette.rugDark,
            camera: camera
        )
        IsoPrimitives.drawCylinder(
            canvas: &canvas,
            center: anchor,
            radius: 0.24,
            zBase: 0.38,
            height: 0.03,
            topColor: HomePalette.deepInk,
            sideColor: HomePalette.woodDark,
            shadeColor: HomePalette.deepInk,
            camera: camera
        )
        let base = IsoPrimitives.pixel(anchor, z: 0.40, camera: camera)
        let scale = camera.scale
        let fronds: [(dx: Double, dy: Double, dz: Double, leafLen: Double, leafW: Double)] = [
            (-0.35, -0.45, 0.25, 14.0, 7.0),
            (-0.10, -0.65, 0.35, 16.0, 8.0),
            (0.18, -0.58, 0.30, 15.0, 7.5),
            (0.38, -0.38, 0.20, 13.0, 6.5),
            (-0.42, -0.20, 0.15, 12.0, 6.0),
            (0.32, -0.15, 0.12, 11.0, 5.5),
            (0.00, -0.35, 0.45, 13.0, 6.5),
            (-0.20, -0.52, 0.40, 14.0, 7.0)
        ]
        for frond in fronds {
            let tipX = base.x + Int(frond.dx * 32 * scale)
            let tipY = base.y + Int(frond.dy * 32 * scale) - Int(frond.dz * 32 * scale)
            let midX = (base.x + tipX) / 2
            let midY = (base.y + tipY) / 2
            canvas.line(from: base, to: PixelPoint(x: tipX, y: tipY), color: HomePalette.mossDark, thickness: 2)
            let leafW = max(3, Int(frond.leafW * scale))
            let leafH = max(2, Int(frond.leafW * 0.6 * scale))
            canvas.ellipse(cx: midX, cy: midY, rx: leafW + 1, ry: leafH + 1, color: HomePalette.deepInk.withAlpha(90))
            canvas.ellipse(cx: midX, cy: midY, rx: leafW, ry: leafH, color: HomePalette.mossDark)
            canvas.ellipse(cx: midX - 1, cy: midY - 1, rx: max(2, leafW - 2), ry: max(1, leafH - 1), color: HomePalette.moss)
            canvas.setPixel(x: tipX, y: tipY, color: HomePalette.grass)
        }
        if blooming {
            for offsets in [(-8, -26), (4, -34), (16, -22), (-14, -18)] {
                let x = base.x + Int(Double(offsets.0) * scale)
                let y = base.y + Int(Double(offsets.1) * scale)
                canvas.ellipse(cx: x, cy: y, rx: max(3, Int(4 * scale)), ry: max(3, Int(4 * scale)), color: HomePalette.coral)
                canvas.ellipse(cx: x, cy: y, rx: max(2, Int(3 * scale)), ry: max(2, Int(3 * scale)), color: HomePalette.petal)
                canvas.setPixel(x: x, y: y, color: HomePalette.brass)
                canvas.setPixel(x: x + 1, y: y, color: HomePalette.highlight)
            }
        }
    }

    private static func drawLamp(
        into canvas: inout PixelCanvas,
        anchor: WorldPoint,
        isPaper: Bool,
        isNight: Bool,
        time: Double,
        camera: HomeCamera
    ) {
        IsoPrimitives.drawCylinder(
            canvas: &canvas,
            center: anchor,
            radius: 0.2,
            zBase: 0,
            height: 0.12,
            topColor: HomePalette.brassMid,
            sideColor: HomePalette.brassDark,
            shadeColor: HomePalette.woodDark,
            camera: camera
        )
        let base = IsoPrimitives.pixel(anchor, z: 0.12, camera: camera)
        let top = IsoPrimitives.pixel(anchor, z: 1.5, camera: camera)
        canvas.line(from: base, to: top, color: HomePalette.brassDark, thickness: 2)
        let shadeColor = isPaper ? HomePalette.cream : HomePalette.brass
        let scale = camera.scale
        let shadePoints = [
            PixelPoint(x: top.x - Int(8 * scale), y: top.y - Int(9 * scale)),
            PixelPoint(x: top.x + Int(8 * scale), y: top.y - Int(9 * scale)),
            PixelPoint(x: top.x + Int(13 * scale), y: top.y + Int(4 * scale)),
            PixelPoint(x: top.x - Int(13 * scale), y: top.y + Int(4 * scale))
        ]
        canvas.fillPolygon(shadePoints, color: shadeColor)
        canvas.strokePolygon(shadePoints, color: HomePalette.deepInk)
        let glowAlpha: UInt8 = isNight ? 44 : 22
        let flicker = 1 + sin(time * 3.1) * 0.06
        canvas.ellipse(
            cx: top.x,
            cy: top.y + Int(4 * scale),
            rx: Int(18 * scale * flicker),
            ry: Int(9 * scale * flicker),
            color: HomePalette.lamp.withAlpha(glowAlpha)
        )
        let floorPt = IsoPrimitives.pixel(anchor, z: 0.005, camera: camera)
        canvas.ellipse(
            cx: floorPt.x,
            cy: floorPt.y,
            rx: Int(36 * scale),
            ry: Int(18 * scale),
            color: HomePalette.sunsetAmber.withAlpha(isNight ? 40 : 20)
        )
    }

    private static func drawWindowSeat(
        into canvas: inout PixelCanvas,
        anchor: WorldPoint,
        isCrate: Bool,
        camera: HomeCamera
    ) {
        let width = 1.5
        let depth = 0.9
        let x0 = anchor.x - width / 2
        let y0 = anchor.y - depth / 2
        let wood = isCrate ? HomePalette.woodMid : HomePalette.wood
        let woodDark = isCrate ? HomePalette.woodDark : HomePalette.woodMid
        IsoPrimitives.drawIsoBox(
            canvas: &canvas,
            x: x0,
            y: y0,
            width: width,
            depth: depth,
            zBase: 0,
            height: 0.34,
            colors: IsoBoxColors(top: wood, left: wood, right: woodDark),
            camera: camera
        )
        if isCrate {
            for index in 0..<3 {
                let lineY = y0 + 0.12 + Double(index) * 0.24
                canvas.line(
                    from: IsoPrimitives.pixel(WorldPoint(x: x0, y: lineY), z: 0.1, camera: camera),
                    to: IsoPrimitives.pixel(WorldPoint(x: x0 + width, y: lineY), z: 0.1, camera: camera),
                    color: woodDark
                )
            }
        }
        IsoPrimitives.drawIsoBox(
            canvas: &canvas,
            x: x0 + 0.08,
            y: y0 + 0.08,
            width: width - 0.16,
            depth: depth - 0.16,
            zBase: 0.34,
            height: 0.14,
            colors: IsoBoxColors(top: HomePalette.moss, left: HomePalette.mossDark, right: HomePalette.mossDark),
            camera: camera
        )
        IsoPrimitives.drawIsoBox(
            canvas: &canvas,
            x: x0 + 0.18,
            y: y0 + 0.18,
            width: 0.38,
            depth: 0.32,
            zBase: 0.48,
            height: 0.1,
            colors: IsoBoxColors(top: HomePalette.cream, left: HomePalette.creamShade, right: HomePalette.creamShade),
            camera: camera,
            outlineVisibleEdges: false
        )
    }

    private static func drawHearthPot(
        into canvas: inout PixelCanvas,
        anchor: WorldPoint,
        isFern: Bool,
        camera: HomeCamera
    ) {
        if isFern {
            // 黄铜/红铜水壶 (Copper/brass kettle)
            IsoPrimitives.drawCylinder(
                canvas: &canvas,
                center: anchor,
                radius: 0.22,
                zBase: 0,
                height: 0.26,
                topColor: HomePalette.brassMid,
                sideColor: HomePalette.brassDark,
                shadeColor: HomePalette.woodDark,
                camera: camera
            )
            let top = IsoPrimitives.pixel(anchor, z: 0.26, camera: camera)
            canvas.ellipse(cx: top.x, cy: top.y - 7, rx: 6, ry: 6, color: HomePalette.deepInk)
            canvas.ellipse(cx: top.x, cy: top.y - 7, rx: 4, ry: 4, color: PixelColor.clear)
            canvas.line(from: PixelPoint(x: top.x - 6, y: top.y + 2), to: PixelPoint(x: top.x - 12, y: top.y - 4), color: HomePalette.brassDark, thickness: 2)
            canvas.setPixel(x: top.x, y: top.y + 1, color: HomePalette.highlight)
        } else {
            // 陶质双耳水罐与干燥麦穗芦苇 (Rustic earthenware jug with reeds)
            IsoPrimitives.drawCylinder(
                canvas: &canvas,
                center: anchor,
                radius: 0.20,
                zBase: 0,
                height: 0.36,
                topColor: HomePalette.rugMid,
                sideColor: HomePalette.rug,
                shadeColor: HomePalette.rugDark,
                camera: camera
            )
            let base = IsoPrimitives.pixel(anchor, z: 0.36, camera: camera)
            for offset in [(-0.12, -0.45), (0.04, -0.60), (0.16, -0.42), (-0.06, -0.32)] {
                let endX = base.x + Int(offset.0 * 32 * camera.scale)
                let endY = base.y + Int(offset.1 * 32 * camera.scale)
                canvas.line(from: base, to: PixelPoint(x: endX, y: endY), color: HomePalette.woodMid)
                canvas.fillRect(x: endX - 1, y: endY - 4, width: 3, height: 6, color: HomePalette.brassMid)
            }
        }
    }

    private static func drawWallArt(
        into canvas: inout PixelCanvas,
        placement: HomeWallPlacement,
        isBotanical: Bool,
        camera: HomeCamera
    ) {
        let start = placement.along - placement.width / 2
        let end = placement.along + placement.width / 2
        let zStart = placement.height - placement.heightOnWall / 2
        let zEnd = placement.height + placement.heightOnWall / 2

        IsoPrimitives.fillWallRect(
            canvas: &canvas,
            axis: placement.axis,
            alongStart: start,
            alongEnd: end,
            zStart: zStart,
            zEnd: zEnd,
            color: HomePalette.woodDark,
            camera: camera
        )
        IsoPrimitives.fillWallRect(
            canvas: &canvas,
            axis: placement.axis,
            alongStart: start + 0.08,
            alongEnd: end - 0.08,
            zStart: zStart + 0.08,
            zEnd: zEnd - 0.08,
            color: HomePalette.cream,
            camera: camera
        )
        IsoPrimitives.fillWallRect(
            canvas: &canvas,
            axis: placement.axis,
            alongStart: start + 0.14,
            alongEnd: end - 0.14,
            zStart: zStart + 0.14,
            zEnd: zEnd - 0.14,
            color: isBotanical ? PixelColor(hex: 0xE7E2CE) : PixelColor(hex: 0xEBC9A5),
            camera: camera
        )

        let center = IsoPrimitives.pixel(
            WorldPoint(
                x: placement.axis == .rightWall ? placement.along : 0,
                y: placement.axis == .leftWall ? placement.along : 0
            ),
            z: placement.height,
            camera: camera
        )
        let scale = camera.scale
        if isBotanical {
            canvas.line(
                from: PixelPoint(x: center.x, y: center.y + Int(13 * scale)),
                to: PixelPoint(x: center.x, y: center.y - Int(1 * scale)),
                color: HomePalette.mossDark
            )
            for offset in [(-6, 2), (5, -2), (-4, -8), (6, -10)] {
                let leafX = center.x + Int(Double(offset.0) * scale)
                let leafY = center.y + Int(Double(offset.1) * scale)
                canvas.ellipse(cx: leafX, cy: leafY, rx: max(2, Int(4 * scale)), ry: max(1, Int(2 * scale)), color: HomePalette.moss)
            }
            canvas.ellipse(cx: center.x, cy: center.y + Int(13 * scale), rx: max(3, Int(4 * scale)), ry: max(1, Int(2 * scale)), color: HomePalette.rugMid)
        } else {
            canvas.ellipse(
                cx: center.x,
                cy: center.y + Int(1 * scale),
                rx: Int(9 * scale),
                ry: Int(7 * scale),
                color: HomePalette.coral
            )
            canvas.fillRect(
                x: center.x - Int(11 * scale),
                y: center.y + Int(7 * scale),
                width: Int(22 * scale),
                height: max(1, Int(2 * scale)),
                color: HomePalette.rugMid
            )
            for offset in [-7, -2, 3, 8] {
                canvas.setPixel(
                    x: center.x + Int(Double(offset) * scale),
                    y: center.y - Int(9 * scale),
                    color: HomePalette.cream.withAlpha(180)
                )
            }
        }
        IsoPrimitives.strokeWallRect(
            canvas: &canvas,
            axis: placement.axis,
            alongStart: start,
            alongEnd: end,
            zStart: zStart,
            zEnd: zEnd,
            color: HomePalette.deepInk,
            camera: camera
        )
    }

    private static func drawWallShelf(
        into canvas: inout PixelCanvas,
        placement: HomeWallPlacement,
        isSpice: Bool,
        camera: HomeCamera
    ) {
        let start = placement.along - placement.width / 2
        let end = placement.along + placement.width / 2
        let zBase = placement.height - 0.05

        IsoPrimitives.fillWallRect(
            canvas: &canvas,
            axis: placement.axis,
            alongStart: start,
            alongEnd: end,
            zStart: zBase,
            zEnd: zBase + 0.1,
            color: HomePalette.wood,
            camera: camera
        )
        IsoPrimitives.strokeWallRect(
            canvas: &canvas,
            axis: placement.axis,
            alongStart: start,
            alongEnd: end,
            zStart: zBase,
            zEnd: zBase + 0.1,
            color: HomePalette.deepInk,
            camera: camera
        )
        for bracket in [start + 0.12, end - 0.2] {
            IsoPrimitives.fillWallRect(
                canvas: &canvas,
                axis: placement.axis,
                alongStart: bracket,
                alongEnd: bracket + 0.08,
                zStart: zBase - 0.18,
                zEnd: zBase,
                color: HomePalette.woodDark,
                camera: camera
            )
        }

        let colors = isSpice
            ? [HomePalette.brassMid, PixelColor(hex: 0x8FA86A), HomePalette.coral]
            : [HomePalette.rugMid, HomePalette.mossDark, HomePalette.brassMid]
        let itemCount = placement.width >= 1.3 ? 4 : 3
        let itemSpacing = (placement.width - 0.2) / Double(itemCount)
        for index in 0..<itemCount {
            let along = start + 0.1 + Double(index) * itemSpacing
            IsoPrimitives.fillWallRect(
                canvas: &canvas,
                axis: placement.axis,
                alongStart: along,
                alongEnd: along + 0.1,
                zStart: zBase + 0.1,
                zEnd: zBase + 0.28 + Double(index % 2) * 0.06,
                color: colors[index % colors.count],
                camera: camera
            )
        }
        if !isSpice {
            let along = end - 0.28
            let candlePosition = IsoPrimitives.pixel(
                WorldPoint(
                    x: placement.axis == .rightWall ? along : 0,
                    y: placement.axis == .leftWall ? along : 0
                ),
                z: zBase + 0.16,
                camera: camera
            )
            canvas.fillRect(x: candlePosition.x - 1, y: candlePosition.y - 3, width: 2, height: 3, color: HomePalette.cream)
            canvas.setPixel(x: candlePosition.x, y: candlePosition.y - 4, color: HomePalette.fire)
        }
    }

    private static func drawWallClock(
        into canvas: inout PixelCanvas,
        placement: HomeWallPlacement,
        isSquare: Bool,
        camera: HomeCamera
    ) {
        let center = IsoPrimitives.pixel(
            WorldPoint(
                x: placement.axis == .rightWall ? placement.along : 0,
                y: placement.axis == .leftWall ? placement.along : 0
            ),
            z: placement.height,
            camera: camera
        )
        let scale = camera.scale
        let rx = Int(9 * scale)
        let ry = Int(13 * scale)
        if isSquare {
            canvas.fillRect(x: center.x - rx - 1, y: center.y - ry - 1, width: rx * 2 + 2, height: ry * 2 + 2, color: HomePalette.woodDark)
            canvas.fillRect(x: center.x - rx, y: center.y - ry, width: rx * 2, height: ry * 2, color: HomePalette.wood)
            canvas.fillRect(x: center.x - rx + 3, y: center.y - ry + 3, width: rx * 2 - 6, height: ry * 2 - 6, color: HomePalette.cream)
        } else {
            canvas.ellipse(cx: center.x, cy: center.y, rx: rx + 1, ry: ry + 1, color: HomePalette.woodDark)
            canvas.ellipse(cx: center.x, cy: center.y, rx: rx, ry: ry, color: HomePalette.wood)
            canvas.ellipse(cx: center.x, cy: center.y, rx: rx - 2, ry: ry - 2, color: HomePalette.cream)
        }
        canvas.line(
            from: PixelPoint(x: center.x, y: center.y),
            to: PixelPoint(x: center.x, y: center.y - Int(7 * scale)),
            color: HomePalette.ink
        )
        canvas.line(
            from: PixelPoint(x: center.x, y: center.y),
            to: PixelPoint(x: center.x + Int(5 * scale), y: center.y + Int(2 * scale)),
            color: HomePalette.ink
        )
        canvas.setPixel(x: center.x, y: center.y, color: HomePalette.brassDark)
        for angle in stride(from: 0.0, to: Double.pi * 2, by: Double.pi / 6) {
            let x = center.x + Int(cos(angle) * Double(rx - 4))
            let y = center.y + Int(sin(angle) * Double(ry - 4))
            canvas.setPixel(x: x, y: y, color: HomePalette.ink.withAlpha(120))
        }
    }
}
