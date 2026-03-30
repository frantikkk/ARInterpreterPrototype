//
//  Untitled.swift
//  ARInterpreter
//

import Foundation
import ARKit

struct DisplayedTextOverlay {
    let id: UUID
    let text: String
    let boundingBox: CGRect
    let stabilityPoints: Int
}

struct OverlayPlaceMetadata {
    let transform: simd_float4x4
    let width: Float
    let height: Float
}

private struct AnchorMetadata {
    let overlayId: UUID
    let text: String
    let width: Float
    let height: Float
}

final class ARTextOverlayRenderer {

    private weak var sceneView: ARSCNView?

    private var renderedAnchorId: UUID?
    private var renderedAnchorMetadata: AnchorMetadata?

    init(sceneView: ARSCNView) {
        self.sceneView = sceneView
    }

    func renderOverlay(for overlay: DisplayedTextOverlay, overlayPlaceMetadata: OverlayPlaceMetadata) {
        guard let sceneView else { return }

        if let renderedAnchorId,
           let existingAnchor = sceneView.session.currentFrame?.anchors.first(where: { $0.identifier == renderedAnchorId }) {
            sceneView.session.remove(anchor: existingAnchor)
        }

        let anchor = ARAnchor(transform: overlayPlaceMetadata.transform)
        renderedAnchorId = anchor.identifier
        let anchorMetadata = AnchorMetadata(
            overlayId: overlay.id,
            text: overlay.text,
            width: overlayPlaceMetadata.width,
            height: overlayPlaceMetadata.height
        )
        renderedAnchorMetadata = anchorMetadata
        sceneView.session.add(anchor: anchor)
    }

    func removeDisplayedOverlay() {
        guard let sceneView else { return }

        guard   let anchorId = renderedAnchorId,
                let anchor = sceneView.session.currentFrame?.anchors.first(where: { $0.identifier == anchorId }) else {
            return
        }

        sceneView.session.remove(anchor: anchor)
        renderedAnchorMetadata = nil
        renderedAnchorMetadata = nil

    }

    func node(for anchor: ARAnchor) -> SCNNode? {
        guard let metadata = renderedAnchorMetadata else { return nil }
        return makeNode(for: metadata.text, width: metadata.width, height: metadata.height)
    }

    private func makeNode(for text: String, width: Float, height: Float) -> SCNNode {
        let containerNode = SCNNode()
        updateNode(containerNode, text: text, width: width, height: height)
        return containerNode
    }

    private func updateNode(_ containerNode: SCNNode, text: String, width: Float, height: Float) {
        containerNode.childNodes.forEach { $0.removeFromParentNode() }

        let contentNode = SCNNode()

        let planeWidth = CGFloat(max(width, 0.03))
        let planeHeight = CGFloat(max(height, 0.02))

        let plane = SCNPlane(width: planeWidth, height: planeHeight)
        plane.firstMaterial?.diffuse.contents = UIColor.black.withAlphaComponent(0.8)
        plane.firstMaterial?.isDoubleSided = true

        let planeNode = SCNNode(geometry: plane)
        planeNode.position = SCNVector3Zero
        contentNode.addChildNode(planeNode)

        let textGeometry = SCNText(string: text, extrusionDepth: 0.001)
        textGeometry.font = UIFont.systemFont(ofSize: 12, weight: .bold)

        textGeometry.firstMaterial?.diffuse.contents = UIColor.white
        textGeometry.firstMaterial?.isDoubleSided = true
        textGeometry.flatness = 0.3

        let textNode = SCNNode(geometry: textGeometry)
        let (rawMinBounds, rawMaxBounds) = textNode.boundingBox
        let rawTextWidth = max(Float(rawMaxBounds.x - rawMinBounds.x), 0.001)
        let rawTextHeight = max(Float(rawMaxBounds.y - rawMinBounds.y), 0.001)

        let horizontalPadding = width * 0.2
        let verticalPadding = height * 0.2
        let availableWidth = width - horizontalPadding
        let availableHeight = height - verticalPadding

        let textScale = min(availableWidth / rawTextWidth, availableHeight / rawTextHeight)
        textNode.scale = SCNVector3(textScale, textScale, textScale)

        let (minBounds, maxBounds) = textNode.boundingBox
        let textWidth = Float(maxBounds.x - minBounds.x) * textScale
        let textHeight = Float(maxBounds.y - minBounds.y) * textScale
        textNode.position = SCNVector3(-textWidth / 2, -textHeight / 2, 0.001)

        contentNode.addChildNode(textNode)
        containerNode.addChildNode(contentNode)
    }
}
