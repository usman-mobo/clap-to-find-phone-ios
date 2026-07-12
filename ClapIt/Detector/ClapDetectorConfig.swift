//
//  ClapDetectorConfig.swift
//  ClapIt
//
//  Created by MBA on 10/07/2026.
//

import Foundation

struct ClapDetectorConfig {
    var historySize: Int = 20
    var minRmsThreshold: Float = 0.025      // was 0.035 — recovers distant claps observed in the 0.03 range
    var spikeRatioThreshold: Float = 2.0    // was 2.5 — recovers claps observed at ratio ~2.0–2.4
    var zcrThreshold: Float = 0.055         // was 0.058 — small reduction, consistent with observed onset ZCR ~0.055–0.07

    var minClapDurationMs: Int64 = 15
    var maxClapDurationMs: Int64 = 100
    var cooldownMs: Int64 = 350

    static let `default` = ClapDetectorConfig()
}
