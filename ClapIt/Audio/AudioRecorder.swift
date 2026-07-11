//
//  AudioRecorder.swift
//  ClapIt
//
//  Created by MBA on 10/07/2026.
//

import Foundation
import AVFoundation

/// Wraps AVAudioEngine + AVAudioSession to capture live microphone audio.
/// Mirrors the Android AudioRecorder: knows nothing about clap detection,
/// just delivers raw Float sample buffers via a callback.
final class AudioRecorder {

    // MARK: - Public callback type

    /// Called on a background audio thread every time a new chunk of samples is ready.
    /// `samples` is a pointer to Float PCM data (-1.0 to 1.0 range), `frameCount` is how many are valid.
    typealias BufferCallback = (_ samples: UnsafeMutablePointer<Float>, _ frameCount: Int) -> Void

    // MARK: - Private state

    private let engine = AVAudioEngine()
    private var isRunning = false
    private var onBuffer: BufferCallback?

    // Deliberately chosen analysis window, matching your tuned Android buffer.
    // 400 samples at 16kHz = 25ms. iOS's native input format is usually 44.1kHz/48kHz
    // though, so we compute the actual bufferSize needed for ~25ms at whatever
    // format the hardware actually gives us (see start()).
    private let analysisDurationSeconds: Double = 0.025

    // MARK: - Permission

    enum PermissionStatus {
        case granted
        case denied
        case undetermined
    }

    static func currentPermissionStatus() -> PermissionStatus {
        switch AVAudioSession.sharedInstance().recordPermission {
        case .granted: return .granted
        case .denied: return .denied
        case .undetermined: return .undetermined
        @unknown default: return .denied
        }
    }

    static func requestPermission(completion: @escaping (Bool) -> Void) {
        AVAudioSession.sharedInstance().requestRecordPermission { granted in
            DispatchQueue.main.async {
                completion(granted)
            }
        }
    }

    // MARK: - Errors

    enum AudioRecorderError: Error, LocalizedError {
        case permissionDenied
        case sessionConfigurationFailed(Error)
        case engineStartFailed(Error)

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                return "Microphone permission was not granted."
            case .sessionConfigurationFailed(let underlying):
                return "Failed to configure audio session: \(underlying.localizedDescription)"
            case .engineStartFailed(let underlying):
                return "Failed to start audio engine: \(underlying.localizedDescription)"
            }
        }
    }

    // MARK: - Start / stop

    /// Starts capturing microphone audio. Calls `onBuffer` repeatedly with fresh sample chunks.
    /// Returns via `completion` whether startup succeeded.
    func start(onBuffer: @escaping BufferCallback, completion: @escaping (Result<Void, AudioRecorderError>) -> Void) {
        guard AudioRecorder.currentPermissionStatus() == .granted else {
            completion(.failure(.permissionDenied))
            return
        }

        guard !isRunning else {
            completion(.success(()))
            return
        }

        self.onBuffer = onBuffer

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, options: [.defaultToSpeaker, .allowBluetooth, .mixWithOthers])
            try session.setPreferredIOBufferDuration(0.025)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            completion(.failure(.sessionConfigurationFailed(error)))
            return
        }

        let inputNode = engine.inputNode
        let inputFormat = inputNode.inputFormat(forBus: 0)

        // Compute analysis buffer size (in frames) for our target ~25ms window,
        // based on whatever the actual hardware sample rate turns out to be.
        let sampleRate = inputFormat.sampleRate
        let bufferSizeFrames = AVAudioFrameCount(sampleRate * analysisDurationSeconds)

        inputNode.removeTap(onBus: 0) // safety: clear any stale tap before installing a new one

        inputNode.installTap(onBus: 0, bufferSize: bufferSizeFrames, format: inputFormat) { [weak self] buffer, _ in
            self?.handleBuffer(buffer)
        }

        do {
            engine.prepare()
            try engine.start()
            isRunning = true
            completion(.success(()))
        } catch {
            inputNode.removeTap(onBus: 0)
            completion(.failure(.engineStartFailed(error)))
        }
    }

    func stop() {
        guard isRunning else { return }

        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        isRunning = false
        onBuffer = nil

        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            // Non-fatal — session deactivation failing doesn't leave us in a broken state,
            // just means iOS might hold onto audio resources a bit longer than ideal.
            print("AudioRecorder: failed to deactivate session: \(error.localizedDescription)")
        }
    }

    var isCurrentlyRunning: Bool { isRunning }

    // MARK: - Buffer handling

    private func handleBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData else { return }
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return }

        let samples = channelData[0]
        let sampleRate = buffer.format.sampleRate
        let targetChunkSize = max(1, Int(sampleRate * analysisDurationSeconds))

        var offset = 0
        while offset < frameCount {
            let chunkSize = min(targetChunkSize, frameCount - offset)
            onBuffer?(samples.advanced(by: offset), chunkSize)
            offset += chunkSize
        }
    }
}
