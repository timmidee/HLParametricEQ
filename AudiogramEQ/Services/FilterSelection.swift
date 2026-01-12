//
//  FilterSelection.swift
//  AudiogramEQ
//
//  Smart filter selection and reduction strategies
//

import Foundation

/// Filter assignment during selection process
struct FilterAssignment {
    let frequency: Double
    let gain: Double
    let filterType: FilterType
}

/// Smart filter selection with count control
enum FilterSelection {

    // Safe zones for different filter types
    static let bellSafeLow: Double = 80       // Below this, prefer low shelf
    static let bellSafeHigh: Double = 16000   // Above this, prefer high shelf
    static let shelfTransitionLow: Double = 60    // Force low shelf below this
    static let shelfTransitionHigh: Double = 18000 // Force high shelf above this

    /// Select and reduce filters based on strategy
    /// - Parameters:
    ///   - frequencies: Target frequencies in Hz
    ///   - gains: Target gains in dB
    ///   - maxFilters: Maximum number of filters to use
    ///   - strategy: Reduction strategy
    /// - Returns: Tuple of (bell filters, shelf filters)
    static func selectFilters(
        frequencies: [Double],
        gains: [Double],
        maxFilters: Int,
        strategy: FilterReductionStrategy
    ) -> (bells: [(freq: Double, gain: Double, q: Double)],
          shelves: [(freq: Double, gain: Double, q: Double, type: String)]) {

        // First pass: basic filter type assignment
        var preliminaryAssignments: [FilterAssignment] = []

        for (freq, gain) in zip(frequencies, gains) {
            let filterType: FilterType
            if freq <= shelfTransitionLow {
                filterType = .lowShelf
            } else if freq >= shelfTransitionHigh {
                filterType = .highShelf
            } else if freq < bellSafeLow {
                filterType = .lowShelf
            } else if freq > bellSafeHigh {
                filterType = .highShelf
            } else {
                filterType = .bell
            }
            preliminaryAssignments.append(FilterAssignment(
                frequency: freq, gain: gain, filterType: filterType))
        }

        // Apply reduction strategy
        let reducedAssignments: [FilterAssignment]
        switch strategy {
        case .priority:
            reducedAssignments = reduceByPriority(preliminaryAssignments, maxFilters: maxFilters)
        case .merge:
            reducedAssignments = reduceByMerging(preliminaryAssignments, maxFilters: maxFilters)
        case .smooth:
            reducedAssignments = reduceBySmoothing(preliminaryAssignments, maxFilters: maxFilters)
        }

        // Convert to final format
        var bells: [(freq: Double, gain: Double, q: Double)] = []
        var shelves: [(freq: Double, gain: Double, q: Double, type: String)] = []

        var hasLowShelf = false
        var hasHighShelf = false

        for assignment in reducedAssignments {
            switch assignment.filterType {
            case .bell:
                bells.append((assignment.frequency, assignment.gain, 1.0))

            case .lowShelf:
                if !hasLowShelf {
                    shelves.append((assignment.frequency, assignment.gain, 0.7, "low"))
                    hasLowShelf = true
                } else {
                    // Merge with existing - update to use lower freq and max gain
                    if let idx = shelves.firstIndex(where: { $0.type == "low" }) {
                        let existing = shelves[idx]
                        shelves[idx] = (
                            min(existing.freq, assignment.frequency),
                            max(existing.gain, assignment.gain),
                            0.7,
                            "low"
                        )
                    }
                }

            case .highShelf:
                if !hasHighShelf {
                    shelves.append((assignment.frequency, assignment.gain, 0.7, "high"))
                    hasHighShelf = true
                } else {
                    // Merge with existing - update to use higher freq and max gain
                    if let idx = shelves.firstIndex(where: { $0.type == "high" }) {
                        let existing = shelves[idx]
                        shelves[idx] = (
                            max(existing.freq, assignment.frequency),
                            max(existing.gain, assignment.gain),
                            0.7,
                            "high"
                        )
                    }
                }
            }
        }

        return (bells, shelves)
    }

    // MARK: - Reduction Strategies

    /// Keep the most important frequencies based on gain magnitude
    private static func reduceByPriority(
        _ assignments: [FilterAssignment],
        maxFilters: Int
    ) -> [FilterAssignment] {
        guard !assignments.isEmpty else { return [] }

        // Sort by frequency to find edges
        let byFreq = assignments.sorted { $0.frequency < $1.frequency }
        let lowestFreq = byFreq.first!.frequency
        let highestFreq = byFreq.last!.frequency

        // Always include edge shelves
        var result: [FilterAssignment] = []
        result.append(FilterAssignment(
            frequency: lowestFreq,
            gain: byFreq.first!.gain,
            filterType: .lowShelf
        ))
        result.append(FilterAssignment(
            frequency: highestFreq,
            gain: byFreq.last!.gain,
            filterType: .highShelf
        ))

        // Sort remaining by gain magnitude (highest corrections first)
        let middleAssignments = assignments.filter {
            $0.frequency != lowestFreq && $0.frequency != highestFreq
        }
        let sortedByGain = middleAssignments.sorted { abs($0.gain) > abs($1.gain) }

        // Keep top priority bells (reserve 2 for shelves)
        let availableBells = maxFilters - 2
        for assignment in sortedByGain.prefix(availableBells) {
            result.append(FilterAssignment(
                frequency: assignment.frequency,
                gain: assignment.gain,
                filterType: .bell
            ))
        }

        return result
    }

    /// Merge nearby frequencies
    private static func reduceByMerging(
        _ assignments: [FilterAssignment],
        maxFilters: Int
    ) -> [FilterAssignment] {
        guard !assignments.isEmpty else { return [] }

        // Sort by frequency to find edges
        let byFreq = assignments.sorted { $0.frequency < $1.frequency }
        let lowestFreq = byFreq.first!.frequency
        let highestFreq = byFreq.last!.frequency

        // Always include edge shelves
        var result: [FilterAssignment] = []
        result.append(FilterAssignment(
            frequency: lowestFreq,
            gain: byFreq.first!.gain,
            filterType: .lowShelf
        ))
        result.append(FilterAssignment(
            frequency: highestFreq,
            gain: byFreq.last!.gain,
            filterType: .highShelf
        ))

        // Get middle frequencies (excluding edges)
        let middle = byFreq.filter { $0.frequency != lowestFreq && $0.frequency != highestFreq }

        if middle.isEmpty {
            return result
        }

        // Merge middle frequencies into available bell slots
        let availableBells = maxFilters - 2

        if middle.count <= availableBells {
            // No merging needed
            for m in middle {
                result.append(FilterAssignment(
                    frequency: m.frequency,
                    gain: m.gain,
                    filterType: .bell
                ))
            }
        } else {
            // Group and average
            let groupSize = (middle.count + availableBells - 1) / availableBells
            var index = 0
            while index < middle.count {
                let group = Array(middle[index..<min(index + groupSize, middle.count)])
                let avgFreq = group.map(\.frequency).reduce(0, +) / Double(group.count)
                let avgGain = group.map(\.gain).reduce(0, +) / Double(group.count)
                result.append(FilterAssignment(
                    frequency: avgFreq,
                    gain: avgGain,
                    filterType: .bell
                ))
                index += groupSize
            }
        }

        return result
    }

    /// Fit smooth curve and sample key points
    private static func reduceBySmoothing(
        _ assignments: [FilterAssignment],
        maxFilters: Int
    ) -> [FilterAssignment] {
        guard !assignments.isEmpty else { return [] }

        // Sort by frequency
        let byFreq = assignments.sorted { $0.frequency < $1.frequency }
        let frequencies = byFreq.map(\.frequency)
        let gains = byFreq.map(\.gain)

        // Always use shelves at edges
        let nTotal = min(maxFilters, assignments.count)
        let nBellFilters = max(1, nTotal - 2)

        var result: [FilterAssignment] = []

        // Low shelf at lowest data frequency
        result.append(FilterAssignment(
            frequency: frequencies.first!,
            gain: gains.first!,
            filterType: .lowShelf
        ))

        // Bell filters cover middle range
        if frequencies.count > 2 {
            let bellRangeLow = frequencies[1]
            let bellRangeHigh = frequencies[frequencies.count - 2]

            // Linear interpolation for smoothing (simplified from scipy spline)
            let logFreqs = frequencies.map { log10($0) }
            let bellLogFreqs = linSpace(
                start: log10(bellRangeLow),
                end: log10(bellRangeHigh),
                count: nBellFilters
            )

            for logF in bellLogFreqs {
                let freq = pow(10, logF)
                let gain = interpolate(x: logF, xValues: logFreqs, yValues: gains)
                result.append(FilterAssignment(
                    frequency: freq,
                    gain: gain,
                    filterType: .bell
                ))
            }
        } else if frequencies.count == 2 {
            // Only 2 data points - single bell at geometric mean
            let midFreq = sqrt(frequencies[0] * frequencies[1])
            let midGain = (gains[0] + gains[1]) / 2
            result.append(FilterAssignment(
                frequency: midFreq,
                gain: midGain,
                filterType: .bell
            ))
        }

        // High shelf at highest data frequency
        result.append(FilterAssignment(
            frequency: frequencies.last!,
            gain: gains.last!,
            filterType: .highShelf
        ))

        return result
    }

    // MARK: - Helper Functions

    /// Generate linearly-spaced values
    private static func linSpace(start: Double, end: Double, count: Int) -> [Double] {
        guard count > 1 else { return [start] }
        let step = (end - start) / Double(count - 1)
        return (0..<count).map { start + Double($0) * step }
    }

    /// Linear interpolation
    private static func interpolate(x: Double, xValues: [Double], yValues: [Double]) -> Double {
        guard xValues.count == yValues.count, !xValues.isEmpty else { return 0 }

        // Find bracketing indices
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
