//
//  EQOptimizer.swift
//  AudiogramEQ
//
//  EQ parameter optimization using gradient descent
//

import Foundation

/// EQ optimization engine
actor EQOptimizer {

    /// Optimization stage for two-stage approach
    private enum OptimizationStage {
        case shelfOnly      // Stage 1: Only optimize shelf gains
        case full           // Stage 2: Optimize all parameters (bells + shelves with movable freq/Q)
    }

    /// Stage 1 optimization results (used as warm start for Stage 2)
    private struct Stage1Result {
        let shelfGains: [Double]
        let shelfFreqs: [Double]  // Fixed in Stage 1, passed to Stage 2
        let shelfQs: [Double]     // Fixed in Stage 1, passed to Stage 2
    }

    // Constants
    private let sampleRate: Double = 48000
    private let freqMin: Double = 20
    private let freqMax: Double = 22000
    private let shelfConstraintWeight: Double = 10.0  // Force shelves through audiogram endpoints

    // Evaluation frequencies (log-spaced)
    private lazy var evalFrequencies: [Double] = {
        BiquadMath.logSpace(start: freqMin, end: freqMax, count: 500)
    }()

    /// Progress info passed during optimization
    struct OptimizationProgress: Sendable {
        let result: EQResult
        let iteration: Int
        let maxIterations: Int
        let stage: Int  // 1 or 2

        var progress: Double {
            Double(iteration) / Double(maxIterations)
        }
    }

    /// Progress callback type - receives intermediate results and progress info
    typealias ProgressCallback = @Sendable (OptimizationProgress) -> Void

    /// Optimize EQ filters to match target response
    /// - Parameters:
    ///   - targetFrequencies: Target frequencies in Hz
    ///   - targetGains: Target gains in dB
    ///   - settings: Optimization settings
    ///   - side: Which ear
    ///   - onProgress: Optional callback fired every N iterations with intermediate result
    /// - Returns: EQ optimization result
    func optimize(
        targetFrequencies: [Double],
        targetGains: [Double],
        settings: OptimizationSettings,
        side: Ear,
        onProgress: ProgressCallback? = nil
    ) async throws -> EQResult {

        // Filter out points with negative gain (negative = "no data for this frequency")
        let validIndices = targetGains.enumerated().filter { $0.element >= 0 }.map { $0.offset }
        let filteredFrequencies = validIndices.map { targetFrequencies[$0] }
        let filteredGains = validIndices.map { targetGains[$0] }

        // Stage 1 setup: Create 2 shelf filters at starting frequencies
        // Gains FIXED to anchor points (20Hz and 22kHz) - only Q and freq optimized in Stage 1
        let lowShelfFreq = 250.0
        let highShelfFreq = 6000.0
        let lowShelfGain = filteredGains.first ?? 0   // 20Hz anchor
        let highShelfGain = filteredGains.last ?? 0   // 22kHz anchor

        let shelves: [(freq: Double, gain: Double, q: Double, type: String)] = [
            (freq: lowShelfFreq, gain: lowShelfGain, q: 0.7, type: "low"),
            (freq: highShelfFreq, gain: highShelfGain, q: 0.7, type: "high")
        ]
        
        

        // Stage 1: Optimize ONLY the 2 shelf filters (no bells)
        let stage1Result = try await optimizeSingleStage(
            bells: [],  // No bells in Stage 1!
            shelves: shelves,
            targetFrequencies: filteredFrequencies,
            targetGains: filteredGains,
            stage: .shelfOnly
        )

        // Extract Stage 1 shelf results for warm start
        let stage1ShelfGains = stage1Result.filters.map { $0.gainDB }
        let stage1ShelfFreqs = stage1Result.filters.map { $0.frequency }
        let stage1ShelfQs = stage1Result.filters.map { $0.qFactor }
        let warmStart = Stage1Result(
            shelfGains: stage1ShelfGains,
            shelfFreqs: stage1ShelfFreqs,
            shelfQs: stage1ShelfQs
        )

        // Reconstruct shelves with Stage 1 optimized values for Stage 2
        let stage2Shelves = shelves.enumerated().map { idx, shelf in
            (freq: stage1ShelfFreqs[idx], gain: stage1ShelfGains[idx], q: stage1ShelfQs[idx], type: shelf.type)
        }

        // Stage 2a: Create bell filters between audiogram frequency limits
        let maxFilters: Int
        switch side{
        case .left:
            maxFilters = settings.maxFiltersLeft
        case .right:
            maxFilters = settings.maxFiltersRight
        case .stereo:
            maxFilters = settings.maxFiltersAge
        }
        let numBells = maxFilters - 2
        let bells = createBellsBetween(
            lowFreq: filteredFrequencies.first ?? 250,
            highFreq: filteredFrequencies.last ?? 8000,
            count: numBells,
            targetFrequencies: filteredFrequencies,
            targetGains: filteredGains
        )

        // Stage 2b: Optimize bells + shelves together
        let stage2Result = try await optimizeSingleStage(
            bells: bells,
            shelves: stage2Shelves,
            targetFrequencies: filteredFrequencies,
            targetGains: filteredGains,
            stage: .full,
            warmStart: warmStart,
            onProgress: onProgress
        )

        return stage2Result
        
    }

    // MARK: - Stage Parameter Building

    /// Build parameter vector, bounds, and shelfData based on optimization stage
    private func buildStageParameters(
        bells: [(freq: Double, gain: Double, q: Double)],
        shelves: [(freq: Double, gain: Double, q: Double, type: String)],
        stage: OptimizationStage,
        warmStart: Stage1Result?,
        frequencyLimits: (low: Double, high: Double)
    ) -> (params: [Double], lowerBounds: [Double], upperBounds: [Double],
          shelfData: [(freq: Double, gain: Double, q: Double, type: String)]) {

        let nBells = bells.count
        let nShelves = shelves.count

        var params: [Double] = []
        var lowerBounds: [Double] = []
        var upperBounds: [Double] = []
        var shelfData = shelves  // Will be modified for Stage 2

        switch stage {
        case .shelfOnly:
            // STAGE 1: Optimize shelf Q and frequencies only (gains are FIXED to anchor points)
            // Params: [shelfQs, log10(shelfFreqs)]
            params.append(contentsOf: shelves.map { $0.q })
            params.append(contentsOf: shelves.map { log10($0.freq) })  // LOG SPACE

            // Q bounds for shelves (lower Q = gentler transition)
            for _ in 0..<nShelves {
                lowerBounds.append(QBounds.shelfMin)
                upperBounds.append(QBounds.max)
            }

            // Frequency bounds in LOG SPACE: Can move significantly in Stage 1
            for shelf in shelves {
                lowerBounds.append(log10(max(freqMin, shelf.freq * 0.5)))
                upperBounds.append(log10(min(freqMax, shelf.freq * 2.0)))
            }

        case .full:
            // STAGE 2: [bellGains, bellQs, shelfQs, log10(bellFreqs), log10(shelfFreqs)]
            // NOTE: shelfGains are FIXED (not optimized)

            // Bell gains
            params.append(contentsOf: bells.map { $0.gain })
            for _ in 0..<nBells {
                lowerBounds.append(-25)
                upperBounds.append(25)
            }

            // Bell Q factors
            params.append(contentsOf: bells.map { $0.q })
            for _ in 0..<nBells {
                lowerBounds.append(QBounds.bellMin)
                upperBounds.append(QBounds.max)
            }

            // Shelf Q factors
            params.append(contentsOf: shelves.map { $0.q })
            for _ in 0..<nShelves {
                lowerBounds.append(QBounds.shelfMin)
                upperBounds.append(QBounds.max)
            }

            // Bell frequencies in LOG SPACE (can move anywhere between audiogram limits)
            params.append(contentsOf: bells.map { log10($0.freq) })
            for _ in 0..<nBells {
                lowerBounds.append(log10(frequencyLimits.low))
                upperBounds.append(log10(frequencyLimits.high))
            }

            // Shelf frequencies in LOG SPACE (warm start, can move ±20%)
            // NOTE: warmStart.shelfFreqs are already in LINEAR space (from Stage 1 result)
            if let ws = warmStart {
                params.append(contentsOf: ws.shelfFreqs.map { log10($0) })
                for freq in ws.shelfFreqs {
                    lowerBounds.append(log10(max(freqMin, freq * 0.8)))
                    upperBounds.append(log10(min(freqMax, freq * 1.2)))
                }
                // Update shelfData with warm start frequencies
                shelfData = shelves.enumerated().map { idx, shelf in
                    (freq: ws.shelfFreqs[idx], gain: shelf.gain, q: shelf.q, type: shelf.type)
                }
            } else {
                // No warm start (shouldn't happen, but handle gracefully)
                params.append(contentsOf: shelves.map { log10($0.freq) })
                for shelf in shelves {
                    lowerBounds.append(log10(max(freqMin, shelf.freq * 0.8)))
                    upperBounds.append(log10(min(freqMax, shelf.freq * 1.2)))
                }
            }
        }

        return (params, lowerBounds, upperBounds, shelfData)
    }

    /// Extract optimized parameters and build EQResult based on stage
    private func buildEQResult(
        optimizedParams: [Double],
        bells: [(freq: Double, gain: Double, q: Double)],
        shelves: [(freq: Double, gain: Double, q: Double, type: String)],
        shelfData: [(freq: Double, gain: Double, q: Double, type: String)],
        stage: OptimizationStage,
        targetResponse: [Double],
        targetFrequencies: [Double],
        targetGains: [Double]
    ) -> EQResult {

        let nBells = bells.count
        let nShelves = shelves.count

        var filters: [EQFilter] = []
        var colorIndex = 0

        switch stage {
        case .shelfOnly:
            // Shelf filters with FIXED gains, optimized Q and frequencies
            // Params: [shelfQs, log10(shelfFreqs)]
            let shelfGains = shelves.map { $0.gain }  // FIXED gains from anchor points
            let shelfQs = Array(optimizedParams[0..<nShelves])
            // Convert log-frequencies back to linear
            let shelfFreqs = Array(optimizedParams[nShelves...]).map { pow(10, $0) }

            for i in 0..<nShelves {
                let shelfType: FilterType = shelves[i].type == "low" ? .lowShelf : .highShelf
                filters.append(EQFilter(
                    filterType: shelfType,
                    frequency: BiquadMath.clampFrequency(shelfFreqs[i]),
                    gainDB: shelfGains[i],
                    qFactor: shelfQs[i],
                    colorIndex: colorIndex
                ))
                colorIndex += 1
            }

            // Calculate error using shared calculator (same as recalculatedError)
            let filterResponse = EQResponseCalculator(filters: filters).combinedResponse(at: EQErrorCalculator.evalFrequencies)
            let error = EQErrorCalculator.calculateRMSE(
                filterResponse: filterResponse,
                targetFrequencies: targetFrequencies,
                targetGains: targetGains
            )

            return EQResult(
                filters: filters,
                error: error,
                targetFrequencies: targetFrequencies,
                targetGains: targetGains
            )

        case .full:
            // Extract all parameters: [bellGains, bellQs, shelfQs, log10(bellFreqs), log10(shelfFreqs)]
            // NOTE: shelfGains are FIXED (not in params)
            let bellGains = Array(optimizedParams[0..<nBells])
            let bellQs = Array(optimizedParams[nBells..<(2 * nBells)])
            let shelfQs = Array(optimizedParams[(2 * nBells)..<(2 * nBells + nShelves)])
            // Convert log-frequencies back to linear
            let bellFreqs = Array(optimizedParams[(2 * nBells + nShelves)..<(2 * nBells + nShelves + nBells)]).map { pow(10, $0) }
            let shelfFreqs = Array(optimizedParams[(2 * nBells + nShelves + nBells)...]).map { pow(10, $0) }
            let shelfGains = shelves.map { $0.gain }  // FIXED gains from anchor points

            // Build bell filters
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

            // Build shelf filters with optimized frequencies and Q
            for i in 0..<nShelves {
                let shelfType: FilterType = shelves[i].type == "low" ? .lowShelf : .highShelf
                filters.append(EQFilter(
                    filterType: shelfType,
                    frequency: BiquadMath.clampFrequency(shelfFreqs[i]),
                    gainDB: shelfGains[i],
                    qFactor: shelfQs[i],
                    colorIndex: colorIndex
                ))
                colorIndex += 1
            }

            // Calculate error using shared calculator (same as recalculatedError)
            let filterResponse = EQResponseCalculator(filters: filters).combinedResponse(at: EQErrorCalculator.evalFrequencies)
            let error = EQErrorCalculator.calculateRMSE(
                filterResponse: filterResponse,
                targetFrequencies: targetFrequencies,
                targetGains: targetGains
            )

            return EQResult(
                filters: filters,
                error: error,
                targetFrequencies: targetFrequencies,
                targetGains: targetGains
            )
        }
    }

    /// Perform a single stage of optimization
    private func optimizeSingleStage(
        bells: [(freq: Double, gain: Double, q: Double)],
        shelves: [(freq: Double, gain: Double, q: Double, type: String)],
        targetFrequencies: [Double],
        targetGains: [Double],
        stage: OptimizationStage,
        warmStart: Stage1Result? = nil,
        onProgress: ProgressCallback? = nil
    ) async throws -> EQResult {

        // Build fitting targets with anchor points at 20Hz and 22kHz
        // Add interpolated points between audiogram frequencies to prevent overfitting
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

        // Create target response curve
        let targetResponse = interpolateResponse(
            evalFrequencies: evalFrequencies,
            targetFrequencies: fitFrequencies,
            targetGains: fitGains
        )

        let nBells = bells.count
        let nShelves = shelves.count

        // Build parameters based on stage
        let (params, lowerBounds, upperBounds, shelfData) = buildStageParameters(
            bells: bells,
            shelves: shelves,
            stage: stage,
            warmStart: warmStart,
            frequencyLimits: (low: targetFrequencies.first ?? 250, high: targetFrequencies.last ?? 8000)
        )

        // Constraint: shelves must pass through audiogram endpoints (both stages)
        let constraintPoints: [(freq: Double, gain: Double)] = [
            (freq: targetFrequencies.first ?? 250, gain: targetGains.first ?? 0),  // Low shelf -> first point
            (freq: targetFrequencies.last ?? 8000, gain: targetGains.last ?? 0)    // High shelf -> last point
        ]

        // Iteration counts
        let maxIter = stage == .shelfOnly ? 500 : 2000
        let stageNum = stage == .shelfOnly ? 1 : 2

        // Create progress handler that builds EQResult from intermediate params
        let progressHandler: ((Int, Int, [Double]) -> Void)? = onProgress.map { callback in
            { iteration, maxIterations, intermediateParams in
                let result = self.buildEQResult(
                    optimizedParams: intermediateParams,
                    bells: bells,
                    shelves: shelves,
                    shelfData: shelfData,
                    stage: stage,
                    targetResponse: targetResponse,
                    targetFrequencies: targetFrequencies,
                    targetGains: targetGains
                )
                let progress = OptimizationProgress(
                    result: result,
                    iteration: iteration,
                    maxIterations: maxIterations,
                    stage: stageNum
                )
                callback(progress)
            }
        }

        // Run optimization with Adam
        let optimizedParams = adam(
            initialParams: params,
            lowerBounds: lowerBounds,
            upperBounds: upperBounds,
            targetResponse: targetResponse,
            nBells: nBells,
            nShelves: nShelves,
            shelfData: shelfData,
            stage: stage,
            constraintPoints: constraintPoints,
            constraintWeight: shelfConstraintWeight,
            maxIterations: maxIter,
            onProgress: progressHandler
        )

        // Extract and build results based on stage
        return buildEQResult(
            optimizedParams: optimizedParams,
            bells: bells,
            shelves: shelves,
            shelfData: shelfData,
            stage: stage,
            targetResponse: targetResponse,
            targetFrequencies: targetFrequencies,
            targetGains: targetGains
        )
    }

    // MARK: - Adam Optimizer

    private func adam(
        initialParams: [Double],
        lowerBounds: [Double],
        upperBounds: [Double],
        targetResponse: [Double],
        nBells: Int,
        nShelves: Int,
        shelfData: [(freq: Double, gain: Double, q: Double, type: String)],
        stage: OptimizationStage,
        constraintPoints: [(freq: Double, gain: Double)] = [],
        constraintWeight: Double = 0,
        learningRate: Double = 0.1,
        maxIterations: Int = 1000,
        tolerance: Double = 1e-7,
        onProgress: ((Int, Int, [Double]) -> Void)? = nil,
        progressInterval: Int = 20
    ) -> [Double] {
        var params = initialParams
        let n = params.count
        let epsilon = 1e-6      // For numerical gradient
        let adamEps = 1e-8      // For Adam denominator stability
        let beta1 = 0.9         // First moment decay
        let beta2 = 0.999       // Second moment decay

        // Adam moment estimates
        var m = [Double](repeating: 0, count: n)  // First moment (mean)
        var v = [Double](repeating: 0, count: n)  // Second moment (variance)

        var prevLoss = Double.infinity

        // Report initial state
        onProgress?(0, maxIterations, params)

        for t in 1...maxIterations {
            // Calculate current loss
            let currentLoss = objectiveFunction(
                params: params,
                targetResponse: targetResponse,
                nBells: nBells,
                nShelves: nShelves,
                shelfData: shelfData,
                stage: stage,
                constraintPoints: constraintPoints,
                constraintWeight: constraintWeight
            )

            // Check convergence
            if abs(prevLoss - currentLoss) < tolerance {
                // Report final state before breaking
                onProgress?(maxIterations, maxIterations, params)
                break
            }
            prevLoss = currentLoss

            // Calculate numerical gradient
            var gradient = [Double](repeating: 0, count: n)
            for i in 0..<n {
                var perturbedParams = params
                perturbedParams[i] += epsilon
                let perturbedLoss = objectiveFunction(
                    params: perturbedParams,
                    targetResponse: targetResponse,
                    nBells: nBells,
                    nShelves: nShelves,
                    shelfData: shelfData,
                    stage: stage,
                    constraintPoints: constraintPoints,
                    constraintWeight: constraintWeight
                )
                gradient[i] = (perturbedLoss - currentLoss) / epsilon
            }

            // Adam update
            let tDouble = Double(t)
            for i in 0..<n {
                // Update biased first moment estimate
                m[i] = beta1 * m[i] + (1 - beta1) * gradient[i]
                // Update biased second moment estimate
                v[i] = beta2 * v[i] + (1 - beta2) * gradient[i] * gradient[i]

                // Bias-corrected estimates
                let mHat = m[i] / (1 - pow(beta1, tDouble))
                let vHat = v[i] / (1 - pow(beta2, tDouble))

                // Update parameter
                params[i] -= learningRate * mHat / (sqrt(vHat) + adamEps)

                // Apply bounds
                params[i] = max(lowerBounds[i], min(upperBounds[i], params[i]))
            }

            // Report progress every N iterations
            if t % progressInterval == 0 {
                onProgress?(t, maxIterations, params)
            }
        }

        // Final progress report (100%)
        onProgress?(maxIterations, maxIterations, params)

        return params
    }

    // Keep gradient descent as fallback
    private func gradientDescent(
        initialParams: [Double],
        lowerBounds: [Double],
        upperBounds: [Double],
        targetResponse: [Double],
        nBells: Int,
        nShelves: Int,
        shelfData: [(freq: Double, gain: Double, q: Double, type: String)],
        stage: OptimizationStage,
        constraintPoints: [(freq: Double, gain: Double)] = [],
        constraintWeight: Double = 0,
        learningRate: Double = 0.5,
        maxIterations: Int = 1000,
        tolerance: Double = 1e-6
    ) -> [Double] {
        var params = initialParams
        let epsilon = 1e-6
        var prevLoss = Double.infinity

        var lr = learningRate

        for iteration in 0..<maxIterations {
            let currentLoss = objectiveFunction(
                params: params,
                targetResponse: targetResponse,
                nBells: nBells,
                nShelves: nShelves,
                shelfData: shelfData,
                stage: stage,
                constraintPoints: constraintPoints,
                constraintWeight: constraintWeight
            )

            if abs(prevLoss - currentLoss) < tolerance {
                break
            }

            if currentLoss > prevLoss {
                lr *= 0.5
            }
            prevLoss = currentLoss

            var gradient = [Double](repeating: 0, count: params.count)
            for i in 0..<params.count {
                var perturbedParams = params
                perturbedParams[i] += epsilon
                let perturbedLoss = objectiveFunction(
                    params: perturbedParams,
                    targetResponse: targetResponse,
                    nBells: nBells,
                    nShelves: nShelves,
                    shelfData: shelfData,
                    stage: stage,
                    constraintPoints: constraintPoints,
                    constraintWeight: constraintWeight
                )
                gradient[i] = (perturbedLoss - currentLoss) / epsilon
            }

            let gradientNorm = sqrt(gradient.map { $0 * $0 }.reduce(0, +))
            let maxGradNorm = 10.0
            let scale = gradientNorm > maxGradNorm ? maxGradNorm / gradientNorm : 1.0

            for i in 0..<params.count {
                params[i] -= lr * gradient[i] * scale
                params[i] = max(lowerBounds[i], min(upperBounds[i], params[i]))
            }

            if iteration % 100 == 0 && iteration > 0 {
                lr *= 0.9
            }
        }

        return params
    }

    // MARK: - L-BFGS-B Optimizer

    private func lbfgsb(
        initialParams: [Double],
        lowerBounds: [Double],
        upperBounds: [Double],
        targetResponse: [Double],
        nBells: Int,
        nShelves: Int,
        shelfData: [(freq: Double, gain: Double, q: Double, type: String)],
        stage: OptimizationStage,
        constraintPoints: [(freq: Double, gain: Double)] = [],
        constraintWeight: Double = 0,
        maxIterations: Int = 100,
        tolerance: Double = 1e-6,
        memorySize: Int = 10
    ) -> [Double] {
        let n = initialParams.count
        var x = initialParams
        let epsilon = 1e-7  // For numerical gradient

        // History for L-BFGS (stores last m corrections)
        var sHistory: [[Double]] = []  // s_k = x_{k+1} - x_k
        var yHistory: [[Double]] = []  // y_k = g_{k+1} - g_k
        var rhoHistory: [Double] = []  // rho_k = 1 / (y_k · s_k)

        // Helper: compute numerical gradient
        func computeGradient(_ params: [Double]) -> [Double] {
            let f0 = objectiveFunction(
                params: params,
                targetResponse: targetResponse,
                nBells: nBells,
                nShelves: nShelves,
                shelfData: shelfData,
                stage: stage,
                constraintPoints: constraintPoints,
                constraintWeight: constraintWeight
            )
            var grad = [Double](repeating: 0, count: n)
            for i in 0..<n {
                var p = params
                p[i] += epsilon
                let f1 = objectiveFunction(
                    params: p,
                    targetResponse: targetResponse,
                    nBells: nBells,
                    nShelves: nShelves,
                    shelfData: shelfData,
                    stage: stage,
                    constraintPoints: constraintPoints,
                    constraintWeight: constraintWeight
                )
                grad[i] = (f1 - f0) / epsilon
            }
            return grad
        }

        // Helper: project onto bounds
        func projectOnBounds(_ params: [Double]) -> [Double] {
            return zip(zip(params, lowerBounds), upperBounds).map { arg in
                let ((val, lb), ub) = arg
                return max(lb, min(ub, val))
            }
        }

        // Helper: dot product
        func dot(_ a: [Double], _ b: [Double]) -> Double {
            return zip(a, b).map(*).reduce(0, +)
        }

        // Helper: vector subtraction
        func subtract(_ a: [Double], _ b: [Double]) -> [Double] {
            return zip(a, b).map(-)
        }

        // Helper: vector addition
        func add(_ a: [Double], _ b: [Double]) -> [Double] {
            return zip(a, b).map(+)
        }

        // Helper: scalar multiply
        func scale(_ s: Double, _ v: [Double]) -> [Double] {
            return v.map { $0 * s }
        }

        var g = computeGradient(x)
        var prevLoss = Double.infinity

        for iteration in 0..<maxIterations {
            let currentLoss = objectiveFunction(
                params: x,
                targetResponse: targetResponse,
                nBells: nBells,
                nShelves: nShelves,
                shelfData: shelfData,
                stage: stage,
                constraintPoints: constraintPoints,
                constraintWeight: constraintWeight
            )

            // Check convergence
            let gradNorm = sqrt(dot(g, g))
            if gradNorm < tolerance || abs(prevLoss - currentLoss) < tolerance {
                break
            }
            prevLoss = currentLoss

            // L-BFGS two-loop recursion to compute search direction
            var q = g
            let m = sHistory.count
            var alpha = [Double](repeating: 0, count: m)

            // First loop (backward)
            for i in stride(from: m - 1, through: 0, by: -1) {
                alpha[i] = rhoHistory[i] * dot(sHistory[i], q)
                q = subtract(q, scale(alpha[i], yHistory[i]))
            }

            // Initial Hessian approximation (scaled identity)
            var r: [Double]
            if m > 0 {
                let yk = yHistory[m - 1]
                let sk = sHistory[m - 1]
                let gamma = dot(sk, yk) / dot(yk, yk)
                r = scale(gamma, q)
            } else {
                r = q  // First iteration: use gradient directly
            }

            // Second loop (forward)
            for i in 0..<m {
                let beta = rhoHistory[i] * dot(yHistory[i], r)
                r = add(r, scale(alpha[i] - beta, sHistory[i]))
            }

            // Search direction (negative of r)
            let direction = scale(-1.0, r)

            // Line search with backtracking (Armijo condition)
            var stepSize = 1.0
            let c1 = 1e-4
            let dirDotGrad = dot(direction, g)

            var xNew = projectOnBounds(add(x, scale(stepSize, direction)))
            var fNew = objectiveFunction(
                params: xNew,
                targetResponse: targetResponse,
                nBells: nBells,
                nShelves: nShelves,
                shelfData: shelfData,
                stage: stage,
                constraintPoints: constraintPoints,
                constraintWeight: constraintWeight
            )

            var lineSearchIter = 0
            while fNew > currentLoss + c1 * stepSize * dirDotGrad && lineSearchIter < 20 {
                stepSize *= 0.5
                xNew = projectOnBounds(add(x, scale(stepSize, direction)))
                fNew = objectiveFunction(
                    params: xNew,
                    targetResponse: targetResponse,
                    nBells: nBells,
                    nShelves: nShelves,
                    shelfData: shelfData,
                    stage: stage,
                    constraintPoints: constraintPoints,
                    constraintWeight: constraintWeight
                )
                lineSearchIter += 1
            }

            // Update position
            let s = subtract(xNew, x)
            x = xNew

            // Compute new gradient
            let gNew = computeGradient(x)
            let y = subtract(gNew, g)
            g = gNew

            // Update history (only if curvature condition satisfied)
            let ys = dot(y, s)
            if ys > 1e-10 {
                if sHistory.count >= memorySize {
                    sHistory.removeFirst()
                    yHistory.removeFirst()
                    rhoHistory.removeFirst()
                }
                sHistory.append(s)
                yHistory.append(y)
                rhoHistory.append(1.0 / ys)
            }
        }

        return x
    }

    // MARK: - Objective Function

    private func objectiveFunction(
        params: [Double],
        targetResponse: [Double],
        nBells: Int,
        nShelves: Int,
        shelfData: [(freq: Double, gain: Double, q: Double, type: String)],
        stage: OptimizationStage,
        constraintPoints: [(freq: Double, gain: Double)],  // Points shelf must pass through
        constraintWeight: Double  // How strongly to enforce (0 = off)
    ) -> Double {

        let bellGains: [Double]
        let bellFreqs: [Double]
        let bellQs: [Double]
        let shelfGains: [Double]
        let shelfFreqs: [Double]
        let shelfQs: [Double]

        switch stage {
        case .shelfOnly:
            // Stage 1: Q and log10(frequencies) only - gains are FIXED
            // Params: [shelfQs, log10(shelfFreqs)]
            bellGains = []
            bellFreqs = []
            bellQs = []
            shelfGains = shelfData.map { $0.gain }  // FIXED gains from anchor points
            shelfQs = Array(params[0..<nShelves])
            // Convert log-frequencies back to linear
            shelfFreqs = Array(params[nShelves...]).map { pow(10, $0) }

        case .full:
            // Stage 2: [bellGains, bellQs, shelfQs, log10(bellFreqs), log10(shelfFreqs)]
            // NOTE: shelfGains are FIXED (not in params)
            bellGains = Array(params[0..<nBells])
            bellQs = Array(params[nBells..<(2 * nBells)])
            shelfQs = Array(params[(2 * nBells)..<(2 * nBells + nShelves)])
            // Convert log-frequencies back to linear
            bellFreqs = Array(params[(2 * nBells + nShelves)..<(2 * nBells + nShelves + nBells)]).map { pow(10, $0) }
            shelfFreqs = Array(params[(2 * nBells + nShelves + nBells)...]).map { pow(10, $0) }
            shelfGains = shelfData.map { $0.gain }  // FIXED gains from anchor points
        }

        // Calculate current response (using LINEAR frequencies)
        let currentResponse = calculateCombinedResponse(
            bellGains: bellGains,
            bellFreqs: bellFreqs,
            bellQs: bellQs,
            shelfGains: shelfGains,
            shelfFreqs: shelfFreqs,
            shelfQs: shelfQs,
            shelfData: shelfData,
            stage: stage
        )

        // Overall shape RMSE
        let shapeRMSE = calculateRMSE(currentResponse, targetResponse)

        // Q penalty (only for bells in Stage 2)
        let qPenalty = stage == .full ? bellQs.map { max(0, $0 - 4) }.reduce(0, +) * 0.1 : 0

        // Gain penalty (prefer smaller corrections)
        let gainPenalty = (
            bellGains.map { pow(abs($0), 1.5) }.reduce(0, +) +
            shelfGains.map { pow(abs($0), 1.5) }.reduce(0, +)
        ) * 0.02

        // Constraint penalty: shelf must pass through specific points
        var constraintPenalty = 0.0
        if constraintWeight > 0 && !constraintPoints.isEmpty {
            for constraint in constraintPoints {
                // Calculate shelf-only response at constraint frequency
                let shelfResponse = calculateShelfResponseAt(
                    frequency: constraint.freq,
                    shelfGains: shelfGains,
                    shelfFreqs: shelfFreqs,
                    shelfQs: shelfQs,
                    shelfData: shelfData
                )
                let error = shelfResponse - constraint.gain
                constraintPenalty += error * error
            }
            constraintPenalty *= constraintWeight
        }

        // Clustering penalty: discourage bells from getting too close together
        var clusteringPenalty = 0.0
        if stage == .full && bellFreqs.count > 1 {
            let minSeparation = log10(2.0) / 3  // ~1/3 octave in log space
            for i in 0..<bellFreqs.count {
                for j in (i + 1)..<bellFreqs.count {
                    let logDist = abs(log10(bellFreqs[i]) - log10(bellFreqs[j]))
                    if logDist < minSeparation {
                        // Quadratic penalty grows as filters get closer
                        clusteringPenalty += pow(minSeparation - logDist, 2)
                    }
                }
            }
            clusteringPenalty *= 50.0  // Weight to make it significant
        }

        return shapeRMSE * 4.0 + qPenalty + gainPenalty + constraintPenalty + clusteringPenalty
    }

    // MARK: - Response Calculation

    private func calculateCombinedResponse(
        bellGains: [Double],
        bellFreqs: [Double],
        bellQs: [Double],
        shelfGains: [Double],
        shelfFreqs: [Double],  // NEW - passed in (not from shelfData)
        shelfQs: [Double],     // NEW - passed in (not from shelfData)
        shelfData: [(freq: Double, gain: Double, q: Double, type: String)],
        stage: OptimizationStage  // NEW - skip bells in Stage 1
    ) -> [Double] {
        var total = [Double](repeating: 0, count: evalFrequencies.count)

        // Add bell responses (only in Stage 2)
        if stage == .full {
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
        }

        // Add shelf responses (both stages)
        for i in 0..<shelfGains.count {
            let shelfType: FilterType = shelfData[i].type == "low" ? .lowShelf : .highShelf
            let response = BiquadMath.filterResponse(
                filterType: shelfType,
                frequency: shelfFreqs[i],  // NEW - use passed-in frequency
                gainDB: shelfGains[i],
                qFactor: shelfQs[i],      // NEW - use passed-in Q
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

    /// Calculate combined shelf response at a single frequency (for constraint checking)
    private func calculateShelfResponseAt(
        frequency: Double,
        shelfGains: [Double],
        shelfFreqs: [Double],
        shelfQs: [Double],
        shelfData: [(freq: Double, gain: Double, q: Double, type: String)]
    ) -> Double {
        var total = 0.0
        for i in 0..<shelfGains.count {
            let shelfType: FilterType = shelfData[i].type == "low" ? .lowShelf : .highShelf
            let response = BiquadMath.filterResponse(
                filterType: shelfType,
                frequency: shelfFreqs[i],
                gainDB: shelfGains[i],
                qFactor: shelfQs[i],
                evalFrequencies: [frequency],
                sampleRate: sampleRate
            )
            total += response[0]
        }
        return total
    }

    /// Create bell filters spaced evenly (in log space) between shelf frequencies
    private func createBellsBetween(
        lowFreq: Double,
        highFreq: Double,
        count: Int,
        targetFrequencies: [Double],
        targetGains: [Double]
    ) -> [(freq: Double, gain: Double, q: Double)] {
        guard count > 0 else { return [] }

        let logLow = log10(lowFreq)
        let logHigh = log10(highFreq)

        // 1 bell: place in the middle (log space)
        if count == 1 {
            let freq = pow(10, (logLow + logHigh) / 2)
            let gain = linearInterpolate(x: freq, xValues: targetFrequencies, yValues: targetGains)
            return [(freq: freq, gain: gain, q: 1.0)]
        }

        // 2+ bells: place first at lowFreq, last at highFreq, rest evenly between
        var bells: [(freq: Double, gain: Double, q: Double)] = []

        for i in 0..<count {
            let freq: Double
            if i == 0 {
                freq = lowFreq
            } else if i == count - 1 {
                freq = highFreq
            } else {
                // Distribute remaining bells evenly between first and last
                let t = Double(i) / Double(count - 1)
                freq = pow(10, logLow + t * (logHigh - logLow))
            }
            let gain = linearInterpolate(x: freq, xValues: targetFrequencies, yValues: targetGains)
            bells.append((freq: freq, gain: gain, q: 1.0))
        }

        return bells
    }
}
