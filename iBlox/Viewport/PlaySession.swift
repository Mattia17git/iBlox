import SceneKit
import UIKit
import simd

final class PlayInput {
    var move = SIMD2<Float>.zero
    var jump = false
}

@MainActor
final class PlaySession {
    static let partsMask = 1 | 2
    static let characterCategory = 1 << 3
    static let ghostCategory = 1 << 4

    let walkSpeed: Float = 16
    let jumpPower: Float = 50
    let gravity: Float
    private let radius: Float = 1.0
    private let height: Float = 5

    private weak var scene: SCNScene?
    private let input: PlayInput
    let camera: SCNNode
    let character = SCNNode()
    private let visual = SCNNode()
    private var limbs: RobloxRig.Limbs?
    private var avatarLoaded = false

    private var position: SIMD3<Float>
    private var velocityY: Float = 0
    private var grounded = false
    private var facing: Float = 0
    private var walkPhase: Float = 0
    private let spawnPoint: SIMD3<Float>

    var yaw: Float = 0
    var pitch: Float = 0.35
    var distance: Float = 16

    init(scene: SCNScene, input: PlayInput, spawn: SIMD3<Float>, gravity: Float, playerName: String) {
        self.scene = scene
        self.input = input
        self.gravity = gravity
        self.spawnPoint = spawn
        self.position = spawn

        let cam = SCNCamera()
        cam.fieldOfView = 70
        cam.zNear = 0.1
        cam.zFar = 20000
        camera = SCNNode()
        camera.name = "PlayCamera"
        camera.camera = cam
        scene.rootNode.addChildNode(camera)

        character.name = "Character"
        let (rig, l) = RobloxRig.dummyNode()
        limbs = l
        visual.addChildNode(rig)
        character.addChildNode(visual)
        let tag = RobloxRig.nameTag(playerName)
        tag.position = SCNVector3(0, 6.1, 0)
        character.addChildNode(tag)

        let capsule = SCNCapsule(capRadius: CGFloat(radius), height: CGFloat(height))
        let body = SCNPhysicsBody(type: .kinematic, shape: SCNPhysicsShape(geometry: capsule, options: nil))
        body.categoryBitMask = Self.characterCategory
        body.collisionBitMask = Self.partsMask
        let bodyNode = SCNNode()
        bodyNode.position = SCNVector3(0, height / 2, 0)
        bodyNode.physicsBody = body
        character.addChildNode(bodyNode)

        character.simdPosition = position
        scene.rootNode.addChildNode(character)
        updateCamera()
    }

    func useAvatar(_ avatar: SCNNode, limbs newLimbs: RobloxRig.Limbs?) {
        guard !avatarLoaded else { return }
        avatarLoaded = true
        limbs = newLimbs
        visual.position = SCNVector3Zero
        visual.eulerAngles = SCNVector3Zero
        visual.childNodes.forEach { $0.removeFromParentNode() }
        visual.addChildNode(avatar)
    }

    func teardown() {
        character.removeFromParentNode()
        camera.removeFromParentNode()
    }

    func orbit(dx: Float, dy: Float) {
        yaw -= dx * 0.008
        pitch = max(-0.35, min(1.35, pitch + dy * 0.006))
    }

    func zoom(by factor: Float) {
        distance = max(4, min(60, distance / factor))
    }

    private func ray(_ from: SIMD3<Float>, _ to: SIMD3<Float>) -> SCNHitTestResult? {
        guard let world = scene?.physicsWorld else { return nil }
        return world.rayTestWithSegment(from: SCNVector3(from.x, from.y, from.z), to: SCNVector3(to.x, to.y, to.z), options: [
            .collisionBitMask: Self.partsMask,
            .searchMode: SCNPhysicsWorld.TestSearchMode.closest.rawValue,
            .backfaceCulling: false
        ]).first
    }

    func update(dt rawDt: Float) {
        let dt = min(rawDt, 1.0 / 20.0)
        let forward = SIMD3<Float>(-sin(yaw), 0, -cos(yaw))
        let right = SIMD3<Float>(cos(yaw), 0, -sin(yaw))
        var move = right * input.move.x + forward * input.move.y
        let amount = min(1, simd_length(move))
        if amount > 0.01 { move = simd_normalize(move) * amount }

        var displacement = move * walkSpeed * dt
        if simd_length(displacement) > 0.0001 {
            let dir = simd_normalize(displacement)
            let side = SIMD3<Float>(-dir.z, 0, dir.x)
            for h: Float in [1.4, 3.0, 4.4] {
                for offset: Float in [0, 0.75, -0.75] {
                    let origin = position + SIMD3(0, h, 0) + side * offset
                    let reach = radius + simd_length(displacement) + 0.05
                    if let hit = ray(origin, origin + dir * reach) {
                        var n = hit.worldNormal.simd
                        n.y = 0
                        guard simd_length(n) > 0.2 else { continue }
                        n = simd_normalize(n)
                        let into = simd_dot(displacement, n)
                        if into < 0 { displacement -= n * into }
                    }
                }
            }
        }
        position += displacement

        if input.jump && grounded {
            velocityY = jumpPower
            grounded = false
        }
        velocityY -= gravity * dt
        let fall = velocityY * dt

        if velocityY > 0, let hit = ray(position + SIMD3(0, height - 0.2, 0), position + SIMD3(0, height + fall + 0.1, 0)) {
            position.y = hit.worldCoordinates.simd.y - height - 0.1
            velocityY = 0
        }

        var groundY: Float?
        let probe = max(0.0, -fall) + 0.15
        for o in [SIMD3<Float>(0, 0, 0), SIMD3(0.7, 0, 0), SIMD3(-0.7, 0, 0), SIMD3(0, 0, 0.45), SIMD3(0, 0, -0.45)] {
            let start = position + o + SIMD3(0, 1.6, 0)
            if let hit = ray(start, position + o - SIMD3(0, probe, 0)), hit.worldNormal.simd.y > 0.5 {
                let y = hit.worldCoordinates.simd.y
                groundY = max(groundY ?? -.greatestFiniteMagnitude, y)
            }
        }
        if let gy = groundY, velocityY <= 0 {
            position.y = gy
            velocityY = 0
            grounded = true
        } else {
            position.y += fall
            grounded = false
        }

        if position.y < -500 { respawn() }

        if amount > 0.05 {
            let target = atan2(-move.x, -move.z)
            var diff = target - facing
            while diff > .pi { diff -= 2 * .pi }
            while diff < -.pi { diff += 2 * .pi }
            facing += diff * min(1, dt * 12)
        }
        character.simdPosition = position
        character.simdOrientation = simd_quatf(angle: facing, axis: SIMD3(0, 1, 0))
        animate(dt: dt, speed: amount)
        updateCamera()
    }

    private func animate(dt: Float, speed: Float) {
        let moving = speed > 0.05 && grounded
        walkPhase += dt * (moving ? 9 * speed : 0)
        let swing = moving ? sin(walkPhase) * 0.75 * speed : 0
        if let l = limbs {
            let airborne: Float = grounded ? 0 : -0.6
            l.leftArm.eulerAngles.x = grounded ? swing : airborne * 2.4
            l.rightArm.eulerAngles.x = grounded ? -swing : airborne * 2.4
            l.leftLeg.eulerAngles.x = -swing
            l.rightLeg.eulerAngles.x = swing
            visual.position.y = 0
        } else {
            visual.position.y = moving ? abs(sin(walkPhase)) * 0.25 : 0
            visual.eulerAngles.x = moving ? -0.08 * speed : 0
        }
    }

    private func respawn() {
        position = spawnPoint
        velocityY = 0
    }

    private func updateCamera() {
        let target = position + SIMD3(0, 4.5, 0)
        let offset = SIMD3<Float>(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
        var eye = target + offset
        if let hit = ray(target, eye) {
            let p = hit.worldCoordinates.simd
            eye = p + simd_normalize(target - p) * 0.4
        }
        camera.simdPosition = eye
        camera.simdLook(at: target, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, -1))
    }
}
