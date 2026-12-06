import Foundation
import SceneKit

// MARK: - MToon 参数（逆向产物）

/// 一件材质**自己的** MToon 参数。
///
/// 这些值全部来自对 VRoid Studio 素材的逆向，不再靠猜：
/// - `Tools/avatar-assets/cloth_mtoon_params.json` —— 43 个 CLOTH 材质的 `.material`
///   （protobuf，`f9` 颜色项 / `f10` 浮点项）
/// - `AvatarParts.bin` 每个 `.vpart` 零件头里那 12 个 float ——
///   `_Color` / `_ShadeColor` / `_OutlineColor` 三组 rgba，加 `_ShadeShift` / `_CutoutCutoff`
///
/// 逆向之后有两个发现，都直接改变了观感：
///
/// 1. **51 件服装的 `_Color` 全是纯白 (1,1,1,1)。** 素材里根本没有颜色，
///    也没有 albedo 贴图（`*_01.texture.high.png` 是 8×8 全白）。所以「纯色块」
///    不是我们丢了信息 —— VRoid 那边就是这么存的，颜色是**穿的时候染**上去的。
///    真正被我们丢掉的是下面第 2 条。
///
/// 2. **`_OutlineColor` (0.275, 0.090, 0.125) / `_OutlineWidth` 0.075 /
///    `_OutlineWidthMode` 1（世界坐标）一直没被渲染过。** VRoid 的「成型感」有
///    很大一半来自这条暗线：百褶裙的每道褶、西装领子的折边、口袋的轮廓，全靠
///    描边把它们分开。没有描边，一整件衣服就是一块连着的白 —— 正是用户说的
///    「纯色块」。`MToonPart` 那套按部位分三档的硬编码里压根没有描边这一项。
///
/// 另外 `_RimFresnelPower` 是 **100**、`_RimLift` **0.1** —— 我们早先写的是
/// `pow(1-N.z, 2.2) * 0.45`，那是一圈很亮的光晕，把轮廓洗白了，衣服反而更平。
struct MToonParams: Sendable, Equatable {
    /// `_Color`：受光面基色。素材里恒为白，实际颜色由目录里的 tint 决定。
    var color = SIMD3<Float>(1, 1, 1)
    /// `_ShadeColor`：背光面乘色。布料 (0.812,0.839,0.969) 偏蓝，皮肤 (0.970,0.810,0.860) 偏粉。
    var shadeColor = SIMD3<Float>(0.812, 0.839, 0.969)
    /// `_OutlineColor`：暗红褐，不是纯黑 —— 纯黑在浅色衣服上会像墨线。
    var outlineColor = SIMD3<Float>(0.275, 0.090, 0.125)
    /// `_RimColor`
    var rimColor = SIMD3<Float>(0.25, 0.25, 0.25)
    /// `_ShadeShift`：阴影分界。布 -0.30 / 皮肤 -0.60 / 眼镜 +0.14。
    var shadeShift: Float = -0.30
    /// `_ShadeToony`：分界硬度，1 = 硬边。
    var shadeToony: Float = 0.90
    /// `_RimFresnelPower`：100 意味着边缘光只出现在极窄的一圈，基本等于关掉。
    var rimFresnelPower: Float = 100
    /// `_RimLift`
    var rimLift: Float = 0.1
    /// `_OutlineWidth`：MToon 的世界坐标单位，见 `MToonShading.outlineScale`。
    var outlineWidth: Float = 0.075
    /// `_CutoutCutoff`
    var cutoutCutoff: Float = 0.5

    /// 布料默认档（= 逆向出来的 43 个 CLOTH 材质的公共值）
    static let cloth = MToonParams()

    /// 皮肤档（= `.vpart` 里 `N00_000_*_Foot` 那批素足零件的值）
    static let skin = MToonParams(
        shadeColor: SIMD3(0.970, 0.810, 0.860),
        shadeShift: -0.60
    )

    /// 头发档（`N00_BaseHair` 的 shade 是纯白 —— 头发不做两色，只走明暗）
    static let hair = MToonParams(
        shadeColor: SIMD3(1, 1, 1),
        shadeShift: -0.30
    )
}

// MARK: - 部位分档（VRM 自带材质的回退档位）

/// 部位分档的 toon 参数，取自 VRoid Studio 2.14 自带角色预设材质的逆向结果
/// （~/Documents/VRoidRE/material_json/，见 REPORT.md）：
/// 脸 _ShadeShift -0.9 / 身体皮肤 -0.6 / 衣物 -0.3，皮肤阴影偏粉、布料阴影偏蓝。
/// 脸部几乎不受光方向影响才显得干净——这是 VRoid 脸部观感的关键。
///
/// 注意：`.vpart` 零件走 `MToonParams`（每个零件自带真实参数），这个枚举只留给
/// `UserAvatar.vrm` 里那批**没有**逆向参数的 VRM 自带材质。
enum MToonPart {
    case face    // 脸部皮肤/眼睛：接近无影
    case body    // 身体皮肤
    case hair    // 头发（含前发 fringe）
    case cloth   // 衣物/其他：正常受光，阴影偏冷

    /// MToon _ShadeShift：阴影边界（作用于 t = N·L*0.5+0.5）
    var shadeShift: Float {
        switch self {
        case .face: return -0.9
        case .body, .hair: return -0.6
        case .cloth: return -0.3
        }
    }

    /// MToon _ShadeColor：阴影区乘色（sRGB，VRoid 官方值）
    var shadeColor: (r: Float, g: Float, b: Float) {
        switch self {
        case .face, .body, .hair: return (0.97, 0.81, 0.86) // 粉调
        case .cloth: return (0.81, 0.84, 0.97)              // 蓝调
        }
    }

    /// 转成逆向参数，供同一套着色器使用
    var params: MToonParams {
        switch self {
        case .face:
            return MToonParams(shadeColor: SIMD3(0.97, 0.81, 0.86), shadeShift: -0.9)
        case .body:
            return MToonParams(shadeColor: SIMD3(0.97, 0.81, 0.86), shadeShift: -0.6)
        case .hair:
            return MToonParams(shadeColor: SIMD3(0.97, 0.81, 0.86), shadeShift: -0.6)
        case .cloth:
            return .cloth
        }
    }
}

enum MToonShading {

    // ⚠️ 不要再往 `.lightingModel` 入口点写 `_output`。
    //
    // 实测（`tmp/mtoon_test`，macOS 26.6.2）：该入口点的 body 里只要出现任何对
    // `_output` 的写入，整条着色器就编译失败，SceneKit 把几何体渲染成**纯品红**
    // （rgb 1,0,1）—— 这就是「更衣室镜子里是个粉色的人」的原因。
    // 声明变量、读 `_surface`、`discard` 都正常，唯独 `_output.color.rgb = ...` 失败；
    // `.lambert` / `.blinn` / `.phong` / `.constant` 四种光照模型全部复现。
    // `.fragment` 入口点完全正常，所以**所有 toon 都走 `.fragment`**。
    //
    // `.geometry` 入口点是**可用**的（`tmp/mtoon_test/geom.swift` 实测：外扩 0.05
    // 后球体直径 118px → 130px，正好 1.1 倍，无品红）。描边就靠它。

    /// 生成 fragment 修饰符（VRM 材质与程序化 Q 版角色共用）。
    ///
    /// GLTFSceneKit 给材质挂了带自定义 #pragma arguments 的 .surface 修饰符，
    /// 实测再叠加 .lightingModel 修饰符会导致着色器编译失败（整模品红），
    /// 因此走后光照的 .fragment 注入：主光方向固定为风格化常量，
    /// 与场景灯光解耦（VRoid 编辑器同样是相对恒定的平光）。
    static func fragmentModifier(for part: MToonPart) -> String {
        fragmentModifier(params: part.params)
    }

    /// 同上，但用**这件材质自己的**逆向参数。
    ///
    /// 与早先硬编码版的区别只有两处，都是为了更接近 VRoid 的实际观感：
    /// - 阴影色 / 分界位置改成读 `_ShadeColor` / `_ShadeShift`
    /// - 边缘光按 `_RimFresnelPower` / `_RimLift` 生成。VRoid 是 100 / 0.1，
    ///   算出来几乎为 0 —— 那圈亮边本来就不该有，它会把轮廓洗白、让衣服变平。
    static func fragmentModifier(params p: MToonParams) -> String {
        // 用户选的阴影调性叠加上去（默认 0 = 素材原值）
        let shift = String(format: "%.2f", p.shadeShift + shadeShiftDelta)
        let shade = String(format: "float3(%.3f, %.3f, %.3f)", p.shadeColor.x, p.shadeColor.y, p.shadeColor.z)
        // 边缘光的强度：`_RimLift` 是 MToon 里那一项的直译（0.1），乘 0.9 是因为
        // 我们这版没有 `_RimColor` 的 lerp 步骤，直接当 mix 系数用。
        let rimMix = String(format: "%.4f", p.rimLift * 0.9)
        let rimPow = String(format: "%.1f", p.rimFresnelPower)
        let cutoff = String(format: "%.3f", p.cutoutCutoff)
        return """
        #pragma body
        if (_surface.diffuse.a < \(cutoff)) { discard_fragment(); }
        float3 N = normalize(_surface.normal);
        float ndl = dot(N, normalize(float3(0.4, 0.75, 0.5)));
        float t = ndl * 0.5 + 0.5;
        float shadeFactor = clamp(t - (\(shift)), 0.0, 1.0);
        float3 base = _surface.diffuse.rgb;
        float3 toon = base * mix(\(shade), float3(1.0), shadeFactor);
        toon = toon * 0.78 + base * 0.24;
        float rim = pow(1.0 - clamp(N.z, 0.0, 1.0), \(rimPow)) * \(rimMix);
        toon = mix(toon, base * 1.15 + float3(0.14, 0.14, 0.16), rim);
        _output.color.rgb = toon;
        """
    }

    // MARK: - 染色

    /// 把染色烘进 toon 着色器。
    ///
    /// 为什么不用 `material.multiply`：`fragmentModifier` 的 body 最后一句是
    /// `_output.color.rgb = toon;`，这是**直接赋值**，SceneKit 在修饰符之后叠加的
    /// `multiply` 会被整句盖掉。实测证据：7 个发色 / 6 个瞳色的缩略图逐字节相同
    /// （`md5` 全等），而材质确实收集到了（`VROID_TINTDBG=1` 打出 hair=2 eye=1）。
    ///
    /// 做法是把那句赋值改写成 `toon * tint`，并打上 `// MTINT` 记号。重复调用时
    /// 先把带记号的那行还原成原始赋值再重新上色 —— 换装时 `applyAppearance` 会
    /// 反复调到这里，不做还原就会把染色乘上好几遍，越换越黑。
    static func applyTint(_ tint: SIMD3<Float>, to material: SCNMaterial) {
        guard var src = material.shaderModifiers?[.fragment] else { return }
        let plain = "_output.color.rgb = toon;"
        var lines = src.components(separatedBy: "\n")

        // 1. 还原上一次的染色
        for i in lines.indices where lines[i].contains("// MTINT") {
            lines[i] = "        " + plain
        }
        // 2. 找原始赋值那一行，替换成带染色的版本
        guard let idx = lines.firstIndex(where: { $0.contains(plain) }) else { return }
        lines[idx] = String(
            format: "        _output.color.rgb = toon * float3(%.4f, %.4f, %.4f); // MTINT",
            tint.x, tint.y, tint.z
        )
        src = lines.joined(separator: "\n")
        material.shaderModifiers?[.fragment] = src
    }

    /// `NSColor` → 线性无关的 sRGB 三元组，喂给 `applyTint`。
    static func rgb(_ color: NSColor) -> SIMD3<Float> {
        let c = color.usingColorSpace(.sRGB) ?? color
        return SIMD3(Float(c.redComponent), Float(c.greenComponent), Float(c.blueComponent))
    }

    // MARK: - 描边

    /// `_OutlineWidth` 到「米」的换算系数。
    ///
    /// MToon 的 `_OutlineWidth` 是 0.075，但直接当 7.5cm 用会把角色糊成一团墨 ——
    /// VRM 的描边实际是**屏幕空间**宽度（`_OutlineWidthMode = 1` 时按视距缩放），
    /// 0.075 是乘过 1/1000 量级系数的原始值。这里反推出一个能用的系数：
    /// 角色 1.7m、镜子里约 420px 高时，0.075 × 0.09 = 6.75mm ≈ 1.7px，正好是一条
    /// 动漫描边的粗细；房间里缩到 90px 时约 0.35px，细到看不出 —— 也不会显脏。
    static let outlineScale: Float = 0.09

    /// 用户选的描边粗细乘数（`OutlineWeight.multiplier`）。
    ///
    /// 由 `VRMAvatarRig.applyAppearance` 在**重建零件之前**写入，`VRoidParts.makeNode`
    /// 建材质时读取。做成静态变量而不是参数，是因为描边宽度要穿过 `Mesh` →
    /// `makeNode` → `outlineMaterial` 三层，而中间那层只关心网格。
    ///
    /// 不用着色器 uniform 的原因：换粗细时 `CharacterAppearance` 变了，
    /// `applyAppearance` 本来就会把零件全部重建一遍，直接烘进字符串更简单，
    /// 也不用担心 `.geometry` 入口点支不支持自定义 arguments。
    nonisolated(unsafe) static var outlineFactor: Float = 1

    /// 用户选的阴影调性偏移（`ShadeMood.shiftDelta`），叠加到 `_ShadeShift` 上。
    ///
    /// 只作用于**服装零件**，不动 VRM 自带的皮肤/脸材质 —— 那套 -0.9 / -0.6 是照着
    /// 「脸要干净」手调出来的，跟着用户滑块变会把脸弄脏。衣服的明暗才是「视觉风格」
    /// 真正看得出来地方。
    nonisolated(unsafe) static var shadeShiftDelta: Float = 0

    /// 反向外壳描边材质（inverted hull）。
    ///
    /// 做法：同一份顶点再画一遍，沿法线外扩一点点，**只画背面**（`cullMode = .front`），
    /// 于是只有轮廓外沿多出一圈暗线。外扩在 `.geometry` 入口点里做（本机实测可用）。
    ///
    /// - Parameter width: 世界坐标外扩量（米）。`0` 表示不要描边（返回 nil）。
    static func outlineMaterial(_ p: MToonParams, width: Float) -> SCNMaterial? {
        guard width > 1e-5 else { return nil }
        let m = SCNMaterial()
        m.name = "MToonOutline"
        // `.constant`：描边是纯色，不该被光照影响 —— 一受光就会出现半边亮半边暗的
        // 断线，比不画还难看。
        m.lightingModel = .constant
        m.diffuse.contents = NSColor(
            srgbRed: CGFloat(p.outlineColor.x),
            green: CGFloat(p.outlineColor.y),
            blue: CGFloat(p.outlineColor.z),
            alpha: 1
        )
        m.isDoubleSided = false
        m.cullMode = .front
        m.writesToDepthBuffer = true
        m.readsFromDepthBuffer = true
        // 描边不投影：外壳比本体大一圈，投影出来会让地面上的影子胖一圈。
        m.shaderModifiers = [.geometry: """
        #pragma body
        _geometry.position.xyz += normalize(_geometry.normal) * \(String(format: "%.5f", width));
        """]
        return m
    }

    /// fragment 修饰符与 GLTFSceneKit 已有的（alphaCutOff 等）合并：
    /// 各自的 #pragma arguments 汇总，body 顺序拼接（先 alpha 处理，后 toon 上色）。
    private static func mergeFragmentModifiers(_ existing: String, _ toon: String) -> String {
        func split(_ s: String) -> (args: String, body: String) {
            var args = ""
            var body = ""
            var inArgs = false
            var inBody = false
            for line in s.split(separator: "\n", omittingEmptySubsequences: false) {
                let l = line.trimmingCharacters(in: .whitespaces)
                if l.hasPrefix("#pragma arguments") { inArgs = true; inBody = false; continue }
                if l.hasPrefix("#pragma body") { inBody = true; inArgs = false; continue }
                if l.hasPrefix("//") || l.isEmpty { continue }
                if inArgs { args += l + "\n" }
                if inBody { body += l + "\n" }
            }
            return (args, body)
        }
        let a = split(existing)
        let b = split(toon)
        var out = "#pragma arguments\n\n" + a.args + (a.args.isEmpty ? "" : "\n")
        out += "#pragma body\n\n" + a.body + "\n" + b.body
        return out
    }

    /// 按材质名/节点名分类。兼容两套命名：
    /// - VRoid 导出（VRM 1.0/0.x）：F00_000_00_Face_00_SKIN / ..._Hair_...
    /// - Alicia Solid：face / skin / hair / Fhair / eyeball …
    static func classify(materialName: String, nodeName: String = "") -> MToonPart {
        let m = materialName.lowercased()
        let n = nodeName.lowercased()
        let all = m + " " + n
        if all.contains("face") || all.contains("skin") || all.contains("eye")
            || m == "head" || n.contains("head") {
            return .face
        }
        if all.contains("hair") || all.contains("fringe") { return .hair }
        return .cloth
    }

    /// 遍历 VRM 子树，给每个几何材质按分类挂 MToon fragment 修饰符。
    /// GLTFSceneKit 默认按 PBR 直出，VRM 的 MToon 扩展不被识别，
    /// 这里用 SceneKit 修饰符还原动漫观感；已有 .fragment（alphaCutOff）做拼接。
    static func apply(to root: SCNNode) {
        var queue: [SCNNode] = [root]
        while let node = queue.popLast() {
            if let geom = node.geometry {
                for mat in geom.materials {
                    guard mat.shaderModifiers?[.fragment] == nil
                          || !mat.shaderModifiers![.fragment]!.contains("shadeFactor") else { continue }
                    let part = classify(materialName: mat.name ?? "", nodeName: node.name ?? "")
                    let toon = fragmentModifier(for: part)
                    var mods = mat.shaderModifiers ?? [:]
                    if let existing = mods[.fragment], !existing.isEmpty {
                        mods[.fragment] = mergeFragmentModifiers(existing, toon)
                    } else {
                        mods[.fragment] = toon
                    }
                    mat.shaderModifiers = mods
                }
            }
            queue.append(contentsOf: node.childNodes)
        }
    }
}
