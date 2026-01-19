//
//  FilterTuningView.swift
//  AudiogramEQ
//
//  Manual filter adjustment panel
//

import SwiftUI

struct FilterTuningView: View {
    @Bindable var viewModel: AudiogramViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Filter Tuning")
                    .font(.headline)

                Spacer()

                Button("Reset") {
                    Task {
                        await viewModel.resetEar(viewModel.currentEar)
                    }
                }
                .buttonStyle(.link)
                .disabled(viewModel.isOptimizing)
            }
            .padding(.horizontal)
            .padding(.top, 8)

            if viewModel.currentFilters.isEmpty {
                VStack {
                    Spacer()
                    Text("Generate EQ to see filters")
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                // Header row
                HStack(spacing: 0) {
                    Toggle("", isOn: .constant(true))
                        .labelsHidden()
                        .hidden()
                        .frame(width: 24)

                    Text("Type")
                        .frame(width: 70, alignment: .leading)

                    Text("Freq (Hz)")
                        .frame(width: 70, alignment: .trailing)

                    Text("Gain (dB)")
                        .frame(width: 70, alignment: .trailing)

                    Text("Q")
                        .frame(width: 50, alignment: .trailing)

                    Spacer()
                }
                .font(.caption.bold())
                .foregroundStyle(.secondary)
                .padding(.horizontal)

                Divider()

                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(viewModel.currentFilters.sorted(by: { $0.frequency < $1.frequency })) { filter in
                            FilterRowView(
                                filter: filter,
                                onUpdate: { viewModel.updateFilter($0) }
                            )
                            .id("\(viewModel.currentEar.rawValue)-\(filter.id)")
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

struct FilterRowView: View {
    let filter: EQFilter
    let onUpdate: (EQFilter) -> Void

    @State private var isEnabled: Bool
    @State private var frequency: Double
    @State private var gain: Double
    @State private var qFactor: Double
    @FocusState private var focusedField: Field?

    enum Field {
        case frequency, gain, qFactor
    }

    init(filter: EQFilter, onUpdate: @escaping (EQFilter) -> Void) {
        self.filter = filter
        self.onUpdate = onUpdate
        _isEnabled = State(initialValue: filter.isEnabled)
        _frequency = State(initialValue: filter.frequency)
        _gain = State(initialValue: filter.gainDB)
        _qFactor = State(initialValue: filter.qFactor)
    }

    var body: some View {
        HStack(spacing: 0) {
            // Enable toggle with color indicator
            Toggle("", isOn: $isEnabled)
                .labelsHidden()
                .frame(width: 24)
                .onChange(of: isEnabled) {
                    updateFilter()
                }

            // Color indicator
            Circle()
                .fill(filter.color)
                .frame(width: 8, height: 8)
                .padding(.trailing, 4)

            // Filter type
            Text(filter.filterType.displayName)
                .font(.caption)
                .frame(width: 60, alignment: .leading)
                .foregroundStyle(isEnabled ? .primary : .secondary)

            // Frequency
            TextField("", value: $frequency, format: .number.precision(.fractionLength(0)))
                .textFieldStyle(.roundedBorder)
                .frame(width: 60)
                .multilineTextAlignment(.trailing)
                .font(.system(.caption, design: .monospaced))
                .disabled(!isEnabled)
                .focused($focusedField, equals: .frequency)
                .onSubmit { updateFilter() }

            // Gain
            TextField("", value: $gain, format: .number.precision(.fractionLength(1)))
                .textFieldStyle(.roundedBorder)
                .frame(width: 60)
                .multilineTextAlignment(.trailing)
                .font(.system(.caption, design: .monospaced))
                .disabled(!isEnabled)
                .focused($focusedField, equals: .gain)
                .onSubmit { updateFilter() }

            // Q Factor
            TextField("", value: $qFactor, format: .number.precision(.fractionLength(2)))
                .textFieldStyle(.roundedBorder)
                .frame(width: 50)
                .multilineTextAlignment(.trailing)
                .font(.system(.caption, design: .monospaced))
                .disabled(!isEnabled)
                .focused($focusedField, equals: .qFactor)
                .onSubmit { updateFilter() }

            Spacer()
        }
        .padding(.vertical, 2)
        .onChange(of: focusedField) { oldValue, newValue in
            // Update when losing focus from any field
            if oldValue != nil && newValue != oldValue {
                updateFilter()
            }
        }
    }

    private func updateFilter() {
        var updated = filter
        updated.isEnabled = isEnabled
        updated.frequency = BiquadMath.clampFrequency(frequency)
        updated.gainDB = gain
        updated.qFactor = max(QBounds.minQ(for: filter.filterType), min(QBounds.max, qFactor))
        onUpdate(updated)
    }
}

#Preview {
    FilterTuningView(viewModel: AudiogramViewModel())
        .frame(width: 320, height: 300)
}
