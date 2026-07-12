//
//  SensitivityPreferences.swift
//  ClapIt
//
//  Created by MBA on 12/07/2026.
//

import Foundation

final class SensitivityPreferences {
    private let defaults = UserDefaults.standard
    private let key = "sensitivity"
    private let defaultValue = 50

    var sensitivity: Int {
        get {
            let stored = defaults.object(forKey: key) as? Int
            return stored ?? defaultValue
        }
        set {
            let clamped = min(max(newValue, 0), 100)
            defaults.set(clamped, forKey: key)
        }
    }
}
