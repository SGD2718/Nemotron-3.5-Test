//
//  MicrophoneStreamer.swift
//  Nemotron-3.5-Test
//
//  Captures microphone audio in "voiceChat" mode and emits 16 kHz mono Float
//  chunks ready to feed the Nemotron streaming ASR manager.
//

import AVFoundation
import FluidAudio

/// Wraps `AVAudioEngine` and engages Apple's voice-processing path (echo
/// cancellation + noise suppression), the system's "voiceChat" capture mode:
///   - iOS / visionOS: `AVAudioSession` category `.playAndRecord`, mode `.voiceChat`.
///   - macOS: `AVAudioInputNode.setVoiceProcessingEnabled(true)` (the macOS analog).
///
/// Each tapped buffer is resampled to 16 kHz mono `[Float]` (Sendable) and
/// yielded through an `AsyncStream`, so a single downstream consumer can feed
/// the ASR actor in order without crossing non-Sendable buffers between threads.
final class MicrophoneStreamer {

    enum MicError: LocalizedError {
        case permissionDenied

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                return "Microphone access was denied. Enable it in System Settings → Privacy → Microphone."
            }
        }
    }

    private let engine = AVAudioEngine()
    private let converter = AudioConverter(sampleRate: 16000)
    private var continuation: AsyncStream<[Float]>.Continuation?
    private var isRunning = false

    /// Request microphone permission. Returns `true` if granted.
    func requestPermission() async -> Bool {
        #if os(macOS)
        return await AVCaptureDevice.requestAccess(for: .audio)
        #else
        return await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            AVAudioApplication.requestRecordPermission { granted in
                cont.resume(returning: granted)
            }
        }
        #endif
    }

    /// Configure voiceChat-mode capture and begin streaming resampled chunks.
    /// - Returns: an `AsyncStream` of 16 kHz mono Float sample blocks.
    func start() throws -> AsyncStream<[Float]> {
        #if !os(macOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker])
        try session.setActive(true)
        #endif

        let input = engine.inputNode

        // NOTE: On macOS we deliberately do NOT call setVoiceProcessingEnabled(true).
        // That switches AVAudioEngine into VPIO duplex mode, which requires a live
        // downlink/render path (the far-end reference for echo cancellation). This
        // is a capture-only graph with no output, so the downlink DSP faults every
        // cycle ("failed to run downlink DSP (I/O fault)") and corrupts the mic
        // capture. Echo cancellation has no value here anyway (nothing is playing),
        // so we use the raw mic. On iOS the AVAudioSession `.voiceChat` mode above
        // provides the voiceChat capture path without engine VPIO.

        let format = input.outputFormat(forBus: 0)
        let converter = self.converter

        let stream = AsyncStream<[Float]> { continuation in
            self.continuation = continuation

            // The tap runs on a realtime audio thread. Mark it @Sendable so the
            // compiler guarantees it only touches Sendable state (the converter
            // and the stream continuation) — never main-actor UI state.
            let tap: @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void = { buffer, _ in
                guard let samples = try? converter.resampleBuffer(buffer), !samples.isEmpty else {
                    return
                }
                continuation.yield(samples)
            }
            input.installTap(onBus: 0, bufferSize: 4096, format: format, block: tap)
        }

        engine.prepare()
        try engine.start()
        isRunning = true
        return stream
    }

    /// Stop capture and finish the stream.
    func stop() {
        guard isRunning else { return }
        isRunning = false

        engine.inputNode.removeTap(onBus: 0)
        engine.stop()

        continuation?.finish()
        continuation = nil

        #if !os(macOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        #endif
    }
}
