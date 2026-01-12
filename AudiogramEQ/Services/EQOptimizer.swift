//
//  EQOptimizer.swift
//  AudiogramEQ
//
//  EQ parameter optimization using gradient descent
//

import Foundation

/// EQ optimization engine
actor EQOptimizer {

    // Constants
    private let sampleRate: Double = 48000
    private let freqMin: Double = 20
    private let freqMax: Double = 22000

    // Evaluation frequencies (log-spaced)
    private lazy var evalFrequencies: [Double] = {
        BiquadMath.logSpace(start: freqMin, end: freqMax, count: 500)
    }()

    /// Optimize EQ filters to match target response
    /// - Parameters:
    ///   - targetFrequencies: Target frequencies in Hz
    ///   - targetGains: Target gains in dB
    ///   - settings: Optimization settings
    /// - Returns: EQ optimization result
    func optimize(
        targetFrequencies: [Double],
        targetGains: [Double],
        settings: OptimizationSettings
    ) async throws -> EQResult {

        // 1. Smart filter selection
        let (bells, shelves) = FilterSelection.selectFilters(
            frequencies: targetFrequencies,
            gains: targetGains,
            maxFilters: settings.maxFilters,
            strategy: settings.strategy
        )

        // 2. Build fitting targets with anchor points at 20Hz and 22kHz
        var fitFrequencies: [Double] = [20]
        var fitGains: [Double] = [targetGains.first ?? 0]

        // Add middle points (exclude edge audiogram frequencies - shelves handle those)
        for i in 1..<(targetFrequencies.count - 1) {
            fitFrequencies.append(targetFrequencies[i])
            fitGains.append(targetGains[i])
        }

        // Add 22kHz anchor
        fitFrequencies.append(22000)
        fitGains.append(targetGains.last ?? 0)

        // 3. Create target response curve
        let targetResponse = interpolateResponse(
            evalFrequencies: evalFrequencies,
            targetFrequencies: fitFrequencies,
            targetGains: fitGains
        )

        // 4. Build initial parameters
        let nBells = bells.count
        let nShelves = shelves.count

        // Parameters: [bell gains, shelf gains, bell Q factors, bell frequencies]
        var params: [Double] = []
        params.append(contentsOf: bells.map { $0.gain })           // Bell gains
        params.append(contentsOf: shelves.map { $0.gain })         // Shelf gains
        params.append(contentsOf: bells.map { $0.q })              // Bell Q factors
        params.append(contentsOf: bells.map { $0.freq })           // Bell frequencies

        // Bounds for each parameter
        var lowerBounds: [Double] = []
        var upperBounds: [Double] = []

        // Bell gain bounds
        for _ in 0..<nBells {
            lowerBounds.append(-25)
            upperBounds.append(25)
        }
        // Shelf gain bounds
        for _ in 0..<nShelves {
            lowerBounds.append(-25)
            upperBounds.append(25)
        }
        // Bell Q bounds
        for _ in 0..<nBells {
            lowerBounds.append(0.5)
            upperBounds.append(5.0)
        }
        // Bell frequency bounds (can move 50% to 200% of original)
        for bell in bells {
            lowerBounds.append(max(freqMin, bell.freq * 0.5))
            upperBounds.append(min(freqMax, bell.freq * 2.0))
        }

        // 5. Run optimization
        let optimizedParams = gradientDescent(
            initialParams: params,
            lowerBounds: lowerBounds,
            upperBounds: upperBounds,
            targetResponse: targetResponse,
            nBells: nBells,
            nShelves: nShelves,
            shelfData: shelves
        )

        // 6. Extract results
        let bellGains = Array(optimizedParams[0..<nBells])
        let shelfGains = Array(optimizedParams[nBells..<(nBells + nShelves)])
        let bellQs = Array(optimizedParams[(nBells + nShelves)..<(nBells + nShelves + nBells)])
        let bellFreqs = Array(optimizedParams[(nBells + nShelves + nBells)...])

        // 7. Build EQFilter array
        var filters: [EQFilter] = []
        var colorIndex = 0

        // Add bell filters
        for i in 0..<nBells {
            filters.append(EQFilter(
                filterType: .bell,
                frequency: BiquadMath.clampFrequency(bellFreqs[i]),
                gainDB: bellGains[i],
                qFactor: bellQs[i],
                colorIndex: colorIndex
            ))
            colorIndex += 1
        }

        // Add shelf filters
        for i in 0..<nShelves {
            let shelfType: FilterType = shelves[i].type == "low" ? .lowShelf : .highShelf
            filters.append(EQFilter(
                filterType: shelfType,
                frequency: BiquadMath.clampFrequency(shelves[i].freq),
                gainDB: shelfGains[i],
                qFactor: shelves[i].q,
                colorIndex: colorIndex
            ))
            colorIndex += 1
        }

        // Calculate final error
        let finalResponse = calculateCombinedResponse(
            bellGains: bellGains,
            bellFreqs: bellFreqs,
            bellQs: bellQs,
            shelfGains: shelfGains,
            shelfData: shelves
        )
        let error = calculateRMSE(finalResponse, targetResponse)

        return EQResult(
            filters: filters,
            error: error,
            targetFrequencies: targetFrequencies,
            targetGains: targetGains
        )
    }

    // MARK: - Gradient Descent Optimizer

    private func gradientDescent(
        initialParams: [Double],
        lowerBounds: [Double],
        upperBounds: [Double],
        targetResponse: [Double],
        nBells: Int,
        nShelves: Int,
        shelfData: [(freq: Double, gain: Double, q: Double, type: String)],
        learningRate: Double = 0.5,
        maxIterations: Int = 1000,
        tolerance: Double = 1e-6
    ) -> [Double] {
        var params = initialParams
        let epsilon = 1e-6
        var prevLoss = Double.infinity

        // Adaptive learning rate
        var lr = learningRate

        for iteration in 0..<maxIterations {
            // Calculate current loss
            let currentLoss = objectiveFunction(
                params: params,
                targetResponse: targetResponse,
                nBells: nBells,
                nShelves: nShelves,
                shelfData: shelfData
            )

            // Check convergence
            if abs(prevLoss - currentLoss) < tolerance {
                break
            }

            // Reduce learning rate if loss increased
            if currentLoss > prevLoss {
                lr *= 0.5
            }
            prevLoss = currentLoss

            // Calculate numerical gradient
            var gradient = [Double](repeating: 0, count: params.count)
            for i in 0..<params.count {
                var perturbedParams = params
                perturbedParams[i] += epsilon
                let perturbedLoss = objectiveFunction(
                    params: perturbedParams,
                    targetResponse: targetResponse,
                    nBells: nBells,
                    nShelves: nShelves,
                    shelfData: shelfData
                )
                gradient[i] = (perturbedLoss - currentLoss) / epsilon
            }

            // Update parameters with gradient clipping
            let gradientNorm = sqrt(gradient.map { $0 * $0 }.reduce(0, +))
            let maxGradNorm = 10.0
            let scale = gradientNorm > maxGradNorm ? maxGradNorm / gradientNorm : 1.0

            for i in 0..<params.count {
                params[i] -= lr * gradient[i] * scale
                // Apply bounds
                params[i] = max(lowerBounds[i], min(upperBounds[i], params[i]))
            }

            // Decay learning rate
            if iteration % 100 == 0 && iteration > 0 {
                lr *= 0.9
            }
        }

        return params
    }

    // MARK: - Objective Function

    private func objectiveFunction(
        params: [Double],
        targetResponse: [Double],
        nBells: Int,
        nShelves: Int,
        shelfData: [(freq: Double, gain: Double, q: Double, type: String)]
    ) -> Double {
        let bellGains = Array(params[0..<nBells])
        let shelfGains = Array(params[nBells..<(nBells + nShelves)])
        let bellQs = Array(params[(nBells + nShelves)..<(nBells + nShelves + nBells)])
        let bellFreqs = Array(params[(nBells + nShelves + nBells)...])

        // Calculate current response
        let currentResponse = calculateCombinedResponse(
            bellGains: bellGains,
            bellFreqs: bellFreqs,
            bellQs: bellQs,
            shelfGains: shelfGains,
            shelfData: shelfData
        )

        // Overall shape RMSE
        let shapeRMSE = calculateRMSE(currentResponse, targetResponse)

        // Q penalty (penalize extreme Q values)
        let qPenalty = bellQs.map { max(0, $0 - 4) }.reduce(0, +) * 0.1

        // Gain penalty (prefer smaller corrections)
        let gainPenalty = (
            bellGains.map { pow(abs($0), 1.5) }.reduce(0, +) +
            shelfGains.map { pow(abs($0), 1.5) }.reduce(0, +)
        ) * 0.02

        return shapeRMSE * 4.0 + qPenalty + gainPenalty
    }

    // MARK: - Response Calculation

    private func calculateCombinedResponse(
        bellGains: [Double],
        bellFreqs: [Double],
        bellQs: [Double],
        shelfGains: [Double],
        shelfData: [(freq: Double, gain: Double, q: Double, type: String)]
    ) -> [Double] {
        var total = [Double](repeating: 0, count: evalFrequencies.count)

        // Add bell responses
        for i in 0..<bellGains.count {
            let response = BiquadMath.filterResponse(
                filterType: .bell,
                frequency: bellFreqs[i],
                gainDB: bellGains[i],
                qFactor: bellQs[i],
                evalFrequencies: evalFrequencies,
                sampleRate: sampleRate
            )
            for j in 0..<total.count {
                total[j] += response[j]
            }
        }

        // Add shelf responses
        for i in 0..<shelfGains.count {
            let shelfType: FilterType = shelfData[i].type == "low" ? .lowShelf : .highShelf
            let response = BiquadMath.filterResponse(
                filterType: shelfType,
                frequency: shelfData[i].freq,
                gainDB: shelfGains[i],
                qFactor: shelfData[i].q,
                evalFrequencies: evalFrequencies,
                sampleRate: sampleRate
            )
            for j in 0..<total.count {
                total[j] += response[j]
            }
        }

        return total
    }

    // MARK: - Helper Functions

    private func interpolateResponse(
        evalFrequencies: [Double],
        targetFrequencies: [Double],
        targetGains: [Double]
    ) -> [Double] {
        evalFrequencies.map { freq in
            linearInterpolate(x: freq, xValues: targetFrequencies, yValues: targetGains)
        }
    }

    private func linearInterpolate(x: Double, xValues: [Double], yValues: [Double]) -> Double {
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

    private func calculateRMSE(_ response1: [Double], _ response2: [Double]) -> Double {
        guard response1.count == response2.count else { return Double.infinity }
        let squaredErrors = zip(response1, response2).map { ($0 - $1) * ($0 - $1) }
        return sqrt(squaredErrors.reduce(0, +) / Double(squaredErrors.count))
    }
}
