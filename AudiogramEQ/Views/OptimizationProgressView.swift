//
//  OptimizationProgressView.swift
//  AudiogramEQ
//
//  Progress bar for optimization iterations
//

import SwiftUI

struct OptimizationProgressView: View {
    var viewModel: AudiogramViewModel

    var body: some View {
//        if viewModel.isOptimizing {
            VStack(alignment: .leading, spacing: 4) {
//                HStack {
//                    Text("Stage \(viewModel.optimizationStage)")
//                        .font(.caption)
//                        .foregroundStyle(.secondary)
//                    Spacer()
//                    Text("\(Int(viewModel.optimizationProgress * 100))%")
//                        .font(.caption.monospacedDigit())
//                        .foregroundStyle(.secondary)
//                }

                ProgressView(value: viewModel.optimizationProgress)
                    .progressViewStyle(.linear)
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
//        }
    }
}

#Preview {
    let vm = AudiogramViewModel()
    return OptimizationProgressView(viewModel: vm)
        .frame(width: 300)
}
