//
//  BiquadMath.swift
//  AudiogramEQ
//
//  Audio EQ Cookbook biquad filter calculations
//  Reference: https://www.w3.org/2011/audio/audio-eq-cookbook.html
//

import Foundation

/// Biquad filter coefficients (normalized so a0 = 1)
struct BiquadCoefficients {
    let b0: Double
    let b1: Double
    let b2: Double
    let a1: Double  // Note: a0 is normalized to 1
    let a2: Double

    static let unity = BiquadCoefficients(b0: 1, b1: 0, b2: 0, a1: 0, a2: 0)
}

/// Filter types for parametric EQ
enum FilterType: String, Codable, CaseIterable, Identifiable {
    case bell
    case lowShelf
    case highShelf

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .bell: return "Peak/Dip"
        case .lowShelf: return "Low Shelf"
        case .highShelf: return "High Shelf"
        }
    }
}

/// Core biquad math calculations using Audio EQ Cookbook formulas
enum BiquadMath {

    static let defaultSampleRate: Double = 48000

    /// Calculate biquad coefficients for a filter
    /// - Parameters:
    ///   - filterType: Type of filter (bell, lowShelf, highShelf)
    ///   - frequency: Center/corner frequency in Hz
    ///   - gainDB: Gain in decibels
    ///   - qFactor: Q factor (bandwidth control)
    ///   - sampleRate: Sample rate in Hz (default 48000)
    /// - Returns: Normalized biquad coefficients
    static func calculateCoefficients(
        filterType: FilterType,
        frequency: Double,
        gainDB: Double,
        qFactor: Double,
        sampleRate: Double = defaultSampleRate
    ) -> BiquadCoefficients {
        // Skip calculation for near-zero gain
        guard abs(gainDB) > 1e-10 else {
            return .unity
        }

        // Standard Audio EQ Cookbook variables
        let A = pow(10, gainDB / 40)  // Note: /40 for amplitude, not /20
        let w0 = 2 * Double.pi * frequency / sampleRate
        let cosW0 = cos(w0)
        let sinW0 = sin(w0)

        var b0, b1, b2, a0, a1, a2: Double

        switch filterType {
        case .bell:
            let alpha = sinW0 / (2 * qFactor)

            b0 = 1 + alpha * A
            b1 = -2 * cosW0
            b2 = 1 - alpha * A
            a0 = 1 + alpha / A
            a1 = -2 * cosW0
            a2 = 1 - alpha / A

        case .lowShelf:
            let beta = sqrt(A) / qFactor

            b0 = A * ((A + 1) - (A - 1) * cosW0 + beta * sinW0)
            b1 = 2 * A * ((A - 1) - (A + 1) * cosW0)
            b2 = A * ((A + 1) - (A - 1) * cosW0 - beta * sinW0)
            a0 = (A + 1) + (A - 1) * cosW0 + beta * sinW0
            a1 = -2 * ((A - 1) + (A + 1) * cosW0)
            a2 = (A + 1) + (A - 1) * cosW0 - beta * sinW0

        case .highShelf:
            let beta = sqrt(A) / qFactor

            b0 = A * ((A + 1) + (A - 1) * cosW0 + beta * sinW0)
            b1 = -2 * A * ((A - 1) + (A + 1) * cosW0)
            b2 = A * ((A + 1) + (A - 1) * cosW0 - beta * sinW0)
            a0 = (A + 1) - (A - 1) * cosW0 + beta * sinW0
            a1 = 2 * ((A - 1) - (A + 1) * cosW0)
            a2 = (A + 1) - (A - 1) * cosW0 - beta * sinW0
        }

        // Normalize coefficients (divide by a0)
        return BiquadCoefficients(
            b0: b0 / a0,
            b1: b1 / a0,
            b2: b2 / a0,
            a1: a1 / a0,
            a2: a2 / a0
        )
    }

    /// Calculate frequency response in dB for given coefficients
    /// - Parameters:
    ///   - coefficients: Biquad filter coefficients
    ///   - frequencies: Array of frequencies to evaluate (Hz)
    ///   - sampleRate: Sample rate in Hz
    /// - Returns: Array of response values in dB
    static func frequencyResponse(
        coefficients: BiquadCoefficients,
        frequencies: [Double],
        sampleRate: Double = defaultSampleRate
    ) -> [Double] {
        frequencies.map { freq in
            let w = 2 * Double.pi * freq / sampleRate

            // z = e^(jw)
            let z = Complex.exp(w)

            // z^-1 and z^-2
            let zInv1 = Complex.one / z
            let zInv2 = zInv1 * zInv1

            // H(z) = (b0 + b1*z^-1 + b2*z^-2) / (1 + a1*z^-1 + a2*z^-2)
            let numerator = Complex(real: coefficients.b0, imag: 0) +
                           Complex(real: coefficients.b1, imag: 0) * zInv1 +
                           Complex(real: coefficients.b2, imag: 0) * zInv2

            let denominator = Complex.one +
                             Complex(real: coefficients.a1, imag: 0) * zInv1 +
                             Complex(real: coefficients.a2, imag: 0) * zInv2

            let H = numerator / denominator

            // Convert to dB
            return 20 * log10(H.magnitude)
        }
    }

    /// Calculate frequency response for a single filter configuration
    static func filterResponse(
        filterType: FilterType,
        frequency: Double,
        gainDB: Double,
        qFactor: Double,
        evalFrequencies: [Double],
        sampleRate: Double = defaultSampleRate
    ) -> [Double] {
        let coefficients = calculateCoefficients(
            filterType: filterType,
            frequency: frequency,
            gainDB: gainDB,
            qFactor: qFactor,
            sampleRate: sampleRate
        )
        return frequencyResponse(
            coefficients: coefficients,
            frequencies: evalFrequencies,
            sampleRate: sampleRate
        )
    }

    /// Generate logarithmically-spaced frequency array
    /// - Parameters:
    ///   - start: Start frequency in Hz
    ///   - end: End frequency in Hz
    ///   - count: Number of points
    /// - Returns: Array of frequencies
    nonisolated static func logSpace(start: Double, end: Double, count: Int) -> [Double] {
        guard count > 1 else { return [start] }

        let logStart = log10(start)
        let logEnd = log10(end)
        let step = (logEnd - logStart) / Double(count - 1)

        return (0..<count).map { i in
            pow(10, logStart + Double(i) * step)
        }
    }

    /// Clamp frequency to valid range (20 Hz - 22 kHz for Roon)
    static func clampFrequency(_ freq: Double, min: Double = 20, max: Double = 22000) -> Double {
        Swift.max(min, Swift.min(max, freq))
    }
}
