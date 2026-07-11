//
//  ClapDetectorConfig.swift
//  ClapIt
//
//  Created by MBA on 10/07/2026.
//

import Foundation

struct ClapDetectorConfig {
    var historySize: Int = 20
    
    var minAbsoluteThreshold: Float = 0.028   // was 0.035 — catches the ~0.031-0.039 distant-clap peaks
    var spikeRatioThreshold: Float = 2.2      // was 3.0 — catches the ~2.1-2.4 ratios seen on distant claps
    var zcrThreshold: Float = 0.055           // was 0.060 — catches onset buffers that were juuust below 0.06

    var minClapDurationMs: Int64 = 15
    var maxClapDurationMs: Int64 = 100
    var cooldownMs: Int64 = 350

    static let `default` = ClapDetectorConfig()
}
