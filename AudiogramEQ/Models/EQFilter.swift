//
//  EQFilter.swift
//  AudiogramEQ
//
//  EQ filter model for parametric equalizer settings
//

import Foundation
import SwiftUI

/// A single parametric EQ filter
struct EQFilter: Identifiable, Codable, Equatable {
    let id: UUID
    var filterType: FilterType
    var frequency: Double       // Hz (20-22000)
    var gainDB: Double          // dB (-25 to +25)
    var qFactor: Double         // Q (0.5-5.0)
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
        self.qFactor = max(0.5, min(5.0, qFactor))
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
