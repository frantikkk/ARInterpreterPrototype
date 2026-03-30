//
//  LanguageDetector.swift
//  ARInterpreter
//

import Foundation
import NaturalLanguage

enum AppLanguage: String {
    case english = "en"
    case bulgarian = "bg"

    var localeLanguage: Locale.Language {
        Locale.Language(identifier: rawValue)
    }

    var visionRecognitionCode: String {
        switch self {
        case .english:
            return "en-US"
        case .bulgarian:
            return "bg-BG"
        }
    }
}

enum LanguageDetector {

    static func detectLanguage(for text: String) -> AppLanguage {

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)

        guard let dominantLanguage = recognizer.dominantLanguage else {
            return detectLanguageEmpirically(text: text)
        }

        switch dominantLanguage {
        case .bulgarian:
            return .bulgarian
        default:
            return .english
        }
    }

    static func detectLanguageEmpirically(text: String) -> AppLanguage {
        let cyrillicCount = text.unicodeScalars.filter { scalar in
            (0x0400...0x04FF).contains(scalar.value)
        }.count
        let latinCount = text.unicodeScalars.filter { scalar in
            (0x0041...0x007A).contains(scalar.value)
        }.count

        if cyrillicCount > latinCount {
            return .bulgarian
        } else {
            return .english
        }
    }
}

