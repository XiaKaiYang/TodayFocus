import AppKit
import CoreGraphics
import SceneKit
import SwiftUI

struct HomeSceneKitView: NSViewRepresentable {
    @ObservedObject var viewModel: HomeGameViewModel

    func makeNSView(context: Context) -> HomeSceneKitNSView {
        let view = HomeSceneKitNSView(frame: .zero)
        view.viewModel = viewModel
        return view
    }

    func updateNSView(_ nsView: HomeSceneKitNSView, context: Context) {
        nsView.viewModel = viewModel
        nsView.updateState(viewModel.renderState)
    }
}

@MainActor
final class HomeSceneKitNSView: SCNView {
    weak var viewModel: HomeGameViewModel?

    private let cabinScene = SCNScene()
    private var cameraNode = SCNNode()

    // Dynamic Nodes
    private var characterNode = SCNNode()
    private var windowBackdropNode = SCNNode()
    private var windowSunbeamNode = SCNNode()
    private var windowFloorSplashNode = SCNNode()
    private var windowApertureLightNode = SCNNode()
    private var fairyLightNode = SCNNode()
    private var sunMoonLightNode = SCNNode()
    private var ambientLightNode = SCNNode()
    private var bedsideLampLightNode = SCNNode()

    // My Dream Setup Dynamic Nodes
    private var dualMonitorNode = SCNNode()
    private var leftMonitorScreenNode = SCNNode()
    private var rightMonitorScreenNode = SCNNode()
    private var monitorBacklightNode = SCNNode()
    private var screenBarLightNode = SCNNode()
    private var pcChassisNode = SCNNode()
    private var pcSideWindowNode = SCNNode()
    private var pcInteriorLightNode = SCNNode()
    private var nanoleafNode = SCNNode()
    private var deskMatNode = SCNNode()
    private var keyboardUnderglowLightNode = SCNNode()
    private var cameraTargetNode = SCNNode()
    private var lastAppliedTheme: DreamSetupTheme?
    private var isFirstPersonActive: Bool = false
    private var firstPersonYaw: CGFloat = .pi / 4
    private var firstPersonPitch: CGFloat = 0.0
    private var lastMouseLocation: NSPoint?
    private var isDraggingLook: Bool = false
    private var lastSeatedState: Bool = false

    // 自由摆放层（RoomKit 驱动）
    private let placementsRoot = SCNNode()
    private let selectionRing = SCNNode()
    private var placementNodes: [UUID: SCNNode] = [:]
    /// 建节点时的「外观签名」。只比 itemID 不够 ——
    /// 换色和镜像不会换 itemID，以前换色后模型不刷新，玩家以为染色坏了。
    private var placementLooks: [UUID: String] = [:]
    private var isDraggingFurniture = false

    /// 房间自带装饰（`RoomFixture`）的节点。它们不走程序化建模，
    /// 节点在 `buildDecoratedInterior` 里一次建好，之后只由摆放系统挪位置。
    /// 键是写死的 UUID，和存档里那份对得上。
    private var fixtureNodes: [UUID: SCNNode] = [:]
    private var fixturePrototypes: [String: SCNNode] = [:]
    private var guitarOriginalMaterials: [ObjectIdentifier: [SCNMaterial]] = [:]

    /// 等距视角下的正交缩放比例（默认 5.4，越小越近，越大越远）。
    private var currentOrthoScale: CGFloat = 5.4
    private static let minOrthoScale: CGFloat = 1.6
    private static let maxOrthoScale: CGFloat = 9.5

    private var displayTimer: Timer?
    private var lastNightState: Bool?
    private var lastWalkPhase: Double = 0
    private var lastFacing: CharacterFacing = .front
    private var characterRig: (any AvatarRig)?
    private var lastCharacterAppearance: CharacterAppearance?

    // 魔法穿衣镜：独立场景 + 独立 VRM 实例，绝不触碰主场景（防闪烁）
    private var mirrorGlassMaterial: SCNMaterial?
    private var mirrorRenderer: SCNRenderer?
    private var mirrorScene: SCNScene?
    private var mirrorRig: VRMAvatarRig?
    private var mirrorCamNode: SCNNode?
    private var mirrorTargetNode: SCNNode?
    private var mirrorTickCounter = 0
    /// 当前镜子是否正照出角色（配合迟滞防止边界来回跳）
    private var mirrorShowingCharacter = false
    private var lastCharacterPos: WorldPoint?
    private var characterYaw: CGFloat = .pi / 4
    /// 唯一的游戏时钟。用单调时间，窗口失活/恢复不会攒出一次巨额位移。
    private var lastTickTime: CFTimeInterval?

    override init(frame frameRect: NSRect, options: [String: Any]? = nil) {
        super.init(frame: frameRect, options: options)
        setupView()
        buildScene()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            stopLoop()
        } else {
            startLoop()
        }
    }

    private func setupView() {
        scene = cabinScene
        backgroundColor = NSColor(
            srgbRed: CGFloat(HomePalette.deepInk.red) / 255.0,
            green: CGFloat(HomePalette.deepInk.green) / 255.0,
            blue: CGFloat(HomePalette.deepInk.blue) / 255.0,
            alpha: 1.0
        )
        antialiasingMode = .multisampling4X
        autoenablesDefaultLighting = false
        rendersContinuously = true
    }

    private func buildScene() {
        setupCamera()
        setupLighting()
        buildRoomShell()
        buildWindowOpeningAndBackdrop()
        buildDecoratedInterior()
        buildCharacter()
        buildSunbeamDustMotes()

        // 自由摆放层：家具不再写死在 buildDecoratedInterior 里，
        // 而是全部由 RoomLayout 驱动。这棵子树是唯一会随存档变化的东西。
        cabinScene.rootNode.addChildNode(placementsRoot)
        configureSelectionRing()
        cabinScene.rootNode.addChildNode(selectionRing)
        syncRoom(viewModel?.roomEditor.layout ?? RoomCatalog.starterLayout())
    }


    // MARK: - Camera (Isometric Orthographic / Free Orbit 3D)

    private func setupCamera() {
        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        camera.orthographicScale = 5.4
        camera.zNear = 0.1
        camera.zFar = 100

        cameraNode = SCNNode()
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(9.9, 8.35, 9.2)

        cameraTargetNode = SCNNode()
        cameraTargetNode.position = SCNVector3(3.3, 0.55, 2.6)
        cabinScene.rootNode.addChildNode(cameraTargetNode)

        let lookAt = SCNLookAtConstraint(target: cameraTargetNode)
        lookAt.isGimbalLockEnabled = true
        cameraNode.constraints = [lookAt]

        cabinScene.rootNode.addChildNode(cameraNode)
    }

    func updateCameraMode(isFirstPerson: Bool) {
        isFirstPersonActive = isFirstPerson
        allowsCameraControl = false

        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.5
        if isFirstPerson {
            cameraNode.camera?.usesOrthographicProjection = false
            cameraNode.camera?.fieldOfView = 68
            cameraNode.camera?.zNear = 0.05
            cameraNode.camera?.zFar = 60
            cameraNode.constraints = []
            characterNode.isHidden = true

            firstPersonYaw = characterYaw
            viewModel?.firstPersonYaw = Double(characterYaw)
            firstPersonPitch = viewModel?.isSeatedAtDesk == true ? -0.06 : 0.0

            // 眼高与 1.44m 人物模型对齐（坐姿眼高 = 座面 0.46 + 躯干 0.51）
            // 眼高与 1.58m VRM 模型对齐（站立眼高 ≈ 1.42）
            let eyeH: CGFloat = viewModel?.isSeatedAtDesk == true ? 1.10 : 1.42
            cameraNode.position = SCNVector3(
                characterNode.position.x,
                characterNode.position.y + eyeH,
                characterNode.position.z
            )
            updateFirstPersonLook()
        } else {
            characterNode.isHidden = false
            cameraNode.camera?.usesOrthographicProjection = true
            cameraNode.camera?.orthographicScale = currentOrthoScale
            cameraNode.camera?.zNear = 0.1
            cameraNode.camera?.zFar = 100
            cameraNode.position = SCNVector3(9.9, 8.35, 9.2)
            let lookAt = SCNLookAtConstraint(target: cameraTargetNode)
            lookAt.isGimbalLockEnabled = true
            cameraNode.constraints = [lookAt]
        }
        SCNTransaction.commit()
    }

    func updateCameraMode(isOrbit: Bool) {
        updateCameraMode(isFirstPerson: isOrbit)
    }

    private func updateFirstPersonLook() {
        let cosPitch = cos(firstPersonPitch)
        let sinPitch = sin(firstPersonPitch)
        let sinYaw = sin(firstPersonYaw)
        let cosYaw = cos(firstPersonYaw)

        // SceneKit 前向视线向量：+Y 向上，水平面上 +X 为右，+Z 为纵深
        let forward = SCNVector3(
            sinYaw * cosPitch,
            sinPitch,
            cosYaw * cosPitch
        )

        let target = SCNVector3(
            cameraNode.position.x + forward.x,
            cameraNode.position.y + forward.y,
            cameraNode.position.z + forward.z
        )

        cameraNode.look(at: target, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
    }

    override func scrollWheel(with event: NSEvent) {
        guard let camera = cameraNode.camera else {
            super.scrollWheel(with: event)
            return
        }
        let deltaY = event.scrollingDeltaY
        guard abs(deltaY) > 0.0001 else { return }

        let sensitivity: CGFloat = event.hasPreciseScrollingDeltas ? 0.008 : 0.08
        let zoomFactor = max(0.75, min(1.25, 1.0 - deltaY * sensitivity))

        if camera.usesOrthographicProjection {
            currentOrthoScale = min(
                max(currentOrthoScale * zoomFactor, Self.minOrthoScale),
                Self.maxOrthoScale
            )
            camera.orthographicScale = currentOrthoScale
            updateSelectionRing()
        } else if isFirstPersonActive {
            camera.fieldOfView = min(max(camera.fieldOfView * zoomFactor, 45.0), 85.0)
        }
    }

    override func magnify(with event: NSEvent) {
        guard let camera = cameraNode.camera else {
            super.magnify(with: event)
            return
        }
        let zoomFactor = max(0.75, min(1.25, 1.0 - event.magnification))
        if camera.usesOrthographicProjection {
            currentOrthoScale = min(
                max(currentOrthoScale * zoomFactor, Self.minOrthoScale),
                Self.maxOrthoScale
            )
            camera.orthographicScale = currentOrthoScale
            updateSelectionRing()
        } else if isFirstPersonActive {
            camera.fieldOfView = min(max(camera.fieldOfView * zoomFactor, 45.0), 85.0)
        }
    }

    // MARK: - Layered Lighting

    private func setupLighting() {
        cabinScene.lightingEnvironment.contents = MDSStudioEnvironment.sharedTexture
        cabinScene.lightingEnvironment.intensity = 0.45

        // 1. Ambient Light
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = NSColor(srgbRed: 0.96, green: 0.93, blue: 0.88, alpha: 1.0)
        ambient.intensity = 180

        ambientLightNode = SCNNode()
        ambientLightNode.light = ambient
        cabinScene.rootNode.addChildNode(ambientLightNode)

        // 2. Sunlight / Moonlight directional beam entering from window
        let sun = SCNLight()
        sun.type = .directional
        sun.color = NSColor(srgbRed: 1.0, green: 0.96, blue: 0.88, alpha: 1.0)
        sun.intensity = 520
        sun.castsShadow = true
        sun.shadowMode = .deferred
        sun.shadowSampleCount = 16
        sun.shadowRadius = 4.5
        sun.shadowColor = NSColor.black.withAlphaComponent(0.28)

        sunMoonLightNode = SCNNode()
        sunMoonLightNode.light = sun
        sunMoonLightNode.position = SCNVector3(3.4, 6.5, -3.5)
        sunMoonLightNode.eulerAngles = SCNVector3(-0.62, 0.72, 0)
        cabinScene.rootNode.addChildNode(sunMoonLightNode)

        // 3. Window Aperture Luminous Omni Light (Gentle sky fill)
        let winAperture = SCNLight()
        winAperture.type = .omni
        winAperture.color = NSColor(srgbRed: 1.0, green: 0.96, blue: 0.88, alpha: 1.0)
        winAperture.intensity = 110
        winAperture.attenuationStartDistance = 0.8
        winAperture.attenuationEndDistance = 6.0
        winAperture.castsShadow = false

        windowApertureLightNode = SCNNode()
        windowApertureLightNode.light = winAperture
        windowApertureLightNode.position = SCNVector3(3.20, 2.1, 0.05)
        cabinScene.rootNode.addChildNode(windowApertureLightNode)

        // 4. Fairy String Lights Warm Amber Glow above Bed (Subtle atmospheric rim, not floodlight)
        let fairy = SCNLight()
        fairy.type = .omni
        fairy.color = NSColor(srgbRed: 1.0, green: 0.88, blue: 0.68, alpha: 1.0)
        fairy.intensity = 10
        fairy.attenuationStartDistance = 0.05
        fairy.attenuationEndDistance = 1.10
        fairy.castsShadow = false

        fairyLightNode = SCNNode()
        fairyLightNode.light = fairy
        fairyLightNode.position = SCNVector3(5.475, 1.95, 0.20)
        cabinScene.rootNode.addChildNode(fairyLightNode)

        // 5. Bedside Reading Lamp (Soft warm localized bedside glow emanating from inside the lamp)
        let bedLamp = SCNLight()
        bedLamp.type = .omni
        bedLamp.color = NSColor(srgbRed: 1.0, green: 0.88, blue: 0.70, alpha: 1.0)
        bedLamp.intensity = 20
        bedLamp.attenuationStartDistance = 0.05
        bedLamp.attenuationEndDistance = 0.80
        bedLamp.castsShadow = false

        bedsideLampLightNode = SCNNode()
        bedsideLampLightNode.light = bedLamp
        bedsideLampLightNode.position = SCNVector3(4.07, 0.74, 0.355)
        cabinScene.rootNode.addChildNode(bedsideLampLightNode)

        // 7. My Dream Setup: Monitor RGB Bias Ambient Light (Wall-wash only, behind screen)
        let monBacklight = SCNLight()
        monBacklight.type = .omni
        monBacklight.color = NSColor(srgbRed: 0.0, green: 0.94, blue: 1.0, alpha: 1.0)
        monBacklight.intensity = 75
        monBacklight.attenuationStartDistance = 0.05
        monBacklight.attenuationEndDistance = 0.85
        monBacklight.castsShadow = false
        monitorBacklightNode = SCNNode()
        monitorBacklightNode.light = monBacklight
        monitorBacklightNode.position = SCNVector3(3.05, 1.45, 0.05)
        cabinScene.rootNode.addChildNode(monitorBacklightNode)

        // 8. My Dream Setup: ScreenBar (Physical fixture only, downward spotlight removed to eliminate desk glare)
        screenBarLightNode = SCNNode()
        screenBarLightNode.position = SCNVector3(2.90, 1.45, 0.32)
        cabinScene.rootNode.addChildNode(screenBarLightNode)

        // 9. My Dream Setup: PC Tower Internal RGB Aura Light (Confined inside case)
        let pcLight = SCNLight()
        pcLight.type = .omni
        pcLight.color = NSColor(srgbRed: 0.0, green: 0.94, blue: 1.0, alpha: 1.0)
        pcLight.intensity = 65
        pcLight.attenuationStartDistance = 0.05
        pcLight.attenuationEndDistance = 0.45
        pcLight.castsShadow = false
        pcInteriorLightNode = SCNNode()
        pcInteriorLightNode.light = pcLight
        pcInteriorLightNode.position = SCNVector3(3.80, 1.08, 0.48)
        cabinScene.rootNode.addChildNode(pcInteriorLightNode)

        // 10. My Dream Setup: Keyboard Underglow Light (Subtle localized rim glow)
        let kbLight = SCNLight()
        kbLight.type = .omni
        kbLight.color = NSColor(srgbRed: 1.0, green: 0.0, blue: 0.55, alpha: 1.0)
        kbLight.intensity = 30
        kbLight.attenuationStartDistance = 0.02
        kbLight.attenuationEndDistance = 0.20
        kbLight.castsShadow = false
        keyboardUnderglowLightNode = SCNNode()
        keyboardUnderglowLightNode.light = kbLight
        keyboardUnderglowLightNode.position = SCNVector3(2.90, 0.88, 0.52)
        cabinScene.rootNode.addChildNode(keyboardUnderglowLightNode)
    }

    // MARK: - Room Shell & Real Architectural Window Opening

    private func buildRoomShell() {
        // 尺寸一律来自 RoomMetrics，和玩法坐标、碰撞、存档共用同一套数。
        let floorWidth = CGFloat(RoomMetrics.width)
        let floorDepth = CGFloat(RoomMetrics.depth)
        let floorThickness: CGFloat = 0.4

        // 3D Raised Oak Floor Platform
        let floorBox = SCNBox(width: floorWidth, height: floorThickness, length: floorDepth, chamferRadius: 0.05)
        let topMat = SCNMaterial()
        topMat.diffuse.contents = HomeSceneKitTextures.woodFloor()
        topMat.diffuse.wrapS = .repeat
        topMat.diffuse.wrapT = .repeat
        topMat.roughness.contents = 0.55
        topMat.specular.contents = NSColor(white: 0.18, alpha: 1.0)

        let sideMat = SCNMaterial()
        sideMat.diffuse.contents = NSColor(srgbRed: 0.32, green: 0.20, blue: 0.12, alpha: 1.0)
        sideMat.roughness.contents = 0.7
        floorBox.materials = [sideMat, sideMat, sideMat, sideMat, topMat, sideMat]

        let floorNode = SCNNode(geometry: floorBox)
        floorNode.position = SCNVector3(floorWidth / 2, -floorThickness / 2, floorDepth / 2)
        cabinScene.rootNode.addChildNode(floorNode)

        let wallMat = SCNMaterial()
        wallMat.diffuse.contents = NSColor(srgbRed: 0.96, green: 0.93, blue: 0.88, alpha: 1.0)
        wallMat.roughness.contents = 0.8

        let wallThick: CGFloat = 0.2
        let wallHeight = CGFloat(RoomMetrics.height)

        // Back-Left Wall (along Z axis, X = 0)
        let leftWallBox = SCNBox(width: wallThick, height: wallHeight, length: floorDepth, chamferRadius: 0.02)
        leftWallBox.firstMaterial = wallMat
        let leftWallNode = SCNNode(geometry: leftWallBox)
        leftWallNode.position = SCNVector3(-wallThick / 2, wallHeight / 2, floorDepth / 2)
        cabinScene.rootNode.addChildNode(leftWallNode)

        // Skirting baseboards along left wall
        let baseboardMat = SCNMaterial()
        baseboardMat.diffuse.contents = NSColor(srgbRed: 0.42, green: 0.26, blue: 0.16, alpha: 1.0)

        let leftSkirting = SCNBox(width: 0.05, height: 0.22, length: floorDepth, chamferRadius: 0)
        leftSkirting.firstMaterial = baseboardMat
        let leftSkirtingNode = SCNNode(geometry: leftSkirting)
        leftSkirtingNode.position = SCNVector3(0.025, 0.11, floorDepth / 2)
        cabinScene.rootNode.addChildNode(leftSkirtingNode)
    }

    // MARK: - Panoramic Window Opening & Beautiful Scenery

    private func buildWindowOpeningAndBackdrop() {
        let wallMat = SCNMaterial()
        wallMat.diffuse.contents = NSColor(srgbRed: 0.96, green: 0.93, blue: 0.88, alpha: 1.0)
        wallMat.roughness.contents = 0.8

        let wallThick: CGFloat = 0.2
        let wallHeight = CGFloat(RoomMetrics.height)
        let floorWidth = CGFloat(RoomMetrics.width)

        // Window opening definition on the back-right wall (Z = 0):
        // Positioned at X from 1.8 to 4.6 (width: 2.8), Y from 1.05 to 2.75 (height: 1.70)
        let winLeft: CGFloat = 1.8
        let winRight: CGFloat = 4.6
        let winBottom: CGFloat = 1.05
        let winTop: CGFloat = 2.75

        // Section 1: Left of window (X: 0 to 1.8)
        let wLeftBox = SCNBox(width: winLeft, height: wallHeight, length: wallThick, chamferRadius: 0.01)
        wLeftBox.firstMaterial = wallMat
        let wLeftNode = SCNNode(geometry: wLeftBox)
        wLeftNode.position = SCNVector3(winLeft / 2, wallHeight / 2, -wallThick / 2)
        cabinScene.rootNode.addChildNode(wLeftNode)

        // Section 2: Right of window (X: 4.6 to 9.0)
        let rightPartW = floorWidth - winRight
        let wRightBox = SCNBox(width: rightPartW, height: wallHeight, length: wallThick, chamferRadius: 0.01)
        wRightBox.firstMaterial = wallMat
        let wRightNode = SCNNode(geometry: wRightBox)
        wRightNode.position = SCNVector3(winRight + rightPartW / 2, wallHeight / 2, -wallThick / 2)
        cabinScene.rootNode.addChildNode(wRightNode)

        // Section 3: Below window (X: 1.8 to 4.6, Y: 0 to 1.05)
        let wBottomBox = SCNBox(width: winRight - winLeft, height: winBottom, length: wallThick, chamferRadius: 0.01)
        wBottomBox.firstMaterial = wallMat
        let wBottomNode = SCNNode(geometry: wBottomBox)
        wBottomNode.position = SCNVector3((winLeft + winRight) / 2, winBottom / 2, -wallThick / 2)
        cabinScene.rootNode.addChildNode(wBottomNode)

        // Section 4: Above window (X: 1.8 to 4.6, Y: 2.75 to 3.6)
        let topH = wallHeight - winTop
        let wTopBox = SCNBox(width: winRight - winLeft, height: topH, length: wallThick, chamferRadius: 0.01)
        wTopBox.firstMaterial = wallMat
        let wTopNode = SCNNode(geometry: wTopBox)
        wTopNode.position = SCNVector3((winLeft + winRight) / 2, winTop + topH / 2, -wallThick / 2)
        cabinScene.rootNode.addChildNode(wTopNode)

        // Skirting boards along right wall sections
        let baseboardMat = SCNMaterial()
        baseboardMat.diffuse.contents = NSColor(srgbRed: 0.42, green: 0.26, blue: 0.16, alpha: 1.0)

        let rightSkirting = SCNBox(width: floorWidth, height: 0.22, length: 0.05, chamferRadius: 0)
        rightSkirting.firstMaterial = baseboardMat
        let rightSkirtingNode = SCNNode(geometry: rightSkirting)
        rightSkirtingNode.position = SCNVector3(floorWidth / 2, 0.11, 0.025)
        cabinScene.rootNode.addChildNode(rightSkirtingNode)

        let winW = winRight - winLeft
        let winH = winTop - winBottom
        let winCenterX = (winLeft + winRight) / 2
        let winCenterY = (winBottom + winTop) / 2

        // PANORAMIC SCENERY BACKDROP OUTSIDE THE WINDOW (Contained strictly within window recess so it never pokes above the wall!)
        let backdropPlane = SCNPlane(width: winW + 0.06, height: winH + 0.06)
        let backdropMat = SCNMaterial()
        backdropMat.diffuse.contents = HomeSceneKitTextures.windowScenery(isNight: false)
        backdropMat.emission.contents = HomeSceneKitTextures.windowScenery(isNight: false)
        backdropMat.lightingModel = .constant // Unlit for radiant sky luminosity
        backdropMat.isDoubleSided = true
        backdropPlane.firstMaterial = backdropMat

        windowBackdropNode = SCNNode(geometry: backdropPlane)
        windowBackdropNode.position = SCNVector3(winCenterX, winCenterY, -0.04)
        cabinScene.rootNode.addChildNode(windowBackdropNode)

        // Window Frame & Crossbar Mullions (Hollow border structure)
        let frameMat = SCNMaterial()
        frameMat.diffuse.contents = NSColor(srgbRed: 0.45, green: 0.30, blue: 0.18, alpha: 1.0)
        frameMat.roughness.contents = 0.55

        let frameThick: CGFloat = 0.08
        let frameDepth: CGFloat = 0.12

        // Top frame bar
        let topFrame = SCNBox(width: winW + frameThick * 2, height: frameThick, length: frameDepth, chamferRadius: 0.015)
        topFrame.firstMaterial = frameMat
        let topFrameNode = SCNNode(geometry: topFrame)
        topFrameNode.position = SCNVector3(winCenterX, winTop + frameThick / 2, 0.0)
        cabinScene.rootNode.addChildNode(topFrameNode)

        // Bottom frame bar
        let bottomFrame = SCNBox(width: winW + frameThick * 2, height: frameThick, length: frameDepth, chamferRadius: 0.015)
        bottomFrame.firstMaterial = frameMat
        let bottomFrameNode = SCNNode(geometry: bottomFrame)
        bottomFrameNode.position = SCNVector3(winCenterX, winBottom - frameThick / 2, 0.0)
        cabinScene.rootNode.addChildNode(bottomFrameNode)

        // Left frame bar
        let leftFrame = SCNBox(width: frameThick, height: winH, length: frameDepth, chamferRadius: 0.015)
        leftFrame.firstMaterial = frameMat
        let leftFrameNode = SCNNode(geometry: leftFrame)
        leftFrameNode.position = SCNVector3(winLeft - frameThick / 2, winCenterY, 0.0)
        cabinScene.rootNode.addChildNode(leftFrameNode)

        // Right frame bar
        let rightFrame = SCNBox(width: frameThick, height: winH, length: frameDepth, chamferRadius: 0.015)
        rightFrame.firstMaterial = frameMat
        let rightFrameNode = SCNNode(geometry: rightFrame)
        rightFrameNode.position = SCNVector3(winRight + frameThick / 2, winCenterY, 0.0)
        cabinScene.rootNode.addChildNode(rightFrameNode)

        // Window Mullion (Vertical center bar)
        let vertMullion = SCNBox(width: 0.045, height: winH, length: 0.06, chamferRadius: 0.008)
        vertMullion.firstMaterial = frameMat
        let vMullionNode = SCNNode(geometry: vertMullion)
        vMullionNode.position = SCNVector3(winCenterX, winCenterY, 0.01)
        cabinScene.rootNode.addChildNode(vMullionNode)

        // Window Mullion (Horizontal center bar)
        let horizMullion = SCNBox(width: winW, height: 0.045, length: 0.06, chamferRadius: 0.008)
        horizMullion.firstMaterial = frameMat
        let hMullionNode = SCNNode(geometry: horizMullion)
        hMullionNode.position = SCNVector3(winCenterX, winCenterY, 0.01)
        cabinScene.rootNode.addChildNode(hMullionNode)

        // Subtle glass pane reflection
        let glassPane = SCNPlane(width: winW, height: winH)
        let glassMat = SCNMaterial()
        glassMat.diffuse.contents = NSColor(srgbRed: 0.85, green: 0.95, blue: 1.0, alpha: 0.08)
        glassMat.specular.contents = NSColor(white: 1.0, alpha: 0.65)
        glassMat.shininess = 0.9
        glassMat.isDoubleSided = true
        glassPane.firstMaterial = glassMat
        let glassNode = SCNNode(geometry: glassPane)
        glassNode.position = SCNVector3(winCenterX, winCenterY, 0.005)
        cabinScene.rootNode.addChildNode(glassNode)

        // Window Sill (Substantial wooden shelf for succulents)
        let sillBox = SCNBox(width: winW + 0.35, height: 0.07, length: 0.28, chamferRadius: 0.015)
        sillBox.firstMaterial = frameMat
        let sillNode = SCNNode(geometry: sillBox)
        sillNode.position = SCNVector3(winCenterX, winBottom - 0.035, 0.12)
        sillNode.castsShadow = true
        cabinScene.rootNode.addChildNode(sillNode)

        // Window Sill Succulent Plant (使用高精度真实 3D 盆栽模型)
        let winPlantContainer = SCNNode()
        winPlantContainer.position = SCNVector3(4.00, 1.15, 0.14)
        if let realPlant = MDSFurnitureArt.fittedNode(
            for: "mds.plant.8",
            width: 0.22, height: 0.28, depth: 0.22,
            surface: .floor
        ) {
            realPlant.position = SCNVector3(0, -0.10, 0)
            winPlantContainer.addChildNode(realPlant)
        }
        adopt(winPlantContainer, as: RoomFixture.windowPlant)

        // 3D Wooden Curtain Rod & Sculpted Pleated Drapery
        let rodGeom = SCNCylinder(radius: 0.016, height: winW + 0.52)
        rodGeom.firstMaterial = frameMat
        let rodNode = SCNNode(geometry: rodGeom)
        rodNode.position = SCNVector3(winCenterX, winTop + 0.12, 0.09)
        rodNode.eulerAngles = SCNVector3(0, 0, CGFloat.pi / 2)
        cabinScene.rootNode.addChildNode(rodNode)

        for finialX in [winLeft - 0.26, winRight + 0.26] {
            let finial = SCNSphere(radius: 0.028)
            finial.firstMaterial = frameMat
            let fNode = SCNNode(geometry: finial)
            fNode.position = SCNVector3(finialX, winTop + 0.12, 0.09)
            cabinScene.rootNode.addChildNode(fNode)
        }

        let curtainMat = SCNMaterial()
        curtainMat.lightingModel = .physicallyBased
        curtainMat.diffuse.contents = NSColor(srgbRed: 0.93, green: 0.89, blue: 0.82, alpha: 1.0)
        curtainMat.roughness.contents = 0.86

        let curtainShadeMat = SCNMaterial()
        curtainShadeMat.lightingModel = .physicallyBased
        curtainShadeMat.diffuse.contents = NSColor(srgbRed: 0.85, green: 0.80, blue: 0.72, alpha: 1.0)
        curtainShadeMat.roughness.contents = 0.88

        for side in [-1.0, 1.0] {
            let baseX = side < 0 ? (winLeft + 0.12) : (winRight - 0.12)
            let drapeGroup = SCNNode()
            drapeGroup.position = SCNVector3(baseX, winCenterY - 0.02, 0.09)
            for pleat in 0..<4 {
                let offset = (CGFloat(pleat) - 1.5) * 0.068
                let pleatCyl = SCNCapsule(capRadius: 0.042, height: winH + 0.28)
                pleatCyl.firstMaterial = (pleat % 2 == 0) ? curtainMat : curtainShadeMat
                let pNode = SCNNode(geometry: pleatCyl)
                pNode.position = SCNVector3(offset, 0, (pleat % 2 == 0) ? 0.012 : -0.008)
                pNode.scale = SCNVector3(1.0, 1.0, 0.65)
                pNode.castsShadow = true
                drapeGroup.addChildNode(pNode)
            }
            cabinScene.rootNode.addChildNode(drapeGroup)
        }

        // SUNLIGHT FLOOR SPLASH POOL (Soft warm pool on oak floor without hard-edged intersecting air planes)
        windowSunbeamNode = SCNNode()
        let splashPlane = SCNPlane(width: 3.2, height: 2.2)
        let splashMat = SCNMaterial()
        splashMat.diffuse.contents = HomeSceneKitTextures.sunbeamFloorSplash(isNight: false)
        splashMat.emission.contents = HomeSceneKitTextures.sunbeamFloorSplash(isNight: false)
        splashMat.blendMode = .add
        splashMat.isDoubleSided = true
        splashMat.writesToDepthBuffer = false
        splashPlane.firstMaterial = splashMat
        windowFloorSplashNode = SCNNode(geometry: splashPlane)
        windowFloorSplashNode.position = SCNVector3(winCenterX + 0.35, 0.005, 1.75)
        windowFloorSplashNode.eulerAngles = SCNVector3(-CGFloat.pi / 2, 0, 0)
        windowFloorSplashNode.opacity = 0.32
        cabinScene.rootNode.addChildNode(windowFloorSplashNode)
    }

    // MARK: - Masterful Lived-in University Student Interior Decor (All Flush to Walls)

    private func buildDecoratedInterior() {
        buildWardrobeAndBoxes()       // 1. Corner Wardrobe (flush to left & back walls)
        buildAirConditioner()         // 2. High on back wall
        buildStudyStation()           // 3. Desk (固定件：专注交互的锚点)
        buildBedsideNightstand()      // 4. Nightstand (flush to back wall between desk & bed)
        buildFairyLights()            // 6. Warm fairy string lights above bed along back wall
        buildCorkboard()              // 7. Memo corkboard on back wall above nightstand
        buildAcousticGuitar()         // 9. Leaning against left wall
        buildMiniFridgeAndSnacks()    // 10. Dorm mini-fridge & snack station (flush to left wall)
        buildFullLengthMirror()       // 11. Full-length mirror (flush to left wall)
        buildEntranceDetails()        // 12. Shoe rack, laundry hamper, door mat, coat rack (flush to left wall)
        buildWallPoster()             // 13. Left wall synthwave art poster
        buildLoungeCorner()           // 14. Beanbag + sleeping cat（地毯已改为可摆放物品）
        // 床 / 书架 / 地毯不再写死：它们由 RoomLayout 驱动，见 syncRoom(_:)。
        //
        // 上面这些装饰**也**已经交给摆放系统了 —— 每个 `buildXxx` 末尾调 `adopt`，
        // 把节点装进一个由 `RoomPlacement` 驱动的容器。美术一行没改，
        // 但它们从此能选中、拖动、删除。书桌是例外：它是「坐下专注」的锚点，
        // 跟着自由摆放跑会让判定点和模型脱节。
    }

    /// 把一个手写装饰节点交给摆放系统。
    ///
    /// 做法是加一层容器：容器的位置由 `RoomPlacement` 决定，原节点降为子节点。
    /// 这样既不用改那一大段建模代码，也不用给它写一套程序化模型 ——
    /// 衣柜的木纹、冰箱门上的贴纸、吉他斜靠的角度全都原样保留。
    ///
    /// 只搬水平位置：原节点的 `y` 留着（豆袋的球心、脏衣篮的柱心都靠它），
    /// 挂墙件则整段减掉 `elevation`，正好把板面对齐到容器原点。
    ///
    /// 朝向要**先归零再交给容器**：手写代码里有些件自己转了 90°（左墙的海报
    /// `eulerAngles.y = π/2`），容器又按 `placement.rotation`（左墙也是 90°）转一遍，
    /// 合起来就是 180° —— 海报正面朝墙里、宽深对调。所以这里把「默认朝向」
    /// 从子节点上扣掉，容器的旋转才是唯一的那一份。归零之后玩家换面墙
    /// 也能正常转过去，不会带着一个固定偏角。
    private func adopt(_ node: SCNNode, as spec: RoomFixture.Spec, attachedLights: [SCNNode] = []) {
        node.removeFromParentNode()

        let wrapper = SCNNode()
        wrapper.name = spec.id.uuidString
        wrapper.position = SCNVector3(
            CGFloat(spec.x),
            CGFloat(spec.elevation),
            CGFloat(spec.z)
        )
        let localY: CGFloat = spec.surface == .floor ? 0 : (node.position.y - CGFloat(spec.elevation))
        node.position = SCNVector3(0, localY, 0)
        node.eulerAngles = SCNVector3(
            node.eulerAngles.x,
            node.eulerAngles.y - CGFloat(spec.defaultRotation * .pi / 180),
            node.eulerAngles.z
        )

        wrapper.addChildNode(node)
        RoomFixtureArt.registerPrototype(node, for: spec.itemID)

        // 隐式碰撞拾取体：确保细长件（如串灯）、空心件及小件能被鼠标 100% 轻松命中
        let hitW = max(CGFloat(spec.width), 0.40)
        let hitH = max(CGFloat(spec.height), 0.40)
        let hitD = max(CGFloat(spec.depth), spec.surface == .wall ? 0.35 : 0.40)
        let hitBox = SCNBox(width: hitW, height: hitH, length: hitD, chamferRadius: 0.01)
        let hitMat = SCNMaterial()
        hitMat.colorBufferWriteMask = []
        hitMat.writesToDepthBuffer = false
        hitBox.firstMaterial = hitMat
        let hitProxy = SCNNode(geometry: hitBox)
        hitProxy.name = "hitProxy.\(spec.id.uuidString)"
        hitProxy.castsShadow = false
        switch spec.surface {
        case .floor:
            hitProxy.position = SCNVector3(0, CGFloat(spec.height) / 2, 0)
        case .wall:
            hitProxy.position = SCNVector3(0, 0, hitD / 2)
        case .ceiling:
            hitProxy.position = SCNVector3(0, -CGFloat(spec.height) / 2, 0)
        }
        wrapper.addChildNode(hitProxy)

        for lightNode in attachedLights {
            let worldPos = lightNode.position
            lightNode.removeFromParentNode()
            lightNode.position = SCNVector3(
                worldPos.x - wrapper.position.x,
                worldPos.y - wrapper.position.y,
                worldPos.z - wrapper.position.z
            )
            wrapper.addChildNode(lightNode)
        }

        fixtureNodes[spec.id] = wrapper
        fixturePrototypes[spec.itemID] = wrapper
    }

    // 1. Wardrobe with Stacked Delivery Boxes in Corner (X=0.0, Z=0.0)
    private func buildWardrobeAndBoxes() {
        let wardrobeNode = SCNNode()
        wardrobeNode.position = SCNVector3(0.65, 0, 0.475)

        if let realCloset = MDSFurnitureArt.fittedNode(
            for: "mds.closet1",
            width: 1.08, height: 2.38, depth: 0.72,
            surface: .floor
        ) {
            wardrobeNode.addChildNode(realCloset)
        }

        if let box1 = MDSFurnitureArt.fittedNode(
            for: "mds.cardboard.box.closed",
            width: 0.48, height: 0.34, depth: 0.44,
            surface: .floor,
            tint: NSColor(srgbRed: 0.78, green: 0.60, blue: 0.42, alpha: 1.0)
        ) {
            box1.position = SCNVector3(-0.18, 2.38, 0.0)
            wardrobeNode.addChildNode(box1)
        }

        if let box2 = MDSFurnitureArt.fittedNode(
            for: "mds.cardboard.box.closed",
            width: 0.38, height: 0.28, depth: 0.36,
            surface: .floor,
            tint: NSColor(srgbRed: 0.82, green: 0.65, blue: 0.46, alpha: 1.0),
            rotateY: 0.22
        ) {
            box2.position = SCNVector3(0.24, 2.38, 0.02)
            wardrobeNode.addChildNode(box2)
        }

        adopt(wardrobeNode, as: RoomFixture.wardrobe)
    }

    // 2. Wall-Mounted Air Conditioner (Split unit on back wall)
    private func buildAirConditioner() {
        let acNode = SCNNode()
        acNode.position = SCNVector3(0.65, 2.50, 0.15)

        let bodyMat = SCNMaterial()
        bodyMat.lightingModel = .physicallyBased
        bodyMat.diffuse.contents = NSColor(srgbRed: 0.95, green: 0.95, blue: 0.96, alpha: 1.0)
        bodyMat.roughness.contents = 0.28
        bodyMat.metalness.contents = 0.08

        let trimMat = SCNMaterial()
        trimMat.lightingModel = .physicallyBased
        trimMat.diffuse.contents = NSColor(srgbRed: 0.78, green: 0.80, blue: 0.84, alpha: 1.0)
        trimMat.roughness.contents = 0.35
        trimMat.metalness.contents = 0.35

        let darkVentMat = SCNMaterial()
        darkVentMat.lightingModel = .physicallyBased
        darkVentMat.diffuse.contents = NSColor(srgbRed: 0.18, green: 0.20, blue: 0.24, alpha: 1.0)
        darkVentMat.roughness.contents = 0.55

        // Main curved split-unit casing
        let acBox = SCNBox(width: 1.12, height: 0.32, length: 0.23, chamferRadius: 0.065)
        acBox.firstMaterial = bodyMat
        let acBody = SCNNode(geometry: acBox)
        acBody.castsShadow = true
        acNode.addChildNode(acBody)

        // Subtle metallic front accent line
        let accentStrip = SCNBox(width: 1.04, height: 0.012, length: 0.015, chamferRadius: 0.004)
        accentStrip.firstMaterial = trimMat
        let stripNode = SCNNode(geometry: accentStrip)
        stripNode.position = SCNVector3(0, 0.02, 0.114)
        acNode.addChildNode(stripNode)

        // Recessed air outlet slot & angled louver blade
        let ventSlot = SCNBox(width: 1.02, height: 0.042, length: 0.03, chamferRadius: 0.008)
        ventSlot.firstMaterial = darkVentMat
        let ventNode = SCNNode(geometry: ventSlot)
        ventNode.position = SCNVector3(0, -0.105, 0.102)
        acNode.addChildNode(ventNode)

        let louverBlade = SCNBox(width: 1.00, height: 0.014, length: 0.045, chamferRadius: 0.004)
        louverBlade.firstMaterial = bodyMat
        let bladeNode = SCNNode(geometry: louverBlade)
        bladeNode.position = SCNVector3(0, -0.115, 0.115)
        bladeNode.eulerAngles = SCNVector3(0.42, 0, 0)
        acNode.addChildNode(bladeNode)

        // Glowing cyan-green digital temperature readout
        let ledMat = SCNMaterial()
        ledMat.diffuse.contents = NSColor(srgbRed: 0.22, green: 0.90, blue: 0.68, alpha: 1.0)
        ledMat.emission.contents = NSColor(srgbRed: 0.22, green: 0.90, blue: 0.68, alpha: 0.9)
        let ledPill = SCNBox(width: 0.065, height: 0.024, length: 0.008, chamferRadius: 0.008)
        ledPill.firstMaterial = ledMat
        let ledNode = SCNNode(geometry: ledPill)
        ledNode.position = SCNVector3(0.38, 0.055, 0.115)
        acNode.addChildNode(ledNode)

        adopt(acNode, as: RoomFixture.airConditioner)
    }

    // MARK: - 3. My Dream Setup Battlestation (7 Independent Movable & Removable Fixtures)
    private func buildStudyStation() {
        func localPos(_ ox: CGFloat, _ oy: CGFloat, _ oz: CGFloat, relativeTo spec: RoomFixture.Spec) -> SCNVector3 {
            SCNVector3(
                3.05 + ox - CGFloat(spec.x),
                oy - CGFloat(spec.elevation),
                0.425 + oz - CGFloat(spec.z)
            )
        }

        let blackMetalMat = SCNMaterial()
        blackMetalMat.lightingModel = .physicallyBased
        blackMetalMat.diffuse.contents = NSColor(srgbRed: 0.14, green: 0.15, blue: 0.18, alpha: 1.0)
        blackMetalMat.metalness.contents = 0.42
        blackMetalMat.roughness.contents = 0.32

        // -----------------------------------------------------------------
        // Part A: Motorized Sit-Stand Gaming Desk (`RoomFixture.desk`)
        // -----------------------------------------------------------------
        let deskSpec = RoomFixture.desk
        let deskNode = SCNNode()
        deskNode.position = SCNVector3(CGFloat(deskSpec.x), CGFloat(deskSpec.elevation), CGFloat(deskSpec.z))

        if let realDesk = MDSFurnitureArt.fittedNode(
            for: "mds.pc.desk.1",
            width: deskSpec.width,
            height: deskSpec.height,
            depth: deskSpec.depth,
            surface: .floor,
            tint: NSColor(srgbRed: 0.36, green: 0.28, blue: 0.22, alpha: 1.0)
        ) {
            deskNode.addChildNode(realDesk)
        }

        adopt(deskNode, as: deskSpec)

        // -----------------------------------------------------------------
        // Part B: Dual 27-inch Curved Gaming Displays + Arm (`RoomFixture.dualMonitors`)
        // -----------------------------------------------------------------
        let monSpec = RoomFixture.dualMonitors
        let currentTheme = DreamSetupTheme.current
        dualMonitorNode = SCNNode()
        dualMonitorNode.position = SCNVector3(CGFloat(monSpec.x), CGFloat(monSpec.elevation), CGFloat(monSpec.z))

        let armClamp = SCNBox(width: 0.09, height: 0.08, length: 0.09, chamferRadius: 0.015)
        armClamp.firstMaterial = blackMetalMat
        let clampNode = SCNNode(geometry: armClamp)
        clampNode.position = localPos(0, 0.88, -0.32, relativeTo: monSpec)
        dualMonitorNode.addChildNode(clampNode)

        let poleGeom = SCNCylinder(radius: 0.018, height: 0.36)
        poleGeom.firstMaterial = blackMetalMat
        let poleNode = SCNNode(geometry: poleGeom)
        poleNode.position = localPos(0, 1.05, -0.32, relativeTo: monSpec)
        dualMonitorNode.addChildNode(poleNode)

        for side: CGFloat in [-1, 1] {
            let armSeg = SCNCapsule(capRadius: 0.013, height: 0.34)
            armSeg.firstMaterial = blackMetalMat
            let aNode = SCNNode(geometry: armSeg)
            aNode.position = localPos(side * 0.16, 1.16, -0.26, relativeTo: monSpec)
            aNode.eulerAngles = SCNVector3(0, 0, -side * CGFloat.pi / 2.25)
            dualMonitorNode.addChildNode(aNode)
        }

        // --- LEFT MONITOR (Active Pro Dark IDE) ---
        let monWidth: CGFloat = 0.58
        let monHeight: CGFloat = 0.35
        let leftMonFrame = SCNBox(width: monWidth + 0.022, height: monHeight + 0.022, length: 0.024, chamferRadius: 0.010)
        leftMonFrame.firstMaterial = blackMetalMat
        let leftMonNode = SCNNode(geometry: leftMonFrame)
        leftMonNode.position = localPos(-0.31, 1.24, -0.15, relativeTo: monSpec)
        leftMonNode.eulerAngles = SCNVector3(0.03, 0.15, 0)
        leftMonNode.castsShadow = true

        let leftScreenGeom = SCNPlane(width: monWidth, height: monHeight)
        let leftScreenMat = SCNMaterial()
        leftScreenMat.diffuse.contents = HomeSceneKitTextures.leftMonitorScreen(theme: currentTheme)
        leftScreenMat.emission.contents = HomeSceneKitTextures.leftMonitorScreen(theme: currentTheme)
        leftScreenMat.isDoubleSided = false
        leftScreenGeom.firstMaterial = leftScreenMat
        leftMonitorScreenNode = SCNNode(geometry: leftScreenGeom)
        leftMonitorScreenNode.position = SCNVector3(0, 0, 0.013)
        leftMonNode.addChildNode(leftMonitorScreenNode)

        // BenQ ScreenBar Task Lamp mounted on Left Monitor
        let sbBracket = SCNBox(width: 0.055, height: 0.04, length: 0.055, chamferRadius: 0.008)
        sbBracket.firstMaterial = blackMetalMat
        let sbBNode = SCNNode(geometry: sbBracket)
        sbBNode.position = SCNVector3(0, monHeight / 2 + 0.018, 0)
        leftMonNode.addChildNode(sbBNode)

        let screenBarGeom = SCNCapsule(capRadius: 0.011, height: 0.44)
        let sbMat = SCNMaterial()
        sbMat.lightingModel = .physicallyBased
        sbMat.diffuse.contents = NSColor(srgbRed: 0.22, green: 0.24, blue: 0.27, alpha: 1.0)
        sbMat.metalness.contents = 0.45
        sbMat.roughness.contents = 0.28
        screenBarGeom.firstMaterial = sbMat
        let sbNode = SCNNode(geometry: screenBarGeom)
        sbNode.position = SCNVector3(0, monHeight / 2 + 0.032, 0.028)
        sbNode.eulerAngles = SCNVector3(0, 0, CGFloat.pi / 2)
        leftMonNode.addChildNode(sbNode)

        dualMonitorNode.addChildNode(leftMonNode)

        // --- RIGHT MONITOR (Cyberpunk Synthwave Wallpaper + Telemetry Gauges) ---
        let rightMonFrame = SCNBox(width: monWidth + 0.022, height: monHeight + 0.022, length: 0.024, chamferRadius: 0.010)
        rightMonFrame.firstMaterial = blackMetalMat
        let rightMonNode = SCNNode(geometry: rightMonFrame)
        rightMonNode.position = localPos(0.31, 1.24, -0.15, relativeTo: monSpec)
        rightMonNode.eulerAngles = SCNVector3(0.03, -0.15, 0)
        rightMonNode.castsShadow = true

        let rightScreenGeom = SCNPlane(width: monWidth, height: monHeight)
        let rightScreenMat = SCNMaterial()
        rightScreenMat.diffuse.contents = HomeSceneKitTextures.rightMonitorScreen(theme: currentTheme)
        rightScreenMat.emission.contents = HomeSceneKitTextures.rightMonitorScreen(theme: currentTheme)
        rightScreenMat.isDoubleSided = false
        rightScreenGeom.firstMaterial = rightScreenMat
        rightMonitorScreenNode = SCNNode(geometry: rightScreenGeom)
        rightMonitorScreenNode.position = SCNVector3(0, 0, 0.013)
        rightMonNode.addChildNode(rightMonitorScreenNode)

        dualMonitorNode.addChildNode(rightMonNode)

        adopt(dualMonitorNode, as: monSpec, attachedLights: [monitorBacklightNode])

        // -----------------------------------------------------------------
        // Part C: "Sea-View" Panoramic Water-Cooled Desktop PC Tower (`RoomFixture.pcTower`)
        // -----------------------------------------------------------------
        let pcSpec = RoomFixture.pcTower
        let pcTower = SCNNode()
        pcTower.position = SCNVector3(CGFloat(pcSpec.x), CGFloat(pcSpec.elevation), CGFloat(pcSpec.z))

        if let realPC = MDSFurnitureArt.fittedNode(
            for: "mds.pc.case.2",
            width: pcSpec.width,
            height: pcSpec.height,
            depth: pcSpec.depth,
            surface: .floor
        ) {
            pcTower.addChildNode(realPC)
        }

        let sideGlassPlane = SCNPlane(width: CGFloat(pcSpec.depth) - 0.05, height: CGFloat(pcSpec.height) - 0.05)
        let sideGlassMat = SCNMaterial()
        sideGlassMat.diffuse.contents = HomeSceneKitTextures.pcSideWindow(theme: currentTheme)
        sideGlassMat.emission.contents = HomeSceneKitTextures.pcSideWindow(theme: currentTheme)
        sideGlassMat.isDoubleSided = true
        sideGlassPlane.firstMaterial = sideGlassMat
        pcSideWindowNode = SCNNode(geometry: sideGlassPlane)
        pcSideWindowNode.position = SCNVector3(-CGFloat(pcSpec.width) / 2 - 0.002, CGFloat(pcSpec.height) / 2, 0)
        pcSideWindowNode.eulerAngles = SCNVector3(0, -CGFloat.pi / 2, 0)
        pcTower.addChildNode(pcSideWindowNode)

        adopt(pcTower, as: pcSpec, attachedLights: [pcInteriorLightNode])

        // -----------------------------------------------------------------
        // Part D: Studio Monitor Speakers + Mic + Headphone Stand (`RoomFixture.deskAudio`)
        // -----------------------------------------------------------------
        let audioSpec = RoomFixture.deskAudio
        let audioNode = SCNNode()
        audioNode.position = SCNVector3(CGFloat(audioSpec.x), CGFloat(audioSpec.elevation), CGFloat(audioSpec.z))

        if let leftSpeaker = MDSFurnitureArt.fittedNode(
            for: "mds.jbl.speakers",
            width: 0.14, height: 0.24, depth: 0.15,
            surface: .floor, rotateY: 0.28
        ) {
            leftSpeaker.position = SCNVector3(0.06, 0, -0.06)
            audioNode.addChildNode(leftSpeaker)
        }

        if let micStand = MDSFurnitureArt.fittedNode(
            for: "mds.mic.on.stand",
            width: 0.18, height: 0.30, depth: 0.16,
            surface: .floor, rotateY: 0.35
        ) {
            micStand.position = SCNVector3(-0.08, 0, 0.08)
            audioNode.addChildNode(micStand)
        }

        if let headphonesStand = MDSFurnitureArt.fittedNode(
            for: "mds.headphones.wooden.stand",
            width: 0.15, height: 0.24, depth: 0.14,
            surface: .floor, rotateY: 0.18
        ) {
            headphonesStand.position = SCNVector3(-0.12, 0, -0.10)
            audioNode.addChildNode(headphonesStand)
        }

        adopt(audioNode, as: audioSpec)

        // -----------------------------------------------------------------
        // Part E: XL Desk Mat + 3D Mechanical Keyboard + 3D Gaming Mouse + Coffee Cup (`RoomFixture.keyboardSet`)
        // -----------------------------------------------------------------
        let kbSpec = RoomFixture.keyboardSet
        let keyboardSetNode = SCNNode()
        keyboardSetNode.position = SCNVector3(CGFloat(kbSpec.x), CGFloat(kbSpec.elevation), CGFloat(kbSpec.z))

        let matGeom = SCNBox(width: 0.92, height: 0.006, length: 0.38, chamferRadius: 0.003)
        let matMat = SCNMaterial()
        matMat.lightingModel = .physicallyBased
        matMat.diffuse.contents = NSColor(srgbRed: 0.12, green: 0.13, blue: 0.16, alpha: 1.0)
        matMat.roughness.contents = 0.92
        matGeom.firstMaterial = matMat
        deskMatNode = SCNNode(geometry: matGeom)
        deskMatNode.position = SCNVector3(0, 0.003, 0)
        keyboardSetNode.addChildNode(deskMatNode)

        if let realKeyboard = MDSFurnitureArt.fittedNode(
            for: "mds.n75.keyboard",
            width: 0.38, height: 0.038, depth: 0.15,
            surface: .floor
        ) {
            realKeyboard.position = SCNVector3(-0.08, 0.006, 0.02)
            keyboardSetNode.addChildNode(realKeyboard)
        }

        if let realMouse = MDSFurnitureArt.fittedNode(
            for: "mds.gaming.mouse.3",
            width: 0.07, height: 0.038, depth: 0.12,
            surface: .floor
        ) {
            realMouse.position = SCNVector3(0.22, 0.006, 0.03)
            keyboardSetNode.addChildNode(realMouse)
        }

        if let coffeeCup = MDSFurnitureArt.fittedNode(
            for: "mds.cafe.coffee.cup",
            width: 0.09, height: 0.11, depth: 0.09,
            surface: .floor
        ) {
            coffeeCup.position = SCNVector3(0.36, 0.006, -0.06)
            keyboardSetNode.addChildNode(coffeeCup)
        }

        if let miniPlant = MDSFurnitureArt.fittedNode(
            for: "mds.miniature.plant",
            width: 0.12, height: 0.14, depth: 0.12,
            surface: .floor
        ) {
            miniPlant.position = SCNVector3(-0.36, 0.006, -0.08)
            keyboardSetNode.addChildNode(miniPlant)
        }

        adopt(keyboardSetNode, as: kbSpec, attachedLights: [keyboardUnderglowLightNode])

        // -----------------------------------------------------------------
        // Part F: 3D Beveled Hexagon RGB Light Panels (`RoomFixture.nanoleaf`)
        // -----------------------------------------------------------------
        let nanoSpec = RoomFixture.nanoleaf
        let nanoContainer = SCNNode()
        nanoContainer.position = SCNVector3(CGFloat(nanoSpec.x), CGFloat(nanoSpec.elevation), CGFloat(nanoSpec.z))

        let hexOffsets: [(CGFloat, CGFloat, NSColor)] = [
            (-0.22, 0.08, NSColor(srgbRed: 0.18, green: 0.86, blue: 0.96, alpha: 1)),
            (-0.07, 0.17, NSColor(srgbRed: 0.94, green: 0.32, blue: 0.72, alpha: 1)),
            (-0.07, -0.01, NSColor(srgbRed: 0.38, green: 0.62, blue: 0.98, alpha: 1)),
            (0.08, 0.08, NSColor(srgbRed: 0.96, green: 0.45, blue: 0.80, alpha: 1)),
            (0.08, -0.10, NSColor(srgbRed: 0.20, green: 0.90, blue: 0.88, alpha: 1)),
            (0.23, 0.17, NSColor(srgbRed: 0.24, green: 0.82, blue: 0.98, alpha: 1)),
            (0.23, -0.01, NSColor(srgbRed: 0.62, green: 0.42, blue: 0.96, alpha: 1))
        ]
        for (hx, hy, hColor) in hexOffsets {
            let rim = SCNCylinder(radius: 0.088, height: 0.018)
            rim.radialSegmentCount = 6
            rim.firstMaterial = blackMetalMat
            let rimNode = SCNNode(geometry: rim)
            rimNode.position = SCNVector3(hx, hy, -0.08)
            rimNode.eulerAngles = SCNVector3(CGFloat.pi / 2, CGFloat.pi / 6, 0)

            let face = SCNCylinder(radius: 0.076, height: 0.022)
            face.radialSegmentCount = 6
            let faceMat = SCNMaterial()
            faceMat.diffuse.contents = hColor
            faceMat.emission.contents = hColor.withAlphaComponent(0.85)
            face.firstMaterial = faceMat
            let faceNode = SCNNode(geometry: face)
            rimNode.addChildNode(faceNode)
            nanoContainer.addChildNode(rimNode)
        }

        adopt(nanoContainer, as: nanoSpec)

        // -----------------------------------------------------------------
        // Part G: High-Back Ergonomic 3D Gaming Chair (`RoomFixture.gamingChair`)
        // -----------------------------------------------------------------
        let chairSpec = RoomFixture.gamingChair
        let chairNode = SCNNode()
        chairNode.position = SCNVector3(CGFloat(chairSpec.x), CGFloat(chairSpec.elevation), CGFloat(chairSpec.z))

        if let realChair = MDSFurnitureArt.fittedNode(
            for: "mds.chair68",
            width: chairSpec.width,
            height: chairSpec.height,
            depth: chairSpec.depth,
            surface: .floor
        ) {
            chairNode.addChildNode(realChair)
        }

        adopt(chairNode, as: chairSpec)
    }

    // 4. Bedside Nightstand (Flush against back wall between desk & bed)
    private func buildBedsideNightstand() {
        let nsNode = SCNNode()
        nsNode.position = SCNVector3(4.35, 0, 0.375)

        if let realCabinet = MDSFurnitureArt.fittedNode(
            for: "mds.bedside.cabinet.2",
            width: 0.52, height: 0.52, depth: 0.48,
            surface: .floor
        ) {
            nsNode.addChildNode(realCabinet)
        }

        if let realLamp = MDSFurnitureArt.fittedNode(
            for: "mds.table.lamp.1.2",
            width: 0.20, height: 0.30, depth: 0.20,
            surface: .floor
        ) {
            realLamp.position = SCNVector3(-0.08, 0.52, -0.02)
            nsNode.addChildNode(realLamp)
        }

        // Smartphone on nightstand
        let phone = SCNBox(width: 0.08, height: 0.010, length: 0.15, chamferRadius: 0.004)
        let phoneMat = SCNMaterial()
        phoneMat.diffuse.contents = NSColor(srgbRed: 0.14, green: 0.15, blue: 0.18, alpha: 1.0)
        phoneMat.emission.contents = NSColor(srgbRed: 0.32, green: 0.62, blue: 0.92, alpha: 0.55)
        phone.firstMaterial = phoneMat
        let phoneNode = SCNNode(geometry: phone)
        phoneNode.position = SCNVector3(0.14, 0.525, 0.08)
        phoneNode.eulerAngles = SCNVector3(0, -0.22, 0)
        nsNode.addChildNode(phoneNode)

        adopt(nsNode, as: RoomFixture.nightstand, attachedLights: [bedsideLampLightNode])
    }

    // 6. Fairy String Lights above Bed along Back Wall
    private func buildFairyLights() {
        let container = SCNNode()
        container.position = SCNVector3(5.475, 1.95, 0.14)

        if let realFairy = MDSFurnitureArt.fittedNode(
            for: "mds.fairy.lights.vertical",
            width: 1.75, height: 0.55, depth: 0.04,
            surface: .wall,
            tint: nil
        ) {
            realFairy.position = SCNVector3(0, 0, 0.01)
            container.addChildNode(realFairy)
        } else {
            // 兜底：仅当 3D 模型未就绪时使用柔和微型灯珠（杜绝刺眼大光球）
            let fairyMat = SCNMaterial()
            fairyMat.diffuse.contents = NSColor(srgbRed: 0.98, green: 0.93, blue: 0.80, alpha: 1.0)
            fairyMat.emission.contents = NSColor(srgbRed: 0.35, green: 0.30, blue: 0.20, alpha: 1.0)
            let bulbGeom = SCNSphere(radius: 0.008)
            bulbGeom.firstMaterial = fairyMat

            for i in 0..<9 {
                let x = -0.80 + CGFloat(i) * 0.20
                let wave = sin(CGFloat(i) * 0.85) * 0.08
                let bulb = SCNNode(geometry: bulbGeom)
                bulb.position = SCNVector3(x, wave, 0.02)
                container.addChildNode(bulb)
            }
        }

        adopt(container, as: RoomFixture.fairyLights, attachedLights: [fairyLightNode])
    }

    // 7. Student Corkboard Memo Board on Back Wall
    private func buildCorkboard() {
        let boardContainer = SCNNode()
        boardContainer.position = SCNVector3(4.35, 1.95, 0.14)

        if let realBoard = MDSFurnitureArt.fittedNode(
            for: "mds.corkboard",
            width: 1.10, height: 0.85, depth: 0.04,
            surface: .wall
        ) {
            boardContainer.addChildNode(realBoard)
        }

        adopt(boardContainer, as: RoomFixture.corkboard)
    }

    // 9. Acoustic Guitar on Stand (Along Left Wall)
    private func buildAcousticGuitar() {
        let gNode = SCNNode()
        gNode.position = SCNVector3(0.24, 0, 1.75)

        if let realGuitar = MDSFurnitureArt.fittedNode(
            for: "mds.guitar.on.stand.2",
            width: 0.34, height: 1.12, depth: 0.38,
            surface: .floor,
            rotateY: .pi / 2
        ) {
            gNode.addChildNode(realGuitar)
        }

        adopt(gNode, as: RoomFixture.guitar)
    }

    // 10. Dorm Mini-Fridge & Snack Station (Flush to Left Wall X=0.0)
    private func buildMiniFridgeAndSnacks() {
        let fridgeNode = SCNNode()
        fridgeNode.position = SCNVector3(0.375, 0, 2.95)

        if let realFridge = MDSFurnitureArt.fittedNode(
            for: "mds.gamer.fridge",
            width: 0.52, height: 0.92, depth: 0.60,
            surface: .floor,
            rotateY: .pi / 2
        ) {
            fridgeNode.addChildNode(realFridge)
        }

        if let realKettle = MDSFurnitureArt.fittedNode(
            for: "mds.kettle",
            width: 0.18, height: 0.20, depth: 0.22,
            surface: .floor,
            rotateY: .pi / 2
        ) {
            realKettle.position = SCNVector3(0, 0.92, -0.12)
            fridgeNode.addChildNode(realKettle)
        }

        if let realCup = MDSFurnitureArt.fittedNode(
            for: "mds.cafe.coffee.cup",
            width: 0.10, height: 0.12, depth: 0.10,
            surface: .floor
        ) {
            realCup.position = SCNVector3(0.05, 0.92, 0.14)
            fridgeNode.addChildNode(realCup)
        }

        adopt(fridgeNode, as: RoomFixture.miniFridge)
    }

    // 11. Full-Length Standing Mirror (Leaning against Left Wall)
    private func buildFullLengthMirror() {
        let mirrorNode = SCNNode()
        mirrorNode.position = SCNVector3(0.24, 0, 3.75)

        let woodMat = SCNMaterial()
        woodMat.lightingModel = .physicallyBased
        woodMat.diffuse.contents = NSColor(srgbRed: 0.62, green: 0.45, blue: 0.30, alpha: 1.0)
        woodMat.roughness.contents = 0.58

        let brassMat = SCNMaterial()
        brassMat.lightingModel = .physicallyBased
        brassMat.diffuse.contents = NSColor(srgbRed: 0.82, green: 0.68, blue: 0.38, alpha: 1.0)
        brassMat.metalness.contents = 0.45
        brassMat.roughness.contents = 0.32

        // Outer sculpted oak frame
        let frame = SCNBox(width: 0.055, height: 1.68, length: 0.54, chamferRadius: 0.024)
        frame.firstMaterial = woodMat
        let fNode = SCNNode(geometry: frame)
        fNode.position = SCNVector3(0, 0.84, 0)
        fNode.castsShadow = true
        mirrorNode.addChildNode(fNode)

        // Inner warm brass bezel
        let innerBezel = SCNBox(width: 0.058, height: 1.60, length: 0.47, chamferRadius: 0.012)
        innerBezel.firstMaterial = brassMat
        let bezelNode = SCNNode(geometry: innerBezel)
        bezelNode.position = SCNVector3(0.004, 0.84, 0)
        mirrorNode.addChildNode(bezelNode)

        // 魔法穿衣镜镜面：显示角色实时全身像（低频离屏渲染）
        let glass = SCNPlane(width: 0.44, height: 1.56)
        let gMat = SCNMaterial()
        gMat.lightingModel = .physicallyBased
        gMat.diffuse.contents = NSColor(srgbRed: 0.16, green: 0.17, blue: 0.20, alpha: 1.0)
        gMat.metalness.contents = 0.10
        gMat.roughness.contents = 0.14
        glass.firstMaterial = gMat
        let gNode = SCNNode(geometry: glass)
        gNode.position = SCNVector3(0.035, 0.84, 0)
        gNode.eulerAngles = SCNVector3(0, CGFloat.pi / 2, 0)
        mirrorNode.addChildNode(gNode)
        mirrorGlassMaterial = gMat

        mirrorNode.eulerAngles = SCNVector3(0, 0, 0.11)
        adopt(mirrorNode, as: RoomFixture.mirror)
    }

    // 12. Entrance Details (Shoe rack, laundry hamper, doormat, coat rack along Left Wall)
    private func buildEntranceDetails() {
        // 3-tier Wooden Shoe Rack with Real 3D Sneakers
        let rackNode = SCNNode()
        rackNode.position = SCNVector3(0.28, 0, 4.50)

        if let realRack = MDSFurnitureArt.fittedNode(
            for: "mds.shoes.stand.1",
            width: 0.36, height: 0.50, depth: 0.80,
            surface: .floor,
            rotateY: .pi / 2
        ) {
            rackNode.addChildNode(realRack)
        }

        if let shoes1 = MDSFurnitureArt.fittedNode(
            for: "mds.shoes.1",
            width: 0.26, height: 0.18, depth: 0.28,
            surface: .floor,
            rotateY: .pi / 2
        ) {
            shoes1.position = SCNVector3(0.02, 0.50, -0.16)
            rackNode.addChildNode(shoes1)
        }

        if let shoes2 = MDSFurnitureArt.fittedNode(
            for: "mds.shoes2",
            width: 0.24, height: 0.16, depth: 0.24,
            surface: .floor,
            rotateY: .pi / 2
        ) {
            shoes2.position = SCNVector3(0.02, 0.50, 0.18)
            rackNode.addChildNode(shoes2)
        }

        adopt(rackNode, as: RoomFixture.shoeRack)

        // Woven Laundry Basket
        let hamperContainer = SCNNode()
        hamperContainer.position = SCNVector3(0.80, 0, 4.72)
        if let realBasket = MDSFurnitureArt.fittedNode(
            for: "mds.round.basket",
            width: 0.44, height: 0.54, depth: 0.44,
            surface: .floor
        ) {
            hamperContainer.addChildNode(realBasket)
        }
        adopt(hamperContainer, as: RoomFixture.hamper)

        // Welcome Floor Mat
        let matContainer = SCNNode()
        matContainer.position = SCNVector3(1.55, 0, 4.625)
        if let realMat = MDSFurnitureArt.fittedNode(
            for: "mds.carpet.3",
            width: 0.65, height: 0.02, depth: 0.95,
            surface: .floor,
            tint: NSColor(srgbRed: 0.42, green: 0.62, blue: 0.48, alpha: 1.0)
        ) {
            matContainer.addChildNode(realMat)
        }
        adopt(matContainer, as: RoomFixture.doormat)

        // Coat rack on left wall with Real 3D Garment & Headphones
        let coatContainer = SCNNode()
        coatContainer.position = SCNVector3(0.14, 1.90, 4.80)

        let woodMat = SCNMaterial()
        woodMat.lightingModel = .physicallyBased
        woodMat.diffuse.contents = NSColor(srgbRed: 0.58, green: 0.42, blue: 0.28, alpha: 1.0)
        woodMat.roughness.contents = 0.62

        let cRack = SCNBox(width: 0.035, height: 0.075, length: 0.58, chamferRadius: 0.012)
        cRack.firstMaterial = woodMat
        let crNode = SCNNode(geometry: cRack)
        crNode.position = SCNVector3(0.02, 0.20, 0)
        coatContainer.addChildNode(crNode)

        if let realJersey = MDSFurnitureArt.fittedNode(
            for: "mds.basketball.jersey",
            width: 0.42, height: 0.56, depth: 0.12,
            surface: .wall,
            rotateY: .pi / 2
        ) {
            realJersey.position = SCNVector3(0.04, -0.14, -0.06)
            coatContainer.addChildNode(realJersey)
        }

        if let wallHeadphones = MDSFurnitureArt.fittedNode(
            for: "mds.headphones.to.wall",
            width: 0.18, height: 0.20, depth: 0.09,
            surface: .wall,
            rotateY: .pi / 2
        ) {
            wallHeadphones.position = SCNVector3(0.04, 0.08, 0.18)
            coatContainer.addChildNode(wallHeadphones)
        }

        adopt(coatContainer, as: RoomFixture.coatRack)
    }

    // 13. Framed Art Poster on Left Wall
    private func buildWallPoster() {
        let posterContainer = SCNNode()
        posterContainer.position = SCNVector3(0.02, 2.00, 3.95)
        posterContainer.eulerAngles = SCNVector3(0, CGFloat.pi / 2, 0)

        let frameMat = SCNMaterial()
        frameMat.lightingModel = .physicallyBased
        frameMat.diffuse.contents = NSColor(srgbRed: 0.22, green: 0.18, blue: 0.16, alpha: 1.0)
        frameMat.roughness.contents = 0.45

        let frameBox = SCNBox(width: 1.12, height: 1.56, length: 0.032, chamferRadius: 0.01)
        frameBox.firstMaterial = frameMat
        let frameNode = SCNNode(geometry: frameBox)
        frameNode.position = SCNVector3(0, 0, 0.016)
        frameNode.castsShadow = true
        posterContainer.addChildNode(frameNode)

        let matBoard = SCNPlane(width: 1.04, height: 1.48)
        let mbMat = SCNMaterial()
        mbMat.diffuse.contents = NSColor(srgbRed: 0.96, green: 0.94, blue: 0.90, alpha: 1.0)
        matBoard.firstMaterial = mbMat
        let mbNode = SCNNode(geometry: matBoard)
        mbNode.position = SCNVector3(0, 0, 0.033)
        posterContainer.addChildNode(mbNode)

        let posterPlane = SCNPlane(width: 0.92, height: 1.36)
        let pMat = SCNMaterial()
        pMat.diffuse.contents = HomeSceneKitTextures.wallPoster()
        posterPlane.firstMaterial = pMat
        let pNode = SCNNode(geometry: posterPlane)
        pNode.position = SCNVector3(0, 0, 0.035)
        posterContainer.addChildNode(pNode)

        adopt(posterContainer, as: RoomFixture.poster)
    }

    // 14. Central Living Area: Sculpted 3D Beanbag Lounge Chair
    private func buildLoungeCorner() {
        let beanContainer = SCNNode()
        beanContainer.position = SCNVector3(3.50, 0, 3.50)

        if let realBeanbag = MDSFurnitureArt.fittedNode(
            for: "mds.bean.bag.chair.new.2",
            width: 0.92, height: 0.62, depth: 0.92,
            surface: .floor,
            tint: NSColor(srgbRed: 0.86, green: 0.54, blue: 0.40, alpha: 1.0),
            rotateY: -0.65
        ) {
            beanContainer.addChildNode(realBeanbag)
        }

        adopt(beanContainer, as: RoomFixture.beanbag)
    }

    // MARK: - 自由摆放（RoomKit）
    //
    // 这一层只做两件事：把 `RoomLayout` 画出来、把鼠标位置换算成房间坐标。
    // 所有规则（能不能放、吸附到哪）都在 `RoomEditor` / `RoomRules` 里，
    // 渲染器不参与判断 —— 否则"预览显示能放、松手却弹回去"这类不一致永远修不完。

    private func configureSelectionRing() {
        let ring = SCNTorus(ringRadius: 0.5, pipeRadius: 0.022)
        let material = SCNMaterial()
        material.diffuse.contents = NSColor(srgbRed: 0.35, green: 0.85, blue: 0.72, alpha: 1)
        material.emission.contents = NSColor(srgbRed: 0.35, green: 0.85, blue: 0.72, alpha: 1)
        // 关掉光照：否则背光那半边会暗掉，看起来像"环断了一截"。
        material.lightingModel = .constant
        ring.firstMaterial = material
        selectionRing.geometry = ring
        // SCNTorus 的环本来就躺在 XZ 平面（轴向 Y），**不要再绕 X 转 90°** ——
        // 转了会变成立在地上的一道拱门。
        selectionRing.eulerAngles = SCNVector3(0, 0, 0)
        selectionRing.isHidden = true
        selectionRing.renderingOrder = 20
    }

    /// 把布局同步到场景。按 id 做差量：只增删改变化的那几件，
    /// 不整体重建 —— 整体重建会让正在拖的家具每一帧都闪一下。
    func syncRoom(_ layout: RoomLayout) {
        let liveIDs = Set(layout.placements.map(\.id))
        for (id, node) in placementNodes where !liveIDs.contains(id) {
            node.removeFromParentNode()
            placementNodes.removeValue(forKey: id)
            placementLooks.removeValue(forKey: id)
        }

        for placement in layout.placements {
            guard let definition = RoomCatalog.definition(id: placement.itemID) else { continue }

            let node: SCNNode
            if let fixture = fixtureNodes[placement.id] {
                // 房间自带的装饰：节点在 `buildDecoratedInterior` 里就建好了，
                // 这里只负责把它挂回场景、摆到位置上。**不能重建** ——
                // 程序化模型画不出衣柜的木纹和冰箱门上的贴纸。
                // 被删掉过一次的会离开场景树（parent == nil），撤销时挂回去即可。
                if fixture.parent == nil {
                    placementsRoot.addChildNode(fixture)
                }
                node = fixture
                placementNodes[placement.id] = fixture
            } else {
                let look = "\(placement.itemID)|\(placement.colorHex ?? "-")|\(placement.mirrored)"
                if let existing = placementNodes[placement.id],
                   placementLooks[placement.id] == look {
                    node = existing
                } else {
                    placementNodes[placement.id]?.removeFromParentNode()
                    node = RoomItemArt.node(for: placement, definition: definition)
                    placementsRoot.addChildNode(node)
                    placementNodes[placement.id] = node
                    placementLooks[placement.id] = look
                }
            }

            node.position = SCNVector3(
                CGFloat(placement.x),
                CGFloat(placement.elevation),
                CGFloat(placement.z)
            )
            node.eulerAngles = SCNVector3(0, CGFloat(placement.rotation * .pi / 180), 0)
            let scale = CGFloat(placement.scale)
            node.scale = SCNVector3(scale, scale, scale)

            // 吉他等特定乐器在桌面/柜顶/床上横放展示
            if placement.itemID.contains("guitar") {
                updateGuitarPresentation(node: node, isElevated: placement.elevation > 0.05)
            }
        }

        updateSelectionRing()
    }

    /// 当吉他被放置在书柜、桌面或床上等承托面时，自动平铺横放；放置在地面时立式展示。
    private func updateGuitarPresentation(node: SCNNode, isElevated: Bool) {
        let guitarModelNode = node.childNodes.first { child in
            guard let name = child.name else { return true }
            return !name.hasPrefix("hitProxy") && !name.hasPrefix("light")
        } ?? node

        if isElevated {
            // 横放于柜顶/桌面/床面：绕 Z 轴旋转 90° 让背板朝下、琴面朝上，琴颈沿长轴平放
            guitarModelNode.eulerAngles = SCNVector3(0, 0, CGFloat.pi / 2)
            guitarModelNode.position = SCNVector3(0.56, 0.06, 0)
            hideGuitarStandIfNeeded(guitarModelNode, hide: true)
        } else {
            // 落地竖立摆放
            guitarModelNode.eulerAngles = SCNVector3(0, 0, 0)
            guitarModelNode.position = SCNVector3(0, 0, 0)
            hideGuitarStandIfNeeded(guitarModelNode, hide: false)
        }

        if let hitProxy = node.childNodes.first(where: { $0.name?.hasPrefix("hitProxy") ?? false }) {
            if isElevated {
                hitProxy.scale = SCNVector3(1.12 / 0.34, 0.18 / 1.12, 1.0)
                hitProxy.position = SCNVector3(0, 0.09, 0)
            } else {
                hitProxy.scale = SCNVector3(1, 1, 1)
                hitProxy.position = SCNVector3(0, CGFloat(RoomFixture.guitar.height) / 2, 0)
            }
        }
    }

    private func hideGuitarStandIfNeeded(_ modelNode: SCNNode, hide: Bool) {
        modelNode.enumerateHierarchy { child, _ in
            guard let geometry = child.geometry, geometry.materials.count >= 6 else { return }
            let key = ObjectIdentifier(geometry)
            if hide {
                if guitarOriginalMaterials[key] == nil {
                    guitarOriginalMaterials[key] = geometry.materials
                }
                var mats = geometry.materials
                let clearMat = SCNMaterial()
                clearMat.diffuse.contents = NSColor.clear
                clearMat.transparency = 0.0
                clearMat.writesToDepthBuffer = false
                for idx in [4, 5] where idx < mats.count {
                    mats[idx] = clearMat
                }
                geometry.materials = mats
            } else if let orig = guitarOriginalMaterials[key] {
                geometry.materials = orig
                guitarOriginalMaterials.removeValue(forKey: key)
            }
        }
    }

    private func updateSelectionRing() {
        guard
            let viewModel,
            viewModel.isRoomEditing,
            let editor = viewModel.roomEditor.selectedPlacement,
            let definition = RoomCatalog.definition(id: editor.itemID)
        else {
            selectionRing.isHidden = true
            return
        }
        selectionRing.isHidden = false
        let wallOffset: Double = definition.surface == .wall ? 0.06 : 0
        selectionRing.position = SCNVector3(
            CGFloat(editor.x),
            CGFloat(editor.elevation + 0.02),
            CGFloat(editor.z)
        )
        let radius = max(definition.width, definition.depth) * editor.scale * 0.62
        selectionRing.scale = SCNVector3(CGFloat(radius * 2), CGFloat(radius * 2), CGFloat(radius * 2))

        if definition.surface == .wall {
            // 挂墙件：把环立起来贴到墙面上。横着飘在半空会让人以为是渲染 bug。
            let side = RoomRules.wallSide(for: editor, definition: definition)
            selectionRing.eulerAngles = SCNVector3(
                CGFloat.pi / 2,
                side == .left ? CGFloat.pi / 2 : 0,
                0
            )
            selectionRing.position = side == .back
                ? SCNVector3(CGFloat(editor.x), CGFloat(editor.elevation), CGFloat(editor.z + wallOffset))
                : SCNVector3(CGFloat(editor.x + wallOffset), CGFloat(editor.elevation), CGFloat(editor.z))
        } else {
            selectionRing.eulerAngles = SCNVector3(0, 0, 0)
        }

        let invalid = viewModel.roomEditor.issue != nil
        let color = invalid
            ? NSColor(srgbRed: 0.92, green: 0.35, blue: 0.32, alpha: 1)
            : NSColor(srgbRed: 0.35, green: 0.85, blue: 0.72, alpha: 1)
        selectionRing.geometry?.firstMaterial?.diffuse.contents = color
        selectionRing.geometry?.firstMaterial?.emission.contents = color
    }

    /// 屏幕点 → 房间坐标。落地家具投到 y = 0 地面基准平面，挂墙家具投到对应墙面上。
    /// 落地家具必须恒定投向 y = 0，确保在桌沿/床沿移动时 (x, z) 严格单调平滑，彻底消除因高度突变引发的反向横跳循环。
    private func roomPoint(from event: NSEvent, wall: RoomWallSide?) -> RoomPoint? {
        let local = convert(event.locationInWindow, from: nil)
        let near = unprojectPoint(SCNVector3(CGFloat(local.x), CGFloat(local.y), 0))
        let far = unprojectPoint(SCNVector3(CGFloat(local.x), CGFloat(local.y), 1))
        let direction = SCNVector3(far.x - near.x, far.y - near.y, far.z - near.z)

        switch wall {
        case .none:
            guard abs(direction.y) > 0.0001 else { return nil }
            let t = -near.y / direction.y
            guard t > 0 else { return nil }
            return RoomPoint(
                x: Double(near.x + direction.x * t),
                y: 0,
                z: Double(near.z + direction.z * t)
            )
        case .some(.back):
            guard abs(direction.z) > 0.0001 else { return nil }
            let plane = CGFloat(RoomMetrics.wallInset)
            let t = (plane - near.z) / direction.z
            guard t > 0 else { return nil }
            return RoomPoint(
                x: Double(near.x + direction.x * t),
                y: Double(near.y + direction.y * t),
                z: Double(plane)
            )
        case .some(.left):
            guard abs(direction.x) > 0.0001 else { return nil }
            let plane = CGFloat(RoomMetrics.wallInset)
            let t = (plane - near.x) / direction.x
            guard t > 0 else { return nil }
            return RoomPoint(
                x: Double(plane),
                y: Double(near.y + direction.y * t),
                z: Double(near.z + direction.z * t)
            )
        }
    }

    private var draggingWallSide: RoomWallSide? {
        guard
            let placement = viewModel?.roomEditor.selectedPlacement,
            let definition = RoomCatalog.definition(id: placement.itemID),
            definition.surface == .wall
        else {
            return nil
        }
        return RoomRules.wallSide(for: placement, definition: definition)
    }

    /// 用 SceneKit 的命中测试找家具。智能优先级：
    /// 1. 当前已选中的家具保持优先抓取；
    /// 2. 叠在床面/桌面上的小物件（或挂在床头正上方的串灯）优先于底部大床/大桌；
    /// 3. 高度更高 / 距离更近的优先。
    private func placementID(at local: NSPoint) -> UUID? {
        let hits = hitTest(local, options: [
            .searchMode: SCNHitTestSearchMode.all.rawValue,
            .ignoreHiddenNodes: true
        ])
        var hitMap: [UUID: Int] = [:]
        for (hitIndex, hit) in hits.enumerated() {
            var node: SCNNode? = hit.node
            while let current = node {
                if let name = current.name {
                    let rawID = name.hasPrefix("hitProxy.") ? String(name.dropFirst(9)) : name
                    if let id = UUID(uuidString: rawID) {
                        if hitMap[id] == nil {
                            hitMap[id] = hitIndex
                        }
                        break
                    }
                }
                node = current.parent
            }
        }
        guard !hitMap.isEmpty, let layout = viewModel?.roomEditor.layout else { return nil }

        // 当前选中的家具正在被直接点击拖拽，保持优先
        if let selectedID = viewModel?.roomEditor.selectedID, hitMap[selectedID] != nil {
            return selectedID
        }

        let sorted = hitMap.keys.sorted { idA, idB in
            guard let pA = layout.placement(id: idA), let defA = RoomCatalog.definition(id: pA.itemID),
                  let pB = layout.placement(id: idB), let defB = RoomCatalog.definition(id: pB.itemID) else {
                return (hitMap[idA] ?? 0) < (hitMap[idB] ?? 0)
            }
            let areaA = defA.width * defA.depth
            let areaB = defB.width * defB.depth

            // 显著更小的一件（如床上的小摆件、枕头、串灯）明显优先于大床/地板/地毯
            if areaA < areaB * 0.55 { return true }
            if areaB < areaA * 0.55 { return false }

            // 挂墙/高层摆放优先于底层
            if abs(pA.elevation - pB.elevation) > 0.15 {
                return pA.elevation > pB.elevation
            }

            return (hitMap[idA] ?? 0) < (hitMap[idB] ?? 0)
        }
        return sorted.first
    }

    override func mouseDown(with event: NSEvent) {
        if viewModel?.isRoomEditing == true {
            let local = convert(event.locationInWindow, from: nil)
            if let id = placementID(at: local),
               let placement = viewModel?.roomEditor.layout.placement(id: id),
               let definition = RoomCatalog.definition(id: placement.itemID) {
                let wall: RoomWallSide? = definition.surface == .wall
                    ? RoomRules.wallSide(for: placement, definition: definition)
                    : nil
                if let point = roomPoint(from: event, wall: wall) {
                    isDraggingFurniture = viewModel?.roomEditor.beginDrag(id: id, at: point) ?? false
                    updateSelectionRing()
                    return
                }
            }
            viewModel?.roomEditor.select(nil)
            isDraggingFurniture = false
            updateSelectionRing()
            return
        }

        if isFirstPersonActive {
            lastMouseLocation = convert(event.locationInWindow, from: nil)
            isDraggingLook = true
            return
        }

        super.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        if viewModel?.isRoomEditing == true, isDraggingFurniture {
            guard let point = roomPoint(from: event, wall: draggingWallSide) else { return }
            viewModel?.roomEditor.drag(to: point)
            if let layout = viewModel?.roomEditor.layout {
                syncRoom(layout)
            }
            updateSelectionRing()
            return
        }

        if isFirstPersonActive, isDraggingLook, let lastLoc = lastMouseLocation {
            let currentLoc = convert(event.locationInWindow, from: nil)
            let dx = currentLoc.x - lastLoc.x
            let dy = currentLoc.y - lastLoc.y
            lastMouseLocation = currentLoc

            let sensitivity: CGFloat = 0.007
            firstPersonYaw -= dx * sensitivity
            firstPersonPitch = max(-1.20, min(1.20, firstPersonPitch + dy * sensitivity))

            viewModel?.firstPersonYaw = Double(firstPersonYaw)
            characterYaw = firstPersonYaw
            characterNode.eulerAngles = SCNVector3(0, characterYaw, 0)
            updateFirstPersonLook()
            return
        }

        super.mouseDragged(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        if viewModel?.isRoomEditing == true, isDraggingFurniture {
            isDraggingFurniture = false
            viewModel?.roomEditor.endDrag()
            if let layout = viewModel?.roomEditor.layout {
                syncRoom(layout)
            }
            updateSelectionRing()
            return
        }

        if isFirstPersonActive {
            isDraggingLook = false
            lastMouseLocation = nil
            return
        }

        super.mouseUp(with: event)
    }

    // MARK: - Character Avatar (3D Articulated Character Rig)

    private func buildCharacter() {
        characterNode = SCNNode()
        let spawn = viewModel?.characterPosition ?? HomeWorld.roomSpawn
        characterNode.position = SCNVector3(CGFloat(spawn.x), 0, CGFloat(spawn.y))
        characterNode.eulerAngles = SCNVector3(0, characterYaw, 0)
        cabinScene.rootNode.addChildNode(characterNode)
        rebuildCharacterRig(appearance: viewModel?.profile.appearance ?? CharacterAppearance())
    }

    /// 角色与镜像共用的 VRM 解析：用户模型优先，Alicia 兜底
    private static func resolveAvatarVRMURL() -> URL? {
        VRMAvatarRig.resolveBundledVRMURL()
    }

    private func rebuildCharacterRig(appearance: CharacterAppearance) {
        guard lastCharacterAppearance != appearance else { return }
        lastCharacterAppearance = appearance

        // 已经有 VRM rig 就只换装，不重建：重载 18MB 的 VRM 会有明显卡顿，
        // 而零件本来就是绑在同一套骨架上的，换装只需要增删几个蒙皮节点。
        if let vrmRig = characterRig as? VRMAvatarRig {
            vrmRig.applyAppearance(appearance)
            return
        }

        characterNode.childNodes.forEach { $0.removeFromParentNode() }

        // 角色模型优先级：用户自己的 VRoid 模型 → Alicia Solid（官方免费）→ 程序化 Q 版
        let rig: any AvatarRig
        if let vrmURL = Self.resolveAvatarVRMURL(),
           let vrmRig = VRMAvatarRig(vrmURL: vrmURL) {
            vrmRig.applyAppearance(appearance)
            rig = vrmRig
        } else {
            rig = Character3DRig(appearance: appearance)
        }
        characterNode.addChildNode(rig.rootNode)
        characterRig = rig
    }

    // MARK: - Particles (Floating Sunbeam Dust Motes)

    private func buildSunbeamDustMotes() {
        // Clean volumetric lighting without harsh particle noise
    }

    // MARK: - Game Loop & Real-Time Sync

    private func startLoop() {
        guard displayTimer == nil else { return }
        lastTickTime = nil
        let timer = Timer(timeInterval: 1.0 / 60.0, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        displayTimer = timer
    }

    private func stopLoop() {
        displayTimer?.invalidate()
        displayTimer = nil
        lastTickTime = nil
    }

    // MARK: - Magic Dressing Mirror (独立场景渲染角色全身像)

    private func updateMirrorSnapshot(time: CFTimeInterval) {
        guard let gMat = mirrorGlassMaterial else { return }
        guard let mainRig = characterRig as? VRMAvatarRig else { return }

        // 穿衣镜逻辑：角色走近（≤1.6m，带迟滞）才亮起照出人像，远了就是暗玻璃
        let mirrorX: CGFloat
        let mirrorZ: CGFloat
        if let placement = viewModel?.roomEditor.layout.placements.first(where: { $0.itemID == RoomFixture.mirror.itemID }) {
            mirrorX = CGFloat(placement.x)
            mirrorZ = CGFloat(placement.z)
        } else {
            mirrorX = 0.24
            mirrorZ = 3.75
        }
        let dist = hypot(characterNode.position.x - mirrorX, characterNode.position.z - mirrorZ)
        let near = mirrorShowingCharacter ? dist <= 1.85 : dist <= 1.55
        if !near {
            if mirrorShowingCharacter {
                gMat.diffuse.contents = NSColor(
                    srgbRed: 0.16, green: 0.17, blue: 0.20, alpha: 1.0
                )
                mirrorShowingCharacter = false
            }
            return
        }
        mirrorShowingCharacter = true

        if mirrorScene == nil {
            guard let device = MTLCreateSystemDefaultDevice(),
                  let vrmURL = Self.resolveAvatarVRMURL(),
                  let rig = VRMAvatarRig(vrmURL: vrmURL)
            else { return }

            // 独立场景：自己的角色实例 + 自己的灯光，与主场景零共享
            let scene = SCNScene()
            scene.background.contents = NSColor(
                srgbRed: 0.13, green: 0.135, blue: 0.16, alpha: 1.0
            )
            scene.rootNode.addChildNode(rig.rootNode)

            let ambient = SCNLight()
            ambient.type = .ambient
            ambient.color = NSColor.white
            ambient.intensity = 430
            let ambNode = SCNNode()
            ambNode.light = ambient
            scene.rootNode.addChildNode(ambNode)

            let key = SCNLight()
            key.type = .directional
            key.intensity = 800
            let keyNode = SCNNode()
            keyNode.light = key
            keyNode.eulerAngles = SCNVector3(-0.5, 0.35, 0)
            scene.rootNode.addChildNode(keyNode)

            // 2.6m + 40° 视场 ≈ 1.89m 竖向画幅，框住全身
            let cam = SCNCamera()
            cam.fieldOfView = 40
            let camNode = SCNNode()
            camNode.camera = cam
            camNode.position = SCNVector3(0, 1.30, 2.6)
            let target = SCNNode()
            target.position = SCNVector3(0, 0.80, 0)
            camNode.constraints = [SCNLookAtConstraint(target: target)]
            scene.rootNode.addChildNode(camNode)
            scene.rootNode.addChildNode(target)

            let renderer = SCNRenderer(device: device, options: nil)
            renderer.scene = scene
            renderer.pointOfView = camNode

            mirrorScene = scene
            mirrorRig = rig
            mirrorRenderer = renderer
            mirrorCamNode = camNode
            mirrorTargetNode = target
        }
        guard let renderer = mirrorRenderer,
              let mirrorRig,
              let camNode = mirrorCamNode,
              let target = mirrorTargetNode else { return }

        // 只同步骨骼姿态到镜像实例；坐姿时取景跟随下沉
        mirrorRig.adoptPose(of: mainRig)
        let sink = mirrorRig.rootSinkY
        camNode.position = SCNVector3(0, 1.30 + sink, 2.6)
        target.position = SCNVector3(0, 0.80 + sink, 0)

        // 视口比例与镜面 0.44×1.56（≈0.283）一致，避免拉伸变形
        let image = renderer.snapshot(
            atTime: time,
            with: CGSize(width: 224, height: 792),
            antialiasingMode: .none
        )

        // 确定性取向链：NSImage→TIFF→Rep→CGImage（原始像素、磁盘方向=屏幕方向，
        // SceneKit 对 CGImage 不做翻转），再做 u 轴左右镜像 = 真镜子像。
        // 白衣集中在上半 → 头在上（已像素验证）；不再依赖 contentsTransform。
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let cg = rep.cgImage else { return }
        let cw = cg.width
        let ch = cg.height
        guard let ctx = CGContext(
            data: nil,
            width: cw,
            height: ch,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }
        ctx.translateBy(x: CGFloat(cw), y: 0)
        ctx.scaleBy(x: -1, y: 1)
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cw, height: ch))
        guard let mirrored = ctx.makeImage() else { return }

        gMat.diffuse.contents = mirrored
        gMat.diffuse.contentsTransform = SCNMatrix4Identity
    }

    @objc private func tick() {
        guard let viewModel else { return }

        // 0. 先推进游戏状态，再同步画面。
        //    这里是全项目唯一调用 `advance(deltaTime:)` 的地方：
        //    旧二维视图被移除后，若没有这一句，人物就永远不会动。
        let now = CACurrentMediaTime()
        let delta = lastTickTime.map { min(max(now - $0, 0), 0.1) } ?? 0
        lastTickTime = now
        if delta > 0 {
            viewModel.advance(deltaTime: delta)
        }

        // 1. 布局同步。按 id 做差量，12 件家具的字典查表，60fps 完全无压力；
        //    换成"每帧重建整间屋子"就会把拖动的手感毁掉。
        syncRoom(viewModel.roomEditor.layout)

        // 2. 3D 人物位置、朝向与骨骼动画同步
        rebuildCharacterRig(appearance: viewModel.profile.appearance)
        let pos = viewModel.characterPosition
        if viewModel.isSeatedAtDesk {
            if let chair = viewModel.roomEditor.layout.placements.first(where: { $0.itemID == RoomFixture.gamingChair.itemID }) {
                characterNode.position = SCNVector3(CGFloat(chair.x), 0.08, CGFloat(chair.z))
            } else {
                characterNode.position = SCNVector3(CGFloat(pos.x), 0.08, CGFloat(pos.y))
            }
            characterYaw = .pi
            characterNode.eulerAngles = SCNVector3(0, characterYaw, 0)
        } else {
            characterNode.position = SCNVector3(CGFloat(pos.x), 0, CGFloat(pos.y))
            if !isFirstPersonActive {
                if let prev = lastCharacterPos {
                    let dx = pos.x - prev.x
                    let dz = pos.y - prev.y
                    if hypot(dx, dz) > 0.0004 {
                        let targetYaw = atan2(CGFloat(dx), CGFloat(dz))
                        let deltaAngle = atan2(sin(targetYaw - characterYaw), cos(targetYaw - characterYaw))
                        characterYaw += deltaAngle * 0.28
                        characterNode.eulerAngles = SCNVector3(0, characterYaw, 0)
                    }
                }
            }
        }
        lastCharacterPos = pos

        // 3. Fairy lights gentle warm breathing / twinkle (Soft subtle glow, not blinding floodlight)
        let time = CACurrentMediaTime()
        let isNight = lastNightState ?? false
        let baseFairy: CGFloat = isNight ? 12.0 : 8.0
        let twinkle = sin(time * 2.2) * 1.5 + cos(time * 4.1) * 1.0
        fairyLightNode.light?.intensity = CGFloat(max(4.0, baseFairy + twinkle))

        characterRig?.updateAnimation(
            isWalking: viewModel.isWalking,
            isSitting: viewModel.isSeatedAtDesk,
            isWorking: viewModel.isSeatedAtDesk,
            walkPhase: viewModel.renderState.walkPhase,
            time: time
        )

        // 魔法穿衣镜 ~10fps 刷新全身像
        mirrorTickCounter += 1
        if mirrorTickCounter % 6 == 0 {
            updateMirrorSnapshot(time: time)
        }

        // 4. 屏幕 / 机箱灯 / 灯板的配色是固定的，只在第一帧铺一次。
        //    以前这里每帧比对 `viewModel.dreamSetupTheme`，那个可切换的主题已经删了。
        if lastAppliedTheme == nil {
            lastAppliedTheme = DreamSetupTheme.current
            applyDreamSetupTheme(DreamSetupTheme.current)
        }

        if viewModel.isFirstPersonActive != isFirstPersonActive {
            updateCameraMode(isFirstPerson: viewModel.isFirstPersonActive)
        }

        if isFirstPersonActive {
            characterNode.isHidden = true
            if viewModel.isSeatedAtDesk && !lastSeatedState {
                viewModel.firstPersonYaw = .pi
                firstPersonPitch = -0.06
            }
            firstPersonYaw = CGFloat(viewModel.firstPersonYaw)
            characterYaw = firstPersonYaw
            characterNode.eulerAngles = SCNVector3(0, characterYaw, 0)

            let eyeH: CGFloat = viewModel.isSeatedAtDesk ? 1.10 : 1.42
            cameraNode.position = SCNVector3(
                characterNode.position.x,
                characterNode.position.y + eyeH,
                characterNode.position.z
            )
            updateFirstPersonLook()
        }
        lastSeatedState = viewModel.isSeatedAtDesk

        // 5. RGB Aura gentle breathing animation (Soft, non-glaring)
        let baseMon: CGFloat = isNight ? 95.0 : 75.0
        let basePC: CGFloat = isNight ? 85.0 : 65.0
        let baseKB: CGFloat = isNight ? 45.0 : 30.0
        let rgbPulse = CGFloat(sin(time * 2.8)) * 8.0
        monitorBacklightNode.light?.intensity = baseMon + rgbPulse
        pcInteriorLightNode.light?.intensity = basePC + rgbPulse * 0.7
        keyboardUnderglowLightNode.light?.intensity = baseKB + rgbPulse * 0.4
    }

    func applyDreamSetupTheme(_ theme: DreamSetupTheme) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.5

        // 1. Dual Monitor screens
        leftMonitorScreenNode.geometry?.firstMaterial?.diffuse.contents = HomeSceneKitTextures.leftMonitorScreen(theme: theme)
        leftMonitorScreenNode.geometry?.firstMaterial?.emission.contents = HomeSceneKitTextures.leftMonitorScreen(theme: theme)

        rightMonitorScreenNode.geometry?.firstMaterial?.diffuse.contents = HomeSceneKitTextures.rightMonitorScreen(theme: theme)
        rightMonitorScreenNode.geometry?.firstMaterial?.emission.contents = HomeSceneKitTextures.rightMonitorScreen(theme: theme)

        // 2. PC Side Window (Water-cooling loop & components)
        pcSideWindowNode.geometry?.firstMaterial?.diffuse.contents = HomeSceneKitTextures.pcSideWindow(theme: theme)
        pcSideWindowNode.geometry?.firstMaterial?.emission.contents = HomeSceneKitTextures.pcSideWindow(theme: theme)

        // 3. Wall Nanoleaf Hexagon Panels
        nanoleafNode.geometry?.firstMaterial?.diffuse.contents = HomeSceneKitTextures.nanoleafPanels(theme: theme)
        nanoleafNode.geometry?.firstMaterial?.emission.contents = HomeSceneKitTextures.nanoleafPanels(theme: theme)

        // 4. XL Desk Mat (clean charcoal cloth mat under 3D keyboard & mouse)
        deskMatNode.geometry?.firstMaterial?.diffuse.contents = NSColor(srgbRed: 0.12, green: 0.13, blue: 0.16, alpha: 1.0)

        // 5. RGB Lights
        monitorBacklightNode.light?.color = theme.primaryColor
        pcInteriorLightNode.light?.color = theme.primaryColor
        keyboardUnderglowLightNode.light?.color = theme.secondaryColor

        SCNTransaction.commit()
    }

    func updateState(_ state: HomeSceneRenderState) {
        if lastNightState != state.isNight {
            lastNightState = state.isNight
            applyDayNight(isNight: state.isNight)
        }
        if let viewModel {
            syncRoom(viewModel.roomEditor.layout)
        }
    }

    private func applyDayNight(isNight: Bool) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.8

        if isNight {
            // Night mood: Deep tranquil indigo ambient, pale moonlight through window, cozy warm lamps
            cabinScene.lightingEnvironment.intensity = 0.20
            ambientLightNode.light?.color = NSColor(srgbRed: 0.18, green: 0.22, blue: 0.36, alpha: 1.0)
            ambientLightNode.light?.intensity = 100

            sunMoonLightNode.light?.color = NSColor(srgbRed: 0.45, green: 0.60, blue: 0.92, alpha: 1.0)
            sunMoonLightNode.light?.intensity = 140

            windowApertureLightNode.light?.color = NSColor(srgbRed: 0.35, green: 0.52, blue: 0.85, alpha: 1.0)
            windowApertureLightNode.light?.intensity = 40

            fairyLightNode.light?.intensity = 12
            fairyLightNode.light?.attenuationEndDistance = 1.10
            bedsideLampLightNode.light?.intensity = 28
            bedsideLampLightNode.light?.attenuationEndDistance = 0.80

            // Dream Setup lights at night (Glaring spot light removed, subtle glows)
            screenBarLightNode.light?.intensity = 0
            monitorBacklightNode.light?.intensity = 95
            pcInteriorLightNode.light?.intensity = 85
            keyboardUnderglowLightNode.light?.intensity = 45

            windowBackdropNode.geometry?.firstMaterial?.diffuse.contents = HomeSceneKitTextures.windowScenery(isNight: true)
            windowBackdropNode.geometry?.firstMaterial?.emission.contents = HomeSceneKitTextures.windowScenery(isNight: true)

            windowFloorSplashNode.geometry?.firstMaterial?.diffuse.contents = HomeSceneKitTextures.sunbeamFloorSplash(isNight: true)
            windowFloorSplashNode.geometry?.firstMaterial?.emission.contents = HomeSceneKitTextures.sunbeamFloorSplash(isNight: true)
            windowFloorSplashNode.opacity = 0.10
        } else {
            // Day mood: Warm studio daylight with balanced contrast
            cabinScene.lightingEnvironment.intensity = 0.45
            ambientLightNode.light?.color = NSColor(srgbRed: 0.96, green: 0.93, blue: 0.89, alpha: 1.0)
            ambientLightNode.light?.intensity = 180

            sunMoonLightNode.light?.color = NSColor(srgbRed: 1.0, green: 0.96, blue: 0.88, alpha: 1.0)
            sunMoonLightNode.light?.intensity = 520

            windowApertureLightNode.light?.color = NSColor(srgbRed: 1.0, green: 0.96, blue: 0.88, alpha: 1.0)
            windowApertureLightNode.light?.intensity = 110

            fairyLightNode.light?.intensity = 8
            fairyLightNode.light?.attenuationEndDistance = 1.10
            bedsideLampLightNode.light?.intensity = 15
            bedsideLampLightNode.light?.attenuationEndDistance = 0.80

            // Dream Setup lights during day (Glaring spot light removed, subtle glows)
            screenBarLightNode.light?.intensity = 0
            monitorBacklightNode.light?.intensity = 75
            pcInteriorLightNode.light?.intensity = 65
            keyboardUnderglowLightNode.light?.intensity = 30

            windowBackdropNode.geometry?.firstMaterial?.diffuse.contents = HomeSceneKitTextures.windowScenery(isNight: false)
            windowBackdropNode.geometry?.firstMaterial?.emission.contents = HomeSceneKitTextures.windowScenery(isNight: false)

            windowFloorSplashNode.geometry?.firstMaterial?.diffuse.contents = HomeSceneKitTextures.sunbeamFloorSplash(isNight: false)
            windowFloorSplashNode.geometry?.firstMaterial?.emission.contents = HomeSceneKitTextures.sunbeamFloorSplash(isNight: false)
            windowFloorSplashNode.opacity = 0.22
        }

        SCNTransaction.commit()
    }
}
