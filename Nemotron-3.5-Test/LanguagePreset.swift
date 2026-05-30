//
//  LanguagePreset.swift
//  Nemotron-3.5-Test
//
//  Language presets for the Nemotron multilingual streaming ASR dropdown.
//

import Foundation

/// A selectable language hint for the Nemotron multilingual streaming model.
///
/// `code` is the value passed to both `StreamingNemotronMultilingualAsrManager`'s
/// `downloadVariant(languageCode:)` (which picks the `latin` vs `multilingual`
/// model ship) and `setLanguage(_:)` (which selects the prompt id).
enum LanguagePreset: String, CaseIterable, Identifiable {
    case auto = "auto"
    case englishUS = "en-US"
    case spanish = "es-ES"
    case french = "fr-FR"
    case italian = "it-IT"
    case portuguese = "pt-PT"
    case german = "de-DE"
    case chinese = "zh-CN"
    case japanese = "ja-JP"

    var id: String { rawValue }

    /// Language hint code understood by FluidAudio.
    var code: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "Auto-detect"
        case .englishUS: return "English (US)"
        case .spanish: return "Spanish"
        case .french: return "French"
        case .italian: return "Italian"
        case .portuguese: return "Portuguese"
        case .german: return "German"
        case .chinese: return "Chinese (Simplified)"
        case .japanese: return "Japanese"
        }
    }

    /// Chunk-size tier (ms) used for auto-download. Lower = snappier live updates.
    /// Valid tiers in the model repo: 560 / 1120 / 2240 / 4480.
    static let chunkMs = 560
}
