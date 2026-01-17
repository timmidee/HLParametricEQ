//
//  AudiogramViewModel.swift
//  AudiogramEQ
//
//  Main app state using @Observable (macOS 14+/iOS 17+)
//

import SwiftUI
import Observation

@Observable
@MainActor
final class AudiogramViewModel {

    // MARK: - State

    var audiogram: Audiogram
    var leftResult: EQResult?
    var rightResult: EQResult?
    var currentEar: Ear = .left
    var isOptimizing = false
    var optimizationError: Error?

    // MARK: - Dependencies

    private let optimizer = EQOptimizer()
    private let defaults = UserDefaults.standard
    private let audiogramKey = "savedAudiogram"
    private let leftResultKey = "savedLeftResult"
    private let rightResultKey = "savedRightResult"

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
    }

    // MARK: - Computed Properties
    
    var leftEarData: EarData {
        audiogram.leftEar
    }
    
    var rightEarData: EarData {
        audiogram.rightEar ?? audiogram.leftEar
    }

    var currentEarData: EarData {
        get {
            currentEar == .left ? audiogram.leftEar : (audiogram.rightEar ?? audiogram.leftEar)
        }
        set {
            if currentEar == .left {
                audiogram.leftEar = newValue
            } else {
                audiogram.rightEar = newValue
            }
        }
    }

    var currentResult: EQResult? {
        currentEar == .left ? leftResult : rightResult
    }

    var currentFilters: [EQFilter] {
        currentResult?.filters ?? []
    }

    var currentBoosts: [Double] {
        CompensationCalculator.calculate(
            for: currentEarData,
            method: audiogram.settings.compensationMethod,
            ratios: audiogram.settings.frequencyRatios
        )
    }

    var requiredHeadroom: Double {
        let leftPeak = leftResult?.peakGain ?? 0
        let rightPeak = rightResult?.peakGain ?? 0
        return max(leftPeak, rightPeak)
    }

    var hasResults: Bool {
        leftResult != nil || rightResult != nil
    }

    // MARK: - Actions

    /// Generate EQ for current ear
//    func generateEQ() async {
//        isOptimizing = true
//        optimizationError = nil
//
//        do {
//            let earData = currentEarData
//            let boosts = currentBoosts
//
//            let result = try await optimizer.optimize(
//                targetFrequencies: earData.frequencies,
//                targetGains: boosts,
//                settings: audiogram.settings
//            )
//
//            if currentEar == .left {
//                leftResult = result
//            } else {
//                rightResult = result
//            }
//            saveResults()
//        } catch {
//            optimizationError = error
//        }
//
//        isOptimizing = false
//    }
    
    /// Generate EQ for left ear
    func generateLeftEar() async {
        isOptimizing = true
        optimizationError = nil

        do {
            // Left ear
            let leftBoosts = CompensationCalculator.calculate(
                for: audiogram.leftEar,
                method: audiogram.settings.compensationMethod,
                ratios: audiogram.settings.frequencyRatios
            )
            leftResult = try await optimizer.optimize(
                targetFrequencies: audiogram.leftEar.frequencies,
                targetGains: leftBoosts,
                settings: audiogram.settings,
                side: .left
            )
            
            saveResults()
        } catch {
            optimizationError = error
        }

        isOptimizing = false
    }
    
    /// Generate EQ for right ear
    func generateRightEar() async {
        isOptimizing = true
        optimizationError = nil
        
        do {
            // Right ear (if different)
            if let rightEar = audiogram.rightEar,
               rightEar.thresholdsDBHL != audiogram.leftEar.thresholdsDBHL {
                let rightBoosts = CompensationCalculator.calculate(
                    for: rightEar,
                    method: audiogram.settings.compensationMethod,
                    ratios: audiogram.settings.frequencyRatios
                )
                rightResult = try await optimizer.optimize(
                    targetFrequencies: rightEar.frequencies,
                    targetGains: rightBoosts,
                    settings: audiogram.settings,
                    side: .right
                )
            }
        } catch {
            optimizationError = error
        }
        
        isOptimizing = false
    }

    /// Generate EQ for both ears
    func generateBothEars() async {
        isOptimizing = true
        optimizationError = nil

        do {
            // Left ear
            let leftBoosts = CompensationCalculator.calculate(
                for: audiogram.leftEar,
                method: audiogram.settings.compensationMethod,
                ratios: audiogram.settings.frequencyRatios
            )
            leftResult = try await optimizer.optimize(
                targetFrequencies: audiogram.leftEar.frequencies,
                targetGains: leftBoosts,
                settings: audiogram.settings,
                side: .left
            )

            // Right ear (if different)
            if let rightEar = audiogram.rightEar,
               rightEar.thresholdsDBHL != audiogram.leftEar.thresholdsDBHL {
                let rightBoosts = CompensationCalculator.calculate(
                    for: rightEar,
                    method: audiogram.settings.compensationMethod,
                    ratios: audiogram.settings.frequencyRatios
                )
                rightResult = try await optimizer.optimize(
                    targetFrequencies: rightEar.frequencies,
                    targetGains: rightBoosts,
                    settings: audiogram.settings,
                    side: .right
                )
            } else {
                // Same audiogram - copy with new UUIDs for independent tuning
                rightResult = leftResult?.copyWithNewIDs()
            }
            saveResults()
        } catch {
            optimizationError = error
        }

        isOptimizing = false
    }

    /// Update a single filter
    func updateFilter(_ filter: EQFilter) {
        if currentEar == .left, var result = leftResult {
            if let index = result.filters.firstIndex(where: { $0.id == filter.id }) {
                result.filters[index] = filter
                leftResult = result
                saveResults()
            }
        } else if var result = rightResult {
            if let index = result.filters.firstIndex(where: { $0.id == filter.id }) {
                result.filters[index] = filter
                rightResult = result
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
        }
        // await generateEQ()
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
