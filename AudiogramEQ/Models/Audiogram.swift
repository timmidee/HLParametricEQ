//
//  Audiogram.swift
//  AudiogramEQ
//
//  Data models for audiogram and hearing loss data
//

import Foundation

/// Audiogram data for a single ear
struct EarData: Codable, Identifiable, Equatable {
    let id: UUID
    var frequencies: [Double]       // Hz
    var thresholdsDBHL: [Double]    // dB HL (hearing loss values)

    init(id: UUID = UUID(), frequencies: [Double], thresholdsDBHL: [Double]) {
        precondition(frequencies.count == thresholdsDBHL.count,
                     "Frequencies and thresholds must have same length")

        self.id = id

        // Sort by frequency
        let pairs = zip(frequencies, thresholdsDBHL).sorted { $0.0 < $1.0 }
        self.frequencies = pairs.map { $0.0 }
        self.thresholdsDBHL = pairs.map { $0.1 }
    }

    /// Standard audiometric test frequencies
    static let standardFrequencies: [Double] = [
        125, 250, 500, 750, 1000, 1500, 2000, 3000, 4000, 6000, 8000
    ]

    /// Create empty ear data with standard frequencies
    nonisolated static func empty() -> EarData {
        EarData(
            frequencies: standardFrequencies,
            thresholdsDBHL: Array(repeating: 0, count: standardFrequencies.count)
        )
    }
}

/// Compensation method for calculating EQ boost from hearing loss
enum CompensationMethod: String, Codable, CaseIterable, Identifiable {
    case halfGain       // 50% of loss (Lybarger rule)
    case thirdGain      // 33% of loss (Libby rule)
    case frequencyAware // Variable by frequency band (NAL-R inspired)

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .halfGain: return "Half Gain (50%)"
        case .thirdGain: return "Third Gain (33%)"
        case .frequencyAware: return "Frequency Aware"
        }
    }

    var description: String {
        switch self {
        case .halfGain:
            return "Applies 50% of hearing loss as boost (Lybarger rule)"
        case .thirdGain:
            return "Applies 33% of hearing loss as boost (Libby rule)"
        case .frequencyAware:
            return "Uses frequency-dependent ratios based on NAL-R principles"
        }
    }
}

/// Filter reduction strategy
enum FilterReductionStrategy: String, Codable, CaseIterable, Identifiable {
    case priority   // Keep highest magnitude corrections
    case merge      // Average nearby frequencies
    case smooth     // Fit smooth curve through points

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .priority: return "Priority"
        case .merge: return "Merge"
        case .smooth: return "Smooth"
        }
    }

    var description: String {
        switch self {
        case .priority:
            return "Keeps the most significant corrections first"
        case .merge:
            return "Averages nearby frequency points together"
        case .smooth:
            return "Fits a smooth curve through all points"
        }
    }
}

/// Frequency-dependent ratios for frequency-aware compensation
struct FrequencyRatios: Codable, Equatable {
    var lowFreqHz: Double       // Boundary for low frequencies
    var midFreqHz: Double       // Boundary for mid frequencies
    var presenceFreqHz: Double  // Boundary for presence range
    var lowRatio: Double        // Ratio for low frequencies
    var midRatio: Double        // Ratio for mid frequencies
    var presenceRatio: Double   // Ratio for presence range
    var highRatio: Double       // Ratio for high frequencies

    static let `default` = FrequencyRatios(
        lowFreqHz: 250,
        midFreqHz: 2000,
        presenceFreqHz: 4000,
        lowRatio: 0.40,
        midRatio: 0.50,
        presenceRatio: 0.45,
        highRatio: 0.35
    )
}

/// Optimization settings for EQ calculation
struct OptimizationSettings: Codable, Equatable {
    var compensationMethod: CompensationMethod
    var maxFilters: Int                    // 4-20, typically 8
    var strategy: FilterReductionStrategy
    var frequencyRatios: FrequencyRatios   // For frequency_aware method

    static let `default` = OptimizationSettings(
        compensationMethod: .frequencyAware,
        maxFilters: 8,
        strategy: .smooth,
        frequencyRatios: .default
    )
}

/// Complete audiogram with metadata
struct Audiogram: Codable, Identifiable {
    let id: UUID
    var name: String
    var leftEar: EarData
    var rightEar: EarData?
    var settings: OptimizationSettings
    var createdAt: Date
    var modifiedAt: Date

    init(
        id: UUID = UUID(),
        name: String = "Untitled",
        leftEar: EarData,
        rightEar: EarData? = nil,
        settings: OptimizationSettings = .default,
        createdAt: Date = Date(),
        modifiedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.leftEar = leftEar
        self.rightEar = rightEar
        self.settings = settings
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
    }

    /// Create a new empty audiogram
    nonisolated static func empty(name: String = "New Audiogram") -> Audiogram {
        Audiogram(
            name: name,
            leftEar: .empty(),
            rightEar: .empty()
        )
    }

    /// Check if left and right ears have different thresholds
    var hasDifferentEars: Bool {
        guard let right = rightEar else { return false }
        return leftEar.thresholdsDBHL != right.thresholdsDBHL
    }
}

/// Which ear is currently selected
enum Ear: String, CaseIterable, Identifiable {
    case left
    case right

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        }
    }
}
