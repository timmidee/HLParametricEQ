//
//  Complex.swift
//  AudiogramEQ
//
//  Complex number support for biquad filter calculations
//

import Foundation

struct Complex: Equatable {
    var real: Double
    var imag: Double

    static let zero = Complex(real: 0, imag: 0)
    static let one = Complex(real: 1, imag: 0)
    static let i = Complex(real: 0, imag: 1)

    var magnitude: Double {
        sqrt(real * real + imag * imag)
    }

    var magnitudeSquared: Double {
        real * real + imag * imag
    }

    var phase: Double {
        atan2(imag, real)
    }

    var conjugate: Complex {
        Complex(real: real, imag: -imag)
    }

    /// Create complex number from polar form: r * e^(i*theta)
    static func fromPolar(r: Double, theta: Double) -> Complex {
        Complex(real: r * cos(theta), imag: r * sin(theta))
    }

    /// e^(i*theta) = cos(theta) + i*sin(theta)
    static func exp(_ theta: Double) -> Complex {
        Complex(real: cos(theta), imag: sin(theta))
    }

    // MARK: - Arithmetic Operators

    static func + (lhs: Complex, rhs: Complex) -> Complex {
        Complex(real: lhs.real + rhs.real, imag: lhs.imag + rhs.imag)
    }

    static func - (lhs: Complex, rhs: Complex) -> Complex {
        Complex(real: lhs.real - rhs.real, imag: lhs.imag - rhs.imag)
    }

    static func * (lhs: Complex, rhs: Complex) -> Complex {
        Complex(
            real: lhs.real * rhs.real - lhs.imag * rhs.imag,
            imag: lhs.real * rhs.imag + lhs.imag * rhs.real
        )
    }

    static func / (lhs: Complex, rhs: Complex) -> Complex {
        let denom = rhs.magnitudeSquared
        guard denom > 0 else { return .zero }
        return Complex(
            real: (lhs.real * rhs.real + lhs.imag * rhs.imag) / denom,
            imag: (lhs.imag * rhs.real - lhs.real * rhs.imag) / denom
        )
    }

    // MARK: - Scalar operations

    static func + (lhs: Complex, rhs: Double) -> Complex {
        Complex(real: lhs.real + rhs, imag: lhs.imag)
    }

    static func + (lhs: Double, rhs: Complex) -> Complex {
        Complex(real: lhs + rhs.real, imag: rhs.imag)
    }

    static func * (lhs: Complex, rhs: Double) -> Complex {
        Complex(real: lhs.real * rhs, imag: lhs.imag * rhs)
    }

    static func * (lhs: Double, rhs: Complex) -> Complex {
        Complex(real: lhs * rhs.real, imag: lhs * rhs.imag)
    }

    static func / (lhs: Complex, rhs: Double) -> Complex {
        guard rhs != 0 else { return .zero }
        return Complex(real: lhs.real / rhs, imag: lhs.imag / rhs)
    }

    static prefix func - (c: Complex) -> Complex {
        Complex(real: -c.real, imag: -c.imag)
    }
}

// MARK: - CustomStringConvertible

extension Complex: CustomStringConvertible {
    var description: String {
        if imag >= 0 {
            return "\(real) + \(imag)i"
        } else {
            return "\(real) - \(-imag)i"
        }
    }
}
