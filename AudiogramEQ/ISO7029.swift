import Foundation

/// ISO 7029:2017 Age-Related Hearing Loss Calculator
/// Based on: Kurakata, K. (2022). Re-estimated normal hearing threshold levels 
/// for pure tones using the calculation procedure of ISO 7029:2017.

public enum Gender: String, CaseIterable {
    case male = "Male"
    case female = "Female"
}

public struct AudiogramResult {
    public let frequencies: [Double]
    public let thresholdDeviation: [Double]  // dB deviation from age 18 baseline
    public let age: Double
    public let gender: Gender
    
    public init(frequencies: [Double], thresholdDeviation: [Double], age: Double, gender: Gender) {
        self.frequencies = frequencies
        self.thresholdDeviation = thresholdDeviation
        self.age = age
        self.gender = gender
    }
}

public struct StandardDeviationResult {
    public let frequencies: [Double]
    public let upperSD: [Double]  // Standard deviation above median
    public let lowerSD: [Double]  // Standard deviation below median
    public let age: Double
    public let gender: Gender
    
    public init(frequencies: [Double], upperSD: [Double], lowerSD: [Double], age: Double, gender: Gender) {
        self.frequencies = frequencies
        self.upperSD = upperSD
        self.lowerSD = lowerSD
        self.age = age
        self.gender = gender
    }
}

public struct PercentileResult {
    public let frequencies: [Double]
    public let thresholdDeviation: [Double]  // dB deviation at specified percentile
    public let percentile: Double  // 0.05 to 0.95
    public let age: Double
    public let gender: Gender
    
    public init(frequencies: [Double], thresholdDeviation: [Double], percentile: Double, age: Double, gender: Gender) {
        self.frequencies = frequencies
        self.thresholdDeviation = thresholdDeviation
        self.percentile = percentile
        self.age = age
        self.gender = gender
    }
}

public struct ISO7029 {
    
    // MARK: - Standard Frequencies (125-8000 Hz)
    // Formula: ΔH_md,Y = a_md × (Y - 18)^b_md
    
    private static let frequencies: [Double] = [125, 250, 500, 750, 1000, 1500, 2000, 3000, 4000, 6000, 8000]
    
    private static let maleCoefficients: [(a: Double, b: Double)] = [
        (2.867e-6, 3.767),  // 125 Hz
        (6.397e-5, 2.995),  // 250 Hz
        (9.553e-5, 2.900),  // 500 Hz
        (1.517e-4, 2.814),  // 750 Hz
        (2.757e-4, 2.699),  // 1000 Hz
        (7.873e-4, 2.498),  // 1500 Hz
        (1.670e-3, 2.358),  // 2000 Hz
        (4.194e-3, 2.196),  // 3000 Hz
        (6.988e-3, 2.115),  // 4000 Hz
        (1.158e-2, 2.050),  // 6000 Hz
        (1.430e-2, 2.037)   // 8000 Hz
    ]
    
    private static let femaleCoefficients: [(a: Double, b: Double)] = [
        (3.876e-4, 2.562),  // 125 Hz
        (1.061e-3, 2.339),  // 250 Hz
        (1.783e-3, 2.241),  // 500 Hz
        (1.718e-3, 2.273),  // 750 Hz
        (1.496e-3, 2.327),  // 1000 Hz
        (1.208e-3, 2.414),  // 1500 Hz
        (1.113e-3, 2.463),  // 2000 Hz
        (1.233e-3, 2.485),  // 3000 Hz
        (1.583e-3, 2.461),  // 4000 Hz
        (2.838e-3, 2.374),  // 6000 Hz
        (4.915e-3, 2.281)   // 8000 Hz
    ]
    
    // MARK: - Extended High Frequencies (9000-12500 Hz)
    // Formula: H_md,Y = a_md × (Y - 22)^b_md
    
    private static let ehfFrequencies: [Double] = [9000, 10000, 11200, 12500]
    
    private static let maleEHFCoefficients: [(a: Double, b: Double)] = [
        (5.567e-2, 1.787),  // 9000 Hz
        (9.406e-2, 1.673),  // 10000 Hz
        (2.318e-1, 1.470),  // 11200 Hz
        (7.879e-1, 1.182)   // 12500 Hz
    ]
    
    private static let femaleEHFCoefficients: [(a: Double, b: Double)] = [
        (3.575e-2, 1.872),  // 9000 Hz
        (1.042e-1, 1.628),  // 10000 Hz
        (3.766e-1, 1.337),  // 11200 Hz
        (1.158, 1.072)      // 12500 Hz
    ]
    
    // MARK: - Standard Deviation Coefficients
    // Formula: s = c0 + c1*(Y-18) + c2*(Y-18)^2 + c3*(Y-18)^3 + c4*(Y-18)^4 + c5*(Y-18)^5
    
    private static let sdUpperMale: [[Double]] = [
        [4.965, 1.956e-1, -3.520e-2, 1.565e-3, -2.603e-5, 1.545e-7],  // 125 Hz
        [5.503, 2.543e-1, -3.974e-2, 1.659e-3, -2.660e-5, 1.530e-7],  // 250 Hz
        [5.175, 2.961e-1, -4.107e-2, 1.725e-3, -2.780e-5, 1.591e-7],  // 500 Hz
        [4.822, 3.096e-1, -4.070e-2, 1.762e-3, -2.891e-5, 1.661e-7],  // 750 Hz
        [4.509, 3.301e-1, -4.117e-2, 1.828e-3, -3.050e-5, 1.761e-7],  // 1000 Hz
        [4.221, 3.163e-1, -3.700e-2, 1.728e-3, -2.941e-5, 1.686e-7],  // 1500 Hz
        [4.077, 3.254e-1, -3.666e-2, 1.796e-3, -3.151e-5, 1.831e-7],  // 2000 Hz
        [4.225, 2.770e-1, -2.867e-2, 1.533e-3, -2.713e-5, 1.490e-7],  // 3000 Hz
        [4.486, 2.688e-1, -2.681e-2, 1.550e-3, -2.844e-5, 1.570e-7],  // 4000 Hz
        [5.262, 2.360e-1, -2.068e-2, 1.374e-3, -2.580e-5, 1.318e-7],  // 6000 Hz
        [6.174, 2.296e-1, -2.155e-2, 1.588e-3, -3.220e-5, 1.819e-7]   // 8000 Hz
    ]
    
    private static let sdLowerMale: [[Double]] = [
        [3.494, -1.893e-2, -9.848e-4, 2.082e-4, -5.408e-6, 4.255e-8],  // 125 Hz
        [3.435, 1.172e-1, -8.945e-3, 4.040e-4, -7.663e-6, 5.087e-8],   // 250 Hz
        [3.685, 1.689e-1, -1.575e-2, 6.569e-4, -1.132e-5, 6.980e-8],   // 500 Hz
        [3.902, 1.643e-1, -1.798e-2, 7.634e-4, -1.277e-5, 7.622e-8],   // 750 Hz
        [4.068, 1.466e-1, -1.775e-2, 7.625e-4, -1.241e-5, 7.191e-8],   // 1000 Hz
        [4.276, 1.307e-1, -1.836e-2, 8.069e-4, -1.269e-5, 7.020e-8],   // 1500 Hz
        [4.382, 1.271e-1, -1.886e-2, 8.341e-4, -1.263e-5, 6.593e-8],   // 2000 Hz
        [4.446, 1.383e-1, -2.011e-2, 9.088e-4, -1.361e-5, 6.938e-8],   // 3000 Hz
        [4.453, 1.474e-1, -1.951e-2, 8.800e-4, -1.249e-5, 5.732e-8],   // 4000 Hz
        [4.284, 2.098e-1, -2.147e-2, 9.644e-4, -1.379e-5, 6.380e-8],   // 6000 Hz
        [4.092, 2.506e-1, -2.031e-2, 9.130e-4, -1.265e-5, 5.265e-8]    // 8000 Hz
    ]
    
    private static let sdUpperFemale: [[Double]] = [
        [5.009, -8.185e-2, 4.072e-3, 6.389e-5, -4.860e-6, 5.990e-8],   // 125 Hz
        [4.949, 1.326e-1, -8.887e-3, 3.354e-4, -6.584e-6, 5.491e-8],   // 250 Hz
        [4.776, 2.059e-1, -1.592e-2, 5.356e-4, -7.942e-6, 4.932e-8],   // 500 Hz
        [4.641, 2.082e-1, -1.760e-2, 5.943e-4, -7.896e-6, 4.089e-8],   // 750 Hz
        [4.549, 2.236e-1, -2.128e-2, 7.688e-4, -1.045e-5, 5.175e-8],   // 1000 Hz
        [4.532, 2.014e-1, -2.129e-2, 8.047e-4, -1.031e-5, 4.245e-8],   // 1500 Hz
        [4.560, 1.925e-1, -2.213e-2, 8.869e-4, -1.146e-5, 4.438e-8],   // 2000 Hz
        [4.699, 1.984e-1, -2.441e-2, 1.062e-3, -1.446e-5, 5.712e-8],   // 3000 Hz
        [4.907, 1.980e-1, -2.427e-2, 1.111e-3, -1.533e-5, 5.804e-8],   // 4000 Hz
        [5.417, 2.067e-1, -2.271e-2, 1.101e-3, -1.473e-5, 4.284e-8],   // 6000 Hz
        [5.851, 2.564e-1, -2.491e-2, 1.264e-3, -1.842e-5, 6.656e-8]    // 8000 Hz
    ]
    
    private static let sdLowerFemale: [[Double]] = [
        [3.819, -8.054e-2, 1.166e-2, -4.654e-4, 6.917e-6, -3.043e-8],  // 125 Hz
        [3.436, 6.505e-2, 4.899e-3, -3.698e-4, 7.354e-6, -4.204e-8],   // 250 Hz
        [3.216, 1.775e-1, -4.174e-3, -9.861e-5, 4.163e-6, -2.980e-8],  // 500 Hz
        [3.211, 1.999e-1, -6.761e-3, -1.724e-5, 3.394e-6, -2.884e-8],  // 750 Hz
        [3.231, 2.159e-1, -9.031e-3, 6.078e-5, 2.655e-6, -2.856e-8],   // 1000 Hz
        [3.362, 2.003e-1, -8.707e-3, 5.035e-5, 3.482e-6, -3.895e-8],   // 1500 Hz
        [3.479, 2.001e-1, -1.045e-2, 1.587e-4, 1.635e-6, -2.939e-8],   // 2000 Hz
        [3.709, 1.767e-1, -8.872e-3, 9.654e-5, 3.887e-6, -5.422e-8],   // 3000 Hz
        [3.889, 1.734e-1, -1.033e-2, 2.293e-4, 1.207e-6, -3.746e-8],   // 4000 Hz
        [4.252, 1.397e-1, -7.469e-3, 1.754e-4, 2.592e-6, -5.340e-8],   // 6000 Hz
        [4.530, 1.517e-1, -1.043e-2, 4.235e-4, -2.899e-6, -1.420e-8]   // 8000 Hz
    ]
    
    // MARK: - Public API
    
    /// Calculate median hearing threshold deviation from 18-year-old baseline
    /// - Parameters:
    ///   - age: Age in years (18 to 80)
    ///   - gender: Male or female
    ///   - includeEHF: Include extended high frequencies (9-12.5 kHz), requires age >= 22
    /// - Returns: AudiogramResult with frequencies and threshold deviations in dB
    public static func getAudiogram(age: Double, gender: Gender, includeEHF: Bool = false) -> AudiogramResult {
        precondition(age >= 18 && age <= 80, "Age must be between 18 and 80 years")
        
        let standardThresholds = calculateStandardFrequencies(age: age, gender: gender)
        
        if !includeEHF || age < 22 {
            return AudiogramResult(
                frequencies: frequencies,
                thresholdDeviation: standardThresholds,
                age: age,
                gender: gender
            )
        }
        
        let ehfThresholds = calculateExtendedHighFrequencies(age: age, gender: gender)
        
        return AudiogramResult(
            frequencies: frequencies + ehfFrequencies,
            thresholdDeviation: standardThresholds + ehfThresholds,
            age: age,
            gender: gender
        )
    }
    
    /// Get threshold deviation at a specific frequency (with linear interpolation)
    /// - Parameters:
    ///   - age: Age in years (18 to 80)
    ///   - frequency: Frequency in Hz
    ///   - gender: Male or female
    /// - Returns: Threshold deviation in dB
    public static func getThresholdAt(age: Double, frequency: Double, gender: Gender) -> Double {
        precondition(age >= 18 && age <= 80, "Age must be between 18 and 80 years")
        
        let audiogram = getAudiogram(age: age, gender: gender, includeEHF: true)
        
        // Exact frequency match
        if let index = audiogram.frequencies.firstIndex(of: frequency) {
            return audiogram.thresholdDeviation[index]
        }
        
        // Linear interpolation
        return interpolate(
            x: frequency,
            xValues: audiogram.frequencies,
            yValues: audiogram.thresholdDeviation
        )
    }
    
    /// Calculate standard deviations for threshold distribution
    /// - Parameters:
    ///   - age: Age in years (18 to 80)
    ///   - gender: Male or female
    /// - Returns: StandardDeviationResult with upper and lower standard deviations
    public static func getStandardDeviation(age: Double, gender: Gender) -> StandardDeviationResult {
        precondition(age >= 18 && age <= 80, "Age must be between 18 and 80 years")
        
        let sdUpper = gender == .male ? sdUpperMale : sdUpperFemale
        let sdLower = gender == .male ? sdLowerMale : sdLowerFemale
        
        let ageDiff = max(0, age - 18)
        
        var upperResults: [Double] = []
        var lowerResults: [Double] = []
        
        for freqIndex in 0..<frequencies.count {
            let upperCoeffs = sdUpper[freqIndex]
            let lowerCoeffs = sdLower[freqIndex]
            
            // Calculate polynomial: s = c0 + c1*x + c2*x^2 + ... + c5*x^5
            var sUpper = 0.0
            var sLower = 0.0
            
            for power in 0..<6 {
                let agePower = pow(ageDiff, Double(power))
                sUpper += upperCoeffs[power] * agePower
                sLower += lowerCoeffs[power] * agePower
            }
            
            upperResults.append(sUpper)
            lowerResults.append(sLower)
        }
        
        return StandardDeviationResult(
            frequencies: frequencies,
            upperSD: upperResults,
            lowerSD: lowerResults,
            age: age,
            gender: gender
        )
    }
    
    /// Calculate hearing threshold at a specific percentile
    /// - Parameters:
    ///   - age: Age in years (18 to 80)
    ///   - percentile: Percentile from 0.05 to 0.95 (e.g., 0.25 for 25th percentile)
    ///   - gender: Male or female
    /// - Returns: PercentileResult with threshold deviations at specified percentile
    ///
    /// Formula:
    /// - For Q ≤ 0.50: ΔH_Q,Y = ΔH_md,Y - k*s_lower
    /// - For Q > 0.50: ΔH_Q,Y = ΔH_md,Y + k*s_upper
    /// where k is the Gaussian distribution multiplier
    public static func getPercentile(age: Double, percentile: Double, gender: Gender) -> PercentileResult {
        precondition(age >= 18 && age <= 80, "Age must be between 18 and 80 years")
        precondition(percentile >= 0.05 && percentile <= 0.95, "Percentile must be between 0.05 and 0.95")
        
        // Get median thresholds
        let audiogram = getAudiogram(age: age, gender: gender, includeEHF: false)
        let medianThresholds = audiogram.thresholdDeviation
        
        // Get standard deviations
        let sdResult = getStandardDeviation(age: age, gender: gender)
        
        var percentileThresholds: [Double] = []
        
        for i in 0..<frequencies.count {
            let median = medianThresholds[i]
            
            if percentile <= 0.5 {
                // Below median (better hearing) - use lower SD
                let k = gaussianInverse(1.0 - percentile)
                let threshold = median - k * sdResult.lowerSD[i]
                percentileThresholds.append(threshold)
            } else {
                // Above median (worse hearing) - use upper SD
                let k = gaussianInverse(percentile)
                let threshold = median + k * sdResult.upperSD[i]
                percentileThresholds.append(threshold)
            }
        }
        
        return PercentileResult(
            frequencies: frequencies,
            thresholdDeviation: percentileThresholds,
            percentile: percentile,
            age: age,
            gender: gender
        )
    }
    
    // MARK: - Private Helpers
    
    private static func calculateStandardFrequencies(age: Double, gender: Gender) -> [Double] {
        let coefficients = gender == .male ? maleCoefficients : femaleCoefficients
        let ageDiff = max(0, age - 18)
        
        return coefficients.map { coeff in
            coeff.a * pow(ageDiff, coeff.b)
        }
    }
    
    private static func calculateExtendedHighFrequencies(age: Double, gender: Gender) -> [Double] {
        let coefficients = gender == .male ? maleEHFCoefficients : femaleEHFCoefficients
        let ageDiff = max(0, age - 22)
        
        return coefficients.map { coeff in
            coeff.a * pow(ageDiff, coeff.b)
        }
    }
    
    private static func interpolate(x: Double, xValues: [Double], yValues: [Double]) -> Double {
        precondition(xValues.count == yValues.count && xValues.count >= 2, "Invalid interpolation data")
        
        // Find surrounding points
        var lowerIndex = 0
        var upperIndex = xValues.count - 1
        
        for i in 0..<xValues.count {
            if xValues[i] <= x {
                lowerIndex = i
            }
            if xValues[i] >= x && upperIndex == xValues.count - 1 {
                upperIndex = i
                break
            }
        }
        
        if lowerIndex == upperIndex {
            return yValues[lowerIndex]
        }
        
        // Linear interpolation
        let x1 = xValues[lowerIndex]
        let x2 = xValues[upperIndex]
        let y1 = yValues[lowerIndex]
        let y2 = yValues[upperIndex]
        
        let t = (x - x1) / (x2 - x1)
        return y1 + t * (y2 - y1)
    }
    
    /// Inverse of standard normal cumulative distribution function
    /// Approximation using Beasley-Springer-Moro algorithm
    private static func gaussianInverse(_ p: Double) -> Double {
        precondition(p > 0 && p < 1, "Probability must be between 0 and 1")
        
        // Coefficients for rational approximation
        let a = [
            -3.969683028665376e+01,
            2.209460984245205e+02,
            -2.759285104469687e+02,
            1.383577518672690e+02,
            -3.066479806614716e+01,
            2.506628277459239e+00
        ]
        
        let b = [
            -5.447609879822406e+01,
            1.615858368580409e+02,
            -1.556989798598866e+02,
            6.680131188771972e+01,
            -1.328068155288572e+01
        ]
        
        let c = [
            -7.784894002430293e-03,
            -3.223964580411365e-01,
            -2.400758277161838e+00,
            -2.549732539343734e+00,
            4.374664141464968e+00,
            2.938163982698783e+00
        ]
        
        let d = [
            7.784695709041462e-03,
            3.224671290700398e-01,
            2.445134137142996e+00,
            3.754408661907416e+00
        ]
        
        // Define break-points
        let pLow = 0.02425
        let pHigh = 1.0 - pLow
        
        var q: Double
        var r: Double
        var result: Double
        
        if p < pLow {
            // Rational approximation for lower region
            q = sqrt(-2.0 * log(p))
            result = (((((c[0]*q + c[1])*q + c[2])*q + c[3])*q + c[4])*q + c[5]) /
                     ((((d[0]*q + d[1])*q + d[2])*q + d[3])*q + 1.0)
        } else if p <= pHigh {
            // Rational approximation for central region
            q = p - 0.5
            r = q * q
            result = (((((a[0]*r + a[1])*r + a[2])*r + a[3])*r + a[4])*r + a[5])*q /
                     (((((b[0]*r + b[1])*r + b[2])*r + b[3])*r + b[4])*r + 1.0)
        } else {
            // Rational approximation for upper region
            q = sqrt(-2.0 * log(1.0 - p))
            result = -(((((c[0]*q + c[1])*q + c[2])*q + c[3])*q + c[4])*q + c[5]) /
                      ((((d[0]*q + d[1])*q + d[2])*q + d[3])*q + 1.0)
        }
        
        return result
    }
}

// MARK: - Example Usage

func exampleUsage() {
    print("ISO 7029:2017 Hearing Loss Calculator (Swift)")
    print()
    
    // Example 1: Get audiogram for 65-year-old male
    let audiogram = ISO7029.getAudiogram(age: 65, gender: .male, includeEHF: true)
    print(audiogram)
    
    // Example 2: Get threshold at specific frequency
    let threshold4k = ISO7029.getThresholdAt(age: 65, frequency: 4000, gender: .male)
    print("\nThreshold at 4000 Hz for 65-year-old male: \(String(format: "%.1f", threshold4k)) dB")
    
    // Example 3: Get standard deviations
    print("\n\nStandard Deviations at Age 65 (Male):")
    print(String(repeating: "=", count: 60))
    let sdResult = ISO7029.getStandardDeviation(age: 65, gender: .male)
    print(String(format: "%-12s %-20s %-20s", "Freq (Hz)", "Upper SD (dB)", "Lower SD (dB)"))
    print(String(repeating: "-", count: 60))
    
    for i in 0..<sdResult.frequencies.count {
        print(String(format: "%-12.0f %-20.1f %-20.1f", 
                    sdResult.frequencies[i], 
                    sdResult.upperSD[i], 
                    sdResult.lowerSD[i]))
    }
    
    // Example 4: Calculate percentiles
    print("\n\nPercentile Distribution at 4000 Hz (Age 65, Male):")
    print(String(repeating: "=", count: 50))
    print(String(format: "%-15s %s", "Percentile", "Threshold Deviation (dB)"))
    print(String(repeating: "-", count: 50))
    
    let percentiles = [0.10, 0.25, 0.50, 0.75, 0.90]
    for p in percentiles {
        let pResult = ISO7029.getPercentile(age: 65, percentile: p, gender: .male)
        // Find 4000 Hz
        if let idx = pResult.frequencies.firstIndex(of: 4000) {
            print(String(format: "%-15s %.1f", "\(Int(p*100))th", pResult.thresholdDeviation[idx]))
        }
    }
    
    // Example 5: Full percentile results at all frequencies
    print("\n\n25th and 75th Percentiles at All Frequencies (Age 65, Male):")
    print(String(repeating: "=", count: 70))
    
    let p25 = ISO7029.getPercentile(age: 65, percentile: 0.25, gender: .male)
    let p50 = ISO7029.getPercentile(age: 65, percentile: 0.50, gender: .male)  // Same as median
    let p75 = ISO7029.getPercentile(age: 65, percentile: 0.75, gender: .male)
    
    print(String(format: "%-12s %-15s %-15s %-15s", "Freq (Hz)", "25th %ile", "Median", "75th %ile"))
    print(String(repeating: "-", count: 70))
    
    for i in 0..<p25.frequencies.count {
        print(String(format: "%-12.0f %-15.1f %-15.1f %-15.1f",
                    p25.frequencies[i],
                    p25.thresholdDeviation[i],
                    p50.thresholdDeviation[i],
                    p75.thresholdDeviation[i]))
    }
    
    // Example 6: Compare genders at same age
    print("\n\nGender Comparison at Age 50:")
    print(String(repeating: "=", count: 60))
    let maleAudio = ISO7029.getAudiogram(age: 50, gender: .male)
    let femaleAudio = ISO7029.getAudiogram(age: 50, gender: .female)
    
    print(String(format: "%-12s %-20s %-20s %s", "Freq (Hz)", "Male (dB)", "Female (dB)", "Diff (M-F)"))
    print(String(repeating: "-", count: 60))
    
    for i in 0..<maleAudio.frequencies.count {
        let freq = maleAudio.frequencies[i]
        let maleThresh = maleAudio.thresholdDeviation[i]
        let femaleThresh = femaleAudio.thresholdDeviation[i]
        let diff = maleThresh - femaleThresh
        
        print(String(format: "%-12.0f %-20.1f %-20.1f %.1f", 
                    freq, maleThresh, femaleThresh, diff))
    }
    
    // Example 7: Age progression at 4 kHz
    print("\n\nHearing Loss Progression at 4000 Hz:")
    print(String(repeating: "=", count: 40))
    print(String(format: "%-15s %s", "Age", "Threshold Deviation (dB)"))
    print(String(repeating: "-", count: 40))
    
    let ages: [Double] = [20, 30, 40, 50, 60, 70, 80]
    for age in ages {
        let threshold = ISO7029.getThresholdAt(age: age, frequency: 4000, gender: .male)
        print(String(format: "%-15.0f %.1f", age, threshold))
    }
}

//// Run example
//exampleUsage()
