//
//  EQChartView.swift
//  AudiogramEQ
//
//  EQ frequency response visualization using Swift Charts
//

import SwiftUI
import Charts
import Foundation

// Helper for unambiguous log10
private func log10d(_ x: Double) -> Double {
    Foundation.log10(x)
}

// Data point for chart
struct ChartPoint: Identifiable {
    let id = UUID()
    let logFreq: Double
    let gain: Double
    let series: String
}

struct EQChartView: View {
    var viewModel: AudiogramViewModel

    // Evaluation frequencies (log-spaced)
    private let evalFrequencies = BiquadMath.logSpace(start: 20, end: 22000, count: 200)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerView
            chartView
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var headerView: some View {
        HStack {
            Text("\(viewModel.currentEar.displayName) Ear - EQ Response")
                .font(.headline)

            Spacer()

            if let error = viewModel.currentResult?.recalculatedError {
                Text("RMSE: \(error, specifier: "%.2f") dB")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private var chartView: some View {
        Chart {
            // Zero reference line
            RuleMark(y: .value("Zero", 0))
                .foregroundStyle(.gray.opacity(0.5))
                .lineStyle(StrokeStyle(dash: [5, 5]))

            // Target points
            ForEach(targetPointsData) { point in
                PointMark(
                    x: .value("Frequency", point.logFreq),
                    y: .value("Gain", point.gain)
                )
                .foregroundStyle(.red)
                .symbolSize(80)
            }

            // Combined response line
            ForEach(combinedLineData) { point in
                LineMark(
                    x: .value("Frequency", point.logFreq),
                    y: .value("Gain", point.gain),
                    series: .value("Series", point.series)
                )
                .foregroundStyle(.blue)
                .lineStyle(StrokeStyle(lineWidth: 2.5))
            }
        }
        .chartXScale(domain: log10d(20)...log10d(22000))
        .chartYScale(domain: yAxisDomain)
        .chartXAxis {
            AxisMarks(values: xAxisValues) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel {
                    if let logVal = value.as(Double.self) {
                        Text(formatFrequency(pow(10, logVal)))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel {
                    if let db = value.as(Double.self) {
                        Text("\(Int(db)) dB")
                    }
                }
            }
        }
        .padding()
    }

    // MARK: - Chart Data

    private var targetPointsData: [ChartPoint] {
        // Always show current target based on live compensation calculation
        let earData = viewModel.currentEarData
        let boosts = viewModel.currentBoosts

        // Filter out negative gains (negative = "no data for this frequency")
        return zip(earData.frequencies, boosts)
            .filter { $0.1 >= 0 }
            .map { ChartPoint(logFreq: log10d($0.0), gain: $0.1, series: "target") }
    }

    private var combinedLineData: [ChartPoint] {
        guard let result = viewModel.currentResult else { return [] }
        let response = result.combinedResponse(at: evalFrequencies)
        return zip(evalFrequencies, response).map {
            ChartPoint(logFreq: log10d($0), gain: $1, series: "combined")
        }
    }

    // MARK: - Axis Configuration

    private var xAxisValues: [Double] {
        [20, 50, 100, 200, 500, 1000, 2000, 5000, 10000, 20000].map { log10d($0) }
    }

    private var yAxisDomain: ClosedRange<Double> {
        // Use live compensation values (filter out negative = "no data")
        let maxTarget = viewModel.currentBoosts.filter { $0 >= 0 }.max() ?? 0
        let maxResponse = viewModel.currentResult?.peakGain ?? 0

        let upperBound = max(maxTarget, maxResponse) + 3
        return -2...max(15, upperBound)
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
        return "\(Int(freq))"
    }
}

#Preview {
    let vm = AudiogramViewModel()
    return EQChartView(viewModel: vm)
        .frame(width: 600, height: 350)
}
