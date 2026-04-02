//
//  ARViewController.swift
//  ARInterpreter
//

import Foundation
import ARKit

@MainActor
final class ARViewController: UIViewController {

    private let sceneView = ARSCNView(frame: .zero)

    private let recognitionService = TextRecognitionService()
    private let captureCoordinator = TextCaptureCoordinator()
    private lazy var overlayRenderer = ARTextOverlayRenderer(sceneView: sceneView)

    private var recognitionTask: Task<Void, Never>?
    private var lastRecognitionDate = Date.distantPast
    private let recognitionInterval: TimeInterval = 0.4

    override func viewDidLoad() {
        super.viewDidLoad()
        configureSceneView()
    }

    override func loadView() {
        view = UIView()
        view.backgroundColor = .black

        sceneView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(sceneView)

        NSLayoutConstraint.activate([
            sceneView.topAnchor.constraint(equalTo: view.topAnchor),
            sceneView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            sceneView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            sceneView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        startARSession()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        recognitionTask?.cancel()
        recognitionTask = nil
        sceneView.session.pause()
    }

    private func configureSceneView() {
        sceneView.delegate = self
        sceneView.session.delegate = self
        sceneView.automaticallyUpdatesLighting = true
        sceneView.autoenablesDefaultLighting = true
        sceneView.scene = SCNScene()
        sceneView.debugOptions = []
    }


    private func startARSession() {
        guard ARWorldTrackingConfiguration.isSupported else { return }

        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal, .vertical]
        configuration.environmentTexturing = .automatic
        sceneView.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
    }

    private func handleRecognizedItems(_ items: [DetectedTextItem], frame: ARFrame) {
        let update = captureCoordinator.append(items: items)
        if update.needRemoveDisplayedOverlay {
            overlayRenderer.removeDisplayedOverlay()
        }

        if let overlay = update.overlayToDisplay {
            renderDetectedText(overlay: overlay, frame: frame)
        }
    }

    private func renderDetectedText(overlay: DisplayedTextOverlay, frame: ARFrame) {
        let placement = overlayPlaceMetadata(for: overlay.boundingBox, frame: frame, session: sceneView.session)
        overlayRenderer.renderOverlay(for: overlay, overlayPlaceMetadata: placement)
    }

    private func overlayPlaceMetadata(for boundingBox: CGRect, frame: ARFrame, session: ARSession) -> OverlayPlaceMetadata {
        func fallbackPlacement(for frame: ARFrame) -> OverlayPlaceMetadata {
            var translation = matrix_identity_float4x4
            translation.columns.3.z = -0.7 // Empirically taken value
            let transform = frame.camera.transform * translation
            return OverlayPlaceMetadata(transform: transform, width: 0.12, height: 0.05)
        }

        guard let surface = getSurface(for: boundingBox, in: frame, with: session) else {
            return fallbackPlacement(for: frame)
        }

        let size = calculateOverlaySize(for: boundingBox, around: surface.position)
        let transform = makeOverlayTransform(
            position: surface.position,
            normal: surface.normal,
            cameraTransform: frame.camera.transform
        )

        return OverlayPlaceMetadata(
            transform: transform,
            width: max(size.width, 0.04), // Empirically suggested constants
            height: max(size.height, 0.02)
        )
    }

    private func getSurface(
        for boundingBox: CGRect,
        in frame: ARFrame,
        with session: ARSession
    ) -> (position: SIMD3<Float>, normal: SIMD3<Float>)? {
        // Converting to Y-down oriented representation
        let screenPoint = sceneView.screenPoint(fromUpOrientedAxisPoint: CGPoint(x: boundingBox.midX, y: boundingBox.midY))

        guard let raycastQuery = sceneView.raycastQuery(from: screenPoint, allowing: .estimatedPlane, alignment: .any),
              let result = session.raycast(raycastQuery).first else {
            return nil
        }

        let position = result.worldTransform.position
        var normal = SIMD3<Float>(
            result.worldTransform.columns.2.x,
            result.worldTransform.columns.2.y,
            result.worldTransform.columns.2.z
        )

        if simd_length(normal) < 0.001 {
            normal = SIMD3<Float>(0, 0, 1)
        }

        return (position, simd_normalize(normal))
    }
    private func calculateOverlaySize(for boundingBox: CGRect, around position: SIMD3<Float>) -> (width: Float, height: Float) {

        // Empirical. In production we need to find out width and height of text overlay by projection of bounding box to a surface
        let distance = simd_distance(position, sceneView.pointOfView?.simdWorldPosition ?? SIMD3<Float>(0, 0, 0))
        return (
            width: max(Float(boundingBox.width) * distance * 0.9, 0.04),
            height: max(Float(boundingBox.height) * distance * 0.9, 0.02)
        )
    }

    private func makeOverlayTransform(
        position: SIMD3<Float>,
        normal: SIMD3<Float>,
        cameraTransform: simd_float4x4
    ) -> simd_float4x4 {
        var upAxis = simd_normalize(normal)

        let cameraPosition = cameraTransform.position
        let toCamera = cameraPosition - position
        if simd_dot(upAxis, toCamera) > 0 {
            upAxis *= -1
        }

        let referenceX = SIMD3<Float>(1, 0, 0)
        let cosTheta = simd_dot(referenceX, upAxis)
        let projectionToUpAxis = cosTheta * upAxis
        let rightAxis = simd_normalize(referenceX - projectionToUpAxis)

        let forwardAxis = simd_normalize(simd_cross(rightAxis, upAxis))

        return simd_float4x4(
            SIMD4<Float>(rightAxis.x, rightAxis.y, rightAxis.z, 0),
            SIMD4<Float>(upAxis.x, upAxis.y, upAxis.z, 0),
            SIMD4<Float>(forwardAxis.x, forwardAxis.y, forwardAxis.z, 0),
            SIMD4<Float>(position.x, position.y, position.z, 1)
        )
    }

}

extension ARViewController: ARSCNViewDelegate {

    func renderer(_ renderer: SCNSceneRenderer, nodeFor anchor: ARAnchor) -> SCNNode? {
        overlayRenderer.node(for: anchor)
    }
    
}

extension ARViewController: ARSessionDelegate {

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let now = Date()
        guard now.timeIntervalSince(lastRecognitionDate) >= recognitionInterval else { return }
        guard recognitionTask == nil else { return }

        lastRecognitionDate = now

        let pixelBuffer = frame.capturedImage

        let task = Task { [weak self] in
            defer {
                Task { @MainActor [weak self] in
                    self?.recognitionTask = nil
                }
            }

            guard let self else { return }

            do {
                let items = try await recognitionService.recognizeText(in: pixelBuffer)
                try Task.checkCancellation()
                handleRecognizedItems(items, frame: frame)
            } catch {
                // log(error)
            }
        }

        recognitionTask = task
    }

}

private extension ARSCNView {

    func screenPoint(fromUpOrientedAxisPoint point: CGPoint) -> CGPoint {
        let x = point.x * bounds.width
        let y = (1 - point.y) * bounds.height
        return CGPoint(x: x, y: y)
    }

}

private extension simd_float4x4 {

    var position: SIMD3<Float> {
        SIMD3<Float>(columns.3.x, columns.3.y, columns.3.z)
    }
    
}
