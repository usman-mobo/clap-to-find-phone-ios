//
//  AlarmPlayer.swift
//  ClapIt
//
//  Created by MBA on 10/07/2026.
//

import Foundation
import AVFoundation
import AudioToolbox
import UserNotifications

/// Plays a looping alarm sound that's audible even with the silent switch on,
/// and provides a reliable stop mechanism plus an auto-timeout safety net.
final class AlarmPlayer: NSObject {

    private var audioPlayer: AVAudioPlayer?
    private var autoStopTimer: Timer?

    private let autoStopInterval: TimeInterval = 30.0 // safety net, mirrors Android's 30s auto-stop

    var onAutoStopped: (() -> Void)?

    // MARK: - Start / stop

    func start() {
        guard audioPlayer?.isPlaying != true else { return } // already ringing, don't double-start

        configureSessionForAlarmPlayback()

        guard let url = alarmSoundURL() else {
            // Fallback: system sound if no bundled asset found. Won't loop or bypass
            // silent mode as reliably, but ensures SOME feedback rather than silence.
            AudioServicesPlaySystemSound(SystemSoundID(1005))
            return
        }

        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.numberOfLoops = -1 // loop indefinitely until explicitly stopped
            player.volume = 1.0
            player.prepareToPlay()
            player.play()
            audioPlayer = player

            showAlarmNotification()
            scheduleAutoStop()
        } catch {
            print("AlarmPlayer: failed to start playback: \(error.localizedDescription)")
        }
    }

    func stop() {
        autoStopTimer?.invalidate()
        autoStopTimer = nil

        audioPlayer?.stop()
        audioPlayer = nil
        
        UNUserNotificationCenter.current()
            .removeDeliveredNotifications(withIdentifiers: ["alarm_notification"])
    }

    var isPlaying: Bool { audioPlayer?.isPlaying == true }

    // MARK: - Session configuration

    private func configureSessionForAlarmPlayback() {
        let session = AVAudioSession.sharedInstance()
        do {
            // .playAndRecord (already set by AudioRecorder) ignores the silent switch by
            // default, same as .playback would. We re-assert category + options here
            // defensively in case something else in the app changed it, and to make sure
            // output routes to the loud bottom speaker rather than the earpiece.
            try session.setCategory(.playAndRecord, options: [.defaultToSpeaker, .allowBluetooth, .duckOthers])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            print("AlarmPlayer: failed to configure session: \(error.localizedDescription)")
        }
    }

    // MARK: - Sound asset

    private func alarmSoundURL() -> URL? {
        Bundle.main.url(forResource: "alarm", withExtension: "mp3")
    }

    // MARK: - Auto-stop safety net

    private func scheduleAutoStop() {
        autoStopTimer?.invalidate()
        autoStopTimer = Timer.scheduledTimer(withTimeInterval: autoStopInterval, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.stop()
            self.onAutoStopped?()
        }
    }
    
    private func showAlarmNotification() {
        UNUserNotificationCenter.current()
            .removeDeliveredNotifications(withIdentifiers: ["alarm_notification"])
        
        let content = UNMutableNotificationContent()
        content.title = "Phone Found"
        content.body = "Your alarm is ringing. Tap to return to the app."

        let request = UNNotificationRequest(
            identifier: "alarm_notification",
            content: content,
            trigger: nil   // Deliver immediately
        )

        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                print("Failed to schedule notification: \(error)")
            }
        }
    }
    
}

extension AlarmPlayer: AVAudioPlayerDelegate {
    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        print("AlarmPlayer: decode error: \(error?.localizedDescription ?? "unknown")")
    }
}
