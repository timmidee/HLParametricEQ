//
//  OutputView.swift
//  AudiogramEQ
//
//  Roon-formatted EQ output with clipboard support
//

import SwiftUI

struct OutputView: View {
    var viewModel: AudiogramViewModel
    @State private var showCopiedAlert = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Roon Settings")
                    .font(.headline)

                Spacer()

                Button {
                    viewModel.copyToClipboard()
                    showCopiedAlert = true

                    // Auto-dismiss after 2 seconds
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        showCopiedAlert = false
                    }
                } label: {
                    Image(systemName: showCopiedAlert ? "checkmark" : "doc.on.doc")
                    Text(showCopiedAlert ? "Copied!" : "Copy")
                }
                .buttonStyle(.borderedProminent)
                .tint(showCopiedAlert ? .green : .accentColor)
                .disabled(!viewModel.hasResults)
            }
            .padding(.horizontal)
            .padding(.top, 8)

            // Headroom warning
            if viewModel.requiredHeadroom > 0 {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)

                    Text("Set Roon Headroom to **-\(viewModel.requiredHeadroom, specifier: "%.1f") dB**")
                        .font(.callout)
                }
                .padding(.horizontal)
            }

            Divider()

            // Formatted output
            ScrollView {
                Text(viewModel.formatRoonOutput())
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .padding(.horizontal)
            .padding(.bottom)
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

#Preview {
    OutputView(viewModel: AudiogramViewModel())
        .frame(width: 320, height: 400)
}
