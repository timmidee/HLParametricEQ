//
//  ContentView.swift
//  AudiogramEQ
//
//  Main application layout
//

import SwiftUI

struct ContentView: View {
    @State private var viewModel = AudiogramViewModel()

    var body: some View {
        HSplitView {
            // Left panel: Input and Settings
            VStack(spacing: 0) {
                // Ear selector
                Picker("Ear", selection: $viewModel.currentEar) {
                    ForEach(Ear.allCases) { ear in
                        Text(ear.displayName).tag(ear)
                    }
                }
                .pickerStyle(.segmented)
                .padding()

                Divider()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        AudiogramInputView(viewModel: viewModel)
                        Divider()
                        SettingsView(viewModel: viewModel)
                    }
                    .padding()
                }

                Divider()

                // Generate button
                HStack {
                    Button {
                        Task {
                            await viewModel.generateBothEars()
                        }
                    } label: {
                        if viewModel.isOptimizing {
                            ProgressView()
                                .controlSize(.small)
                                .padding(.trailing, 4)
                            Text("Optimizing...")
                        } else {
                            Image(systemName: "waveform.badge.plus")
                            Text("Generate EQ")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.isOptimizing)

                    Spacer()

                    if viewModel.hasResults {
                        Button {
                            viewModel.copyToClipboard()
                        } label: {
                            Image(systemName: "doc.on.doc")
                            Text("Copy")
                        }
                    }
                }
                .padding()
            }
            .frame(minWidth: 320, idealWidth: 380, maxWidth: 450)

            // Right panel: Chart and Results
            VStack(spacing: 0) {
                // Always show chart (target dots appear even without EQ results)
                EQChartView(viewModel: viewModel)
                    .frame(minHeight: 300)

                Divider()

                if viewModel.hasResults {
                    // Show filter tuning and output when EQ is generated
                    HSplitView {
                        FilterTuningView(viewModel: viewModel)
                            .frame(minWidth: 300)

                        OutputView(viewModel: viewModel)
                            .frame(minWidth: 280)
                    }
                } else {
                    // Empty state message
                    VStack(spacing: 16) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 48))
                            .foregroundStyle(.secondary)

                        Text("Click Generate EQ to calculate filters")
                            .font(.headline)
                            .foregroundStyle(.secondary)

                        Text("The red dots show your target compensation curve")
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(minWidth: 500)
        }
        .frame(minWidth: 900, minHeight: 600)
    }
}

#Preview {
    ContentView()
}
