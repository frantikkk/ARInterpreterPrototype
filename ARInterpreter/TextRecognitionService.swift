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

    private let request: VNRecognizeTextRequest

    init() {
        request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [AppLanguage.english.visionRecognitionCode, AppLanguage.bulgarian.visionRecognitionCode]
        request.automaticallyDetectsLanguage = true
    }

    func recognizeText(in pixelBuffer: CVPixelBuffer) throws -> [DetectedTextItem] {
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: UIDevice.current.cgImageOrientationForCamera)
        try handler.perform([request])

        guard let observations = request.results else { return [] }

        return observations.compactMap { observation in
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
