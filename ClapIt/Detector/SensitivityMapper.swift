//
//  SensitivityMapper.swift
//  ClapIt
//
//  Created by MBA on 12/07/2026.
//

import Foundation

enum SensitivityMapper {
    private static let minRmsThresholdLowSensitivity: Float = 0.038
       private static let minRmsThresholdHighSensitivity: Float = 0.016

       private static let spikeRatioLowSensitivity: Float = 2.8
       private static let spikeRatioHighSensitivity: Float = 1.6

       private static let zcrLowSensitivity: Float = 0.07
       private static let zcrHighSensitivity: Float = 0.04

       private static let cooldownMs: Int64 = 350
       private static let historySize: Int = 20

    /// - Parameter sensitivity: 0 (least sensitive, fewest false positives)
    ///   to 100 (most sensitive, catches quieter/further claps)
    static func toConfig(sensitivity: Int) -> ClapDetectorConfig {
        let clamped = min(max(sensitivity, 0), 100)
        let t = Float(clamped) / 100.0

        return ClapDetectorConfig(
            historySize: historySize,
            minRmsThreshold: lerp(minRmsThresholdLowSensitivity, minRmsThresholdHighSensitivity, t),
            spikeRatioThreshold: lerp(spikeRatioLowSensitivity, spikeRatioHighSensitivity, t),
            zcrThreshold: lerp(zcrLowSensitivity, zcrHighSensitivity, t),
            cooldownMs: cooldownMs
        )
    }

    private static func lerp(_ from: Float, _ to: Float, _ t: Float) -> Float {
        from + (to - from) * t
    }
}
