//
//  NemotronTranscriber.swift
//  Nemotron-3.5-Test
//
//  View model that drives the Nemotron multilingual streaming ASR pipeline:
//  download/load the per-language model ship, run the microphone, and surface
//  the live transcript.
//

import AVFoundation
import FluidAudio
import Foundation
import Observation

@MainActor
@Observable
final class NemotronTranscriber {

    enum Phase: Equatable {
        case idle          // not loaded / not running
        case downloading   // fetching the model ship from HuggingFace
        case loading       // compiling + loading CoreML models
        case listening     // mic running, streaming transcript
        case finishing     // flushing the final transcript
    }

    // MARK: - UI-observed state

    /// Selected language preset. Changing it while idle clears the transcript so
    /// the next `start()` re-prepares the matching model ship.
    var selectedPreset: LanguagePreset = .auto {
        didSet {
            guard oldValue != selectedPreset, phase == .idle else { return }
            transcript = ""
            detectedLanguage = nil
            statusMessage = "Idle"
        }
    }

    private(set) var phase: Phase = .idle
    private(set) var transcript: String = ""
    private(set) var detectedLanguage: String?
    private(set) var statusMessage: String = "Idle"
    private(set) var downloadProgress: Double = 0
    private(set) var errorMessage: String?

    // DEBUG instrumentation — boundary counters to localize "no text" failures.
    private(set) var micBatches = 0      // resampled chunks delivered by the mic stream
    private(set) var totalSamples = 0    // sum of 16 kHz samples fed to the model
    private(set) var lastRMS: Float = 0  // loudness of last batch (0 ≈ silence / no signal)
    private(set) var partialFires = 0    // times the model's partial callback fired

    var debugLine: String {
        "mic \(micBatches) batches · \(totalSamples) samp · rms \(String(format: "%.4f", lastRMS)) · partials \(partialFires)"
    }

    var isRecording: Bool { phase == .listening }
    var isBusy: Bool { phase == .downloading || phase == .loading || phase == .finishing }

    // MARK: - Engine

    private var manager: StreamingNemotronMultilingualAsrManager?
    private var loadedShipDir: URL?
    private let mic = MicrophoneStreamer()
    private var streamTask: Task<Void, Never>?

    // MARK: - Actions

    func toggle() async {
        if isRecording {
            await stop()
        } else {
            await start()
        }
    }

    func start() async {
        guard phase == .idle else { return }
        errorMessage = nil

        // 1. Microphone permission.
        guard await mic.requestPermission() else {
            errorMessage = MicrophoneStreamer.MicError.permissionDenied.errorDescription
            statusMessage = "Permission denied"
            return
        }

        // 2. Make sure the model for the selected preset is downloaded + loaded.
        do {
            try await prepare(for: selectedPreset)
        } catch {
            phase = .idle
            downloadProgress = 0
            errorMessage = error.localizedDescription
            statusMessage = "Failed to load model"
            return
        }

        guard let manager else {
            phase = .idle
            statusMessage = "Idle"
            return
        }

        // 3. Fresh session + language hint.
        await manager.reset()
        await manager.setLanguage(selectedPreset.code)
        transcript = ""
        detectedLanguage = nil

        // 4. Start the mic and consume resampled chunks in order.
        do {
            let stream = try mic.start()
            phase = .listening
            statusMessage = "Listening…"

            micBatches = 0
            totalSamples = 0
            partialFires = 0

            streamTask = Task { [weak self] in
                for await samples in stream {
                    if let self {
                        self.micBatches += 1
                        self.totalSamples += samples.count
                        self.lastRMS = Self.rms(samples)
                    }
                    do {
                        _ = try await manager.process(samples: samples)
                    } catch {
                        self?.errorMessage = error.localizedDescription
                        break
                    }
                }
            }
        } catch {
            mic.stop()
            phase = .idle
            errorMessage = error.localizedDescription
            statusMessage = "Microphone error"
        }
    }

    func stop() async {
        guard phase == .listening else { return }
        phase = .finishing
        statusMessage = "Finishing…"

        mic.stop()
        streamTask?.cancel()
        streamTask = nil

        if let manager {
            do {
                let final = try await manager.finish()
                if !final.isEmpty { transcript = final }
                detectedLanguage = await manager.detectedLanguage()
            } catch {
                errorMessage = error.localizedDescription
            }
        }

        phase = .idle
        statusMessage = "Done"
    }

    // MARK: - Model loading

    /// Download (if needed) and load the model ship for `preset`, reusing the
    /// already-loaded manager when the same ship covers the new preset.
    private func prepare(for preset: LanguagePreset) async throws {
        phase = .downloading
        downloadProgress = 0
        statusMessage = "Preparing \(preset.displayName)…"

        let dir = try await StreamingNemotronMultilingualAsrManager.downloadVariant(
            languageCode: preset.code,
            chunkMs: LanguagePreset.chunkMs,
            progressHandler: { [weak self] progress in
                Task { @MainActor in
                    self?.downloadProgress = progress.fractionCompleted
                }
            }
        )

        if manager == nil || dir != loadedShipDir {
            phase = .loading
            statusMessage = "Loading \(preset.displayName) model…"

            let newManager = StreamingNemotronMultilingualAsrManager()
            try await newManager.loadModels(from: dir)
            await newManager.setPartialCallback { [weak self] text in
                Task { @MainActor in
                    print("[partial] \(text)")
                    self?.partialFires += 1
                    self?.transcript = text
                }
            }
            manager = newManager
            loadedShipDir = dir
        }
    }

    /// Root-mean-square loudness of a sample batch (DEBUG: detect silence).
    private static func rms(_ samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }
        let sumSq = samples.reduce(Float(0)) { $0 + $1 * $1 }
        return (sumSq / Float(samples.count)).squareRoot()
    }
}
