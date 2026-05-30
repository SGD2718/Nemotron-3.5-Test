//
//  ContentView.swift
//  Nemotron-3.5-Test
//
//  Test UI for FluidAudio's Nemotron multilingual streaming ASR.
//

import SwiftUI

struct ContentView: View {
    @State private var transcriber = NemotronTranscriber()

    var body: some View {
        @Bindable var transcriber = transcriber

        VStack(spacing: 20) {
            header

            Picker("Language", selection: $transcriber.selectedPreset) {
                ForEach(LanguagePreset.allCases) { preset in
                    Text(preset.displayName).tag(preset)
                }
            }
            .pickerStyle(.menu)
            .disabled(transcriber.isRecording || transcriber.isBusy)

            transcriptView

            controlButton

            statusFooter
        }
        .padding(24)
        .frame(minWidth: 440, minHeight: 520)
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text("Nemotron Multilingual ASR")
                .font(.title2).bold()
            Text("Streaming speech-to-text · voiceChat microphone")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var transcriptView: some View {
        ScrollView {
            Text(transcriber.transcript.isEmpty ? "Transcript will appear here…" : transcriber.transcript)
                .font(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(transcriber.transcript.isEmpty ? .secondary : .primary)
                .textSelection(.enabled)
                .padding()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))
    }

    private var controlButton: some View {
        Button {
            Task { await transcriber.toggle() }
        } label: {
            Label(transcriber.isRecording ? "Stop" : "Start",
                  systemImage: transcriber.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                .font(.title3)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .tint(transcriber.isRecording ? .red : .accentColor)
        .disabled(transcriber.isBusy)
    }

    private var statusFooter: some View {
        VStack(spacing: 6) {
            if transcriber.phase == .downloading {
                ProgressView(value: transcriber.downloadProgress) {
                    Text(transcriber.statusMessage)
                }
                .progressViewStyle(.linear)
            } else {
                HStack(spacing: 8) {
                    if transcriber.isBusy {
                        ProgressView().controlSize(.small)
                    }
                    Text(transcriber.statusMessage)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            if let language = transcriber.detectedLanguage {
                Text("Detected language: \(language)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if let error = transcriber.errorMessage {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }

            // DEBUG: boundary counters to localize "no text" failures.
            Text(transcriber.debugLine)
                .font(.caption2)
                .monospaced()
                .foregroundStyle(.tertiary)
        }
    }
}

#Preview {
    ContentView()
}
