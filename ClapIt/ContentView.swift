//
//  ContentView.swift
//  ClapIt
//
//  Created by MBA on 10/07/2026.
//

import SwiftUI


struct ContentView: View {

    @StateObject private var viewModel = ClapViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {

                    // MARK: Status

                    HStack(spacing: 8) {

                        Circle()
                            .fill(viewModel.isListening ? .green : .gray)
                            .frame(width: 10, height: 10)

                        Text(viewModel.statusMessage)
                            .font(.subheadline)
                            .fontWeight(.medium)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color(.systemGray6))
                    .clipShape(Capsule())

                    // MARK: Permission

                    if viewModel.permissionDenied {
                        Label(
                            "Microphone permission is required to detect claps.",
                            systemImage: "mic.slash.fill"
                        )
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                    }

                    // MARK: Counter

                    VStack(spacing: 4) {

                        Text("\(viewModel.clapCount)")
                            .font(.system(size: 84, weight: .bold))

                        Text("Claps Detected")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    // MARK: Alarm

                    if viewModel.alarmActive {

                        VStack(spacing: 16) {

                            Label(
                                "Alarm is ringing",
                                systemImage: "bell.fill"
                            )
                            .font(.headline)
                            .foregroundStyle(.orange)

                            Button("Stop Alarm") {
                                viewModel.stopAlarm()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.orange)
                            .controlSize(.large)

                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.orange.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.9).combined(with: .opacity),
                            removal: .opacity
                        ))
                    }

                    // MARK: Sensitivity

                    VStack(alignment: .leading, spacing: 12) {

                        HStack {
                            Label("Sensitivity", systemImage: "waveform")
                                .font(.subheadline)
                                .fontWeight(.medium)

                            Spacer()

                            Text(sensitivityLabel)
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color(.systemGray5))
                                .clipShape(Capsule())
                        }

                        Slider(
                            value: Binding(
                                get: { Double(viewModel.sensitivity) },
                                set: { viewModel.onSensitivityChanged(Int($0.rounded())) }
                            ),
                            in: 0...100,
                            step: 1
                        )
                        .tint(.blue)

                        HStack {
                            Label("Quiet room", systemImage: "speaker.wave.1")
                            Spacer()
                            Label("Noisy room", systemImage: "speaker.wave.3")
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                    .padding(18)
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 18))

                    Spacer(minLength: 20)

                    // MARK: Start / Stop

                    Button(viewModel.isListening ? "Stop Listening" : "Start Listening") {
                        viewModel.toggleListening()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(viewModel.isListening ? .red : .blue)
                    .controlSize(.large)

                    Text("Works while the app is in the background and the phone is locked.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)

                }
                .padding(24)
                .animation(.easeInOut(duration: 0.25), value: viewModel.alarmActive)
            }
            .navigationTitle("Clap to Find")
        }
    }

    private var sensitivityLabel: String {
        switch viewModel.sensitivity {
        case 0..<34: return "Low"
        case 34..<67: return "Balanced"
        default: return "High"
        }
    }
}
