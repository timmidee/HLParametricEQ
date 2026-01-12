//
//  SettingsView.swift
//  AudiogramEQ
//
//  Settings panel for compensation method and optimization options
//

import SwiftUI

struct SettingsView: View {
    @Bindable var viewModel: AudiogramViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Settings")
                .font(.headline)

            // Compensation method
            VStack(alignment: .leading, spacing: 4) {
                Text("Compensation Method")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Picker("Method", selection: $viewModel.audiogram.settings.compensationMethod) {
                    ForEach(CompensationMethod.allCases) { method in
                        Text(method.displayName).tag(method)
                    }
                }
                .labelsHidden()
                .onChange(of: viewModel.audiogram.settings.compensationMethod) {
                    viewModel.settingsChanged()
                }

                Text(viewModel.audiogram.settings.compensationMethod.description)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            // Max filters
            VStack(alignment: .leading, spacing: 4) {
                Text("Maximum Filters: \(viewModel.audiogram.settings.maxFilters)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Slider(
                    value: Binding(
                        get: { Double(viewModel.audiogram.settings.maxFilters) },
                        set: {
                            viewModel.audiogram.settings.maxFilters = Int($0)
                            viewModel.settingsChanged()
                        }
                    ),
                    in: 4...16,
                    step: 1
                )

                Text("More filters = more precise, but harder to enter in Roon")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            // Strategy
            VStack(alignment: .leading, spacing: 4) {
                Text("Reduction Strategy")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Picker("Strategy", selection: $viewModel.audiogram.settings.strategy) {
                    ForEach(FilterReductionStrategy.allCases) { strategy in
                        Text(strategy.displayName).tag(strategy)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: viewModel.audiogram.settings.strategy) {
                    viewModel.settingsChanged()
                }

                Text(viewModel.audiogram.settings.strategy.description)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            // Frequency ratios (collapsible)
            if viewModel.audiogram.settings.compensationMethod == .frequencyAware {
                FrequencyRatiosView(
                    ratios: $viewModel.audiogram.settings.frequencyRatios,
                    onChanged: { viewModel.settingsChanged() }
                )
            }
        }
    }
}

struct FrequencyRatiosView: View {
    @Binding var ratios: FrequencyRatios
    let onChanged: () -> Void
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup("Frequency Ratios", isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 8) {
                RatioRow(label: "Low (<\(Int(ratios.lowFreqHz)) Hz)", value: $ratios.lowRatio, onChanged: onChanged)
                RatioRow(label: "Mid (\(Int(ratios.lowFreqHz))-\(Int(ratios.midFreqHz)) Hz)", value: $ratios.midRatio, onChanged: onChanged)
                RatioRow(label: "Presence (\(Int(ratios.midFreqHz))-\(Int(ratios.presenceFreqHz)) Hz)", value: $ratios.presenceRatio, onChanged: onChanged)
                RatioRow(label: "High (>\(Int(ratios.presenceFreqHz)) Hz)", value: $ratios.highRatio, onChanged: onChanged)

                Button("Reset to Defaults") {
                    ratios = .default
                    onChanged()
                }
                .buttonStyle(.link)
                .font(.caption)
            }
            .padding(.top, 4)
        }
    }
}

struct RatioRow: View {
    let label: String
    @Binding var value: Double
    let onChanged: () -> Void

    var body: some View {
        HStack {
            Text(label)
                .font(.caption)
                .frame(width: 150, alignment: .leading)

            Slider(value: $value, in: 0.2...0.7)
                .frame(width: 100)
                .onChange(of: value) { onChanged() }

            Text("\(Int(value * 100))%")
                .font(.caption.monospacedDigit())
                .frame(width: 40, alignment: .trailing)
        }
    }
}

#Preview {
    SettingsView(viewModel: AudiogramViewModel())
        .padding()
        .frame(width: 350)
}
