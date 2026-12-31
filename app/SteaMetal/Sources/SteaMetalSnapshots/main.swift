import AppKit
import Foundation
import ImageIO
import Metal
import QuartzCore
import SwiftUI
import UniformTypeIdentifiers
import SteaMetalCore

@MainActor
private struct SnapshotRunner {
    let outputDir: URL
    let canvasSize = CGSize(width: 1180, height: 760)
    let scale: CGFloat = 2.0

    func renderAll() throws {
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        let runningSample = SetupCurve.evaluate(elapsedMs: 5200) // ~41% Initializing Metal graphics
        let earlySample = SetupCurve.evaluate(elapsedMs: 5600)   // ~44% Initializing Metal graphics
        let particles = ThugalgalSimulation.sampleParticles(seed: 0x57EA_3E7A_1001)

        // 01 & 02: Welcome (Dark & Light)
        try render(
            WelcomeView(onContinue: {}),
            theme: .dark,
            filename: "01_welcome_dark.png"
        )
        try render(
            WelcomeView(onContinue: {}),
            theme: .light,
            filename: "02_welcome_light.png"
        )

        // 03 & 04: Sign In with Steam + parallel setup rail (Dark & Light)
        try render(
            SignInView(
                accountName: .constant(""),
                password: .constant(""),
                isPasswordVisible: false,
                errorMessage: nil,
                shakeProgress: 0,
                setupSample: runningSample,
                railPhase: .progress,
                onTogglePasswordVisibility: {},
                onQRScan: {},
                onSubmit: {}
            ),
            theme: .dark,
            filename: "03_signin_dark.png"
        )
        try render(
            SignInView(
                accountName: .constant(""),
                password: .constant(""),
                isPasswordVisible: false,
                errorMessage: nil,
                shakeProgress: 0,
                setupSample: runningSample,
                railPhase: .progress,
                onTogglePasswordVisibility: {},
                onQRScan: {},
                onSubmit: {}
            ),
            theme: .light,
            filename: "04_signin_light.png"
        )

        // 05: Sign In Wrong Credentials (Locked Spring Shake error state)
        try render(
            SignInView(
                accountName: .constant("player.m4"),
                password: .constant("wrongpass12"),
                isPasswordVisible: false,
                errorMessage: "Incorrect account name or password.",
                shakeProgress: 0.095,
                setupSample: runningSample,
                railPhase: .progress,
                onTogglePasswordVisibility: {},
                onQRScan: {},
                onSubmit: {}
            ),
            theme: .dark,
            filename: "05_signin_error_dark.png"
        )

        // 06: Ring Draw + Thugalgal mid-dissolve (80 monochrome particles lifting off ring + checkmark)
        try render(
            SignInView(
                accountName: .constant(""),
                password: .constant(""),
                isPasswordVisible: false,
                errorMessage: nil,
                shakeProgress: 0,
                setupSample: SetupCurve.evaluate(elapsedMs: SetupCurve.defaultTotalDurationMs),
                railPhase: .thugalgalDissolve(fixedElapsedMs: 220),
                thugalgalParticles: particles,
                dissolveStartTime: nil,
                onTogglePasswordVisibility: {},
                onQRScan: {},
                onSubmit: {}
            ),
            theme: .dark,
            filename: "06_thugalgal_dark.png"
        )

        // 07 & 08: Early Sign-In Progress (Dark & Light)
        try render(
            EarlyProgressView(sample: earlySample),
            theme: .dark,
            filename: "07_early_progress_dark.png"
        )
        try render(
            EarlyProgressView(sample: earlySample),
            theme: .light,
            filename: "08_early_progress_light.png"
        )

        // 09, 10 & 11: Locked Home Center Stage + Deep Cast + Minimal Symmetric Hero Bar (Closed)
        let snapshotGames = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false)
            ),
            theme: .dark,
            filename: "09_home_carousel_deep_cast_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false)
            ),
            theme: .light,
            filename: "10_home_carousel_deep_cast_light.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(2),
                isInfoExpanded: .constant(false)
            ),
            theme: .dark,
            filename: "11_home_carousel_deep_cast_step2_dark.png"
        )

        // 12 & 13: Locked Minimal Symmetric Hero Bar with On-Demand Info Whisper Pill Expanded
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(true)
            ),
            theme: .dark,
            filename: "12_home_hero_info_open_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(8),
                isInfoExpanded: .constant(true)
            ),
            theme: .light,
            filename: "13_home_hero_info_open_light.png"
        )

        // 14 & 15: Locked Open Editorial + Left Back All Games Scrollable Library (Dark & Light)
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                isAllGamesOpen: .constant(true),
                libraryFilter: .constant(.all),
                librarySearchQuery: .constant("")
            ),
            theme: .dark,
            filename: "14_home_all_games_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                isAllGamesOpen: .constant(true),
                libraryFilter: .constant(.all),
                librarySearchQuery: .constant("")
            ),
            theme: .light,
            filename: "15_home_all_games_light.png"
        )

        // 16: Locked Bootstrap Sculpt Controller Icon Circle Active Highlight State (Dark)
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                isAllGamesOpen: .constant(false),
                isControllersPanelOpen: .constant(true)
            ),
            theme: .dark,
            filename: "16_home_controller_active_dark.png"
        )

        // Adaptive Library Count States: 0 Games (Satin Ribbon + Orbit Ring), 1 Game & 2 Games in Dark & Light
        let singleGame = Array(snapshotGames.prefix(1))
        let twoGames = Array(snapshotGames.prefix(2))

        try render(
            HomeStageView(
                games: [],
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false)
            ),
            theme: .dark,
            filename: "home_0_games_dark.png"
        )
        try render(
            HomeStageView(
                games: [],
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false)
            ),
            theme: .light,
            filename: "home_0_games_light.png"
        )

        try render(
            HomeStageView(
                games: singleGame,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false)
            ),
            theme: .dark,
            filename: "home_1_game_dark.png"
        )
        try render(
            HomeStageView(
                games: singleGame,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false)
            ),
            theme: .light,
            filename: "home_1_game_light.png"
        )

        try render(
            HomeStageView(
                games: twoGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false)
            ),
            theme: .dark,
            filename: "home_2_games_left_dark.png"
        )
        try render(
            HomeStageView(
                games: twoGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false)
            ),
            theme: .light,
            filename: "home_2_games_left_light.png"
        )

        try render(
            HomeStageView(
                games: twoGames,
                activeGameIndex: .constant(1),
                isInfoExpanded: .constant(false)
            ),
            theme: .dark,
            filename: "home_2_games_right_dark.png"
        )
        try render(
            HomeStageView(
                games: twoGames,
                activeGameIndex: .constant(1),
                isInfoExpanded: .constant(false)
            ),
            theme: .light,
            filename: "home_2_games_right_light.png"
        )

        // Locked Bottom-Right Slide-In Popup System: Steam Navy (#162A45) + 360-Degree Live Ring Timer
        let popupCenter = PopupToastCenter(
            initialItems: [
                PopupToastItem.controllerConnected(
                    controller: .xbox,
                    batteryPercent: 84,
                    connection: .bluetooth,
                    progress: 0.74
                ),
                PopupToastItem.librarySynced(
                    event: .library(gameCount: 12),
                    progress: 0.58
                )
            ],
            autoScheduleTimers: false
        )

        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: popupCenter
            ),
            theme: .dark,
            filename: "home_popup_steam_navy_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: popupCenter
            ),
            theme: .light,
            filename: "home_popup_steam_navy_light.png"
        )

        // Card 01 Controller Gallery: Xbox Wireless (BT 84%), DualSense (USB-C Connected), Switch Pro (Low Battery BT 14%)
        let ctrlGalleryCenter = PopupToastCenter(
            initialItems: [
                PopupToastItem.controllerConnected(
                    controller: .xbox,
                    batteryPercent: 84,
                    connection: .bluetooth,
                    progress: 0.78
                ),
                PopupToastItem.controllerConnected(
                    controller: .dualsense,
                    connection: .usbC,
                    progress: 0.64
                ),
                PopupToastItem.controllerConnected(
                    controller: .switchPro,
                    batteryPercent: 14,
                    connection: .bluetooth,
                    progress: 0.42
                )
            ],
            autoScheduleTimers: false
        )

        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: ctrlGalleryCenter
            ),
            theme: .dark,
            filename: "popup_ctrl_gallery_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: ctrlGalleryCenter
            ),
            theme: .light,
            filename: "popup_ctrl_gallery_light.png"
        )

        // 6-Controller MIT Vector Contact Check (all 6 silhouettes inside 38x38 Ring Timer on #162A45)
        try render(
            ControllerVectorContactSheet(),
            theme: .dark,
            filename: "popup_ctrl_vectors_dark.png"
        )

        // Card 02 Progress Gallery: Preparing shaders (68%), Shaders ready (100% + Play), Up to date (100% + Restart)
        let itTakesTwo = snapshotGames[0]
        let hollowKnight = snapshotGames[2]
        let hades2 = snapshotGames[3]

        let progressGalleryCenter = PopupToastCenter(
            initialItems: [
                PopupToastItem.progressTask(
                    metadata: ProgressToastMetadata(task: .shaders, game: itTakesTwo, progress: 0.68)
                ),
                PopupToastItem.progressTask(
                    metadata: ProgressToastMetadata(task: .shaders, game: itTakesTwo, progress: 1.0)
                ),
                PopupToastItem.progressTask(
                    metadata: ProgressToastMetadata(task: .update, subject: "Version 1.2", progress: 1.0)
                )
            ],
            autoScheduleTimers: false
        )

        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: progressGalleryCenter
            ),
            theme: .dark,
            filename: "popup_progress_gallery_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: progressGalleryCenter
            ),
            theme: .light,
            filename: "popup_progress_gallery_light.png"
        )

        // Card 02 2x3 Studio Contact Sheet (In-Progress vs 100% Complete across Shaders, Install, Update + 3x Ring Strip)
        try render(
            ProgressStatesContactSheet(itTakesTwo: itTakesTwo, hollowKnight: hollowKnight),
            theme: .dark,
            filename: "popup_progress_states_dark.png"
        )

        // Card 03 Game Launch (Coral Stop) Gallery: Starting game (orbiting arc) + Now playing (settled 100% ring)
        let launchGalleryCenter = PopupToastCenter(
            initialItems: [
                PopupToastItem.gameLaunch(
                    metadata: LaunchToastMetadata(game: itTakesTwo, phase: .starting)
                ),
                PopupToastItem.gameLaunch(
                    metadata: LaunchToastMetadata(game: hades2, phase: .running)
                ),
                PopupToastItem.gameLaunch(
                    metadata: LaunchToastMetadata(game: hollowKnight, phase: .starting)
                )
            ],
            autoScheduleTimers: false
        )

        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: launchGalleryCenter
            ),
            theme: .dark,
            filename: "popup_launch_gallery_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: launchGalleryCenter
            ),
            theme: .light,
            filename: "popup_launch_gallery_light.png"
        )

        // Card 04 Library Synced (Steam Crest, No Tick, Quiet X) Gallery: all 3 sync events stacked on Home
        let syncGalleryCenter = PopupToastCenter(
            initialItems: [
                PopupToastItem.librarySynced(
                    event: .library(gameCount: 12),
                    progress: 0.78
                ),
                PopupToastItem.librarySynced(
                    event: .newGame(title: "Hades II"),
                    progress: 0.62
                ),
                PopupToastItem.librarySynced(
                    event: .cloudSaves(gameTitle: "It Takes Two"),
                    progress: 0.46
                )
            ],
            autoScheduleTimers: false
        )

        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: syncGalleryCenter
            ),
            theme: .dark,
            filename: "popup_sync_gallery_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: syncGalleryCenter
            ),
            theme: .light,
            filename: "popup_sync_gallery_light.png"
        )

        // Card 05 Battery Low (Coral Controller + Quiet X) Gallery: Xbox 15%, DualSense 8%, Switch Joy-Con 4% left
        let batteryLowGalleryCenter = PopupToastCenter(
            initialItems: [
                PopupToastItem.controllerBatteryLow(
                    controller: .xbox,
                    batteryPercent: 15,
                    progress: 0.78
                ),
                PopupToastItem.controllerBatteryLow(
                    controller: .dualsense,
                    batteryPercent: 8,
                    progress: 0.62
                ),
                PopupToastItem.controllerBatteryLow(
                    controller: .joycon,
                    batteryPercent: 4,
                    progress: 0.44
                )
            ],
            autoScheduleTimers: false
        )

        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: batteryLowGalleryCenter
            ),
            theme: .dark,
            filename: "popup_battery_low_gallery_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: batteryLowGalleryCenter
            ),
            theme: .light,
            filename: "popup_battery_low_gallery_light.png"
        )

        // Card 06 Steam Offline (Solid Cut + Soft Retry) Gallery: Check your connection & Cloud saves paused
        let offlineGalleryCenter = PopupToastCenter(
            initialItems: [
                PopupToastItem.steamOffline(
                    reason: .connection,
                    progress: 0.78
                ),
                PopupToastItem.steamOffline(
                    reason: .cloudSavesPaused,
                    progress: 0.56
                )
            ],
            autoScheduleTimers: false
        )

        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: offlineGalleryCenter
            ),
            theme: .dark,
            filename: "popup_offline_gallery_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: offlineGalleryCenter
            ),
            theme: .light,
            filename: "popup_offline_gallery_light.png"
        )

        // Card 06 3x Zoomed Ring Cutout Fidelity Check (pure white Solid Cut cloud + coral ring on Steam Navy & Hover Navy)
        try render(
            OfflineVectorContactSheet(),
            theme: .dark,
            filename: "popup_offline_vectors_dark.png"
        )

        // Card 07 Launch Failed (Art Coral Ring + Soft Retry) Gallery: It Takes Two, Hades II, Hollow Knight
        let launchFailedGalleryCenter = PopupToastCenter(
            initialItems: [
                PopupToastItem.launchFailed(
                    game: itTakesTwo,
                    reason: .couldNotLaunch,
                    progress: 0.78
                ),
                PopupToastItem.launchFailed(
                    game: hades2,
                    reason: .closedUnexpectedly,
                    progress: 0.60
                ),
                PopupToastItem.launchFailed(
                    game: hollowKnight,
                    reason: .couldNotLaunch,
                    progress: 0.44
                )
            ],
            autoScheduleTimers: false
        )

        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: launchFailedGalleryCenter
            ),
            theme: .dark,
            filename: "popup_launch_failed_gallery_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: launchFailedGalleryCenter
            ),
            theme: .light,
            filename: "popup_launch_failed_gallery_light.png"
        )

        // Card 08 Sign in Again (Steam Coral + Soft Sign in) Gallery: Session expired & Confirm in Steam app
        let sessionGalleryCenter = PopupToastCenter(
            initialItems: [
                PopupToastItem.sessionExpired(
                    reason: .expired,
                    progress: 0.78
                ),
                PopupToastItem.sessionExpired(
                    reason: .confirmInApp,
                    progress: 0.54
                )
            ],
            autoScheduleTimers: false
        )

        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: sessionGalleryCenter
            ),
            theme: .dark,
            filename: "popup_session_gallery_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                toastCenter: sessionGalleryCenter
            ),
            theme: .light,
            filename: "popup_session_gallery_light.png"
        )

        // Master 2x4 Verification Sheet: All 8 Locked Steam Navy Popup Cards Side-by-Side on #0A0B0E
        try render(
            MasterEightPopupSheet(
                itTakesTwo: itTakesTwo,
                hades2: hades2
            ),
            theme: .dark,
            filename: "popup_all_8_master_dark.png"
        )

        // Locked Controllers Side Drawer (372pt) + Locked Navy Bridge Bluetooth CTA (Dark & Light)
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                isAllGamesOpen: .constant(false),
                isControllersPanelOpen: .constant(true)
            ),
            theme: .dark,
            filename: "home_drawer_empty_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isInfoExpanded: .constant(false),
                isAllGamesOpen: .constant(false),
                isControllersPanelOpen: .constant(true)
            ),
            theme: .light,
            filename: "home_drawer_empty_light.png"
        )

        // Connected Controllers Side Drawer (Minimal List + Configure CTA) (Dark & Light)
        let sampleControllers = ConnectedControllerDevice.samplePreviewDevices()
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isControllersPanelOpen: .constant(true),
                connectedDevices: sampleControllers,
                showControllerNavHint: true,
                controllerPromptStyle: .xbox
            ),
            theme: .dark,
            filename: "home_drawer_connected_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                isControllersPanelOpen: .constant(true),
                connectedDevices: sampleControllers,
                showControllerNavHint: true,
                controllerPromptStyle: .xbox
            ),
            theme: .light,
            filename: "home_drawer_connected_light.png"
        )

        // Live Gamepad Hardware Tester & Locked Dual Precision Tune Window (Dark & Light)
        let activeDiag = LiveGamepadDiagnosticState.sampleActiveState(for: .xbox)
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                connectedDevices: sampleControllers,
                testerDevice: sampleControllers[0],
                gamepadDiagnostics: activeDiag,
                initialTesterTab: .test
            ),
            theme: .dark,
            filename: "controller_tester_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                connectedDevices: sampleControllers,
                testerDevice: sampleControllers[0],
                gamepadDiagnostics: activeDiag,
                initialTesterTab: .test
            ),
            theme: .light,
            filename: "controller_tester_light.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                connectedDevices: sampleControllers,
                testerDevice: sampleControllers[0],
                gamepadDiagnostics: activeDiag,
                initialTesterTab: .tune
            ),
            theme: .dark,
            filename: "controller_tune_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                connectedDevices: sampleControllers,
                testerDevice: sampleControllers[0],
                gamepadDiagnostics: activeDiag,
                initialTesterTab: .tune
            ),
            theme: .light,
            filename: "controller_tune_light.png"
        )
        let swProDev = ConnectedControllerDevice(id: "preview-swpro", kind: .switchPro, name: "Switch Pro", connection: .bluetooth, batteryPercent: 71)
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                connectedDevices: [swProDev],
                testerDevice: swProDev,
                gamepadDiagnostics: LiveGamepadDiagnosticState.sampleActiveState(for: .switchPro),
                initialTesterTab: .test
            ),
            theme: .dark,
            filename: "controller_tester_switchpro_dark.png"
        )

        // Choreographed Splash Screen Storyboard (Steam Crank -> Titanium M -> SteaMetal)
        try render(
            SplashChoreographySheet(),
            theme: .dark,
            filename: "splash_steam_then_m_dark.png"
        )

        // Locked Two-Tab Expected & Original Benchmark Sheet (Dark, Light, Recorded Dial + Wave, Unplayed)
        let m4Spec = MacHardwareSpec.presetM4Base16GB(availableStorageGB: 148)
        let ittGame = snapshotGames[0] // It Takes Two
        let ittReport = PlayabilityEngine.evaluate(game: ittGame, hardware: m4Spec)
        let ittBenchmark = RecordedGameBenchmark.sampleRecorded(for: ittGame, report: ittReport, hardware: m4Spec)
        let cpGame = snapshotGames[8] // Cyberpunk 2077 (Cloud)
        let cpReport = PlayabilityEngine.evaluate(game: cpGame, hardware: m4Spec)
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                hardwareSpec: m4Spec,
                playabilitySheetGame: ittGame,
                playabilitySheetReport: ittReport,
                playabilitySheetBenchmark: nil,
                initialPlayabilityTab: .expected
            ),
            theme: .dark,
            filename: "playability_report_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(8),
                hardwareSpec: m4Spec,
                playabilitySheetGame: cpGame,
                playabilitySheetReport: cpReport,
                playabilitySheetBenchmark: nil,
                initialPlayabilityTab: .expected
            ),
            theme: .light,
            filename: "playability_report_light.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                hardwareSpec: m4Spec,
                playabilitySheetGame: ittGame,
                playabilitySheetReport: ittReport,
                playabilitySheetBenchmark: ittBenchmark,
                initialPlayabilityTab: .benchmark
            ),
            theme: .dark,
            filename: "playability_benchmark_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                hardwareSpec: m4Spec,
                playabilitySheetGame: ittGame,
                playabilitySheetReport: ittReport,
                playabilitySheetBenchmark: nil,
                initialPlayabilityTab: .benchmark
            ),
            theme: .dark,
            filename: "playability_benchmark_unplayed_dark.png"
        )

        // Locked Pure Floating Performance Tab (Live Dark/Light, Background, Logs)
        let perfProfiler = FrametimeRingProfiler()
        for i in 0..<120 {
            let ms = 13.5 + sin(Double(i) * 0.25) * 0.45
            perfProfiler.record(frametimeMs: ms, width: 1920, height: 1080)
        }
        let perfLogs = SteaMetalLogStore()
        perfLogs.seedInitialRuntimeEntries(chipName: m4Spec.chipName, memoryGB: m4Spec.unifiedMemoryGB)
        perfLogs.append(level: .notice, category: .controller, message: "Xbox Wireless connected over Bluetooth (84% battery).")
        perfLogs.append(level: .notice, category: .playability, message: "Checked It Takes Two for Apple M4: Optimal at 1080p High.")
        perfLogs.append(level: .info, category: .metal, message: "Pre-warmed 142 graphics shaders before launch with zero hitches.")

        let sampleTelemetry = SystemTelemetrySnapshot(
            timestamp: Date(),
            cpuPercent: 24.0,
            gpuPercent: 68.0,
            gpuRendererPercent: 64.0,
            gpuTilerPercent: 28.0,
            gpuInUseMemoryMB: 2140.0,
            metalAllocatedMB: 410.0,
            metalWorkingSetMaxGB: 10.7,
            memoryUsedGB: 7.8,
            memoryTotalGB: 16.0,
            memoryCompressedGB: 1.1,
            appMemoryMB: 62.0,
            wineProcessCount: 2,
            wineMemoryMB: 1840.0,
            thermal: .nominal,
            isLowPowerMode: false
        )
        let sampleBgTasks = [
            BackgroundTaskUsage(id: "game", name: "It Takes Two", detail: "Active session · 1080p High", stateLabel: "Running", cpuPercent: 21.4, memoryMB: 7577, isActive: true),
            BackgroundTaskUsage(id: "core", name: "SteaMetal Core", detail: "Display, audio & overlay", stateLabel: "Active", cpuPercent: 1.2, memoryMB: 62, isActive: true),
            BackgroundTaskUsage(id: "pad", name: "Controllers", detail: "Xbox Wireless · Bluetooth", stateLabel: "Connected", cpuPercent: 0.2, memoryMB: 6, isActive: true),
            BackgroundTaskUsage(id: "upd", name: "Auto-Update", detail: "v0.4.0 · Up to date", stateLabel: "Idle", cpuPercent: 0.0, memoryMB: 2, isActive: false)
        ]

        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                activeTab: .constant(.performance),
                hardwareSpec: m4Spec,
                telemetrySnapshot: sampleTelemetry,
                frametimesMs: perfProfiler.recentFrametimesMs(maxPoints: 90),
                frametimeMetrics: perfProfiler.computeMetrics(),
                backgroundTasks: sampleBgTasks,
                logStore: perfLogs,
                initialPerformanceSubTab: .live
            ),
            theme: .dark,
            filename: "performance_logs_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                activeTab: .constant(.performance),
                hardwareSpec: m4Spec,
                telemetrySnapshot: sampleTelemetry,
                frametimesMs: perfProfiler.recentFrametimesMs(maxPoints: 90),
                frametimeMetrics: perfProfiler.computeMetrics(),
                backgroundTasks: sampleBgTasks,
                logStore: perfLogs,
                initialPerformanceSubTab: .live
            ),
            theme: .light,
            filename: "performance_logs_light.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                activeTab: .constant(.performance),
                hardwareSpec: m4Spec,
                telemetrySnapshot: sampleTelemetry,
                frametimesMs: perfProfiler.recentFrametimesMs(maxPoints: 90),
                frametimeMetrics: perfProfiler.computeMetrics(),
                backgroundTasks: sampleBgTasks,
                logStore: perfLogs,
                initialPerformanceSubTab: .background
            ),
            theme: .dark,
            filename: "performance_background_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                activeTab: .constant(.performance),
                hardwareSpec: m4Spec,
                telemetrySnapshot: sampleTelemetry,
                frametimesMs: perfProfiler.recentFrametimesMs(maxPoints: 90),
                frametimeMetrics: perfProfiler.computeMetrics(),
                backgroundTasks: sampleBgTasks,
                logStore: perfLogs,
                initialPerformanceSubTab: .logs
            ),
            theme: .dark,
            filename: "performance_logs_tab_dark.png"
        )

        // System Tab: Hardware Spec + Background Auto-Updater + GPU Guard
        let sysUpdater = AutoUpdateChecker(currentVersion: SteaMetalVersion(major: 0, minor: 4, patch: 0))
        sysUpdater.status = .upToDate(current: SteaMetalVersion(major: 0, minor: 4, patch: 0), checkedAt: Date())
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                activeTab: .constant(.system),
                hardwareSpec: m4Spec,
                updateChecker: sysUpdater
            ),
            theme: .dark,
            filename: "system_updater_dark.png"
        )

        // Locked Console Mode (`Cinema Shelf` + Desktop Entry + `[M]enu` 03 Split Header + Real Open-Source SVGs)
        let psDualSense = ConnectedControllerDevice(
            id: "snap-ps-dualsense",
            kind: .dualsense,
            name: "DualSense",
            connection: .bluetooth,
            batteryPercent: 84
        )
        let xboxWireless = ConnectedControllerDevice(
            id: "snap-xbox-wireless",
            kind: .xbox,
            name: "Xbox Wireless",
            connection: .bluetooth,
            batteryPercent: 84
        )

        // 1. Console Cinema Shelf (PlayStation real AL2009man Matte + Kenney Outline + Simple Icons SVGs)
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .library, isMenuOpen: false)),
                connectedDevices: [psDualSense],
                hardwareSpec: m4Spec,
                telemetrySnapshot: sampleTelemetry,
                frametimesMs: perfProfiler.recentFrametimesMs(maxPoints: 90),
                frametimeMetrics: perfProfiler.computeMetrics(),
                backgroundTasks: sampleBgTasks,
                logStore: perfLogs,
                updateChecker: sysUpdater,
                showControllerNavHint: false,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            filename: "console_cinema_shelf_ps_dark.png"
        )

        // 2. Console Cinema Shelf (Xbox Wireless real Kenney Outline SVGs)
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(2),
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .library, isMenuOpen: false)),
                connectedDevices: [xboxWireless],
                hardwareSpec: m4Spec,
                telemetrySnapshot: sampleTelemetry,
                frametimesMs: perfProfiler.recentFrametimesMs(maxPoints: 90),
                frametimeMetrics: perfProfiler.computeMetrics(),
                backgroundTasks: sampleBgTasks,
                logStore: perfLogs,
                updateChecker: sysUpdater,
                showControllerNavHint: false,
                controllerPromptStyle: .xbox
            ),
            theme: .dark,
            filename: "console_cinema_shelf_xbox_dark.png"
        )

        // 3. Console [M]enu Overlay (`03 Split Header` Center Focus, Row 0 focused, DualSense 84% BT)
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                consoleMode: .constant(
                    ConsoleModeState(
                        isActive: true,
                        activeTab: .library,
                        isMenuOpen: true,
                        menuFocusIndex: 0,
                        isPerformanceHUDEnabled: true,
                        frameLimit: .fps60,
                        volumePercent: 78
                    )
                ),
                connectedDevices: [psDualSense],
                hardwareSpec: m4Spec,
                telemetrySnapshot: sampleTelemetry,
                frametimesMs: perfProfiler.recentFrametimesMs(maxPoints: 90),
                frametimeMetrics: perfProfiler.computeMetrics(),
                backgroundTasks: sampleBgTasks,
                logStore: perfLogs,
                updateChecker: sysUpdater,
                showControllerNavHint: false,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            filename: "console_menu_center_dark.png"
        )

        // 4. Desktop Mode with DualSense Connected: clean top-right `Console [PS]` pill, zero bottom banner
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                consoleMode: .constant(ConsoleModeState(isActive: false)),
                connectedDevices: [psDualSense],
                hardwareSpec: m4Spec,
                showControllerNavHint: false,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            filename: "desktop_console_entry_dark.png"
        )

        // 5. Console Mode -> Performance Tab (`01 Pure Floating` Live Sub-Pane, Zero Card Boxes, Zero Copy Logs)
        let consolePerfLogs = SteaMetalLogStore()
        consolePerfLogs.append(level: .notice, category: .metal, message: "Pre-warmed 142 graphics shaders before launch with zero hitches.")
        consolePerfLogs.append(level: .notice, category: .controller, message: "DualSense connected over Bluetooth (84% battery).")
        consolePerfLogs.append(level: .info, category: .playability, message: "Checked It Takes Two for Apple M4: Optimal at 1080p High.")
        consolePerfLogs.append(level: .info, category: .updater, message: "Background update check completed quietly (v0.4.0 current).")
        consolePerfLogs.append(level: .info, category: .metal, message: "DXMT MetalFX spatial swapchain active at 1920x1080.")
        consolePerfLogs.append(level: .info, category: .engine, message: "GPU Guard monitoring idle background browser processes.")

        let mbpIdentity = MacDeviceIdentity.resolve(
            modelIdentifier: "Mac16,1",
            hardware: m4Spec,
            osVersion: OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 1)
        )

        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                consoleMode: .constant(
                    ConsoleModeState(
                        isActive: true,
                        activeTab: .performance,
                        performanceSubTab: .live,
                        isMenuOpen: false
                    )
                ),
                connectedDevices: [psDualSense],
                hardwareSpec: m4Spec,
                deviceIdentity: mbpIdentity,
                telemetrySnapshot: sampleTelemetry,
                frametimesMs: perfProfiler.recentFrametimesMs(maxPoints: 90),
                frametimeMetrics: perfProfiler.computeMetrics(),
                backgroundTasks: sampleBgTasks,
                logStore: consolePerfLogs,
                updateChecker: sysUpdater,
                isGpuGuardEnabled: true,
                showControllerNavHint: false,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            filename: "console_perf_floating_live_dark.png"
        )

        // 6. Console Mode -> Performance Tab (`01 Pure Floating` Logs Sub-Pane, Box-Free 6 Rows, Zero Copy Logs)
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                consoleMode: .constant(
                    ConsoleModeState(
                        isActive: true,
                        activeTab: .performance,
                        performanceSubTab: .logs,
                        isMenuOpen: false
                    )
                ),
                connectedDevices: [psDualSense],
                hardwareSpec: m4Spec,
                deviceIdentity: mbpIdentity,
                telemetrySnapshot: sampleTelemetry,
                frametimesMs: perfProfiler.recentFrametimesMs(maxPoints: 90),
                frametimeMetrics: perfProfiler.computeMetrics(),
                backgroundTasks: sampleBgTasks,
                logStore: consolePerfLogs,
                updateChecker: sysUpdater,
                isGpuGuardEnabled: true,
                showControllerNavHint: false,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            filename: "console_perf_logs_dark.png"
        )

        // 7. Console Mode -> System Tab (`03 Editorial About` with Real Mac Portrait, Up to Date)
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                consoleMode: .constant(
                    ConsoleModeState(
                        isActive: true,
                        activeTab: .system,
                        systemFocusIndex: 0,
                        graphicsEngine: .autoMetal,
                        shaderCacheCleared: false,
                        systemUpdateStage: .current,
                        isMenuOpen: false
                    )
                ),
                connectedDevices: [psDualSense],
                hardwareSpec: m4Spec,
                deviceIdentity: mbpIdentity,
                telemetrySnapshot: sampleTelemetry,
                frametimesMs: perfProfiler.recentFrametimesMs(maxPoints: 90),
                frametimeMetrics: perfProfiler.computeMetrics(),
                backgroundTasks: sampleBgTasks,
                logStore: consolePerfLogs,
                updateChecker: sysUpdater,
                isGpuGuardEnabled: true,
                showControllerNavHint: false,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            filename: "console_system_editorial_dark.png"
        )

        // 8. Console Mode -> System Tab (`03 Editorial About`, Silent Background Update Ready)
        let updateReadyChecker = AutoUpdateChecker(currentVersion: SteaMetalVersion(major: 0, minor: 4, patch: 0))
        updateReadyChecker.status = .updateAvailable(
            ReleaseUpdateInfo(
                version: SteaMetalVersion(major: 0, minor: 4, patch: 1),
                tagName: "v0.4.1",
                title: "SteaMetal 0.4.1",
                releaseNotes: "Background Metal improvements.",
                downloadURL: URL(string: "https://github.com/anandakrishnone/steametal/releases/tag/v0.4.1")!
            )
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                consoleMode: .constant(
                    ConsoleModeState(
                        isActive: true,
                        activeTab: .system,
                        systemFocusIndex: 0,
                        graphicsEngine: .autoMetal,
                        shaderCacheCleared: false,
                        systemUpdateStage: .available(version: "0.4.1"),
                        isMenuOpen: false
                    )
                ),
                connectedDevices: [psDualSense],
                hardwareSpec: m4Spec,
                deviceIdentity: mbpIdentity,
                telemetrySnapshot: sampleTelemetry,
                frametimesMs: perfProfiler.recentFrametimesMs(maxPoints: 90),
                frametimeMetrics: perfProfiler.computeMetrics(),
                backgroundTasks: sampleBgTasks,
                logStore: consolePerfLogs,
                updateChecker: updateReadyChecker,
                isGpuGuardEnabled: true,
                showControllerNavHint: false,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            filename: "console_system_update_ready_dark.png"
        )

        // 9 & 10. Desktop System Tab aligned to locked `03 Editorial About` (Obsidian Dark & Ceramic Light)
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                activeTab: .constant(.system),
                consoleMode: .constant(
                    ConsoleModeState(
                        isActive: false,
                        graphicsEngine: .autoMetal,
                        shaderCacheCleared: false,
                        systemUpdateStage: .current
                    )
                ),
                connectedDevices: [psDualSense],
                hardwareSpec: m4Spec,
                deviceIdentity: mbpIdentity,
                updateChecker: sysUpdater,
                isGpuGuardEnabled: true,
                signedInAccountName: "player.m4",
                showControllerNavHint: false,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            filename: "desktop_system_editorial_dark.png"
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                activeTab: .constant(.system),
                consoleMode: .constant(
                    ConsoleModeState(
                        isActive: false,
                        graphicsEngine: .autoMetal,
                        shaderCacheCleared: false,
                        systemUpdateStage: .current
                    )
                ),
                connectedDevices: [psDualSense],
                hardwareSpec: m4Spec,
                deviceIdentity: mbpIdentity,
                updateChecker: sysUpdater,
                isGpuGuardEnabled: true,
                signedInAccountName: "player.m4",
                showControllerNavHint: false,
                controllerPromptStyle: .playstation
            ),
            theme: .light,
            filename: "desktop_system_editorial_light.png"
        )

        // 11. Console Mode Flush Action Column Popup (Controller Connected + PS5 Outline `[X] Setup`)
        let consoleCtrlToastCenter = PopupToastCenter(
            initialItems: [
                PopupToastItem.controllerConnected(
                    controller: .dualsense,
                    batteryPercent: 84,
                    connection: .bluetooth,
                    progress: 0.78
                )
            ],
            autoScheduleTimers: false
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                toastCenter: consoleCtrlToastCenter,
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .library, isMenuOpen: false)),
                connectedDevices: [psDualSense],
                hardwareSpec: m4Spec,
                deviceIdentity: mbpIdentity,
                showControllerNavHint: false,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            filename: "console_popup_flush_ps_dark.png"
        )

        // 12. Console Mode Flush Action Column Popup (Card 03: It Takes Two · Starting game + Coral `[O] Stop`)
        let consoleLaunchToastCenter = PopupToastCenter(
            initialItems: [
                PopupToastItem.gameLaunch(
                    metadata: LaunchToastMetadata(game: itTakesTwo, phase: .starting)
                )
            ],
            autoScheduleTimers: false
        )
        try render(
            HomeStageView(
                games: snapshotGames,
                activeGameIndex: .constant(0),
                toastCenter: consoleLaunchToastCenter,
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .library, isMenuOpen: false)),
                connectedDevices: [psDualSense],
                hardwareSpec: m4Spec,
                deviceIdentity: mbpIdentity,
                showControllerNavHint: false,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            filename: "console_popup_launch_ps_dark.png"
        )
    }

    private func render<V: View>(_ view: V, theme: SteaMetalTheme, filename: String) throws {
        let wrapped = view
            .frame(width: canvasSize.width, height: canvasSize.height)
            .environment(\.steametalTheme, theme)
            .environment(\.steametalSnapshotMode, true)
            .environment(\.colorScheme, theme.isDark ? .dark : .light)

        let renderer = ImageRenderer(content: wrapped)
        renderer.proposedSize = ProposedViewSize(canvasSize)
        renderer.scale = scale

        guard let cgImage = renderer.cgImage else {
            throw NSError(
                domain: "SteaMetalSnapshots",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to rasterize \(filename)"]
            )
        }

        let targetURL = outputDir.appendingPathComponent(filename)
        guard let dest = CGImageDestinationCreateWithURL(
            targetURL as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw NSError(
                domain: "SteaMetalSnapshots",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Failed to open PNG destination \(targetURL.path)"]
            )
        }

        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw NSError(
                domain: "SteaMetalSnapshots",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "Failed to finalize PNG \(targetURL.path)"]
            )
        }

        print("[ok] \(filename) (\(cgImage.width)x\(cgImage.height))")
    }

    /// Renders real live-mode (`isSnapshot = false`) screens inside a real macOS `NSWindow` + `NSHostingView`
    /// using actual local Steam artwork (1920x620 JPEGs, logos, headers) to verify live window layout fidelity.
    func renderLiveAudit() throws {
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        let home = FileManager.default.homeDirectoryForCurrentUser
        let hw = MacHardwareSpec.detectCurrent()
        let identity = MacDeviceIdentity.detectCurrent(hardware: hw)
        let paths = SteaMetalRuntimePaths.discover(homeDirectory: home)
        let macSteamapps = home.appendingPathComponent("Library/Application Support/Steam/steamapps")

        let winManifests = SteamVDFParser.scanManifests(in: paths.sharedSteamapps)
        let macManifests = SteamVDFParser.scanManifests(in: macSteamapps)
        var liveGames = LiveSteamLibrarySyncService.mergeAndSort(
            windowsManifests: winManifests,
            macManifests: macManifests,
            cloudGames: [],
            hardware: hw,
            homeDirectory: home
        )
        if liveGames.isEmpty {
            liveGames = GameLibraryCatalog.defaultGames(resolveLocalArt: true)
        }

        let focusGame = liveGames[0]
        let report = PlayabilityEngine.evaluate(game: focusGame, hardware: hw)
        let dualSense = ConnectedControllerDevice(
            id: "audit-ds",
            kind: .dualsense,
            name: "DualSense",
            connection: .bluetooth,
            batteryPercent: 86
        )
        let logs = SteaMetalLogStore()
        logs.seedInitialRuntimeEntries(chipName: hw.chipName, memoryGB: hw.unifiedMemoryGB)
        let sampleTelemetry = AppleSiliconTelemetrySampler().sample(includeWineProcessScan: false)
        let sampleFrames: [Double] = (0..<60).map { i in 14.0 + sin(Double(i) * 0.25) * 1.1 }
        let profiler = FrametimeRingProfiler()
        for f in sampleFrames { profiler.record(frametimeMs: f, width: 1920, height: 1080) }
        let metrics = profiler.computeMetrics()

        // 01: Desktop Home Carousel (1200x780, live Steam artwork + Bell dot)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                hasNotificationBadge: true,
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1200, height: 780),
            filename: "live_01_home_carousel.png"
        )

        // 02: Playability Expected Sheet (exact modal that broke with 1920x620 art)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                playabilitySheetGame: focusGame,
                playabilitySheetReport: report,
                initialPlayabilityTab: .expected,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1200, height: 780),
            filename: "live_02_playability_expected.png"
        )

        // 03: Playability Benchmark Sheet
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                playabilitySheetGame: focusGame,
                playabilitySheetReport: report,
                initialPlayabilityTab: .benchmark,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1200, height: 780),
            filename: "live_03_playability_benchmark.png"
        )

        // 04: Desktop All Games Grid (live Steam artwork)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                isAllGamesOpen: .constant(true),
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1200, height: 780),
            filename: "live_04_all_games.png"
        )

        // 05: Desktop Performance Live (with active game artwork thumbnail)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                activeTab: .constant(.performance),
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                telemetrySnapshot: sampleTelemetry,
                frametimesMs: sampleFrames,
                frametimeMetrics: metrics,
                logStore: logs,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1200, height: 780),
            filename: "live_05_performance_live.png"
        )

        // 06: Desktop System Tab
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                activeTab: .constant(.system),
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1200, height: 780),
            filename: "live_06_system.png"
        )

        // 07: Console Mode Cinema Shelf (1440x900, real local library, real hero/logo/header art)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .library, isMenuOpen: false)),
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            size: CGSize(width: 1440, height: 900),
            filename: "live_07_console_library.png"
        )

        // 08: Console Mode System Tab (1440x900)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .system, isMenuOpen: false)),
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            size: CGSize(width: 1440, height: 900),
            filename: "live_08_console_system.png"
        )

        // 09: Controllers Side Drawer (1200x780)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                isControllersPanelOpen: .constant(true),
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1200, height: 780),
            filename: "live_09_controller_drawer.png"
        )

        // 10: Controller Tester Window - Test Tab (1200x780)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                connectedDevices: [dualSense],
                testerDevice: dualSense,
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                signedInAccountName: "anandakrishnone",
                initialTesterTab: .test
            ),
            theme: .dark,
            size: CGSize(width: 1200, height: 780),
            filename: "live_10_controller_tester.png"
        )

        // 11: Controller Tester Window - Tune Tab (1200x780)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                connectedDevices: [dualSense],
                testerDevice: dualSense,
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                signedInAccountName: "anandakrishnone",
                initialTesterTab: .tune
            ),
            theme: .dark,
            size: CGSize(width: 1200, height: 780),
            filename: "live_11_controller_tune.png"
        )

        // 12: Console Mode [M]enu Overlay (1440x900)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .library, isMenuOpen: true)),
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            size: CGSize(width: 1440, height: 900),
            filename: "live_12_console_menu.png"
        )

        // 13: Locked Notifications Drawer (02 Steam Navy Hero + Update Available + Recent Feed)
        let updateAvailableChecker = AutoUpdateChecker(currentVersion: SteaMetalVersion(major: 0, minor: 1, patch: 0, prerelease: "beta"))
        updateAvailableChecker.status = .updateAvailable(
            ReleaseUpdateInfo(
                version: SteaMetalVersion(major: 0, minor: 2, patch: 0, prerelease: "beta"),
                tagName: "v0.2.0-beta",
                title: "SteaMetal 0.2.0-beta",
                releaseNotes: "Refined Steam library sync and notifications drawer.",
                downloadURL: URL(string: "https://github.com/anandakrishnone/steametal/releases/download/v0.2.0-beta/SteaMetal-0.2.0-beta-AppleSilicon.dmg")!
            )
        )
        let sampleActivities: [NotificationActivityItem] = [
            NotificationActivityItem(
                kind: .sync,
                title: "Library synced",
                subtitle: "\(liveGames.count) games ready on \(hw.chipName)",
                timestamp: Date().addingTimeInterval(-120)
            ),
            NotificationActivityItem(
                kind: .controller,
                title: "DualSense connected",
                subtitle: "Bluetooth · 86%",
                timestamp: Date().addingTimeInterval(-420)
            )
        ]
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                isNotificationsPanelOpen: .constant(true),
                notificationActivities: sampleActivities,
                hasNotificationBadge: true,
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: updateAvailableChecker,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1200, height: 780),
            filename: "live_13_notifications_update.png"
        )

        // 14: Locked Notifications Drawer Empty State (Pinned Steam Navy Up to Date + Quiet Stillness)
        let upToDateChecker = AutoUpdateChecker(currentVersion: SteaMetalVersion(major: 0, minor: 2, patch: 0, prerelease: "beta"))
        upToDateChecker.status = .upToDate(
            current: SteaMetalVersion(major: 0, minor: 2, patch: 0, prerelease: "beta"),
            checkedAt: Date()
        )
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                isNotificationsPanelOpen: .constant(true),
                notificationActivities: [],
                hasNotificationBadge: false,
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1200, height: 780),
            filename: "live_14_notifications_empty.png"
        )

        // 15: Console Mode Library Cinema Shelf with No Controller (01 Magic Keycap Outline)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .library, isMenuOpen: false)),
                connectedDevices: [],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            size: CGSize(width: 1440, height: 900),
            filename: "live_15_console_keyboard_library.png"
        )

        // 16: Console Mode [M]enu Overlay with No Controller (Mac Keyboard Row 0 + Magic Keycap Outline)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .library, isMenuOpen: true)),
                connectedDevices: [],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            size: CGSize(width: 1440, height: 900),
            filename: "live_16_console_keyboard_menu.png"
        )

        // 17: Desktop Home Dead-Center Install CTA + Long Title Fit (Zero (i) Button)
        let longTitleOwnedGame = GameLibraryItem(
            id: "20920",
            title: "The Witcher 2: Assassins of Kings Enhanced Edition",
            installed: false,
            tag: "Owned",
            fpsLabel: "84 FPS",
            engineLabel: "DXMT + MSync",
            resolutionLabel: "1440p",
            sizeLabel: "25.0 GB",
            playedDetail: "Not installed",
            metaSummary: "Owned · 25.0 GB",
            cover: GameCoverSpec(
                bgTopHex: 0x1A1315,
                bgBottomHex: 0x0B0C10,
                accentPrimaryHex: 0xD94B4B,
                accentSecondaryHex: 0xE5B869,
                motif: .ring
            ),
            installPlatform: .cloudOnly
        )
        let longTitleDeck = [longTitleOwnedGame] + liveGames
        try renderLiveWindow(
            HomeStageView(
                games: longTitleDeck,
                activeGameIndex: .constant(0),
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1200, height: 780),
            filename: "live_17_home_install_long_title.png"
        )

        print("Live audit rendered 17 screens (\(liveGames.count) real local games) -> \(outputDir.path)")
    }

    /// Renders all 4 newly locked native SwiftUI surfaces at 2x Retina for visual verification & Ananda Judge audit:
    /// Desktop `01 Frosted Signal Bars`, Desktop `03 Full-Height Bell Drawer` (Dark + Light) & Completion Banner,
    /// Console `02 Hero Lockup & Unified Menu` (+ Hairline Split `Install | 64.5 GB`), and Console `01 Shelf-Down Grid`.
    func renderLockedInstallAudit() throws {
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        let home = FileManager.default.homeDirectoryForCurrentUser
        let hw = MacHardwareSpec.detectCurrent()
        let identity = MacDeviceIdentity.detectCurrent(hardware: hw)
        let paths = SteaMetalRuntimePaths.discover(homeDirectory: home)
        let macSteamapps = home.appendingPathComponent("Library/Application Support/Steam/steamapps")

        let winManifests = SteamVDFParser.scanManifests(in: paths.sharedSteamapps)
        let macManifests = SteamVDFParser.scanManifests(in: macSteamapps)
        var liveGames = LiveSteamLibrarySyncService.mergeAndSort(
            windowsManifests: winManifests,
            macManifests: macManifests,
            cloudGames: [],
            hardware: hw,
            homeDirectory: home
        )
        let catalogGames = GameLibraryCatalog.defaultGames(resolveLocalArt: true)
        if liveGames.count < 8 {
            let existingIDs = Set(liveGames.map(\.id))
            liveGames.append(contentsOf: catalogGames.filter { !existingIDs.contains($0.id) })
        }

        // Ensure an uninstalled hero title with real local Steam hero/logo art (Death Stranding if cached, else first uninstalled)
        let deathStrandingHero = GameLibraryCatalog.discoverLocalArtworkURL(appId: "1850570", homeDirectory: home)
        let deathStrandingLogo = GameLibraryCatalog.discoverLocalLogoURL(appId: "1850570", homeDirectory: home)
        let deathStrandingHeader = GameLibraryCatalog.discoverLocalHeaderURL(appId: "1850570", homeDirectory: home)
        let heroUninstalled = GameLibraryItem(
            id: "1850570",
            title: "Death Stranding",
            installed: false,
            tag: "Action",
            fpsLabel: "60 FPS",
            engineLabel: "Native Metal",
            resolutionLabel: "1440p",
            sizeLabel: "64.5 GB",
            playedDetail: "Not installed",
            metaSummary: "64.5 GB",
            cover: GameCoverSpec(
                bgTopHex: 0x1A1814,
                bgBottomHex: 0x0B0C10,
                accentPrimaryHex: 0xE5C07B,
                accentSecondaryHex: 0xD89B4F,
                motif: .ring
            ),
            localArtworkURL: deathStrandingHero ?? catalogGames[8].localArtworkURL,
            localLogoURL: deathStrandingLogo ?? catalogGames[8].localLogoURL,
            localHeaderURL: deathStrandingHeader ?? catalogGames[8].localHeaderURL,
            installPlatform: .cloudOnly
        )
        let deck: [GameLibraryItem] = [heroUninstalled] + liveGames.filter { $0.id != heroUninstalled.id }

        let activeInstall = ActiveInstallSnapshot(
            game: heroUninstalled,
            progress: 0.54,
            isPaused: false,
            isCompleted: false,
            speedMBs: 118
        )
        let pausedInstall = ActiveInstallSnapshot(
            game: heroUninstalled,
            progress: 0.54,
            isPaused: true,
            isCompleted: false,
            speedMBs: 0
        )
        let completedInstall = ActiveInstallSnapshot(
            game: heroUninstalled,
            progress: 1.0,
            isPaused: false,
            isCompleted: true,
            speedMBs: 0
        )

        let xboxCtrl = ConnectedControllerDevice(
            id: "audit-evofox",
            kind: .xbox,
            name: "EvoFox",
            connection: .bluetooth,
            batteryPercent: 86
        )
        let logs = SteaMetalLogStore()
        logs.seedInitialRuntimeEntries(chipName: hw.chipName, memoryGB: hw.unifiedMemoryGB)

        let upToDateChecker = AutoUpdateChecker(
            currentVersion: SteaMetalVersion(major: 0, minor: 4, patch: 0, prerelease: "beta")
        )
        upToDateChecker.status = .upToDate(
            current: SteaMetalVersion(major: 0, minor: 4, patch: 0, prerelease: "beta"),
            checkedAt: Date()
        )

        // 01 & 02: Desktop Hero 01 Frosted Signal Bars (Dark & Light)
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(0),
                activeInstall: activeInstall,
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1280, height: 820),
            filename: "01_desktop_hero_install_dark.png"
        )
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(0),
                activeInstall: activeInstall,
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .light,
            size: CGSize(width: 1280, height: 820),
            filename: "02_desktop_hero_install_light.png"
        )

        // 03: Desktop Hero Paused State (Flat bars, Resume CTA, flat monochrome Cancel)
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(0),
                activeInstall: pausedInstall,
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1280, height: 820),
            filename: "03_desktop_hero_paused_dark.png"
        )

        // 04 & 05: Desktop 03 Full-Height Bell Drawer with Top Art-Bleed Strip + Monochrome Update Footer (Dark & Light)
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(1),
                isNotificationsPanelOpen: .constant(true),
                notificationActivities: [],
                activeInstall: activeInstall,
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1280, height: 820),
            filename: "04_desktop_bell_drawer_dark.png"
        )
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(1),
                isNotificationsPanelOpen: .constant(true),
                notificationActivities: [],
                activeInstall: activeInstall,
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .light,
            size: CGSize(width: 1280, height: 820),
            filename: "05_desktop_bell_drawer_light.png"
        )

        // 06: Desktop Off-Game Matte Obsidian Completion Banner under Bell
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(1),
                activeInstall: completedInstall,
                showInstallCompletionBanner: true,
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1280, height: 820),
            filename: "06_desktop_completion_banner_dark.png"
        )

        // 07: Console Mode Cinema Shelf Hairline Split [A] Install | 64.5 GB (Pure Logo, Zero 1/20 Counter)
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(0),
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .library, isMenuOpen: false)),
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                controllerPromptStyle: .xbox
            ),
            theme: .dark,
            size: CGSize(width: 1440, height: 900),
            filename: "07_console_hairline_install_idle.png"
        )

        // 08: Console Mode 02 Hero Lockup Active Installing under Pure Logo
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(0),
                activeInstall: activeInstall,
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .library, isMenuOpen: false)),
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                controllerPromptStyle: .xbox
            ),
            theme: .dark,
            size: CGSize(width: 1440, height: 900),
            filename: "08_console_hero_installing.png"
        )

        // 09: Console Mode Unified [M]enu with Embedded Art-Bleed Download Strip + Off-Game [Bell 54%] Capsule
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(1),
                activeInstall: activeInstall,
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .library, isMenuOpen: true)),
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                controllerPromptStyle: .xbox
            ),
            theme: .dark,
            size: CGSize(width: 1440, height: 900),
            filename: "09_console_unified_menu.png"
        )

        // 10: Console Mode 01 Shelf-Down All Games 4-Column OLED Grid (All | Installed | Not Installed, Live % Card)
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(0),
                activeInstall: activeInstall,
                consoleMode: .constant(
                    ConsoleModeState(
                        isActive: true,
                        activeTab: .library,
                        isAllGamesOpen: true,
                        allGamesFilter: .all,
                        allGamesFocusIndex: 0
                    )
                ),
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                controllerPromptStyle: .xbox
            ),
            theme: .dark,
            size: CGSize(width: 1440, height: 900),
            filename: "10_console_all_games_shelf_down.png"
        )

        // 11: Console Mode Off-Game Shelf Browsing with Gliding [Bell 54%] Capsule & Frosted Shelf Tile
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(1),
                activeInstall: activeInstall,
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .library, isMenuOpen: false)),
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                controllerPromptStyle: .xbox
            ),
            theme: .dark,
            size: CGSize(width: 1440, height: 900),
            filename: "11_console_off_game_pill.png"
        )

        // 12: Console Mode Off-Game Matte Obsidian Completion Banner
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(1),
                activeInstall: completedInstall,
                showInstallCompletionBanner: true,
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .library, isMenuOpen: false)),
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                controllerPromptStyle: .xbox
            ),
            theme: .dark,
            size: CGSize(width: 1440, height: 900),
            filename: "12_console_completion_banner.png"
        )

        // 13: Desktop Bell Drawer Populated Bare-Icon Monochrome Feed + Checking Perimeter Pill Trace
        let checkingChecker = AutoUpdateChecker(
            currentVersion: SteaMetalVersion(major: 0, minor: 4, patch: 0, prerelease: "beta")
        )
        checkingChecker.status = .checking
        let populatedActivities: [NotificationActivityItem] = [
            NotificationActivityItem(
                kind: .sync,
                title: "Library synced",
                subtitle: "\(deck.count) games ready on \(hw.chipName)",
                timestamp: Date().addingTimeInterval(-30)
            ),
            NotificationActivityItem(
                kind: .controller,
                title: "EvoFox connected",
                subtitle: "Bluetooth 86%",
                timestamp: Date().addingTimeInterval(-360)
            ),
            NotificationActivityItem(
                kind: .game,
                title: "Hollow Knight benchmark saved",
                subtitle: "120 FPS avg, 0 hitches",
                timestamp: Date().addingTimeInterval(-1800)
            )
        ]
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(1),
                isNotificationsPanelOpen: .constant(true),
                notificationActivities: populatedActivities,
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: checkingChecker,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1280, height: 820),
            filename: "13_desktop_bell_drawer_populated_checking.png"
        )

        // 14 & 15: Desktop Bell Drawer Finished Art-Bleed Strip (Installed + Solid Play, Dark & Light)
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(1),
                isNotificationsPanelOpen: .constant(true),
                notificationActivities: populatedActivities,
                activeInstall: completedInstall,
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .dark,
            size: CGSize(width: 1280, height: 820),
            filename: "14_desktop_bell_drawer_completed_dark.png"
        )
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(1),
                isNotificationsPanelOpen: .constant(true),
                notificationActivities: [],
                activeInstall: completedInstall,
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                signedInAccountName: "anandakrishnone"
            ),
            theme: .light,
            size: CGSize(width: 1280, height: 820),
            filename: "15_desktop_bell_drawer_completed_light.png"
        )

        // 16: Console Mode Unified [M]enu with .download Row Focused (Silk Border + Pause/Cancel Hints + Monochrome HUD)
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(1),
                activeInstall: activeInstall,
                consoleMode: .constant(
                    ConsoleModeState(
                        isActive: true,
                        activeTab: .library,
                        isMenuOpen: true,
                        menuFocusIndex: ConsoleMenuRow.download.rawValue
                    )
                ),
                connectedDevices: [xboxCtrl],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                controllerPromptStyle: .xbox
            ),
            theme: .dark,
            size: CGSize(width: 1440, height: 900),
            filename: "16_console_unified_menu_download_focused.png"
        )

        // 17: Console Mode 01 Shelf-Down All Games in Keyboard Mode ([ ] Filter Triggers + / Search + Arrow Prompts)
        try renderLiveWindow(
            HomeStageView(
                games: deck,
                activeGameIndex: .constant(0),
                activeInstall: activeInstall,
                consoleMode: .constant(
                    ConsoleModeState(
                        isActive: true,
                        activeTab: .library,
                        isAllGamesOpen: true,
                        allGamesFilter: .all,
                        allGamesFocusIndex: 0
                    )
                ),
                connectedDevices: [],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                updateChecker: upToDateChecker,
                controllerPromptStyle: .xbox
            ),
            theme: .dark,
            size: CGSize(width: 1440, height: 900),
            filename: "17_console_all_games_keyboard.png"
        )

        print("Locked install audit rendered 17 Retina screens (\(deck.count) games) -> \(outputDir.path)")
    }

    /// Runs an executable runtime assertion suite against compiled `SteaMetalCore`
    /// covering all 4 locked surfaces, install pause/resume/cancel/banner lifecycle,
    /// Console Shelf-Down All Games 2D focus/filter routing, and strict source hygiene.
    func runVerifySuite() throws {
        var passed = 0
        func check(_ cond: Bool, _ msg: String) throws {
            if !cond {
                throw NSError(domain: "SteaMetalVerify", code: 1, userInfo: [NSLocalizedDescriptionKey: "ASSERT FAILED: \(msg)"])
            }
            passed += 1
        }

        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        let uninstalled = games[8]
        try check(!uninstalled.installed, "games[8] should be uninstalled")
        try check(GameLibraryFilter.cloud.rawValue == "Not Installed", "cloud filter must be Not Installed, not Owned")
        try check(GameLibrarySearchEngine.emptyStateCopy(filter: .cloud, query: "").message == "No uninstalled games in your library.", "cloud empty state copy")
        try check(NotificationsDrawerSpec.width == 372, "drawer width 372")
        try check(NotificationsDrawerSpec.cornerRadius == 28, "drawer radius 28")
        try check(NotificationsDrawerSpec.emptyTitle == "No recent notifications", "empty title")
        try check(NotificationsDrawerSpec.emptySubtitle == "You are all caught up", "empty subtitle")
        try check(NotificationsSideDrawerView.minimumCheckAnimationMs >= 800, "check animation >= 800ms")

        let activeSnap = ActiveInstallSnapshot(game: uninstalled, progress: 0.54, isPaused: false, isCompleted: false, speedMBs: 118)
        try check(activeSnap.roundedPercent == 54, "roundedPercent 54")
        try check(abs(activeSnap.totalGB - 70.1) < 0.05, "totalGB 70.1")
        try check(activeSnap.downloadedOfTotalLabel.contains("of 70.1 GB"), "downloadedOfTotalLabel")
        try check(activeSnap.etaLabel.hasSuffix("left"), "etaLabel suffix")
        try check(activeSnap.speedLabel == "118 MB/s", "speedLabel 118 MB/s")
        try check(ActiveInstallSnapshot(game: uninstalled, progress: 0.54, isPaused: true, speedMBs: 0).etaLabel == "Paused", "paused ETA")
        try check(ActiveInstallSnapshot(game: uninstalled, progress: 1.0, isCompleted: true, speedMBs: 0).etaLabel == "Installed", "completed ETA")
        try check(abs((ActiveInstallSnapshot.parseTotalGB(from: "512 MB") ?? 0) - 0.5) < 0.01, "MB parsing")
        try check(ActiveInstallSnapshot.parseTotalGB(from: "Steam Library") == nil, "non-numeric size nil")

        let model = AppFlowModel(games: games, initialBeat: .home)
        model.activeGameIndex = 8
        model.installGame(uninstalled, initialProgress: 0.42)
        try check(model.installingGameID == uninstalled.id, "installingGameID set")
        try check(abs(model.installingGameProgress - 0.42) < 0.001, "installingGameProgress 0.42")
        try check(!model.isInstallPaused, "not paused initially")
        try check(model.activeInstallSnapshot?.roundedPercent == 42, "snapshot 42%")

        model.togglePauseInstall()
        try check(model.isInstallPaused, "paused after toggle")
        try check(model.activeInstallSnapshot?.etaLabel == "Paused", "snapshot paused ETA")

        model.togglePauseInstall()
        try check(!model.isInstallPaused, "resumed after second toggle")
        try check(model.installingGameID == uninstalled.id, "installingGameID retained on resume")

        model.cancelInstall()
        try check(model.installingGameID == nil, "installingGameID cleared on cancel")
        try check(model.activeInstallSnapshot == nil, "snapshot cleared on cancel")
        try check(!model.isInstallPaused, "pause flag cleared on cancel")

        var cs = ConsoleModeState(isActive: true, activeTab: .library)
        cs.openAllGames(focusedIndex: 1)
        try check(cs.isAllGamesOpen && cs.allGamesFocusIndex == 1, "openAllGames")
        try check(cs.moveAllGamesFocus(deltaRow: 0, deltaCol: 1, columns: 4, itemCount: 12) && cs.allGamesFocusIndex == 2, "moveRight in grid")
        try check(cs.moveAllGamesFocus(deltaRow: 1, deltaCol: 0, columns: 4, itemCount: 12) && cs.allGamesFocusIndex == 6, "moveDown in grid")
        try check(cs.moveAllGamesFocus(deltaRow: -1, deltaCol: 0, columns: 4, itemCount: 12) && cs.allGamesFocusIndex == 2, "moveUp in grid")
        try check(!cs.moveAllGamesFocus(deltaRow: -1, deltaCol: 0, columns: 4, itemCount: 12) && !cs.isAllGamesOpen, "moveUp top row returns to shelf")

        cs.openAllGames(focusedIndex: 0)
        cs.cycleAllGamesFilter(delta: 1)
        try check(cs.allGamesFilter == .installed, "filter cycle -> installed")
        cs.cycleAllGamesFilter(delta: 1)
        try check(cs.allGamesFilter == .cloud && cs.allGamesFilter.rawValue == "Not Installed", "filter cycle -> Not Installed")
        cs.cycleAllGamesFilter(delta: 1)
        try check(cs.allGamesFilter == .all, "filter cycle -> all")

        model.enterConsoleMode()
        model.handleControllerCommand(.moveDown)
        try check(model.consoleMode.isAllGamesOpen, "controller moveDown opens Shelf-Down All Games")
        model.handleControllerCommand(.nextFilter)
        try check(model.consoleMode.allGamesFilter == .installed, "controller RT/nextFilter cycles filter")
        model.handleControllerCommand(.previousFilter)
        try check(model.consoleMode.allGamesFilter == .all, "controller LT/previousFilter cycles filter")

        let prevSearchReq = model.consoleMode.allGamesSearchRequestID
        model.handleControllerCommand(.controllers)
        try check(model.consoleMode.allGamesSearchRequestID == prevSearchReq + 1, "controller Y focuses Search in All Games")
        try check(!model.consoleMode.isMenuOpen, "controller Y in All Games must not hijack to Menu")

        model.consoleMode.allGamesColumns = 3
        model.consoleMode.allGamesFocusIndex = 0
        model.handleControllerCommand(.moveDown)
        try check(model.consoleMode.allGamesFocusIndex == 3, "dynamic 3-column Down moves by 3")

        model.handleControllerCommand(.confirm)
        try check(!model.consoleMode.isAllGamesOpen, "controller confirm picks game and closes All Games")

        // Hardware LT/RT trigger hysteresis verification
        var triggerCmds: [ControllerNavCommand] = []
        let hub = ControllerHubModel()
        hub.onNavCommand = { cmd in triggerCmds.append(cmd) }
        hub.ingestLiveFrame(deviceID: "pad", timestampNs: 1_000_000, pressed: [], leftStick: .init(), rightStick: .init(), leftTrigger: 0.65, rightTrigger: 0.0)
        hub.ingestLiveFrame(deviceID: "pad", timestampNs: 2_000_000, pressed: [], leftStick: .init(), rightStick: .init(), leftTrigger: 0.80, rightTrigger: 0.0)
        hub.ingestLiveFrame(deviceID: "pad", timestampNs: 3_000_000, pressed: [], leftStick: .init(), rightStick: .init(), leftTrigger: 0.10, rightTrigger: 0.72)
        try check(triggerCmds == [.previousFilter, .nextFilter], "LT/RT trigger hysteresis emits single edges")

        // Keyboard X binding + zero-shift Hero Bar constants
        try check(
            HomeKeyAction.from(keyCode: 7, characters: "x", charactersIgnoringModifiers: "x", modifierFlags: [], isEditingText: false) == .openCheck,
            "keyboard x maps to secondary Check/Cancel"
        )
        try check(
            HomeKeyAction.from(keyCode: 12, characters: "q", charactersIgnoringModifiers: "q", modifierFlags: [], isEditingText: false) == .previousFilter,
            "keyboard q maps to previousFilter"
        )
        try check(
            HomeKeyAction.from(keyCode: 14, characters: "e", charactersIgnoringModifiers: "e", modifierFlags: [], isEditingText: false) == .nextFilter,
            "keyboard e maps to nextFilter"
        )
        try check(abs(MinimalSymmetricHeroBarSpec.primaryPillWidth - 188.0) < 0.01, "fixed primary CTA width 188pt")
        try check(abs(MinimalSymmetricHeroBarSpec.installingWingWidth - 168.0) < 0.01, "symmetric installing wing width 168pt")

        // Unified [M]enu .download row focus -> Pause -> Cancel -> focus returns to .controller
        model.installGame(uninstalled, initialProgress: 0.54)
        model.consoleMode.isMenuOpen = true
        model.consoleMode.menuFocusIndex = ConsoleMenuRow.controller.rawValue
        model.handleControllerCommand(.moveUp)
        try check(model.consoleMode.focusedRow == .download, "menu Up reaches .download strip when active")
        model.handleControllerCommand(.confirm)
        try check(model.isInstallPaused, "menu A pauses focused .download strip")
        model.handleControllerCommand(.tune)
        try check(model.installingGameID == nil, "menu X cancels focused .download strip")
        try check(model.consoleMode.focusedRow == .controller, "cancel shifts focus back to .controller")
        model.consoleMode.isMenuOpen = false

        // Launching a completed game clears stale completedInstallGame & completion banner
        model.completedInstallGame = games[0]
        model.showInstallCompletionBanner = true
        model.launchGame(games[0])
        try check(model.completedInstallGame == nil, "launchGame clears completedInstallGame")
        try check(!model.showInstallCompletionBanner, "launchGame dismisses completion banner")

        // Source hygiene scan across all modified/new core files
        let coreDir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("SteaMetalCore")
        for filename in [
            "InstallTelemetryViews.swift",
            "CenterStageCarouselView.swift",
            "MinimalSymmetricHeroBarView.swift",
            "NotificationsSideDrawerView.swift",
            "HomeHeaderView.swift",
            "ConsoleModeView.swift",
            "HomeStageView.swift",
            "RootFlowView.swift",
            "GameLibraryItem.swift"
        ] {
            let src = try String(contentsOf: coreDir.appendingPathComponent(filename), encoding: .utf8)
            try check(!src.contains("\u{2014}"), "\(filename) contains em-dash")
            try check(!src.contains("\u{2013}"), "\(filename) contains en-dash")
        }
        let notifSrc = try String(contentsOf: coreDir.appendingPathComponent("NotificationsSideDrawerView.swift"), encoding: .utf8)
        try check(!notifSrc.contains("0x162A45"), "NotificationsSideDrawerView still contains Steam Navy 0x162A45")
        try check(!notifSrc.contains("0x34D399"), "NotificationsSideDrawerView still contains loud green 0x34D399")
        try check(!notifSrc.contains("SHA-256"), "NotificationsSideDrawerView still exposes SHA-256 jargon")

        print("VERIFY_SUITE_PASS: \(passed)/\(passed) assertions passed.")
    }

    /// Renders multi-monitor responsive scaling audit screens (compact split, 13" Air, 27"/Ultrawide,
    /// full-edge header + background overlay blur, and compact modal fit) using real local Steam artwork.
    func renderScaleAudit() throws {
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        let home = FileManager.default.homeDirectoryForCurrentUser
        let hw = MacHardwareSpec.detectCurrent()
        let identity = MacDeviceIdentity.detectCurrent(hardware: hw)
        let paths = SteaMetalRuntimePaths.discover(homeDirectory: home)
        let macSteamapps = home.appendingPathComponent("Library/Application Support/Steam/steamapps")

        let winManifests = SteamVDFParser.scanManifests(in: paths.sharedSteamapps)
        let macManifests = SteamVDFParser.scanManifests(in: macSteamapps)
        var liveGames = LiveSteamLibrarySyncService.mergeAndSort(
            windowsManifests: winManifests,
            macManifests: macManifests,
            cloudGames: [],
            hardware: hw,
            homeDirectory: home
        )
        if liveGames.isEmpty {
            liveGames = GameLibraryCatalog.defaultGames(resolveLocalArt: true)
        }

        let dualSense = ConnectedControllerDevice(
            id: "scale-audit-ds",
            kind: .dualsense,
            name: "DualSense",
            connection: .bluetooth,
            batteryPercent: 86
        )
        let logs = SteaMetalLogStore()
        logs.seedInitialRuntimeEntries(chipName: hw.chipName, memoryGB: hw.unifiedMemoryGB)
        let sampleTelemetry = AppleSiliconTelemetrySampler().sample(includeWineProcessScan: false)
        let sampleFrames: [Double] = (0..<60).map { i in 14.0 + sin(Double(i) * 0.25) * 1.1 }
        let profiler = FrametimeRingProfiler()
        for f in sampleFrames { profiler.record(frametimeMs: f, width: 1920, height: 1080) }
        let metrics = profiler.computeMetrics()
        let sampleTasks: [BackgroundTaskUsage] = [
            BackgroundTaskUsage(
                id: "steam-client",
                name: "Steam Runtime Bridge",
                detail: "Library sync, achievements & cloud state",
                stateLabel: "Running",
                cpuPercent: 1.4,
                memoryMB: 312,
                isActive: true
            ),
            BackgroundTaskUsage(
                id: "metal-shader",
                name: "Metal Shader Cache",
                detail: "Pre-compiled DXMT pipeline store (2.4 GB)",
                stateLabel: "Ready",
                cpuPercent: 0.2,
                memoryMB: 184,
                isActive: true
            ),
            BackgroundTaskUsage(
                id: "controller-hid",
                name: "Controller HID Service",
                detail: "DualSense Bluetooth polling at 250 Hz",
                stateLabel: "Active",
                cpuPercent: 0.3,
                memoryMB: 48,
                isActive: true
            ),
            BackgroundTaskUsage(
                id: "wine-prefix",
                name: "Windows Translation Prefix",
                detail: "Standby until next Windows title launch",
                stateLabel: "Idle",
                cpuPercent: 0.0,
                memoryMB: 96,
                isActive: false
            )
        ]

        // 01: Compact Window Home Carousel (1024x660)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                hasNotificationBadge: true,
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                signedInAccountName: "player"
            ),
            theme: .dark,
            size: CGSize(width: 1024, height: 660),
            filename: "scale_compact_home_1024x660.png"
        )

        // 02: Compact Window Controller Tester Modal (920x640, verify zero clipping via modalFitScale)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                connectedDevices: [dualSense],
                testerDevice: dualSense,
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                signedInAccountName: "player",
                initialTesterTab: .test
            ),
            theme: .dark,
            size: CGSize(width: 920, height: 640),
            filename: "scale_compact_tester_920x640.png"
        )

        // 03: Wide External Monitor Performance Background (2200x960)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                activeTab: .constant(.performance),
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                telemetrySnapshot: sampleTelemetry,
                frametimesMs: sampleFrames,
                frametimeMetrics: metrics,
                backgroundTasks: sampleTasks,
                logStore: logs,
                initialPerformanceSubTab: .background,
                signedInAccountName: "player"
            ),
            theme: .dark,
            size: CGSize(width: 2200, height: 960),
            filename: "scale_wide_perf_bg_2200x960.png"
        )

        // 04: Wide External Monitor Performance Background + Controllers Drawer Open (verify edge header + full bg blur)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                isControllersPanelOpen: .constant(true),
                activeTab: .constant(.performance),
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                telemetrySnapshot: sampleTelemetry,
                frametimesMs: sampleFrames,
                frametimeMetrics: metrics,
                backgroundTasks: sampleTasks,
                logStore: logs,
                initialPerformanceSubTab: .background,
                signedInAccountName: "player"
            ),
            theme: .dark,
            size: CGSize(width: 2200, height: 960),
            filename: "scale_wide_drawer_blur_2200x960.png"
        )

        // 05: 27" / Ultrawide Home Carousel (2560x1200)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                hasNotificationBadge: true,
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                signedInAccountName: "player"
            ),
            theme: .dark,
            size: CGSize(width: 2560, height: 1200),
            filename: "scale_wide_home_2560x1200.png"
        )

        // 06: 34" Ultrawide Console Mode Cinema Shelf (2560x1080)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .library, isMenuOpen: false)),
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            size: CGSize(width: 2560, height: 1080),
            filename: "scale_wide_console_2560x1080.png"
        )

        // 07: 13" MacBook Air Console Mode Cinema Shelf (1280x800)
        try renderLiveWindow(
            HomeStageView(
                games: liveGames,
                activeGameIndex: .constant(0),
                consoleMode: .constant(ConsoleModeState(isActive: true, activeTab: .library, isMenuOpen: false)),
                connectedDevices: [dualSense],
                hardwareSpec: hw,
                deviceIdentity: identity,
                logStore: logs,
                controllerPromptStyle: .playstation
            ),
            theme: .dark,
            size: CGSize(width: 1280, height: 800),
            filename: "scale_compact_console_1280x800.png"
        )

        print("Scale audit rendered 7 multi-monitor screens (\(liveGames.count) real local games) -> \(outputDir.path)")
    }

    private func renderLiveWindow<V: View>(_ view: V, theme: SteaMetalTheme, size: CGSize, filename: String) throws {
        let root = view
            .frame(width: size.width, height: size.height)
            .environment(\.steametalTheme, theme)
            .environment(\.steametalSnapshotMode, false)
            .environment(\.colorScheme, theme.isDark ? .dark : .light)

        let hosting = NSHostingView(rootView: root)
        hosting.wantsLayer = true
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.appearance = NSAppearance(named: theme.isDark ? .darkAqua : .aqua)

        let window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = hosting.appearance
        window.contentView = hosting
        window.orderBack(nil)
        hosting.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.10))
        hosting.layoutSubtreeIfNeeded()
        hosting.displayIfNeeded()

        if let cgImage = renderLayerWithMetal(hosting: hosting, size: size, scale: 1.0) {
            let targetURL = outputDir.appendingPathComponent(filename)
            guard let dest = CGImageDestinationCreateWithURL(
                targetURL as CFURL,
                UTType.png.identifier as CFString,
                1,
                nil
            ) else {
                throw NSError(domain: "SteaMetalSnapshots", code: 5, userInfo: [NSLocalizedDescriptionKey: "Failed PNG destination for \(filename)"])
            }
            CGImageDestinationAddImage(dest, cgImage, nil)
            guard CGImageDestinationFinalize(dest) else {
                throw NSError(domain: "SteaMetalSnapshots", code: 5, userInfo: [NSLocalizedDescriptionKey: "Failed PNG finalize for \(filename)"])
            }
            window.orderOut(nil)
            return
        }

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            window.orderOut(nil)
            throw NSError(domain: "SteaMetalSnapshots", code: 4, userInfo: [NSLocalizedDescriptionKey: "Failed bitmap cache for \(filename)"])
        }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            window.orderOut(nil)
            throw NSError(domain: "SteaMetalSnapshots", code: 5, userInfo: [NSLocalizedDescriptionKey: "Failed PNG encode for \(filename)"])
        }
        try pngData.write(to: outputDir.appendingPathComponent(filename))
        window.orderOut(nil)
    }

    /// Renders a live `NSHostingView`'s CoreAnimation layer tree on Apple Silicon Metal via `CARenderer`
    /// so GPU filters (`.blur(radius: 18)`, Soft Focus flanks, Deep Cast shadows) match the live window 1:1.
    private func renderLayerWithMetal(hosting: NSView, size: CGSize, scale: CGFloat) -> CGImage? {
        guard let rootLayer = hosting.layer,
              let device = MTLCreateSystemDefaultDevice(),
              let commandQueue = device.makeCommandQueue() else {
            return nil
        }

        let pixelW = max(1, Int((size.width * scale).rounded()))
        let pixelH = max(1, Int((size.height * scale).rounded()))

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: pixelW,
            height: pixelH,
            mipmapped: false
        )
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            return nil
        }

        let renderer = CARenderer(mtlTexture: texture, options: [
            kCARendererColorSpace: CGColorSpaceCreateDeviceRGB(),
            kCARendererMetalCommandQueue: commandQueue
        ])
        renderer.layer = rootLayer
        renderer.bounds = CGRect(origin: .zero, size: size)

        CATransaction.flush()
        renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
        renderer.addUpdate(renderer.bounds)
        renderer.render()
        renderer.endFrame()

        // Deterministic GPU fence on the exact commandQueue used by CARenderer
        if let fence = commandQueue.makeCommandBuffer() {
            fence.commit()
            fence.waitUntilCompleted()
        }

        let bytesPerRow = pixelW * 4
        let raw = UnsafeMutableRawPointer.allocate(byteCount: bytesPerRow * pixelH, alignment: 16)
        defer { raw.deallocate() }
        texture.getBytes(
            raw,
            bytesPerRow: bytesPerRow,
            from: MTLRegionMake2D(0, 0, pixelW, pixelH),
            mipmapLevel: 0
        )

        // Flip vertically from CoreAnimation Metal origin (bottom-left) to standard top-left CGImage
        var flipped = Data(count: bytesPerRow * pixelH)
        flipped.withUnsafeMutableBytes { dstBuf in
            guard let dst = dstBuf.baseAddress else { return }
            for y in 0..<pixelH {
                let srcRow = raw.advanced(by: (pixelH - 1 - y) * bytesPerRow)
                let dstRow = dst.advanced(by: y * bytesPerRow)
                memcpy(dstRow, srcRow, bytesPerRow)
            }
        }

        guard let provider = CGDataProvider(data: flipped as CFData) else { return nil }
        let bitmapInfo = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue)
        return CGImage(
            width: pixelW,
            height: pixelH,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }
}

private struct ControllerVectorContactSheet: View {
    @Environment(\.steametalTheme) private var theme

    private let specs: [(HardwareControllerKind, Int?, ControllerConnectionType, Double)] = [
        (.xbox, 84, .bluetooth, 0.78),
        (.dualsense, nil, .usbC, 0.70),
        (.ds4, 78, .bluetooth, 0.62),
        (.switchPro, 14, .bluetooth, 0.44),
        (.joycon, 64, .bluetooth, 0.82),
        (.generic, nil, .usbC, 0.90)
    ]

    var body: some View {
        ZStack {
            theme.canvasBackground
                .ignoresSafeArea()

            VStack(spacing: 34) {
                VStack(spacing: 6) {
                    Text("Card 01 · 6 MIT Hardware Controller Vectors")
                        .font(.system(size: 24, weight: .semibold))
                        .tracking(-0.6)
                        .foregroundStyle(theme.primaryInk)
                    Text("Exact 1:1 Steam Navy (#162A45) 38x38 Ring Timer + 3x Cutout Fidelity Check")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.mutedInk)
                }

                // 2x3 Grid of exact 1:1 Steam Navy Card 01 popups
                VStack(spacing: 16) {
                    ForEach(0..<3, id: \.self) { row in
                        HStack(spacing: 18) {
                            ForEach(0..<2, id: \.self) { col in
                                let entry = specs[row * 2 + col]
                                let item = PopupToastItem.controllerConnected(
                                    controller: entry.0,
                                    batteryPercent: entry.1,
                                    connection: entry.2,
                                    progress: entry.3
                                )
                                SteamNavyPopupCardView(item: item)
                            }
                        }
                    }
                }

                // Magnified 3x silhouette inspection strip on Steam Navy (#162A45)
                HStack(spacing: 16) {
                    ForEach(specs, id: \.0.id) { entry in
                        let kind = entry.0
                        let ringSize = kind.ringIconSize(baseWidth: 23.0)
                        VStack(spacing: 10) {
                            ZStack {
                                Circle()
                                    .stroke(SteamNavyPopupSpec.ringTrackStroke, lineWidth: 2.5)
                                    .frame(width: 96, height: 96)
                                Circle()
                                    .trim(from: 0, to: CGFloat(entry.3))
                                    .stroke(
                                        (entry.1 ?? 100) < 20 && entry.2 == .bluetooth
                                            ? SteamNavyPopupSpec.warningAccent
                                            : Color.white,
                                        style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                                    )
                                    .rotationEffect(.degrees(-90))
                                    .frame(width: 96, height: 96)

                                HardwareControllerIconView(
                                    kind: kind,
                                    size: CGSize(width: ringSize.width * 2.8, height: ringSize.height * 2.8)
                                )
                                .foregroundStyle(Color.white)
                            }
                            .frame(width: 112, height: 112)
                            .background(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .fill(SteamNavyPopupSpec.surfaceFill)
                            )

                            Text(kind.displayName)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(theme.mutedInk)
                        }
                    }
                }
            }
            .padding(44)
        }
    }
}

private struct ProgressStatesContactSheet: View {
    @Environment(\.steametalTheme) private var theme

    let itTakesTwo: GameLibraryItem
    let hollowKnight: GameLibraryItem

    private var entries: [(String, ProgressToastMetadata)] {
        [
            ("Shaders 68%", ProgressToastMetadata(task: .shaders, game: itTakesTwo, progress: 0.68)),
            ("Shaders 100%", ProgressToastMetadata(task: .shaders, game: itTakesTwo, progress: 1.0)),
            ("Install 42%", ProgressToastMetadata(task: .install, game: hollowKnight, progress: 0.42)),
            ("Install 100%", ProgressToastMetadata(task: .install, game: hollowKnight, progress: 1.0)),
            ("Update 74%", ProgressToastMetadata(task: .update, subject: "Version 1.2", progress: 0.74)),
            ("Update 100%", ProgressToastMetadata(task: .update, subject: "Version 1.2", progress: 1.0))
        ]
    }

    var body: some View {
        let rows = entries
        ZStack {
            theme.canvasBackground
                .ignoresSafeArea()

            VStack(spacing: 34) {
                VStack(spacing: 6) {
                    Text("Card 02 · Progress & Shaders Artwork Ring")
                        .font(.system(size: 24, weight: .semibold))
                        .tracking(-0.6)
                        .foregroundStyle(theme.primaryInk)
                    Text("In-Progress vs 100% Complete Across Shaders, Install, and Update + 3x Ring Check")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.mutedInk)
                }

                // 2x3 Grid: Left = In Progress, Right = 100% Complete with Play / Restart CTA
                VStack(spacing: 16) {
                    ForEach(0..<3, id: \.self) { row in
                        HStack(spacing: 18) {
                            ForEach(0..<2, id: \.self) { col in
                                let meta = rows[row * 2 + col].1
                                SteamNavyPopupCardView(item: PopupToastItem.progressTask(metadata: meta))
                            }
                        }
                    }
                }

                // Magnified 3x Artwork Ring fidelity inspection strip on Steam Navy (#162A45)
                HStack(spacing: 16) {
                    ForEach(0..<rows.count, id: \.self) { idx in
                        let label = rows[idx].0
                        let meta = rows[idx].1
                        VStack(spacing: 10) {
                            ZStack {
                                Circle()
                                    .stroke(SteamNavyPopupSpec.ringTrackStroke, lineWidth: 5.0)
                                    .frame(width: 96, height: 96)

                                Circle()
                                    .trim(from: 0, to: CGFloat(meta.progress))
                                    .stroke(
                                        Color.white,
                                        style: StrokeStyle(lineWidth: 5.0, lineCap: .round)
                                    )
                                    .rotationEffect(.degrees(-90))
                                    .frame(width: 96, height: 96)

                                if let cover = meta.gameCover, meta.usesGameArtwork {
                                    ZStack {
                                        Circle()
                                            .fill(SteamNavyPopupSpec.progressArtBackdrop)
                                        GameCoverArtView(cover: cover)
                                            .opacity(
                                                meta.isComplete
                                                    ? SteamNavyPopupSpec.progressArtCompleteOpacity
                                                    : SteamNavyPopupSpec.progressArtActiveOpacity
                                            )
                                        if meta.isComplete {
                                            MagnifiedCheckGlyph()
                                                .stroke(
                                                    Color.white,
                                                    style: StrokeStyle(lineWidth: 6.2, lineCap: .round, lineJoin: .round)
                                                )
                                                .frame(width: 46, height: 46)
                                        }
                                    }
                                    .frame(width: 76, height: 76)
                                    .clipShape(Circle())
                                } else if meta.isComplete {
                                    MagnifiedCheckGlyph()
                                        .stroke(
                                            Color.white,
                                            style: StrokeStyle(lineWidth: 6.2, lineCap: .round, lineJoin: .round)
                                        )
                                        .frame(width: 46, height: 46)
                                } else {
                                    BrandIconView(size: 70)
                                }
                            }
                            .frame(width: 112, height: 112)
                            .background(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .fill(SteamNavyPopupSpec.surfaceFill)
                            )

                            Text(label)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(theme.mutedInk)
                        }
                    }
                }
            }
            .padding(44)
        }
    }
}

private struct MagnifiedCheckGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        var path = Path()
        path.move(to: CGPoint(x: 5.5 * sx, y: 12.5 * sy))
        path.addLine(to: CGPoint(x: 10.0 * sx, y: 17.0 * sy))
        path.addLine(to: CGPoint(x: 18.8 * sx, y: 7.8 * sy))
        return path
    }
}

private struct OfflineVectorContactSheet: View {
    @Environment(\.steametalTheme) private var theme

    var body: some View {
        ZStack {
            theme.canvasBackground
                .ignoresSafeArea()

            VStack(spacing: 40) {
                VStack(spacing: 6) {
                    Text("Card 06 · Steam Offline Solid Cut Cloud")
                        .font(.system(size: 24, weight: .semibold))
                        .tracking(-0.6)
                        .foregroundStyle(theme.primaryInk)
                    Text("Pure White Sculpted Cloud + Transparent Knockout Moat + Coral Ring + Soft Retry")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.mutedInk)
                }

                HStack(spacing: 20) {
                    SteamNavyPopupCardView(
                        item: PopupToastItem.steamOffline(reason: .connection, progress: 0.78)
                    )
                    SteamNavyPopupCardView(
                        item: PopupToastItem.steamOffline(reason: .cloudSavesPaused, progress: 0.56)
                    )
                }

                // 3x Magnified Knockout Fidelity Check across base Steam Navy (#162A45) and hover Navy (#1A3150)
                HStack(spacing: 32) {
                    magnifiedRingTile(
                        label: "3x Base Steam Navy (#162A45)",
                        fillColor: SteamNavyPopupSpec.surfaceFill,
                        fraction: 0.78
                    )
                    magnifiedRingTile(
                        label: "3x Hover Steam Navy (#1A3150)",
                        fillColor: Color(hex: 0x1A3150),
                        fraction: 0.56
                    )
                }
            }
            .padding(48)
        }
    }

    private func magnifiedRingTile(label: String, fillColor: Color, fraction: Double) -> some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(SteamNavyPopupSpec.ringTrackStroke, lineWidth: 5.25)
                    .frame(width: 99, height: 99)

                Circle()
                    .trim(from: 0, to: CGFloat(fraction))
                    .stroke(
                        SteamNavyPopupSpec.warningAccent,
                        style: StrokeStyle(lineWidth: 5.25, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: 99, height: 99)

                SolidCutCloudIconView(size: 64.5)
            }
            .frame(width: 140, height: 140)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(fillColor)
            )

            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(theme.mutedInk)
        }
    }
}

private struct MasterEightPopupSheet: View {
    let itTakesTwo: GameLibraryItem
    let hades2: GameLibraryItem

    private var cards: [(String, PopupToastItem)] {
        [
            (
                "01 · Controller Connected (Beside Title + Solid Setup)",
                PopupToastItem.controllerConnected(
                    controller: .xbox,
                    batteryPercent: 84,
                    connection: .bluetooth,
                    progress: 0.78
                )
            ),
            (
                "02 · Progress & Shaders (Artwork Ring + Solid Play)",
                PopupToastItem.progressTask(
                    metadata: ProgressToastMetadata(task: .shaders, game: itTakesTwo, progress: 1.0)
                )
            ),
            (
                "03 · Game Launch (Artwork Sweep + Coral Stop)",
                PopupToastItem.gameLaunch(
                    metadata: LaunchToastMetadata(game: itTakesTwo, phase: .starting)
                )
            ),
            (
                "04 · Library Synced (Steam Crest + Quiet X)",
                PopupToastItem.librarySynced(
                    event: .library(gameCount: 12),
                    progress: 0.72
                )
            ),
            (
                "05 · Battery Low (Coral Controller + Quiet X)",
                PopupToastItem.controllerBatteryLow(
                    controller: .xbox,
                    batteryPercent: 15,
                    progress: 0.76
                )
            ),
            (
                "06 · Steam Offline (Solid Cut Cloud + Soft Retry)",
                PopupToastItem.steamOffline(
                    reason: .connection,
                    progress: 0.78
                )
            ),
            (
                "07 · Launch Failed (Art Coral Ring + Soft Retry)",
                PopupToastItem.launchFailed(
                    game: hades2,
                    reason: .closedUnexpectedly,
                    progress: 0.64
                )
            ),
            (
                "08 · Sign in Again (Steam Coral + Soft Sign in)",
                PopupToastItem.sessionExpired(
                    reason: .expired,
                    progress: 0.74
                )
            )
        ]
    }

    var body: some View {
        let entries = cards
        ZStack {
            Color(hex: 0x0A0B0E)
                .ignoresSafeArea()

            VStack(spacing: 30) {
                VStack(spacing: 6) {
                    Text("SteaMetal · Complete Locked 8-Card Popup Suite")
                        .font(.system(size: 24, weight: .semibold))
                        .tracking(-0.6)
                        .foregroundStyle(Color.white)
                    Text("Pure Flat 2D Steam Navy (#162A45) · 334pt x 22pt Radius · 38x38 Ring System")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.56))
                }

                VStack(spacing: 22) {
                    ForEach(0..<4, id: \.self) { row in
                        HStack(spacing: 28) {
                            ForEach(0..<2, id: \.self) { col in
                                let entry = entries[row * 2 + col]
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(entry.0)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(Color.white.opacity(0.54))
                                        .padding(.leading, 4)

                                    SteamNavyPopupCardView(item: entry.1)
                                }
                            }
                        }
                    }
                }
            }
            .padding(44)
        }
    }
}

private struct SplashChoreographySheet: View {
    var body: some View {
        ZStack {
            Color(hex: 0x0A0B0E).ignoresSafeArea()
            VStack(spacing: 34) {
                VStack(spacing: 6) {
                    Text("SteaMetal · Locked 02 Crank Unfold Splash")
                        .font(.system(size: 24, weight: .semibold))
                        .tracking(-0.6)
                        .foregroundStyle(.white)
                    Text("Phase 1: Steam Piston Arrives  ·  Phase 2: Counter-Rotating Titanium M Wings Unfold from Hubs  ·  Phase 3: SteaMetal")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.56))
                }
                HStack(spacing: 28) {
                    beatCard("Beat 01 · 32% (Steam Piston)", progress: 0.32)
                    beatCard("Beat 02 · 54% (Hubs Unfold)", progress: 0.54)
                    beatCard("Beat 03 · 68% (Wings Sweep)", progress: 0.68)
                    beatCard("Beat 04 · 100% (Locked Mark)", progress: 1.0)
                }
            }
            .padding(40)
        }
    }

    private func beatCard(_ label: String, progress: Double) -> some View {
        let frame = SplashChoreographyFrame.evaluate(progress: progress)
        return VStack(spacing: 16) {
            VStack(spacing: 18) {
                ChoreographedBrandEmblemCanvas(frame: frame, size: 112)
                    .frame(width: 112, height: 112)
                Text("SteaMetal")
                    .font(.system(size: 20, weight: .semibold))
                    .tracking(-0.6)
                    .foregroundStyle(.white)
                    .opacity(frame.wordmarkOpacity)
                    .offset(y: frame.wordmarkOffsetY)
            }
            .frame(width: 210, height: 220)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color(hex: 0x13151B))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                    )
            )
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.62))
        }
    }
}

private func parseOutputDirectory(from arguments: [String]) -> URL {
    if let flagIndex = arguments.firstIndex(of: "--out"), flagIndex + 1 < arguments.count {
        return URL(fileURLWithPath: arguments[flagIndex + 1], isDirectory: true)
    }
    if let envOut = ProcessInfo.processInfo.environment["STEAMETAL_SNAPSHOT_OUT"], !envOut.isEmpty {
        return URL(fileURLWithPath: envOut, isDirectory: true)
    }
    return URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        .appendingPathComponent("snapshots", isDirectory: true)
}

@main
struct SteaMetalSnapshotsMain {
    static func main() {
        MainActor.assumeIsolated {
            let app = NSApplication.shared
            app.setActivationPolicy(.prohibited)

            let outDir = parseOutputDirectory(from: CommandLine.arguments)
            let runner = SnapshotRunner(outputDir: outDir)
            do {
                if CommandLine.arguments.contains("--verify-suite") {
                    try runner.runVerifySuite()
                } else if CommandLine.arguments.contains("--locked-install-audit") {
                    try runner.renderLockedInstallAudit()
                } else if CommandLine.arguments.contains("--scale-audit") {
                    try runner.renderScaleAudit()
                } else if CommandLine.arguments.contains("--live-audit") {
                    try runner.renderLiveAudit()
                } else {
                    try runner.renderAll()
                }
            } catch {
                fputs("Snapshot error: \(error.localizedDescription)\n", stderr)
                exit(1)
            }
        }
    }
}
