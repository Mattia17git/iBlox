import SwiftUI
import SceneKit
import simd

@MainActor
protocol ViewportController: AnyObject {
    func insertionPoint(forSize size: Vec3) -> Vec3
    func snapshot() -> UIImage?
    func focusSelection()
}

struct ViewportView: UIViewRepresentable {
    @ObservedObject var editor: EditorState

    func makeCoordinator() -> ViewportCoordinator { ViewportCoordinator(editor: editor) }

    func makeUIView(context: Context) -> SCNView {
        let v = context.coordinator.makeView()
        editor.viewport = context.coordinator
        return v
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.editor = editor
        editor.viewport = context.coordinator
        context.coordinator.syncIfNeeded()
    }

    static func dismantleUIView(_ uiView: SCNView, coordinator: ViewportCoordinator) {
        coordinator.teardown()
    }
}

@MainActor
final class ViewportCoordinator: NSObject, ViewportController, UIGestureRecognizerDelegate {
    var editor: EditorState
    private(set) var scnView: SCNView!
    private let scene = SceneBuilder.makeScene()
    private let camera = SceneBuilder.makeCamera()
    private var partNodes: [UUID: SCNNode] = [:]
    private let gizmo = SCNNode()
    private var displayLink: CADisplayLink?

    private var lastRevision = -1
    private var lastSelection: [UUID] = []
    private var lastTool: EditTool = .select
    private var lastPlaying = false

    private var gizmoCenter = SIMD3<Float>(0, 0, 0)
    private var gizmoHalf = SIMD3<Float>(1, 1, 1)
    private var gizmoRotation = matrix_identity_float3x3

    private struct DragState {
        enum Kind { case move, scale, rotate }
        var kind: Kind
        var axis: Int
        var sign: Float
        var direction: SIMD3<Float>
        var screenAxis: SIMD2<Float>
        var startPoint: CGPoint
        var center: SIMD3<Float>
        var startCFrames: [(Instance, CFrame)]
        var startSize: Vec3
    }
    private var drag: DragState?

    init(editor: EditorState) {
        self.editor = editor
        super.init()
    }

    func makeView() -> SCNView {
        let v = SCNView(frame: .zero)
        v.scene = scene
        v.backgroundColor = Theme.skyBottom
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 60
        v.rendersContinuously = false
        v.isJitteringEnabled = false
        scene.rootNode.addChildNode(camera)
        v.pointOfView = camera
        v.allowsCameraControl = true
        v.defaultCameraController.interactionMode = .orbitTurntable
        v.defaultCameraController.inertiaEnabled = true
        v.defaultCameraController.target = SCNVector3(0, 0, 0)
        v.defaultCameraController.maximumVerticalAngle = 89
        v.defaultCameraController.minimumVerticalAngle = -89
        v.cameraControlConfiguration.rotationSensitivity = 0.6
        v.cameraControlConfiguration.panSensitivity = 0.8

        gizmo.name = "gizmo"
        scene.rootNode.addChildNode(gizmo)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        v.addGestureRecognizer(tap)
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        v.addGestureRecognizer(doubleTap)
        tap.require(toFail: doubleTap)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        v.addGestureRecognizer(pan)
        for g in v.gestureRecognizers ?? [] where g !== pan && g !== tap && g !== doubleTap {
            g.require(toFail: pan)
        }

        scnView = v
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        displayLink = link
        syncIfNeeded(force: true)
        return v
    }

    func teardown() {
        displayLink?.invalidate()
        displayLink = nil
    }

    func syncIfNeeded(force: Bool = false) {
        guard scnView != nil else { return }
        if editor.playing != lastPlaying {
            lastPlaying = editor.playing
            if editor.playing { startPhysics() } else { stopPhysics() }
            return
        }
        guard !editor.playing else { return }
        let changed = force || editor.revision != lastRevision || editor.selection != lastSelection || editor.tool != lastTool
        guard changed else { return }
        if force || editor.revision != lastRevision { syncParts() }
        lastRevision = editor.revision
        lastSelection = editor.selection
        lastTool = editor.tool
        syncSelection()
        rebuildGizmo()
    }

    private func syncParts() {
        var alive = Set<UUID>()
        for inst in editor.game.descendants where inst.isBasePart {
            alive.insert(inst.id)
            if let node = partNodes[inst.id] {
                SceneBuilder.updatePartNode(node, inst)
            } else {
                let node = SceneBuilder.makePartNode(inst)
                scene.rootNode.addChildNode(node)
                partNodes[inst.id] = node
            }
        }
        for (id, node) in partNodes where !alive.contains(id) {
            node.removeFromParentNode()
            partNodes[id] = nil
        }
    }

    private func syncSelection() {
        for node in partNodes.values { node.childNode(withName: "selection", recursively: false)?.removeFromParentNode() }
        for p in editor.affectedParts {
            guard let node = partNodes[p.id] else { continue }
            node.addChildNode(SceneBuilder.selectionBox(size: p.size))
        }
    }

    private func handleMaterial(_ color: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = color
        m.readsFromDepthBuffer = false
        m.writesToDepthBuffer = false
        return m
    }

    private func hitProxy(_ geometry: SCNGeometry) -> SCNNode {
        let m = SCNMaterial()
        m.colorBufferWriteMask = []
        m.readsFromDepthBuffer = false
        m.writesToDepthBuffer = false
        geometry.materials = [m]
        let n = SCNNode(geometry: geometry)
        n.categoryBitMask = SceneBuilder.gizmoMask
        return n
    }

    private func rebuildGizmo() {
        gizmo.childNodes.forEach { $0.removeFromParentNode() }
        let parts = editor.affectedParts
        guard !parts.isEmpty, editor.tool != .select else { gizmo.isHidden = true; return }
        gizmo.isHidden = false
        updateGizmoBounds(parts)

        let colors = [Theme.axisX, Theme.axisY, Theme.axisZ]
        switch editor.tool {
        case .move:
            for axis in 0..<3 {
                for sign: Float in [1, -1] {
                    let h = SCNNode()
                    h.name = "move:\(axis):\(sign > 0 ? "+" : "-")"
                    let shaft = SCNNode(geometry: SCNCylinder(radius: 0.06, height: 1.1))
                    shaft.geometry!.materials = [handleMaterial(colors[axis])]
                    shaft.position = SCNVector3(0, 0.55, 0)
                    let cone = SCNNode(geometry: SCNCone(topRadius: 0, bottomRadius: 0.2, height: 0.45))
                    cone.geometry!.materials = [handleMaterial(colors[axis])]
                    cone.position = SCNVector3(0, 1.3, 0)
                    let proxy = hitProxy(SCNCylinder(radius: 0.35, height: 1.6))
                    proxy.position = SCNVector3(0, 0.8, 0)
                    [shaft, cone].forEach { $0.categoryBitMask = SceneBuilder.gizmoMask; $0.renderingOrder = 1000; h.addChildNode($0) }
                    h.addChildNode(proxy)
                    gizmo.addChildNode(h)
                }
            }
        case .scale:
            guard parts.count == 1 || (editor.primary?.isBasePart ?? false) else { break }
            for axis in 0..<3 {
                for sign: Float in [1, -1] {
                    let h = SCNNode()
                    h.name = "scale:\(axis):\(sign > 0 ? "+" : "-")"
                    let ball = SCNNode(geometry: SCNSphere(radius: 0.22))
                    ball.geometry!.materials = [handleMaterial(Theme.resizeHandle)]
                    ball.categoryBitMask = SceneBuilder.gizmoMask
                    ball.renderingOrder = 1000
                    h.addChildNode(ball)
                    h.addChildNode(hitProxy(SCNSphere(radius: 0.55)))
                    gizmo.addChildNode(h)
                }
            }
        case .rotate:
            for axis in 0..<3 {
                let h = SCNNode()
                h.name = "rotate:\(axis):+"
                let ring = SCNNode(geometry: SCNTorus(ringRadius: 1, pipeRadius: 0.025))
                ring.geometry!.materials = [handleMaterial(colors[axis])]
                ring.categoryBitMask = SceneBuilder.gizmoMask
                ring.renderingOrder = 1000
                ring.name = "ring"
                h.addChildNode(ring)
                let proxy = hitProxy(SCNTorus(ringRadius: 1, pipeRadius: 0.12))
                proxy.name = "ringProxy"
                h.addChildNode(proxy)
                gizmo.addChildNode(h)
            }
        case .select:
            break
        }
        layoutGizmo()
    }

    private func updateGizmoBounds(_ parts: [Instance]) {
        var lo = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var hi = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)
        for p in parts {
            let cf = p.cframe
            let r = cf.rotation
            let h = p.size.simd / 2
            let ext = SIMD3<Float>(
                abs(r[0][0]) * h.x + abs(r[1][0]) * h.y + abs(r[2][0]) * h.z,
                abs(r[0][1]) * h.x + abs(r[1][1]) * h.y + abs(r[2][1]) * h.z,
                abs(r[0][2]) * h.x + abs(r[1][2]) * h.y + abs(r[2][2]) * h.z)
            let c = cf.position.simd
            lo = simd_min(lo, c - ext)
            hi = simd_max(hi, c + ext)
        }
        gizmoCenter = (lo + hi) / 2
        if parts.count == 1, editor.tool != .move, let p = parts.first {
            gizmoRotation = p.cframe.rotation
            gizmoHalf = p.size.simd / 2
        } else {
            gizmoRotation = matrix_identity_float3x3
            gizmoHalf = (hi - lo) / 2
        }
        if editor.tool == .scale, let p = editor.primary, p.isBasePart {
            gizmoCenter = p.cframe.position.simd
            gizmoRotation = p.cframe.rotation
            gizmoHalf = p.size.simd / 2
        }
    }

    private func layoutGizmo() {
        guard !gizmo.isHidden, let pov = scnView.pointOfView else { return }
        let dist = simd_length(pov.simdWorldPosition - gizmoCenter)
        let s = max(0.05, dist * 0.06)
        for h in gizmo.childNodes {
            guard let name = h.name else { continue }
            let parts = name.split(separator: ":")
            guard parts.count == 3, let axis = Int(parts[1]) else { continue }
            let sign: Float = parts[2] == "+" ? 1 : -1
            let dir = gizmoRotation[axis] * sign
            switch parts[0] {
            case "move":
                h.simdPosition = gizmoCenter + dir * (gizmoHalf[axis] + 0.3 * s)
                h.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: simd_normalize(dir))
                h.simdScale = SIMD3(repeating: s)
            case "scale":
                h.simdPosition = gizmoCenter + dir * (gizmoHalf[axis] + 0.6 * s)
                h.simdScale = SIMD3(repeating: s)
            case "rotate":
                let radius = max(simd_length(gizmoHalf) + 0.4 * s, 1.2 * s)
                h.simdPosition = gizmoCenter
                h.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: simd_normalize(gizmoRotation[axis]))
                if let ring = h.childNode(withName: "ring", recursively: false)?.geometry as? SCNTorus {
                    if abs(ring.ringRadius - CGFloat(radius)) / CGFloat(radius) > 0.02 {
                        ring.ringRadius = CGFloat(radius)
                        ring.pipeRadius = CGFloat(0.04 * s)
                    }
                }
                if let proxy = h.childNode(withName: "ringProxy", recursively: false)?.geometry as? SCNTorus {
                    if abs(proxy.ringRadius - CGFloat(radius)) / CGFloat(radius) > 0.02 {
                        proxy.ringRadius = CGFloat(radius)
                        proxy.pipeRadius = CGFloat(0.3 * s)
                    }
                }
            default: break
            }
        }
    }

    @objc private func tick() {
        guard scnView != nil, !gizmo.isHidden, drag == nil else { return }
        layoutGizmo()
    }

    @objc private func handleTap(_ g: UITapGestureRecognizer) {
        guard !editor.playing else { return }
        let p = g.location(in: scnView)
        let hits = scnView.hitTest(p, options: [
            .categoryBitMask: SceneBuilder.partMask,
            .searchMode: SCNHitTestSearchMode.all.rawValue,
            .ignoreHiddenNodes: true
        ])
        for hit in hits {
            guard let id = partID(of: hit.node), let inst = editor.instance(id) else { continue }
            if inst["Locked"]?.boolValue == true { continue }
            editor.select(editor.selectionTarget(forPart: inst).id)
            return
        }
        editor.select(nil)
    }

    @objc private func handleDoubleTap(_ g: UITapGestureRecognizer) {
        handleTap(g)
        focusSelection()
    }

    private func partID(of node: SCNNode) -> UUID? {
        var n: SCNNode? = node
        while let cur = n {
            if let name = cur.name, let id = UUID(uuidString: name) { return id }
            n = cur.parent
        }
        return nil
    }

    private func gizmoHandle(at point: CGPoint) -> (String, Int, Float)? {
        guard !gizmo.isHidden else { return nil }
        let hits = scnView.hitTest(point, options: [
            .categoryBitMask: SceneBuilder.gizmoMask,
            .searchMode: SCNHitTestSearchMode.closest.rawValue,
            .ignoreHiddenNodes: false
        ])
        guard let hit = hits.first else { return nil }
        var n: SCNNode? = hit.node
        while let cur = n, cur.parent !== gizmo { n = cur.parent }
        guard let name = n?.name else { return nil }
        let parts = name.split(separator: ":")
        guard parts.count == 3, let axis = Int(parts[1]) else { return nil }
        return (String(parts[0]), axis, parts[2] == "+" ? 1 : -1)
    }

    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard g is UIPanGestureRecognizer, !editor.playing else { return false }
        return gizmoHandle(at: g.location(in: scnView)) != nil
    }

    private func project(_ p: SIMD3<Float>) -> SIMD2<Float> {
        let v = scnView.projectPoint(SCNVector3(p.x, p.y, p.z))
        return SIMD2(v.x, v.y)
    }

    @objc private func handlePan(_ g: UIPanGestureRecognizer) {
        let loc = g.location(in: scnView)
        switch g.state {
        case .began:
            guard let handle = gizmoHandle(at: loc) else { return }
            let (kind, axis, sign) = handle
            let parts = editor.affectedParts
            guard !parts.isEmpty else { return }
            let dir = simd_normalize(gizmoRotation[axis] * sign)
            let screenAxis = project(gizmoCenter + dir) - project(gizmoCenter)
            let k: DragState.Kind = kind == "move" ? .move : (kind == "scale" ? .scale : .rotate)
            let primary = k == .scale ? (editor.primary?.isBasePart == true ? editor.primary! : parts[0]) : parts[0]
            editor.checkpoint()
            drag = DragState(kind: k, axis: axis, sign: sign, direction: dir, screenAxis: screenAxis,
                             startPoint: loc, center: gizmoCenter,
                             startCFrames: (k == .scale ? [primary] : parts).map { ($0, $0.cframe) },
                             startSize: primary.size)
        case .changed:
            guard let d = drag else { return }
            let t = SIMD2<Float>(Float(loc.x - d.startPoint.x), Float(loc.y - d.startPoint.y))
            let len2 = simd_length_squared(d.screenAxis)
            let along: Float = len2 > 0.0001 ? simd_dot(t, d.screenAxis) / len2 : 0
            switch d.kind {
            case .move:
                var delta = Double(along)
                if editor.snapEnabled && editor.moveSnap > 0 { delta = (delta / editor.moveSnap).rounded() * editor.moveSnap }
                let offset = Vec3(d.direction * Float(delta))
                editor.applyTransforms(d.startCFrames.map { item -> (Instance, CFrame?, Vec3?) in
                    var c = item.1
                    c.position = item.1.position + offset
                    return (item.0, c, nil)
                })
            case .scale:
                guard let first = d.startCFrames.first else { return }
                let inst = first.0, cf = first.1
                var delta = Double(along)
                if editor.snapEnabled && editor.moveSnap > 0 { delta = (delta / editor.moveSnap).rounded() * editor.moveSnap }
                var size = d.startSize
                let minSize = 0.05
                let newLen = max(minSize, size[d.axis] + delta)
                let change = newLen - size[d.axis]
                if inst.shape == .ball {
                    let v = max(minSize, size.x + delta)
                    size = Vec3(x: v, y: v, z: v)
                } else {
                    size[d.axis] = newLen
                }
                var c = cf
                c.position = cf.position + Vec3(d.direction * Float(change / 2))
                editor.applyTransforms([(inst, c, size)])
            case .rotate:
                let c = project(d.center)
                var v0 = SIMD2<Float>(Float(d.startPoint.x), Float(d.startPoint.y)) - c
                var v1 = SIMD2<Float>(Float(loc.x), Float(loc.y)) - c
                v0.y = -v0.y; v1.y = -v1.y
                var angle = atan2(v0.x * v1.y - v0.y * v1.x, simd_dot(v0, v1))
                let camForward = simd_normalize(d.center - (scnView.pointOfView?.simdWorldPosition ?? .zero))
                let axisWorld = simd_normalize(gizmoRotation[d.axis])
                if simd_dot(axisWorld, -camForward) < 0 { angle = -angle }
                var deg = Double(angle) * 180 / .pi
                if editor.snapEnabled && editor.rotateSnap > 0 { deg = (deg / editor.rotateSnap).rounded() * editor.rotateSnap }
                let q = simd_quatf(angle: Float(deg * .pi / 180), axis: axisWorld)
                let rot = simd_float3x3(q)
                editor.applyTransforms(d.startCFrames.map { item -> (Instance, CFrame?, Vec3?) in
                    let inst = item.0, cf = item.1
                    var nc = cf
                    nc.rotation = rot * cf.rotation
                    nc.orthonormalize()
                    let rel = cf.position.simd - d.center
                    nc.position = Vec3(d.center + rot * rel)
                    return (inst, nc, nil)
                })
            }
            syncIfNeeded()
            layoutGizmo()
        default:
            if drag != nil { drag = nil; syncIfNeeded(force: true) }
        }
    }

    func insertionPoint(forSize size: Vec3) -> Vec3 {
        guard let v = scnView else { return Vec3(x: 0, y: size.y / 2, z: 0) }
        let center = CGPoint(x: v.bounds.midX, y: v.bounds.midY)
        let hits = v.hitTest(center, options: [.categoryBitMask: SceneBuilder.partMask, .searchMode: SCNHitTestSearchMode.closest.rawValue])
        if let h = hits.first {
            let w = h.worldCoordinates
            var y = Double(w.y) + size.y / 2
            if editor.snapEnabled { y = (y * 2).rounded() / 2 }
            return Vec3(x: Double(w.x).rounded(), y: y, z: Double(w.z).rounded())
        }
        let t = v.defaultCameraController.target
        return Vec3(x: Double(t.x).rounded(), y: max(Double(t.y), 0) + size.y / 2, z: Double(t.z).rounded())
    }

    func snapshot() -> UIImage? {
        guard let v = scnView, v.bounds.width > 10 else { return nil }
        let hidden = gizmo.isHidden
        gizmo.isHidden = true
        let boxes = partNodes.values.compactMap { $0.childNode(withName: "selection", recursively: false) }
        boxes.forEach { $0.isHidden = true }
        let img = v.snapshot()
        gizmo.isHidden = hidden
        boxes.forEach { $0.isHidden = false }
        let side = min(img.size.width, img.size.height)
        let rect = CGRect(x: (img.size.width - side) / 2 * img.scale, y: (img.size.height - side) / 2 * img.scale,
                          width: side * img.scale, height: side * img.scale)
        guard let cg = img.cgImage?.cropping(to: rect) else { return img }
        let square = UIImage(cgImage: cg, scale: img.scale, orientation: img.imageOrientation)
        let target = CGSize(width: 400, height: 400)
        return UIGraphicsImageRenderer(size: target).image { _ in square.draw(in: CGRect(origin: .zero, size: target)) }
    }

    func focusSelection() {
        let parts = editor.affectedParts
        guard !parts.isEmpty, let pov = scnView?.pointOfView else { return }
        updateGizmoBounds(parts)
        let center = gizmoCenter
        let radius = max(2, simd_length(gizmoHalf))
        var dir = pov.simdWorldPosition - scnView.defaultCameraController.target.simd
        if simd_length(dir) < 0.01 { dir = SIMD3(0, 0.6, 1) }
        dir = simd_normalize(dir)
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.35
        pov.simdPosition = center + dir * radius * 2.6
        pov.simdLook(at: center)
        SCNTransaction.commit()
        scnView.defaultCameraController.target = SCNVector3(center.x, center.y, center.z)
    }

    private func startPhysics() {
        gizmo.isHidden = true
        for node in partNodes.values { node.childNode(withName: "selection", recursively: false)?.removeFromParentNode() }
        let g = editor.workspace?["Gravity"]?.numberValue ?? 196.2
        scene.physicsWorld.gravity = SCNVector3(0, -Float(g), 0)
        scene.physicsWorld.speed = 1
        for (id, node) in partNodes {
            guard let inst = editor.instance(id) else { continue }
            let shape = SCNPhysicsShape(node: node, options: [
                .keepAsCompound: true,
                .type: SCNPhysicsShape.ShapeType.convexHull
            ])
            let body = SCNPhysicsBody(type: inst.anchored ? .static : .dynamic, shape: shape)
            body.friction = 0.3
            body.restitution = 0.0
            if !inst.canCollide { body.collisionBitMask = 0 }
            node.physicsBody = body
        }
        scnView.rendersContinuously = true
        scnView.isPlaying = true
    }

    private func stopPhysics() {
        for node in partNodes.values { node.physicsBody = nil }
        scnView.rendersContinuously = false
        scnView.isPlaying = false
        lastRevision = -1
        syncIfNeeded(force: true)
    }
}

extension SCNVector3 {
    var simd: SIMD3<Float> { SIMD3(x, y, z) }
}
