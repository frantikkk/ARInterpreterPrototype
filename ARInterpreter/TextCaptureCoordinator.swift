//
//  TextTrackingStore.swift
//  ARInterpreter
//

import Foundation
import UIKit

final class TextCaptureCoordinator {

    struct CaptureUpdate {
        let needRemoveDisplayedOverlay: Bool
        let overlayToDisplay: DisplayedTextOverlay?
    }

    private struct DetectionCandidate {
        let id: UUID
        var text: String
        var boundingBox: CGRect
        var stabilityPoints: Int
    }

    private var candidate: DetectionCandidate?
    private var displayedOverlay: DisplayedTextOverlay?
    private var missesCount = 0

    private let requiredStableFrames = 2
    private let allowedMisses = 3
    private let positionThreshold: CGFloat = 0.15 // Empirical value

    func append(items: [DetectedTextItem]) -> CaptureUpdate {

        func handleDetectionFailure() -> CaptureUpdate {
            missesCount += 1

            guard missesCount >= allowedMisses else {
                return CaptureUpdate(needRemoveDisplayedOverlay: false, overlayToDisplay: nil)
            }

            let overlayIDToRemove = displayedOverlay.map { $0.id } ?? nil
            candidate = nil
            displayedOverlay = nil

            return CaptureUpdate(needRemoveDisplayedOverlay: overlayIDToRemove != nil, overlayToDisplay: nil)
        }

        func bestFitItem(from items: [DetectedTextItem]) -> DetectedTextItem? {
            items.max { lhs, rhs in
                lhs.confidence < rhs.confidence
            }
        }

        guard let bestItem = bestFitItem(from: items) else {
            return handleDetectionFailure()
        }

        missesCount = 0
        var overlayIDToRemove: UUID?

        let isSameCandidate = candidate.map { matches($0, item: bestItem) } ?? false

        if isSameCandidate {
            candidate?.text = bestItem.recognizedText
            candidate?.stabilityPoints += 1
        } else {
            candidate = DetectionCandidate(
                id: UUID(),
                text: bestItem.recognizedText,
                boundingBox: bestItem.boundingBox,
                stabilityPoints: 1
            )

            let shouldRemoveDisplayedOverlay = displayedOverlay.map { !matches($0, item: bestItem) } ?? false
            if shouldRemoveDisplayedOverlay, let displayedOverlay {
                overlayIDToRemove = displayedOverlay.id
                self.displayedOverlay = nil
            }
        }

        guard let candidate else {
            return CaptureUpdate(needRemoveDisplayedOverlay: overlayIDToRemove != nil, overlayToDisplay: nil)
        }

        guard candidate.stabilityPoints >= requiredStableFrames else {
            return CaptureUpdate(needRemoveDisplayedOverlay: overlayIDToRemove != nil, overlayToDisplay: nil)
        }

        let overlay = DisplayedTextOverlay(
            id: candidate.id,
            text: candidate.text,
            boundingBox: candidate.boundingBox,
            stabilityPoints: candidate.stabilityPoints
        )

        if let displayedOverlay, overlaysMatch(displayedOverlay, overlay) {
            // Skip re-rendering overlay
            return CaptureUpdate(needRemoveDisplayedOverlay: false, overlayToDisplay: nil)
        }

        if let displayedOverlay {
            overlayIDToRemove = displayedOverlay.id
        }

        self.displayedOverlay = overlay
        return CaptureUpdate(needRemoveDisplayedOverlay: overlayIDToRemove != nil, overlayToDisplay: overlay)
    }

    private func matches(_ candidate: DetectionCandidate, item: DetectedTextItem) -> Bool {
        guard areEquivalent(candidate.text, item.recognizedText) else { return false }
        return candidate.boundingBox.center.distance(to: item.boundingBox.center) <= positionThreshold
    }

    private func matches(_ overlay: DisplayedTextOverlay, item: DetectedTextItem) -> Bool {
        guard areEquivalent(overlay.text, item.recognizedText) else { return false }
        return overlay.boundingBox.center.distance(to: item.boundingBox.center) <= positionThreshold
    }

    private func overlaysMatch(_ lhs: DisplayedTextOverlay, _ rhs: DisplayedTextOverlay) -> Bool {
        guard areEquivalent(lhs.text, rhs.text) else { return false }
        return lhs.boundingBox.center.distance(to: rhs.boundingBox.center) <= positionThreshold
    }

    private func areEquivalent(_ lhs: String, _ rhs: String) -> Bool {
        let lhsTrimmed = lhs.trimmingCharacters(in: .whitespacesAndNewlines)
        let rhsTrimmed = rhs.trimmingCharacters(in: .whitespacesAndNewlines)

        return lhsTrimmed == rhsTrimmed
    }
}

private extension CGRect {

    var center: CGPoint {
        CGPoint(x: midX, y: midY)
    }

}

private extension CGPoint {

    func distance(to other: CGPoint) -> CGFloat {
        hypot(x - other.x, y - other.y)
    }

}
