//
//  AudiogramChartView.swift
//  AudiogramEQ
//
//  Clinical-style audiogram visualization
//

import SwiftUI
import Charts

struct AudiogramChartView: View {
    var viewModel: AudiogramViewModel

    private let frequencies = EarData.standardFrequencies

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Audiogram")
                .font(.headline)

            Chart {
                
                if viewModel.mode == .audiogram {
                    // Left ear - green X's
                    ForEach(leftEarPoints, id: \.frequency) { point in
                        PointMark(
                            x: .value("Frequency", log10(point.frequency)),
                            y: .value("Threshold", point.threshold * -1.0)
                        )
                        .foregroundStyle(.green)
                        .symbol {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.green)
                        }
                    }
                    
                    // Connect left ear points with lines
                    ForEach(leftEarPoints, id: \.frequency) { point in
                        LineMark(
                            x: .value("Frequency", log10(point.frequency)),
                            y: .value("Threshold", point.threshold * -1.0),
                            series: .value("Ear", "Left")
                        )
                        .foregroundStyle(.green.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                    }
                    
                    // Right ear - red O's
                    ForEach(rightEarPoints, id: \.frequency) { point in
                        PointMark(
                            x: .value("Frequency", log10(point.frequency)),
                            y: .value("Threshold", point.threshold * -1.0)
                        )
                        .foregroundStyle(.red)
                        .symbol(.circle)
                        .symbolSize(60)
                    }
                    
                    // Connect right ear points with lines
                    ForEach(rightEarPoints, id: \.frequency) { point in
                        LineMark(
                            x: .value("Frequency", log10(point.frequency)),
                            y: .value("Threshold", point.threshold * -1.0),
                            series: .value("Ear", "Right")
                        )
                        .foregroundStyle(.red.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 2]))
                    }
                }
                
                if viewModel.mode == .age {
                    // Right ear - red O's
                    ForEach(agePoints, id: \.frequency) { point in
                        PointMark(
                            x: .value("Frequency", log10(point.frequency)),
                            y: .value("Threshold", point.threshold * -1.0)
                        )
                        .foregroundStyle(.blue)
                        .symbol(.circle)
                        .symbolSize(60)
                    }
                    
                    // Connect right ear points with lines
                    ForEach(agePoints, id: \.frequency) { point in
                        LineMark(
                            x: .value("Frequency", log10(point.frequency)),
                            y: .value("Threshold", point.threshold * -1.0),
                            series: .value("Ear", "Right")
                        )
                        .foregroundStyle(.blue.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 2]))
                    }
                }
            }
            .chartYScale(domain: [-120, 10])
            // 2. Set custom labels with a stride of 10
            .chartYAxis {
                AxisMarks(values: .stride(by: 10)) { value in
                    AxisGridLine()
                    AxisTick()
                    // Convert back to positive for the label
                    if let doubleValue = value.as(Double.self) {
                        AxisValueLabel {
                            Text("\(Int(doubleValue * -1))")
                        }
                    }
                }
            }
            .chartXScale(domain: log10(100.0)...log10(12000.0))
            .chartXAxis {
                AxisMarks(values: xAxisValues) { value in
                    AxisGridLine()
                    AxisTick()
                    AxisValueLabel {
                        if let logVal = value.as(Double.self) {
                            Text(formatFrequency(pow(10, logVal)))
                            //Text(formatFrequency(logVal))
                        }
                    }
                }
            }
            .chartYAxisLabel(position: .leading) {
                Text("HEARING THRESHOLD LEVEL dB")
                    .font(.caption)
                    .rotationEffect(.degrees(180)) // Rotates title to read bottom-to-top
                    .fixedSize() // Prevents layout clipping after rotation
            }
            .chartXAxisLabel(position: .bottom) {
                Text("FREQUENCY IN HERTZ")
                    .font(.caption)
            }
            .padding(.vertical, 4)
            .frame(height: 250)

            if viewModel.mode == .audiogram{
                // Legend
                HStack(spacing: 16) {
                    HStack(spacing: 4) {
                        Image(systemName: "xmark")
                            .foregroundStyle(.green)
                        Text("Left")
                            .font(.caption)
                    }
                    HStack(spacing: 4) {
                        Circle()
                            .stroke(.red, lineWidth: 1.5)
                            .frame(width: 8, height: 8)
                        Text("Right")
                            .font(.caption)
                    }
                }
                .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Data Points

    private struct AudiogramPoint {
        let frequency: Double
        let threshold: Double
    }

    private var leftEarPoints: [AudiogramPoint] {
        let data = viewModel.leftEarData
        return zip(data.frequencies, data.thresholdsDBHL)
            .filter { $0.1 >= 0 }  // Ignore negative values
            .map { AudiogramPoint(frequency: $0.0, threshold: $0.1) }
    }

    private var rightEarPoints: [AudiogramPoint] {
        let data = viewModel.rightEarData
        return zip(data.frequencies, data.thresholdsDBHL)
            .filter { $0.1 >= 0 }  // Ignore negative values
            .map { AudiogramPoint(frequency: $0.0, threshold: $0.1) }
    }
    
    private var agePoints: [AudiogramPoint] {
        let data = viewModel.ageEarData
        return zip(data.frequencies, data.thresholdsDBHL)
            .filter { $0.1 >= 0 }  // Ignore negative values
            .map { AudiogramPoint(frequency: $0.0, threshold: $0.1) }
    }

    // MARK: - Axis Configuration
    
    private var xAxisOriValues: [Double] {
        [125, 250, 500, 1000, 2000, 4000, 6000, 8000]
    }

    private var xAxisValues: [Double] {
        xAxisOriValues.map { log10($0) }
    }

    private func formatFrequency(_ freq: Double) -> String {
        if freq >= 1000 {
            let k = freq / 1000
            if k == floor(k) {
                return "\(Int(k))k"
            } else {
                return String(format: "%.1fk", k)
            }
        }
        // find nearest original
        let closest = xAxisOriValues.min(by: { abs($0 - freq) < abs($1 - freq) })!
        return "\(Int(closest))"
    }
}

#Preview {
    AudiogramChartView(viewModel: AudiogramViewModel())
        .padding()
        .frame(width: 400, height: 300)
}
