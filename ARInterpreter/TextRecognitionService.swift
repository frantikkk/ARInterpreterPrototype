//
//  TextRecognitionService.swift
//  ARInterpreter
//

import UIKit
import Vision

struct DetectedTextItem {
    let recognizedText: String
    let boundingBox: CGRect // Origin in low left corner
    let confidence: Float
    let detectedLanguage: AppLanguage
}

final class TextRecognitionService {

    private struct RecognitionInput: @unchecked Sendable {
        let pixelBuffer: CVPixelBuffer
        let request: VNRecognizeTextRequest
    }

    private let queue = DispatchQueue(label: "arinterpreter.ocr")
    private let request: VNRecognizeTextRequest

    init() {
        request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [AppLanguage.english.visionRecognitionCode, AppLanguage.bulgarian.visionRecognitionCode]
        request.automaticallyDetectsLanguage = true
    }

    func recognizeText(in pixelBuffer: CVPixelBuffer) async throws -> [DetectedTextItem] {
        let orientation = await MainActor.run {
            UIDevice.current.cgImageOrientationForCamera
        }
        let input = RecognitionInput(pixelBuffer: pixelBuffer, request: request)

        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    let handler = VNImageRequestHandler(cvPixelBuffer: input.pixelBuffer, orientation: orientation)
                    try handler.perform([input.request])

                    guard let observations = input.request.results else {
                        continuation.resume(returning: [])
                        return
                    }

                    let items: [DetectedTextItem] = observations.compactMap { (observation: VNRecognizedTextObservation) -> DetectedTextItem? in
                        guard let candidate = observation.topCandidates(1).first else { return nil }

                        let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard text.count >= 2 else { return nil }
                        guard candidate.confidence >= 0.25 else { return nil }

                        let language = LanguageDetector.detectLanguage(for: text)
                        return DetectedTextItem(
                            recognizedText: text,
                            boundingBox: observation.boundingBox,
                            confidence: candidate.confidence,
                            detectedLanguage: language
                        )
                    }

                    continuation.resume(returning: items)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

private extension UIDevice {

    var cgImageOrientationForCamera: CGImagePropertyOrientation {
        switch orientation {
        case .portraitUpsideDown:
            return .left
        case .landscapeLeft:
            return .up
        case .landscapeRight:
            return .down
        default:
            return .right
        }
    }

}
