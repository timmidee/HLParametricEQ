//
//  CompensationCalculator.swift
//  AudiogramEQ
//
//  Calculate EQ boost from hearing loss using various compensation methods
//

import Foundation

/// Calculate EQ boost from hearing loss values
enum CompensationCalculator {

    /// Calculate compensation boosts for given hearing loss values
    /// - Parameters:
    ///   - frequencies: Array of frequencies in Hz
    ///   - losses: Array of hearing loss values in dB HL
    ///   - method: Compensation method to use
    ///   - ratios: Custom frequency ratios (for frequencyAware method)
    /// - Returns: Array of boost values in dB
    static func calculate(
        frequencies: [Double],
        losses: [Double],
        method: CompensationMethod,
        ratios: FrequencyRatios = .default
    ) -> [Double] {
        precondition(frequencies.count == losses.count,
                     "Frequencies and losses must have same length")

        switch method {
        case .halfGain:
            // 50% of loss at all frequencies (Lybarger rule)
            return losses.map { $0 * 0.5 }

        case .thirdGain:
            // 33% of loss at all frequencies (Libby rule)
            return losses.map { $0 * 0.33 }

        case .frequencyAware:
            // Frequency-dependent ratios based on NAL-R principles
            return zip(frequencies, losses).map { freq, loss in
                let ratio: Double
                if freq < ratios.lowFreqHz {
                    ratio = ratios.lowRatio
                } else if freq < ratios.midFreqHz {
                    ratio = ratios.midRatio
                } else if freq < ratios.presenceFreqHz {
                    ratio = ratios.presenceRatio
                } else {
                    ratio = ratios.highRatio
                }
                return loss * ratio
            }
        }
    }

    /// Calculate compensation for an EarData instance
    static func calculate(
        for ear: EarData,
        method: CompensationMethod,
        ratios: FrequencyRatios = .default
    ) -> [Double] {
        calculate(
            frequencies: ear.frequencies,
            losses: ear.thresholdsDBHL,
            method: method,
            ratios: ratios
        )
    }
}
