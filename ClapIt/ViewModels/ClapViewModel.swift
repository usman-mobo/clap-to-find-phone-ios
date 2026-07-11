//
//  ClapViewModel.swift
//  ClapIt
//
//  Created by MBA on 10/07/2026.
//

import Foundation
import AVFoundation
import Combine

@MainActor
final class ClapViewModel: ObservableObject {

    @Published var isListening = false
    @Published var clapCount = 0
    @Published var lastRms: Float = 0
    @Published var lastZcr: Float = 0
    @Published var permissionDenied = false
    @Published var statusMessage = "Not listening"
    @Published var alarmActive = false

    private let recorder = AudioRecorder()
    private let clapDetector = ClapDetector(config: .default)
    private let alarmPlayer = AlarmPlayer()

    init() {
        clapDetector.onEventComplete = { [weak self] event in
            guard let self else { return }
            Task { @MainActor in
                guard event.wasAccepted, !self.alarmActive else { return } // ignore claps while already ringing
                self.clapCount += 1
                self.triggerAlarm()
            }
        }

        alarmPlayer.onAutoStopped = { [weak self] in
            Task { @MainActor in
                self?.alarmActive = false
                self?.statusMessage = self?.isListening == true ? "Listening for claps..." : "Not listening"
            }
        }
    }
    
    private func triggerAlarm() {
           alarmActive = true
           statusMessage = "Alarm ringing!"
           alarmPlayer.start()
       }

       func stopAlarm() {
           alarmPlayer.stop()
           alarmActive = false
           statusMessage = isListening ? "Listening for claps..." : "Not listening"
       }

    func toggleListening() {
        if isListening {
            stop()
        } else {
            requestPermissionAndStart()
        }
    }

    private func requestPermissionAndStart() {
        switch AudioRecorder.currentPermissionStatus() {
        case .granted:
            start()
        case .undetermined:
            AudioRecorder.requestPermission { [weak self] granted in
                guard let self else { return }
                if granted {
                    self.start()
                } else {
                    self.permissionDenied = true
                }
            }
        case .denied:
            permissionDenied = true
        }
    }

    private func start() {
        
//        clapDetector.onMetrics = { metrics in
//            print("rms=\(metrics.rms) zcr=\(metrics.zcr) baseline=\(metrics.baseline) spikeRatio=\(metrics.spikeRatio)")
//        }
//
//        recorder.start(onBuffer: { [weak self] samples, frameCount in
//            self?.clapDetector.process(samples: samples, count: frameCount)
//        }, completion: { result in
//            print("start result: \(result)")
//        })
        
        recorder.start(onBuffer: { [weak self] samples, frameCount in
            self?.clapDetector.process(samples: samples, count: frameCount)
        }, completion: { [weak self] result in
            guard let self else { return }
            Task { @MainActor in
                switch result {
                case .success:
                    self.isListening = true
                    self.statusMessage = "Listening for claps..."
                case .failure(let error):
                    self.statusMessage = "Failed: \(error.localizedDescription)"
                }
            }
        })
        
    }
    
    private func stop() {
          recorder.stop()
          alarmPlayer.stop()
          isListening = false
          alarmActive = false
          statusMessage = "Not listening"
      }
}
