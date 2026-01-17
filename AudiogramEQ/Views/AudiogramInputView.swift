//
//  AudiogramInputView.swift
//  AudiogramEQ
//
//  Grid input for audiogram threshold data
//

import SwiftUI

struct AudiogramInputView: View {
    @Bindable var viewModel: AudiogramViewModel
    var side: Ear

    private let frequencies = EarData.standardFrequencies
    private let frequencyLabels = ["125", "250", "500", "750", "1k", "1.5k", "2k", "3k", "4k", "6k", "8k"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {

            // Frequency headers
            HStack(spacing: 4) {
                Text("Hz")
                    .frame(width: 30, alignment: .leading)
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                ForEach(frequencyLabels.indices, id: \.self) { index in
                    Text(frequencyLabels[index])
                        .frame(width: 32)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            // Threshold inputs
            HStack(spacing: 4) {
                Text("dB")
                    .frame(width: 30, alignment: .leading)
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                ForEach(frequencies.indices, id: \.self) { index in
                    ThresholdField(
                        value: thresholdBinding(at: index, side: side),
                        frequency: frequencies[index]
                    )
                }
            }

            // Quick actions
            HStack {
                Button("Clear All") {
                    clearAllThresholds(side: side)
                }
                .buttonStyle(.link)
                .font(.caption)

                Spacer()

            }
        }
    }

    private func thresholdBinding(at index: Int, side: Ear) -> Binding<Double> {
        Binding(
            get: {
                let data = side == .left ? viewModel.leftEarData : viewModel.rightEarData
                guard index < data.thresholdsDBHL.count else { return 0 }
                return data.thresholdsDBHL[index]
            },
            set: { newValue in
                viewModel.updateThreshold(at: index, value: newValue, side: side)
            }
        )
    }

    private func clearAllThresholds(side: Ear) {
        for index in frequencies.indices {
            viewModel.updateThreshold(at: index, value: 0, side: side)
        }
    }

    private func copyLeftToRight() {
        viewModel.copyLeftToRight()
    }
    
    private func copyRightToLeft() {
        viewModel.copyLeftToRight()
    }
}

struct ThresholdField: View {
    @Binding var value: Double
    let frequency: Double

    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("", value: $value, format: .number.precision(.fractionLength(0)))
            .textFieldStyle(.roundedBorder)
            .frame(width: 32)
            .multilineTextAlignment(.center)
            .font(.system(.body, design: .monospaced))
            .focused($isFocused)
            .onSubmit {
                // Clamp value to reasonable range
                value = max(0, min(120, value))
            }
    }
}

#Preview {
    AudiogramInputView(viewModel: AudiogramViewModel(), side: .left)
        .padding()
        .frame(width: 400)
}
