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
                    }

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
            }
            .navigationTitle("Clap to Find")
        }
    }
}
