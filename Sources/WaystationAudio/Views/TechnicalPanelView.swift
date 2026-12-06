import SwiftUI
import UniformTypeIdentifiers
import WaystationAudioCore

/// Precision instrumentation panel within the dark DORFic visual system.
/// Displays actual generated signal waveform, vDSP FFT spectrum, channel levels, and device telemetry.
public struct TechnicalPanelView: View {
    @ObservedObject var engine: AudioEngineService
    @ObservedObject var telemetry: AudioTelemetryStore
    let stimulus: StimulusParameters

    @State private var validationStatus: String?

    public init(engine: AudioEngineService, stimulus: StimulusParameters) {
        self.engine = engine
        self.telemetry = engine.telemetry
        self.stimulus = stimulus
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                DORFicSectionLabel(
                    "Signal Telemetry",
                    subtitle: "Acoustic output waveform & vDSP FFT magnitude estimate (not brainwave measurement)"
                )
                Spacer()
                Button("Export Validation WAV") {
                    exportValidationWAV()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(DORFicTheme.warmAmber)
            }

            if let status = validationStatus {
                Text(status)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(DORFicTheme.paleGold)
            }

            HStack(spacing: 12) {
                // Waveform Scope
                VStack(alignment: .leading, spacing: 6) {
                    Text("OSCILLATOR WAVEFORM (L / R)")
                        .font(.system(size: 9.5, weight: .semibold))
                        .tracking(1.2)
                        .foregroundColor(DORFicTheme.lichen)

                    Canvas { context, size in
                        let midY = size.height * 0.5
                        var grid = Path()
                        grid.move(to: CGPoint(x: 0, y: midY))
                        grid.addLine(to: CGPoint(x: size.width, y: midY))
                        context.stroke(grid, with: .color(DORFicTheme.mutedMoss.opacity(0.25)), lineWidth: 0.75)

                        drawWave(telemetry.waveformLeft, color: DORFicTheme.paleGold.opacity(0.85), in: size, context: &context)
                        drawWave(telemetry.waveformRight, color: DORFicTheme.sageMist.opacity(0.75), in: size, context: &context)
                    }
                    .frame(height: 82)
                    .background(DORFicTheme.obsidian.opacity(0.7))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .frame(maxWidth: .infinity)

                // Frequency Spectrum
                VStack(alignment: .leading, spacing: 6) {
                    Text("FREQUENCY SPECTRUM (0–6 kHz FFT)")
                        .font(.system(size: 9.5, weight: .semibold))
                        .tracking(1.2)
                        .foregroundColor(DORFicTheme.lichen)

                    Canvas { context, size in
                        let bins = telemetry.spectrumMagnitudes
                        guard !bins.isEmpty else { return }
                        let barW = size.width / CGFloat(bins.count)
                        for (i, mag) in bins.enumerated() {
                            let h = max(1.0, CGFloat(mag) * (size.height - 4))
                            let rect = CGRect(x: CGFloat(i) * barW, y: size.height - h, width: max(1.0, barW - 0.5), height: h)
                            context.fill(Path(rect), with: .color(DORFicTheme.warmAmber.opacity(0.78)))
                        }
                    }
                    .frame(height: 82)
                    .background(DORFicTheme.obsidian.opacity(0.7))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .frame(maxWidth: .infinity)
            }

            // Metrics strip
            HStack(spacing: 18) {
                metricCell("LEFT RMS / PEAK", String(format: "%.3f / %.3f", telemetry.rmsLeft, telemetry.peakLeft))
                metricCell("RIGHT RMS / PEAK", String(format: "%.3f / %.3f", telemetry.rmsRight, telemetry.peakRight))
                metricCell("CALC. BEAT", DORFicTheme.formatHz(stimulus.resolvedBeatHz))
                metricCell("SAMPLE RATE", String(format: "%.0f Hz", engine.currentSampleRate))
                metricCell("DEVICE", engine.currentDeviceName)
                metricCell(
                    "CLIPPING",
                    telemetry.clippingDetected ? "DETECTED" : "NONE",
                    alert: telemetry.clippingDetected
                )
            }
        }
        .padding(14)
        .dorficSurface(cornerRadius: 12)
        .onAppear { engine.setTelemetryVisible(true) }
        .onDisappear { engine.setTelemetryVisible(false) }
    }

    private func drawWave(_ samples: [Float], color: Color, in size: CGSize, context: inout GraphicsContext) {
        guard samples.count > 1 else { return }
        var path = Path()
        let midY = size.height * 0.5
        let stepX = size.width / CGFloat(samples.count - 1)
        for (i, s) in samples.enumerated() {
            let x = CGFloat(i) * stepX
            let y = midY - CGFloat(max(-1.0, min(1.0, s))) * (size.height * 0.44)
            if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
            else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        context.stroke(path, with: .color(color), lineWidth: 1.1)
    }

    private func metricCell(_ title: String, _ value: String, alert: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .tracking(1.1)
                .foregroundColor(DORFicTheme.ash)
            Text(value)
                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                .foregroundColor(alert ? DORFicTheme.cinnabar : DORFicTheme.parchment)
                .lineLimit(1)
        }
    }

    private func exportValidationWAV() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.wav]
        panel.nameFieldStringValue = "waystation_validation.wav"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let report = try SignalValidator.renderAndValidate(
                    stimulus: stimulus,
                    outputGain: 0.4,
                    sampleRate: engine.currentSampleRate,
                    durationSeconds: 2.0,
                    exportWAVTo: url
                )
                validationStatus = String(
                    format: "Exported WAV (%.0f Hz): L=%.1f Hz, R=%.1f Hz, Beat=%.1f Hz, Peak=%.3f",
                    report.sampleRate, report.measuredLeftHz, report.measuredRightHz, report.measuredBeatHz, max(report.peakLeft, report.peakRight)
                )
            } catch {
                validationStatus = "WAV export failed: \(error.localizedDescription)"
            }
        }
    }
}
