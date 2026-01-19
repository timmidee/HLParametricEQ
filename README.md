# AudiogramEQ

A macOS application for generating parametric equalizer settings to compensate for hearing loss. AudiogramEQ transforms audiogram data into optimized EQ filter configurations suitable for use with audio systems like Roon.

![Audiogram Input](readme_images/audiogram.png)

## Overview

AudiogramEQ bridges the gap between clinical audiometry and practical audio enhancement. The application takes hearing loss measurements and calculates precise parametric EQ settings that can restore frequency balance based on established hearing aid prescription formulas.

## Key Features

### Audiogram Input
- Support for standard audiometric frequencies (125 Hz - 8 kHz)
- Extended high frequency support (9 kHz - 12.5 kHz)
- Independent configuration for left and right ears
- Real-time visualization of hearing thresholds

### Age-Based Compensation
- Automatic calculation using ISO 7029:2017 standard
- Age range: 18-80 years
- Gender-specific modeling for males and females
- Based on statistical hearing loss data

### Advanced Optimization

![Optimization Process](readme_images/optimization.gif)

The application uses a sophisticated two-stage optimization algorithm:

1. **Stage 1**: Shelf filter initialization
   - Optimizes low and high shelf filters to anchor frequency extremes
   - Ensures smooth response at boundaries

2. **Stage 2**: Full parametric optimization
   - Adds bell filters between shelf endpoints
   - Uses Adam optimizer with gradient descent
   - Minimizes RMSE between target and achieved response
   - Configurable filter count (2-16 filters per channel)

### Compensation Methods

Three scientifically-based prescription formulas:

- **Half Gain (Lybarger Rule)**: Applies 50% of measured hearing loss
- **Third Gain (Libby Rule)**: Applies 33% of measured hearing loss
- **Frequency Aware**: Variable compensation based on NAL-R principles
  - Lower gain for low frequencies (40%)
  - Moderate gain for mid frequencies (50%)
  - Reduced gain for presence range (45%)
  - Lower gain for high frequencies (35%)

### Per-Ear Optimization

- Independent EQ calculation for each ear
- Normalized gain to minimize headroom requirements
- Global normalization ensures the least-affected ear starts at 0 dB
- Supports asymmetric hearing loss patterns

### Real-Time Tuning

After optimization, all filter parameters can be manually adjusted:
- Frequency (20 Hz - 22 kHz)
- Gain (-25 dB to +25 dB)
- Q factor (0.1 - 5.0)
- Filter type (Bell, Low Shelf, High Shelf)
- Enable/disable individual filters

Changes are reflected immediately in the frequency response chart with live RMSE recalculation.

## Technical Implementation

### Biquad Filter Mathematics

All filters use standard biquad implementations following the Audio EQ Cookbook formulas. The frequency response calculation uses complex arithmetic to evaluate the transfer function:

```
H(z) = (b0 + b1*z^-1 + b2*z^-2) / (1 + a1*z^-1 + a2*z^-2)
```

Response in dB: `20 * log10(|H(z)|)`

### Optimization Algorithm

The optimizer uses a two-stage approach with Adam optimization:

**Parameter Space**:
- Frequencies are optimized in log10 space for perceptually uniform distribution
- Bell gains: -25 to +25 dB
- Shelf gains: Fixed to anchor points (first/last audiogram frequencies)
- Q factors: 0.5-5.0 for bells, 0.1-5.0 for shelves

**Objective Function**:
- Primary: RMSE between target and filter response (weighted 4x)
- Penalties:
  - High Q values discouraged (0.1x for Q > 4)
  - Large gain corrections (0.02x * gain^1.5)
  - Filter clustering (50x when closer than 1/3 octave)
  - Shelf constraint violations (10x when not passing through endpoints)

**Convergence**:
- Stage 1: 500 iterations (shelf-only optimization)
- Stage 2: 2000 iterations (full optimization)
- Adaptive learning rate: 0.1
- Tolerance: 1e-7 for loss change

### ISO 7029:2017 Implementation

The age-based hearing loss calculation follows the ISO 7029:2017 standard precisely:

For standard frequencies (125-8000 Hz):
```
ΔH = a * (age - 18)^b
```

For extended high frequencies (9000-12500 Hz, age ≥ 22):
```
H = a * (age - 22)^b
```

Coefficients are gender-specific and frequency-dependent, derived from Kurakata (2022) re-estimation.

## Use Cases

### Personal Audio Enhancement
- Compensate for age-related hearing loss during music listening
- Customize audio playback for individual hearing profiles
- Improve speech intelligibility in media content

### Professional Applications
- Audio mastering engineers with hearing loss
- Musicians and sound designers
- Audiologists demonstrating hearing loss effects

### Integration with Audio Systems
- Roon (parametric EQ settings)
- Professional DAWs (via manual parameter entry)
- Hardware DSP units
- System-wide audio processing (macOS)

## System Requirements

- macOS 14.0 (Sonoma) or later
- Apple Silicon or Intel processor
- Supports standard audio sample rates (default: 48 kHz)

## Building from Source

Requirements:
- Xcode 15.0 or later
- Swift 5.9 or later

Build instructions:
```bash
cd AudiogramEQ
open AudiogramEQ.xcodeproj
# Build and run in Xcode (Cmd+R)
```

## Data Persistence

The application automatically saves:
- Audiogram measurements (UserDefaults)
- Calculated EQ settings per ear
- User preferences (compensation method, filter counts)
- Manual filter adjustments

## Scientific Foundation

### Hearing Loss Compensation

The application implements established hearing aid prescription formulas:

- **Lybarger Half-Gain Rule**: Classic approach providing 50% gain insertion
- **Libby 1/3 Gain Rule**: Conservative approach for mild losses
- **NAL-R Inspired**: Frequency-dependent ratios based on National Acoustic Laboratories research

These methods prevent over-amplification while providing meaningful correction.

### Normalization Strategy

EQ settings are normalized to minimize required headroom:
- For stereo/age curves: Minimum positive gain → 0 dB
- For left/right ears: Global minimum across both ears → 0 dB
- Preserves relative differences between frequencies
- Reduces preamp requirements

### Interpolation and Fitting

The optimizer fits filters to an enhanced target curve:
- Anchor points at 20 Hz and 22 kHz
- Original audiogram frequencies
- Geometric mean midpoints between audiogram points
- Linear interpolation to 500 log-spaced evaluation frequencies

This prevents overfitting to sparse audiogram data while maintaining accuracy at measured points.

## Limitations

- Not a substitute for professional hearing aids
- Does not account for:
  - Temporal processing deficits
  - Frequency resolution loss
  - Loudness recruitment
  - Cochlear dead regions
- Linear amplification only (no compression or limiting)
- Assumes normal middle ear function

## Export Formats

Currently supports manual parameter entry into audio systems. The filter parameters can be copied from the UI and entered into:
- Roon Parametric EQ (via Settings > Audio > DSP Engine)
- Professional audio software
- Hardware equalizers

Each filter is displayed with:
- Band number
- Filter type (Bell, Low Shelf, High Shelf)
- Center/corner frequency (Hz)
- Gain (dB)
- Q factor

## References

1. ISO 7029:2017 - Acoustics — Statistical distribution of hearing thresholds related to age and gender
2. Kurakata, K. (2022). Re-estimated normal hearing threshold levels for pure tones using the calculation procedure of ISO 7029:2017
3. Audio EQ Cookbook - Robert Bristow-Johnson
4. NAL-R prescription formula - National Acoustic Laboratories
5. Lybarger, S. F. (1944). U.S. Patent Application SN 543,278
6. Libby, E. R. (1986). The 1/3-2/3 insertion gain hearing aid selection guide

## License

Copyright 2024. All rights reserved.

## Acknowledgments

Built with SwiftUI and the Observation framework. Uses standard biquad filter mathematics and established audiological principles.
