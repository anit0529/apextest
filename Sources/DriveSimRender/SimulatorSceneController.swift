import Foundation
import SceneKit
import simd
import DriveSimCore
import DriveSimVehicles
import DriveSimPhysics

#if os(macOS)
import AppKit
public typealias SimPlatformColor = NSColor
private typealias SimSCNFloat = CGFloat
#else
import UIKit
public typealias SimPlatformColor = UIColor
private typealias SimSCNFloat = Float
#endif

public enum CameraMode: Int, CaseIterable, Codable, Sendable {
    case cockpitFirstPerson = 0
    case driverSeat
    case passengerSeat
    case bonnet
    case frontBumper
    case rearBumper
    case thirdPersonChase
    case cinematicExternal

    public var displayName: String {
        switch self {
        case .cockpitFirstPerson: return "Cockpit"
        case .driverSeat: return "Driver Seat"
        case .passengerSeat: return "Passenger Seat"
        case .bonnet: return "Bonnet"
        case .frontBumper: return "Front Bumper"
        case .rearBumper: return "Rear Bumper"
        case .thirdPersonChase: return "Chase"
        case .cinematicExternal: return "Cinematic"
        }
    }

    public var isInterior: Bool {
        self == .cockpitFirstPerson || self == .driverSeat || self == .passengerSeat
    }
}

public final class SimulatorSceneController: @unchecked Sendable {
    public let scene: SCNScene
    public let cameraNode: SCNNode
    private let sunLightNode: SCNNode
    private let ambientLightNode: SCNNode
    private let worldRoot = SCNNode()
    private let playerVehicleRoot = SCNNode()
    private let chassisNode = SCNNode()

    // Vehicle animated parts
    private var wheelSteerNodes: [SCNNode] = []
    private var wheelSpinNodes: [SCNNode] = []
    private var leftDoorPivot = SCNNode()
    private var rightDoorPivot = SCNNode()
    private var hoodPivot = SCNNode()
    private var trunkPivot = SCNNode()
    private var steeringWheelPivot = SCNNode()
    private var speedNeedlePivot = SCNNode()
    private var rpmNeedlePivot = SCNNode()
    private var wiperLeftPivot = SCNNode()
    private var wiperRightPivot = SCNNode()

    private var headlightL = SCNLight()
    private var headlightR = SCNLight()
    private var headlightMeshMat = SCNMaterial()
    private var brakeLightMat = SCNMaterial()
    private var reverseLightMat = SCNMaterial()
    private var leftIndMat = SCNMaterial()
    private var rightIndMat = SCNMaterial()
    private var dashBacklightMat = SCNMaterial()
    private var ambientStripMat = SCNMaterial()

    // World dynamic elements
    private var roadMat = SCNMaterial()
    private var buildingWindowMat = SCNMaterial()
    private var trafficNodes: [SCNNode] = []
    private var nsSignalNodes: [SCNNode] = []
    private var ewSignalNodes: [SCNNode] = []
    private var rainNode: SCNNode?
    private var rainSystem: SCNParticleSystem?
    private var stationMarkerNodes: [SCNNode] = []

    // Camera state
    public var cameraMode: CameraMode = .thirdPersonChase
    public var cockpitLookYawDeg: Float = 0
    public var cockpitLookPitchDeg: Float = 0
    public var garageOrbitAngleDeg: Float = 35
    public var garageOrbitPitchDeg: Float = 14
    public var garageOrbitDistance: Float = 5.4
    public var isGarageMode: Bool = false

    private var chasePos: SIMD3<Float> = SIMD3<Float>(0, 3, -8)
    private var cinematicAngle: Float = 0
    private var currentSpec: ResolvedVehicleSpec?

    public init() {
        self.scene = SCNScene()
        self.cameraNode = SCNNode()
        self.sunLightNode = SCNNode()
        self.ambientLightNode = SCNNode()

        let cam = SCNCamera()
        cam.zNear = 0.06
        cam.zFar = 950
        cam.fieldOfView = 70
        cam.wantsHDR = false // Keeps Intel UHD 620 & mobile GPUs cool and 60fps+
        cameraNode.camera = cam

        setupLights()
        scene.rootNode.addChildNode(cameraNode)
        scene.rootNode.addChildNode(worldRoot)
        scene.rootNode.addChildNode(playerVehicleRoot)
        playerVehicleRoot.addChildNode(chassisNode)

        buildWorldGeometry()
    }

    private func setupLights() {
        let sun = SCNLight()
        sun.type = .directional
        sun.intensity = 1150
        sun.castsShadow = true
        sun.shadowSampleCount = 2
        sun.shadowMapSize = CGSize(width: 1024, height: 1024)
        sun.shadowRadius = 2.0
        sun.shadowCascadeCount = 2
        sun.maximumShadowDistance = 120
        sunLightNode.light = sun
        sunLightNode.eulerAngles = SCNVector3(-Float.pi * 0.35, Float.pi * 0.25, 0)
        scene.rootNode.addChildNode(sunLightNode)

        let amb = SCNLight()
        amb.type = .ambient
        amb.intensity = 380
        ambientLightNode.light = amb
        scene.rootNode.addChildNode(ambientLightNode)
    }

    public func applyQualityProfile(_ profile: QualityProfile) {
        cameraNode.camera?.zFar = CGFloat(profile.drawDistanceMeters)
        if let sun = sunLightNode.light {
            sun.castsShadow = profile.dynamicShadows
            sun.shadowMapSize = CGSize(width: profile.shadowMapSize, height: profile.shadowMapSize)
        }
        rainNode?.isHidden = !profile.weatherParticles
    }

    // MARK: - Vehicle Construction (Exterior + Functional Cockpit + Customisation)
    public func rebuildVehicle(spec: ResolvedVehicleSpec) {
        self.currentSpec = spec
        chassisNode.childNodes.forEach { $0.removeFromParentNode() }
        wheelSteerNodes.removeAll()
        wheelSpinNodes.removeAll()

        let m = spec.manifest
        let c = spec.customisation
        let dims = m.dimensions
        let halfL = dims.lengthMeters * 0.5
        let halfW = dims.widthMeters * 0.5
        let bodyH = max(0.45, dims.heightMeters * 0.44)
        let cabinH = max(0.38, dims.heightMeters * 0.42)
        let wheelR = m.tyres.wheelRadiusMeters

        // Paint PBR Material
        let paintMat = SCNMaterial()
        paintMat.diffuse.contents = colorFromRGB(c.paintColor)
        switch c.paintFinish {
        case .gloss:
            paintMat.metalness.contents = 0.25
            paintMat.roughness.contents = 0.14
        case .metallic:
            paintMat.metalness.contents = 0.72
            paintMat.roughness.contents = 0.22
        case .matte:
            paintMat.metalness.contents = 0.10
            paintMat.roughness.contents = 0.72
        case .pearl:
            paintMat.metalness.contents = 0.48
            paintMat.roughness.contents = 0.12
            paintMat.emission.contents = colorFromRGB(c.paintColor, scale: 0.06)
        }

        let carbonMat = SCNMaterial()
        carbonMat.diffuse.contents = SimPlatformColor(red: 0.11, green: 0.12, blue: 0.13, alpha: 1)
        carbonMat.metalness.contents = 0.3
        carbonMat.roughness.contents = 0.28

        let glassMat = SCNMaterial()
        let tintAlpha = CGFloat(0.28 + c.windowTint * 0.55)
        glassMat.diffuse.contents = SimPlatformColor(red: 0.08, green: 0.12, blue: 0.16, alpha: tintAlpha)
        glassMat.roughness.contents = 0.05
        glassMat.metalness.contents = 0.15

        let interiorMat = SCNMaterial()
        interiorMat.diffuse.contents = colorFromRGB(c.interiorColor)
        interiorMat.roughness.contents = c.seatMaterial == .alcantara ? 0.88 : (c.seatMaterial == .cloth ? 0.92 : 0.45)

        // Lower floorpan
        let floorGeo = SCNBox(width: CGFloat(dims.widthMeters * 0.94), height: 0.14, length: CGFloat(dims.lengthMeters * 0.92), chamferRadius: 0.04)
        floorGeo.materials = [carbonMat]
        let floorNode = SCNNode(geometry: floorGeo)
        floorNode.position = SCNVector3(0, 0.07, 0)
        chassisNode.addChildNode(floorNode)

        // Front & Rear bumpers
        let frontBumperGeo = SCNBox(width: CGFloat(dims.widthMeters * 0.97), height: CGFloat(bodyH * 0.75), length: CGFloat(dims.lengthMeters * 0.18), chamferRadius: 0.06)
        frontBumperGeo.materials = [paintMat]
        let frontBumper = SCNNode(geometry: frontBumperGeo)
        frontBumper.position = SCNVector3(0, bodyH * 0.42, halfL - dims.lengthMeters * 0.09)
        chassisNode.addChildNode(frontBumper)

        let rearBumperGeo = SCNBox(width: CGFloat(dims.widthMeters * 0.97), height: CGFloat(bodyH * 0.78), length: CGFloat(dims.lengthMeters * 0.18), chamferRadius: 0.06)
        rearBumperGeo.materials = [paintMat]
        let rearBumper = SCNNode(geometry: rearBumperGeo)
        rearBumper.position = SCNVector3(0, bodyH * 0.44, -halfL + dims.lengthMeters * 0.09)
        chassisNode.addChildNode(rearBumper)

        // Category-specific side fenders & silhouette
        let isSUVOrTruck = (m.category == .offRoad || m.category == .suv || m.category == .luxurySUV || m.category == .pickupTruck)
        let isSupercar = (m.category == .supercar || m.category == .hypercar || m.category == .trackFocused)
        let isHatch = (m.category == .hatchback)

        // Engine bay block (visible when hood opens)
        let engineBayGeo = SCNBox(width: CGFloat(dims.widthMeters * 0.46), height: 0.34, length: 0.72, chamferRadius: 0.05)
        let engineMat = SCNMaterial()
        engineMat.diffuse.contents = SimPlatformColor(red: 0.32, green: 0.34, blue: 0.37, alpha: 1)
        engineMat.metalness.contents = 0.75
        engineBayGeo.materials = [engineMat]
        let engineBlock = SCNNode(geometry: engineBayGeo)
        engineBlock.position = SCNVector3(0, 0.28, isSupercar ? -halfL * 0.42 : halfL * 0.56)
        chassisNode.addChildNode(engineBlock)

        // Openable Hood (pivots near windshield base)
        hoodPivot = SCNNode()
        hoodPivot.position = SCNVector3(0, bodyH * 0.85, halfL * 0.30)
        let hoodLen = dims.lengthMeters * (isSupercar ? 0.34 : 0.32)
        let hoodGeo = SCNBox(width: CGFloat(dims.widthMeters * 0.88), height: 0.05, length: CGFloat(hoodLen), chamferRadius: 0.02)
        hoodGeo.materials = [c.bonnetStyle == 2 ? carbonMat : paintMat]
        let hoodMesh = SCNNode(geometry: hoodGeo)
        hoodMesh.position = SCNVector3(0, 0, hoodLen * 0.48)
        hoodMesh.eulerAngles = SCNVector3(Float(isSupercar ? 0.14 : 0.06), 0, 0)
        hoodPivot.addChildNode(hoodMesh)
        chassisNode.addChildNode(hoodPivot)

        // Openable Trunk / Tailgate
        trunkPivot = SCNNode()
        let trunkLen = dims.lengthMeters * (isHatch ? 0.12 : 0.22)
        trunkPivot.position = SCNVector3(0, bodyH * 0.88, -halfL * 0.58)
        let trunkGeo = SCNBox(width: CGFloat(dims.widthMeters * 0.86), height: 0.05, length: CGFloat(trunkLen), chamferRadius: 0.02)
        trunkGeo.materials = [paintMat]
        let trunkMesh = SCNNode(geometry: trunkGeo)
        trunkMesh.position = SCNVector3(0, 0, -trunkLen * 0.45)
        trunkPivot.addChildNode(trunkMesh)
        chassisNode.addChildNode(trunkPivot)

        // Openable Left & Right Doors
        let doorLen = dims.lengthMeters * 0.34
        leftDoorPivot = SCNNode()
        leftDoorPivot.position = SCNVector3(-halfW * 0.94, bodyH * 0.45, halfL * 0.24)
        let doorGeo = SCNBox(width: 0.07, height: CGFloat(bodyH * 0.78), length: CGFloat(doorLen), chamferRadius: 0.02)
        doorGeo.materials = [paintMat]
        let lDoorMesh = SCNNode(geometry: doorGeo)
        lDoorMesh.position = SCNVector3(0, 0, -doorLen * 0.5)
        leftDoorPivot.addChildNode(lDoorMesh)
        chassisNode.addChildNode(leftDoorPivot)

        rightDoorPivot = SCNNode()
        rightDoorPivot.position = SCNVector3(halfW * 0.94, bodyH * 0.45, halfL * 0.24)
        let rDoorMesh = SCNNode(geometry: doorGeo)
        rDoorMesh.position = SCNVector3(0, 0, -doorLen * 0.5)
        rightDoorPivot.addChildNode(rDoorMesh)
        chassisNode.addChildNode(rightDoorPivot)

        // Cabin Roof + Pillars + Windshield + Wipers
        let roofLen = dims.lengthMeters * (isHatch || isSUVOrTruck ? 0.46 : 0.34)
        let roofGeo = SCNBox(width: CGFloat(dims.widthMeters * 0.80), height: 0.06, length: CGFloat(roofLen), chamferRadius: 0.02)
        roofGeo.materials = [paintMat]
        let roofNode = SCNNode(geometry: roofGeo)
        roofNode.position = SCNVector3(0, bodyH + cabinH * 0.88, -dims.lengthMeters * 0.04)
        chassisNode.addChildNode(roofNode)

        // A-Pillars & B-Pillars
        let pillarGeo = SCNBox(width: 0.06, height: CGFloat(cabinH * 0.96), length: 0.07, chamferRadius: 0.01)
        pillarGeo.materials = [interiorMat]
        for side in [-1.0 as Float, 1.0 as Float] {
            let aPillar = SCNNode(geometry: pillarGeo)
            aPillar.position = SCNVector3(side * halfW * 0.78, bodyH + cabinH * 0.42, halfL * 0.14)
            aPillar.eulerAngles = SCNVector3(-0.55, 0, side * 0.14)
            chassisNode.addChildNode(aPillar)

            let cPillar = SCNNode(geometry: pillarGeo)
            cPillar.position = SCNVector3(side * halfW * 0.78, bodyH + cabinH * 0.42, -halfL * 0.30)
            cPillar.eulerAngles = SCNVector3(isHatch ? 0.25 : 0.52, 0, side * 0.14)
            chassisNode.addChildNode(cPillar)
        }

        // Front Windshield (transparent glass)
        let windGeo = SCNPlane(width: CGFloat(dims.widthMeters * 0.78), height: CGFloat(cabinH * 1.12))
        windGeo.materials = [glassMat]
        let windshield = SCNNode(geometry: windGeo)
        windshield.position = SCNVector3(0, bodyH + cabinH * 0.45, halfL * 0.16)
        windshield.eulerAngles = SCNVector3(-0.62, 0, 0)
        chassisNode.addChildNode(windshield)

        // Animated Windshield Wipers
        let wiperGeo = SCNBox(width: 0.025, height: 0.44, length: 0.02, chamferRadius: 0.005)
        wiperGeo.materials = [carbonMat]
        wiperLeftPivot = SCNNode()
        wiperLeftPivot.position = SCNVector3(-0.24, bodyH + 0.04, halfL * 0.27)
        let wl = SCNNode(geometry: wiperGeo)
        wl.position = SCNVector3(0, 0.22, 0)
        wiperLeftPivot.addChildNode(wl)
        wiperLeftPivot.eulerAngles = SCNVector3(-0.62, 0, -1.2)
        chassisNode.addChildNode(wiperLeftPivot)

        wiperRightPivot = SCNNode()
        wiperRightPivot.position = SCNVector3(0.18, bodyH + 0.04, halfL * 0.27)
        let wr = SCNNode(geometry: wiperGeo)
        wr.position = SCNVector3(0, 0.22, 0)
        wiperRightPivot.addChildNode(wr)
        wiperRightPivot.eulerAngles = SCNVector3(-0.62, 0, -1.2)
        chassisNode.addChildNode(wiperRightPivot)

        // Customisation: Racing Stripes, Front Splitter, Side Skirts, Rear Spoiler
        if c.racingStripes {
            let stripeMat = SCNMaterial()
            stripeMat.diffuse.contents = colorFromRGB(c.stripeColor)
            for sx in [-0.14 as Float, 0.14 as Float] {
                let sGeo = SCNBox(width: 0.14, height: 0.015, length: CGFloat(dims.lengthMeters * 0.88), chamferRadius: 0)
                sGeo.materials = [stripeMat]
                let sNode = SCNNode(geometry: sGeo)
                sNode.position = SCNVector3(sx, bodyH + 0.02, 0)
                chassisNode.addChildNode(sNode)
            }
        }
        if c.frontSplitterLevel > 0 {
            let spGeo = SCNBox(width: CGFloat(dims.widthMeters * (1.0 + Float(c.frontSplitterLevel) * 0.03)), height: 0.035, length: CGFloat(0.16 + Float(c.frontSplitterLevel) * 0.07), chamferRadius: 0.01)
            spGeo.materials = [carbonMat]
            let spNode = SCNNode(geometry: spGeo)
            spNode.position = SCNVector3(0, 0.06, halfL + 0.02)
            chassisNode.addChildNode(spNode)
        }
        if c.sideSkirtLevel > 0 {
            let skGeo = SCNBox(width: 0.10, height: 0.05, length: CGFloat(dims.wheelbaseMeters * 0.72), chamferRadius: 0.01)
            skGeo.materials = [carbonMat]
            for side in [-1.0 as Float, 1.0 as Float] {
                let sk = SCNNode(geometry: skGeo)
                sk.position = SCNVector3(side * halfW * 0.99, 0.08, 0)
                chassisNode.addChildNode(sk)
            }
        }
        if c.rearSpoilerLevel > 0 {
            let wingH: Float = [0, 0.06, 0.12, 0.25][min(3, c.rearSpoilerLevel)]
            let wingGeo = SCNBox(width: CGFloat(dims.widthMeters * (0.85 + Float(c.rearSpoilerLevel) * 0.04)), height: 0.03, length: CGFloat(0.14 + Float(c.rearSpoilerLevel) * 0.06), chamferRadius: 0.01)
            wingGeo.materials = [c.rearSpoilerLevel == 3 ? carbonMat : paintMat]
            let wing = SCNNode(geometry: wingGeo)
            wing.position = SCNVector3(0, bodyH + 0.26 + wingH, -halfL + 0.10)
            wing.eulerAngles = SCNVector3(0.08, 0, 0)
            chassisNode.addChildNode(wing)
            if c.rearSpoilerLevel >= 2 {
                let strutGeo = SCNBox(width: 0.03, height: CGFloat(wingH + 0.10), length: 0.09, chamferRadius: 0)
                strutGeo.materials = [carbonMat]
                for sx in [-0.36 as Float, 0.36 as Float] {
                    let st = SCNNode(geometry: strutGeo)
                    st.position = SCNVector3(sx, bodyH + 0.18 + wingH * 0.5, -halfL + 0.10)
                    chassisNode.addChildNode(st)
                }
            }
        }

        // Functional Cockpit Interior (Dash, Gauges, Animated Steering Wheel, Seats, Rearview Mirror, Ambient Light)
        buildCockpitInterior(dims: dims, bodyH: bodyH, cabinH: cabinH, halfL: halfL, custom: c, interiorMat: interiorMat, carbonMat: carbonMat)

        // Headlights, Taillights, Brake Lights, Reverse Lights, Indicators
        buildVehicleLights(dims: dims, bodyH: bodyH, halfL: halfL, halfW: halfW)

        // 4 Detailed Wheels & Tyres
        buildFourWheels(manifest: m, custom: c, wheelR: wheelR)
    }

    private func buildCockpitInterior(
        dims: DimensionsSpec,
        bodyH: Float,
        cabinH: Float,
        halfL: Float,
        custom: VehicleCustomisation,
        interiorMat: SCNMaterial,
        carbonMat: SCNMaterial
    ) {
        let dashY = bodyH * 0.84
        let dashZ = halfL * 0.18

        // Dashboard console
        let dashGeo = SCNBox(width: CGFloat(dims.widthMeters * 0.82), height: 0.28, length: 0.42, chamferRadius: 0.04)
        dashGeo.materials = [interiorMat]
        let dashNode = SCNNode(geometry: dashGeo)
        dashNode.position = SCNVector3(0, dashY, dashZ)
        chassisNode.addChildNode(dashNode)

        // Ambient interior accent strip
        ambientStripMat = SCNMaterial()
        ambientStripMat.diffuse.contents = colorFromRGB(custom.ambientLightColor)
        ambientStripMat.emission.contents = colorFromRGB(custom.ambientLightColor, scale: custom.ambientLightIntensity)
        let stripGeo = SCNBox(width: CGFloat(dims.widthMeters * 0.78), height: 0.015, length: 0.02, chamferRadius: 0)
        stripGeo.materials = [ambientStripMat]
        let stripNode = SCNNode(geometry: stripGeo)
        stripNode.position = SCNVector3(0, dashY + 0.08, dashZ - 0.215)
        chassisNode.addChildNode(stripNode)

        // Instrument Cluster + Needles (positioned in front of driver at x = -0.34)
        let driverX: Float = -0.34
        dashBacklightMat = SCNMaterial()
        dashBacklightMat.diffuse.contents = SimPlatformColor(red: 0.06, green: 0.08, blue: 0.11, alpha: 1)
        dashBacklightMat.emission.contents = SimPlatformColor(red: 0.12, green: 0.22, blue: 0.35, alpha: 1)
        let clusterGeo = SCNBox(width: 0.34, height: 0.12, length: 0.02, chamferRadius: 0.01)
        clusterGeo.materials = [dashBacklightMat]
        let cluster = SCNNode(geometry: clusterGeo)
        cluster.position = SCNVector3(driverX, dashY + 0.15, dashZ - 0.18)
        chassisNode.addChildNode(cluster)

        let needleMat = SCNMaterial()
        needleMat.diffuse.contents = SimPlatformColor.red
        needleMat.emission.contents = SimPlatformColor(red: 0.9, green: 0.15, blue: 0.1, alpha: 1)
        let needleGeo = SCNBox(width: 0.008, height: 0.042, length: 0.006, chamferRadius: 0.002)
        needleGeo.materials = [needleMat]

        speedNeedlePivot = SCNNode()
        speedNeedlePivot.position = SCNVector3(driverX - 0.075, dashY + 0.15, dashZ - 0.195)
        let snMesh = SCNNode(geometry: needleGeo)
        snMesh.position = SCNVector3(0, 0.018, 0)
        speedNeedlePivot.addChildNode(snMesh)
        chassisNode.addChildNode(speedNeedlePivot)

        rpmNeedlePivot = SCNNode()
        rpmNeedlePivot.position = SCNVector3(driverX + 0.075, dashY + 0.15, dashZ - 0.195)
        let rnMesh = SCNNode(geometry: needleGeo)
        rnMesh.position = SCNVector3(0, 0.018, 0)
        rpmNeedlePivot.addChildNode(rnMesh)
        chassisNode.addChildNode(rpmNeedlePivot)

        // Detailed 3D Steering Wheel (rotates 1:1 with steering angle!)
        steeringWheelPivot = SCNNode()
        steeringWheelPivot.position = SCNVector3(driverX, dashY + 0.11, dashZ - 0.34)
        steeringWheelPivot.eulerAngles = SCNVector3(0.32, 0, 0)

        let rimMat = SCNMaterial()
        switch custom.steeringWheelStyle {
        case .factoryLeather:
            rimMat.diffuse.contents = SimPlatformColor(red: 0.14, green: 0.14, blue: 0.16, alpha: 1)
            rimMat.roughness.contents = 0.45
        case .sportAlcantara:
            rimMat.diffuse.contents = SimPlatformColor(red: 0.18, green: 0.19, blue: 0.21, alpha: 1)
            rimMat.roughness.contents = 0.90
        case .gtCarbonFlatBottom:
            rimMat.diffuse.contents = SimPlatformColor(red: 0.10, green: 0.10, blue: 0.12, alpha: 1)
            rimMat.metalness.contents = 0.4
            rimMat.roughness.contents = 0.25
        case .classicWoodRim:
            rimMat.diffuse.contents = SimPlatformColor(red: 0.45, green: 0.24, blue: 0.10, alpha: 1)
            rimMat.roughness.contents = 0.20
        }

        let wheelTorus = SCNTorus(ringRadius: 0.165, pipeRadius: 0.019)
        wheelTorus.materials = [rimMat]
        let wheelRing = SCNNode(geometry: wheelTorus)
        wheelRing.eulerAngles = SCNVector3(Float.pi * 0.5, 0, 0)
        steeringWheelPivot.addChildNode(wheelRing)

        // Top-dead-center stripe on sport/carbon wheels
        let topMarkMat = SCNMaterial()
        topMarkMat.diffuse.contents = SimPlatformColor.red
        let topMark = SCNNode(geometry: SCNCylinder(radius: 0.021, height: 0.024))
        topMark.geometry?.materials = [topMarkMat]
        topMark.position = SCNVector3(0, 0.165, 0)
        topMark.eulerAngles = SCNVector3(0, 0, Float.pi * 0.5)
        steeringWheelPivot.addChildNode(topMark)

        // Steering wheel spokes & center hub
        let hub = SCNNode(geometry: SCNCylinder(radius: 0.055, height: 0.032))
        hub.geometry?.materials = [carbonMat]
        hub.eulerAngles = SCNVector3(Float.pi * 0.5, 0, 0)
        steeringWheelPivot.addChildNode(hub)

        let hSpoke = SCNNode(geometry: SCNBox(width: 0.30, height: 0.028, length: 0.016, chamferRadius: 0.004))
        hSpoke.geometry?.materials = [carbonMat]
        steeringWheelPivot.addChildNode(hSpoke)

        let vSpoke = SCNNode(geometry: SCNBox(width: 0.032, height: 0.15, length: 0.016, chamferRadius: 0.004))
        vSpoke.geometry?.materials = [carbonMat]
        vSpoke.position = SCNVector3(0, -0.075, 0)
        steeringWheelPivot.addChildNode(vSpoke)

        chassisNode.addChildNode(steeringWheelPivot)

        // Driver & Passenger Seats
        let seatWidth: CGFloat = custom.seatDesign == .carbonBucket ? 0.44 : 0.48
        let seatGeo = SCNBox(width: seatWidth, height: 0.65, length: 0.14, chamferRadius: 0.04)
        seatGeo.materials = [interiorMat]
        for sx in [-0.34 as Float, 0.34 as Float] {
            let seatBack = SCNNode(geometry: seatGeo)
            seatBack.position = SCNVector3(sx, bodyH * 0.72, -0.26)
            seatBack.eulerAngles = SCNVector3(-0.18, 0, 0)
            chassisNode.addChildNode(seatBack)
        }

        // Interior Rearview Mirror (reflective metallic mirror housing)
        let mirrorMat = SCNMaterial()
        mirrorMat.diffuse.contents = SimPlatformColor(red: 0.75, green: 0.80, blue: 0.86, alpha: 1)
        mirrorMat.metalness.contents = 0.98
        mirrorMat.roughness.contents = 0.02
        let mirrorNode = SCNNode(geometry: SCNBox(width: 0.22, height: 0.06, length: 0.025, chamferRadius: 0.008))
        mirrorNode.geometry?.materials = [mirrorMat]
        mirrorNode.position = SCNVector3(0, bodyH + cabinH * 0.72, halfL * 0.08)
        chassisNode.addChildNode(mirrorNode)
    }

    private func buildVehicleLights(dims: DimensionsSpec, bodyH: Float, halfL: Float, halfW: Float) {
        headlightMeshMat = SCNMaterial()
        headlightMeshMat.diffuse.contents = SimPlatformColor.white
        headlightMeshMat.emission.contents = SimPlatformColor.black

        brakeLightMat = SCNMaterial()
        brakeLightMat.diffuse.contents = SimPlatformColor(red: 0.6, green: 0.05, blue: 0.05, alpha: 1)
        brakeLightMat.emission.contents = SimPlatformColor.black

        reverseLightMat = SCNMaterial()
        reverseLightMat.diffuse.contents = SimPlatformColor(red: 0.85, green: 0.85, blue: 0.85, alpha: 1)
        reverseLightMat.emission.contents = SimPlatformColor.black

        leftIndMat = SCNMaterial()
        leftIndMat.diffuse.contents = SimPlatformColor(red: 0.8, green: 0.45, blue: 0.05, alpha: 1)
        leftIndMat.emission.contents = SimPlatformColor.black

        rightIndMat = SCNMaterial()
        rightIndMat.diffuse.contents = SimPlatformColor(red: 0.8, green: 0.45, blue: 0.05, alpha: 1)
        rightIndMat.emission.contents = SimPlatformColor.black

        let lightY = bodyH * 0.56
        for side in [-1.0 as Float, 1.0 as Float] {
            let hl = SCNNode(geometry: SCNBox(width: 0.28, height: 0.09, length: 0.05, chamferRadius: 0.02))
            hl.geometry?.materials = [headlightMeshMat]
            hl.position = SCNVector3(side * halfW * 0.68, lightY, halfL - 0.02)
            chassisNode.addChildNode(hl)

            let tl = SCNNode(geometry: SCNBox(width: 0.32, height: 0.09, length: 0.05, chamferRadius: 0.02))
            tl.geometry?.materials = [brakeLightMat]
            tl.position = SCNVector3(side * halfW * 0.68, lightY + 0.04, -halfL + 0.02)
            chassisNode.addChildNode(tl)

            let rl = SCNNode(geometry: SCNBox(width: 0.12, height: 0.06, length: 0.04, chamferRadius: 0.01))
            rl.geometry?.materials = [reverseLightMat]
            rl.position = SCNVector3(side * halfW * 0.36, lightY + 0.04, -halfL + 0.02)
            chassisNode.addChildNode(rl)

            let ind = SCNNode(geometry: SCNBox(width: 0.10, height: 0.06, length: 0.05, chamferRadius: 0.01))
            ind.geometry?.materials = [side < 0 ? leftIndMat : rightIndMat]
            ind.position = SCNVector3(side * halfW * 0.88, lightY + 0.04, -halfL + 0.02)
            chassisNode.addChildNode(ind)
        }

        headlightL = SCNLight()
        headlightL.type = .spot
        headlightL.intensity = 0
        headlightL.spotInnerAngle = 22
        headlightL.spotOuterAngle = 55
        headlightL.attenuationEndDistance = 95
        let hlNodeL = SCNNode()
        hlNodeL.light = headlightL
        hlNodeL.position = SCNVector3(-halfW * 0.65, lightY, halfL)
        hlNodeL.eulerAngles = SCNVector3(-0.08, Float.pi, 0)
        chassisNode.addChildNode(hlNodeL)

        headlightR = SCNLight()
        headlightR.type = .spot
        headlightR.intensity = 0
        headlightR.spotInnerAngle = 22
        headlightR.spotOuterAngle = 55
        headlightR.attenuationEndDistance = 95
        let hlNodeR = SCNNode()
        hlNodeR.light = headlightR
        hlNodeR.position = SCNVector3(halfW * 0.65, lightY, halfL)
        hlNodeR.eulerAngles = SCNVector3(-0.08, Float.pi, 0)
        chassisNode.addChildNode(hlNodeR)
    }

    private func buildFourWheels(manifest m: VehiclePackageManifest, custom c: VehicleCustomisation, wheelR: Float) {
        let dims = m.dimensions
        let halfWB = dims.wheelbaseMeters * 0.5
        let halfTF = dims.frontTrackMeters * 0.5 + c.wheelSpacerMeters
        let halfTR = dims.rearTrackMeters * 0.5 + c.wheelSpacerMeters
        let tyreW = m.tyres.tyreWidthMeters * c.tyreWidthScale

        let tyreMat = SCNMaterial()
        tyreMat.diffuse.contents = SimPlatformColor(red: 0.09, green: 0.09, blue: 0.10, alpha: 1)
        tyreMat.roughness.contents = 0.86

        let rimMat = SCNMaterial()
        rimMat.diffuse.contents = colorFromRGB(c.rimColor)
        rimMat.metalness.contents = 0.85
        rimMat.roughness.contents = 0.18

        let positions: [SIMD3<Float>] = [
            SIMD3<Float>(-halfTF, 0,  halfWB),
            SIMD3<Float>( halfTF, 0,  halfWB),
            SIMD3<Float>(-halfTR, 0, -halfWB),
            SIMD3<Float>( halfTR, 0, -halfWB)
        ]

        let rimRadius = CGFloat(wheelR * (0.58 + (c.wheelSizeInches - 17.0) * 0.02))
        for i in 0..<4 {
            let steerPivot = SCNNode()
            steerPivot.position = SCNVector3(positions[i].x, positions[i].y, positions[i].z)
            let camberRad = (i < 2 ? c.frontCamberDegrees : c.rearCamberDegrees) * .pi / 180.0
            steerPivot.eulerAngles = SCNVector3(0, 0, (i % 2 == 0) ? -camberRad : camberRad)

            let spinPivot = SCNNode()
            let tyreGeo = SCNCylinder(radius: CGFloat(wheelR), height: CGFloat(tyreW))
            tyreGeo.radialSegmentCount = 24
            tyreGeo.materials = [tyreMat]
            let tyreNode = SCNNode(geometry: tyreGeo)
            tyreNode.eulerAngles = SCNVector3(0, 0, Float.pi * 0.5)
            spinPivot.addChildNode(tyreNode)

            let rimGeo = SCNCylinder(radius: rimRadius, height: CGFloat(tyreW * 1.02))
            rimGeo.radialSegmentCount = 16
            rimGeo.materials = [rimMat]
            let rimNode = SCNNode(geometry: rimGeo)
            rimNode.eulerAngles = SCNVector3(0, 0, Float.pi * 0.5)
            spinPivot.addChildNode(rimNode)

            // Cross spokes so wheel rotation is immediately legible
            let spokeGeo = SCNBox(width: CGFloat(tyreW * 1.05), height: rimRadius * 1.8, length: 0.035, chamferRadius: 0)
            spokeGeo.materials = [rimMat]
            let s1 = SCNNode(geometry: spokeGeo)
            let s2 = SCNNode(geometry: spokeGeo)
            s2.eulerAngles = SCNVector3(Float.pi * 0.5, 0, 0)
            spinPivot.addChildNode(s1)
            spinPivot.addChildNode(s2)

            steerPivot.addChildNode(spinPivot)
            playerVehicleRoot.addChildNode(steerPivot)
            wheelSteerNodes.append(steerPivot)
            wheelSpinNodes.append(spinPivot)
        }
    }

    // MARK: - Frame Sync
    public func syncFrame(
        engine: VehicleDynamicsEngine,
        world: DrivingWorld,
        settings: SimSettings,
        dt: Float
    ) {
        // Vehicle root transform
        playerVehicleRoot.position = SCNVector3(engine.position.x, engine.position.y, engine.position.z)
        playerVehicleRoot.eulerAngles = SCNVector3(0, engine.yawRad, 0)
        chassisNode.eulerAngles = SCNVector3(engine.pitchRad, 0, engine.rollRad)

        // Wheels
        let dims = engine.spec.manifest.dimensions
        let halfWB = dims.wheelbaseMeters * 0.5
        let halfTF = dims.frontTrackMeters * 0.5 + engine.spec.customisation.wheelSpacerMeters
        let halfTR = dims.rearTrackMeters * 0.5 + engine.spec.customisation.wheelSpacerMeters
        let wheelR = engine.spec.manifest.tyres.wheelRadiusMeters
        for i in 0..<min(4, wheelSteerNodes.count) {
            let x = (i % 2 == 0 ? -1.0 as Float : 1.0 as Float) * (i < 2 ? halfTF : halfTR)
            let z = (i < 2 ? halfWB : -halfWB)
            let compY = -engine.spec.effectiveGroundClearanceM + (engine.wheels[i].suspensionCompressionM - 0.08) * 0.5
            wheelSteerNodes[i].position = SCNVector3(x, compY, z)
            wheelSteerNodes[i].eulerAngles.y = SimSCNFloat(-engine.wheels[i].steerAngleRad)
            wheelSpinNodes[i].eulerAngles.x = SimSCNFloat(engine.wheels[i].rotationAngleRad)
        }

        // Openable panels
        let doorTargetL: Float = engine.accessories.doorLeftOpen ? 1.05 : 0
        let doorTargetR: Float = engine.accessories.doorRightOpen ? -1.05 : 0
        let hoodTarget: Float = engine.accessories.hoodOpen ? -0.78 : 0
        let trunkTarget: Float = engine.accessories.trunkOpen ? 0.85 : 0
        leftDoorPivot.eulerAngles.y += SimSCNFloat((doorTargetL - Float(leftDoorPivot.eulerAngles.y)) * min(1, dt * 8))
        rightDoorPivot.eulerAngles.y += SimSCNFloat((doorTargetR - Float(rightDoorPivot.eulerAngles.y)) * min(1, dt * 8))
        hoodPivot.eulerAngles.x += SimSCNFloat((hoodTarget - Float(hoodPivot.eulerAngles.x)) * min(1, dt * 8))
        trunkPivot.eulerAngles.x += SimSCNFloat((trunkTarget - Float(trunkPivot.eulerAngles.x)) * min(1, dt * 8))

        // Steering wheel + gauges + wipers
        let wheelRad = -engine.telemetry.steeringWheelAngleDeg * .pi / 180.0
        steeringWheelPivot.eulerAngles.z = SimSCNFloat(wheelRad)

        let speedFrac = min(1.0, engine.telemetry.speedKmh / 260.0)
        speedNeedlePivot.eulerAngles.z = SimSCNFloat(2.1 - speedFrac * 4.2)
        let redline = engine.spec.manifest.engine.redlineRPM + engine.spec.effectiveRedlineBonusRPM
        let rpmFrac = min(1.0, engine.telemetry.engineRPM / max(1000, redline))
        rpmNeedlePivot.eulerAngles.z = SimSCNFloat(2.1 - rpmFrac * 4.2)

        wiperLeftPivot.eulerAngles.z = SimSCNFloat(-1.2 + engine.accessories.wiperAngleRad)
        wiperRightPivot.eulerAngles.z = SimSCNFloat(-1.2 + engine.accessories.wiperAngleRad)

        // Lights
        let hlIntensity: CGFloat = engine.accessories.highBeamsOn ? 2400 : (engine.accessories.headlightsOn ? 1100 : 0)
        headlightL.intensity = hlIntensity
        headlightR.intensity = hlIntensity
        headlightMeshMat.emission.contents = hlIntensity > 0 ? SimPlatformColor.white : SimPlatformColor.black
        brakeLightMat.emission.contents = engine.accessories.brakeLightsOn ? SimPlatformColor.red : SimPlatformColor.black
        reverseLightMat.emission.contents = engine.accessories.reverseLightsOn ? SimPlatformColor.white : SimPlatformColor.black

        let blinkOn = sin(engine.accessories.indicatorBlinkPhase * 7.5) > 0
        let leftActive = (engine.accessories.leftIndicatorOn || engine.accessories.hazardsOn) && blinkOn
        let rightActive = (engine.accessories.rightIndicatorOn || engine.accessories.hazardsOn) && blinkOn
        leftIndMat.emission.contents = leftActive ? SimPlatformColor.orange : SimPlatformColor.black
        rightIndMat.emission.contents = rightActive ? SimPlatformColor.orange : SimPlatformColor.black

        // Environment: Day/Night & Rain
        syncEnvironment(world: world)
        syncTraffic(world: world)

        // Camera
        updateCamera(engine: engine, settings: settings, dt: dt, wheelR: wheelR)
    }

    private func updateCamera(engine: VehicleDynamicsEngine, settings: SimSettings, dt: Float, wheelR: Float) {
        if isGarageMode {
            let yaw = garageOrbitAngleDeg * .pi / 180.0
            let pitch = max(5, min(65, garageOrbitPitchDeg)) * .pi / 180.0
            let r = garageOrbitDistance
            let cx = engine.position.x + sin(yaw) * cos(pitch) * r
            let cy = engine.position.y + 0.7 + sin(pitch) * r
            let cz = engine.position.z + cos(yaw) * cos(pitch) * r
            cameraNode.position = SCNVector3(cx, cy, cz)
            cameraNode.look(at: SCNVector3(engine.position.x, engine.position.y + 0.6, engine.position.z))
            cameraNode.camera?.fieldOfView = 52
            return
        }

        let dims = engine.spec.manifest.dimensions
        let bodyH = max(0.45, dims.heightMeters * 0.44)
        let cabinH = max(0.38, dims.heightMeters * 0.42)
        let halfL = dims.lengthMeters * 0.5
        let fwd = SIMD3<Float>(sin(engine.yawRad), 0, cos(engine.yawRad))
        let right = SIMD3<Float>(cos(engine.yawRad), 0, -sin(engine.yawRad))
        let up = SIMD3<Float>(0, 1, 0)
        let p = engine.position

        func placeLocal(_ local: SIMD3<Float>, lookAhead: Float = 22.0) {
            let worldPos = p + right * local.x + up * local.y + fwd * local.z
            let lookYawRad = cockpitLookYawDeg * .pi / 180.0
            let lookPitchRad = cockpitLookPitchDeg * .pi / 180.0
            let totalYaw = engine.yawRad + lookYawRad
            let lookDir = SIMD3<Float>(sin(totalYaw) * cos(lookPitchRad), sin(lookPitchRad) - engine.pitchRad * 0.5, cos(totalYaw) * cos(lookPitchRad))
            cameraNode.position = SCNVector3(worldPos.x, worldPos.y, worldPos.z)
            let target = worldPos + lookDir * lookAhead
            cameraNode.look(at: SCNVector3(target.x, target.y, target.z))
        }

        switch cameraMode {
        case .cockpitFirstPerson:
            cameraNode.camera?.fieldOfView = CGFloat(settings.cockpitFOV)
            placeLocal(SIMD3<Float>(-0.34, bodyH + cabinH * 0.56, -0.05))
        case .driverSeat:
            cameraNode.camera?.fieldOfView = CGFloat(settings.cockpitFOV + 4)
            placeLocal(SIMD3<Float>(-0.34, bodyH + cabinH * 0.54, -0.18))
        case .passengerSeat:
            cameraNode.camera?.fieldOfView = CGFloat(settings.cockpitFOV)
            placeLocal(SIMD3<Float>(0.34, bodyH + cabinH * 0.54, -0.18))
        case .bonnet:
            cameraNode.camera?.fieldOfView = 72
            placeLocal(SIMD3<Float>(0, bodyH + 0.25, halfL * 0.28))
        case .frontBumper:
            cameraNode.camera?.fieldOfView = 76
            placeLocal(SIMD3<Float>(0, max(0.32, wheelR * 0.9), halfL + 0.15))
        case .rearBumper:
            cameraNode.camera?.fieldOfView = 76
            placeLocal(SIMD3<Float>(0, max(0.35, wheelR * 1.0), -halfL - 0.18), lookAhead: -20.0)
        case .thirdPersonChase:
            cameraNode.camera?.fieldOfView = CGFloat(66 + min(12, engine.telemetry.speedKmh * 0.05))
            let dist = dims.lengthMeters * 1.15 + 1.4
            let desired = p - fwd * dist + SIMD3<Float>(0, dims.heightMeters * 1.15 + 0.65, 0)
            chasePos += (desired - chasePos) * min(1.0, dt * 8.5)
            cameraNode.position = SCNVector3(chasePos.x, chasePos.y, chasePos.z)
            let target = p + fwd * 3.5 + SIMD3<Float>(0, 0.75, 0)
            cameraNode.look(at: SCNVector3(target.x, target.y, target.z))
        case .cinematicExternal:
            cameraNode.camera?.fieldOfView = 56
            cinematicAngle += dt * 0.35
            let r: Float = 6.5
            let cx = p.x + sin(cinematicAngle) * r
            let cz = p.z + cos(cinematicAngle) * r
            cameraNode.position = SCNVector3(cx, p.y + 2.1, cz)
            cameraNode.look(at: SCNVector3(p.x, p.y + 0.6, p.z))
        }
    }

    // MARK: - World Geometry & Dynamic Sky / Weather / Traffic
    private func buildWorldGeometry() {
        // Ground plane
        let groundMat = SCNMaterial()
        groundMat.diffuse.contents = SimPlatformColor(red: 0.16, green: 0.25, blue: 0.14, alpha: 1)
        groundMat.roughness.contents = 0.95
        let ground = SCNNode(geometry: SCNFloor())
        (ground.geometry as? SCNFloor)?.reflectivity = 0.0
        ground.geometry?.materials = [groundMat]
        worldRoot.addChildNode(ground)

        roadMat = SCNMaterial()
        roadMat.diffuse.contents = SimPlatformColor(red: 0.14, green: 0.15, blue: 0.17, alpha: 1)
        roadMat.roughness.contents = 0.75

        // City Avenues
        for coord in [-60.0 as Float, 0, 60.0] {
            let nsRoad = SCNNode(geometry: SCNBox(width: 17, height: 0.04, length: 260, chamferRadius: 0))
            nsRoad.geometry?.materials = [roadMat]
            nsRoad.position = SCNVector3(coord, 0.015, 0)
            worldRoot.addChildNode(nsRoad)

            let ewRoad = SCNNode(geometry: SCNBox(width: 260, height: 0.04, length: 17, chamferRadius: 0))
            ewRoad.geometry?.materials = [roadMat]
            ewRoad.position = SCNVector3(0, 0.016, coord)
            worldRoot.addChildNode(ewRoad)
        }

        // Highway loop ring (48 straight segments)
        for i in 0..<48 {
            let a = Float(i) / 48.0 * .pi * 2.0
            let seg = SCNNode(geometry: SCNBox(width: 24, height: 0.04, length: 26, chamferRadius: 0))
            seg.geometry?.materials = [roadMat]
            seg.position = SCNVector3(cos(a) * 180.0, 0.018, sin(a) * 180.0)
            seg.eulerAngles = SCNVector3(0, -a, 0)
            worldRoot.addChildNode(seg)
        }

        // Test Track & Racing Circuit oval segments + red/white kerbs
        let kerbMat = SCNMaterial()
        kerbMat.diffuse.contents = SimPlatformColor(red: 0.78, green: 0.15, blue: 0.15, alpha: 1)
        for i in 0..<44 {
            let a = Float(i) / 44.0 * .pi * 2.0
            let tx = 340.0 + cos(a) * 85.0
            let tz = sin(a) * 115.0
            let seg = SCNNode(geometry: SCNBox(width: 18, height: 0.05, length: 22, chamferRadius: 0))
            seg.geometry?.materials = [roadMat]
            seg.position = SCNVector3(tx, 0.02, tz)
            seg.eulerAngles = SCNVector3(0, -atan2(-sin(a) * 85.0, cos(a) * 115.0), 0)
            worldRoot.addChildNode(seg)

            if i % 2 == 0 {
                let k = SCNNode(geometry: SCNBox(width: 1.5, height: 0.08, length: 14, chamferRadius: 0))
                k.geometry?.materials = [kerbMat]
                k.position = SCNVector3(340.0 + cos(a) * 74.0, 0.03, sin(a) * 102.0)
                k.eulerAngles = seg.eulerAngles
                worldRoot.addChildNode(k)
            }
        }

        // Parking Challenge Lot & Marked Bay
        let lot = SCNNode(geometry: SCNBox(width: 68, height: 0.04, length: 68, chamferRadius: 0))
        lot.geometry?.materials = [roadMat]
        lot.position = SCNVector3(-140, 0.02, 140)
        worldRoot.addChildNode(lot)

        let bayMat = SCNMaterial()
        bayMat.diffuse.contents = SimPlatformColor.yellow
        bayMat.emission.contents = SimPlatformColor(red: 0.4, green: 0.35, blue: 0.0, alpha: 1)
        let bayOutline = SCNNode(geometry: SCNBox(width: 3.4, height: 0.06, length: 6.0, chamferRadius: 0))
        bayOutline.geometry?.materials = [bayMat]
        bayOutline.position = SCNVector3(-140, 0.025, 140)
        worldRoot.addChildNode(bayOutline)

        // Mountain Hill Mesh & Offroad Patch
        let hillGeo = SCNCone(topRadius: 14, bottomRadius: 130, height: 18)
        let hillMat = SCNMaterial()
        hillMat.diffuse.contents = SimPlatformColor(red: 0.25, green: 0.27, blue: 0.21, alpha: 1)
        hillGeo.materials = [hillMat]
        let hillNode = SCNNode(geometry: hillGeo)
        hillNode.position = SCNVector3(-360, 8.8, -280)
        worldRoot.addChildNode(hillNode)

        let dirtMat = SCNMaterial()
        dirtMat.diffuse.contents = SimPlatformColor(red: 0.38, green: 0.27, blue: 0.16, alpha: 1)
        let offroadPatch = SCNNode(geometry: SCNCylinder(radius: 95, height: 0.05))
        offroadPatch.geometry?.materials = [dirtMat]
        offroadPatch.position = SCNVector3(0, 0.02, -340)
        worldRoot.addChildNode(offroadPatch)

        // City Buildings (matching DrivingWorld.buildings 1:1)
        buildingWindowMat = SCNMaterial()
        buildingWindowMat.diffuse.contents = SimPlatformColor(red: 0.28, green: 0.31, blue: 0.36, alpha: 1)
        buildingWindowMat.roughness.contents = 0.4
        let worldRef = DrivingWorld()
        for b in worldRef.buildings {
            let w = b.maxXZ.x - b.minXZ.x
            let d = b.maxXZ.y - b.minXZ.y
            let bGeo = SCNBox(width: CGFloat(w), height: CGFloat(b.height), length: CGFloat(d), chamferRadius: 0.2)
            bGeo.materials = [buildingWindowMat]
            let bNode = SCNNode(geometry: bGeo)
            bNode.position = SCNVector3((b.minXZ.x + b.maxXZ.x) * 0.5, b.height * 0.5, (b.minXZ.y + b.maxXZ.y) * 0.5)
            worldRoot.addChildNode(bNode)
        }

        // Fuel & Repair Stations
        for st in worldRef.stations {
            let stMat = SCNMaterial()
            stMat.diffuse.contents = st.kind == .fuel ? SimPlatformColor.systemGreen : SimPlatformColor.systemCyan
            stMat.emission.contents = st.kind == .fuel ? SimPlatformColor(red: 0.05, green: 0.45, blue: 0.15, alpha: 1) : SimPlatformColor(red: 0.05, green: 0.35, blue: 0.55, alpha: 1)
            let canopy = SCNNode(geometry: SCNBox(width: 9, height: 0.4, length: 9, chamferRadius: 0.1))
            canopy.geometry?.materials = [stMat]
            canopy.position = SCNVector3(st.centerXZ.x, 4.2, st.centerXZ.y)
            worldRoot.addChildNode(canopy)
            stationMarkerNodes.append(canopy)
        }

        // Traffic Signal Beacons at central city intersections
        for ix in [-60.0 as Float, 0, 60.0] {
            for iz in [-60.0 as Float, 0, 60.0] {
                let nsBulb = SCNNode(geometry: SCNSphere(radius: 0.45))
                nsBulb.position = SCNVector3(ix + 9, 4.8, iz + 9)
                worldRoot.addChildNode(nsBulb)
                nsSignalNodes.append(nsBulb)

                let ewBulb = SCNNode(geometry: SCNSphere(radius: 0.45))
                ewBulb.position = SCNVector3(ix - 9, 4.8, iz - 9)
                worldRoot.addChildNode(ewBulb)
                ewSignalNodes.append(ewBulb)
            }
        }

        // Rain particle system
        let ps = SCNParticleSystem()
        ps.birthRate = 900
        ps.particleLifeSpan = 0.9
        ps.particleSize = 0.06
        ps.particleVelocity = 18
        ps.emittingDirection = SCNVector3(0, -1, 0)
        ps.emitterShape = SCNBox(width: 45, height: 1, length: 45, chamferRadius: 0)
        ps.particleColor = SimPlatformColor(red: 0.72, green: 0.80, blue: 0.92, alpha: 0.55)
        let rNode = SCNNode()
        rNode.position = SCNVector3(0, 18, 0)
        rNode.addParticleSystem(ps)
        rNode.isHidden = true
        playerVehicleRoot.addChildNode(rNode)
        self.rainNode = rNode
        self.rainSystem = ps
    }

    private func syncEnvironment(world: DrivingWorld) {
        let h = world.timeOfDayHours
        // Smooth daylight curve (0 at midnight, 1 at noon)
        let sunFactor = max(0.0, min(1.0, sin(((h - 6.0) / 12.0) * .pi)))
        let overcastAtten: Float = (world.weather == .overcast || world.weather == .rain) ? 0.55 : 1.0
        let dayAmount = sunFactor * overcastAtten

        sunLightNode.light?.intensity = CGFloat(150 + dayAmount * 1150)
        ambientLightNode.light?.intensity = CGFloat(180 + dayAmount * 300)
        let sunAngle = ((h - 6.0) / 12.0) * .pi
        sunLightNode.eulerAngles = SCNVector3(-max(0.15, sin(sunAngle) * 1.2), 0.5, 0)

        let skyColor = SimPlatformColor(
            red: CGFloat(0.04 + dayAmount * 0.44),
            green: CGFloat(0.06 + dayAmount * 0.62),
            blue: CGFloat(0.12 + dayAmount * 0.78),
            alpha: 1.0
        )
        scene.background.contents = skyColor
        scene.fogColor = skyColor
        if world.weather == .fog {
            scene.fogStartDistance = 28
            scene.fogEndDistance = 170
        } else if world.weather == .rain {
            scene.fogStartDistance = 60
            scene.fogEndDistance = 320
        } else {
            scene.fogStartDistance = 240
            scene.fogEndDistance = 750
        }

        // Wet road reflections
        roadMat.roughness.contents = CGFloat(max(0.14, 0.78 - world.roadWetness * 0.60))
        roadMat.metalness.contents = CGFloat(world.roadWetness * 0.25)

        // Building night illumination
        let nightGlow = max(0.0, 1.0 - sunFactor * 1.4)
        buildingWindowMat.emission.contents = SimPlatformColor(
            red: CGFloat(nightGlow * 0.24),
            green: CGFloat(nightGlow * 0.21),
            blue: CGFloat(nightGlow * 0.12),
            alpha: 1.0
        )

        rainNode?.isHidden = world.weather != .rain
    }

    private func syncTraffic(world: DrivingWorld) {
        let agents = world.trafficAgents
        while trafficNodes.count < agents.count {
            let root = SCNNode()
            let body = SCNNode(geometry: SCNBox(width: 1.82, height: 1.15, length: 4.35, chamferRadius: 0.14))
            body.position = SCNVector3(0, 0.65, 0)
            root.addChildNode(body)
            worldRoot.addChildNode(root)
            trafficNodes.append(root)
        }
        for i in 0..<trafficNodes.count {
            if i < agents.count {
                trafficNodes[i].isHidden = false
                let a = agents[i]
                trafficNodes[i].position = SCNVector3(a.position.x, a.position.y, a.position.z)
                trafficNodes[i].eulerAngles = SCNVector3(0, a.yawRad, 0)
                if let bodyGeo = trafficNodes[i].childNodes.first?.geometry {
                    let mat = SCNMaterial()
                    mat.diffuse.contents = colorFromRGB(a.color)
                    mat.emission.contents = a.braking ? SimPlatformColor(red: 0.22, green: 0.02, blue: 0.02, alpha: 1) : SimPlatformColor.black
                    bodyGeo.materials = [mat]
                }
            } else {
                trafficNodes[i].isHidden = true
            }
        }

        let nsColor = signalPlatformColor(world.northSouthSignal)
        for n in nsSignalNodes {
            n.geometry?.firstMaterial?.diffuse.contents = nsColor
            n.geometry?.firstMaterial?.emission.contents = nsColor
        }
        let ewColor = signalPlatformColor(world.eastWestSignal)
        for n in ewSignalNodes {
            n.geometry?.firstMaterial?.diffuse.contents = ewColor
            n.geometry?.firstMaterial?.emission.contents = ewColor
        }
    }

    private func signalPlatformColor(_ s: TrafficSignalColor) -> SimPlatformColor {
        switch s {
        case .green: return .green
        case .yellow: return .yellow
        case .red: return .red
        }
    }

    private func colorFromRGB(_ c: DriveSimCore.RGBColor, scale: Float = 1.0) -> SimPlatformColor {
        SimPlatformColor(
            red: CGFloat(min(1, c.r * scale)),
            green: CGFloat(min(1, c.g * scale)),
            blue: CGFloat(min(1, c.b * scale)),
            alpha: 1.0
        )
    }
}
