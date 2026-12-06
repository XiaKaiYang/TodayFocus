import Foundation
import simd
import GLTFSceneKit
import SceneKit

// MARK: - 通用角色 Rig 协议（程序化 Q 版与 VRM 模型共用）

protocol AvatarRig: AnyObject {
    var rootNode: SCNNode { get }
    func updateAnimation(
        isWalking: Bool,
        isSitting: Bool,
        isWorking: Bool,
        walkPhase: Double,
        time: Double
    )
    /// 应用外观（换装 / 发色 / 瞳色）。
    /// Q 版 rig 在构造时就定死了外观，所以默认实现是空操作；VRM rig 会真的换网格。
    func applyAppearance(_ appearance: CharacterAppearance)
}

extension AvatarRig {
    func applyAppearance(_ appearance: CharacterAppearance) {}
}

// MARK: - VRM 真模型角色（Mixamo 骨骼命名）

/// 加载 VRM（glTF）手工模型并驱动 Mixamo 命名骨骼，
/// 映射到游戏的 Idle / Walk / Sit(Work) 状态机。
/// rootNode 原点在脚底；坐姿时整体下沉到椅面。
final class VRMAvatarRig: AvatarRig {
    let rootNode = SCNNode()

    /// 必须持有加载出来的 SCNScene：释放会导致骨骼/贴图资源被回收（段错误）
    private let loadedScene: SCNScene
    private let modelRoot: SCNNode
    private var bone: [String: SCNNode] = [:]

    /// 站立时髋部世界高度（用于坐姿下沉量计算）
    private var standHipsY: Float = 0.85
    /// 坐姿目标髋高（视图在落座时把角色节点抬到 0.08，椅面 0.46）
    private let seatedHipsY: Float = 0.38

    /// 模型正面在 glTF 里的朝向：VRM 0.x（如 Alicia）面 -Z 需翻 180°；
    /// VRM 1.0 官方导出（VRoid）面 +Z 不翻。按是否含 VRMC_vrm 扩展判定。
    private static func modelFacesMinusZ(vrmURL: URL) -> Bool {
        guard let data = try? Data(contentsOf: vrmURL, options: .mappedIfSafe),
              data.count > 20
        else { return true }
        let header = String(data: data[12..<min(data.count, 12 + 400_000)], encoding: .isoLatin1) ?? ""
        return !header.contains("VRMC_vrm")
    }

    init?(vrmURL: URL) {
        // 注意：不能用 try? 调这个 init——Swift 会把调用解析到父类
        // SCNSceneSource 的 throwing init（NSError** 导入），走苹果原生
        // glTF 解析并段错误。子类 init 是非 throwing 的，直接调用即可。
        let source = GLTFSceneSource(url: vrmURL)
        let scene = try! source.scene()

        loadedScene = scene
        modelRoot = scene.rootNode
        rootNode.addChildNode(modelRoot)
        // 游戏行走朝向约定正面 = +Z；面 -Z 的模型整体翻转 180°
        if Self.modelFacesMinusZ(vrmURL: vrmURL) {
            modelRoot.eulerAngles = SCNVector3(0, Float.pi, 0)
        }

        func collect(_ node: SCNNode) {
            if let n = node.name, !n.isEmpty, bone[n] == nil {
                bone[n] = node
            }
            node.childNodes.forEach(collect)
        }
        collect(modelRoot)

        // GLTFSceneKit 不识别 VRM 的 MToon 扩展会按 PBR 直出；
        // 按材质名分档挂 MToon 修饰符（脸/发/衣），还原动漫观感。
        MToonShading.apply(to: modelRoot)

        guard let hips = node(["Hips", "J_Bip_C_Hips"]) else { return nil }
        standHipsY = Float(hips.worldPosition.y)

        // 骨骼局部坐标系轴映射：
        // Mixamo（Alicia/VRM0 转换件）与 VRoid J_Bip（VRM 1.0）的
        // "放下/前摆/屈肘"对应不同本地轴与符号。
        //
        // 腿（抬腿/屈膝）**不再硬编码**：实测两套骨骼连符号都是反的，
        // 而且 J_Bip 的膝盖按 Y 轴转只是让小腿自转（膝盖看起来完全不会弯）。
        // 见 `calibrateLegAxes()`，init 时按几何事实探测。
        if bone["J_Bip_L_UpperArm"] != nil {
            isJBipStyle = true
            chArmLower = Chan(axis: 2, sL: -1, sR: 1)
            chArmFwd = Chan(axis: 1, sL: 1, sR: -1)
            chElbowFwd = Chan(axis: 1, sL: 1, sR: -1)
        }
        // 构造 from-to 几何摆臂缓存（静止姿态下测量）
        buildArmCaches()
        // 步态关节轴标定（骨盆/踝）
        calibrateGaitJoints()
        // 大腿/屈膝轴标定 + 腿长与脚底探针量测
        calibrateLegAxes()
        measureSoleProbes()
        // 坐姿摆臂通道标定（走路走几何 from-to，不经这三条通道）
        calibrateSeatedArmChannels()
        // 头部/颈部俯仰轴标定（判据 = 头顶前移，两套骨骼符号相反）
        calibrateHeadPitch()
        // 绑定姿势基线：必须在所有标定之后读，标定过程会临时改 eulerAngles 再还原
        restHead = head?.eulerAngles ?? SCNVector3Zero
        restNeck = neck?.eulerAngles ?? SCNVector3Zero

        // 换装：把 VRoid 零件绑到这套骨架上（失败就退回纯 VRM 自带外观）
        measureBodyProfile()
        measureHairTop()
        partBinder = VRoidPartBinder(modelRoot: modelRoot)
        hideBakedClothing()
        // 自带衣服藏掉之后，如果这套素体的手臂本来就是「被袖子遮住、导出时删掉」的，
        // 这里把它补回来 —— 否则一换短袖就是「手臂没了」。
        synthesizeMissingArms()
        collectTintableMaterials()
    }

    /// 量头发顶面高度，供帽子/兽耳「压在发型上」用。
    ///
    /// 头发是个比头大一圈的罩子（x±0.125、顶到 1.72），而配饰是按光头做的
    /// （棒球帽穹顶只有 0.09 宽）。不抬起来的话帽子会整个埋进头发里，看起来像
    /// 没戴。这里量出所有 `*_HAIR` 网格在世界空间的最高点，帽子底边就落在那上面。
    private func measureHairTop() {
        var top = -CGFloat.greatestFiniteMagnitude
        var stack: [SCNNode] = [modelRoot]
        while let node = stack.popLast() {
            if let g = node.geometry,
               g.materials.contains(where: { ($0.name ?? "").uppercased().contains("HAIR") }) {
                let (_, hi) = g.boundingBox
                let p = node.convertPosition(SCNVector3(0, hi.y, 0), to: modelRoot)
                top = max(top, CGFloat(p.y))
            }
            stack.append(contentsOf: node.childNodes)
        }
        VRoidParts.hairTopY = top > -1 ? top : nil
    }

    /// 量素体轮廓，供零件做「不许穿进身体」的下限。
    ///
    /// 只取 `Body_00_SKIN` 那个网格：它包含躯干四肢，不含头发和手指细节，
    /// 半径上限 0.34 再把抬起的手臂挡在外面。
    private func measureBodyProfile() {
        var stack: [SCNNode] = [modelRoot]
        while let node = stack.popLast() {
            if let g = node.geometry {
                let names = g.materials.map { $0.name ?? "" }
                if names.contains(where: { $0.contains("Body_00_SKIN") }) {
                    let verts = Self.vertexPositions(of: g)
                    if !verts.isEmpty {
                        let ys = verts.map { CGFloat($0.y) }
                        VRoidParts.bodyProfile = VRoidParts.buildProfile(
                            verts,
                            minY: ys.min() ?? 0,
                            maxY: ys.max() ?? 1.5,
                            maxRadius: 0.34
                        )
                        VRoidParts.invalidateCache()
                    }
                    return
                }
            }
            stack.append(contentsOf: node.childNodes)
        }
    }

    /// 从几何源里读出顶点位置（绑定姿势）
    private static func vertexPositions(of g: SCNGeometry) -> [SCNVector3] {
        guard let src = g.sources(for: .vertex).first else { return [] }
        let count = src.vectorCount
        var out: [SCNVector3] = []
        out.reserveCapacity(count)
        src.data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            for i in 0 ..< count {
                let p = base.advanced(by: i * src.dataStride + src.dataOffset)
                if src.bytesPerComponent == 4, src.usesFloatComponents {
                    let f = p.assumingMemoryBound(to: Float.self)
                    out.append(SCNVector3(CGFloat(f[0]), CGFloat(f[1]), CGFloat(f[2])))
                } else if src.bytesPerComponent == 8, src.usesFloatComponents {
                    let d = p.assumingMemoryBound(to: Double.self)
                    out.append(SCNVector3(CGFloat(d[0]), CGFloat(d[1]), CGFloat(d[2])))
                }
            }
        }
        return out
    }

    private func node(_ names: [String]) -> SCNNode? {
        for n in names {
            if let b = bone[n] { return b }
        }
        return nil
    }

    /// 房间与更衣室镜子共用的 VRM 解析：用户模型优先，Alicia 兜底。
    /// 两处必须用同一个，否则镜子里的人和房间里的人不是同一个模型。
    static func resolveBundledVRMURL() -> URL? {
        if let user = Bundle.main.url(forResource: "UserAvatar", withExtension: "vrm") {
            return user
        }
        return Bundle.main.url(forResource: "AliciaSolid", withExtension: "vrm")
    }

    // 骨骼查找表同时兼容两套命名：
    // - Mixamo（Alicia Solid / VRM 0.x 转换件）：Hips/LeftArm/LeftForeArm…
    // - VRoid J_Bip（VRM 1.0 官方导出）：J_Bip_C_Hips/J_Bip_L_UpperArm…
    private var hips: SCNNode? { node(["Hips", "J_Bip_C_Hips"]) }
    private var spine: SCNNode? { node(["Spine2", "Spine1", "Spine", "J_Bip_C_UpperChest", "J_Bip_C_Chest", "J_Bip_C_Spine"]) }
    private var chest: SCNNode? { node(["Spine2", "Spine1", "J_Bip_C_UpperChest", "J_Bip_C_Chest"]) }
    private var neck: SCNNode? { node(["Neck", "J_Bip_C_Neck"]) }
    private var head: SCNNode? { node(["Head", "J_Bip_C_Head"]) }
    private var lArm: SCNNode? { node(["LeftArm", "J_Bip_L_UpperArm"]) }
    private var rArm: SCNNode? { node(["RightArm", "J_Bip_R_UpperArm"]) }
    private var lFore: SCNNode? { node(["LeftForeArm", "J_Bip_L_LowerArm"]) }
    private var rFore: SCNNode? { node(["RightForeArm", "J_Bip_R_LowerArm"]) }
    private var lUpLeg: SCNNode? { node(["LeftUpLeg", "J_Bip_L_UpperLeg"]) }
    private var rUpLeg: SCNNode? { node(["RightUpLeg", "J_Bip_R_UpperLeg"]) }
    private var lLeg: SCNNode? { node(["LeftLeg", "J_Bip_L_LowerLeg"]) }
    private var rLeg: SCNNode? { node(["RightLeg", "J_Bip_R_LowerLeg"]) }
    private var lFoot: SCNNode? { node(["LeftFoot", "J_Bip_L_Foot"]) }
    private var rFoot: SCNNode? { node(["RightFoot", "J_Bip_R_Foot"]) }
    private var lToe: SCNNode? { node(["LeftToeBase", "J_Bip_L_ToeBase", "J_Bip_L_Toe"]) }
    private var rToe: SCNNode? { node(["RightToeBase", "J_Bip_R_ToeBase", "J_Bip_R_Toe"]) }

    // MARK: 脚底探针（init 时量一次）

    /// 脚底两个接触探针（foot 骨骼本地系）：踝正下方、趾尖正下方。
    /// 姿势变化时用 foot 的世界变换把它们推出去，就得到脚底最低点 ——
    /// 骨盆高度靠它反推，脚才不会浮空或陷进地板。
    private var soleProbeL: (heel: simd_float3, toe: simd_float3)?
    private var soleProbeR: (heel: simd_float3, toe: simd_float3)?

    private func setEuler(_ n: SCNNode?, _ x: CGFloat, _ y: CGFloat = 0, _ z: CGFloat = 0) {
        n?.eulerAngles = SCNVector3(x, y, z)
    }

    // MARK: 语义通道（放下/前摆/屈肘/抬腿/屈膝），按骨骼风格映射到本地欧拉轴

    private struct Chan { let axis: Int; let sL: CGFloat; let sR: CGFloat }

    private var chArmLower = Chan(axis: 2, sL: 1, sR: -1)   // Mixamo 默认（Alicia 已验证）
    private var chArmFwd = Chan(axis: 0, sL: 1, sR: 1)
    private var chElbowFwd = Chan(axis: 0, sL: -1, sR: -1)
    private var chThighFwd = Chan(axis: 0, sL: -1, sR: -1)
    private var chKneeBend = Chan(axis: 0, sL: 1, sR: 1)
    private var isJBipStyle = false

    private func chanAdd(_ e: inout SCNVector3, _ c: Chan, _ v: CGFloat, left: Bool) {
        let s = left ? c.sL : c.sR
        switch c.axis {
        case 0: e.x += v * s
        case 1: e.y += v * s
        default: e.z += v * s
        }
    }

    /// 实测标定的摆臂/屈肘轴（从下垂位出发，逐轴旋转量手的真实位移）
    private struct AxSig { var axis = 0; var sign: CGFloat = 1 }
    private var axSwingL = AxSig()
    private var axSwingR = AxSig()
    private var axElbowL = AxSig()
    private var axElbowR = AxSig()

    /// 把节点世界坐标转到 modelRoot 空间（角色正面 = 该空间 +Z，两套模型统一）
    private func forwardSpace(_ n: SCNNode) -> SCNVector3 {
        modelRoot.convertPosition(n.worldPosition, from: nil)
    }

    private func calibrateArmAxes() {
        let sides: [(arm: SCNNode?, fore: SCNNode?, tip: SCNNode?, left: Bool)] = [
            (lArm, lFore, node(["LeftHand", "J_Bip_L_Hand"]), true),
            (rArm, rFore, node(["RightHand", "J_Bip_R_Hand"]), false)
        ]
        for side in sides {
            guard let arm = side.arm, let tip = side.tip else { continue }
            // 基准：下垂位
            var base = SCNVector3(0, 0, 0)
            chanAdd(&base, chArmLower, 1.45, left: side.left)
            arm.eulerAngles = base
            side.fore?.eulerAngles = SCNVector3(0, 0, 0)
            let basePos = forwardSpace(tip)

            // 摆臂轴：手向前（+Z）且不抬升
            var bestSwing = (score: CGFloat(-1e9), axis: 0, sign: CGFloat(1))
            for axis in 0...2 {
                for sign: CGFloat in [1.0, -1.0] {
                    var e = base
                    applyDelta(&e, axis, sign * 0.5)
                    arm.eulerAngles = e
                    let p = forwardSpace(tip)
                    let score = (p.z - basePos.z) - 1.2 * abs(p.y - basePos.y) - 1.5 * abs(p.x - basePos.x)
                    if score > bestSwing.score { bestSwing = (score, axis, sign) }
                }
            }
            arm.eulerAngles = base
            let swingAx = AxSig(axis: bestSwing.axis, sign: bestSwing.sign)

            // 屈肘轴：前臂向前收
            var bestElbow = (score: CGFloat(-1e9), axis: 0, sign: CGFloat(1))
            if let fore = side.fore {
                for axis in 0...2 {
                    for sign: CGFloat in [1.0, -1.0] {
                        var fe = SCNVector3(0, 0, 0)
                        applyDelta(&fe, axis, sign * 0.5)
                        fore.eulerAngles = fe
                        let p = forwardSpace(tip)
                        let score = (p.z - basePos.z) - 1.0 * abs(p.y - basePos.y) - 1.5 * abs(p.x - basePos.x)
                        if score > bestElbow.score { bestElbow = (score, axis, sign) }
                    }
                }
                fore.eulerAngles = SCNVector3(0, 0, 0)
            }
            let elbowAx = AxSig(axis: bestElbow.axis, sign: bestElbow.sign)

            if side.left { axSwingL = swingAx; axElbowL = elbowAx }
            else { axSwingR = swingAx; axElbowR = elbowAx }

            // 归位
            arm.eulerAngles = SCNVector3(0, 0, 0)
        }
    }

    private func applyDelta(_ e: inout SCNVector3, _ axis: Int, _ v: CGFloat) {
        switch axis {
        case 0: e.x += v
        case 1: e.y += v
        default: e.z += v
        }
    }

    // MARK: 步态关节轴（骨盆偏航/侧倾、踝跖屈）——init 时探测标定，两套骨骼命名通用

    private struct AxisChan { var axis = 0; var sign: CGFloat = 1 }
    /// +值 = 左侧髋向前送（骨盆横轴转动）
    private var hipsYaw = AxisChan(axis: 1, sign: 1)
    /// +值 = 左髋下沉（骨盆额状轴侧倾）
    private var hipsRoll = AxisChan(axis: 0, sign: 1)
    /// +值 = 跖屈（绷脚尖/蹬地）
    private var footPlantarL = AxisChan(axis: 0, sign: 1)
    private var footPlantarR = AxisChan(axis: 0, sign: 1)
    /// +值 = 低头/前倾（头顶前移）。**两套骨骼符号相反**，init 时实测。
    private var headPitch = AxisChan(axis: 0, sign: 1)
    private var neckPitch = AxisChan(axis: 0, sign: 1)

    // MARK: 绑定姿势（bind pose）基线
    //
    // **这是「头往后仰」的真正根因。**
    // VRM 的绑定姿势里 Head / Neck / Chest 都带着非零旋转，例如 UserAvatar：
    //   J_Bip_C_Neck      euler.x = +0.458 (≈26°)
    //   J_Bip_C_UpperChest euler.x = -0.216
    //   J_Bip_C_Head      euler.x = -0.109
    // 而早期姿势函数直接 `node.eulerAngles = (x, 0, 0)` **覆盖**这些值，
    // 等于把脖子的 26° 绑定旋转换成 2.6°，头部骨架被拧到另一个方向 ——
    // 于是无论怎么调 head 的数值，头都显得后仰。
    // 正确做法：姿势 = 绑定姿势 + 增量（与 `bestAxis` 标定同一套语义）。
    private var restHead = SCNVector3Zero
    private var restNeck = SCNVector3Zero

    /// 头顶方向在**角色空间**里的前倾分量（sin 值，+ = 头顶朝前，− = 后仰）。
    ///
    /// 用骨骼本地 +Y（头顶方向）推到 modelRoot 空间取 z 分量。
    /// 这是与模型无关的绝对量：不管骨骼正 X 是抬头还是低头、绑定姿势怎么歪，
    /// 都能直接读出「头现在仰了多少度」。
    private func crownUpZ() -> CGFloat {
        guard let head else { return 0 }
        let v = modelRoot.convertVector(SCNVector3(0, 1, 0), from: head)
        let len = sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
        guard len > 1e-5 else { return 0 }
        return CGFloat(v.z / len)
    }

    /// 把头部俯仰解到目标前倾角：`d(up.z)/d(pitch) ≈ cos ≈ 1`，牛顿步两次足够。
    ///
    /// 目标值以「头顶相对竖直」定义，因此父级（颈/胸/骨盆）怎么动都会被自动补偿，
    /// 走路时躯干摆动也不会再带着头一起前后点头。
    private func solveHeadTilt(target: CGFloat, base: CGFloat, yaw: CGFloat = 0, roll: CGFloat = 0) {
        guard let head else { return }
        var pitch = base
        for _ in 0..<3 {
            var e = restHead
            applyAxis(&e, headPitch, pitch)
            e.y += yaw
            e.z += roll
            head.eulerAngles = e
            let err = target - crownUpZ()
            if abs(err) < 0.0015 { break }
            pitch += err
        }
    }

    /// 绑定姿势 + 增量（颈/胸用），避免覆盖掉 VRM 的绑定旋转
    private func setDelta(
        _ n: SCNNode?, rest: SCNVector3, chan: AxisChan, value: CGFloat,
        y: CGFloat = 0, z: CGFloat = 0
    ) {
        guard let n else { return }
        var e = rest
        applyAxis(&e, chan, value)
        e.y += y
        e.z += z
        n.eulerAngles = e
    }

    private func applyAxis(_ e: inout SCNVector3, _ c: AxisChan, _ v: CGFloat) {
        switch c.axis {
        case 0: e.x += v * c.sign
        case 1: e.y += v * c.sign
        default: e.z += v * c.sign
        }
    }

    /// 静止 T-pose 下探测骨盆与踝的实际欧拉轴/符号（与摆臂标定同思路，Mixamo/J_Bip 都成立）
    private func calibrateGaitJoints() {
        guard let hips = hips, let lSh = lArm, let rSh = rArm else { return }

        // 偏航：+y 旋转后左肩前移(+z) → sign=+1（语义：+ = 左侧向前）
        hips.eulerAngles = SCNVector3(0, 0.4, 0)
        let lz = rootSpacePos(lSh).z
        hips.eulerAngles = SCNVector3(0, 0, 0)
        hipsYaw = AxisChan(axis: 1, sign: lz >= 0 ? 1 : -1)

        // 侧倾：在 x/z 两轴里找能造成左右肩高度差的轴；+旋转若抬高左肩则 sign=-1（语义：+ = 左髋下沉）
        var roll = AxisChan(axis: 0, sign: 1)
        var rollScore: Float = 0
        for axis in [0, 2] {
            var e = SCNVector3(0, 0, 0)
            if axis == 0 { e.x = 0.35 } else { e.z = 0.35 }
            hips.eulerAngles = e
            let dy = rootSpacePos(lSh).y - rootSpacePos(rSh).y
            hips.eulerAngles = SCNVector3(0, 0, 0)
            if abs(dy) > abs(rollScore) {
                roll = AxisChan(axis: axis, sign: dy > 0 ? -1 : 1)
                rollScore = dy
            }
        }
        hipsRoll = roll

        // 踝跖屈轴：找让脚尖(Toe)下沉最多的轴与符号
        if let lFoot = lFoot {
            footPlantarL = calibrateFootAxis(lFoot, toeNames: ["LeftToeBase", "J_Bip_L_ToeBase", "J_Bip_L_Toe"])
        }
        if let rFoot = rFoot {
            footPlantarR = calibrateFootAxis(rFoot, toeNames: ["RightToeBase", "J_Bip_R_ToeBase", "J_Bip_R_Toe"])
        }
    }

    private func calibrateFootAxis(_ foot: SCNNode, toeNames: [String]) -> AxisChan {
        let toeNode = node(toeNames)
            ?? foot.childNodes.first(where: { ($0.name ?? "").lowercased().contains("toe") })
            ?? foot.childNodes.first
        guard let toe = toeNode else { return AxisChan(axis: 0, sign: 1) }
        let baseY = rootSpacePos(toe).y
        var best = AxisChan(axis: 0, sign: 1)
        var bestScore: Float = 0
        for axis in 0...2 {
            var e = SCNVector3(0, 0, 0)
            switch axis {
            case 0: e.x = 0.5
            case 1: e.y = 0.5
            default: e.z = 0.5
            }
            foot.eulerAngles = e
            let dy = rootSpacePos(toe).y - baseY
            foot.eulerAngles = SCNVector3(0, 0, 0)
            if abs(dy) > abs(bestScore) {
                // 脚尖下沉（y 变小）= 跖屈 → sign=+1
                best = AxisChan(axis: axis, sign: dy < 0 ? 1 : -1)
                bestScore = dy
            }
        }
        return best
    }

    /// 单轴单符号扫描：返回让 `measure` 最大的 (轴, 符号)。
    /// 试完立刻还原关节，不留副作用。
    private func bestAxis(
        joint: SCNNode,
        amplitude: CGFloat,
        measure: () -> CGFloat
    ) -> (axis: Int, sign: CGFloat) {
        let rest = joint.eulerAngles
        var best = (score: -CGFloat.greatestFiniteMagnitude, axis: 0, sign: CGFloat(1))
        for axis in 0...2 {
            for sign: CGFloat in [1.0, -1.0] {
                var e = rest
                applyDelta(&e, axis, sign * amplitude)
                joint.eulerAngles = e
                let s = measure()
                if s > best.score { best = (s, axis, sign) }
                joint.eulerAngles = rest
            }
        }
        return (best.axis, best.sign)
    }

    /// 大腿「向前摆」与膝「屈曲」的真实本地轴与符号 —— 用几何事实探测，不猜。
    ///
    /// 判据：
    /// - 抬大腿 → 脚在角色空间里向 +z 走；
    /// - 屈膝   → 脚向后(−z)**且**向上(+y)（只判 z 会选中让小腿自转的 Y 轴，
    ///   膝盖看起来完全不弯 —— 这正是之前的 bug）。
    private func calibrateLegAxes() {
        guard let lu = lUpLeg, let ll = lLeg, let lf = lFoot,
              let ru = rUpLeg, let rl = rLeg, let rf = rFoot
        else { return }

        let footL = rootSpacePos(lf)
        let footR = rootSpacePos(rf)
        let thighL = bestAxis(joint: lu, amplitude: 0.5) {
            CGFloat(self.rootSpacePos(lf).z - footL.z)
        }
        let thighR = bestAxis(joint: ru, amplitude: 0.5) {
            CGFloat(self.rootSpacePos(rf).z - footR.z)
        }

        let kneeL = bestAxis(joint: ll, amplitude: 0.9) {
            let p = self.rootSpacePos(lf)
            return CGFloat((footL.z - p.z) + 0.6 * (p.y - footL.y))
        }
        let kneeR = bestAxis(joint: rl, amplitude: 0.9) {
            let p = self.rootSpacePos(rf)
            return CGFloat((footR.z - p.z) + 0.6 * (p.y - footR.y))
        }

        chThighFwd = Chan(axis: thighL.axis, sL: thighL.sign, sR: thighR.sign)
        chKneeBend = Chan(axis: kneeL.axis, sL: kneeL.sign, sR: kneeR.sign)
    }

    /// 坐姿用的「放下 / 前摆 / 屈肘」三通道 —— 同样实测。
    ///
    /// 硬编码的 J_Bip 表把前摆与屈肘都指向 Y 轴（上臂的自转轴），
    /// 于是坐下打字时手臂会横着戳向身后。走路用的是几何 from-to 摆臂
    /// （`setArmsNatural`），不经过这三条通道，所以只有坐姿会露馅。
    private func calibrateSeatedArmChannels() {
        typealias Sig = (axis: Int, sign: CGFloat)
        var lowerL: Sig = (0, 1), lowerR: Sig = (0, 1)
        var fwdL: Sig = (0, 1), fwdR: Sig = (0, 1)
        var elbL: Sig = (0, 1), elbR: Sig = (0, 1)

        func side(_ left: Bool, _ arm: SCNNode?, _ fore: SCNNode?, _ hand: SCNNode?) {
            guard let arm, let fore, let hand else { return }
            let restArm = arm.eulerAngles
            let restFore = fore.eulerAngles

            // 1) 放下：手降到最低
            let lower = bestAxis(joint: arm, amplitude: 1.2) { CGFloat(-self.rootSpacePos(hand).y) }

            // 2) 保持放下，测前摆：手往前(+z)
            var lowered = restArm
            applyDelta(&lowered, lower.axis, lower.sign * 1.45)
            arm.eulerAngles = lowered
            let baseZ = rootSpacePos(hand).z
            let fwd = bestAxis(joint: arm, amplitude: 0.5) {
                CGFloat(self.rootSpacePos(hand).z - baseZ)
            }

            // 3) 屈肘：手向前收
            let elb = bestAxis(joint: fore, amplitude: 0.9) { CGFloat(self.rootSpacePos(hand).z) }

            arm.eulerAngles = restArm
            fore.eulerAngles = restFore
            if left { lowerL = lower; fwdL = fwd; elbL = elb }
            else { lowerR = lower; fwdR = fwd; elbR = elb }
        }
        side(true, lArm, lFore, node(["LeftHand", "J_Bip_L_Hand"]))
        side(false, rArm, rFore, node(["RightHand", "J_Bip_R_Hand"]))

        chArmLower = Chan(axis: lowerL.axis, sL: lowerL.sign, sR: lowerR.sign)
        chArmFwd = Chan(axis: fwdL.axis, sL: fwdL.sign, sR: fwdR.sign)
        chElbowFwd = Chan(axis: elbL.axis, sL: elbL.sign, sR: elbR.sign)
    }

    /// 头部/颈部的「低头」轴与符号 —— 判据是**头顶往角色前方(+z)走**。
    ///
    /// 两套 VRM 骨骼的正 X 含义相反（UserAvatar 的 +X = 低头，Alicia 的 −X = 低头），
    /// 再叠加各自不同的绑定姿势，硬编码必然在换模型后变成仰头。所以实测。
    private func calibrateHeadPitch() {
        guard let headNode = head, let neckNode = neck else { return }
        let base = crownUpZ()

        let h = bestAxis(joint: headNode, amplitude: 0.30) { crownUpZ() - base }
        headPitch = AxisChan(axis: h.axis, sign: h.sign)

        let n = bestAxis(joint: neckNode, amplitude: 0.30) { crownUpZ() - base }
        neckPitch = AxisChan(axis: n.axis, sign: n.sign)
    }

    /// 量脚底探针（静止姿态下，脚底在 y=0）
    ///
    /// 把「脚跟 / 脚尖」在世界空间的落点反变换回脚骨本地空间，之后任何姿势下
    /// 都能用 `simdWorldTransform` 把它们推回世界空间，从而求出脚底最低点。
    /// 这是地面接触求解的基础：不靠固定的骨盆正弦，而靠几何事实。
    private func measureSoleProbes() {
        func probes(_ foot: SCNNode?, _ toe: SCNNode?) -> (heel: simd_float3, toe: simd_float3)? {
            guard let foot else { return nil }
            let inv = foot.simdWorldTransform.inverse
            let a = foot.worldPosition
            let heel = inv * SIMD4<Float>(Float(a.x), 0, Float(a.z), 1)
            let t = toe?.worldPosition ?? a
            let tip = inv * SIMD4<Float>(Float(t.x), 0, Float(t.z), 1)
            return (simd_make_float3(heel), simd_make_float3(tip))
        }
        soleProbeL = probes(lFoot, lToe)
        soleProbeR = probes(rFoot, rToe)
    }

    /// 当前姿势下脚底最低点的世界高度
    private func soleLowestY(
        _ foot: SCNNode?,
        _ probe: (heel: simd_float3, toe: simd_float3)?
    ) -> CGFloat {
        guard let foot, let probe else { return 0 }
        let m = foot.simdWorldTransform
        let h = m * SIMD4<Float>(probe.heel, 1)
        let t = m * SIMD4<Float>(probe.toe, 1)
        return CGFloat(min(h.y, t.y))
    }

    // MARK: 步态曲线（单位：度；u=0 = 该腿足跟触地，u=0.6 = 离地）
    //
    // 数值取自人体步态周期的标准相位（Winter《Biomechanics and Motor Control of Human Gait》）：
    // 髋 +25°(触地) → −19°(支撑末) → +25°；屈膝支撑相 <5°、摆动相峰值 60°；
    // 踝触地背屈 −5°、蹬地跖屈 +22°、摆动相背屈清地。
    // 三个表的关键在于**互相的相位关系**，单看某一列都会调成机器人。

    private static let hipCurve: [(CGFloat, CGFloat)] = [
        (0.00, 25), (0.10, 19), (0.25, 2), (0.42, -13), (0.55, -19),
        (0.66, -10), (0.78, 10), (0.90, 23), (0.97, 25)
    ]
    private static let kneeCurve: [(CGFloat, CGFloat)] = [
        (0.00, 5), (0.08, 17), (0.18, 7), (0.32, 3), (0.45, 4),
        (0.55, 16), (0.63, 40), (0.70, 60), (0.78, 46), (0.86, 24), (0.94, 8)
    ]
    private static let ankleCurve: [(CGFloat, CGFloat)] = [
        (0.00, -5), (0.07, 1), (0.20, 1), (0.32, -4), (0.44, 3),
        (0.52, 12), (0.60, 22), (0.67, 6), (0.74, -8), (0.82, -12), (0.90, -8)
    ]

    private static func wrap01(_ v: CGFloat) -> CGFloat {
        let r = v.truncatingRemainder(dividingBy: 1)
        return r < 0 ? r + 1 : r
    }

    /// 环绕 Catmull-Rom（关键帧首尾相接，保证周期边界处一阶连续）
    private static func sample(_ keys: [(CGFloat, CGFloat)], _ u: CGFloat) -> CGFloat {
        let uu = wrap01(u)
        let n = keys.count
        var i = 0
        for k in 0..<n where keys[k].0 <= uu { i = k }
        let t0 = keys[i].0
        let t1 = i + 1 < n ? keys[i + 1].0 : keys[0].0 + 1
        let t = (uu - t0) / max(1e-6, t1 - t0)
        let p0 = keys[(i - 1 + n) % n].1
        let p1 = keys[i].1
        let p2 = keys[(i + 1) % n].1
        let p3 = keys[(i + 2) % n].1
        let t2 = t * t, t3 = t2 * t
        return 0.5 * (2 * p1 + (-p0 + p2) * t
                      + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                      + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
    }

    private static func gaitHip(_ u: CGFloat) -> CGFloat { sample(hipCurve, u) * .pi / 180 }
    private static func gaitKnee(_ u: CGFloat) -> CGFloat { sample(kneeCurve, u) * .pi / 180 }
    private static func gaitAnkle(_ u: CGFloat) -> CGFloat { sample(ankleCurve, u) * .pi / 180 }

    // MARK: from-to 几何摆臂（对任意骨骼布局精确成立，不做任何轴假设）
    //
    // 原理：量出静止位上臂实际指向 v0，构造"指向正下方(微外张)"的
    // from-to 四元数 qDelta；摆臂 = 绕 modelRoot X 轴的附加旋转；
    // 最后共轭到骨骼本地系（local = parentQ⁻¹ · worldNew）。
    // 屈肘同理：前臂目标方向 = 上臂方向绕 X 轴向前弯 elbow 弧度。

    private struct ArmCache {
        var arm: SCNNode
        var fore: SCNNode?
        /// 锁骨（肩骨）。绑定姿势是 T-pose，手臂要放下 60° 以上；锁骨若一动不动，
        /// 袖根和三角肌那一圈顶点就会被扯成一片扁平的"翅膀"。让它跟随一部分角度。
        var shoulder: SCNNode?
        var shoulderParentQ: simd_quatf
        var shoulderRestLocal: simd_quatf
        var restLocal: simd_quatf
        var restForeLocal: simd_quatf
        var parentQ: simd_quatf
        var sideSign: Float
        /// 静止位上臂实际指向（modelRoot 空间）——只测一次，绝不重测
        var v0Rest: simd_float3
        /// 肩关节到腕的距离（T-pose 下量的），算手臂张开量要用
        var armLen: Float
    }
    private var armCaches: [ArmCache] = []
    /// 当前下装在手扫过的高度带上的最宽半径。nil = 没量到，按默认垂放。
    /// 由 `applyAppearance` 写入，`setArmsNatural` 每帧读。
    private var armClearance: CGFloat?

    private static func worldQuat(_ n: SCNNode) -> simd_quatf {
        let t = n.simdWorldTransform
        return simd_quatf(simd_float3x3(
            columns: (simd_make_float3(t.columns.0.x, t.columns.0.y, t.columns.0.z),
                      simd_make_float3(t.columns.1.x, t.columns.1.y, t.columns.1.z),
                      simd_make_float3(t.columns.2.x, t.columns.2.y, t.columns.2.z))))
    }

    private func buildArmCaches() {
        let pairs: [(SCNNode?, SCNNode?, SCNNode?, Float)] = [
            (lArm, lFore, node(["LeftHand", "J_Bip_L_Hand"]), 1),
            (rArm, rFore, node(["RightHand", "J_Bip_R_Hand"]), -1)
        ]
        armCaches = []
        for (arm, fore, hand, sideSign) in pairs {
            guard let arm else { continue }
            let worldQ = Self.worldQuat(arm)
            let parentQ = worldQ * arm.simdOrientation.inverse
            let v0: simd_float3
            var armLen: Float = 0.50
            if let hand {
                let a = rootSpacePos(arm)
                let h = rootSpacePos(hand)
                v0 = simd_normalize(h - a)
                armLen = max(simd_length(h - a), 0.2)
            } else {
                v0 = simd_make_float3(Float(sideSign), 0, 0)
            }
            let idQ = simd_quatf(angle: 0, axis: simd_make_float3(1, 0, 0))
            let shNode = sideSign > 0
                ? node(["LeftShoulder", "J_Bip_L_Shoulder"])
                : node(["RightShoulder", "J_Bip_R_Shoulder"])
            var shParentQ = idQ
            var shRest = idQ
            if let sh = shNode {
                shParentQ = Self.worldQuat(sh) * sh.simdOrientation.inverse
                shRest = sh.simdOrientation
            }
            armCaches.append(ArmCache(
                arm: arm,
                fore: fore,
                shoulder: shNode,
                shoulderParentQ: shParentQ,
                shoulderRestLocal: shRest,
                restLocal: arm.simdOrientation,
                restForeLocal: fore?.simdOrientation ?? simd_quatf(angle: 0, axis: simd_make_float3(1, 0, 0)),
                parentQ: parentQ,
                sideSign: sideSign,
                v0Rest: v0,
                armLen: armLen
            ))
        }
    }

    private func rootSpacePos(_ n: SCNNode) -> simd_float3 {
        let p = modelRoot.convertPosition(n.worldPosition, from: nil)
        return simd_make_float3(Float(p.x), Float(p.y), Float(p.z))
    }

    /// 自然手臂：垂直下放（与腿一致，微外张 4°）+ 矢状面摆臂 + 前向屈肘
    private func setArmsNatural(swingL: CGFloat, swingR: CGFloat, elbowL: CGFloat, elbowR: CGFloat) {
        // 诊断用：保持 T-pose，隔离「手臂下垂」这一步本身造成的形变。
        if ProcessInfo.processInfo.environment["VROID_NOARM"] == "1" { return }
        let swings: [CGFloat] = [swingL, swingR]
        let elbows: [CGFloat] = [elbowL, elbowR]
        let elbowOverride = ProcessInfo.processInfo.environment["VROID_ELBOW"].flatMap { Double($0) }
        for (idx, cache) in armCaches.enumerated() {
            let swing = swings[idx]
            let elbow = elbowOverride.map { CGFloat($0) } ?? elbows[idx]
            let handNode = cache.sideSign > 0
                ? node(["LeftHand", "J_Bip_L_Hand"])
                : node(["RightHand", "J_Bip_R_Hand"])
            guard let hand = handNode else { continue }

            // 前臂先归位到静止，保证后续测量的手位 = 当前上臂 × 静止前臂
            cache.fore?.simdOrientation = cache.restForeLocal

            // 静止垂放：外张到「手落在下装轮廓外」+ 向前(+Z)约 12°。
            //
            // 外张量不是拍脑袋的角度，是解出来的。手在胯侧扫过的那一带最宽半径是 R，
            // 腕的横坐标就必须 ≥ R + 余量：
            //   腕横坐标 = 肩横坐标 + L·sinθ
            // L 是肩到腕的距离。百褶裙褶尖 R=0.239，解得 θ≈21°；裤子 R≈0.15，
            // 解出来跟自然垂放一样，穿裤子时手臂不会无端端叉开。
            //
            // 肩宽用**常量**而不是实时量：走路时骨盆侧倾，左右肩能差 8mm，
            // 拿实时值去解，左右张开量会差成 16.8° / 5.9°，看着像半边瘫。
            //
            // 摆臂绕 modelRoot 的 X 轴转，横向坐标不变，所以这里定下的余量
            // 在整个步态周期里都成立。
            let fwd: Float = 0.22
            let shoulderHalf: Float = 0.085
            var lateral = Float(cache.sideSign) * 0.15
            if let clear = armClearance {
                let need = Float(clear + 0.048) - shoulderHalf
                if need > 0 {
                    // 解 L·d/√(d²+1+fwd²) = need
                    let l2 = cache.armLen * cache.armLen
                    let denom = l2 - need * need
                    if denom > 1e-4 {
                        let d = need * (1 + fwd * fwd).squareRoot() / denom.squareRoot()
                        lateral = Float(cache.sideSign) * max(d, 0.15)
                    }
                }
            }
            let v1 = simd_normalize(simd_make_float3(lateral, -1, fwd))
            if ProcessInfo.processInfo.environment["VROID_ARMDBG"] == "1" {
                print(String(format: "  ARM side=%.0f lateral=%.3f v0=(%.3f,%.3f,%.3f) swing=%.3f elbow=%.3f",
                             cache.sideSign, lateral,
                             cache.v0Rest.x, cache.v0Rest.y, cache.v0Rest.z,
                             Float(swing), Float(elbow)))
            }

            // v0 用 init 时缓存的静止指向（绝不从当前姿势重测）
            var worldNew = simd_quatf(from: cache.v0Rest, to: v1)
            worldNew = simd_quatf(angle: Float(swing), axis: simd_make_float3(1, 0, 0)) * worldNew

            // 锁骨跟随：T-pose 到垂放要转 60° 以上，锁骨不动的话袖根那圈顶点
            // 会被扯成一片扁平的"翅膀"。让锁骨转一部分，形变就分散到两段上。
            //
            // 跟随量不能 1:1 —— 锁骨是连在胸口的，转满等于整条手臂从胸口长出来，
            // 腋下会塌成一条线。0.35 是"翅膀收掉、腋下还有厚度"的折中。
            //
            // 锁骨一转，手臂的父节点朝向就变了，所以上臂的局部旋转要**反着补回来**，
            // 否则手臂最终指向会跟着偏 —— 下面的 `partial.inverse` 就是补这一下。
            let follow: Float = Float(
                Double(ProcessInfo.processInfo.environment["VROID_SHOULDER"] ?? "") ?? 0.35)
            let idQ = simd_quatf(angle: 0, axis: simd_make_float3(1, 0, 0))
            var armWorld = worldNew
            if let sh = cache.shoulder {
                let partial = simd_slerp(idQ, worldNew, follow)
                sh.simdOrientation = cache.shoulderParentQ.inverse * partial
                    * cache.shoulderParentQ * cache.shoulderRestLocal
                armWorld = partial.inverse * worldNew
            }
            let localNew = cache.parentQ.inverse * armWorld * cache.parentQ * cache.restLocal
            cache.arm.simdOrientation = localNew

            // 锁骨动了以后肩关节的位置也变了，肘部要按新位置重算
            let armPos2 = rootSpacePos(cache.arm)

            if let fore = cache.fore {
                let forePos = rootSpacePos(fore)
                let handNow = rootSpacePos(hand)
                let elbowWorldQ = Self.worldQuat(cache.arm)
                let elbowParentQ = elbowWorldQ * cache.arm.simdOrientation.inverse
                let upperDir = simd_normalize(forePos - armPos2)
                let bend = simd_quatf(angle: -Float(elbow), axis: simd_make_float3(1, 0, 0))
                let v0f = simd_normalize(handNow - forePos)
                let v1f = bend.act(upperDir)
                let qDeltaF = simd_quatf(from: v0f, to: v1f)
                let localF = elbowParentQ.inverse * qDeltaF * elbowParentQ * cache.restForeLocal
                fore.simdOrientation = localF
            }
        }
    }

    private func setArm(lower: CGFloat, fwdL: CGFloat, fwdR: CGFloat) {
        var le = SCNVector3(0, 0, 0)
        chanAdd(&le, chArmLower, lower, left: true)
        chanAdd(&le, chArmFwd, fwdL, left: true)
        lArm?.eulerAngles = le
        var re = SCNVector3(0, 0, 0)
        chanAdd(&re, chArmLower, lower, left: false)
        chanAdd(&re, chArmFwd, fwdR, left: false)
        rArm?.eulerAngles = re
    }

    private func setElbow(fwdL: CGFloat, fwdR: CGFloat) {
        var le = SCNVector3(0, 0, 0)
        chanAdd(&le, chElbowFwd, fwdL, left: true)
        lFore?.eulerAngles = le
        var re = SCNVector3(0, 0, 0)
        chanAdd(&re, chElbowFwd, fwdR, left: false)
        rFore?.eulerAngles = re
    }

    private func setThigh(fwdL: CGFloat, fwdR: CGFloat) {
        var le = SCNVector3(0, 0, 0)
        chanAdd(&le, chThighFwd, fwdL, left: true)
        lUpLeg?.eulerAngles = le
        var re = SCNVector3(0, 0, 0)
        chanAdd(&re, chThighFwd, fwdR, left: false)
        rUpLeg?.eulerAngles = re
    }

    private func setKnee(bendL: CGFloat, bendR: CGFloat) {
        var le = SCNVector3(0, 0, 0)
        chanAdd(&le, chKneeBend, bendL, left: true)
        lLeg?.eulerAngles = le
        var re = SCNVector3(0, 0, 0)
        chanAdd(&re, chKneeBend, bendR, left: false)
        rLeg?.eulerAngles = re
    }

    // MARK: - 状态机入口（与 Character3DRig 同签名）

    // MARK: - 镜像穿衣镜支持

    /// 把另一个 VRM rig 的骨骼姿态按骨骼名拷贝过来。
    /// 镜子用独立场景渲染自己的 VRM 实例，靠这个同步姿势，
    /// 不触碰主场景（避免主视图渲染线程闪烁）。
    func adoptPose(of source: VRMAvatarRig) {
        modelRoot.position = source.modelRoot.position
        modelRoot.eulerAngles = source.modelRoot.eulerAngles
        for (name, node) in bone {
            if let src = source.bone[name] {
                node.position = src.position
                node.eulerAngles = src.eulerAngles
            }
        }
    }

    /// 坐姿整体下沉量（穿衣镜取景跟随用）
    var rootSinkY: CGFloat { CGFloat(modelRoot.position.y) }

    private var gaitBlend: CGFloat = 0
    private var lastAnimTime: Double?

    func updateAnimation(
        isWalking: Bool,
        isSitting: Bool,
        isWorking: Bool,
        walkPhase: Double,
        time: Double
    ) {
        let dt = lastAnimTime.map { min(0.1, max(0.001, time - $0)) } ?? 0.016
        lastAnimTime = time

        if isSitting {
            gaitBlend = 0
            applySeated(isWorking: isWorking, time: time)
            return
        }
        // 调试钩子：-gaitDemo 启动参数 = 原地循环走路（截帧验证步态用）
        let demoWalk = ProcessInfo.processInfo.arguments.contains("-gaitDemo")
        let walking = isWalking || demoWalk
        let phase = demoWalk ? time * Self.demoPhaseRate : walkPhase
        // 起停渐变：步态幅度权重 0↔1（约 0.4s 收敛），消除走↔站的姿势跳变
        let target: CGFloat = walking ? 1 : 0
        gaitBlend += (target - gaitBlend) * min(1, CGFloat(dt) * 8)
        if !walking && gaitBlend <= 0.01 {
            gaitBlend = 0
            applyIdle(time: time)
        } else {
            applyWalk(phase: CGFloat(phase), blend: gaitBlend, time: time)
        }
    }

    /// 调试用原地循环速率：与 `HomeWorld.walkPhaseRate` 同一口径（地速/步幅 × 2π）
    static let demoPhaseRate: Double = 2 * Double.pi * 1.35 / 1.26

    // MARK: 头顶前倾目标角（弧度，sin 值口径；+ = 头顶朝前）
    //
    // 人体放松站立时头部本来就略前倾（头顶比耳道靠前 3~5°），不是绝对竖直。
    // 这三个数是**绝对目标**，由 `solveHeadTilt` 逐帧解算，与模型无关。
    /// 站立/待机：约 3.4° 前倾
    private static let idleHeadTilt: CGFloat = 0.060
    /// 行走：约 4.0°，比静止再低一点，视线落在前方地面
    private static let walkHeadTilt: CGFloat = 0.070
    /// 坐下工作：约 10°，低头看键盘/桌面
    private static let workHeadTilt: CGFloat = 0.175
    /// 坐下休息：约 3.4°
    private static let restHeadTilt: CGFloat = 0.060

    /// 站立体闲：呼吸 + 轻微歪头，手臂自然下垂（T-pose 收臂）
    private func applyIdle(time t: Double) {
        modelRoot.position = SCNVector3(0, 0, 0)
        hips?.eulerAngles = SCNVector3(0, 0, 0)

        let breath = CGFloat(sin(t * 2.0)) * 0.02
        setEuler(spine, breath)
        // 头：先按绑定姿势 + 小幅前倾，再用 `solveHeadTilt` 把**绝对**头顶前倾角
        // 解到目标值。这样模型自带的 6.6° 仰头会被真正抵消，而不是像以前那样
        // 只是把数值从 0.02 调到 0.09（净效果只有 1°，肉眼看不出变化）。
        setDelta(neck, rest: restNeck, chan: neckPitch, value: 0.02)
        solveHeadTilt(
            target: Self.idleHeadTilt,
            base: 0.02,
            yaw: CGFloat(sin(t * 0.8)) * 0.10,
            roll: 0.015
        )

        // 手臂完全垂直（与腿部垂直度一致），肘部微屈
        setArmsNatural(swingL: 0, swingR: 0, elbowL: 0.12, elbowR: 0.12)

        setEuler(lUpLeg, 0)
        setEuler(rUpLeg, 0)
        setEuler(lLeg, 0)
        setEuler(rLeg, 0)
        setEuler(lFoot, 0)
        setEuler(rFoot, 0)
    }

    /// 行走步态（人体步态周期）：一个周期 = 左右各一步，相位 0 = **左脚足跟触地**。
    ///
    /// 三条硬约束（离线 `vrmcheck gaitnum` 逐相位可量）：
    /// 1. 至少一只脚始终贴地 —— 骨盆高度由脚底最低点反推，不再用 sin 硬凑起伏。
    ///    原来的固定起伏 ±1.2cm 远小于劈腿抬升（±7cm），于是双脚全程浮空，
    ///    看起来像在冰面上滑。
    /// 2. 屈膝峰值落在摆动相中段，支撑相膝盖接近伸直（<10°）。
    /// 3. 足跟触地背屈 → 放平 → 蹬地跖屈 → 摆动相背屈清地。
    ///
    /// g = 步态幅度权重（0=idle，1=全步态），起停时连续过渡。
    private func applyWalk(phase p: CGFloat, blend g: CGFloat, time t: Double) {
        let u = Self.wrap01(p / (.pi * 2))
        let uL = u
        let uR = Self.wrap01(u + 0.5)
        let theta = u * 2 * .pi          // 骨盆/躯干的周期相位
        let c = cos(theta)
        let s = sin(theta)

        // 骨盆：横轴转动（摆动侧髋前送，±4.3°）+ 额状轴侧倾（摆动侧髋下沉，±3.2°）
        let yaw = 0.075 * c * g
        let roll = -0.055 * s * g
        var he = SCNVector3(0, 0, 0)
        applyAxis(&he, hipsYaw, yaw)
        applyAxis(&he, hipsRoll, roll)
        hips?.eulerAngles = he

        // 躯干：微前倾 + 肩轴反向转体；头用绝对目标解算，避免被躯干摆动带成点头
        setEuler(spine, 0.03 * g, -yaw * 0.75, 0)
        let idleHeadYaw = CGFloat(sin(t * 0.8)) * 0.1 * (1 - g)
        setDelta(neck, rest: restNeck, chan: neckPitch, value: 0.02 + 0.010 * g)
        solveHeadTilt(
            target: Self.idleHeadTilt + (Self.walkHeadTilt - Self.idleHeadTilt) * g,
            base: 0.02,
            yaw: -yaw * 0.35 + idleHeadYaw,
            roll: 0.015
        )

        // 腿：髋屈伸 / 屈膝 / 踝滚动
        setThigh(fwdL: Self.gaitHip(uL) * g, fwdR: Self.gaitHip(uR) * g)
        setKnee(bendL: Self.gaitKnee(uL) * g, bendR: Self.gaitKnee(uR) * g)
        setFoot(lFoot, chan: footPlantarL, plantar: Self.gaitAnkle(uL) * g)
        setFoot(rFoot, chan: footPlantarR, plantar: Self.gaitAnkle(uR) * g)

        // 落地：先归零再量脚底最低点，把最低的那只脚压到 y=0。
        // 走路时永远至少一只脚着地，所以这一步同时给出了正确的骨盆起伏
        // （双支撑最低、单支撑最高，一周期两次）。
        modelRoot.position.x = 0.016 * s * g
        modelRoot.position.y = 0
        let lowest = min(soleLowestY(lFoot, soleProbeL), soleLowestY(rFoot, soleProbeR))
        modelRoot.position.y = -lowest

        // 摆臂：与同侧腿反相（swing 正值 = 向后），前摆侧屈肘加深
        let swing = 0.30 * c * g
        setArmsNatural(
            swingL: swing, swingR: -swing,
            elbowL: 0.12 + 0.22 * max(0, -c) * g,
            elbowR: 0.12 + 0.22 * max(0, c) * g
        )
    }

    private func setFoot(_ n: SCNNode?, chan: AxisChan, plantar: CGFloat) {
        guard let n else { return }
        var e = SCNVector3(0, 0, 0)
        applyAxis(&e, chan, plantar)
        n.eulerAngles = e
    }

    /// 坐姿：髋膝各约 90°，脚掌落地；工作时前倾 + 双手伸向桌面
    private func applySeated(isWorking: Bool, time t: Double) {
        // 整体下沉：站立髋高 → 椅面髋高
        modelRoot.position.y = -CGFloat(standHipsY - seatedHipsY)
        modelRoot.position.x = 0
        hips?.eulerAngles = SCNVector3(0, 0, 0)

        // 大腿前抬 ~92°，小腿垂下（膝屈 ~88°）
        setThigh(fwdL: 1.60, fwdR: 1.60)
        let sway = CGFloat(sin(t * 1.8)) * 0.03
        setKnee(bendL: 1.45 + sway, bendR: 1.45 - sway)
        setEuler(lFoot, -0.35)
        setEuler(rFoot, -0.35)

        if isWorking {
            // 躯干前倾向桌面，头抬起看屏幕，双手伸向键盘
            setEuler(spine, -0.22)
            setDelta(neck, rest: restNeck, chan: neckPitch, value: 0.06)
            solveHeadTilt(target: Self.workHeadTilt, base: 0.06)
            let type = CGFloat(sin(t * 8.0)) * 0.05
            setArm(lower: 0.72, fwdL: 0.55, fwdR: 0.55)
            setElbow(fwdL: 0.85 - type, fwdR: 0.85 + type)
        } else {
            // 休息：靠椅背，手放大腿
            setEuler(spine, 0.06)
            setDelta(neck, rest: restNeck, chan: neckPitch, value: 0.015)
            solveHeadTilt(target: Self.restHeadTilt, base: 0.015)
            setArm(lower: 0.92, fwdL: 0.25, fwdR: 0.25)
            setElbow(fwdL: 1.25, fwdR: 1.25)
        }
    }

    // MARK: - 换装（VRoid 零件）

    /// 零件绑定器；为 nil 表示这套 VRM 不是 VRoid 骨架，换装不可用
    private var partBinder: VRoidPartBinder?
    /// 当前挂着的零件节点
    private var attachedParts: [SCNNode] = []
    /// 现搓出来的手臂皮肤节点（见 `synthesizeMissingArms`）
    private var armSkinNodes: [SCNNode] = []
    /// 肩到腕的长度，判断「上装是不是长袖」用
    private var armSkinLength: Float = 0
    /// 上一次应用的外观，用于跳过重复重建
    private var appliedAppearance: CharacterAppearance?
    /// 可染色的材质（头发 / 瞳），以及它们原本的基色
    private var hairMaterials: [SCNMaterial] = []
    private var eyeMaterials: [SCNMaterial] = []

    /// VRM 自带的衣服。换装后要藏起来，否则会和挂上去的零件叠在一起。
    ///
    /// 注意只能用 `isHidden`，不能把 `material.transparency` 设成 0：
    /// MToon 的 `.fragment` 修饰符会覆盖输出色，透明度被吃掉，结果是**纯黑**而不是透明。
    private func hideBakedClothing() {
        var stack: [SCNNode] = [modelRoot]
        while let node = stack.popLast() {
            if let geometry = node.geometry {
                let names = geometry.materials.map { $0.name ?? "" }
                let isClothing = names.contains {
                    $0.contains("Tops") || $0.contains("Bottoms") || $0.contains("Shoes")
                }
                if isClothing { node.isHidden = true }
            }
            stack.append(contentsOf: node.childNodes)
        }
    }

    // MARK: - 补全缺失的手臂皮肤

    /// 兜底：给「素体确实缺手臂」的 VRM 现搓两根锥形管。
    ///
    /// **当前内置的 `UserAvatar.vrm` 已经不走这条路了。** 它缺手臂的原因查清了：
    /// VRoid Studio 有个「删除隐藏网格」工具（`DeleteHiddenMesh`），当初是穿着长袖
    /// 导出的，袖子把上臂+前臂整段盖住，那段皮肤就连顶点一起被删了（|x| 0.10~0.45
    /// 之间一个顶点都不剩，只剩远端一只手悬在空中）。现在用
    /// `Tools/avatar-assets/graft_arms.py` 把原始 N00 素体（
    /// `Tools/avatar-assets/unity/meshes/2620_Body.obj`）被删的那段接了回去，
    /// 带真实骨骼权重与皮肤 UV，`bodyIsMissingArmSkin()` 因此返回 false，
    /// 下面这段自动跳过。
    ///
    /// 保留它是因为换一份 VRM 仍可能踩同一个坑 —— 那时至少手臂不是空的。
    /// 但现搓的管子只是一根等径锥，没有三角肌/肘部起伏，只能算「有胳膊」，
    /// 不能算「对」。能拿到原始素体就别用它。
    private func synthesizeMissingArms() {
        // 诊断开关：`VROID_NOSYNTH=1` 完全不补手臂，用来把「补出来的管子」
        // 和「VRM 自带的残臂」分开看。
        if ProcessInfo.processInfo.environment["VROID_NOSYNTH"] == "1" { return }
        guard let lUpper = node(["J_Bip_L_UpperArm", "LeftArm"]),
              let lLower = node(["J_Bip_L_LowerArm", "LeftForeArm"]),
              let lHand = node(["J_Bip_L_Hand", "LeftHand"]),
              let rUpper = node(["J_Bip_R_UpperArm", "RightArm"]),
              let rLower = node(["J_Bip_R_LowerArm", "RightForeArm"]),
              let rHand = node(["J_Bip_R_Hand", "RightHand"])
        else { return }

        let shoulder = rootSpacePos(lUpper)
        let armLen = simd_length(rootSpacePos(lHand) - shoulder)
        let dbg = ProcessInfo.processInfo.environment["VROID_ARMDBG"] == "1"
        if dbg {
            print(String(format: "ARMSYNTH 探测 armLen=%.3f missing=%@ skinMat=%@",
                         armLen, "\(bodyIsMissingArmSkin(shoulder: shoulder, armLen: armLen))",
                         "\(bodySkinMaterial() != nil)"))
        }
        guard armLen > 0.05 else { return }
        guard bodyIsMissingArmSkin(shoulder: shoulder, armLen: armLen) else { return }
        guard let skin = bodySkinMaterial() else { return }
        // 皮肤色从**腋下那个顶点**的 UV 上取：素体材质是一整张 atlas，
        // 直接拿材质来用会把脸/衣服的图案糊到手臂上（UV 0~1 正好横跨整张图）。
        let skinColor = sampleSkinColor() ?? NSColor(srgbRed: 0.96, green: 0.87, blue: 0.80, alpha: 1)
        let armMaterial = (skin.copy() as? SCNMaterial) ?? SCNMaterial()
        armMaterial.name = "ArmSkin"
        // 只换 diffuse（整张 atlas → 单色），`multiply` 之类保持素体原样，
        // 否则会丢掉皮肤那一层暖色调，补出来的手臂比身体白一个档。
        //
        // 试过再烘一张「圆柱明暗」的小贴图来补立体感，结果整条手臂变纯黑
        // （`NSBitmapImageRep` 手搓的位图喂给 SceneKit 色彩空间不对），
        // 索性放弃：纯色 + MToon 的 toon 分档已经够读成一条胳膊，
        // 房间里 50~90px 更是完全看不出差别。
        armMaterial.diffuse.contents = skinColor

        // 半径按臂长取比例：臂长 0.5m 时约 35/28/23mm。比真人细一点 ——
        // VRoid 的袖筒是按「有手臂的素体」做的，但做得挺贴，粗了会从袖子里顶出来。
        let rShoulder = armLen * 0.070
        let rElbow = armLen * 0.056
        let rWrist = armLen * 0.046
        armSkinLength = armLen

        for (upper, lower, handNode) in [(lUpper, lLower, lHand), (rUpper, rLower, rHand)] {
            let pShoulder = rootSpacePos(upper)
            let pElbow = rootSpacePos(lower)
            let pWrist = rootSpacePos(handNode)
            let dUpper = simd_normalize(pElbow - pShoulder)
            let dFore = simd_normalize(pWrist - pElbow)
            // 两段在肘关节**互相咬进去一点**（各多伸 0.9 个半径），弯肘时不会裂开一条缝。
            // 早先这里放了一颗球遮缝，结果球被 toon 分档渲成一个明显的圆片，比缝还难看。
            attachTube(bone: upper, from: pShoulder, to: pElbow + dFore * (rElbow * 0.9),
                       r0: rShoulder, r1: rElbow, material: armMaterial, name: "ArmSkinUpper")
            attachTube(bone: lower, from: pElbow - dUpper * (rElbow * 0.9), to: pWrist,
                       r0: rElbow, r1: rWrist, material: armMaterial, name: "ArmSkinFore")
        }

        if ProcessInfo.processInfo.environment["VROID_ARMDBG"] == "1" {
            print(String(format: "ARMSYNTH 补出双臂 armLen=%.3f r=%.3f/%.3f/%.3f",
                         armLen, rShoulder, rElbow, rWrist))
        }
    }

    /// 从素体贴图上取一个「确定是皮肤」的颜色。
    ///
    /// 找腋下附近的一个顶点（|x| 最接近肩宽、y 贴近肩高），读它的 UV，
    /// 再去 diffuse 贴图对应像素上取样。取不到就返回 nil，外面用保底肤色。
    private func sampleSkinColor() -> NSColor? {
        guard let bodyNode = bodySkinNode(),
              let g = bodyNode.geometry,
              let posSrc = g.sources(for: .vertex).first,
              let uvSrc = g.sources(for: .texcoord).first,
              let elem = g.elements.first,
              let material = g.materials.first(where: { ($0.name ?? "").contains("Body_00_SKIN") }),
              let armBone = node(["J_Bip_L_UpperArm", "LeftArm"])
        else { return nil }

        let shoulderWorld = rootSpacePos(armBone)
        let sLocal = bodyNode.convertPosition(
            SCNVector3(shoulderWorld.x, shoulderWorld.y, shoulderWorld.z), from: modelRoot)
        let shoulderX = abs(CGFloat(sLocal.x))
        let shoulderY = CGFloat(sLocal.y)

        var used = Set<Int>()
        used.reserveCapacity(elem.primitiveCount * 3)
        elem.data.withUnsafeBytes { raw in
            if elem.bytesPerIndex == 2 {
                let p = raw.bindMemory(to: UInt16.self)
                for i in 0 ..< (elem.primitiveCount * 3) { used.insert(Int(p[i])) }
            } else {
                let p = raw.bindMemory(to: UInt32.self)
                for i in 0 ..< (elem.primitiveCount * 3) { used.insert(Int(p[i])) }
            }
        }

        var best: (score: CGFloat, uv: CGPoint)?
        posSrc.data.withUnsafeBytes { praw in
            uvSrc.data.withUnsafeBytes { uraw in
                guard let pb = praw.baseAddress, let ub = uraw.baseAddress else { return }
                for i in used where i < posSrc.vectorCount && i < uvSrc.vectorCount {
                    let pp = pb.advanced(by: i * posSrc.dataStride + posSrc.dataOffset)
                    let pf = pp.assumingMemoryBound(to: Float.self)
                    let up = ub.advanced(by: i * uvSrc.dataStride + uvSrc.dataOffset)
                    let uf = up.assumingMemoryBound(to: Float.self)
                    let score = abs(abs(CGFloat(pf[0])) - shoulderX) + abs(CGFloat(pf[1]) - shoulderY)
                    if best == nil || score < best!.score {
                        best = (score, CGPoint(x: CGFloat(uf[0]), y: CGFloat(uf[1])))
                    }
                }
            }
        }
        guard let uv = best?.uv else { return nil }

        guard let image = material.diffuse.contents as? NSImage,
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff)
        else {
            if ProcessInfo.processInfo.environment["VROID_ARMDBG"] == "1" {
                print("ARMSKINCOLOR diffuse.contents=\(String(describing: type(of: material.diffuse.contents))) uv=\(uv)")
            }
            return nil
        }

        let w = rep.pixelsWide, h = rep.pixelsHigh
        guard w > 1, h > 1 else { return nil }
        let px = min(w - 1, max(0, Int(uv.x * CGFloat(w - 1))))
        // SceneKit 的 v 轴朝上，NSBitmapImageRep 的行从上往下数，所以要翻一下
        let py = min(h - 1, max(0, Int((1 - uv.y) * CGFloat(h - 1))))
        let color = rep.colorAt(x: px, y: py)?.usingColorSpace(.sRGB)
        if ProcessInfo.processInfo.environment["VROID_ARMDBG"] == "1" {
            print("ARMSKINCOLOR uv=\(uv) px=(\(px),\(py)) size=(\(w),\(h)) "
                  + "rgb=\(color.map { String(format: "%.3f,%.3f,%.3f", $0.redComponent, $0.greenComponent, $0.blueComponent) } ?? "nil")")
        }
        return color
    }
    /// 素体手臂那一段到底有没有皮肤。
    ///
    /// 判据：在「肩 → 腕」连线上取中间一段（臂长的 20%~55%），看 `Body_00_SKIN`
    /// **这个图元真正用到的顶点**有没有落在那个横向区间里。完整素体这里应该有几百
    /// 个；被删过的模型是 0。
    ///
    /// 注意必须走索引：这套 VRM 把「素体 + 自带衣服」合成了一个 mesh，9 个图元共用
    /// 同一份顶点缓冲，直接扫 source 会把衣服的顶点也算进来，永远判成「有手臂」。
    private func bodyIsMissingArmSkin(shoulder: simd_float3, armLen: Float) -> Bool {
        guard let node = bodySkinNode(),
              let g = node.geometry,
              let src = g.sources(for: .vertex).first,
              let elem = g.elements.first
        else { return false }
        // 顶点数据在**节点自己的局部坐标系**里，骨骼位置在 modelRoot 里 —— 先换算，
        // 否则判据会整体偏掉（这套模型 modelRoot 还带了 180° 翻转）。
        let sLocal = node.convertPosition(SCNVector3(shoulder.x, shoulder.y, shoulder.z), from: modelRoot)
        let shoulderX = abs(CGFloat(sLocal.x))
        let shoulderY = CGFloat(sLocal.y)
        let armLenC = CGFloat(armLen)
        // 区间取臂长的 20%~55%：下界躲开肩关节那一圈，上界躲开手腕
        // （这套模型的手掌从 0.45 才开始，取到 0.75 会把腕部顶点算进来，永远判成「有手臂」）
        let lo = shoulderX + armLenC * 0.20
        let hi = shoulderX + armLenC * 0.55
        let yTol = armLenC * 0.15

        var used = Set<Int>()
        used.reserveCapacity(elem.primitiveCount * 3)
        elem.data.withUnsafeBytes { raw in
            if elem.bytesPerIndex == 2 {
                let p = raw.bindMemory(to: UInt16.self)
                for i in 0 ..< (elem.primitiveCount * 3) { used.insert(Int(p[i])) }
            } else {
                let p = raw.bindMemory(to: UInt32.self)
                for i in 0 ..< (elem.primitiveCount * 3) { used.insert(Int(p[i])) }
            }
        }

        var inBand = 0
        var bandSamples: [String] = []
        src.data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            for i in used {
                guard i < src.vectorCount else { continue }
                let p = base.advanced(by: i * src.dataStride + src.dataOffset)
                let f = p.assumingMemoryBound(to: Float.self)
                let x = abs(CGFloat(f[0]))
                let y = CGFloat(f[1])
                if x > lo, x < hi, abs(y - shoulderY) < yTol {
                    inBand += 1
                    if bandSamples.count < 6 {
                        bandSamples.append(String(format: "(%.2f,%.2f)", f[0], f[1]))
                    }
                }
            }
        }
        if ProcessInfo.processInfo.environment["VROID_ARMDBG"] == "1" {
            print("ARMBAND used=\(used.count) inBand=\(inBand) lo=\(lo) hi=\(hi) "
                  + "tris=\(elem.primitiveCount) bpi=\(elem.bytesPerIndex) "
                  + "shoulderY=\(shoulderY) yTol=\(yTol) samples=\(bandSamples)")
        }
        return inBand < 8
    }

    private func bodySkinGeometry() -> SCNGeometry? {
        bodySkinNode()?.geometry
    }

    private func bodySkinNode() -> SCNNode? {
        var stack: [SCNNode] = [modelRoot]
        while let n = stack.popLast() {
            if let g = n.geometry,
               g.materials.contains(where: { ($0.name ?? "").contains("Body_00_SKIN") }) {
                return n
            }
            stack.append(contentsOf: n.childNodes)
        }
        return nil
    }

    private func bodySkinMaterial() -> SCNMaterial? {
        bodySkinGeometry()?.materials.first { ($0.name ?? "").contains("Body_00_SKIN") }
    }

    /// 把一段锥形管子挂到某根骨上。
    ///
    /// 顶点直接按 **modelRoot 坐标**算好，节点自己的 transform 取「骨头空间的单位矩阵」，
    /// 也就是 `bone.convertTransform(identity, from: modelRoot)` —— 这样管子出生就在
    /// 正确位置，之后跟着骨头一起动，不用管骨头局部轴朝哪。
    private func attachTube(bone: SCNNode, from a: simd_float3, to b: simd_float3,
                            r0: Float, r1: Float, material: SCNMaterial, name: String) {
        let axis = b - a
        let len = simd_length(axis)
        guard len > 1e-4 else { return }
        let dir = axis / len
        let ref: simd_float3 = abs(dir.y) > 0.9 ? simd_float3(1, 0, 0) : simd_float3(0, 1, 0)
        let u = simd_normalize(simd_cross(ref, dir))
        let v = simd_cross(dir, u)

        let rings = 10
        let segments = 16
        var pos: [Float] = []
        var nrm: [Float] = []
        var uv: [Float] = []
        var idx: [UInt16] = []

        for i in 0 ... rings {
            let t = Float(i) / Float(rings)
            let c = a + axis * t
            let r = r0 + (r1 - r0) * t
            for j in 0 ... segments {
                let ang = Float(j) / Float(segments) * 2 * Float.pi
                let n = u * cos(ang) + v * sin(ang)
                let p = c + n * r
                pos.append(contentsOf: [p.x, p.y, p.z])
                nrm.append(contentsOf: [n.x, n.y, n.z])
                uv.append(contentsOf: [Float(j) / Float(segments), t])
            }
        }
        let row = segments + 1
        for i in 0 ..< rings {
            for j in 0 ..< segments {
                let a0 = UInt16(i * row + j)
                let a1 = UInt16(i * row + j + 1)
                let b0 = UInt16((i + 1) * row + j)
                let b1 = UInt16((i + 1) * row + j + 1)
                idx.append(contentsOf: [a0, b0, a1, a1, b0, b1])
            }
        }
        // 两端封口：加一个中心点做扇形，否则从袖口往里看是个洞
        for (endT, endR, flip) in [(Float(0), r0, true), (Float(1), r1, false)] {
            let c = a + axis * endT
            let center = UInt16(pos.count / 3)
            pos.append(contentsOf: [c.x, c.y, c.z])
            nrm.append(contentsOf: [-dir.x * (flip ? 1 : -1),
                                    -dir.y * (flip ? 1 : -1),
                                    -dir.z * (flip ? 1 : -1)])
            uv.append(contentsOf: [0.5, 0.5])
            let base = UInt16(endT == 0 ? 0 : rings * row)
            for j in 0 ..< segments {
                if flip {
                    idx.append(contentsOf: [center, base + UInt16(j + 1), base + UInt16(j)])
                } else {
                    idx.append(contentsOf: [center, base + UInt16(j), base + UInt16(j + 1)])
                }
            }
            _ = endR
        }

        let geometry = SCNGeometry(
            sources: [
                SCNGeometrySource(data: pos.withUnsafeBufferPointer { Data(buffer: $0) },
                                  semantic: .vertex, vectorCount: pos.count / 3,
                                  usesFloatComponents: true, componentsPerVector: 3,
                                  bytesPerComponent: 4, dataOffset: 0, dataStride: 12),
                SCNGeometrySource(data: nrm.withUnsafeBufferPointer { Data(buffer: $0) },
                                  semantic: .normal, vectorCount: nrm.count / 3,
                                  usesFloatComponents: true, componentsPerVector: 3,
                                  bytesPerComponent: 4, dataOffset: 0, dataStride: 12),
                SCNGeometrySource(data: uv.withUnsafeBufferPointer { Data(buffer: $0) },
                                  semantic: .texcoord, vectorCount: uv.count / 2,
                                  usesFloatComponents: true, componentsPerVector: 2,
                                  bytesPerComponent: 4, dataOffset: 0, dataStride: 8)
            ],
            elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)]
        )
        geometry.materials = [material]

        let node = SCNNode(geometry: geometry)
        node.name = name
        node.transform = bone.convertTransform(SCNMatrix4Identity, from: modelRoot)
        bone.addChildNode(node)
        armSkinNodes.append(node)
    }

    /// 穿了长袖就把补出来的手臂整根藏掉。
    ///
    /// 补手臂是为了「露出皮肤的地方不要空着」，长袖本来就不露，留着只会从袖筒里
    /// 顶出一块肉色（VRoid 的袖子是贴着胳膊做的，比我们现搓的管子还细一点）。
    /// 判据用上装的横向包围盒：袖子伸到臂长 80% 以外就当长袖。
    private func updateArmSkinVisibility() {
        guard !armSkinNodes.isEmpty, armSkinLength > 0.05 else { return }
        var reach: Float = 0
        for n in attachedParts {
            guard let g = n.geometry else { continue }
            let (mn, mx) = g.boundingBox
            for x in [mn.x, mx.x] {
                let p = n.convertPosition(SCNVector3(x, 0, 0), to: modelRoot)
                reach = max(reach, abs(Float(p.x)))
            }
        }
        let covered = reach > armSkinLength * 0.80
        for n in armSkinNodes { n.isHidden = covered }
        if ProcessInfo.processInfo.environment["VROID_ARMDBG"] == "1" {
            print(String(format: "ARMSKIN reach=%.3f armLen=%.3f hidden=%@",
                         reach, armSkinLength, "\(covered)"))
        }
    }


    private func collectTintableMaterials() {
        var stack: [SCNNode] = [modelRoot]
        while let node = stack.popLast() {
            if let geometry = node.geometry {
                for m in geometry.materials {
                    let name = (m.name ?? "") + " " + (node.name ?? "")
                    if name.contains("Hair") || name.contains("hair") {
                        hairMaterials.append(m)
                    } else if name.contains("EyeIris") {
                        eyeMaterials.append(m)
                    }
                }
            }
            stack.append(contentsOf: node.childNodes)
        }
        if ProcessInfo.processInfo.environment["VROID_TINTDBG"] == "1" {
            print("TINTMAT hair=\(hairMaterials.count) eye=\(eyeMaterials.count)")
            for m in hairMaterials { print("  hair mat: \(m.name ?? "-")") }
            for m in eyeMaterials { print("  eye mat: \(m.name ?? "-")") }
        }
    }

    func applyAppearance(_ appearance: CharacterAppearance) {
        if appliedAppearance == appearance { return }
        appliedAppearance = appearance

        for node in attachedParts { node.removeFromParentNode() }
        attachedParts.removeAll(keepingCapacity: true)
        armClearance = nil

        applyBodyShape(appearance)
        applyRenderStyle(appearance)

        applyTints(appearance)
        guard let binder = partBinder, binder.isVRoidSkeleton else { return }

        var wanted: [String] = []
        var goghWanted: [String] = []

        /// 目录条目 ID → 零件 ID + 染色
        func append(_ itemID: String, group expected: String) {
            // gogh 零件自带贴图与离线算好的权重，走另一条挂载路径
            if let g = GoghParts.item(forID: itemID) {
                if g.group == expected { goghWanted.append(itemID) }
                return
            }
            guard let item = VRoidParts.item(forID: itemID), item.group == expected else { return }
            wanted.append(itemID)
        }

        append(appearance.selectedTopID, group: "top")
        append(appearance.selectedBottomID, group: "bottom")
        append(appearance.selectedShoesID, group: "shoes")
        append(appearance.selectedSocksID, group: "socks")
        append(appearance.selectedAccessoryID, group: "accessory")

        // 整件式上衣（连身裙 / 连体衣）占掉下装：再叠一条裤子或裙子只会两层布穿模
        let topIsOnePiece = GoghParts.isOnePiece(appearance.selectedTopID)
            || VRoidParts.isOnePiece(topID: appearance.selectedTopID)
        if topIsOnePiece {
            wanted.removeAll { VRoidParts.item(forID: $0)?.group == "bottom" }
            goghWanted.removeAll { GoghParts.item(forID: $0)?.group == "bottom" }
        }

        // 叠穿时让**上装**变形，下装一个顶点都不动。
        // 上衣内腔在腰部前后只有 0.105，比腰还窄 —— 收下装必然把裙子压进身体里，
        // 正面看断成两截、侧面看大腿从布缝里透出来。撑上装则像真实穿着：
        // 百褶裙穿在里面，衬衫被它顶起来。
        //
        // 但只撑上装还不够：短上衣（针织衫、背心）的下摆比裙腰高，中间会露出一圈
        // 皮肤。所以是两段式 —— 先用普通裙腰撑开上衣，量出上衣的躯干下摆高度，
        // 再把裙腰拉高到那个高度里面，最后按加高后的裙腰重撑一次上衣。
        var bottomItem: VRoidParts.Item?
        if let bottomID = wanted.first(where: { VRoidParts.item(forID: $0)?.group == "bottom" }) {
            bottomItem = VRoidParts.item(forID: bottomID)
        }
        var topItem: VRoidParts.Item?
        if let topID = wanted.first(where: { VRoidParts.item(forID: $0)?.group == "top" }) {
            topItem = VRoidParts.item(forID: topID)
        }

        // 下装统一走 `lined` 那条路：具体要不要加内衬、要不要套素体下限，
        // 由 `VRoidParts.decode` 数边界边自己判断（分片的裙子要，裤子和直筒裙不要）。
        let lineBottom = ProcessInfo.processInfo.environment["VROID_NOLINE"] != "1"
        var bottomMesh: VRoidParts.Mesh?
        if let bottomItem {
            bottomMesh = VRoidParts.mesh(forPart: bottomItem.part, lined: lineBottom)
        }

        // 上衣布料外扩量，和其余零件一样 6mm。
        //
        // 这里曾经用过 16mm：当时连身裙的袖筒里会挤出一条皮肤色的线，看着像"袖筒比
        // 小臂还细"，于是把整件上衣撑厚。后来查出真正的原因是**左右前臂骨的权重串了**
        // （见 `VRoidParts.decode` 里的镜像纠正）—— 那 32 个顶点被拽向对侧，才在袖根
        // 拉出缝。权重修好之后回测：6mm 与 16mm 的孤立洞都是 0，而下装穿透 6mm 反而
        // 更少（20px vs 26px），袖形也窄得多。所以退回 6mm。
        let topShell: CGFloat = CGFloat(
            Double(ProcessInfo.processInfo.environment["VROID_TOPSHELL"] ?? "") ?? 0.006)

        // 量上衣的躯干下摆：撑开只改 x/z，不动 y，所以拿普通版量就够
        var waistTarget: CGFloat?
        if let topItem, let bottomMesh, !topIsOnePiece {
            let plain = VRoidParts.mesh(forPart: topItem.part, shell: topShell)
            // 只要「上衣下摆 + 2cm」比现在的裙腰高，就往上拉。哪怕只高 5mm 也要拉：
            // 两者高度几乎相同时，衣摆边缘和裙腰在同一高度上留下一条像素宽的皮肤线。
            if let plain, plain.torsoHemY + 0.02 > bottomMesh.maxY + 0.005 {
                // 上限 12cm：再高就不是「高腰」而是连体衣了，宁可留一点缝
                waistTarget = min(plain.torsoHemY + 0.02, bottomMesh.maxY + 0.12)
            }
        }

        if let bottomItem, let target = waistTarget {
            bottomMesh = VRoidParts.mesh(forPart: bottomItem.part, lined: lineBottom, waistUpTo: target)
        }

        // 上衣罩住下装后的成品。这里提前建出来有两个用处：
        // 一是量「手要避开多宽」，二是循环里直接复用（缓存键相同，不会重复解码）。
        var topCovered: VRoidParts.Mesh?
        if let topItem {
            if topIsOnePiece {
                topCovered = VRoidParts.mesh(forPart: topItem.part, shell: topShell)
            } else if let under = bottomMesh {
                topCovered = VRoidParts.mesh(forPart: topItem.part, covering: under, shell: topShell)
            }
        }

        // 手要落在**所有**下摆外面，不只是裙子。
        // 只避裙子的话，长款连帽衫/背心被裙子撑宽之后会把整只手包进去，
        // 手再从衣身正面戳出来 —— 比插进裙子更显眼。
        // 上限 0.26：再宽的宽松外套就不靠张手臂躲了，宁可让它遮住手腕。
        if let bottomMesh {
            let hipY = rootSpacePos(node(["LeftUpLeg", "J_Bip_L_UpperLeg"]) ?? modelRoot).y
            var clear = bottomMesh.armClearance(hipY: CGFloat(hipY))
            if let t = topCovered {
                clear = max(clear, t.armClearance(hipY: CGFloat(hipY)))
            }
            armClearance = min(clear, 0.26)
        } else if let t = topCovered, topIsOnePiece {
            // 连身裙没有下装，但裙身一样会把手臂包进去
            let hipY = rootSpacePos(node(["LeftUpLeg", "J_Bip_L_UpperLeg"]) ?? modelRoot).y
            armClearance = min(t.armClearance(hipY: CGFloat(hipY)), 0.26)
        }
        if ProcessInfo.processInfo.environment["VROID_TUCKDBG"] == "1" {
            print(String(format: "STACK top=%@ hem=%.3f bottom=%@ [%.3f,%.3f] waist->%.3f armClear=%.3f",
                         topItem?.part ?? "-",
                         VRoidParts.mesh(forPart: topItem?.part ?? "")?.torsoHemY ?? -1,
                         bottomItem?.part ?? "-",
                         bottomMesh?.minY ?? -1, bottomMesh?.maxY ?? -1,
                         waistTarget ?? -1, armClearance ?? -1))
            if let bm = bottomMesh, ProcessInfo.processInfo.environment["VROID_PROFILE"] == "1" {
                let pf = bm.profile
                print("  PROFILE layers=\(pf.layers) sectors=\(pf.sectors) baseY=\(pf.baseY) step=\(pf.step)")
                let head = pf.radii.prefix(pf.sectors * 4)
                    .map { String(format: "%.2f", $0) }.joined(separator: ",")
                print("  PROFILE radii[0..4L]=\(head)")
                var y = bm.minY
                while y <= bm.maxY {
                    let r = bm.profile.maxRadius(from: y, to: y + 0.001)
                    print(String(format: "  PROFILE y=%.3f R=%.3f", y, r))
                    y += 0.02
                }
            }
        }

        // 贴身配饰（腰部蝴蝶结）要贴合的那层「当前布料」。
        //
        // 不能只看 `topCovered`：它只在**连身裙**或**叠了下装**的时候才建，
        // 单穿一件上衣、不穿下装时它是 nil —— 于是配饰拿不到剖面，永远不贴合。
        // 所以退一步自己按上衣量一份；上衣也没有（只穿裙子）才用下装。
        // `mesh(forPart:shell:)` 走缓存，这里多问一次不会重复解码。
        var fitProfile: VRoidParts.Profile?
        if let topCovered {
            fitProfile = topCovered.profile
        } else if let topItem {
            fitProfile = VRoidParts.mesh(forPart: topItem.part, shell: topShell)?.profile
        }
        if fitProfile == nil { fitProfile = bottomMesh?.profile }

        for itemID in wanted {
            guard let item = VRoidParts.item(forID: itemID) else { continue }

            let mesh: VRoidParts.Mesh?
            if item.group == "top", let pre = topCovered {
                mesh = pre
            } else if item.group == "bottom" {
                // 百褶裙是分片拼的，片间有缝 —— 补一层内衬，否则侧看能穿到腿
                mesh = bottomMesh ?? VRoidParts.mesh(forPart: item.part, lined: lineBottom)
            } else {
                // 帽子/兽耳要「压在发型上」才看得见（见 VRoidParts.decode）
                let isHead = VRoidParts.isHeadwear(part: item.part)
                let fit = isHead
                    ? VRoidParts.tune("VROID_HATFIT", VRoidParts.headwearFit) : nil
                // 底边落点：头发顶面往下 18cm，帽檐正好压在发顶上，头发从下面露一圈。
                // 逐档试过 1.66 / 1.62 / 1.58 / 1.54：再高就飘在头顶，再低就把
                // 刘海压塌。1.54（= 发顶 - 0.18）最像真的戴着。
                let base = isHead
                    ? VRoidParts.tune("VROID_HATBASE",
                                      (VRoidParts.hairTopY ?? 1.72) - 0.18) : nil
                mesh = VRoidParts.mesh(forPart: item.part, headFit: fit, headBase: base)
            }
            guard let rawMesh = mesh else { continue }

            // 贴身配饰（腰部蝴蝶结）的位置是按洋装的腰围烘死的，换一件衣服就得
            // 按当前穿在最外面那件的剖面重新贴合，否则整件陷进布料里。
            let fitted = VRoidParts.bodyFittedParts.contains(item.part)
                ? VRoidParts.refit(rawMesh, onto: fitProfile)
                : rawMesh

            if let node = binder.makeNode(
                mesh: fitted,
                tint: item.color,
                diffuse: nil,
                name: "VRoidPart:\(item.part)",
                skinned: true,
                textureKey: itemID
            ) {
                attachedParts.append(node)
            }
        }

        // gogh 零件：白模 + 自带 albedo 贴图
        let white = NSColor(calibratedWhite: 0.92, alpha: 1)
        for itemID in goghWanted {
            guard let item = GoghParts.item(forID: itemID),
                  let mesh = GoghParts.mesh(forPart: item.part)
            else { continue }
            if let node = binder.makeNode(
                mesh: mesh,
                tint: white,
                diffuse: GoghParts.texture(forPart: item.part),
                name: "GoghPart:\(item.part)"
            ) {
                attachedParts.append(node)
            }
        }

        // 长袖就把补出来的手臂藏掉，短袖/无袖才露
        updateArmSkinVisibility()
    }

    /// 体型：整体缩放 `modelRoot`。
    ///
    /// 这套 VRM 没有身体形态的 blendshape（`SCNMorpher` 里只有表情），做不了真正的
    /// 骨骼比例调整，只能缩。缩放的三个约束：
    ///
    /// 1. **Y 用身高系数、X/Z 用身高×体格** —— 只放大 Y 会把人拉长，只放大 X/Z 会
    ///    把人压扁，两个系数分开才能表达「高挑纤细」和「娇小丰盈」。
    /// 2. **范围卡在 ±6%~7%**。预览是正交相机（`orthographicScale` 0.85 正好框住
    ///    1.7m），再大就切头切脚；横向再宽，肩线会从袖山顶出去、再窄手臂会陷进躯干。
    /// 3. 衣服是蒙皮在骨头上的，所以**衣服会跟着一起缩放**，不用另外处理 —— 这正是
    ///    用骨骼缩放而不是改网格的好处。
    private func applyBodyShape(_ appearance: CharacterAppearance) {
        let h = appearance.bodyHeight.scale
        let g = appearance.bodyBuild.girth
        modelRoot.scale = SCNVector3(h * g, h, h * g)
        if ProcessInfo.processInfo.environment["VROID_BODYDBG"] == "1" {
            print(String(format: "BODYSHAPE h=%.3f g=%.3f scale=(%.3f,%.3f,%.3f)",
                         h, g, h * g, h, h * g))
        }
    }

    /// 视觉风格：描边粗细 / 阴影调性。
    ///
    /// 两个值都是写进 `MToonShading` 的静态变量，由**随后**重建零件时读取。所以
    /// 这两行必须排在零件循环之前 —— 见 `applyAppearance` 里的调用位置。
    private func applyRenderStyle(_ appearance: CharacterAppearance) {
        MToonShading.outlineFactor = Float(appearance.outlineWeight.multiplier)
        MToonShading.shadeShiftDelta = appearance.shadeMood.shiftDelta
        if ProcessInfo.processInfo.environment["VROID_BODYDBG"] == "1" {
            print("RENDERSTYLE outline=\(appearance.outlineWeight.rawValue)"
                  + "(×\(MToonShading.outlineFactor)) shade=\(appearance.shadeMood.rawValue)"
                  + "(\(MToonShading.shadeShiftDelta))")
        }
    }

    /// 发色 / 瞳色：把颜色**烘进 toon 着色器**。
    ///
    /// 早先这里是 `m.multiply.contents = color`，从来没起过作用 —— toon 修饰符最后
    /// 一句是 `_output.color.rgb = toon` 直接赋值，把 SceneKit 叠加的 multiply 盖掉了。
    /// 换成 `MToonShading.applyTint` 之后，7 个发色、6 个瞳色才真正渲得不一样。
    ///
    /// 瞳色优先读 `selectedEyeColorHex`：`AvatarParts.bin` 的 `__map__` 里没有
    /// `eye_*` 条目，`VRoidParts.item(forID:)` 恒为 nil，查表那条路是死的。
    private func applyTints(_ appearance: CharacterAppearance) {
        let hair = Self.color(hex: appearance.selectedHairColorHex) ?? NSColor(calibratedWhite: 0.25, alpha: 1)
        for m in hairMaterials { MToonShading.applyTint(MToonShading.rgb(hair), to: m) }

        let eye = Self.color(hex: appearance.selectedEyeColorHex)
            ?? VRoidParts.item(forID: appearance.selectedEyeID)?.color
        if let eye {
            for m in eyeMaterials { MToonShading.applyTint(MToonShading.rgb(eye), to: m) }
        }
    }

    private static func color(hex: String) -> NSColor? {
        let s = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard s.count == 6 else { return nil }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        return NSColor(
            srgbRed: CGFloat((v >> 16) & 0xFF) / 255,
            green: CGFloat((v >> 8) & 0xFF) / 255,
            blue: CGFloat(v & 0xFF) / 255,
            alpha: 1
        )
    }
}

// MARK: - 程序化 Q 版 Rig 适配同一协议（作为无 VRM 资源时的回退）

extension Character3DRig: AvatarRig {}
