//
//  EQFilter.swift
//  AudiogramEQ
//
//  EQ filter model for parametric equalizer settings
//

import Foundation
import SwiftUI

/// Q factor bounds for different filter types
enum QBounds {
    static let bellMin: Double = 0.5
    static let shelfMin: Double = 0.1
    static let max: Double = 5.0

    /// Get minimum Q for a filter type
    static func minQ(for filterType: FilterType) -> Double {
        filterType == .bell ? bellMin : shelfMin
    }
}

/// A single parametric EQ filter
struct EQFilter: Identifiable, Codable, Equatable {
    let id: UUID
    var filterType: FilterType
    var frequency: Double       // Hz (20-22000)
    var gainDB: Double          // dB (-25 to +25)
    var qFactor: Double         // Q (shelfMin-max for shelves, bellMin-max for bells)
    var isEnabled: Bool
    var colorIndex: Int         // For consistent chart colors

    init(
        id: UUID = UUID(),
        filterType: FilterType,
        frequency: Double,
        gainDB: Double,
        qFactor: Double = 1.0,
        isEnabled: Bool = true,
        colorIndex: Int = 0
    ) {
        self.id = id
        self.filterType = filterType
        self.frequency = BiquadMath.clampFrequency(frequency)
        self.gainDB = gainDB
        self.qFactor = max(QBounds.minQ(for: filterType), min(QBounds.max, qFactor))
        self.isEnabled = isEnabled
        self.colorIndex = colorIndex
    }

    /// Calculate biquad coefficients for this filter
    func coefficients(sampleRate: Double = BiquadMath.defaultSampleRate) -> BiquadCoefficients {
        BiquadMath.calculateCoefficients(
            filterType: filterType,
            frequency: frequency,
            gainDB: gainDB,
            qFactor: qFactor,
            sampleRate: sampleRate
        )
    }

    /// Calculate frequency response for this filter
    func response(
        at frequencies: [Double],
        sampleRate: Double = BiquadMath.defaultSampleRate
    ) -> [Double] {
        guard isEnabled else {
            return Array(repeating: 0, count: frequencies.count)
        }
        return BiquadMath.filterResponse(
            filterType: filterType,
            frequency: frequency,
            gainDB: gainDB,
            qFactor: qFactor,
            evalFrequencies: frequencies,
            sampleRate: sampleRate
        )
    }

    /// Get the color for this filter based on colorIndex
    var color: Color {
        Self.filterColors[colorIndex % Self.filterColors.count]
    }

    static let filterColors: [Color] = [
        .red, .green, .blue, .orange, .purple, .cyan, .pink, .yellow,
        .mint, .indigo, .brown, .teal
    ]
}

/// Result of EQ optimization for one channel
struct EQResult: Equatable, Codable {
    var filters: [EQFilter]
    var error: Double           // Optimization error (RMSE)
    var targetFrequencies: [Double]
    var targetGains: [Double]

    /// Calculate combined frequency response from all enabled filters
    func combinedResponse(
        at frequencies: [Double],
        sampleRate: Double = BiquadMath.defaultSampleRate
    ) -> [Double] {
        var total = Array(repeating: 0.0, count: frequencies.count)

        for filter in filters where filter.isEnabled {
            let response = filter.response(at: frequencies, sampleRate: sampleRate)
            for i in 0..<total.count {
                total[i] += response[i]
            }
        }

        return total
    }

    /// Calculate peak gain (for headroom calculation)
    var peakGain: Double {
        let frequencies = BiquadMath.logSpace(start: 20, end: 22000, count: 500)
        let response = combinedResponse(at: frequencies)
        return response.max() ?? 0
    }

    /// Recalculate RMSE based on current filter settings vs target
    /// Uses same evaluation as optimizer (500 log-spaced points with interpolated target)
    var recalculatedError: Double {
        guard !targetFrequencies.isEmpty else { return error }
        let response = combinedResponse(at: EQErrorCalculator.evalFrequencies)
        return EQErrorCalculator.calculateRMSE(
            filterResponse: response,
            targetFrequencies: targetFrequencies,
            targetGains: targetGains
        )
    }

    /// Get filters sorted by frequency
    var sortedFilters: [EQFilter] {
        filters.sorted { $0.frequency < $1.frequency }
    }

    /// Create a copy with new filter UUIDs (for independent left/right channels)
    func copyWithNewIDs() -> EQResult {
        let newFilters = filters.map { filter in
            EQFilter(
                id: UUID(),
                filterType: filter.filterType,
                frequency: filter.frequency,
                gainDB: filter.gainDB,
                qFactor: filter.qFactor,
                isEnabled: filter.isEnabled,
                colorIndex: filter.colorIndex
            )
        }
        return EQResult(
            filters: newFilters,
            error: error,
            targetFrequencies: targetFrequencies,
            targetGains: targetGains
        )
    }
}

/// Helper to calculate combined response from multiple filters
struct EQResponseCalculator {
    let filters: [EQFilter]
    let sampleRate: Double

    init(filters: [EQFilter], sampleRate: Double = BiquadMath.defaultSampleRate) {
        self.filters = filters
        self.sampleRate = sampleRate
    }

    /// Calculate combined response at given frequencies
    func combinedResponse(at frequencies: [Double]) -> [Double] {
        var total = Array(repeating: 0.0, count: frequencies.count)

        for filter in filters where filter.isEnabled {
            let response = filter.response(at: frequencies, sampleRate: sampleRate)
            for i in 0..<total.count {
                total[i] += response[i]
            }
        }

        return total
    }

    /// Calculate peak gain across frequency range
    var peakGain: Double {
        let frequencies = BiquadMath.logSpace(start: 20, end: 22000, count: 500)
        let response = combinedResponse(at: frequencies)
        return response.max() ?? 0
    }
}

/// Shared error calculation - used by both optimizer and UI
enum EQErrorCalculator {
    /// Standard evaluation frequencies (500 log-spaced points)
    static let evalFrequencies = BiquadMath.logSpace(start: 20, end: 22000, count: 500)

    /// Calculate RMSE between filter response and target
    /// Uses same interpolation as optimizer: 20Hz anchor, midpoints, 22kHz anchor
    static func calculateRMSE(
        filterResponse: [Double],
        targetFrequencies: [Double],
        targetGains: [Double]
    ) -> Double {
        let targetResponse = buildInterpolatedTarget(
            targetFrequencies: targetFrequencies,
            targetGains: targetGains
        )
        guard filterResponse.count == targetResponse.count else { return Double.infinity }
        let squaredErrors = zip(filterResponse, targetResponse).map { ($0 - $1) * ($0 - $1) }
        return sqrt(squaredErrors.reduce(0, +) / Double(squaredErrors.count))
    }

    /// Build interpolated target curve at evalFrequencies
    /// Includes 20Hz anchor, midpoints between audiogram points, and 22kHz anchor
    static func buildInterpolatedTarget(
        targetFrequencies: [Double],
        targetGains: [Double]
    ) -> [Double] {
        // Build fitting targets with anchor points at 20Hz and 22kHz
        var fitFrequencies: [Double] = [20]
        var fitGains: [Double] = [targetGains.first ?? 0]

        // Add all audiogram points with interpolated midpoints between them
        for i in 0..<targetFrequencies.count {
            fitFrequencies.append(targetFrequencies[i])
            fitGains.append(targetGains[i])

            // Add midpoint between this and next audiogram point (geometric mean in freq)
            if i < targetFrequencies.count - 1 {
                let midFreq = sqrt(targetFrequencies[i] * targetFrequencies[i + 1])
                let midGain = (targetGains[i] + targetGains[i + 1]) / 2.0
                fitFrequencies.append(midFreq)
                fitGains.append(midGain)
            }
        }

        // Add 22kHz anchor
        fitFrequencies.append(22000)
        fitGains.append(targetGains.last ?? 0)

        // Interpolate to evalFrequencies
        return evalFrequencies.map { freq in
            linearInterpolate(x: freq, xValues: fitFrequencies, yValues: fitGains)
        }
    }

    /// Linear interpolation helper
    private static func linearInterpolate(x: Double, xValues: [Double], yValues: [Double]) -> Double {
        guard !xValues.isEmpty else { return 0 }
        if x <= xValues.first! { return yValues.first! }
        if x >= xValues.last! { return yValues.last! }

        for i in 0..<(xValues.count - 1) {
            if x >= xValues[i] && x <= xValues[i + 1] {
                let t = (x - xValues[i]) / (xValues[i + 1] - xValues[i])
                return yValues[i] + t * (yValues[i + 1] - yValues[i])
            }
        }

        return yValues.last!
    }
}
