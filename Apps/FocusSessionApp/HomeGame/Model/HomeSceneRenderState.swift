import Foundation

/// 三维场景每帧需要的一份「状态快照」。
///
/// 这个类型原先定义在旧的二维渲染器 `HomeSceneRenderer.swift` 里，
/// 二维场景退役后它仍然是三维视图和 ViewModel 之间的唯一接口，所以单独留在模型层。
/// 它描述的是「画面需要知道的游戏状态」，不含任何绘制方式。
struct HomeSceneRenderState: Equatable, Sendable {
    var profile: HomeProfile
    var scene: HomeScene
    var characterPosition: WorldPoint
    var characterFacing: CharacterFacing = .front
    var isWalking: Bool = false
    var isSitting: Bool = false
    var isWorking: Bool = false
    var walkPhase: Double = 0
    var time: Double = 0
    var isNight: Bool = false
    var showCharacter: Bool = true
}
