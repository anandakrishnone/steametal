import SwiftUI

/// Locked Spatial Type Welcome screen (Beat 0).
/// Pure round 44pt BrandIconView + SteaMetal wordmark directly above
/// "Your Steam library." / "Native to Apple Silicon." + solid flat Continue pill.
public struct WelcomeView: View {
    @Environment(\.steametalTheme) private var theme
    @Environment(\.steametalSnapshotMode) private var isSnapshot
    @Environment(\.steametalViewport) private var viewport

    public let onContinue: () -> Void
    @State private var appeared = false
    @State private var assemblyOffset: CGFloat = 0

    public init(onContinue: @escaping () -> Void) {
        self.onContinue = onContinue
    }

    public var body: some View {
        let show = isSnapshot || appeared
        let s = viewport.scale
        let typeScale = SteaMetalViewport.clamp(s, 0.78, 1.24)
        let brandScale = SteaMetalViewport.clamp(s, 0.86, 1.18)

        ZStack {
            theme.canvasBackground
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: (32.0 * s).rounded())

                VStack(alignment: .leading, spacing: (30.0 * typeScale).rounded()) {
                    VStack(alignment: .leading, spacing: (24.0 * typeScale).rounded()) {
                        Button(action: triggerBrandAssembly) {
                            HStack(spacing: (14.0 * brandScale).rounded()) {
                                BrandIconView(size: (44.0 * brandScale).rounded(), assemblyOffset: assemblyOffset)
                                Text("SteaMetal")
                                    .font(.system(size: 19.0 * brandScale, weight: .semibold))
                                    .tracking(-0.48 * brandScale)
                                    .foregroundStyle(theme.primaryInk)
                            }
                        }
                        .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.97))
                        .opacity(show ? 1 : 0)
                        .offset(y: show ? 0 : 14)

                        VStack(alignment: .leading, spacing: -2) {
                            Text("Your Steam library.")
                                .foregroundStyle(theme.primaryInk)
                            Text("Native to Apple Silicon.")
                                .foregroundStyle(theme.mutedInk)
                        }
                        .font(.system(size: 68.0 * typeScale, weight: .semibold))
                        .tracking(-3.06 * typeScale)
                        .lineSpacing(-4.0 * typeScale)
                        .opacity(show ? 1 : 0)
                        .offset(y: show ? 0 : 18)
                    }

                    Button(action: onContinue) {
                        Text("Continue")
                            .font(.system(size: 15.0 * SteaMetalViewport.clamp(s, 0.92, 1.14), weight: .semibold))
                            .foregroundStyle(theme.ctaForeground)
                            .padding(.horizontal, (32.0 * SteaMetalViewport.clamp(s, 0.90, 1.14)).rounded())
                            .padding(.vertical, (14.0 * SteaMetalViewport.clamp(s, 0.88, 1.12)).rounded())
                            .background(Capsule().fill(theme.ctaBackground))
                    }
                    .buttonStyle(FlatTactileButtonStyle())
                    .padding(.top, 4)
                    .opacity(show ? 1 : 0)
                    .offset(y: show ? 0 : 14)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: (32.0 * s).rounded())

                HStack(alignment: .bottom) {
                    SpatialStepSegments(activeIndex: 0)
                    Spacer()
                }
                .frame(minHeight: 44)
            }
            .frame(maxWidth: min(viewport.contentMaxWidth, 1280))
            .padding(.horizontal, max(36, viewport.horizontalPadding))
            .padding(.top, (44.0 * SteaMetalViewport.clamp(s, 0.82, 1.16)).rounded())
            .padding(.bottom, (36.0 * SteaMetalViewport.clamp(s, 0.82, 1.16)).rounded())
        }
        .onAppear {
            guard !isSnapshot else { return }
            withAnimation(SteaMetalTheme.Motion.glide) {
                appeared = true
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(160))
                triggerBrandAssembly()
            }
        }
    }

    private func triggerBrandAssembly() {
        withAnimation(SteaMetalTheme.Motion.tactile) {
            assemblyOffset = 1.0
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            withAnimation(SteaMetalTheme.Motion.assembly) {
                assemblyOffset = 0.0
            }
        }
    }
}
