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

                Divider()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Audiogram (dB HL)")
                            .font(.headline)

                        Text("Enter your hearing loss values. 0 = normal hearing, higher = more loss, -1 = no value.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Divider()
                        
                        HStack{
                            Text("Left")
                            Image(systemName: "ear").scaleEffect(x: -1, y: 1)
                        }
                        AudiogramInputView(viewModel: viewModel, side: .left)
                        
                        HStack{
                            Spacer()
                            // Max filters
                            VStack(alignment: .leading, spacing: 4) {

                                Picker("# filters", selection:
                                    Binding(
                                        get: { viewModel.audiogram.settings.maxFiltersLeft },
                                        set: {
                                            viewModel.audiogram.settings.maxFiltersLeft = $0
                                            viewModel.settingsChanged()
                                        }
                                    )
                                ){
                                    ForEach(Int(2)...Int(16), id: \.self){
                                        Text("\($0)")
                                    }
                                }
                                .pickerStyle(.menu)
                            }
                            Button {
                                Task {
                                    await viewModel.generateLeftEar()
                                    viewModel.currentEar = .left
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
                        }
                        
                        Divider()
                        
                        HStack{
                            Text("Right")
                            Image(systemName: "ear")
                        }
                        AudiogramInputView(viewModel: viewModel, side: .right)
                        HStack{
                            Spacer()
                            // Max filters
                            VStack(alignment: .leading, spacing: 4) {

                                Picker("# filters", selection:
                                    Binding(
                                        get: { viewModel.audiogram.settings.maxFiltersRight },
                                        set: {
                                            viewModel.audiogram.settings.maxFiltersRight = $0
                                            viewModel.settingsChanged()
                                        }
                                    )
                                ){
                                    ForEach(Int(2)...Int(16), id: \.self){
                                        Text("\($0)")
                                    }
                                }
                                .pickerStyle(.menu)
                            }
                            
                            Button {
                                Task {
                                    await viewModel.generateRightEar()
                                    viewModel.currentEar = .right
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
                        }
                        Divider()
                        SettingsView(viewModel: viewModel)

                        Divider()
                        AudiogramChartView(viewModel: viewModel)
                    }
                    .padding()
                }

                Divider()

//                if viewModel.hasResults {
//                    Button {
//                        viewModel.copyToClipboard()
//                    } label: {
//                        Image(systemName: "doc.on.doc")
//                        Text("Copy")
//                    }
//                }

            }
            .frame(minWidth: 490, idealWidth: 500, maxWidth: 600)

            // Right panel: Chart and Results
            VStack(spacing: 0) {
                HStack{
                    // Ear selector
                    Picker("Ear", selection: $viewModel.currentEar) {
                        ForEach(Ear.allCases) { ear in
                            Text(ear.displayName).tag(ear)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding()
                    Spacer()
                }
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
