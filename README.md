# Clap to Find Phone — iOS

Native iOS implementation of a clap-detection alarm app. Listens for a clap
through the microphone, plays an audible alarm to help locate the phone, and
runs the full audio pipeline on-device with no network dependency.

Built in Swift/SwiftUI.

---

## 1. Overview

The app continuously samples microphone input, runs a hand-written detection
algorithm on the raw audio (no ML, no third-party sound-classification
library), and triggers the alarm when a clap-shaped transient is
identified. Sensitivity is user-adjustable. The app is functional fully
offline, including in airplane mode.

---

## 2. Running the Project

- Open `ClapIt.xcodeproj` in Xcode (tested on Xcode 15).
- Minimum deployment target: **iOS 16.6**
- Build and run on a physical device. Microphone input via the Simulator
  works but is unreliable for calibration — real ambient noise and mic
  sensitivity differ meaningfully from a MacBook mic.
- Grant microphone permission when prompted.
- Tap **Start Listening**, clap near the device.

No external services, API keys, or network access are required at any point.

---

## 3. Features

- Native microphone capture via `AVAudioEngine`, processed in real time.
- Custom clap detection: energy (RMS) + spectral texture (zero-crossing rate)
  + attack/decay duration shape, tracked across consecutive audio buffers.
- Adjustable sensitivity (single slider, mapped internally to detection
  thresholds).
- Looping audible alarm, configured to play through the silent switch, with
  manual stop and a 30-second auto-stop safety net.
- Background operation via the Background Audio mode, with a local
  notification and stop action when the alarm fires.
- Runtime microphone permission handling, including denial and
  Settings redirect.
- Fully offline — verified in airplane mode.

---


## 4. Architecture

MVVM, single screen, no navigation framework. I deliberately kept simple per
the assessment's stated scope ("does not need to be elaborate").

<p align="center">
  <img src="screenshots/ios-arch.png" alt="iOS Architecture Diagram" width="900">
</p>

Design intent:

- `AudioRecorder` knows nothing about claps — it only produces sample
  buffers via a callback. It could be reused for any audio-processing task.
- `ClapDetector` has zero platform dependencies (no `AVFoundation` import).
  It takes a buffer of `Float` samples and returns a boolean plus metrics.
  This makes it directly unit-testable without a device or simulator.
- `ClapViewModel` is the only class that wires the two together and holds
  UI-facing state. `ContentView` renders state; it does not contain logic.

This mirrors the Android implementation's layering intentionally, so the
same reasoning applies on both platforms even though the platform APIs
differ.

---

## 5. Native Audio Capture

- `AVAudioEngine` with a tap installed on `inputNode`, per the assessment's
  requirement to process audio in real time rather than record-then-analyze.
- `AVAudioSession` configured with category `.playAndRecord`, options
  `.defaultToSpeaker` (routes output to the loud speaker, not the earpiece),
  `.allowBluetooth`, `.mixWithOthers` during recording.
- Sample rate: the device's native input rate is used (commonly 48kHz),
  rather than forcing 16kHz as on Android. The detection thresholds are
  relative (ratios, zero-crossing rate as a fraction of buffer length), so
  they do not depend on a specific sample rate. Avoiding a forced sample-rate
  conversion also avoids an unnecessary `AVAudioConverter` step.

### Buffer size — a real issue found during testing

`installTap(bufferSize:)` accepts a buffer size, but this is a **hint, not a
guarantee** — CoreAudio can and does deliver larger buffers regardless of
what is requested. This was confirmed on-device: an intended ~25ms buffer
was actually delivered as ~100ms (4800 frames at 48kHz).

Effect: a clap (~20–50ms total) was being averaged together with up to
80ms of surrounding silence in a single RMS calculation, diluting the peak
reading and directly causing missed and distance-sensitive detections.

Fix, two parts:

1. `AVAudioSession.setPreferredIOBufferDuration(_:)` — requests a shorter
   hardware buffer. This is also a request, not a guarantee.
2. `AudioRecorder` manually slices whatever buffer CoreAudio actually
   delivers into fixed ~25ms sub-chunks before handing them to the
   detector — this is what actually guarantees the analysis window,
   independent of what the OS decides to honor.

This is a platform difference worth calling out explicitly: on Android,
`AudioRecord` gives deterministic control over the buffer you read into.
On iOS, buffer delivery size is not fully within the app's control, so a
defensive slicing step is necessary rather than optional.

---

## 6. Detection Algorithm

No ML, no FFT, no third-party classification. Two features are computed
per audio buffer (~25ms):

- **RMS (root mean square)** — how loud the buffer is. Samples are
  squared (so positive/negative swings don't cancel out), averaged, then
  square-rooted.
- **ZCR (zero-crossing rate)** — how often the signal flips sign per
  buffer. A cheap way to estimate "broadband/crackly" vs. "smooth/dull"
  texture without a full frequency transform. A clap has more high-frequency
  crackle than a dull thud, so it produces a higher ZCR at similar loudness.

A buffer is accepted as a clap only if all three hold at once:

1. `rms > minRmsThreshold` — loud enough in absolute terms.
2. `rms / baseline > spikeRatioThreshold` — a sudden jump above what's
   been "normal" for the room recently. `baseline` is a rolling average
   of the last `historySize` buffers' RMS (~500ms), which is what lets
   the detector adapt to different rooms instead of using one fixed
   loudness cutoff.
3. `zcr > zcrThreshold` — has clap-like texture, not just volume.

A cooldown after each accepted clap prevents one clap's decay tail from
being counted twice.

### Calibration

Thresholds were set from real recorded data, not guessed. A test build
logged `rms`, `zcr`, `baseline`, and spike ratio on a physical iPhone
across a batch of 20 claps at varying distances in a normal room.

15 of 20 claps were detected with the initial threshold values. Reviewing
the log directly showed a consistent pattern in the misses: distant/softer
claps had strong ZCR (0.07–0.10, clearly clap-like texture) but fell just
short on spike ratio (typically 2.0–2.4 against a stricter cutoff), and in
some cases on absolute loudness as well. None of the misses were caused by
weak texture (ZCR) — loudness and relative-spike thresholds were the
limiting factors.

Based on this, `minRmsThreshold` and `spikeRatioThreshold` were lowered to
recover these cases, with `zcrThreshold` reduced slightly as well to match
the onset-buffer ZCR values observed in the same log (some buffers at the
very start of a clap measured just under the original cutoff before the
signal reached its peak).

Final values: `minRmsThreshold = 0.025`, `spikeRatioThreshold = 2.0`,
`zcrThreshold = 0.055`.

**Not yet done:** false-positive testing against non-clap sounds (finger
snaps, object impacts) was performed on the Android build (see the Android
README's Detection Algorithm section) but was not separately repeated on
iOS given time constraints. Both platforms share the same detection
algorithm and comparable relative threshold margins, so similar
false-positive behavior is expected, but this has not been independently
verified on iOS. This is listed as a known gap rather than assumed to be
fine.

---

## 7. Sensitivity

One user-facing value (0–100) maps to the three thresholds above via
`SensitivityMapper`, since a user can reason about "more/less sensitive"
but not about "zero-crossing rate 0.055."

- **Higher sensitivity** → lower thresholds — catches quieter/farther
  claps, more prone to false positives.
- **Lower sensitivity** → the reverse.

The slider's default (50) matches the calibrated values above. The
endpoints extend outward from those calibrated values by the same
proportions used in the Android mapper, so the two platforms behave
comparably across the sensitivity range even though the underlying
threshold scales differ (iOS operates on normalized `Float` samples,
Android on raw `Int16` amplitude — see Section 5).

The chosen value is saved via `SensitivityPreferences` (`UserDefaults`)
and restored on app restart.
---

## 8. Alarm

- `AVAudioPlayer`, looping (`numberOfLoops = -1`), bundled `.mp3` asset.
- Silent-switch bypass: handled by the `AVAudioSession` category
  (`.playAndRecord`, same session as recording) rather than a per-sound
  attribute — this is the iOS mechanism for this requirement; Android uses
  a per-stream `AudioAttributes.USAGE_ALARM` instead. Different mechanism,
  same outcome.
- `.duckOthers` used during alarm playback so the alarm is audible over
  any other app's audio, rather than blending underneath it.
- Stop mechanisms: in-app button, local notification action, and a
  30-second auto-stop timer as a safety net in case neither is reachable.
- Fallback: if the bundled sound asset fails to load, a system sound plays
  instead so the app never fails silently during testing.

---

## 9. Permissions

- `NSMicrophoneUsageDescription` is required in `Info.plist` — the app
  will not even reach the permission prompt without it; this is stricter
  than Android, where the manifest permission alone doesn't require a
  user-facing string.
- Runtime flow: `AVAudioSession.requestRecordPermission` is called on
  first "Start Listening" tap, not on launch.
- Denial handling: the UI shows an explicit message rather than failing
  silently. Re-requesting after a hard denial isn't possible on iOS (unlike
  Android's `shouldShowRequestPermissionRationale`) — the user must be
  directed to Settings manually.
- Notifications – Requested to display a local notification when a clap 
  is detected and the alarm is triggered, ensuring the user is notified 
  even if the app is in the background.

---

## 10. Background Behaviour

- `UIBackgroundModes: audio` capability enabled.
- With this mode and an active `AVAudioEngine` session, the app is not
  suspended while listening continues, and detection keeps running with
  the screen off.
- On clap detection while backgrounded, a local notification is posted
  with a stop action, since there's no UI visible to tap directly.

**Limitations, stated plainly:**

- This was verified for normal backgrounding (home button / screen lock)
  during testing. It was **not** exhaustively tested against extended
  background duration, low-power mode, or a force-quit scenario — iOS's
  background execution model is stricter than Android's, and edge cases
  here are the least-verified part of the implementation.
- No wake-lock equivalent exists on iOS; keeping the audio session active
  is the only mechanism available for continued background execution, and
  it is entirely dependent on the background audio mode remaining valid.

---

## 11. Offline Operation

No network calls exist anywhere in the audio, detection, or alarm code
paths. Tested manually in airplane mode — recording, detection, and alarm
playback all function identically to normal network conditions, as
expected given the app makes no network requests at all.

---

## 12. Platform Configuration

- Minimum iOS version: **16.6**
- Swift, SwiftUI
- No Storyboards / UIKit

---

## 13. Libraries Used

- `AVFoundation` — audio capture, session configuration, alarm playback
  (system framework, not a third-party dependency).
- `AudioToolbox` — system sound fallback only.

No third-party dependencies. No sound-classification, ML, or cloud SDKs of
any kind, per the assessment's constraints.

---

## 14. Design Decisions & Trade-offs

- **Native sample rate instead of forcing 16kHz** — avoids an unnecessary
  conversion step; the detection math doesn't require a fixed rate. Trade-off:
  slightly different absolute threshold values than Android for the
  same physical clap, since RMS scale depends on the sample format
  (`Float` -1.0–1.0 vs Android's `Short` -32768–32767) — not directly
  portable, and was recalibrated independently.
- **`.duckOthers` over `.mixWithOthers` for the alarm** — the alarm should
  be heard over other audio, not blended under it, given the app's purpose.
- **Manual buffer slicing over trusting `installTap`'s requested size** —
  discovered to be necessary, not a preemptive choice; see Section 5.
- **Sensitivity as one slider, not exposed raw thresholds** — a user has no
  meaningful way to reason about "spike ratio 2.5"; a single relative
  dial is the only sensible user-facing control.
- **No FFT / spectral analysis** — out of scope for the assessment's
  core requirement and time budget. RMS + ZCR + duration shape was
  sufficient to reach reasonable accuracy; see Limitations for where it
  falls short.

---

## 15. Known Limitations & Future Improvements

**Detection accuracy ceiling**

- Amplitude + zero-crossing-rate + duration shape cannot fully separate a
  clap from a finger snap or a firm slap — these produce acoustically
  similar single-buffer readings. This was observed directly during
  testing (false positives increased when sensitivity was raised to
  catch distant claps).
- **Improvement**: a lightweight FFT to check for broadband, flat spectral
  energy (a clap's signature) versus a snap's narrower higher-frequency
  peak would likely improve separation meaningfully. Not implemented due
  to time constraints.

**Sensitivity / false-positive trade-off is inherent, not eliminated**

- Raising sensitivity to catch quieter or more distant claps measurably
  increases false triggers from ambient noise. Current default values
  balance the two based on the rooms tested in; they are not universally
  optimal for every environment.

**Background execution edge cases untested**

- Extended background duration, low-power mode, and force-quit behavior
  were not exhaustively verified. See Section 10.

**Calibration is single-device, limited-condition**

- Thresholds were tuned from real recordings on one physical device in a
  small number of rooms. A production version would need calibration
  across more devices and environments, or an adaptive/self-calibrating
  baseline.

**Not implemented (explicitly out of scope for this submission)**

- Configurable multi-clap pattern (e.g. requiring two claps) — listed as
  optional in the assessment.
- Automated unit tests for `ClapDetector` — the class is structured to
  support this (pure logic, no platform dependency) but tests were not
  written given the time budget.

---

## 16. Folder Structure

```text
ClapIt/
├── README.md
├── screenshots/
│   ├── home.jpeg
│   ├── listening.jpeg
│   └── alarm.jpeg
│   └── ios-arch.png
├── ClapIt/
│   ├── Audio/
│   │   ├── AlarmPlayer.swift
│   │   └── AudioRecorder.swift
│   ├── Detector/
│   │   ├── ClapDetector.swift
│   │   └── ClapDetectorConfig.swift
│   │   └── SensitivityMapper.swift
│   │   └── SensitivityPreferences.swift
│   ├── ViewModels/
│   │   └── ClapViewModel.swift
│   ├── Resources/
│   │   └── alarm.mp3
│   ├── Assets.xcassets
│   ├── ClapItApp.swift
│   ├── ContentView.swift
│   └── Info.plist
├── ClapItTests/
└── ClapItUITests/
```
---

## 17. Screenshots

<p align="center">
  <img src="screenshots/home.jpeg" width="30%">
  <img src="screenshots/listening.jpeg" width="30%">
  <img src="screenshots/alarm.jpeg" width="30%">
</p>
