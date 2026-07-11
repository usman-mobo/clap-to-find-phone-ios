//
//  ClapDetector.swift
//  ClapIt
//
//  Created by MBA on 10/07/2026.
//

import Foundation

/// Pure detection logic — no AVFoundation dependency, no threading concerns.
/// Mirrors the Android ClapDetector: takes raw samples, tracks an energy
/// envelope across consecutive buffers, and reports clap events.
final class ClapDetector {

    // MARK: - Public result types (mirrors ClapMetrics / ClapEvent from Android)

    struct Metrics {
        let rms: Float
        let baseline: Float
        let spikeRatio: Float
        let zcr: Float
        let isInPotentialClap: Bool
    }

    struct ClapEvent {
        let timestamp: Date
        let peakRms: Float
        let avgZcr: Float
        let durationMs: Int64
        let wasAccepted: Bool
    }

    // MARK: - Config & callbacks

    private let config: ClapDetectorConfig
    var onMetrics: ((Metrics) -> Void)?
    var onEventComplete: ((ClapEvent) -> Void)?

    // MARK: - Internal state

    private var energyHistory: [Float] = []
    private var lastClapTime: Date = .distantPast
    private var isInPotentialClap = false
    private var clapStartTime: Date = .distantPast
    private var peakRms: Float = 0
    private var zcrSamplesDuringEvent: [Float] = []

    init(config: ClapDetectorConfig = .default) {
        self.config = config
    }

    // MARK: - Main entry point, called once per audio buffer

    /// Returns true exactly when a full clap event has just been accepted.
    @discardableResult
    func process(samples: UnsafeMutablePointer<Float>, count: Int) -> Bool {
        let rms = computeRms(samples, count: count)
        let zcr = computeZcr(samples, count: count)
        let baseline = energyHistory.isEmpty ? rms : energyHistory.reduce(0, +) / Float(energyHistory.count)

        if !isInPotentialClap {
            energyHistory.append(rms)
            if energyHistory.count > config.historySize {
                energyHistory.removeFirst()
            }
        }

        let spikeRatio = baseline > 0.001 ? rms / baseline : 0
        let now = Date()

        onMetrics?(Metrics(rms: rms, baseline: baseline, spikeRatio: spikeRatio, zcr: zcr, isInPotentialClap: isInPotentialClap))

        var result = false

        if !isInPotentialClap {
            if rms > config.minAbsoluteThreshold && spikeRatio > config.spikeRatioThreshold && zcr > config.zcrThreshold {
                isInPotentialClap = true
                clapStartTime = now
                peakRms = rms
                zcrSamplesDuringEvent = [zcr]
            }
        } else {
            peakRms = max(peakRms, rms)
            zcrSamplesDuringEvent.append(zcr)
            let elapsedMs = Int64(now.timeIntervalSince(clapStartTime) * 1000)

            if elapsedMs > config.maxClapDurationMs {
                reportEvent(at: now, durationMs: elapsedMs, wasAccepted: false)
                isInPotentialClap = false
            } else if rms < baseline * 2.0 {
                isInPotentialClap = false
                let cooldownPassed = now.timeIntervalSince(lastClapTime) * 1000 > Double(config.cooldownMs)
                let durationOk = elapsedMs >= config.minClapDurationMs && elapsedMs <= config.maxClapDurationMs
                let accepted = durationOk && cooldownPassed

                reportEvent(at: now, durationMs: elapsedMs, wasAccepted: accepted)

                if accepted {
                    lastClapTime = now
                    result = true
                }
            }
        }

        return result
    }

    // MARK: - Event reporting

    private func reportEvent(at time: Date, durationMs: Int64, wasAccepted: Bool) {
        let avgZcr = zcrSamplesDuringEvent.isEmpty ? 0 : zcrSamplesDuringEvent.reduce(0, +) / Float(zcrSamplesDuringEvent.count)
        onEventComplete?(ClapEvent(timestamp: time, peakRms: peakRms, avgZcr: avgZcr, durationMs: durationMs, wasAccepted: wasAccepted))
    }

    // MARK: - DSP math

    private func computeRms(_ samples: UnsafeMutablePointer<Float>, count: Int) -> Float {
        var sumOfSquares: Float = 0
        for i in 0..<count {
            let sample = samples[i]
            sumOfSquares += sample * sample
        }
        return sqrt(sumOfSquares / Float(count))
    }

    private func computeZcr(_ samples: UnsafeMutablePointer<Float>, count: Int) -> Float {
        guard count > 1 else { return 0 }
        var crossings = 0
        for i in 1..<count {
            let prevIsPositive = samples[i - 1] >= 0
            let currIsPositive = samples[i] >= 0
            if prevIsPositive != currIsPositive {
                crossings += 1
            }
        }
        return Float(crossings) / Float(count)
    }
}
