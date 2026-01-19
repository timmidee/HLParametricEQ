//
//  AudiogramViewModel.swift
//  AudiogramEQ
//
//  Main app state using @Observable (macOS 14+/iOS 17+)
//

import SwiftUI
import Observation

enum Modes: String, CaseIterable{
    case audiogram = "Audiogram"
    case age = "Age"
}

extension ISO7029{
    static func makeEarData(age: Int, gender: Gender, percentile: Int = 50) -> EarData {
        let loss = ISO7029.getAudiogram(age: Double(age), gender: gender, includeEHF: true)
        return EarData(frequencies: loss.frequencies, thresholdsDBHL: loss.thresholdDeviation)
    }
}

@Observable
@MainActor
final class AudiogramViewModel {

    // MARK: - State

    var audiogram: Audiogram
    var stereoResult: EQResult?
    var leftResult: EQResult?
    var rightResult: EQResult?
    var currentEar: Ear = .left
    var mode: Modes = .audiogram {
        didSet {
            switch mode {
            case .age:
                currentEar = .stereo
            case .audiogram:
                currentEar = .left
            }
        }
    }
    var isOptimizing = false
    var optimizationError: Error?
    var userAge: Int = 40 {
        didSet {
            audiogram.ageEar = ISO7029.makeEarData(age: userAge, gender: userGender)
            defaults.set(userAge, forKey: userAgeKey)
        }
    }
    var userGender: Gender = .female {
        didSet {
            audiogram.ageEar = ISO7029.makeEarData(age: userAge, gender: userGender)
            switch userGender{
            case .female:
                defaults.set("gemale", forKey: userGenderKey)
            case .male:
                defaults.set("male", forKey: userGenderKey)
            }
        }
    }

    // Progress tracking
    var optimizationProgress: Double = 0
    var optimizationStage: Int = 1

    // MARK: - Dependencies

    private let optimizer = EQOptimizer()
    private let defaults = UserDefaults.standard
    private let audiogramKey = "savedAudiogram"
    private let leftResultKey = "savedLeftResult"
    private let rightResultKey = "savedRightResult"
    private let stereoResultKey = "savedStereoResult"
    private let userAgeKey = "savedUserAge"
    private let userGenderKey = "savedUserGender"

    // MARK: - Initialization

    init(audiogram: Audiogram? = nil) {
        // Load saved audiogram or create empty one
        if let saved = audiogram {
            self.audiogram = saved
        } else if let data = defaults.data(forKey: audiogramKey),
                  let decoded = try? JSONDecoder().decode(Audiogram.self, from: data) {
            self.audiogram = decoded
        } else {
            self.audiogram = .empty()
        }

        // Load saved EQ results
        if let leftData = defaults.data(forKey: leftResultKey),
           let leftDecoded = try? JSONDecoder().decode(EQResult.self, from: leftData) {
            self.leftResult = leftDecoded
        }

        if let rightData = defaults.data(forKey: rightResultKey),
           let rightDecoded = try? JSONDecoder().decode(EQResult.self, from: rightData) {
            self.rightResult = rightDecoded
        }
        
        if let stereoData = defaults.data(forKey: stereoResultKey),
           let stereoDecoded = try? JSONDecoder().decode(EQResult.self, from: stereoData) {
            self.stereoResult = stereoDecoded
        }
        
        let age = defaults.integer(forKey: userAgeKey)
        if age > 0 {
            self.userAge = age
        }
        
        let gender = defaults.string(forKey: userGenderKey)
        if gender == "male"{
            self.userGender = .male
        } else if gender == "female"{
            self.userGender = .female
        }
    }

    // MARK: - Computed Properties
    
    var leftEarData: EarData {
        audiogram.leftEar
    }
    
    var rightEarData: EarData {
        audiogram.rightEar ?? audiogram.leftEar
    }
    
    var ageEarData: EarData {
        audiogram.ageEar
    }

    var currentEarData: EarData {
        get {
            switch currentEar{
            case .left:
                return audiogram.leftEar
            case .right:
                return audiogram.rightEar ?? audiogram.leftEar
            case .stereo:
                return audiogram.ageEar
            }
        }
        set {
            switch currentEar {
            case .left:
                audiogram.leftEar = newValue
            case .right:
                audiogram.rightEar = newValue
            case .stereo:
                audiogram.ageEar = newValue
            }
        }
    }

    var currentResult: EQResult? {
        switch currentEar {
        case .left:
            return leftResult
        case .right:
            return rightResult
        case .stereo:
            return stereoResult
        }
    }

    var currentFilters: [EQFilter] {
        currentResult?.filters ?? []
    }

    // MARK: - Normalized Boosts

    /// Raw (unnormalized) boosts for each ear
    private var rawLeftBoosts: [Double] {
        CompensationCalculator.calculate(
            for: audiogram.leftEar,
            method: audiogram.settings.compensationMethod,
            ratios: audiogram.settings.frequencyRatios
        )
    }

    private var rawRightBoosts: [Double] {
        CompensationCalculator.calculate(
            for: audiogram.rightEar ?? audiogram.leftEar,
            method: audiogram.settings.compensationMethod,
            ratios: audiogram.settings.frequencyRatios
        )
    }

    private var rawStereoBoosts: [Double] {
        CompensationCalculator.calculate(
            for: audiogram.ageEar,
            method: audiogram.settings.compensationMethod,
            ratios: audiogram.settings.frequencyRatios
        )
    }

    /// Minimum boost across both ears (for left/right normalization)
    private var globalMinBoost: Double {
        let leftPositive = rawLeftBoosts.filter { $0 >= 0 }
        let rightPositive = rawRightBoosts.filter { $0 >= 0 }
        let allPositive = leftPositive + rightPositive
        return allPositive.min() ?? 0
    }

    /// Normalized boosts for left ear (min across both ears = 0)
    var normalizedLeftBoosts: [Double] {
        let minBoost = globalMinBoost
        return rawLeftBoosts.map { boost in
            boost >= 0 ? boost - minBoost : boost
        }
    }

    /// Normalized boosts for right ear (min across both ears = 0)
    var normalizedRightBoosts: [Double] {
        let minBoost = globalMinBoost
        return rawRightBoosts.map { boost in
            boost >= 0 ? boost - minBoost : boost
        }
    }

    /// Normalized boosts for stereo/age curve (min of this curve = 0)
    var normalizedStereoBoosts: [Double] {
        let positiveBoosts = rawStereoBoosts.filter { $0 >= 0 }
        let minBoost = positiveBoosts.min() ?? 0
        return rawStereoBoosts.map { boost in
            boost >= 0 ? boost - minBoost : boost
        }
    }

    /// Current normalized boosts based on selected ear
    var currentBoosts: [Double] {
        switch currentEar {
        case .left:
            return normalizedLeftBoosts
        case .right:
            return normalizedRightBoosts
        case .stereo:
            return normalizedStereoBoosts
        }
    }

    var requiredHeadroom: Double {
        let leftPeak = leftResult?.peakGain ?? 0
        let rightPeak = rightResult?.peakGain ?? 0
        return max(leftPeak, rightPeak)
    }

    var hasResults: Bool {
        leftResult != nil || rightResult != nil || stereoResult != nil
    }

    // MARK: - Actions
    
    /// Generate EQ for stereo/age curve
    func generateAgeCurve() async {
        isOptimizing = true
        optimizationError = nil

        do {
            stereoResult = try await optimizer.optimize(
                targetFrequencies: audiogram.ageEar.frequencies,
                targetGains: normalizedStereoBoosts,
                settings: audiogram.settings,
                side: .stereo,
                onProgress: { [weak self] progress in
                    Task { @MainActor in
                        self?.stereoResult = progress.result
                        self?.optimizationProgress = progress.progress
                        self?.optimizationStage = progress.stage
                    }
                }
            )

            saveResults()
        } catch {
            optimizationError = error
        }
        
        do {
            try await Task.sleep(for: .seconds(1))
        } catch {
            optimizationError = error
        }
        

        isOptimizing = false
        optimizationProgress = 0
    }
    
    /// Generate EQ for left ear
    func generateLeftEar() async {
        isOptimizing = true
        optimizationError = nil

        do {
            leftResult = try await optimizer.optimize(
                targetFrequencies: audiogram.leftEar.frequencies,
                targetGains: normalizedLeftBoosts,
                settings: audiogram.settings,
                side: .left,
                onProgress: { [weak self] progress in
                    Task { @MainActor in
                        self?.leftResult = progress.result
                        self?.optimizationProgress = progress.progress
                        self?.optimizationStage = progress.stage
                    }
                }
            )

            saveResults()
        } catch {
            optimizationError = error
        }
        
        do {
            try await Task.sleep(for: .seconds(1))
        } catch {
            optimizationError = error
        }
        

        isOptimizing = false
        optimizationProgress = 0
    }

    /// Generate EQ for right ear
    func generateRightEar() async {
        isOptimizing = true
        optimizationError = nil

        do {
            // Right ear (if different)
            if let rightEar = audiogram.rightEar,
               rightEar.thresholdsDBHL != audiogram.leftEar.thresholdsDBHL {
                rightResult = try await optimizer.optimize(
                    targetFrequencies: rightEar.frequencies,
                    targetGains: normalizedRightBoosts,
                    settings: audiogram.settings,
                    side: .right,
                    onProgress: { [weak self] progress in
                        Task { @MainActor in
                            self?.rightResult = progress.result
                            self?.optimizationProgress = progress.progress
                            self?.optimizationStage = progress.stage
                        }
                    }
                )
            }
        } catch {
            optimizationError = error
        }

        // let animation reach 100% for progress bar
        do {
            try await Task.sleep(for: .seconds(2))
        } catch {
            optimizationError = error
        }
        
        isOptimizing = false
        optimizationProgress = 0
    }

    /// Generate EQ for both ears
    func generateBothEars() async {
        isOptimizing = true
        optimizationError = nil

        do {
            // Left ear
            leftResult = try await optimizer.optimize(
                targetFrequencies: audiogram.leftEar.frequencies,
                targetGains: normalizedLeftBoosts,
                settings: audiogram.settings,
                side: .left,
                onProgress: { [weak self] progress in
                    Task { @MainActor in
                        self?.leftResult = progress.result
                        self?.optimizationProgress = progress.progress
                        self?.optimizationStage = progress.stage
                    }
                }
            )

            // Right ear (if different)
            if let rightEar = audiogram.rightEar,
               rightEar.thresholdsDBHL != audiogram.leftEar.thresholdsDBHL {
                rightResult = try await optimizer.optimize(
                    targetFrequencies: rightEar.frequencies,
                    targetGains: normalizedRightBoosts,
                    settings: audiogram.settings,
                    side: .right,
                    onProgress: { [weak self] progress in
                        Task { @MainActor in
                            self?.rightResult = progress.result
                            self?.optimizationProgress = progress.progress
                            self?.optimizationStage = progress.stage
                        }
                    }
                )
            } else {
                // Same audiogram - copy with new UUIDs for independent tuning
                rightResult = leftResult?.copyWithNewIDs()
            }
            saveResults()
        } catch {
            optimizationError = error
        }
        
        do {
            try await Task.sleep(for: .seconds(2))
        } catch {
            optimizationError = error
        }

        isOptimizing = false
        optimizationProgress = 0
    }

    /// Update a single filter
    func updateFilter(_ filter: EQFilter) {
        if currentEar == .left, var result = leftResult {
            if let index = result.filters.firstIndex(where: { $0.id == filter.id }) {
                result.filters[index] = filter
                leftResult = result
                saveResults()
            }
        } else if currentEar == .right, var result = rightResult {
            if let index = result.filters.firstIndex(where: { $0.id == filter.id }) {
                result.filters[index] = filter
                rightResult = result
                saveResults()
            }
        } else  if currentEar == .stereo, var result = stereoResult {
            if let index = result.filters.firstIndex(where: { $0.id == filter.id }) {
                result.filters[index] = filter
                stereoResult = result
                saveResults()
            }
        }
    }

    /// Reset current ear to recalculated values
    func resetEar(_ side: Ear) async {
        switch side{
        case .left:
            await self.generateLeftEar()
        case .right:
            await self.generateRightEar()
        case .stereo:
            await self.generateAgeCurve()
        }
    }

    /// Update threshold for a frequency
    func updateThreshold(at index: Int, value: Double) {
        if currentEar == .left {
            guard index < audiogram.leftEar.thresholdsDBHL.count else { return }
            audiogram.leftEar.thresholdsDBHL[index] = value
        } else {
            guard var rightEar = audiogram.rightEar,
                  index < rightEar.thresholdsDBHL.count else { return }
            rightEar.thresholdsDBHL[index] = value
            audiogram.rightEar = rightEar
        }
        saveAudiogram()
    }
    
    /// Update threshold for a frequency
    func updateThreshold(at index: Int, value: Double, side: Ear) {
        switch side {
        case .left:
            guard index < audiogram.leftEar.thresholdsDBHL.count else { return }
            audiogram.leftEar.thresholdsDBHL[index] = value
        case .right:
            guard var rightEar = audiogram.rightEar,
                  index < rightEar.thresholdsDBHL.count else { return }
            rightEar.thresholdsDBHL[index] = value
            audiogram.rightEar = rightEar
        case .stereo:
            guard index < audiogram.ageEar.thresholdsDBHL.count else { return }
            audiogram.ageEar.thresholdsDBHL[index] = value
        }
        saveAudiogram()
    }

    /// Save current audiogram to UserDefaults
    private func saveAudiogram() {
        if let encoded = try? JSONEncoder().encode(audiogram) {
            defaults.set(encoded, forKey: audiogramKey)
        }
    }

    /// Save EQ results to UserDefaults
    private func saveResults() {
        if let leftResult = leftResult,
           let encoded = try? JSONEncoder().encode(leftResult) {
            defaults.set(encoded, forKey: leftResultKey)
        }

        if let rightResult = rightResult,
           let encoded = try? JSONEncoder().encode(rightResult) {
            defaults.set(encoded, forKey: rightResultKey)
        }
        
        if let stereoResult = stereoResult,
           let encoded = try? JSONEncoder().encode(stereoResult) {
            defaults.set(encoded, forKey: stereoResultKey)
        }
    }

    /// Called when settings change
    func settingsChanged() {
        saveAudiogram()
    }

    /// Copy left ear data to right ear
    func copyLeftToRight() {
        audiogram.rightEar = audiogram.leftEar
        saveAudiogram()
    }
    
    func copyRightToLeft() {
        audiogram.leftEar = audiogram.rightEar ?? audiogram.leftEar
        saveAudiogram()
    }

    /// Copy Roon settings to clipboard
    func copyToClipboard() {
        let text = formatRoonOutput()
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }

    // MARK: - Formatting

    func formatRoonOutput() -> String {
        var output = ""

        // Check if both ears have same settings
        let bothSame = leftResult != nil && rightResult != nil &&
                       leftResult?.filters == rightResult?.filters

        if let left = leftResult {
            let channelLabel = bothSame ? "BOTH CHANNELS (SAME)" : "LEFT CHANNEL"
            output += formatChannelOutput(result: left, channel: channelLabel)
        }

        if let right = rightResult, right.filters != leftResult?.filters {
            if !output.isEmpty { output += "\n\n" }
            output += formatChannelOutput(result: right, channel: "RIGHT CHANNEL")
        }

        return output
    }

    private func formatChannelOutput(result: EQResult, channel: String) -> String {
        var lines = ["\(channel) - Roon Parametric EQ"]
        lines.append(String(repeating: "=", count: 55))
        lines.append(formatRow("Band", "Type", "Frequency", "Gain", "Q"))
        lines.append(String(repeating: "-", count: 55))

        for (i, filter) in result.sortedFilters.enumerated() where filter.isEnabled {
            let band = "\(i + 1)"
            let type = filter.filterType.displayName
            let freq = String(format: "%.0f Hz", filter.frequency)
            let gain = String(format: "%+.1f dB", filter.gainDB)
            let q = String(format: "%.2f", filter.qFactor)
            lines.append(formatRow(band, type, freq, gain, q))
        }

        lines.append(String(repeating: "-", count: 55))
        return lines.joined(separator: "\n")
    }

    private func formatRow(_ band: String, _ type: String, _ freq: String, _ gain: String, _ q: String) -> String {
        let b = band.padding(toLength: 6, withPad: " ", startingAt: 0)
        let t = type.padding(toLength: 12, withPad: " ", startingAt: 0)
        let f = freq.padding(toLength: 12, withPad: " ", startingAt: 0)
        let g = gain.padding(toLength: 10, withPad: " ", startingAt: 0)
        return "\(b)\(t)\(f)\(g)\(q)"
    }
}
