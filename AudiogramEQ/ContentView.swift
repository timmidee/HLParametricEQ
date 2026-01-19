//
//  ContentView.swift
//  AudiogramEQ
//
//  Main application layout
//

import SwiftUI

struct ContentView: View {
    @State private var viewModel = AudiogramViewModel()
    @State private var dummyString: String = "Single curve, both ears"

    var body: some View {
        HSplitView {
            // Left panel: Input and Settings
            
            
            
            VStack(spacing: 0) {
                
                Picker("Mode", selection: $viewModel.mode){
                    ForEach(Modes.allCases, id:\.self){
                        Text($0.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .padding()
                
                Divider()
                
                ScrollView {
                    
                    switch viewModel.mode {
                    case .audiogram:
                        AudiogramMenu(viewModel: viewModel)
                    case .age:
                        AgeCurveMenu(viewModel: viewModel)
                    }
                    
                    Divider()
                    SettingsView(viewModel: viewModel)
                    
                }
                .padding(20)
                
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
                
                switch viewModel.mode {
                case .audiogram:
                    HStack{
                        Picker("Ear", selection: $viewModel.currentEar) {
                            Text(Ear.left.displayName).tag(Ear.left)
                            Text(Ear.right.displayName).tag(Ear.right)
                        }
                        .pickerStyle(.segmented)
                        .padding()
                        Spacer()
                    }
                case .age:
                    HStack{
                        Picker("Ear", selection: $dummyString) {
                            Text(dummyString).tag(dummyString)
                        }
                        .pickerStyle(.segmented)
                        .padding()
                        Spacer()
                    }
                }
                
                // Always show chart (target dots appear even without EQ results)
                EQChartView(viewModel: viewModel)
                    .frame(minHeight: 300)

                // Progress bar during optimization
                OptimizationProgressView(viewModel: viewModel)
                    .disabled(!viewModel.isOptimizing)
                    .tint(.secondary )

                Divider()

                if viewModel.hasResults {
                    // Show filter tuning and output when EQ is generated
                    HSplitView {
                        FilterTuningView(viewModel: viewModel)
                            .frame(minWidth: 300)
                            .disabled(viewModel.isOptimizing)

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

struct AgeCurveMenu: View {
    @Bindable var viewModel: AudiogramViewModel
    
    var body: some View {
        
        VStack(alignment: .leading, spacing: 16){
            
            Text("Average hearing loss curves per age")
                .font(.headline)
            
            Text("Enter your age to calculate average hearing loss values")
                .font(.caption)
                .foregroundStyle(.secondary)
            
            Divider()
            
            HStack{
                Picker("Age", selection: $viewModel.userAge) {
                    ForEach(20...80, id: \.self) {
                        Text("\($0)")
                    }
                }
                .pickerStyle(.menu)
                
                Picker("Gender", selection: $viewModel.userGender){
                    ForEach(Gender.allCases, id: \.self){ gender in
                        Text(gender.rawValue)
                    }
                }
                .pickerStyle(.menu)
                Spacer()
                
                Picker("# filters", selection:
                        Binding(
                            get: { viewModel.audiogram.settings.maxFiltersAge },
                            set: {
                                viewModel.audiogram.settings.maxFiltersAge = $0
                                viewModel.settingsChanged()
                            }
                        )
                ){
                    ForEach(Int(2)...Int(16), id: \.self){
                        Text("\($0)")
                    }
                }
                .pickerStyle(.menu)
                // Generate button
                Button {
                    Task {
                        viewModel.currentEar = .stereo
                        await viewModel.generateAgeCurve()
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
            
            Spacer()
            
            AudiogramChartView(viewModel: viewModel)
        }
        
    }
}


struct AudiogramMenu: View {
    
    @Bindable var viewModel: AudiogramViewModel
    
    var body: some View {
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
                // Generate button
                Button {
                    Task {
                        viewModel.currentEar = .left
                        await viewModel.generateLeftEar()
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
                // generate button
                Button {
                    Task {
                        viewModel.currentEar = .right
                        await viewModel.generateRightEar()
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
            AudiogramChartView(viewModel: viewModel)
        }
    }
}

#Preview {
    ContentView()
}
