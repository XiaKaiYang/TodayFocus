import AppKit
import SceneKit

/// 23 个美术族的参数化建模器。
///
/// 每个函数签名都是 `(宽, 高, 深, seed, 皮肤)`，返回一个**已经站在地面上的**节点：
/// x/z 居中、y 从 0 长到 `height`。挂墙件的上移由 `node(for:tint:)` 统一做，
/// 这里不关心自己最后挂在哪面墙上。
///
/// 尺寸一律从参数来，绝不写死 —— 所以「单人床」和「双人床」是同一个函数，
/// 「床头柜」和「双门衣柜」也是同一个函数。写死的只有**比例**和**结构**。
extension RoomFurnitureArt {

    // MARK: - 床

    static func makeBed(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let wood = material(s.body, roughness: 0.6)
        let cloth = material(s.panel, roughness: 0.95)
        let accent = material(s.accent, roughness: 0.95)
        let sheet = material(NSColor(srgbRed: 0.93, green: 0.92, blue: 0.89, alpha: 1), roughness: 0.96)

        // MDS 里有 6cm 厚的床垫、18cm 高的地台床 —— 太薄就别硬塞弹簧床垫的结构。
        guard h > 0.16 else {
            let slab = box(w, h, d, cloth, chamfer: 0.02)
            at(slab, 0, h / 2, 0)
            node.addChildNode(slab)
            let seam = box(w * 0.88, max(h * 0.4, 0.004), d * 0.05, accent)
            at(seam, 0, h * 0.7, d * 0.2)
            node.addChildNode(seam)
            return node
        }

        // 上下铺：高度够就分两层。
        let bunk = h > 1.25 && w > 0.85
        let deckY = bunk ? h * 0.46 : 0
        let deckH = min(0.22, h * 0.24)
        let frame = box(w, deckH, d, wood)
        at(frame, 0, deckY + deckH / 2, 0)
        node.addChildNode(frame)

        if bunk {
            for sx in [-1.0, 1.0] {
                for sz in [-1.0, 1.0] {
                    let post = box(0.07, h, 0.07, wood)
                    at(post, CGFloat(sx) * (w / 2 - 0.05), h / 2, CGFloat(sz) * (d / 2 - 0.05))
                    node.addChildNode(post)
                }
            }
            // 上层护栏：只做靠里那一面，不然从镜头看会把床垫全挡住。
            let rail = box(w, 0.06, 0.04, wood)
            at(rail, 0, h - 0.06, -d / 2 + 0.06)
            node.addChildNode(rail)
            let lower = box(w * 0.94, deckH * 0.7, d * 0.94, sheet, chamfer: 0.02)
            at(lower, 0, deckH * 0.75, 0)
            node.addChildNode(lower)
        }

        let room = max(h - deckY - deckH, 0.05)
        let mattressH = max(0.06, min(h * 0.18, room * 0.45))
        let mattress = box(w * 0.95, mattressH, d * 0.95, sheet, chamfer: 0.03)
        at(mattress, 0, deckY + deckH + mattressH / 2, 0)
        node.addChildNode(mattress)

        // 被子：盖住靠脚那一段，颜色随机，74 张床才不会长得一样。
        let duvet = box(w * 0.99, mattressH * 0.8, d * 0.56, cloth, chamfer: 0.02)
        at(duvet, 0, deckY + deckH + mattressH * 0.78, d * 0.17)
        node.addChildNode(duvet)

        let fold = box(w * 0.99, mattressH * 0.22, 0.04, accent)
        at(fold, 0, deckY + deckH + mattressH * 1.02, d * 0.17 - d * 0.28)
        node.addChildNode(fold)

        let pillows = w > 1.4 ? 2 : 1
        let pillowW = max(0.12, (w * 0.86) / CGFloat(pillows) - 0.06)
        for index in 0..<pillows {
            let px = (CGFloat(index) - CGFloat(pillows - 1) / 2) * (pillowW + 0.06)
            let pillow = box(pillowW, mattressH * 0.62, d * 0.15, sheet, chamfer: 0.035)
            at(pillow, px, deckY + deckH + mattressH * 1.18, -d * 0.33)
            node.addChildNode(pillow)
        }

        if !bunk {
            let headH = max(0.16, min(h * 0.92, 1.05))
            let head = box(w, headH, 0.07, wood)
            at(head, 0, headH / 2, -d / 2 + 0.035)
            node.addChildNode(head)
        }
        return node
    }

    // MARK: - 椅 · 沙发

    static func makeSeating(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let frameMat = material(s.body, roughness: 0.62)
        let padMat = material(s.panel, roughness: 0.94)
        let metalMat = material(s.metal, roughness: 0.32, metalness: 0.8)
        let legT = min(0.06, max(0.018, min(w, d) * 0.09))

        let seatH = min(max(h * 0.42, 0.1), max(h - 0.02, 0.1))

        if w >= 1.2 {
            // 沙发 / 长凳：整体一个软包 + 靠背 + 扶手。
            let baseH = min(seatH * 0.9, max(h * 0.38, 0.1))
            let base = box(w, baseH, d, padMat, chamfer: 0.05)
            at(base, 0, baseH / 2, 0)
            node.addChildNode(base)

            let backH = max(h - baseH, 0.1)
            let backT = max(0.1, min(d * 0.24, 0.24))
            let back = box(w, backH, backT, padMat, chamfer: 0.05)
            at(back, 0, baseH + backH / 2, -d / 2 + backT / 2)
            node.addChildNode(back)

            let armW = min(0.18, w * 0.1)
            for sx in [-1.0, 1.0] {
                let arm = box(armW, baseH * 0.95, d, padMat, chamfer: 0.04)
                at(arm, CGFloat(sx) * (w / 2 - armW / 2), baseH * 0.62, 0)
                node.addChildNode(arm)
            }

            // 靠背分格：一条细缝就能把"一整块"变成"三个坐位"。
            let bays = max(2, Int(w / 0.7))
            for index in 1..<bays {
                let x = -w / 2 + w * CGFloat(index) / CGFloat(bays)
                let seam = box(0.012, backH * 0.8, backT * 0.4, material(s.body, roughness: 0.9))
                at(seam, x, baseH + backH * 0.5, -d / 2 + backT * 0.75)
                node.addChildNode(seam)
            }

            if h > 0.75 {
                legs(into: node, width: w, depth: d, height: 0.06, thickness: 0.04, material: metalMat, inset: 0.08)
            }
            return node
        }

        // 单椅：座面 + 靠背 + 四腿。
        let seat = box(w, max(0.05, h * 0.09), d, padMat, chamfer: 0.03)
        at(seat, 0, seatH, 0)
        node.addChildNode(seat)

        let legH = max(seatH - h * 0.05, 0.03)
        legs(into: node, width: w, depth: d, height: legH, thickness: legT, material: metalMat, inset: legT * 1.2)

        let backH = max(h - seatH, 0.07)
        let backT = max(0.04, min(d * 0.16, 0.1))
        let back = box(w * 0.94, backH, backT, padMat, chamfer: 0.03)
        at(back, 0, seatH + backH / 2, -d / 2 + backT / 2)
        node.addChildNode(back)

        let spine = box(max(0.025, w * 0.07), backH * 0.9, 0.025, frameMat)
        at(spine, 0, seatH + backH * 0.45, -d / 2 + backT + 0.015)
        node.addChildNode(spine)
        return node
    }

    // MARK: - 桌

    static func makeTable(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let topMat = material(s.body, roughness: 0.55)
        let legMat = material(s.metal, roughness: 0.4, metalness: 0.55)
        let topT = min(max(h * 0.09, 0.025), 0.09)
        let legH = max(h - topT, 0.02)
        let round = abs(w - d) < max(0.1, min(w, d) * 0.15) && w < 1.8

        if round {
            let top = cylinder(w / 2, topT, topMat)
            at(top, 0, legH + topT / 2, 0)
            node.addChildNode(top)

            let column = cylinder(max(min(w * 0.08, 0.09), 0.02), legH, legMat)
            at(column, 0, legH / 2, 0)
            node.addChildNode(column)

            let foot = cylinder(max(w * 0.24, 0.06), min(0.035, legH * 0.3), legMat)
            at(foot, 0, min(0.035, legH * 0.3) / 2, 0)
            node.addChildNode(foot)
            return node
        }

        let top = box(w, topT, d, topMat, chamfer: 0.006)
        at(top, 0, legH + topT / 2, 0)
        node.addChildNode(top)

        let legT = min(0.07, max(0.018, min(w, d) * 0.07))
        legs(
            into: node,
            width: w,
            depth: d,
            height: legH,
            thickness: legT,
            material: legMat,
            inset: legT * 0.9,
            round: h < 0.6
        )

        // 书桌 / 边桌：加一个抽屉，比光秃秃一块板有信息量。
        if h > 0.62, w > 0.8, unit(seed, 11) > 0.4 {
            let drawerW = w * 0.4
            let drawerH = max(0.05, legH * 0.16)
            let drawer = box(drawerW, drawerH, d * 0.7, material(s.panel, roughness: 0.72), chamfer: 0.008)
            at(drawer, w / 2 - drawerW / 2 - 0.05, legH - drawerH / 2 - 0.02, 0)
            node.addChildNode(drawer)
            handle(
                into: node,
                at: SCNVector3(w / 2 - drawerW / 2 - 0.05, legH - drawerH / 2 - 0.02, d * 0.35 + 0.012),
                vertical: false,
                material: material(s.metal, roughness: 0.3, metalness: 0.85)
            )
        }
        return node
    }

    // MARK: - 柜 · 衣柜

    static func makeCasework(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let bodyMat = material(s.body, roughness: 0.58)
        let frontMat = material(s.body.withAlphaComponent(1), roughness: 0.7)
        let handleMat = material(s.metal, roughness: 0.28, metalness: 0.88)
        let plinthH = min(0.08, h * 0.06)
        let innerH = h - plinthH

        let carcass = box(w, innerH, d, bodyMat, chamfer: 0.008)
        at(carcass, 0, plinthH + innerH / 2, 0)
        node.addChildNode(carcass)

        if plinthH > 0.012 {
            let plinth = box(w * 0.9, plinthH, d * 0.86, material(s.metal, roughness: 0.8))
            at(plinth, 0, plinthH / 2, 0)
            node.addChildNode(plinth)
        }

        if innerH > 0.9 {
            // 衣柜 / 高柜：双开门。
            let gap: CGFloat = 0.01
            for sx in [-1.0, 1.0] {
                let doorW = max(w / 2 - gap * 1.5, 0.05)
                let door = box(doorW, innerH * 0.95, 0.018, frontMat, chamfer: 0.004)
                at(door, CGFloat(sx) * (w / 4 + gap / 2), plinthH + innerH * 0.5, d / 2 + 0.004)
                node.addChildNode(door)
                handle(
                    into: node,
                    at: SCNVector3(CGFloat(sx) * (gap + 0.05), plinthH + innerH * 0.55, d / 2 + 0.026),
                    vertical: true,
                    material: handleMat
                )
            }
        } else {
            // 矮柜 / 床头柜：抽屉，2~3 层。
            let rows = max(1, min(3, Int(innerH / 0.2)))
            let rowH = innerH / CGFloat(rows)
            for index in 0..<rows {
                let y = plinthH + rowH * (CGFloat(index) + 0.5)
                let drawer = box(w * 0.92, rowH * 0.82, 0.018, frontMat, chamfer: 0.004)
                at(drawer, 0, y, d / 2 + 0.004)
                node.addChildNode(drawer)
                handle(
                    into: node,
                    at: SCNVector3(0, y, d / 2 + 0.026),
                    vertical: false,
                    material: handleMat
                )
            }
        }

        if h > 0.45 {
            let top = box(w * 1.02, 0.025, d * 1.02, material(s.accent, roughness: 0.5), chamfer: 0.004)
            at(top, 0, h - 0.012, 0)
            node.addChildNode(top)
        }
        return node
    }

    // MARK: - 架 · 置物

    static func makeShelving(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let frameMat = material(s.body, roughness: 0.62)
        let boardMat = material(s.body.withAlphaComponent(1), roughness: 0.72)
        let panelT = min(0.035, max(0.012, min(w, d) * 0.06))

        // 两侧立板
        for sx in [-1.0, 1.0] {
            let side = box(panelT, h, d, frameMat)
            at(side, CGFloat(sx) * (w / 2 - panelT / 2), h / 2, 0)
            node.addChildNode(side)
        }
        // 背板
        let back = box(w, h, panelT * 0.6, material(s.body, roughness: 0.85))
        at(back, 0, h / 2, -d / 2 + panelT * 0.3)
        node.addChildNode(back)

        let bays = max(2, min(6, Int(h / 0.38)))
        let bayH = (h - panelT) / CGFloat(bays)
        for index in 0...bays {
            let y = min(panelT / 2 + bayH * CGFloat(index), h - panelT / 2)
            let shelf = box(w - panelT * 2, panelT, d * 0.98, boardMat)
            at(shelf, 0, y, 0)
            node.addChildNode(shelf)

            // 每层塞几本书 / 一个摆件，高度和颜色都随 seed 变。
            guard index < bays, bayH > 0.12 else { continue }
            var cursor = -w / 2 + panelT + 0.02
            let limit = w / 2 - panelT - 0.02
            var slot = 0
            while cursor < limit - 0.03, slot < 9 {
                if unit(seed, UInt32(100 + index * 10 + slot)) > 0.42 {
                    let bookW = min(CGFloat(span(0.03, 0.06, seed, UInt32(300 + index * 10 + slot))), limit - cursor)
                    let bookH = bayH * CGFloat(span(0.55, 0.86, seed, UInt32(400 + index * 10 + slot)))
                    let bookMat = material(
                        pick(Fabric.all, seed, UInt32(500 + index * 10 + slot)),
                        roughness: 0.9
                    )
                    let book = box(bookW, bookH, d * 0.62, bookMat, chamfer: 0.002)
                    at(book, cursor + bookW / 2, y + panelT / 2 + bookH / 2, 0.01)
                    node.addChildNode(book)
                    cursor += bookW + 0.006
                } else {
                    cursor += 0.04
                }
                slot += 1
            }
        }
        return node
    }

    // MARK: - 屏幕 · 电视

    static func makeScreen(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let bezelMat = material(s.metal, roughness: 0.45, metalness: 0.5)
        let glassMat = emissive(s.glow, intensity: 0.32)
        let bezelT = min(0.05, max(0.012, min(w, h) * 0.05))
        let panelT = min(d * 0.55, 0.07)

        // 竖屏（h > w）是画框幕 / 灯箱，横屏才是电视。
        let panel = box(w, h * 0.94, panelT, bezelMat, chamfer: 0.008)
        at(panel, 0, h * 0.53, 0)
        node.addChildNode(panel)

        let glass = box(w - bezelT * 2, h * 0.94 - bezelT * 2, 0.004, glassMat)
        at(glass, 0, h * 0.53, panelT / 2 + 0.003)
        node.addChildNode(glass)

        if d > 0.14, h < 1.4 {
            // 落地电视：底座 + 短颈。
            let neck = box(0.06, h * 0.12, 0.05, bezelMat)
            at(neck, 0, h * 0.06, 0)
            node.addChildNode(neck)
            let foot = box(min(w * 0.5, 0.6), 0.025, min(d * 0.8, 0.28), bezelMat)
            at(foot, 0, 0.012, 0)
            node.addChildNode(foot)
        }
        return node
    }

    // MARK: - 电脑 · 外设

    static func makeComputer(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let shellMat = material(s.metal, roughness: 0.5, metalness: 0.35)
        let darkMat = material(Metal.graphite, roughness: 0.6)
        let screenMat = emissive(s.glow == Glow.screen ? Glow.screen : s.glow, intensity: 0.28)
        let keyMat = material(Metal.graphite.withAlphaComponent(1), roughness: 0.8)

        // 机箱：又高又窄。
        if h > 0.85, w < 0.5 {
            let caseNode = box(w, h, d, shellMat, chamfer: 0.01)
            at(caseNode, 0, h / 2, 0)
            node.addChildNode(caseNode)
            let face = box(w * 0.9, h * 0.9, 0.008, darkMat)
            at(face, 0, h / 2, d / 2 + 0.005)
            node.addChildNode(face)
            let glow = box(w * 0.5, h * 0.02, 0.004, emissive(s.accent, intensity: 0.7))
            at(glow, 0, h * 0.72, d / 2 + 0.011)
            node.addChildNode(glow)
            return node
        }

        // 键盘：又宽又扁。
        if w > 0.55, h < 0.12 {
            let base = box(w, max(h, 0.012), d, shellMat, chamfer: 0.004)
            at(base, 0, max(h, 0.012) / 2, 0)
            node.addChildNode(base)
            let columns = max(6, min(16, Int(w / 0.03)))
            let rows = max(2, min(5, Int(d / 0.03)))
            for row in 0..<rows {
                for column in 0..<columns {
                    let keyW = (w * 0.92) / CGFloat(columns) * 0.86
                    let keyD = (d * 0.9) / CGFloat(rows) * 0.84
                    let key = box(keyW, 0.006, keyD, keyMat, chamfer: 0.001)
                    at(
                        key,
                        -w * 0.46 + (w * 0.92) * (CGFloat(column) + 0.5) / CGFloat(columns),
                        max(h, 0.012) + 0.002,
                        -d * 0.45 + (d * 0.9) * (CGFloat(row) + 0.5) / CGFloat(rows)
                    )
                    node.addChildNode(key)
                }
            }
            return node
        }

        // 鼠标 / 小外设：一个圆润的包。
        if w < 0.2, d < 0.2 {
            let shell = box(w, h, d, shellMat, chamfer: min(h, w) * 0.35)
            at(shell, 0, h / 2, 0)
            node.addChildNode(shell)
            let line = box(w * 0.3, 0.004, d * 0.6, darkMat)
            at(line, 0, h + 0.001, 0)
            node.addChildNode(line)
            return node
        }

        // 显示器：屏 + 颈 + 底座。
        if h > 0.3, w > 0.35 {
            let panelH = h * 0.82
            let panel = box(w, panelH, max(d * 0.4, 0.02), shellMat, chamfer: 0.008)
            at(panel, 0, h - panelH / 2, 0)
            node.addChildNode(panel)
            let face = box(w * 0.94, panelH * 0.92, 0.004, screenMat)
            at(face, 0, h - panelH / 2, max(d * 0.4, 0.02) / 2 + 0.003)
            node.addChildNode(face)
            let neck = box(max(w * 0.09, 0.03), h * 0.2, max(d * 0.25, 0.02), shellMat)
            at(neck, 0, h * 0.11, -0.01)
            node.addChildNode(neck)
            let foot = box(w * 0.42, 0.018, max(d * 0.6, 0.06), shellMat, chamfer: 0.006)
            at(foot, 0, 0.009, 0)
            node.addChildNode(foot)
            return node
        }

        // 笔记本：底座 + 掀起的屏幕。
        let lidH = h * 0.86
        let base = box(w, max(h * 0.06, 0.012), d, shellMat, chamfer: 0.006)
        at(base, 0, max(h * 0.03, 0.006), 0)
        node.addChildNode(base)

        let keys = box(w * 0.86, 0.005, d * 0.5, keyMat)
        at(keys, 0, max(h * 0.06, 0.012) + 0.003, -d * 0.06)
        node.addChildNode(keys)

        let lid = SCNNode()
        let lidBody = box(w, lidH, 0.012, shellMat, chamfer: 0.004)
        at(lidBody, 0, lidH / 2, 0)
        lid.addChildNode(lidBody)
        let lidFace = box(w * 0.92, lidH * 0.9, 0.004, screenMat)
        at(lidFace, 0, lidH / 2, 0.008)
        lid.addChildNode(lidFace)
        lid.position = SCNVector3(0, max(h * 0.06, 0.012), -d / 2 + 0.01)
        lid.eulerAngles = SCNVector3(CGFloat(-14 * Double.pi / 180), 0, 0)
        node.addChildNode(lid)
        return node
    }

    // MARK: - 灯具

    static func makeLight(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin, hangs: Bool) -> SCNNode {
        let node = SCNNode()
        let metalMat = material(s.metal, roughness: 0.3, metalness: 0.85)
        let shadeMat = emissive(s.glow, intensity: 0.62)
        let shadeR = max(min(w, d) / 2, 0.03)

        if hangs {
            // 吊灯 / 壁灯：一根杆 + 一个罩。
            let drop = min(h * 0.55, 0.7)
            let rod = cylinder(0.008, drop, metalMat)
            at(rod, 0, h - drop / 2, 0)
            node.addChildNode(rod)
            let shade = cone(shadeR, min(h * 0.32, 0.26), shadeMat)
            at(shade, 0, h - drop - min(h * 0.32, 0.26) / 2, 0)
            node.addChildNode(shade)
            return node
        }

        if h > 1.1 {
            // 落地灯：底盘 + 细杆 + 灯罩。
            let baseR = max(min(w, d) * 0.3, 0.06)
            let base = cylinder(baseR, 0.035, metalMat)
            at(base, 0, 0.018, 0)
            node.addChildNode(base)

            let poleH = h * 0.72
            let pole = cylinder(0.012, poleH, metalMat)
            at(pole, 0, poleH / 2 + 0.03, 0)
            node.addChildNode(pole)

            let shadeH = max(h * 0.2, 0.1)
            let shade = cone(shadeR, shadeH, shadeMat)
            at(shade, 0, poleH + shadeH / 2 + 0.03, 0)
            node.addChildNode(shade)
            return node
        }

        if h < 0.22 {
            // 小夜灯 / 灯带：一整条发光体。
            let strip = box(w, max(h, 0.012), max(d * 0.3, 0.012), shadeMat, chamfer: 0.004)
            at(strip, 0, max(h, 0.012) / 2, 0)
            node.addChildNode(strip)
            return node
        }

        // 台灯：底座 + 短杆 + 罩。
        let base = cylinder(max(shadeR * 0.7, 0.04), min(0.03, h * 0.1), metalMat)
        at(base, 0, min(0.03, h * 0.1) / 2, 0)
        node.addChildNode(base)

        let poleH = h * 0.45
        let pole = cylinder(0.01, poleH, metalMat)
        at(pole, 0, poleH / 2 + 0.02, 0)
        node.addChildNode(pole)

        let shadeH = max(h * 0.45, 0.08)
        let shade = cone(shadeR, shadeH, shadeMat)
        at(shade, 0, h - shadeH / 2, 0)
        node.addChildNode(shade)
        return node
    }

    // MARK: - 植物

    static func makeFlora(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let potMat = material(s.accent == s.panel ? Metal.copper : s.accent, roughness: 0.75)
        let soilMat = material(NSColor(srgbRed: 0.24, green: 0.19, blue: 0.15, alpha: 1), roughness: 1)
        let leafMat = material(
            NSColor(srgbRed: 0.26, green: 0.42, blue: 0.28, alpha: 1).blended(withFraction: 0.45, of: Fabric.sage)
                ?? Fabric.sage,
            roughness: 0.9
        )

        let potH = min(h * 0.3, max(0.06, h * 0.24))
        let potR = max(min(w, d) * 0.32, 0.03)
        let pot = cone(potR, potH, potMat)
        at(pot, 0, potH / 2, 0)
        node.addChildNode(pot)

        let soil = cylinder(potR * 0.86, max(potH * 0.12, 0.006), soilMat)
        at(soil, 0, potH - max(potH * 0.06, 0.003), 0)
        node.addChildNode(soil)

        let trunkH = max(h - potH, 0.02)
        if trunkH > 0.25 {
            let trunk = cylinder(max(potR * 0.12, 0.008), trunkH * 0.8, material(Wood.walnut, roughness: 0.9))
            at(trunk, 0, potH + trunkH * 0.4, 0)
            node.addChildNode(trunk)
        }

        // 叶团：3~6 个球，位置和大小都按 seed 散开。
        let clusters = 3 + Int(hash(seed, 7) % 4)
        let canopyBase = potH + trunkH * (h > 1.2 ? 0.45 : 0.25)
        let canopyH = max(h - canopyBase, 0.05)
        for index in 0..<clusters {
            let angle = Double(index) / Double(clusters) * 2 * Double.pi + unit(seed, UInt32(20 + index)) * 0.9
            let radius = potR * CGFloat(span(0.35, 1.0, seed, UInt32(40 + index)))
            let size = canopyH * CGFloat(span(0.22, 0.42, seed, UInt32(60 + index)))
            let blob = sphere(max(size, 0.02), leafMat)
            at(
                blob,
                CGFloat(cos(angle)) * radius,
                canopyBase + canopyH * CGFloat(span(0.25, 0.9, seed, UInt32(80 + index))),
                CGFloat(sin(angle)) * radius
            )
            node.addChildNode(blob)
        }
        return node
    }

    // MARK: - 地毯 · 织物

    static func makeTextile(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let clothMat = material(s.panel, roughness: 0.98)
        let trimMat = material(s.accent, roughness: 0.98)

        // 地毯：又薄又大。
        if h < 0.14, w > 0.35, d > 0.35 {
            let slab = box(w, max(h, 0.012), d, clothMat, chamfer: 0.004)
            at(slab, 0, max(h, 0.012) / 2, 0)
            node.addChildNode(slab)

            let border = box(w * 0.88, 0.003, d * 0.86, trimMat)
            at(border, 0, max(h, 0.012) + 0.001, 0)
            node.addChildNode(border)

            // 两道条纹，让地毯有方向感。
            for index in 0..<2 {
                let stripe = box(w * CGFloat(span(0.2, 0.45, seed, UInt32(9 + index))), 0.004, d * 0.06, clothMat)
                at(
                    stripe,
                    CGFloat(span(-0.2, 0.2, seed, UInt32(13 + index))) * w,
                    max(h, 0.012) + 0.002,
                    CGFloat(index == 0 ? -0.16 : 0.16) * d
                )
                node.addChildNode(stripe)
            }
            return node
        }

        // 窗帘：竖向褶皱。
        if h > 1.0, d < 0.3 {
            let pleats = max(3, min(9, Int(w / 0.16)))
            for index in 0..<pleats {
                let pleatW = w / CGFloat(pleats) * 0.94
                let pleat = box(pleatW, h * 0.96, max(d, 0.03), clothMat, chamfer: 0.006)
                at(
                    pleat,
                    -w / 2 + w * (CGFloat(index) + 0.5) / CGFloat(pleats),
                    h * 0.5,
                    CGFloat(span(-0.02, 0.02, seed, UInt32(30 + index)))
                )
                node.addChildNode(pleat)
            }
            let rod = cylinder(0.012, w * 1.02, material(s.metal, roughness: 0.3, metalness: 0.85))
            rod.eulerAngles = SCNVector3(0, 0, CGFloat(Double.pi / 2))
            at(rod, 0, h * 0.99, 0)
            node.addChildNode(rod)
            return node
        }

        // 抱枕 / 靠垫：一个圆角包。
        let cushion = box(w, max(h, 0.05), d, clothMat, chamfer: min(w, min(h, d)) * 0.28)
        at(cushion, 0, max(h, 0.05) / 2, 0)
        node.addChildNode(cushion)
        let seam = box(w * 0.7, max(h, 0.05) * 0.06, d * 0.7, trimMat)
        at(seam, 0, max(h, 0.05) * 0.92, 0)
        node.addChildNode(seam)
        return node
    }

    // MARK: - 墙面装饰

    static func makeWallDecor(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let frameMat = material(s.body, roughness: 0.55)
        let artMat = material(s.accent, roughness: 0.96)
        let matMat = material(NSColor(srgbRed: 0.94, green: 0.93, blue: 0.90, alpha: 1), roughness: 0.95)
        let depth = max(min(d, 0.09), 0.02)

        // 镜子：高瘦 + 高金属度。
        if h > 1.1, w < 1.0 {
            let frame = box(w, h, depth, frameMat, chamfer: 0.01)
            at(frame, 0, 0, depth / 2)
            node.addChildNode(frame)
            let mirrorMat = material(Metal.steel, roughness: 0.06, metalness: 0.95)
            let glass = box(w * 0.86, h * 0.9, 0.004, mirrorMat)
            at(glass, 0, 0, depth + 0.002)
            node.addChildNode(glass)
            return node
        }

        let frame = box(w, h, depth, frameMat, chamfer: 0.006)
        at(frame, 0, 0, depth / 2)
        node.addChildNode(frame)

        let border = min(w, h) * 0.09
        let art = box(max(w - border * 2, 0.02), max(h - border * 2, 0.02), 0.006, artMat)
        at(art, 0, 0, depth + 0.003)
        node.addChildNode(art)

        // 一半的挂画加一圈卡纸 + 一道色块，看起来像"画"而不是"色板"。
        if unit(seed, 3) > 0.5, h > 0.3 {
            let mat = box(w * 0.72, h * 0.72, 0.003, matMat)
            at(mat, 0, 0, depth + 0.007)
            node.addChildNode(mat)
            let stroke = box(w * 0.62, h * 0.14, 0.003, material(s.panel, roughness: 0.95))
            at(stroke, 0, -h * 0.08, depth + 0.01)
            node.addChildNode(stroke)
        } else if unit(seed, 4) > 0.5, h > 0.3 {
            let stripe = box(w * 0.8, h * 0.1, 0.003, material(s.panel, roughness: 0.95))
            at(stripe, 0, h * 0.18, depth + 0.007)
            node.addChildNode(stripe)
        }
        return node
    }

    // MARK: - 卫浴

    static func makeSanitary(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let ceramic = material(NSColor(srgbRed: 0.95, green: 0.95, blue: 0.94, alpha: 1), roughness: 0.18)
        let metalMat = material(s.metal, roughness: 0.15, metalness: 0.95)

        // 浴缸：宽而矮，四周有沿。
        if h < 0.8, w > 1.1, d > 0.55 {
            let rimT = min(0.07, min(w, d) * 0.09)
            let floorSlab = box(w, max(h * 0.16, 0.04), d, ceramic, chamfer: 0.02)
            at(floorSlab, 0, max(h * 0.16, 0.04) / 2, 0)
            node.addChildNode(floorSlab)

            for (sx, sz, sw, sd) in [
                (CGFloat(0), CGFloat(-1), w, rimT),
                (CGFloat(0), CGFloat(1), w, rimT),
                (CGFloat(-1), CGFloat(0), rimT, d),
                (CGFloat(1), CGFloat(0), rimT, d)
            ] {
                let wall = box(sw, h, sd, ceramic, chamfer: 0.02)
                at(
                    wall,
                    sx * (w / 2 - sw / 2),
                    h / 2,
                    sz * (d / 2 - sd / 2)
                )
                node.addChildNode(wall)
            }
            let spout = cylinder(0.014, h * 0.5, metalMat)
            at(spout, w * 0.4, h + h * 0.25, 0)
            node.addChildNode(spout)
            return node
        }

        // 淋浴：底盘 + 一块玻璃。
        if h > 1.6 {
            let tray = box(w, 0.05, d, ceramic, chamfer: 0.01)
            at(tray, 0, 0.025, 0)
            node.addChildNode(tray)
            let glass = box(w * 0.9, h * 0.9, 0.008, material(NSColor(srgbRed: 0.8, green: 0.9, blue: 0.92, alpha: 0.35), roughness: 0.05))
            at(glass, 0, h * 0.48, -d / 2 + 0.02)
            node.addChildNode(glass)
            let head = cylinder(max(w * 0.12, 0.04), 0.02, metalMat)
            at(head, 0, h * 0.94, -d * 0.3)
            node.addChildNode(head)
            return node
        }

        // 马桶：矮胖 + 一个水箱。
        if h < 0.95, d > w * 0.9 {
            let bowl = box(w, h * 0.55, d * 0.7, ceramic, chamfer: min(w, d) * 0.18)
            at(bowl, 0, h * 0.3, d * 0.1)
            node.addChildNode(bowl)
            let tank = box(w * 0.92, h * 0.5, d * 0.26, ceramic, chamfer: 0.02)
            at(tank, 0, h * 0.72, -d * 0.32)
            node.addChildNode(tank)
            let lid = box(w * 0.94, 0.02, d * 0.28, ceramic, chamfer: 0.008)
            at(lid, 0, h * 0.98, -d * 0.32)
            node.addChildNode(lid)
            return node
        }

        // 洗手台：盆 + 龙头 + 立柜。
        let cabinetH = min(h * 0.6, 0.8)
        let cabinet = box(w, cabinetH, d, material(s.body, roughness: 0.6), chamfer: 0.01)
        at(cabinet, 0, cabinetH / 2, 0)
        node.addChildNode(cabinet)

        let basin = box(w * 1.02, max(h - cabinetH, 0.04), d * 1.02, ceramic, chamfer: min(w, d) * 0.12)
        at(basin, 0, cabinetH + max(h - cabinetH, 0.04) / 2, 0)
        node.addChildNode(basin)

        let faucet = cylinder(0.012, max(h * 0.22, 0.06), metalMat)
        at(faucet, 0, cabinetH + h * 0.14, -d * 0.3)
        node.addChildNode(faucet)
        return node
    }

    // MARK: - 厨房

    static func makeKitchen(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let bodyMat = material(s.body, roughness: 0.6)
        let counterMat = material(NSColor(srgbRed: 0.82, green: 0.81, blue: 0.78, alpha: 1), roughness: 0.25)
        let metalMat = material(s.metal, roughness: 0.2, metalness: 0.95)
        let counterH = min(h, 0.92)

        let carcass = box(w, counterH - 0.04, d, bodyMat, chamfer: 0.006)
        at(carcass, 0, (counterH - 0.04) / 2 + 0.04, 0)
        node.addChildNode(carcass)

        let plinth = box(w * 0.94, 0.04, d * 0.9, material(Metal.graphite, roughness: 0.8))
        at(plinth, 0, 0.02, 0)
        node.addChildNode(plinth)

        let top = box(w * 1.01, 0.04, d * 1.02, counterMat, chamfer: 0.004)
        at(top, 0, counterH + 0.02, 0)
        node.addChildNode(top)

        // 柜门缝
        let bays = max(2, Int(w / 0.55))
        for index in 1..<bays {
            let seam = box(0.008, counterH * 0.78, 0.006, material(Metal.graphite, roughness: 0.9))
            at(seam, -w / 2 + w * CGFloat(index) / CGFloat(bays), counterH * 0.5, d / 2 + 0.004)
            node.addChildNode(seam)
        }

        // 水槽 + 龙头
        if unit(seed, 5) > 0.35 {
            let sink = box(w * 0.34, 0.02, d * 0.5, material(Metal.steel, roughness: 0.18, metalness: 0.9))
            at(sink, -w * 0.22, counterH + 0.045, 0)
            node.addChildNode(sink)
            let faucet = cylinder(0.012, 0.16, metalMat)
            at(faucet, -w * 0.22, counterH + 0.12, -d * 0.34)
            node.addChildNode(faucet)
            let spout = box(0.02, 0.02, 0.1, metalMat)
            at(spout, -w * 0.22, counterH + 0.2, -d * 0.28)
            node.addChildNode(spout)
        }

        // 灶台：四个灶眼
        if w > 0.7, unit(seed, 6) > 0.5 {
            for row in 0..<2 {
                for column in 0..<2 {
                    let burner = cylinder(0.055, 0.012, material(Metal.graphite, roughness: 0.55))
                    at(
                        burner,
                        w * 0.16 + CGFloat(column) * 0.16,
                        counterH + 0.045,
                        -d * 0.18 + CGFloat(row) * 0.24
                    )
                    node.addChildNode(burner)
                }
            }
        }

        // 吊柜
        if h > 1.6 {
            let upperH = h - counterH - 0.35
            if upperH > 0.2 {
                let upper = box(w, upperH, d * 0.62, bodyMat, chamfer: 0.006)
                at(upper, 0, h - upperH / 2, -d * 0.19)
                node.addChildNode(upper)
            }
        }
        return node
    }

    // MARK: - 家电

    static func makeAppliance(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let shellMat = material(s.body, roughness: 0.42)
        let metalMat = material(s.metal, roughness: 0.22, metalness: 0.9)
        let glassMat = material(NSColor(srgbRed: 0.18, green: 0.20, blue: 0.23, alpha: 1), roughness: 0.15)

        // 冰箱：高箱 + 上下两门 + 竖把手。
        if h > 1.2 {
            let body = box(w, h, d, shellMat, chamfer: 0.012)
            at(body, 0, h / 2, 0)
            node.addChildNode(body)

            let split = h * 0.62
            for (low, high) in [(CGFloat(0), split), (split, h)] {
                let doorH = high - low
                let door = box(w * 0.98, doorH * 0.97, 0.02, shellMat, chamfer: 0.006)
                at(door, 0, low + doorH / 2, d / 2 + 0.005)
                node.addChildNode(door)
                let handle = box(0.02, min(doorH * 0.5, 0.4), 0.03, metalMat)
                at(handle, w * 0.36, low + doorH * 0.55, d / 2 + 0.03)
                node.addChildNode(handle)
            }
            return node
        }

        // 洗衣机 / 烘干机：正面一个圆门。
        if w > 0.5, h > 0.6, d > 0.45 {
            let body = box(w, h, d, shellMat, chamfer: 0.012)
            at(body, 0, h / 2, 0)
            node.addChildNode(body)

            let ring = cylinder(min(w, h) * 0.3, 0.02, metalMat)
            ring.eulerAngles = SCNVector3(CGFloat(Double.pi / 2), 0, 0)
            at(ring, 0, h * 0.45, d / 2 + 0.01)
            node.addChildNode(ring)

            let glass = cylinder(min(w, h) * 0.24, 0.01, glassMat)
            glass.eulerAngles = SCNVector3(CGFloat(Double.pi / 2), 0, 0)
            at(glass, 0, h * 0.45, d / 2 + 0.022)
            node.addChildNode(glass)

            let panel = box(w * 0.9, h * 0.1, 0.01, material(Metal.graphite, roughness: 0.5))
            at(panel, 0, h * 0.9, d / 2 + 0.008)
            node.addChildNode(panel)
            return node
        }

        // 空调 / 风扇：扁长条 + 出风口。
        if w > h, d < 0.4 {
            let body = box(w, h, d, shellMat, chamfer: 0.03)
            at(body, 0, h / 2, 0)
            node.addChildNode(body)

            let vent = box(w * 0.9, h * 0.16, 0.008, material(Metal.graphite, roughness: 0.8))
            at(vent, 0, h * 0.22, d / 2 + 0.004)
            node.addChildNode(vent)

            let fan = cylinder(min(w, h) * 0.34, 0.01, material(Metal.steel, roughness: 0.5))
            fan.eulerAngles = SCNVector3(CGFloat(Double.pi / 2), 0, 0)
            at(fan, 0, h * 0.62, d / 2 + 0.006)
            node.addChildNode(fan)
            return node
        }

        // 微波炉 / 小家电：一个带门缝的盒子。
        let body = box(w, h, d, shellMat, chamfer: 0.01)
        at(body, 0, h / 2, 0)
        node.addChildNode(body)
        let door = box(w * 0.72, h * 0.82, 0.012, glassMat)
        at(door, -w * 0.1, h / 2, d / 2 + 0.006)
        node.addChildNode(door)
        let knob = cylinder(min(w, h) * 0.09, 0.02, metalMat)
        knob.eulerAngles = SCNVector3(CGFloat(Double.pi / 2), 0, 0)
        at(knob, w * 0.38, h / 2, d / 2 + 0.012)
        node.addChildNode(knob)
        return node
    }

    // MARK: - 机器 · 商用

    static func makeMachine(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let shellMat = material(s.metal, roughness: 0.45, metalness: 0.55)
        let darkMat = material(Metal.graphite, roughness: 0.6)
        let lightMat = emissive(s.glow, intensity: 0.5)

        let body = box(w, h, d, shellMat, chamfer: 0.012)
        at(body, 0, h / 2, 0)
        node.addChildNode(body)

        // 控制面板 + 指示灯
        let panel = box(w * 0.55, h * 0.22, 0.02, darkMat)
        at(panel, 0, h * 0.72, d / 2 + 0.008)
        node.addChildNode(panel)
        for index in 0..<3 {
            let lamp = cylinder(0.012, 0.006, lightMat)
            lamp.eulerAngles = SCNVector3(CGFloat(Double.pi / 2), 0, 0)
            at(lamp, -w * 0.16 + CGFloat(index) * 0.05, h * 0.78, d / 2 + 0.022)
            node.addChildNode(lamp)
        }

        // 散热格栅
        let vents = max(3, min(7, Int(h / 0.18)))
        for index in 0..<vents {
            let vent = box(w * 0.7, 0.012, 0.008, darkMat)
            at(vent, 0, h * 0.12 + h * 0.5 * CGFloat(index) / CGFloat(vents), d / 2 + 0.005)
            node.addChildNode(vent)
        }

        // 顶部管道，工业感全靠它
        if h > 1.0 {
            let pipe = cylinder(0.03, h * 0.3, material(Metal.copper, roughness: 0.3, metalness: 0.85))
            at(pipe, w * 0.3, h + h * 0.15, -d * 0.2)
            node.addChildNode(pipe)
        }
        return node
    }

    // MARK: - 乐器

    static func makeInstrument(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let woodMat = material(Wood.ebony, roughness: 0.28)
        let ivoryMat = material(NSColor(srgbRed: 0.96, green: 0.95, blue: 0.92, alpha: 1), roughness: 0.35)
        let metalMat = material(s.metal, roughness: 0.25, metalness: 0.9)

        // 钢琴 / 电子琴：横长条 + 一排黑白键。
        if w > 0.9, h < 1.3 {
            let bodyH = h * 0.8
            let body = box(w, bodyH, d * 0.85, woodMat, chamfer: 0.01)
            at(body, 0, bodyH / 2, -d * 0.06)
            node.addChildNode(body)

            let keyBed = box(w * 0.94, h * 0.12, d * 0.34, ivoryMat, chamfer: 0.004)
            at(keyBed, 0, bodyH * 0.62, d * 0.28)
            node.addChildNode(keyBed)

            let keys = max(12, min(28, Int(w / 0.045)))
            for index in 0..<keys where index % 7 != 2 && index % 7 != 6 {
                let black = box((w * 0.94) / CGFloat(keys) * 0.6, h * 0.07, d * 0.14, woodMat, chamfer: 0.002)
                at(
                    black,
                    -w * 0.47 + (w * 0.94) * (CGFloat(index) + 0.5) / CGFloat(keys),
                    bodyH * 0.62 + h * 0.09,
                    d * 0.2
                )
                node.addChildNode(black)
            }

            for sx in [-1.0, 1.0] {
                let leg = box(0.06, bodyH * 0.4, 0.06, woodMat)
                at(leg, CGFloat(sx) * (w / 2 - 0.08), bodyH * 0.2, -d * 0.06)
                node.addChildNode(leg)
            }
            return node
        }

        // 吉他 / 提琴：一个圆润的箱体 + 琴颈。
        if h > 0.7, w < 0.7 {
            let bodyH = h * 0.42
            let body = box(w, bodyH, max(d * 0.5, 0.06), material(s.body, roughness: 0.3), chamfer: min(w, bodyH) * 0.35)
            at(body, 0, bodyH / 2, 0)
            node.addChildNode(body)

            let neck = box(w * 0.16, h * 0.55, 0.03, woodMat)
            at(neck, 0, bodyH + h * 0.27, 0)
            node.addChildNode(neck)

            let head = box(w * 0.2, h * 0.1, 0.035, woodMat)
            at(head, 0, h * 0.95, 0)
            node.addChildNode(head)

            let hole = cylinder(w * 0.16, 0.006, material(Metal.graphite, roughness: 0.9))
            hole.eulerAngles = SCNVector3(CGFloat(Double.pi / 2), 0, 0)
            at(hole, 0, bodyH * 0.6, max(d * 0.5, 0.06) / 2 + 0.004)
            node.addChildNode(hole)
            return node
        }

        // 鼓 / 打击乐：圆柱 + 支架。
        let drumH = max(h * 0.5, 0.1)
        let drum = cylinder(max(w / 2, 0.06), drumH, material(s.accent, roughness: 0.5))
        at(drum, 0, h * 0.42, 0)
        node.addChildNode(drum)

        let head = cylinder(max(w / 2, 0.06), 0.008, material(NSColor(srgbRed: 0.93, green: 0.91, blue: 0.86, alpha: 1), roughness: 0.85))
        at(head, 0, h * 0.42 + drumH / 2, 0)
        node.addChildNode(head)

        for index in 0..<3 {
            let angle = Double(index) / 3 * 2 * Double.pi
            let leg = cylinder(0.01, h * 0.42, metalMat)
            at(
                leg,
                CGFloat(cos(angle)) * w * 0.3,
                h * 0.21,
                CGFloat(sin(angle)) * w * 0.3
            )
            node.addChildNode(leg)
        }
        return node
    }

    // MARK: - 摆件

    static func makeProp(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let mainMat = material(s.body, roughness: 0.6)
        let accentMat = material(s.accent, roughness: 0.55)
        let metalMat = material(s.metal, roughness: 0.28, metalness: 0.85)

        // 608 件摆件里绝大多数是"小东西"：按 seed 挑一个剪影，
        // 比让它们全长成方块更像家具。
        // 近立方体的（球、抱枕、南瓜）先挑出来 —— 给球加个底座会很怪。
        let nearCube = abs(w - h) < h * 0.25 && abs(w - d) < d * 0.25
        if nearCube {
            let radius = min(w, min(h, d)) / 2
            let ball = sphere(max(radius, 0.015), mainMat)
            ball.scale = SCNVector3(1, CGFloat(h / max(min(w, d), 0.01)), 1)
            at(ball, 0, radius, 0)
            node.addChildNode(ball)
            let band = torus(max(radius * 0.92, 0.012), max(radius * 0.06, 0.002), accentMat)
            at(band, 0, radius, 0)
            node.addChildNode(band)
            return node
        }

        switch hash(seed, 2) % 4 {
        case 0:
            // 花瓶：细颈 + 圆腹
            let bellyH = h * 0.62
            let belly = sphere(max(min(w, d) * 0.45, 0.02), mainMat)
            belly.scale = SCNVector3(1, CGFloat(0.85), 1)
            at(belly, 0, bellyH, 0)
            node.addChildNode(belly)
            let neck = cylinder(max(min(w, d) * 0.14, 0.015), h * 0.42, mainMat)
            at(neck, 0, h * 0.76, 0)
            node.addChildNode(neck)
            let rim = torus(max(min(w, d) * 0.15, 0.015), max(min(w, d) * 0.02, 0.003), accentMat)
            at(rim, 0, h * 0.97, 0)
            node.addChildNode(rim)

        case 1:
            // 摞起来的盒子 / 书堆
            var y: CGFloat = 0
            let layers = 2 + Int(hash(seed, 3) % 3)
            for index in 0..<layers {
                let layerH = h / CGFloat(layers) * CGFloat(span(0.7, 1.0, seed, UInt32(10 + index)))
                let shrink = 1 - CGFloat(index) * 0.14
                let layer = box(
                    w * shrink,
                    max(layerH, 0.01),
                    d * shrink,
                    index % 2 == 0 ? mainMat : accentMat,
                    chamfer: 0.004
                )
                at(layer, CGFloat(span(-0.06, 0.06, seed, UInt32(20 + index))) * w, y + layerH / 2, 0)
                node.addChildNode(layer)
                y += layerH
            }

        case 2:
            // 球 + 底座（地球仪 / 装饰球）
            let baseH = h * 0.16
            let base = cylinder(max(min(w, d) * 0.3, 0.02), max(baseH, 0.01), metalMat)
            at(base, 0, baseH / 2, 0)
            node.addChildNode(base)
            let ball = sphere(max(min(w, d) * 0.42, 0.02), mainMat)
            at(ball, 0, h - min(w, d) * 0.42, 0)
            node.addChildNode(ball)

        default:
            // 圆锥 / 奖杯 / 立牌
            let base = box(w * 0.6, h * 0.1, d * 0.6, metalMat, chamfer: 0.004)
            at(base, 0, h * 0.05, 0)
            node.addChildNode(base)
            let body = cone(max(min(w, d) * 0.34, 0.02), h * 0.78, mainMat)
            at(body, 0, h * 0.1 + h * 0.39, 0)
            node.addChildNode(body)
            let top = sphere(max(min(w, d) * 0.16, 0.012), accentMat)
            at(top, 0, h * 0.94, 0)
            node.addChildNode(top)
        }
        return node
    }

    // MARK: - 收纳 · 箱桶

    static func makeStorage(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let bodyMat = material(s.body, roughness: 0.7)
        let bandMat = material(s.metal, roughness: 0.4, metalness: 0.7)

        // 桶 / 垃圾桶：圆口，上宽下窄。
        if abs(w - d) < min(w, d) * 0.25, h > 0.3 {
            let barrel = cone(w / 2, h * 0.92, bodyMat)
            at(barrel, 0, h * 0.46, 0)
            node.addChildNode(barrel)
            for index in 0..<2 {
                let hoop = torus(w * 0.47, max(w * 0.02, 0.004), bandMat)
                at(hoop, 0, h * (0.3 + CGFloat(index) * 0.42), 0)
                node.addChildNode(hoop)
            }
            let lid = cylinder(w * 0.5, min(h * 0.08, 0.04), bodyMat)
            at(lid, 0, h * 0.96, 0)
            node.addChildNode(lid)
            return node
        }

        // 箱子：本体 + 盖 + 两条打包带。
        let body = box(w, h * 0.86, d, bodyMat, chamfer: 0.006)
        at(body, 0, h * 0.43, 0)
        node.addChildNode(body)

        let lid = box(w * 1.02, h * 0.12, d * 1.02, material(s.accent, roughness: 0.72), chamfer: 0.004)
        at(lid, 0, h * 0.92, 0)
        node.addChildNode(lid)

        for sx in [-0.26, 0.26] {
            let strap = box(max(w * 0.05, 0.01), h * 0.9, d * 1.04, bandMat)
            at(strap, CGFloat(sx) * w, h * 0.44, 0)
            node.addChildNode(strap)
        }

        if h > 0.4, unit(seed, 8) > 0.5 {
            let label = box(w * 0.3, h * 0.12, 0.004, material(NSColor(srgbRed: 0.93, green: 0.92, blue: 0.88, alpha: 1), roughness: 0.9))
            at(label, 0, h * 0.55, d / 2 + 0.004)
            node.addChildNode(label)
        }
        return node
    }

    // MARK: - 健身

    static func makeGym(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let padMat = material(s.panel, roughness: 0.9)
        let metalMat = material(s.metal, roughness: 0.3, metalness: 0.9)

        // 哑铃 / 壶铃：中间一根杆，两头配重。
        if h < 0.5, w > d {
            let bar = cylinder(min(h * 0.12, 0.02), w * 0.72, metalMat)
            bar.eulerAngles = SCNVector3(0, 0, CGFloat(Double.pi / 2))
            at(bar, 0, h / 2, 0)
            node.addChildNode(bar)
            for sx in [-1.0, 1.0] {
                let plate = cylinder(max(h * 0.34, 0.03), w * 0.12, material(Metal.graphite, roughness: 0.6))
                plate.eulerAngles = SCNVector3(0, 0, CGFloat(Double.pi / 2))
                at(plate, CGFloat(sx) * w * 0.38, h / 2, 0)
                node.addChildNode(plate)
            }
            return node
        }

        // 训练凳：一块软垫 + 两组腿。
        if h < 0.8 {
            let pad = box(w, max(h * 0.16, 0.03), d * 0.4, padMat, chamfer: 0.03)
            at(pad, 0, h - max(h * 0.16, 0.03) / 2, 0)
            node.addChildNode(pad)
            for sx in [-1.0, 1.0] {
                let leg = box(0.05, h * 0.86, d * 0.5, metalMat)
                at(leg, CGFloat(sx) * (w / 2 - 0.1), h * 0.43, 0)
                node.addChildNode(leg)
            }
            return node
        }

        // 深蹲架 / 器械：两根立柱 + 横梁。
        for sx in [-1.0, 1.0] {
            let post = box(max(w * 0.08, 0.04), h, max(d * 0.12, 0.04), metalMat)
            at(post, CGFloat(sx) * (w / 2 - max(w * 0.04, 0.02)), h / 2, 0)
            node.addChildNode(post)
        }
        let beam = box(w, max(h * 0.05, 0.03), max(d * 0.1, 0.03), metalMat)
        at(beam, 0, h * 0.94, 0)
        node.addChildNode(beam)
        let seat = box(w * 0.5, max(h * 0.08, 0.03), d * 0.7, padMat, chamfer: 0.03)
        at(seat, 0, h * 0.45, 0)
        node.addChildNode(seat)
        return node
    }

    // MARK: - 宠物 · 水族

    static func makeCage(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let frameMat = material(s.metal, roughness: 0.35, metalness: 0.8)
        let glassMat = material(NSColor(srgbRed: 0.62, green: 0.82, blue: 0.86, alpha: 0.45), roughness: 0.05)
        let baseMat = material(s.body, roughness: 0.6)

        // 水族箱：玻璃盒 + 水面 + 底砂。
        if w > 0.5, d > 0.3 {
            let base = box(w, h * 0.1, d, baseMat, chamfer: 0.006)
            at(base, 0, h * 0.05, 0)
            node.addChildNode(base)

            let glass = box(w * 0.98, h * 0.86, d * 0.96, glassMat, chamfer: 0.004)
            at(glass, 0, h * 0.1 + h * 0.43, 0)
            node.addChildNode(glass)

            let water = box(w * 0.92, h * 0.6, d * 0.9, material(NSColor(srgbRed: 0.32, green: 0.62, blue: 0.74, alpha: 0.55), roughness: 0.1))
            at(water, 0, h * 0.1 + h * 0.3, 0)
            node.addChildNode(water)

            let lid = box(w, h * 0.04, d, frameMat, chamfer: 0.004)
            at(lid, 0, h * 0.97, 0)
            node.addChildNode(lid)
            return node
        }

        // 笼子：四角立柱 + 竖向栏杆。
        let post = max(min(w, d) * 0.05, 0.008)
        for sx in [-1.0, 1.0] {
            for sz in [-1.0, 1.0] {
                let column = box(post, h, post, frameMat)
                at(column, CGFloat(sx) * (w / 2 - post / 2), h / 2, CGFloat(sz) * (d / 2 - post / 2))
                node.addChildNode(column)
            }
        }
        let tray = box(w, h * 0.08, d, baseMat, chamfer: 0.006)
        at(tray, 0, h * 0.04, 0)
        node.addChildNode(tray)

        let bars = max(4, min(10, Int(w / 0.08)))
        for index in 0..<bars {
            let bar = box(0.005, h * 0.86, 0.005, frameMat)
            at(bar, -w / 2 + w * (CGFloat(index) + 0.5) / CGFloat(bars), h * 0.52, d / 2 - post / 2)
            node.addChildNode(bar)
        }
        let roof = box(w, post, d, frameMat)
        at(roof, 0, h - post / 2, 0)
        node.addChildNode(roof)
        return node
    }

    // MARK: - 车 · 出行

    static func makeVehicle(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let frameMat = material(s.body, roughness: 0.35, metalness: 0.4)
        let rubberMat = material(NSColor(srgbRed: 0.14, green: 0.14, blue: 0.15, alpha: 1), roughness: 0.95)
        let metalMat = material(s.metal, roughness: 0.3, metalness: 0.9)

        // 自行车：两个轮 + 三角架。
        if h > 0.7, d > 1.0 {
            let wheelR = min(h * 0.34, d * 0.28)
            for sz in [-1.0, 1.0] {
                let wheel = torus(wheelR, max(wheelR * 0.06, 0.006), rubberMat)
                wheel.eulerAngles = SCNVector3(0, CGFloat(Double.pi / 2), 0)
                at(wheel, 0, wheelR, CGFloat(sz) * (d / 2 - wheelR))
                node.addChildNode(wheel)
            }
            let topTube = box(0.03, 0.03, d * 0.5, frameMat)
            at(topTube, 0, h * 0.68, 0)
            node.addChildNode(topTube)
            let downTube = box(0.03, h * 0.4, 0.03, frameMat)
            downTube.eulerAngles = SCNVector3(CGFloat(0.5), 0, 0)
            at(downTube, 0, h * 0.45, d * 0.06)
            node.addChildNode(downTube)
            let seat = box(w * 0.5, 0.04, 0.16, material(Metal.graphite, roughness: 0.7), chamfer: 0.02)
            at(seat, 0, h * 0.86, -d * 0.12)
            node.addChildNode(seat)
            let bar = box(w * 0.9, 0.02, 0.02, metalMat)
            at(bar, 0, h * 0.9, d * 0.36)
            node.addChildNode(bar)
            return node
        }

        // 滑板 / 踏板车：一块板 + 轮子。
        if h < 0.3 {
            let deck = box(w, max(h * 0.3, 0.015), d, frameMat, chamfer: 0.01)
            at(deck, 0, max(h * 0.3, 0.015) + max(h * 0.18, 0.02), 0)
            node.addChildNode(deck)
            for sz in [-1.0, 1.0] {
                let wheel = cylinder(max(h * 0.18, 0.015), w * 0.16, rubberMat)
                wheel.eulerAngles = SCNVector3(0, 0, CGFloat(Double.pi / 2))
                at(wheel, 0, max(h * 0.18, 0.015), CGFloat(sz) * d * 0.3)
                node.addChildNode(wheel)
            }
            return node
        }

        // 其它：三轮车 / 推车，一个箱体加轮子。
        let body = box(w, h * 0.6, d * 0.8, frameMat, chamfer: 0.02)
        at(body, 0, h * 0.55, 0)
        node.addChildNode(body)
        for sx in [-1.0, 1.0] {
            for sz in [-1.0, 1.0] {
                let wheel = cylinder(max(h * 0.16, 0.02), w * 0.12, rubberMat)
                wheel.eulerAngles = SCNVector3(0, 0, CGFloat(Double.pi / 2))
                at(wheel, CGFloat(sx) * w * 0.36, h * 0.16, CGFloat(sz) * d * 0.3)
                node.addChildNode(wheel)
            }
        }
        return node
    }

    // MARK: - 工具

    static func makeTool(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let bodyMat = material(s.body, roughness: 0.5, metalness: 0.3)
        let metalMat = material(s.metal, roughness: 0.28, metalness: 0.9)

        // 梯子：两根边梁 + 若干横档。
        if h > 1.0, w < 0.9, d < 0.4 {
            for sx in [-1.0, 1.0] {
                let rail = box(max(w * 0.1, 0.02), h, max(d * 0.2, 0.02), metalMat)
                at(rail, CGFloat(sx) * (w / 2 - max(w * 0.05, 0.01)), h / 2, 0)
                node.addChildNode(rail)
            }
            let rungs = max(3, min(8, Int(h / 0.3)))
            for index in 1...rungs {
                let rung = box(w * 0.9, max(h * 0.02, 0.008), max(d * 0.12, 0.012), metalMat)
                at(rung, 0, h * CGFloat(index) / CGFloat(rungs + 1), 0)
                node.addChildNode(rung)
            }
            return node
        }

        // 工作台：厚台面 + 四条腿 + 一层下搁板。
        if h > 0.6, w > 0.8 {
            let topT = max(h * 0.1, 0.04)
            let top = box(w, topT, d, material(Wood.walnut, roughness: 0.7), chamfer: 0.006)
            at(top, 0, h - topT / 2, 0)
            node.addChildNode(top)
            legs(into: node, width: w, depth: d, height: h - topT, thickness: max(w * 0.04, 0.03), material: metalMat, inset: 0.06)
            let shelf = box(w * 0.9, 0.02, d * 0.8, material(s.accent, roughness: 0.8))
            at(shelf, 0, h * 0.25, 0)
            node.addChildNode(shelf)
            return node
        }

        // 工具箱：箱体 + 提手 + 搭扣。
        let body = box(w, h * 0.82, d, bodyMat, chamfer: 0.01)
        at(body, 0, h * 0.41, 0)
        node.addChildNode(body)
        let lid = box(w * 1.02, h * 0.1, d * 1.02, bodyMat, chamfer: 0.006)
        at(lid, 0, h * 0.87, 0)
        node.addChildNode(lid)
        let handle = box(w * 0.3, h * 0.06, 0.02, metalMat)
        at(handle, 0, h * 0.97, 0)
        node.addChildNode(handle)
        for sx in [-0.32, 0.32] {
            let clasp = box(0.02, h * 0.08, 0.012, metalMat)
            at(clasp, CGFloat(sx) * w, h * 0.8, d / 2 + 0.006)
            node.addChildNode(clasp)
        }
        return node
    }

    // MARK: - 门窗 · 结构

    static func makeStructure(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ seed: UInt32, _ s: Skin) -> SCNNode {
        let node = SCNNode()
        let frameMat = material(s.body, roughness: 0.6)
        let glassMat = material(NSColor(srgbRed: 0.72, green: 0.84, blue: 0.88, alpha: 0.4), roughness: 0.06)
        let metalMat = material(s.metal, roughness: 0.3, metalness: 0.85)

        // 门：一个面板 + 门框 + 把手。
        if h > 1.3, w > 0.5, d < 0.35 {
            let leaf = box(w * 0.94, h * 0.97, max(d * 0.5, 0.03), frameMat, chamfer: 0.004)
            at(leaf, 0, h * 0.485, 0)
            node.addChildNode(leaf)
            for index in 0..<2 {
                let panel = box(w * 0.68, h * 0.3, 0.006, material(s.panel, roughness: 0.8))
                at(panel, 0, h * (0.32 + CGFloat(index) * 0.36), max(d * 0.5, 0.03) / 2 + 0.003)
                node.addChildNode(panel)
            }
            let knob = sphere(max(w * 0.035, 0.015), metalMat)
            at(knob, w * 0.38, h * 0.45, max(d * 0.5, 0.03) / 2 + 0.02)
            node.addChildNode(knob)
            return node
        }

        // 窗：框 + 玻璃 + 十字窗棂。
        if h > 0.4, w > 0.4, d < 0.3 {
            let frameT = max(min(w, h) * 0.06, 0.015)
            for (sx, sz, sw, sh) in [
                (CGFloat(0), CGFloat(-1), w, frameT),
                (CGFloat(0), CGFloat(1), w, frameT)
            ] {
                let rail = box(sw, sh, max(d, 0.03), frameMat)
                at(rail, sx, h / 2 + sz * (h / 2 - frameT / 2), 0)
                node.addChildNode(rail)
            }
            for sx in [-1.0, 1.0] {
                let stile = box(frameT, h, max(d, 0.03), frameMat)
                at(stile, CGFloat(sx) * (w / 2 - frameT / 2), h / 2, 0)
                node.addChildNode(stile)
            }
            let glass = box(w - frameT * 2, h - frameT * 2, 0.008, glassMat)
            at(glass, 0, h / 2, 0)
            node.addChildNode(glass)
            let mullion = box(frameT * 0.6, h - frameT * 2, 0.012, frameMat)
            at(mullion, 0, h / 2, 0)
            node.addChildNode(mullion)
            return node
        }

        // 踢脚线 / 墙板 / 台阶：薄板 + 一道道竖向分缝。
        // 判据用"最薄的那一边"，不能用 d —— 护墙板常见 12cm 宽 × 41cm 深，
        // 按 d 判会掉进楼梯分支，出来一座 86cm 高的小楼梯。
        if min(w, d) < 0.18 || w > h * 1.5 {
            let slab = box(w, h, max(d, 0.02), frameMat, chamfer: 0.003)
            at(slab, 0, h / 2, 0)
            node.addChildNode(slab)
            let grooves = max(2, min(10, Int(w / 0.12)))
            for index in 1..<grooves {
                let groove = box(0.006, h * 0.9, max(d, 0.02) + 0.002, material(Metal.graphite, roughness: 0.9))
                at(groove, -w / 2 + w * CGFloat(index) / CGFloat(grooves), h / 2, 0)
                node.addChildNode(groove)
            }
            return node
        }

        // 楼梯：一级级叠上去。
        let steps = max(3, min(12, Int(h / 0.2)))
        let stepH = h / CGFloat(steps)
        let stepD = d / CGFloat(steps)
        for index in 0..<steps {
            let step = box(w, stepH, stepD * CGFloat(steps - index), frameMat, chamfer: 0.003)
            at(step, 0, stepH * (CGFloat(index) + 0.5), -d / 2 + stepD * CGFloat(steps - index) / 2)
            node.addChildNode(step)
        }
        return node
    }
}
