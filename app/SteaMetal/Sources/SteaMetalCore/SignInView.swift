import SwiftUI

/// Locked Pure Center Sign-In screen (Beat 1) with Liquid Ceramic QR,
/// short architectural "or" rules, Apple Grouped credentials container,
/// 60fps Tuck Lid eye toggle, damped harmonic Spring Shake error feedback,
/// and quiet bottom-right parallel setup rail ending in Ring Draw + Thugalgal dissolve.
public struct SignInView: View {
    @Environment(\.steametalTheme) private var theme
    @Environment(\.steametalSnapshotMode) private var isSnapshot
    @Environment(\.steametalViewport) private var viewport

    @Binding public var accountName: String
    @Binding public var password: String
    @Binding public var guardCode: String
    public let isPasswordVisible: Bool
    public let qrChallengeURL: String?
    public let guardCodePrompt: String?
    public let isAwaitingDeviceConfirmation: Bool
    public let canSwitchToGuardCode: Bool
    public let isAuthenticating: Bool
    public let errorMessage: String?
    public let shakeProgress: CGFloat
    public let setupSample: SetupCurveSample
    public let railPhase: BackgroundRailPhase
    public let thugalgalParticles: [ThugalgalParticle]
    public let dissolveStartTime: Date?
    public let onTogglePasswordVisibility: () -> Void
    public let onQRScan: () -> Void
    public let onSubmit: () -> Void
    public let onSubmitGuardCode: (() -> Void)?
    public let onSwitchToGuardCode: (() -> Void)?
    public let onBackToWelcome: (() -> Void)?

    @FocusState private var focusedField: Field?
    @State private var ringDrawProgress: CGFloat = 0
    @State private var tickDrawProgress: CGFloat = 0

    private enum Field: Hashable {
        case account
        case password
        case guardCode
    }

    public init(
        accountName: Binding<String>,
        password: Binding<String>,
        guardCode: Binding<String> = .constant(""),
        isPasswordVisible: Bool = false,
        qrChallengeURL: String? = nil,
        guardCodePrompt: String? = nil,
        isAwaitingDeviceConfirmation: Bool = false,
        canSwitchToGuardCode: Bool = false,
        isAuthenticating: Bool = false,
        errorMessage: String? = nil,
        shakeProgress: CGFloat = 0,
        setupSample: SetupCurveSample,
        railPhase: BackgroundRailPhase,
        thugalgalParticles: [ThugalgalParticle] = ThugalgalSimulation.sampleParticles(),
        dissolveStartTime: Date? = nil,
        onTogglePasswordVisibility: @escaping () -> Void,
        onQRScan: @escaping () -> Void,
        onSubmit: @escaping () -> Void,
        onSubmitGuardCode: (() -> Void)? = nil,
        onSwitchToGuardCode: (() -> Void)? = nil,
        onBackToWelcome: (() -> Void)? = nil
    ) {
        self._accountName = accountName
        self._password = password
        self._guardCode = guardCode
        self.isPasswordVisible = isPasswordVisible
        self.qrChallengeURL = qrChallengeURL
        self.guardCodePrompt = guardCodePrompt
        self.isAwaitingDeviceConfirmation = isAwaitingDeviceConfirmation
        self.canSwitchToGuardCode = canSwitchToGuardCode
        self.isAuthenticating = isAuthenticating
        self.errorMessage = errorMessage
        self.shakeProgress = shakeProgress
        self.setupSample = setupSample
        self.railPhase = railPhase
        self.thugalgalParticles = thugalgalParticles
        self.dissolveStartTime = dissolveStartTime
        self.onTogglePasswordVisibility = onTogglePasswordVisibility
        self.onQRScan = onQRScan
        self.onSubmit = onSubmit
        self.onSubmitGuardCode = onSubmitGuardCode
        self.onSwitchToGuardCode = onSwitchToGuardCode
        self.onBackToWelcome = onBackToWelcome
    }

    private var hasError: Bool {
        errorMessage != nil
    }

    private var isFieldGroupFocused: Bool {
        focusedField != nil
    }

    public var body: some View {
        let s = SteaMetalViewport.clamp(viewport.scale, 0.84, 1.18)
        let formWidth = (344.0 * SteaMetalViewport.clamp(viewport.scale, 0.92, 1.14)).rounded()

        ZStack {
            theme.canvasBackground
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer(minLength: (18.0 * s).rounded())

                VStack(spacing: 0) {
                    Text("Sign in with Steam.")
                        .font(.system(size: 34.0 * s, weight: .semibold))
                        .tracking(-1.29 * s)
                        .foregroundStyle(theme.primaryInk)
                        .multilineTextAlignment(.center)
                        .padding(.bottom, (24.0 * s).rounded())

                    LiquidCeramicQRView(
                        size: (176.0 * s).rounded(),
                        challengeURL: isSnapshot ? nil : qrChallengeURL,
                        showCaption: true,
                        onTap: onQRScan
                    )

                    // Short architectural 44pt hairline rules flanking "or"
                    HStack(spacing: 14) {
                        Capsule()
                            .fill(theme.shortRule)
                            .frame(width: 44, height: 1)
                        Text("or")
                            .font(.system(size: 11, weight: .medium))
                            .tracking(0.44)
                            .foregroundStyle(theme.mutedInk.opacity(0.85))
                        Capsule()
                            .fill(theme.shortRule)
                            .frame(width: 44, height: 1)
                    }
                    .frame(height: (36.0 * s).rounded())
                    .padding(.vertical, 4)

                    // Apple Grouped unified credentials container + damped Spring Shake
                    groupedCredentialsBox
                        .modifier(SpringShakeEffect(progress: shakeProgress))

                    // Steam Guard mobile approval banner OR 5-character code entry
                    if isAwaitingDeviceConfirmation {
                        steamDeviceConfirmationBox(
                            prompt: guardCodePrompt ?? "Approve this sign-in in your Steam mobile app."
                        )
                        .padding(.top, 10)
                        .transition(
                            .asymmetric(
                                insertion: .opacity.combined(with: .offset(y: -4)),
                                removal: .opacity
                            )
                        )
                    } else if let guardCodePrompt {
                        steamGuardInlineBox(prompt: guardCodePrompt)
                            .padding(.top, 10)
                            .transition(
                                .asymmetric(
                                    insertion: .opacity.combined(with: .offset(y: -4)),
                                    removal: .opacity
                                )
                            )
                    }

                    // Smooth unfolding error caption
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(theme.errorInk)
                            .multilineTextAlignment(.center)
                            .padding(.top, 10)
                            .transition(
                                .asymmetric(
                                    insertion: .opacity.combined(with: .offset(y: -4)),
                                    removal: .opacity
                                )
                            )
                    }

                    // Full-width solid flat Sign in pill (zero >, zero arrows, zero shadows)
                    Button {
                        if isAwaitingDeviceConfirmation {
                            return
                        }
                        if guardCodePrompt != nil, let onSubmitGuardCode {
                            onSubmitGuardCode()
                        } else {
                            onSubmit()
                        }
                    } label: {
                        Text(
                            isAwaitingDeviceConfirmation
                                ? "Waiting for phone approval..."
                                : (guardCodePrompt != nil
                                    ? "Verify Steam Guard"
                                    : (isAuthenticating ? "Signing in..." : "Sign in"))
                        )
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(theme.ctaForeground)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, (14.0 * SteaMetalViewport.clamp(s, 0.88, 1.08)).rounded())
                            .background(Capsule().fill(theme.ctaBackground.opacity(isAwaitingDeviceConfirmation ? 0.52 : 1.0)))
                    }
                    .buttonStyle(FlatTactileButtonStyle())
                    .disabled(isAwaitingDeviceConfirmation)
                    .padding(.top, (16.0 * s).rounded())
                }
                .frame(maxWidth: formWidth)

                Spacer(minLength: (18.0 * s).rounded())

                // Persistent Bottom Spatial Rail
                HStack(alignment: .bottom, spacing: 16) {
                    SpatialStepSegments(
                        activeIndex: 1,
                        onSelectWelcome: onBackToWelcome
                    )
                    .padding(.bottom, 4)

                    Spacer()

                    parallelSetupRail
                }
                .frame(minHeight: 44)
            }
            .frame(maxWidth: min(viewport.contentMaxWidth, 1280))
            .padding(.horizontal, max(36, viewport.horizontalPadding))
            .padding(.top, (36.0 * s).rounded())
            .padding(.bottom, (36.0 * s).rounded())
        }
        .animation(SteaMetalTheme.Motion.glide, value: hasError)
        .onChange(of: railPhase) { _, next in
            if next == .ringDraw {
                ringDrawProgress = 0
                tickDrawProgress = 0
                withAnimation(SteaMetalTheme.Motion.glide.delay(0.04)) {
                    ringDrawProgress = 1.0
                }
                withAnimation(SteaMetalTheme.Motion.glide.delay(0.165)) {
                    tickDrawProgress = 1.0
                }
            } else if next == .progress {
                ringDrawProgress = 0
                tickDrawProgress = 0
            }
        }
    }

    private var groupedCredentialsBox: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return VStack(spacing: 0) {
            accountRow
            Rectangle()
                .fill(theme.groupedSeparator)
                .frame(height: 1)
                .padding(.horizontal, 18)
            passwordRow
        }
        .background(
            shape.fill(
                theme.groupedBackground(isFocused: isFieldGroupFocused, isError: hasError)
            )
        )
        .overlay(
            shape.strokeBorder(
                theme.groupedHairline(isFocused: isFieldGroupFocused, isError: hasError),
                lineWidth: 1
            )
        )
        .animation(.easeInOut(duration: 0.22), value: isFieldGroupFocused)
        .animation(.easeInOut(duration: 0.22), value: hasError)
    }

    private var accountRow: some View {
        ZStack(alignment: .leading) {
            if isSnapshot {
                Text(accountName.isEmpty ? "Account name" : accountName)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(accountName.isEmpty ? theme.placeholderInk : theme.primaryInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                if accountName.isEmpty {
                    Text("Account name")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(theme.placeholderInk)
                        .allowsHitTesting(false)
                }
                TextField("", text: $accountName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.primaryInk)
                    .focused($focusedField, equals: .account)
                    .onSubmit {
                        focusedField = .password
                    }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
        .frame(height: 50)
    }

    private var passwordRow: some View {
        let eyeOpacity: Double = password.isEmpty ? 0.44 : 0.78
        return HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                if isSnapshot {
                    let display: String = {
                        if password.isEmpty { return "Password" }
                        return isPasswordVisible ? password : String(repeating: "\u{2022}", count: password.count)
                    }()
                    Text(display)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(password.isEmpty ? theme.placeholderInk : theme.primaryInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    if password.isEmpty {
                        Text("Password")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(theme.placeholderInk)
                            .allowsHitTesting(false)
                    }
                    Group {
                        if isPasswordVisible {
                            TextField("", text: $password)
                        } else {
                            SecureField("", text: $password)
                        }
                    }
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.primaryInk)
                    .focused($focusedField, equals: .password)
                    .onSubmit(onSubmit)
                }
            }

            Button(action: onTogglePasswordVisibility) {
                TuckLidEyeView(
                    openness: isPasswordVisible ? 1.0 : 0.0,
                    size: 18,
                    color: theme.primaryInk.opacity(eyeOpacity)
                )
                .animation(SteaMetalTheme.Motion.eyeMorph, value: isPasswordVisible)
                .frame(width: 30, height: 30)
                .contentShape(Circle())
            }
            .buttonStyle(FlatTactileButtonStyle(pressedScale: 0.86))
            .accessibilityLabel("Toggle password visibility")
        }
        .padding(.leading, 18)
        .padding(.trailing, 12)
        .frame(height: 50)
    }

    private func steamDeviceConfirmationBox(prompt: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(spacing: 8) {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                    .tint(theme.primaryInk)
                Text(prompt)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(theme.primaryInk)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(shape.fill(theme.groupedBackground(isFocused: true, isError: false)))
            .overlay(shape.strokeBorder(theme.groupedHairline(isFocused: true, isError: false), lineWidth: 1))

            if canSwitchToGuardCode, let onSwitchToGuardCode {
                Button("Enter Steam Guard code instead", action: onSwitchToGuardCode)
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.mutedInk)
            }
        }
    }

    private func steamGuardInlineBox(prompt: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(spacing: 8) {
            Text(prompt)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(theme.mutedInk)
                .multilineTextAlignment(.center)

            ZStack(alignment: .center) {
                if guardCode.isEmpty {
                    Text("STEAM GUARD CODE")
                        .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                        .tracking(2.0)
                        .foregroundStyle(theme.placeholderInk)
                        .allowsHitTesting(false)
                }
                if !isSnapshot {
                    TextField("", text: $guardCode)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15, weight: .semibold, design: .monospaced))
                        .tracking(3.0)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(theme.primaryInk)
                        .focused($focusedField, equals: .guardCode)
                        .onChange(of: guardCode) { _, next in
                            let clean = String(next.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(5))
                            if clean != next {
                                guardCode = clean
                            }
                        }
                        .onSubmit {
                            onSubmitGuardCode?()
                        }
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(shape.fill(theme.groupedBackground(isFocused: focusedField == .guardCode, isError: hasError)))
            .overlay(shape.strokeBorder(theme.groupedHairline(isFocused: focusedField == .guardCode, isError: hasError), lineWidth: 1))
        }
    }

    @ViewBuilder
    private var parallelSetupRail: some View {
        ZStack(alignment: .bottomTrailing) {
            switch railPhase {
            case .hidden, .dismissed:
                Color.clear
            case .progress:
                VStack(spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(setupSample.stage.rawValue)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(theme.mutedInk)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text("\(Int(setupSample.percent.rounded()))%")
                            .font(.system(size: 12, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(theme.mutedInk)
                    }
                    HairlineProgressBar(
                        progress: setupSample.percent / 100.0,
                        isWorking: !setupSample.isDone,
                        height: 2
                    )
                }
                .frame(width: 256, height: 30)
                .transition(.opacity)

            case .ringDraw:
                RingDrawCheckmarkView(
                    ringProgress: isSnapshot ? 1.0 : ringDrawProgress,
                    tickProgress: isSnapshot ? 1.0 : tickDrawProgress,
                    color: theme.primaryInk
                )
                .frame(width: 24, height: 24)
                .padding(.bottom, 3)
                .transition(.opacity.combined(with: .scale(scale: 0.82)))

            case let .thugalgalDissolve(fixedElapsedMs):
                ThugalgalCanvasView(
                    particles: thugalgalParticles,
                    startTime: dissolveStartTime,
                    fixedElapsedMs: fixedElapsedMs
                )
                .offset(x: 28, y: 14)
            }
        }
        .frame(width: 256, height: 30, alignment: .bottomTrailing)
    }
}
