import XCTest
import SwiftUI
import GameController
@testable import SteaMetalCore

final class SteaMetalTests: XCTestCase {

    // MARK: - 1. Setup Curve & Live Process Stages

    func testSetupCurveBoundariesAndMonotonicity() {
        let start = SetupCurve.evaluate(elapsedMs: 0)
        XCTAssertEqual(start.percent, 0.0, accuracy: 0.001)
        XCTAssertEqual(start.stage, .creatingPrefix)
        XCTAssertEqual(start.remainingSeconds, 18)
        XCTAssertFalse(start.isDone)
        XCTAssertEqual(start.formattedPercentTwoDigits, "00")

        let mid = SetupCurve.evaluate(elapsedMs: 8550)
        XCTAssertGreaterThan(mid.percent, 55.0)
        XCTAssertLessThan(mid.percent, 75.0)
        XCTAssertFalse(mid.isDone)

        let tailStart = SetupCurve.evaluate(elapsedMs: 17_100 * 0.96)
        XCTAssertEqual(tailStart.percent, 94.0, accuracy: 0.01)
        XCTAssertEqual(tailStart.stage, .linkingLibrary)

        let end = SetupCurve.evaluate(elapsedMs: 17_100)
        XCTAssertEqual(end.percent, 100.0, accuracy: 0.001)
        XCTAssertEqual(end.stage, .almostThere)
        XCTAssertEqual(end.remainingSeconds, 0)
        XCTAssertEqual(end.metaText, "Opening your library")
        XCTAssertTrue(end.isDone)

        // Verify strict non-decreasing progression across the full 17.1s timeline
        var previous = -1.0
        for step in stride(from: 0.0, through: 17_100.0, by: 250.0) {
            let s = SetupCurve.evaluate(elapsedMs: step)
            XCTAssertGreaterThanOrEqual(s.percent, previous)
            previous = s.percent
        }
    }

    func testLiveProcessStageThresholds() {
        XCTAssertEqual(SetupProcessStage.forProgress(0, isDone: false), .creatingPrefix)
        XCTAssertEqual(SetupProcessStage.forProgress(33.9, isDone: false), .creatingPrefix)
        XCTAssertEqual(SetupProcessStage.forProgress(34.0, isDone: false), .initializingGraphics)
        XCTAssertEqual(SetupProcessStage.forProgress(61.9, isDone: false), .initializingGraphics)
        XCTAssertEqual(SetupProcessStage.forProgress(62.0, isDone: false), .applyingTuning)
        XCTAssertEqual(SetupProcessStage.forProgress(77.9, isDone: false), .applyingTuning)
        XCTAssertEqual(SetupProcessStage.forProgress(78.0, isDone: false), .mappingController)
        XCTAssertEqual(SetupProcessStage.forProgress(91.9, isDone: false), .mappingController)
        XCTAssertEqual(SetupProcessStage.forProgress(92.0, isDone: false), .linkingLibrary)
        XCTAssertEqual(SetupProcessStage.forProgress(99.9, isDone: false), .linkingLibrary)
        XCTAssertEqual(SetupProcessStage.forProgress(100.0, isDone: false), .almostThere)
        XCTAssertEqual(SetupProcessStage.forProgress(45.0, isDone: true), .almostThere)
    }

    // MARK: - 2. Spring Shake Damped Harmonic Math

    func testSpringShakeDampedHarmonicBehavior() {
        // Endpoints return exact 0 displacement
        XCTAssertEqual(SpringShakeMath.offset(progress: 0.0), 0.0, accuracy: 1e-9)
        XCTAssertEqual(SpringShakeMath.offset(progress: 1.0), 0.0, accuracy: 1e-9)
        XCTAssertEqual(SpringShakeMath.offset(progress: -0.2), 0.0, accuracy: 1e-9)
        XCTAssertEqual(SpringShakeMath.offset(progress: 1.5), 0.0, accuracy: 1e-9)

        // First positive crest near u = 1 / (2 * 5.2) ~= 0.096
        let firstCrest = SpringShakeMath.offset(progress: 0.096)
        XCTAssertGreaterThan(firstCrest, 5.0)
        XCTAssertLessThanOrEqual(firstCrest, SpringShakeMath.defaultAmplitude)

        // Second negative trough near u = 3 / (2 * 5.2) ~= 0.288
        let firstTrough = SpringShakeMath.offset(progress: 0.288)
        XCTAssertLessThan(firstTrough, -1.5)
        XCTAssertLessThan(abs(firstTrough), abs(firstCrest))

        // Exponential damping shrinks tail amplitude cleanly below 0.15pt
        let lateTail = abs(SpringShakeMath.offset(progress: 0.85))
        XCTAssertLessThan(lateTail, 0.15)
    }

    // MARK: - 3. Thugalgal 80-Particle Sampling & Physics

    func testThugalgalParticleSamplingAndDrift() {
        let particlesA = ThugalgalSimulation.sampleParticles(seed: 42)
        let particlesB = ThugalgalSimulation.sampleParticles(seed: 42)
        XCTAssertEqual(particlesA, particlesB, "Deterministic seed must reproduce identical particles")
        XCTAssertEqual(particlesA.count, 80)

        let ringParticles = particlesA.filter { $0.source == .ring }
        let tickParticles = particlesA.filter { $0.source == .checkmark }
        XCTAssertEqual(ringParticles.count, 48)
        XCTAssertEqual(tickParticles.count, 32)

        // Ring particles are sampled within tolerance of r = 10.2 around (72, 59)
        for p in ringParticles {
            let dist = hypot(p.x0 - ThugalgalSimulation.ringCenterX, p.y0 - ThugalgalSimulation.ringCenterY)
            XCTAssertGreaterThanOrEqual(dist, 9.5)
            XCTAssertLessThanOrEqual(dist, 10.9)
            XCTAssertGreaterThan(p.vx0, 0, "Breeze drifts right")
            XCTAssertLessThan(p.vy0, 0, "Breeze lifts upward")
        }

        // At t = 0 all 80 particles are alive and anchored
        let aliveAtZero = particlesA.compactMap { ThugalgalSimulation.evaluate($0, at: 0) }
        XCTAssertEqual(aliveAtZero.count, 80)

        // At t = 250ms, some grains have detached and shifted up-right
        let displacedCount = particlesA.filter { p in
            guard let state = ThugalgalSimulation.evaluate(p, at: 250) else { return false }
            return state.x > p.x0 + 1.0 && state.y < p.y0 - 0.5
        }.count
        XCTAssertGreaterThan(displacedCount, 20)

        // Past max lifetime all particles have dissolved completely
        let maxLife = ThugalgalSimulation.maxDurationMs(for: particlesA) + 10.0
        let aliveAtEnd = particlesA.compactMap { ThugalgalSimulation.evaluate($0, at: maxLife) }
        XCTAssertEqual(aliveAtEnd.count, 0)
    }

    // MARK: - 4. Liquid Ceramic QR Matrix & Official Valve Steam SVG Geometry

    func testLiquidCeramicQRMatrixValidation() {
        XCTAssertEqual(LiquidCeramicQRMatrix.canonicalRows.count, 25)
        XCTAssertEqual(LiquidCeramicQRMatrix.canonicalGrid.count, 25)
        for row in LiquidCeramicQRMatrix.canonicalGrid {
            XCTAssertEqual(row.count, 25)
        }

        // Finder eye corners and 7x7 center emblem reserve must never report active data cells
        for r in 0..<8 {
            for c in 0..<8 {
                XCTAssertFalse(LiquidCeramicQRMatrix.isDataCell(row: r, col: c))
                XCTAssertFalse(LiquidCeramicQRMatrix.isDataCell(row: r, col: 24 - c))
                XCTAssertFalse(LiquidCeramicQRMatrix.isDataCell(row: 24 - r, col: c))
            }
        }
        for r in 9...15 {
            for c in 9...15 {
                XCTAssertFalse(LiquidCeramicQRMatrix.isDataCell(row: r, col: c))
            }
        }

        // Verify valid active data modules exist across data region
        var activeCount = 0
        for r in 0..<25 {
            for c in 0..<25 {
                if LiquidCeramicQRMatrix.isDataCell(row: r, col: c) {
                    activeCount += 1
                }
            }
        }
        XCTAssertGreaterThan(activeCount, 120)
    }

    func testOfficialSteamSVGPathBounds() {
        let discBounds = OfficialSteamLogoGeometry.discPath.boundingRect
        XCTAssertGreaterThan(discBounds.width, 60.0)
        XCTAssertLessThanOrEqual(discBounds.width, 65.0)
        XCTAssertGreaterThan(discBounds.height, 60.0)
        XCTAssertLessThanOrEqual(discBounds.height, 65.0)

        let armBounds = OfficialSteamLogoGeometry.armPath.boundingRect
        XCTAssertGreaterThan(armBounds.width, 48.0)
        XCTAssertLessThanOrEqual(armBounds.width, 60.0)
        XCTAssertGreaterThan(armBounds.height, 36.0)
        XCTAssertLessThanOrEqual(armBounds.height, 50.0)
    }

    // MARK: - 5. Auth State Transitions & Flow Coordination

    @MainActor
    func testAuthStateTransitionsInvalidAndValidCredentials() async {
        let setup = SetupCoordinator(totalDurationMs: 17_100)
        let model = AppFlowModel(setup: setup, authService: PreviewSteamAuthService())

        XCTAssertEqual(model.beat, .welcome)
        model.beginParallelSignIn(runNativeProcess: false)
        XCTAssertEqual(model.beat, .signIn)
        XCTAssertEqual(setup.railPhase, .progress)

        // Empty or wrong password must trigger invalid credentials + spring shake
        model.accountName = "player.m4"
        model.password = "wrong"
        model.submitCredentials()
        try? await Task.sleep(for: .milliseconds(60))

        XCTAssertEqual(model.authState, .invalidCredentials(message: "Incorrect account name or password."))
        XCTAssertEqual(model.beat, .signIn)

        // Editing clears the error cleanly
        model.clearCredentialsError()
        XCTAssertEqual(model.authState, .idle)

        // Valid credentials while setup is still running transitions to EarlyProgress
        model.password = "validpass"
        model.submitCredentials()
        try? await Task.sleep(for: .milliseconds(60))

        XCTAssertTrue(model.authState.isAuthenticated)
        XCTAssertEqual(model.beat, .earlyProgress)

        setup.reset()
    }

    @MainActor
    func testQRSignInAfterSetupCompleteGoesToConnected() {
        let finishedSample = SetupCurve.evaluate(elapsedMs: SetupCurve.defaultTotalDurationMs)
        let setup = SetupCoordinator(
            initialSample: finishedSample,
            initialRailPhase: .dismissed
        )
        let model = AppFlowModel(setup: setup, authService: PreviewSteamAuthService(), initialBeat: .signIn)
        model.approveQRScan()

        XCTAssertTrue(model.authState.isAuthenticated)
        XCTAssertEqual(model.beat, .connected)
    }

    // MARK: - 6. Locked Center Stage + Soft Focus + Deep Cast Carousel Math

    func testCarouselCircularDistanceAndWrapping() {
        let count = 12
        XCTAssertEqual(CarouselLayoutEngine.circularDistance(index: 0, activeIndex: 0, count: count), 0)
        XCTAssertEqual(CarouselLayoutEngine.circularDistance(index: 1, activeIndex: 0, count: count), 1)
        XCTAssertEqual(CarouselLayoutEngine.circularDistance(index: 2, activeIndex: 0, count: count), 2)
        // Left flanks wrap cleanly from end of catalog
        XCTAssertEqual(CarouselLayoutEngine.circularDistance(index: 11, activeIndex: 0, count: count), -1)
        XCTAssertEqual(CarouselLayoutEngine.circularDistance(index: 10, activeIndex: 0, count: count), -2)

        // Stepping wraps cleanly in both directions
        XCTAssertEqual(CarouselLayoutEngine.stepIndex(current: 0, delta: -1, count: count), 11)
        XCTAssertEqual(CarouselLayoutEngine.stepIndex(current: 11, delta: 1, count: count), 0)
        XCTAssertEqual(CarouselLayoutEngine.stepIndex(current: 5, delta: -2, count: count), 3)
    }

    func testCarouselSoftFocusLayoutGeometryAndVeils() {
        let vw: CGFloat = 1220.0
        XCTAssertEqual(CarouselLayoutEngine.viewportScale(for: vw), 1.0, accuracy: 1e-6)
        XCTAssertEqual(CarouselLayoutEngine.viewportScale(for: 600.0), 0.62, accuracy: 1e-6)
        XCTAssertEqual(CarouselLayoutEngine.viewportScale(for: 1600.0), 1.0, accuracy: 1e-6)

        let cardSize = CarouselLayoutEngine.cardSize(for: vw)
        XCTAssertEqual(cardSize.width, 532.0, accuracy: 1e-6)
        XCTAssertEqual(cardSize.height, 298.0, accuracy: 1e-6)

        // Active front hero card
        let active = CarouselLayoutEngine.layout(index: 0, activeIndex: 0, count: 12, viewportWidth: vw, isDark: true)
        XCTAssertTrue(active.isActive)
        XCTAssertEqual(active.offsetX, 0.0, accuracy: 1e-6)
        XCTAssertEqual(active.offsetY, -4.0, accuracy: 1e-6)
        XCTAssertEqual(active.scale, 1.0, accuracy: 1e-6)
        XCTAssertEqual(active.zIndex, 30.0)
        XCTAssertEqual(active.blurRadius, 0.0, accuracy: 1e-6)
        XCTAssertEqual(active.brightnessMultiplier, 1.0, accuracy: 1e-6)
        XCTAssertEqual(active.saturation, 1.0, accuracy: 1e-6)
        XCTAssertEqual(active.veilOpacity, 0.0, accuracy: 1e-6)

        // Right flank 1 (Dark vs Light veil)
        let flank1Dark = CarouselLayoutEngine.layout(index: 1, activeIndex: 0, count: 12, viewportWidth: vw, isDark: true)
        let flank1Light = CarouselLayoutEngine.layout(index: 1, activeIndex: 0, count: 12, viewportWidth: vw, isDark: false)
        XCTAssertFalse(flank1Dark.isLeftFlank)
        XCTAssertEqual(flank1Dark.offsetX, 330.0, accuracy: 1e-6)
        XCTAssertEqual(flank1Dark.offsetY, 4.0, accuracy: 1e-6)
        XCTAssertEqual(flank1Dark.scale, 0.84, accuracy: 1e-6)
        XCTAssertEqual(flank1Dark.opacity, 1.0, accuracy: 1e-6)
        XCTAssertEqual(flank1Dark.zIndex, 20.0)
        XCTAssertEqual(flank1Dark.blurRadius, 1.8, accuracy: 1e-6)
        XCTAssertEqual(flank1Dark.brightnessMultiplier, 0.74, accuracy: 1e-6)
        XCTAssertEqual(flank1Dark.saturation, 0.84, accuracy: 1e-6)
        XCTAssertEqual(flank1Dark.veilOpacity, 0.86, accuracy: 1e-6)
        XCTAssertEqual(flank1Light.veilOpacity, 0.62, accuracy: 1e-6)

        // Left flank 2
        let flank2Left = CarouselLayoutEngine.layout(index: 10, activeIndex: 0, count: 12, viewportWidth: vw, isDark: true)
        XCTAssertTrue(flank2Left.isLeftFlank)
        XCTAssertEqual(flank2Left.offsetX, -552.0, accuracy: 1e-6)
        XCTAssertEqual(flank2Left.scale, 0.68, accuracy: 1e-6)
        XCTAssertEqual(flank2Left.zIndex, 10.0)
        XCTAssertEqual(flank2Left.blurRadius, 4.2, accuracy: 1e-6)
        XCTAssertEqual(flank2Left.brightnessMultiplier, 0.48, accuracy: 1e-6)
        XCTAssertEqual(flank2Left.veilOpacity, 0.96, accuracy: 1e-6)

        // Far back card suppresses wrap-around transition
        let backWrap = CarouselLayoutEngine.layout(index: 6, activeIndex: 0, count: 12, viewportWidth: vw, isDark: true)
        XCTAssertTrue(backWrap.suppressTransition)
        XCTAssertFalse(backWrap.isInteractive)
        XCTAssertEqual(backWrap.opacity, 0.0, accuracy: 1e-6)
    }

    func testLockedDeepCastElevationShadowSpecs() {
        XCTAssertEqual(DeepCastElevation.cornerRadius, 28.0)
        XCTAssertEqual(DeepCastElevation.activeBorderWidth, 1.5)

        let dark = DeepCastElevation.layers(isDark: true)
        let light = DeepCastElevation.layers(isDark: false)
        XCTAssertEqual(dark.count, 4)
        XCTAssertEqual(light.count, 4)

        // Verify symmetric lateral cast shadows overhanging recessed flanks
        XCTAssertEqual(dark[2].offsetX, -28.0)
        XCTAssertEqual(dark[3].offsetX, 28.0)
        XCTAssertEqual(dark[1].offsetY, 38.0)
        XCTAssertEqual(dark[1].shadowRadius, 37.0, accuracy: 1e-6)
        XCTAssertEqual(dark[1].insetAmount, 8.0, accuracy: 1e-6)

        XCTAssertEqual(light[2].offsetX, -24.0)
        XCTAssertEqual(light[3].offsetX, 24.0)
        XCTAssertEqual(light[1].offsetY, 38.0)
        XCTAssertEqual(light[1].shadowRadius, 34.0, accuracy: 1e-6)
        XCTAssertEqual(light[1].insetAmount, 10.0, accuracy: 1e-6)
    }

    func testDefaultGameLibraryCatalogMetadata() {
        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        XCTAssertEqual(games.count, 12)
        XCTAssertEqual(games[0].title, "It Takes Two")
        XCTAssertEqual(games[0].primaryActionLabel, "Play")
        XCTAssertEqual(games[0].carouselMetaLine, "60 FPS · DXMT + MSync · 1080p · Played today")
        XCTAssertEqual(games[8].title, "Cyberpunk 2077")
        XCTAssertEqual(games[8].primaryActionLabel, "Install")
    }

    // MARK: - 7. Locked Element 02: Minimal Symmetric Hero Bar & Info Whisper Pill

    func testHeroInfoSummaryFormattingForInstalledAndCloudGames() {
        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)

        // Installed games show fps, engine, resolution, size, and played short label
        XCTAssertEqual(
            games[0].infoSummary,
            "60 FPS · DXMT + MSync · 1080p · 48.4 GB · Played today"
        )
        XCTAssertEqual(
            games[2].infoSummary,
            "120 FPS · Native Metal · 1440p · 9.2 GB · 5 days ago"
        )

        // Uninstalled owned games omit redundant "Owned" prefix and show clean size, engine, and fps
        XCTAssertEqual(
            games[8].infoSummary,
            "70.1 GB · D3DMetal 4 · 60 FPS"
        )
        XCTAssertEqual(
            games[9].infoSummary,
            "15.4 GB · DXMT + MSync · 120 FPS"
        )
        XCTAssertEqual(games[8].gridEyebrowLine, "70.1 GB")
        XCTAssertEqual(GameLibraryFilter.cloud.rawValue, "Not Installed")

        // Uninstalled owned game without concrete size omits placeholder in infoSummary & eyebrow
        let uncachedOwned = GameLibraryItem(
            id: "999100",
            title: "Unfetched Owned",
            installed: false,
            tag: "Owned",
            fpsLabel: "60 FPS",
            engineLabel: "DXMT + MSync",
            resolutionLabel: "1080p",
            sizeLabel: "Steam Library",
            playedDetail: "Not installed",
            metaSummary: "",
            cover: games[8].cover
        )
        XCTAssertEqual(uncachedOwned.infoSummary, "DXMT + MSync · 60 FPS")
        XCTAssertEqual(uncachedOwned.gridEyebrowLine, "")
        XCTAssertEqual(
            LiveSteamLibrarySyncService.formatRecency(lastPlayedEpoch: 0, installed: false, playtimeMinutes: 0),
            "Not installed"
        )
    }

    @MainActor
    func testHeroInfoWhisperToggleState() {
        let model = AppFlowModel(
            games: GameLibraryCatalog.defaultGames(resolveLocalArt: false),
            initialBeat: .home
        )

        // Hidden by default (zero static spec clutter)
        XCTAssertFalse(model.isHeroInfoExpanded)

        model.toggleHeroInfo()
        XCTAssertTrue(model.isHeroInfoExpanded)

        model.toggleHeroInfo()
        XCTAssertFalse(model.isHeroInfoExpanded)

        model.setHeroInfoExpanded(true)
        XCTAssertTrue(model.isHeroInfoExpanded)
    }

    // MARK: - 8. Locked Element 03: Open Editorial Header, All Games Filter/Search & Transitions

    func testAllGamesLibraryFilteringAndSearch() {
        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)

        let all = GameLibrarySearchEngine.filter(games: games, filter: .all, query: "")
        let installed = GameLibrarySearchEngine.filter(games: games, filter: .installed, query: "")
        let cloud = GameLibrarySearchEngine.filter(games: games, filter: .cloud, query: "")

        XCTAssertEqual(all.count, 12)
        XCTAssertEqual(installed.count, 8)
        XCTAssertEqual(cloud.count, 4)
        XCTAssertTrue(installed.allSatisfy { $0.game.installed })
        XCTAssertTrue(cloud.allSatisfy { !$0.game.installed })
        XCTAssertEqual(GameLibrarySearchEngine.countLabel(for: 1), "1 game")
        XCTAssertEqual(GameLibrarySearchEngine.countLabel(for: 12), "12 games")

        // Case-insensitive search across title, engine, tag, fps, and resolution
        let byTitle = GameLibrarySearchEngine.filter(games: games, filter: .all, query: "  hollow  ")
        XCTAssertEqual(byTitle.map(\.game.title), ["Hollow Knight"])
        XCTAssertEqual(byTitle.first?.index, 2)

        let byEngine = GameLibrarySearchEngine.filter(games: games, filter: .all, query: "D3DMetal 4")
        XCTAssertEqual(byEngine.count, 3)

        let byEngineCloud = GameLibrarySearchEngine.filter(games: games, filter: .cloud, query: "d3dmetal")
        XCTAssertEqual(byEngineCloud.map(\.game.title), ["Cyberpunk 2077", "Control"])

        let noMatch = GameLibrarySearchEngine.filter(games: games, filter: .all, query: "nonexistent-title")
        XCTAssertTrue(noMatch.isEmpty)

        // Verify responsive grid column counts
        XCTAssertEqual(AllGamesLibraryView.columnCount(for: 1092), 4)
        XCTAssertEqual(AllGamesLibraryView.columnCount(for: 760), 3)
        XCTAssertEqual(AllGamesLibraryView.columnCount(for: 480), 2)
    }

    @MainActor
    func testAllGamesAndCarouselStateTransitions() {
        let model = AppFlowModel(
            games: GameLibraryCatalog.defaultGames(resolveLocalArt: false),
            initialBeat: .home
        )

        XCTAssertFalse(model.isAllGamesOpen)
        XCTAssertEqual(model.activeGameIndex, 0)

        model.openAllGames()
        XCTAssertTrue(model.isAllGamesOpen)

        // Picking a game from All Games selects it and returns cleanly to Carousel
        model.pickGameFromAllGames(at: 5)
        XCTAssertEqual(model.activeGameIndex, 5)
        XCTAssertFalse(model.isAllGamesOpen)

        // Re-opening and using Left Back returns to Carousel keeping active selection
        model.openAllGames()
        XCTAssertTrue(model.isAllGamesOpen)
        model.closeAllGames()
        XCTAssertFalse(model.isAllGamesOpen)
        XCTAssertEqual(model.activeGameIndex, 5)
    }

    // MARK: - 9. Locked Element 03c: Bootstrap Sculpt Controller Icon Circle

    func testBootstrapControllerSVGPathBounds() {
        let shellBounds = BootstrapControllerIconGeometry.shellPath.boundingRect
        let controlsBounds = BootstrapControllerIconGeometry.controlsPath.boundingRect
        let combined = BootstrapControllerIconGeometry.combinedBoundingRect

        XCTAssertFalse(shellBounds.isEmpty)
        XCTAssertFalse(controlsBounds.isEmpty)

        // Full bi:controller shell fits cleanly inside the 0...16 unit square
        XCTAssertGreaterThanOrEqual(combined.minX, -0.05)
        XCTAssertGreaterThanOrEqual(combined.minY, 0.0)
        XCTAssertLessThanOrEqual(combined.maxX, 16.05)
        XCTAssertLessThanOrEqual(combined.maxY, 16.0)
        XCTAssertGreaterThan(shellBounds.width, 14.5)
        XCTAssertGreaterThan(shellBounds.height, 9.5)

        // Face buttons and D-pad sit strictly inside the shell interior
        XCTAssertGreaterThan(controlsBounds.minX, shellBounds.minX)
        XCTAssertLessThan(controlsBounds.maxX, shellBounds.maxX)
        XCTAssertGreaterThan(controlsBounds.minY, shellBounds.minY)
        XCTAssertLessThan(controlsBounds.maxY, shellBounds.maxY)

        // Exact locked 0.82x optical scale inside 36x36 header circle
        XCTAssertEqual(BootstrapControllerIconGeometry.lockedHeaderIconSize, 21.25, accuracy: 0.01)
    }

    @MainActor
    func testControllersPanelToggleAndCloseState() {
        let model = AppFlowModel(
            games: GameLibraryCatalog.defaultGames(resolveLocalArt: false),
            initialBeat: .home
        )

        XCTAssertFalse(model.isControllersPanelOpen)

        model.toggleControllersPanel()
        XCTAssertTrue(model.isControllersPanelOpen)

        model.toggleControllersPanel()
        XCTAssertFalse(model.isControllersPanelOpen)

        model.toggleControllersPanel()
        XCTAssertTrue(model.isControllersPanelOpen)
        model.closeControllersPanel()
        XCTAssertFalse(model.isControllersPanelOpen)
    }

    // MARK: - 10. Adaptive Library Count Physics (0 / 1 / 2 / 3 / 4 / 5 / 12 Games)

    func testAdaptiveCountCircularThresholdAndSignedOffsets() {
        for count in [0, 1, 2, 3, 4] {
            XCTAssertFalse(CarouselLayoutEngine.isCircular(count: count))
        }
        for count in [5, 12] {
            XCTAssertTrue(CarouselLayoutEngine.isCircular(count: count))
        }

        // 1 game: single centered Deep Cast hero card
        let single = CarouselLayoutEngine.layout(index: 0, activeIndex: 0, count: 1, viewportWidth: 1220, isDark: true)
        XCTAssertEqual(single.signedDistance, 0)
        XCTAssertEqual(single.offsetX, 0.0, accuracy: 1e-6)
        XCTAssertEqual(single.offsetY, -4.0, accuracy: 1e-6)
        XCTAssertEqual(single.scale, 1.0, accuracy: 1e-6)
        XCTAssertEqual(single.opacity, 1.0, accuracy: 1e-6)
        XCTAssertTrue(single.isActive)

        // 2 games: strictly linear signed offsets (zero fake circular wrap)
        XCTAssertEqual(CarouselLayoutEngine.signedDistance(index: 0, activeIndex: 0, count: 2), 0)
        XCTAssertEqual(CarouselLayoutEngine.signedDistance(index: 1, activeIndex: 0, count: 2), 1)
        XCTAssertEqual(CarouselLayoutEngine.signedDistance(index: 0, activeIndex: 1, count: 2), -1)
        XCTAssertEqual(CarouselLayoutEngine.signedDistance(index: 1, activeIndex: 1, count: 2), 0)

        // 3 games: bounded linear deck
        XCTAssertEqual(CarouselLayoutEngine.signedDistance(index: 2, activeIndex: 0, count: 3), 2)
        XCTAssertEqual(CarouselLayoutEngine.signedDistance(index: 0, activeIndex: 2, count: 3), -2)

        // 4 games: still bounded linear (index 3 stays +3 right of 0, never wraps to -1)
        XCTAssertEqual(CarouselLayoutEngine.signedDistance(index: 3, activeIndex: 0, count: 4), 3)
        XCTAssertEqual(CarouselLayoutEngine.signedDistance(index: 0, activeIndex: 3, count: 4), -3)
        let card3Of4 = CarouselLayoutEngine.layout(index: 3, activeIndex: 0, count: 4, viewportWidth: 1220, isDark: true)
        XCTAssertFalse(card3Of4.suppressTransition)

        // 5 games: crosses circular threshold (index 4 wraps to -1 left of 0)
        XCTAssertEqual(CarouselLayoutEngine.signedDistance(index: 4, activeIndex: 0, count: 5), -1)
        XCTAssertEqual(CarouselLayoutEngine.signedDistance(index: 0, activeIndex: 4, count: 5), 1)

        // 12 games: infinite circular wrap
        XCTAssertEqual(CarouselLayoutEngine.signedDistance(index: 11, activeIndex: 0, count: 12), -1)
        XCTAssertEqual(CarouselLayoutEngine.signedDistance(index: 0, activeIndex: 11, count: 12), 1)
    }

    func testAdaptiveStepClampingBounceAndWrapping() {
        // 0 and 1 games: stay clamped with zero bounce
        XCTAssertEqual(CarouselLayoutEngine.resolveStep(current: 0, delta: 1, count: 0), CarouselStepOutcome(nextIndex: 0, hitBoundary: false, bounceOffsetX: 0))
        XCTAssertEqual(CarouselLayoutEngine.resolveStep(current: 0, delta: 1, count: 1), CarouselStepOutcome(nextIndex: 0, hitBoundary: false, bounceOffsetX: 0))
        XCTAssertEqual(CarouselLayoutEngine.resolveStep(current: 0, delta: -1, count: 1), CarouselStepOutcome(nextIndex: 0, hitBoundary: false, bounceOffsetX: 0))

        // 2 games: bounded linear clamping + 14pt rubber-band nudge
        let leftHit2 = CarouselLayoutEngine.resolveStep(current: 0, delta: -1, count: 2)
        XCTAssertEqual(leftHit2, CarouselStepOutcome(nextIndex: 0, hitBoundary: true, bounceOffsetX: 14.0))

        let moveRight2 = CarouselLayoutEngine.resolveStep(current: 0, delta: 1, count: 2)
        XCTAssertEqual(moveRight2, CarouselStepOutcome(nextIndex: 1, hitBoundary: false, bounceOffsetX: 0))

        let rightHit2 = CarouselLayoutEngine.resolveStep(current: 1, delta: 1, count: 2)
        XCTAssertEqual(rightHit2, CarouselStepOutcome(nextIndex: 1, hitBoundary: true, bounceOffsetX: -14.0))

        // 3 & 4 games: bounded at edges, free in middle
        XCTAssertTrue(CarouselLayoutEngine.resolveStep(current: 2, delta: 1, count: 3).hitBoundary)
        XCTAssertFalse(CarouselLayoutEngine.resolveStep(current: 1, delta: 1, count: 3).hitBoundary)
        XCTAssertTrue(CarouselLayoutEngine.resolveStep(current: 0, delta: -1, count: 4).hitBoundary)
        XCTAssertTrue(CarouselLayoutEngine.resolveStep(current: 3, delta: 1, count: 4).hitBoundary)

        // 5 & 12 games: infinite circular wrap, never hits boundary
        let wrapLeft5 = CarouselLayoutEngine.resolveStep(current: 0, delta: -1, count: 5)
        XCTAssertEqual(wrapLeft5, CarouselStepOutcome(nextIndex: 4, hitBoundary: false, bounceOffsetX: 0))

        let wrapRight5 = CarouselLayoutEngine.resolveStep(current: 4, delta: 1, count: 5)
        XCTAssertEqual(wrapRight5, CarouselStepOutcome(nextIndex: 0, hitBoundary: false, bounceOffsetX: 0))

        let wrapLeft12 = CarouselLayoutEngine.resolveStep(current: 0, delta: -1, count: 12)
        XCTAssertEqual(wrapLeft12, CarouselStepOutcome(nextIndex: 11, hitBoundary: false, bounceOffsetX: 0))
    }

    func testAdaptiveStepButtonsProgressBarAndAllGamesHeaderVisibility() {
        // 0 and 1 games: hide < / > step buttons and hide bottom progress segments
        for count in [0, 1] {
            let state = CarouselLayoutEngine.stepButtonState(activeIndex: 0, count: count)
            XCTAssertFalse(state.showStepButtons)
            XCTAssertFalse(state.showProgressSegments)
            XCTAssertFalse(state.canStepPrevious)
            XCTAssertFalse(state.canStepNext)
        }

        // 2 games: index 0 dims < only; index 1 dims > only
        let s2Left = CarouselLayoutEngine.stepButtonState(activeIndex: 0, count: 2)
        XCTAssertTrue(s2Left.showStepButtons)
        XCTAssertTrue(s2Left.showProgressSegments)
        XCTAssertTrue(s2Left.isPreviousDimmed)
        XCTAssertFalse(s2Left.isNextDimmed)

        let s2Right = CarouselLayoutEngine.stepButtonState(activeIndex: 1, count: 2)
        XCTAssertTrue(s2Right.showStepButtons)
        XCTAssertFalse(s2Right.isPreviousDimmed)
        XCTAssertTrue(s2Right.isNextDimmed)

        // 3 games: middle index has both arrows active
        let s3Mid = CarouselLayoutEngine.stepButtonState(activeIndex: 1, count: 3)
        XCTAssertTrue(s3Mid.showStepButtons)
        XCTAssertFalse(s3Mid.isPreviousDimmed)
        XCTAssertFalse(s3Mid.isNextDimmed)

        // 5 and 12 games: arrows never dim even at 0 or count - 1
        for count in [5, 12] {
            let atStart = CarouselLayoutEngine.stepButtonState(activeIndex: 0, count: count)
            let atEnd = CarouselLayoutEngine.stepButtonState(activeIndex: count - 1, count: count)
            XCTAssertTrue(atStart.canStepPrevious && atStart.canStepNext)
            XCTAssertTrue(atEnd.canStepPrevious && atEnd.canStepNext)
            XCTAssertTrue(atStart.showProgressSegments)
        }

        // Header All Games button hidden when open OR when 0 games
        XCTAssertFalse(CarouselLayoutEngine.shouldShowAllGamesButton(isAllGamesOpen: false, gameCount: 0))
        XCTAssertFalse(CarouselLayoutEngine.shouldShowAllGamesButton(isAllGamesOpen: true, gameCount: 12))
        XCTAssertTrue(CarouselLayoutEngine.shouldShowAllGamesButton(isAllGamesOpen: false, gameCount: 1))
        XCTAssertTrue(CarouselLayoutEngine.shouldShowAllGamesButton(isAllGamesOpen: false, gameCount: 12))
    }

    func testAllGamesDynamicPlaceholderAndContextAwareEmptyMessages() {
        XCTAssertEqual(GameLibrarySearchEngine.searchPlaceholder(for: 0), "Search 0 Steam games...")
        XCTAssertEqual(GameLibrarySearchEngine.searchPlaceholder(for: 1), "Search 1 Steam game...")
        XCTAssertEqual(GameLibrarySearchEngine.searchPlaceholder(for: 2), "Search 2 Steam games...")
        XCTAssertEqual(GameLibrarySearchEngine.searchPlaceholder(for: 12), "Search 12 Steam games...")

        let queryEmpty = GameLibrarySearchEngine.emptyStateCopy(filter: .all, query: "  Portal  ")
        XCTAssertEqual(queryEmpty.message, "No games match \"Portal\".")
        XCTAssertEqual(queryEmpty.resetButtonTitle, "Clear search")

        let cloudEmpty = GameLibrarySearchEngine.emptyStateCopy(filter: .cloud, query: "")
        XCTAssertEqual(cloudEmpty.message, "No uninstalled games in your library.")
        XCTAssertEqual(cloudEmpty.resetButtonTitle, "Show all")

        let installedEmpty = GameLibrarySearchEngine.emptyStateCopy(filter: .installed, query: "")
        XCTAssertEqual(installedEmpty.message, "No installed games yet.")
        XCTAssertEqual(installedEmpty.resetButtonTitle, "Show all")

        let allEmpty = GameLibrarySearchEngine.emptyStateCopy(filter: .all, query: "")
        XCTAssertEqual(allEmpty.message, "Your library is empty.")
        XCTAssertNil(allEmpty.resetButtonTitle)
    }

    @MainActor
    func testEmptyLibraryGuardsAllGamesAndHeroInfo() {
        let model = AppFlowModel(games: [], initialBeat: .home)
        model.openAllGames()
        XCTAssertFalse(model.isAllGamesOpen)
        model.toggleHeroInfo()
        XCTAssertFalse(model.isHeroInfoExpanded)
    }

    // MARK: - 11. Locked 0-Games Empty Library State (Crosshair + Satin Ribbon + Orbit Ring)

    func testEmptyLibrarySpecGeometryAndSatinRibbonTokens() {
        XCTAssertEqual(EmptyLibrarySpec.orbitDiameter, 148.0, accuracy: 1e-6)
        XCTAssertEqual(EmptyLibrarySpec.orbitBorderWidth, 1.0, accuracy: 1e-6)
        XCTAssertEqual(EmptyLibrarySpec.orbitHoverScale, 1.05, accuracy: 1e-6)

        XCTAssertEqual(EmptyLibrarySpec.bubbleDiameter, 112.0, accuracy: 1e-6)
        XCTAssertEqual(EmptyLibrarySpec.bubbleBorderWidth, 1.0, accuracy: 1e-6)
        XCTAssertEqual(EmptyLibrarySpec.bubbleHoverScale, 1.035, accuracy: 1e-6)
        XCTAssertEqual(EmptyLibrarySpec.bubblePressScale, 0.95, accuracy: 1e-6)

        XCTAssertEqual(EmptyLibrarySpec.plusFrameSize, 42.0, accuracy: 1e-6)
        XCTAssertEqual(EmptyLibrarySpec.plusBarThickness, 2.3625, accuracy: 1e-4)
        XCTAssertEqual(EmptyLibrarySpec.plusBarLength, 31.5, accuracy: 1e-4)
        XCTAssertEqual(EmptyLibrarySpec.plusHoverScale, 1.06, accuracy: 1e-6)

        XCTAssertEqual(EmptyLibrarySpec.headingSpacingBelowVessel, 32.0, accuracy: 1e-6)
        XCTAssertEqual(EmptyLibrarySpec.headingFontSize, 28.0, accuracy: 1e-6)
        XCTAssertEqual(EmptyLibrarySpec.headingTracking, -0.9, accuracy: 1e-6)
        XCTAssertEqual(EmptyLibrarySpec.syncSpacingBelowHeading, 24.0, accuracy: 1e-6)
        XCTAssertEqual(EmptyLibrarySpec.syncFontSize, 12.5, accuracy: 1e-6)
        XCTAssertEqual(EmptyLibrarySpec.syncBaseOpacity, 0.70, accuracy: 1e-6)

        // Satin Ribbon Dark & Light 4-stop diagonal highlight bands
        XCTAssertEqual(EmptyLibrarySpec.darkRibbonStops.count, 4)
        XCTAssertEqual(EmptyLibrarySpec.darkRibbonStops[0].hex, 0xCFD7E4)
        XCTAssertEqual(EmptyLibrarySpec.darkRibbonStops[1].hex, 0xFFFFFF)
        XCTAssertEqual(EmptyLibrarySpec.darkRibbonStops[2].hex, 0xF5F7FB)
        XCTAssertEqual(EmptyLibrarySpec.darkRibbonStops[3].hex, 0xA8B4C7)

        XCTAssertEqual(EmptyLibrarySpec.lightRibbonStops.count, 4)
        XCTAssertEqual(EmptyLibrarySpec.lightRibbonStops[0].hex, 0xE0E5F0)
        XCTAssertEqual(EmptyLibrarySpec.lightRibbonStops[1].hex, 0xFFFFFF)
        XCTAssertEqual(EmptyLibrarySpec.lightRibbonStops[2].hex, 0xF8F9FC)
        XCTAssertEqual(EmptyLibrarySpec.lightRibbonStops[3].hex, 0xC9D2E2)

        XCTAssertEqual(EmptyLibrarySpec.syncLabel(isSyncing: false), "Sync library")
        XCTAssertEqual(EmptyLibrarySpec.syncLabel(isSyncing: true), "Syncing...")
    }

    @MainActor
    func testEmptyLibrarySyncStateLifecycle() async {
        let model = AppFlowModel(games: [], initialBeat: .home)
        XCTAssertFalse(model.isLibrarySyncing)

        model.triggerLibrarySync(durationMs: 40)
        XCTAssertTrue(model.isLibrarySyncing)

        try? await Task.sleep(for: .milliseconds(80))
        XCTAssertFalse(model.isLibrarySyncing)

        model.triggerLibrarySync(durationMs: 500)
        XCTAssertTrue(model.isLibrarySyncing)
        model.cancelLibrarySync()
        XCTAssertFalse(model.isLibrarySyncing)
    }

    // MARK: - 12. Locked Bottom-Right Popup System (Steam Navy #162A45 + 360-Degree Ring Timer)

    func testSteamNavyPopupSpecConstantsAndRingProgress() {
        XCTAssertEqual(SteamNavyPopupSpec.surfaceHex, 0x162A45)
        XCTAssertEqual(SteamNavyPopupSpec.warningAccentHex, 0xF26D78)
        XCTAssertEqual(SteamNavyPopupSpec.cardWidth, 334.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.cardCornerRadius, 22.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.edgeInset, 24.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.stackSpacing, 10.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.maxLivePopups, 3)
        XCTAssertEqual(SteamNavyPopupSpec.defaultDuration, 4.2, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.ringVesselSize, 38.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.ringDiameter, 33.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.ringStrokeWidth, 1.75, accuracy: 1e-6)

        let base = Date(timeIntervalSince1970: 1_000)
        let liveItem = PopupToastItem(
            kind: .sync,
            title: "Library synced",
            subtitle: "12 Steam games up to date",
            duration: 4.0,
            resumedAt: base
        )
        XCTAssertEqual(liveItem.currentRemainingFraction(at: base), 1.0, accuracy: 1e-6)
        XCTAssertEqual(liveItem.currentRemainingFraction(at: base.addingTimeInterval(1.0)), 0.75, accuracy: 1e-6)
        XCTAssertEqual(liveItem.currentRemainingFraction(at: base.addingTimeInterval(5.0)), 0.0, accuracy: 1e-6)

        let explicitProgress = PopupToastItem(
            kind: .controller,
            title: "Xbox Wireless connected",
            subtitle: "Player 1 · 84% · XInput",
            progress: 0.62
        )
        XCTAssertEqual(explicitProgress.currentRemainingFraction(at: base.addingTimeInterval(100)), 0.62, accuracy: 1e-6)
    }

    @MainActor
    func testPopupToastCenterEnqueueMaxThreeEvictionPauseAndAction() {
        let center = PopupToastCenter(autoScheduleTimers: false)
        let t0 = Date(timeIntervalSince1970: 5_000)

        var actionFired = false
        let first = center.enqueue(
            kind: .controller,
            title: "Xbox Wireless connected",
            subtitle: "Player 1 · 84% · XInput",
            actionLabel: "Setup",
            duration: 4.2,
            now: t0
        ) {
            actionFired = true
        }
        let second = center.enqueue(
            kind: .sync,
            title: "Library synced",
            subtitle: "12 Steam games up to date",
            duration: 4.2,
            now: t0
        )
        let third = center.enqueue(
            kind: .launch,
            title: "Launching It Takes Two",
            subtitle: "DXMT + MSync · 60 FPS · 1080p",
            actionLabel: "Stop",
            duration: 4.2,
            now: t0
        )
        XCTAssertEqual(center.items.map(\.id), [first.id, second.id, third.id])

        // 4th enqueue evicts oldest cleanly so stack stays capped at 3
        let fourth = center.enqueue(
            kind: .warning,
            title: "Controller battery low",
            subtitle: "Xbox Wireless · 10%",
            isWarning: true,
            duration: 4.2,
            now: t0
        )
        XCTAssertEqual(center.items.count, 3)
        XCTAssertEqual(center.items.map(\.id), [second.id, third.id, fourth.id])
        XCTAssertTrue(center.items.last?.isWarning == true)

        // Hover-to-pause freezes remaining duration and resumes cleanly
        center.setPaused(true, for: second.id, now: t0.addingTimeInterval(1.2))
        let pausedItem = center.items.first { $0.id == second.id }
        XCTAssertEqual(pausedItem?.isPaused, true)
        XCTAssertEqual(pausedItem?.remainingDuration ?? 0, 3.0, accuracy: 1e-6)

        let resumeAt = t0.addingTimeInterval(3.0)
        center.setPaused(false, for: second.id, now: resumeAt)
        let resumedItem = center.items.first { $0.id == second.id }
        XCTAssertEqual(resumedItem?.isPaused, false)
        XCTAssertEqual(resumedItem?.resumedAt, resumeAt)

        // Dismiss removes target item
        center.dismiss(id: third.id)
        XCTAssertEqual(center.items.map(\.id), [second.id, fourth.id])

        // Action callback fires and dismisses toast
        let setupToast = center.enqueue(
            kind: .controller,
            title: "Xbox Wireless connected",
            subtitle: "Player 1 · 84% · XInput",
            actionLabel: "Setup",
            now: t0
        ) {
            actionFired = true
        }
        center.triggerAction(for: setupToast.id)
        XCTAssertTrue(actionFired)
        XCTAssertFalse(center.items.contains { $0.id == setupToast.id })

        center.clearAll()
        XCTAssertTrue(center.items.isEmpty)
    }

    @MainActor
    func testAppFlowModelPopupEmissionsForStoreSyncAndLaunch() async {
        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        let center = PopupToastCenter(autoScheduleTimers: false)
        let model = AppFlowModel(games: games, toastCenter: center, initialBeat: .home)

        model.browseSteamStore()
        XCTAssertEqual(center.items.last?.kind, .store)
        XCTAssertEqual(center.items.last?.title, "Opening Steam Store")

        model.launchGame(games[0])
        XCTAssertEqual(center.items.last?.kind, .launch)
        XCTAssertEqual(center.items.last?.title, "It Takes Two")
        XCTAssertEqual(center.items.last?.subtitle, "Starting game")
        XCTAssertEqual(center.items.last?.actionLabel, "Stop")
        XCTAssertEqual(center.items.last?.launchMetadata?.phase, .starting)

        model.triggerLibrarySync(durationMs: 30)
        try? await Task.sleep(for: .milliseconds(70))
        XCTAssertFalse(model.isLibrarySyncing)
        XCTAssertEqual(center.items.last?.kind, .sync)
        XCTAssertEqual(center.items.last?.title, "Library synced")
        XCTAssertEqual(center.items.last?.subtitle, "12 Steam games up to date")
    }

    // MARK: - 13. Locked Card 01: 6 MIT Hardware Controller Vectors, Battery & Connection Symbols

    func testAllSixHardwareControllerVectorBoundsAndAspectSizing() {
        XCTAssertEqual(HardwareControllerKind.allCases.count, 6)

        let expectedNames: [HardwareControllerKind: String] = [
            .xbox: "Xbox Wireless",
            .dualsense: "DualSense",
            .ds4: "DualShock 4",
            .switchPro: "Switch Pro",
            .joycon: "Switch Joy-Con",
            .generic: "Game Controller"
        ]

        for kind in HardwareControllerKind.allCases {
            XCTAssertEqual(kind.displayName, expectedNames[kind])

            let spec = HardwareControllerGeometry.spec(for: kind)
            XCTAssertFalse(spec.fillPaths.isEmpty, "\(kind) must have fill paths")
            XCTAssertFalse(spec.cutoutPaths.isEmpty, "\(kind) must have transparent cutout paths")

            let fillRect = spec.fillBoundingRect
            let cutRect = spec.cutoutBoundingRect
            XCTAssertFalse(fillRect.isEmpty)
            XCTAssertFalse(cutRect.isEmpty)

            // Every vector fits cleanly within its declared SVG viewBox bounds
            XCTAssertGreaterThanOrEqual(fillRect.minX, -2.0)
            XCTAssertGreaterThanOrEqual(fillRect.minY, -2.0)
            XCTAssertLessThanOrEqual(fillRect.maxX, spec.viewBoxSize.width + 2.0)
            XCTAssertLessThanOrEqual(fillRect.maxY, spec.viewBoxSize.height + 2.0)

            // Cutouts lie within the shell footprint
            XCTAssertGreaterThan(cutRect.minX, fillRect.minX - 1.0)
            XCTAssertLessThan(cutRect.maxX, fillRect.maxX + 1.0)
            XCTAssertGreaterThan(cutRect.minY, fillRect.minY - 1.0)
            XCTAssertLessThan(cutRect.maxY, fillRect.maxY + 1.0)

            // Proportional sizing inside 38x38 Ring Timer
            let ringSize = kind.ringIconSize(baseWidth: 23.0)
            if kind == .joycon {
                XCTAssertEqual(ringSize.width, 23.0 * 0.84, accuracy: 1e-4)
                XCTAssertEqual(ringSize.height, 23.0 * 0.94, accuracy: 1e-4)
            } else {
                XCTAssertEqual(ringSize.width, 23.0, accuracy: 1e-4)
                XCTAssertEqual(ringSize.height, 23.0 * 0.72, accuracy: 1e-4)
            }
        }
    }

    func testBatteryProportionalFillAndLowBatteryThreshold() {
        // Endpoints & midpoint linear mapping (4...100% -> 1.8...16.5)
        XCTAssertEqual(BatteryGlyphMath.fillWidth(for: 0), 1.8, accuracy: 1e-4)
        XCTAssertEqual(BatteryGlyphMath.fillWidth(for: 4), 1.8, accuracy: 1e-4)
        XCTAssertEqual(BatteryGlyphMath.fillWidth(for: 52), 9.15, accuracy: 1e-4)
        XCTAssertEqual(BatteryGlyphMath.fillWidth(for: 100), 16.5, accuracy: 1e-4)
        XCTAssertEqual(BatteryGlyphMath.fillWidth(for: 140), 16.5, accuracy: 1e-4)

        // Low battery threshold (<20% wireless only; USB-C charging suppresses low-battery warning)
        XCTAssertTrue(BatteryGlyphMath.isLowBattery(percent: 19, isCharging: false))
        XCTAssertTrue(BatteryGlyphMath.isLowBattery(percent: 14, isCharging: false))
        XCTAssertFalse(BatteryGlyphMath.isLowBattery(percent: 20, isCharging: false))
        XCTAssertFalse(BatteryGlyphMath.isLowBattery(percent: 84, isCharging: false))
        XCTAssertFalse(BatteryGlyphMath.isLowBattery(percent: 14, isCharging: true))
        XCTAssertFalse(BatteryGlyphMath.isLowBattery(percent: 5, isCharging: true))
    }

    @MainActor
    func testCard01ControllerSanitizationAndWarningState() {
        let center = PopupToastCenter(autoScheduleTimers: false)
        let model = AppFlowModel(games: [], toastCenter: center, initialBeat: .home)

        model.notifyControllerConnected(controller: .xbox, batteryPercent: 84, connection: .bluetooth)
        let xboxCard = center.items.last
        XCTAssertEqual(xboxCard?.title, "Xbox Wireless")
        XCTAssertEqual(xboxCard?.subtitle, "84%")
        XCTAssertEqual(xboxCard?.actionLabel, "Setup")
        XCTAssertEqual(xboxCard?.isWarning, false)
        XCTAssertEqual(xboxCard?.controllerMetadata?.separator, .besideTitle)
        XCTAssertEqual(xboxCard?.controllerMetadata?.batteryPercent, 84)

        // Verify zero protocol/slot/transport jargon leaks into consumer copy
        let forbiddenTokens = ["XInput", "HID", "P1", "P2", "Bluetooth", "USB-C"]
        for token in forbiddenTokens {
            XCTAssertFalse(xboxCard?.title.contains(token) == true)
            XCTAssertFalse(xboxCard?.subtitle.contains(token) == true)
        }

        // Low battery wireless triggers coral warning ring
        let lowWireless = center.enqueueController(controller: .switchPro, batteryPercent: 14, connection: .bluetooth)
        XCTAssertTrue(lowWireless.isWarning)
        XCTAssertTrue(lowWireless.controllerMetadata?.isLowBattery == true)
        XCTAssertEqual(lowWireless.subtitle, "14%")
        XCTAssertEqual(lowWireless.controllerMetadata?.separator, .besideTitle)

        // USB-C wired omits battery readout completely and never triggers low-battery coral warning
        let wiredCard = center.enqueueController(controller: .dualsense, batteryPercent: 14, connection: .usbC)
        XCTAssertFalse(wiredCard.isWarning)
        XCTAssertTrue(wiredCard.controllerMetadata?.isWired == true)
        XCTAssertNil(wiredCard.controllerMetadata?.batteryPercent)
        XCTAssertFalse(wiredCard.controllerMetadata?.isLowBattery == true)
        XCTAssertEqual(wiredCard.subtitle, "Connected")
        XCTAssertEqual(wiredCard.controllerMetadata?.separator, .besideTitle)

        // Tapping Setup opens Controllers panel and dismisses popup
        XCTAssertFalse(model.isControllersPanelOpen)
        if let id = xboxCard?.id {
            center.triggerAction(for: id)
        }
        XCTAssertTrue(model.isControllersPanelOpen)
    }

    // MARK: - 14. Locked Card 02: Progress & Shaders (Artwork Ring + Play / Restart CTA)

    func testCard02ProgressClampingTitlesAndSanitization() {
        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        let itTakesTwo = games[0]
        let hollowKnight = games[2]

        // Clamping below 0
        let under = ProgressToastMetadata(task: .shaders, game: itTakesTwo, progress: -0.35)
        XCTAssertEqual(under.progress, 0.0, accuracy: 1e-6)
        XCTAssertFalse(under.isComplete)
        XCTAssertEqual(under.percentText, "0%")
        XCTAssertEqual(under.displayTitle, "Preparing shaders")
        XCTAssertEqual(under.doneActionLabel, "Play")
        XCTAssertTrue(under.usesGameArtwork)

        // Mid-progress (68%)
        let mid = ProgressToastMetadata(task: .shaders, game: itTakesTwo, progress: 0.68)
        XCTAssertEqual(mid.progress, 0.68, accuracy: 1e-6)
        XCTAssertFalse(mid.isComplete)
        XCTAssertEqual(mid.percentText, "68%")
        XCTAssertEqual(mid.displayTitle, "Preparing shaders")

        // Near-completion never falsely prints 100% before completion
        let almost = ProgressToastMetadata(task: .shaders, game: itTakesTwo, progress: 0.996)
        XCTAssertFalse(almost.isComplete)
        XCTAssertEqual(almost.percentText, "99%")

        // Over 1.0 clamps cleanly to 1.0 and marks complete
        let overShaders = ProgressToastMetadata(task: .shaders, game: itTakesTwo, progress: 1.45)
        XCTAssertEqual(overShaders.progress, 1.0, accuracy: 1e-6)
        XCTAssertTrue(overShaders.isComplete)
        XCTAssertEqual(overShaders.percentText, "100%")
        XCTAssertEqual(overShaders.displayTitle, "Shaders ready")
        XCTAssertEqual(overShaders.doneActionLabel, "Play")

        // Install task titles & Play action
        let installActive = ProgressToastMetadata(task: .install, game: hollowKnight, progress: 0.42)
        XCTAssertEqual(installActive.displayTitle, "Installing")
        XCTAssertEqual(installActive.subject, "Hollow Knight")
        XCTAssertEqual(installActive.percentText, "42%")
        XCTAssertTrue(installActive.usesGameArtwork)

        let installDone = ProgressToastMetadata(task: .install, game: hollowKnight, progress: 1.0)
        XCTAssertEqual(installDone.displayTitle, "Installed")
        XCTAssertEqual(installDone.doneActionLabel, "Play")

        // Update task uses BrandIconView (gameCover forced nil) and Restart action
        let updateActive = ProgressToastMetadata(
            task: .update,
            subject: "Version 1.2",
            progress: 0.74,
            gameCover: itTakesTwo.cover
        )
        XCTAssertEqual(updateActive.displayTitle, "Updating SteaMetal")
        XCTAssertEqual(updateActive.subject, "Version 1.2")
        XCTAssertNil(updateActive.gameCover)
        XCTAssertFalse(updateActive.usesGameArtwork)
        XCTAssertEqual(updateActive.doneActionLabel, "Restart")

        let updateDone = ProgressToastMetadata(task: .update, subject: "Version 1.2", progress: 1.0)
        XCTAssertEqual(updateDone.displayTitle, "Up to date")
        XCTAssertEqual(updateDone.doneActionLabel, "Restart")

        // Zero telemetry jargon or middots survive subject sanitization
        let dirty = ProgressToastMetadata(
            task: .shaders,
            subject: "It Takes Two · DXMT · Metal cache · 412/640",
            progress: 0.50,
            gameCover: itTakesTwo.cover
        )
        XCTAssertEqual(dirty.subject, "It Takes Two")
        let forbidden = ["DXMT", "Metal cache", "412/640", "·"]
        for token in forbidden {
            XCTAssertFalse(dirty.subject.contains(token))
            XCTAssertFalse(dirty.displayTitle.contains(token))
            XCTAssertFalse(overShaders.displayTitle.contains(token))
            XCTAssertFalse(installDone.displayTitle.contains(token))
            XCTAssertFalse(updateDone.displayTitle.contains(token))
        }
    }

    @MainActor
    func testCard02UpsertProgressInPlaceAndActionLifecycle() {
        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        let center = PopupToastCenter(autoScheduleTimers: false)
        let model = AppFlowModel(games: games, toastCenter: center, initialBeat: .home)

        let progressID = UUID()
        var restarted = false

        // 1. Initial push at 20%: creates one slot, pauses auto-dismiss, no CTA yet
        let first = center.upsertProgressToast(
            id: progressID,
            metadata: ProgressToastMetadata(task: .update, subject: "Version 1.2", progress: 0.20)
        ) {
            restarted = true
        }
        XCTAssertEqual(center.items.count, 1)
        XCTAssertEqual(first.id, progressID)
        XCTAssertEqual(first.title, "Updating SteaMetal")
        XCTAssertEqual(first.subtitle, "Version 1.2")
        XCTAssertNil(first.actionLabel)
        XCTAssertTrue(first.isPaused)
        XCTAssertFalse(first.shouldAutoDismiss)

        // 2. Incremental push at 68%: updates same slot in place with zero duplication
        let mid = center.upsertProgressToast(
            id: progressID,
            metadata: ProgressToastMetadata(task: .update, subject: "Version 1.2", progress: 0.68)
        )
        XCTAssertEqual(center.items.count, 1)
        XCTAssertEqual(mid.id, progressID)
        XCTAssertEqual(mid.progressMetadata?.percentText, "68%")
        XCTAssertNil(mid.actionLabel)
        XCTAssertFalse(mid.shouldAutoDismiss)

        // 3. Completion push at 100%: flips title to Up to date, reveals Restart CTA, enables auto-dismiss
        let done = center.upsertProgressToast(
            id: progressID,
            metadata: ProgressToastMetadata(task: .update, subject: "Version 1.2", progress: 1.0)
        )
        XCTAssertEqual(center.items.count, 1)
        XCTAssertEqual(done.id, progressID)
        XCTAssertEqual(done.title, "Up to date")
        XCTAssertEqual(done.actionLabel, "Restart")
        XCTAssertTrue(done.shouldAutoDismiss)
        XCTAssertFalse(done.isPaused)

        // 4. Tapping Restart fires previously registered callback and dismisses card immediately
        center.triggerAction(for: progressID)
        XCTAssertTrue(restarted)
        XCTAssertTrue(center.items.isEmpty)

        // 5. RootFlowView helper notifies game shader progress and wires default Play launch action
        let shaderID = UUID()
        model.notifyProgress(id: shaderID, task: .shaders, game: games[0], progress: 0.68)
        XCTAssertEqual(center.items.count, 1)
        XCTAssertEqual(center.items.first?.title, "Preparing shaders")
        model.notifyProgress(id: shaderID, task: .shaders, game: games[0], progress: 1.0)
        XCTAssertEqual(center.items.count, 1)
        XCTAssertEqual(center.items.first?.title, "Shaders ready")
        XCTAssertEqual(center.items.first?.actionLabel, "Play")
    }

    // MARK: - 15. Locked Card 03: Game Launch (Coral Stop + Artwork Sweep)

    @MainActor
    func testCard03LaunchInPlaceTransitionConsumerCopyAndCoralStopTokens() {
        // Verify exact Coral Stop styling tokens
        XCTAssertEqual(SteamNavyPopupSpec.warningAccentHex, 0xF26D78)
        XCTAssertEqual(SteamNavyPopupSpec.coralStopFillOpacity, 0.18, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.coralStopHoverOpacity, 0.28, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.coralStopInkHex, 0xFF9BA3)
        XCTAssertEqual(SteamNavyPopupSpec.launchCTAHeight, 30.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.launchCTAHorizontalPadding, 14.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.launchOrbitArcFraction, 0.33, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.launchOrbitDuration, 1.35, accuracy: 1e-6)

        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        let center = PopupToastCenter(autoScheduleTimers: false)
        let model = AppFlowModel(games: games, toastCenter: center, initialBeat: .home)

        let launchID = UUID()
        var stopped = false

        // 1. Starting phase: orbiting arc, auto-dismiss paused, Coral Stop button visible
        let starting = model.notifyGameLaunching(id: launchID, game: games[0], phase: .starting) {
            stopped = true
        }
        XCTAssertEqual(center.items.count, 1)
        XCTAssertEqual(starting.id, launchID)
        XCTAssertEqual(starting.kind, .launch)
        XCTAssertEqual(starting.title, "It Takes Two")
        XCTAssertEqual(starting.subtitle, "Starting game")
        XCTAssertEqual(starting.actionLabel, "Stop")
        XCTAssertEqual(starting.launchMetadata?.phase, .starting)
        XCTAssertEqual(starting.launchMetadata?.gameID, 1426210)
        XCTAssertFalse(starting.shouldAutoDismiss)

        // 2. Transition in-place to running: no duplicate slot, subtitle flips to Now playing, settled 100% ring
        let running = model.notifyGameLaunching(id: launchID, game: games[0], phase: .running)
        XCTAssertEqual(center.items.count, 1)
        XCTAssertEqual(running.id, launchID)
        XCTAssertEqual(running.title, "It Takes Two")
        XCTAssertEqual(running.subtitle, "Now playing")
        XCTAssertEqual(running.actionLabel, "Stop")
        XCTAssertEqual(running.launchMetadata?.phase, .running)
        XCTAssertEqual(running.progress ?? 0, 1.0, accuracy: 1e-6)
        XCTAssertTrue(running.shouldAutoDismiss)

        // 3. Consumer-clean copy check: zero telemetry jargon or middots
        let sanitized = LaunchToastMetadata(
            gameTitle: "Hades II · DXMT + MSync · 120 FPS · 1440p",
            gameID: 1145350,
            phase: .starting
        )
        XCTAssertEqual(sanitized.gameTitle, "Hades II")
        XCTAssertEqual(sanitized.gameCover.motif, .hades2)
        let forbidden = ["DXMT", "MSync", "FPS", "1080p", "1440p", "·"]
        for token in forbidden {
            XCTAssertFalse(sanitized.gameTitle.contains(token))
            XCTAssertFalse(sanitized.subtitle.contains(token))
            XCTAssertFalse(running.title.contains(token))
            XCTAssertFalse(running.subtitle.contains(token))
        }

        // 4. Tapping Coral Stop fires callback and dismisses immediately
        center.triggerAction(for: launchID)
        XCTAssertTrue(stopped)
        XCTAssertTrue(center.items.isEmpty)
    }

    // MARK: - 16. Locked Card 04: Library Synced (Steam Crest, No Tick, Quiet X)

    @MainActor
    func testCard04SyncEventsSingularPluralNoMiddotAndSteamCrestBounds() {
        // 1. Official Valve 64x64 Steam Crest geometry bounds and tokens
        XCTAssertEqual(SteamNavyPopupSpec.syncCrestSize, 20.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.syncDismissBaseOpacity, 0.56, accuracy: 1e-6)

        let discRect = OfficialSteamLogoGeometry.discPath.boundingRect
        let armRect = OfficialSteamLogoGeometry.armPath.boundingRect
        XCTAssertEqual(discRect.width, 64.0, accuracy: 0.5)
        XCTAssertEqual(discRect.height, 64.0, accuracy: 0.5)
        XCTAssertGreaterThan(armRect.width, 50.0)
        XCTAssertGreaterThan(armRect.height, 40.0)
        XCTAssertGreaterThanOrEqual(armRect.minX, -0.5)
        XCTAssertLessThanOrEqual(armRect.maxX, 64.5)
        XCTAssertGreaterThanOrEqual(armRect.minY, 0.0)
        XCTAssertLessThanOrEqual(armRect.maxY, 64.0)

        // 2. All 3 SyncToastEvent copy rules (including singular vs plural)
        let singular = SyncToastMetadata(event: .library(gameCount: 1))
        XCTAssertEqual(singular.title, "Library synced")
        XCTAssertEqual(singular.subtitle, "1 Steam game up to date")

        let plural = SyncToastMetadata(event: .library(gameCount: 12))
        XCTAssertEqual(plural.title, "Library synced")
        XCTAssertEqual(plural.subtitle, "12 Steam games up to date")

        let zero = SyncToastMetadata(event: .library(gameCount: 0))
        XCTAssertEqual(zero.subtitle, "0 Steam games up to date")

        let newGame = SyncToastMetadata(event: .newGame(title: "Hades II"))
        XCTAssertEqual(newGame.title, "New game found")
        XCTAssertEqual(newGame.subtitle, "Hades II added to library")

        let cloudSaves = SyncToastMetadata(event: .cloudSaves(gameTitle: "It Takes Two"))
        XCTAssertEqual(cloudSaves.title, "Cloud saves synced")
        XCTAssertEqual(cloudSaves.subtitle, "It Takes Two up to date")

        // 3. Zero middots survive copy sanitization and zero CTA button replaces quiet X
        let sanitizedNew = SyncToastMetadata(event: .newGame(title: "Hollow Knight · 9.2 GB"))
        XCTAssertEqual(sanitizedNew.subtitle, "Hollow Knight added to library")

        for meta in [singular, plural, zero, newGame, cloudSaves, sanitizedNew] {
            XCTAssertFalse(meta.title.contains("·"))
            XCTAssertFalse(meta.subtitle.contains("·"))
        }

        // 4. RootFlowView notifyLibrarySynced helper enqueues Card 04 cleanly with nil actionLabel (quiet X)
        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        let center = PopupToastCenter(autoScheduleTimers: false)
        let model = AppFlowModel(games: games, toastCenter: center, initialBeat: .home)

        let item = model.notifyLibrarySynced()
        XCTAssertEqual(center.items.count, 1)
        XCTAssertEqual(item.kind, .sync)
        XCTAssertEqual(item.title, "Library synced")
        XCTAssertEqual(item.subtitle, "12 Steam games up to date")
        XCTAssertNil(item.actionLabel)
        XCTAssertNotNil(item.syncMetadata)
        XCTAssertTrue(item.shouldAutoDismiss)

        let cloudItem = model.notifyLibrarySynced(event: .cloudSaves(gameTitle: "It Takes Two"))
        XCTAssertEqual(cloudItem.title, "Cloud saves synced")
        XCTAssertEqual(cloudItem.subtitle, "It Takes Two up to date")
        XCTAssertNil(cloudItem.actionLabel)
    }

    // MARK: - 17. Locked Card 05: Battery Low (Coral Controller + Quiet X)

    @MainActor
    func testCard05BatteryLowClampingCriticalCopyWarningAndZeroSetupCTA() {
        XCTAssertEqual(SteamNavyPopupSpec.batteryLowDuration, 4.8, accuracy: 1e-6)

        // Clamping lower bound (<= 0 -> 1%, critical)
        let under = BatteryLowToastMetadata(controller: .joycon, batteryPercent: -4)
        XCTAssertEqual(under.batteryPercent, 1)
        XCTAssertTrue(under.isCritical)
        XCTAssertEqual(under.displayTitle, "Switch Joy-Con")
        XCTAssertEqual(under.remainingLabel, "1% left")

        // Critical threshold boundary: 5% -> left, 6% -> remaining
        let atFive = BatteryLowToastMetadata(controller: .dualsense, batteryPercent: 5)
        XCTAssertTrue(atFive.isCritical)
        XCTAssertEqual(atFive.remainingLabel, "5% left")

        let atSix = BatteryLowToastMetadata(controller: .dualsense, batteryPercent: 6)
        XCTAssertFalse(atSix.isCritical)
        XCTAssertEqual(atSix.remainingLabel, "6% remaining")

        // Standard low battery (15%) and upper clamp (>= 20 -> 19%)
        let standard = BatteryLowToastMetadata(controller: .xbox, batteryPercent: 15)
        XCTAssertFalse(standard.isCritical)
        XCTAssertEqual(standard.displayTitle, "Xbox Wireless")
        XCTAssertEqual(standard.remainingLabel, "15% remaining")

        let over = BatteryLowToastMetadata(controller: .switchPro, batteryPercent: 64)
        XCTAssertEqual(over.batteryPercent, 19)
        XCTAssertFalse(over.isCritical)
        XCTAssertEqual(over.remainingLabel, "19% remaining")

        // RootFlowView helper + PopupToastCenter presentBatteryLowToast: coral warning, 4.8s, zero Setup CTA, zero middot/jargon
        let center = PopupToastCenter(autoScheduleTimers: false)
        let model = AppFlowModel(games: [], toastCenter: center, initialBeat: .home)

        let lowToast = model.notifyControllerBatteryLow(controller: .xbox, batteryPercent: 15)
        XCTAssertEqual(center.items.count, 1)
        XCTAssertEqual(lowToast.kind, .warning)
        XCTAssertTrue(lowToast.isWarning)
        XCTAssertEqual(lowToast.duration, 4.8, accuracy: 1e-6)
        XCTAssertEqual(lowToast.title, "Xbox Wireless")
        XCTAssertEqual(lowToast.subtitle, "15% remaining")
        XCTAssertNil(lowToast.actionLabel)
        XCTAssertNotNil(lowToast.batteryLowMetadata)
        XCTAssertTrue(lowToast.shouldAutoDismiss)

        let critToast = model.notifyControllerBatteryLow(controller: .joycon, batteryPercent: 4)
        XCTAssertEqual(critToast.title, "Switch Joy-Con")
        XCTAssertEqual(critToast.subtitle, "4% left")
        XCTAssertNil(critToast.actionLabel)
        XCTAssertTrue(critToast.isWarning)

        let forbidden = ["Setup", "XInput", "P1", "P2", "·"]
        for toast in [lowToast, critToast] {
            for token in forbidden {
                XCTAssertFalse(toast.title.contains(token))
                XCTAssertFalse(toast.subtitle.contains(token))
            }
        }
    }

    // MARK: - 18. Locked Card 06: Steam Offline (Solid Cut Cloud + Soft Retry)

    @MainActor
    func testCard06OfflineReasonsSolidCutBoundsCoralWarningAndSoftRetryTokens() {
        // 1. Exact Soft Retry and Card 06 timing/geometry tokens
        XCTAssertEqual(SteamNavyPopupSpec.offlineDuration, 5.2, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.offlineCloudSize, 21.5, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.softRetryFillOpacity, 0.13, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.softRetryHoverOpacity, 0.21, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.softRetryCTAHeight, 30.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.softRetryCTAHorizontalPadding, 14.0, accuracy: 1e-6)

        // 2. Solid Cut sculpted cloud and slash bounds in 0...24 viewBox
        let cloudBounds = SolidCutCloudGeometry.cloudPath.boundingRect
        XCTAssertEqual(cloudBounds.minX, 2.35, accuracy: 0.05)
        XCTAssertEqual(cloudBounds.maxX, 21.5, accuracy: 0.05)
        XCTAssertEqual(cloudBounds.minY, 5.1, accuracy: 0.05)
        XCTAssertEqual(cloudBounds.maxY, 18.25, accuracy: 0.05)

        let knockoutBounds = SolidCutCloudGeometry.knockoutPath.boundingRect
        XCTAssertEqual(knockoutBounds.minX, 4.5, accuracy: 0.01)
        XCTAssertEqual(knockoutBounds.maxX, 19.5, accuracy: 0.01)
        XCTAssertEqual(SolidCutCloudGeometry.knockoutStrokeWidth, 3.7, accuracy: 1e-6)

        let slashBounds = SolidCutCloudGeometry.slashPath.boundingRect
        XCTAssertEqual(slashBounds.minX, 5.15, accuracy: 0.01)
        XCTAssertEqual(slashBounds.maxX, 18.85, accuracy: 0.01)
        XCTAssertEqual(SolidCutCloudGeometry.slashStrokeWidth, 1.75, accuracy: 1e-6)

        // 3. Both OfflineToastReason copy rules (consumer-clean, zero error codes, zero middot)
        let conn = OfflineToastMetadata(reason: .connection)
        XCTAssertEqual(conn.title, "Steam offline")
        XCTAssertEqual(conn.subtitle, "Check your connection")
        XCTAssertEqual(conn.actionLabel, "Retry")

        let saves = OfflineToastMetadata(reason: .cloudSavesPaused)
        XCTAssertEqual(saves.title, "Steam offline")
        XCTAssertEqual(saves.subtitle, "Cloud saves paused")
        XCTAssertEqual(saves.actionLabel, "Retry")

        for meta in [conn, saves] {
            XCTAssertFalse(meta.title.contains("·"))
            XCTAssertFalse(meta.subtitle.contains("·"))
            XCTAssertFalse(meta.subtitle.contains("ERR"))
        }

        // 4. RootFlowView notifySteamOffline helper + PopupToastCenter presentOfflineToast lifecycle
        let center = PopupToastCenter(autoScheduleTimers: false)
        let model = AppFlowModel(games: [], toastCenter: center, initialBeat: .home)

        var retried = false
        let toast = model.notifySteamOffline(reason: .connection) {
            retried = true
        }
        XCTAssertEqual(center.items.count, 1)
        XCTAssertEqual(toast.kind, .warning)
        XCTAssertTrue(toast.isWarning)
        XCTAssertEqual(toast.duration, 5.2, accuracy: 1e-6)
        XCTAssertEqual(toast.title, "Steam offline")
        XCTAssertEqual(toast.subtitle, "Check your connection")
        XCTAssertEqual(toast.actionLabel, "Retry")
        XCTAssertNotNil(toast.offlineMetadata)
        XCTAssertTrue(toast.shouldAutoDismiss)

        // Tapping Soft Retry fires callback and dismisses toast
        center.triggerAction(for: toast.id)
        XCTAssertTrue(retried)
        XCTAssertTrue(center.items.isEmpty)
    }

    // MARK: - 19. Locked Card 07: Launch Failed (Art Coral Ring + Soft Retry)

    @MainActor
    func testCard07LaunchFailedReasonsArtworkResolutionCoralWarningAndSoftRetry() {
        XCTAssertEqual(SteamNavyPopupSpec.launchFailedDuration, 5.2, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.softRetryFillOpacity, 0.13, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.softRetryHoverOpacity, 0.21, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.softRetryCTAHeight, 30.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.softRetryCTAHorizontalPadding, 14.0, accuracy: 1e-6)

        // 1. Both LaunchFailureReason copy strings & automatic GameCoverSpec resolution by AppID
        let couldNot = LaunchFailedToastMetadata(
            gameTitle: "It Takes Two",
            gameID: 1426210,
            reason: .couldNotLaunch
        )
        XCTAssertEqual(couldNot.gameTitle, "It Takes Two")
        XCTAssertEqual(couldNot.subtitle, "Couldn't launch")
        XCTAssertEqual(couldNot.actionLabel, "Retry")
        XCTAssertEqual(couldNot.gameCover.motif, .itTakesTwo)

        let closed = LaunchFailedToastMetadata(
            gameTitle: "Hades II · DXMT · Wine error 0xC0000005",
            gameID: 1145350,
            reason: .closedUnexpectedly
        )
        XCTAssertEqual(closed.gameTitle, "Hades II")
        XCTAssertEqual(closed.subtitle, "Closed unexpectedly")
        XCTAssertEqual(closed.actionLabel, "Retry")
        XCTAssertEqual(closed.gameCover.motif, .hades2)

        let forbidden = ["DXMT", "Wine", "0x", "ERR", "·"]
        for meta in [couldNot, closed] {
            for token in forbidden {
                XCTAssertFalse(meta.gameTitle.contains(token))
                XCTAssertFalse(meta.subtitle.contains(token))
            }
        }

        // 2. RootFlowView notifyLaunchFailed + PopupToastCenter presentLaunchFailedToast lifecycle
        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        let center = PopupToastCenter(autoScheduleTimers: false)
        let model = AppFlowModel(games: games, toastCenter: center, initialBeat: .home)

        var retried = false
        let failedToast = model.notifyLaunchFailed(game: games[2], reason: .couldNotLaunch) {
            retried = true
        }
        XCTAssertEqual(center.items.count, 1)
        XCTAssertEqual(failedToast.kind, .warning)
        XCTAssertTrue(failedToast.isWarning)
        XCTAssertEqual(failedToast.duration, 5.2, accuracy: 1e-6)
        XCTAssertEqual(failedToast.title, "Hollow Knight")
        XCTAssertEqual(failedToast.subtitle, "Couldn't launch")
        XCTAssertEqual(failedToast.actionLabel, "Retry")
        XCTAssertEqual(failedToast.launchFailedMetadata?.gameCover.motif, .hollowKnight)
        XCTAssertTrue(failedToast.shouldAutoDismiss)

        // Tapping Soft Retry triggers retry handler and dismisses card
        center.triggerAction(for: failedToast.id)
        XCTAssertTrue(retried)
        XCTAssertTrue(center.items.isEmpty)
    }

    // MARK: - 20. Locked Card 08: Sign in Again (Steam Coral + Soft Sign in)

    @MainActor
    func testCard08SessionExpiredReasonsCoralWarningAndSoftSignInTokens() {
        XCTAssertEqual(SteamNavyPopupSpec.sessionExpiredDuration, 5.6, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.syncCrestSize, 20.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.softRetryFillOpacity, 0.13, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.softRetryHoverOpacity, 0.21, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.softRetryCTAHeight, 30.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.softRetryCTAHorizontalPadding, 14.0, accuracy: 1e-6)

        // 1. Both SessionExpiredReason copy strings (consumer-clean, zero OAuth/token/HTTP jargon, zero middot)
        let expired = SessionExpiredToastMetadata(reason: .expired)
        XCTAssertEqual(expired.title, "Sign in again")
        XCTAssertEqual(expired.subtitle, "Your Steam session expired")
        XCTAssertEqual(expired.actionLabel, "Sign in")

        let confirm = SessionExpiredToastMetadata(reason: .confirmInApp)
        XCTAssertEqual(confirm.title, "Sign in again")
        XCTAssertEqual(confirm.subtitle, "Confirm in Steam app")
        XCTAssertEqual(confirm.actionLabel, "Sign in")

        let forbidden = ["OAuth", "token", "401", "HTTP", "·"]
        for meta in [expired, confirm] {
            for token in forbidden {
                XCTAssertFalse(meta.title.contains(token))
                XCTAssertFalse(meta.subtitle.contains(token))
            }
        }

        // 2. RootFlowView notifySessionExpired + PopupToastCenter presentSessionExpiredToast lifecycle
        let center = PopupToastCenter(autoScheduleTimers: false)
        let model = AppFlowModel(games: [], toastCenter: center, initialBeat: .home)

        var signInTapped = false
        let toast = model.notifySessionExpired(reason: .expired) {
            signInTapped = true
        }
        XCTAssertEqual(center.items.count, 1)
        XCTAssertEqual(toast.kind, .warning)
        XCTAssertTrue(toast.isWarning)
        XCTAssertEqual(toast.duration, 5.6, accuracy: 1e-6)
        XCTAssertEqual(toast.title, "Sign in again")
        XCTAssertEqual(toast.subtitle, "Your Steam session expired")
        XCTAssertEqual(toast.actionLabel, "Sign in")
        XCTAssertNotNil(toast.sessionExpiredMetadata)
        XCTAssertTrue(toast.shouldAutoDismiss)

        // Tapping Soft Sign in triggers callback and dismisses card
        center.triggerAction(for: toast.id)
        XCTAssertTrue(signInTapped)
        XCTAssertTrue(center.items.isEmpty)
    }

    // MARK: - 21. Locked Controllers Side Drawer + Native Dual Stream Empty State

    func testNativeDualStreamOrdersSizingAndZeroSeamModuloMath() {
        // Both rows contain all 6 unique authentic MIT hardware controller kinds in distinct orders
        let topOrder = NativeDualStreamMath.topRowOrder
        let bottomOrder = NativeDualStreamMath.bottomRowOrder
        XCTAssertEqual(topOrder.count, 6)
        XCTAssertEqual(bottomOrder.count, 6)
        XCTAssertEqual(Set(topOrder), Set(HardwareControllerKind.allCases))
        XCTAssertEqual(Set(bottomOrder), Set(HardwareControllerKind.allCases))
        XCTAssertNotEqual(topOrder, bottomOrder)
        XCTAssertEqual(bottomOrder, [.switchPro, .generic, .dualsense, .joycon, .xbox, .ds4])

        // Exact locked geometry, opacity, and duration tokens
        XCTAssertEqual(NativeDualStreamMath.topIconWidth, 44.0, accuracy: 1e-6)
        XCTAssertEqual(NativeDualStreamMath.bottomIconWidth, 34.0, accuracy: 1e-6)
        XCTAssertEqual(NativeDualStreamMath.rowVerticalSpacing, 20.0, accuracy: 1e-6)
        XCTAssertEqual(NativeDualStreamMath.topRowOpacity, 0.95, accuracy: 1e-6)
        XCTAssertEqual(NativeDualStreamMath.bottomRowOpacity, 0.88, accuracy: 1e-6)
        XCTAssertEqual(NativeDualStreamMath.topCycleDuration, 22.0, accuracy: 1e-6)
        XCTAssertEqual(NativeDualStreamMath.bottomCycleDuration, 29.0, accuracy: 1e-6)

        // Exact locked drawer container & header tokens
        XCTAssertEqual(ControllersDrawerSpec.width, 372.0, accuracy: 1e-6)
        XCTAssertEqual(ControllersDrawerSpec.topInset, 80.0, accuracy: 1e-6)
        XCTAssertEqual(ControllersDrawerSpec.trailingInset, 18.0, accuracy: 1e-6)
        XCTAssertEqual(ControllersDrawerSpec.bottomInset, 18.0, accuracy: 1e-6)
        XCTAssertEqual(ControllersDrawerSpec.cornerRadius, 28.0, accuracy: 1e-6)
        XCTAssertEqual(ControllersDrawerSpec.darkSurfaceHex, 0x13151B)
        XCTAssertEqual(ControllersDrawerSpec.lightSurfaceHex, 0xFFFFFF)
        XCTAssertEqual(ControllersDrawerSpec.closeGlyphSize, 13.0, accuracy: 1e-6)
        XCTAssertEqual(ControllersDrawerSpec.closeStrokeWidth, 1.85, accuracy: 1e-6)
        XCTAssertEqual(ControllersDrawerSpec.closeHitTarget, 28.0, accuracy: 1e-6)
        XCTAssertEqual(ControllersDrawerSpec.closeBaseOpacity, 0.56, accuracy: 1e-6)
        XCTAssertEqual(ControllersDrawerSpec.ctaHeight, 34.0, accuracy: 1e-6)
        XCTAssertEqual(ControllersDrawerSpec.navyBridgeStartHex, 0x1C72E2)
        XCTAssertEqual(ControllersDrawerSpec.navyBridgeEndHex, 0x12459B)

        // Seamless modulo offset math: leftward (0 -> -setWidth) & rightward (-setWidth -> 0)
        let topSetW = NativeDualStreamMath.singleSetWidth(
            count: topOrder.count,
            iconWidth: NativeDualStreamMath.topIconWidth,
            spacing: NativeDualStreamMath.topItemSpacing
        )
        XCTAssertGreaterThan(topSetW, ControllersDrawerSpec.width)

        let leftStart = NativeDualStreamMath.seamlessOffset(elapsed: 0.0, duration: 22.0, setWidth: topSetW, reverse: false)
        let leftMid = NativeDualStreamMath.seamlessOffset(elapsed: 11.0, duration: 22.0, setWidth: topSetW, reverse: false)
        let leftWrap = NativeDualStreamMath.seamlessOffset(elapsed: 22.0, duration: 22.0, setWidth: topSetW, reverse: false)
        let leftNearlyEnd = NativeDualStreamMath.seamlessOffset(elapsed: 21.9999, duration: 22.0, setWidth: topSetW, reverse: false)
        XCTAssertEqual(leftStart, 0.0, accuracy: 1e-6)
        XCTAssertEqual(leftMid, -topSetW * 0.5, accuracy: 1e-4)
        XCTAssertEqual(leftWrap, 0.0, accuracy: 1e-6)
        XCTAssertEqual(leftNearlyEnd, -topSetW, accuracy: 0.05)

        let bottomSetW = NativeDualStreamMath.singleSetWidth(
            count: bottomOrder.count,
            iconWidth: NativeDualStreamMath.bottomIconWidth,
            spacing: NativeDualStreamMath.bottomItemSpacing
        )
        let rightStart = NativeDualStreamMath.seamlessOffset(elapsed: 0.0, duration: 29.0, setWidth: bottomSetW, reverse: true)
        let rightMid = NativeDualStreamMath.seamlessOffset(elapsed: 14.5, duration: 29.0, setWidth: bottomSetW, reverse: true)
        let rightWrap = NativeDualStreamMath.seamlessOffset(elapsed: 29.0, duration: 29.0, setWidth: bottomSetW, reverse: true)
        let rightNearlyEnd = NativeDualStreamMath.seamlessOffset(elapsed: 28.9999, duration: 29.0, setWidth: bottomSetW, reverse: true)
        XCTAssertEqual(rightStart, -bottomSetW, accuracy: 1e-6)
        XCTAssertEqual(rightMid, -bottomSetW * 0.5, accuracy: 1e-4)
        XCTAssertGreaterThan(rightMid, rightStart, "Reverse stream glides smoothly rightward")
        XCTAssertEqual(rightWrap, -bottomSetW, accuracy: 1e-6)
        XCTAssertEqual(rightNearlyEnd, 0.0, accuracy: 0.05)
    }

    @MainActor
    func testControllersDrawerStateBluetoothCallbackAndConsumerCleanCopy() {
        var openedBluetoothSettingsCount = 0
        let center = PopupToastCenter(autoScheduleTimers: false)
        let model = AppFlowModel(
            games: GameLibraryCatalog.defaultGames(resolveLocalArt: false),
            toastCenter: center,
            initialBeat: .home,
            onOpenBluetoothSettings: {
                openedBluetoothSettingsCount += 1
            }
        )

        // Open/close drawer state transitions via alias, toggle, close, and Card 01 Setup action
        XCTAssertFalse(model.isControllerDrawerOpen)
        model.toggleControllersPanel()
        XCTAssertTrue(model.isControllerDrawerOpen)
        model.closeControllersPanel()
        XCTAssertFalse(model.isControllerDrawerOpen)

        model.notifyControllerConnected(controller: .xbox, batteryPercent: 84, connection: .bluetooth)
        if let setupID = center.items.last?.id {
            center.triggerAction(for: setupID)
        }
        XCTAssertTrue(model.isControllerDrawerOpen)

        // Injectable Bluetooth Settings handler fires purely without launching System Settings
        XCTAssertEqual(
            ControllersDrawerSpec.bluetoothSettingsURLString,
            "x-apple.systempreferences:com.apple.BluetoothSettings"
        )
        model.openBluetoothSettings()
        XCTAssertEqual(openedBluetoothSettingsCount, 1)

        // Consumer-clean empty drawer copy: zero HID / XInput / P1 / P2 / middot
        let copyStrings = [
            ControllersDrawerSpec.headerTitle,
            ControllersDrawerSpec.emptyTitle,
            ControllersDrawerSpec.emptySubtitle,
            ControllersDrawerSpec.bluetoothButtonLabel
        ]
        let forbidden = ["HID", "XInput", "P1", "P2", "·"]
        for copy in copyStrings {
            for token in forbidden {
                XCTAssertFalse(copy.contains(token), "\(copy) must not contain \(token)")
            }
        }
        XCTAssertEqual(ControllersDrawerSpec.emptyTitle, "No controller connected")
        XCTAssertEqual(
            ControllersDrawerSpec.emptySubtitle,
            "Supports wireless Bluetooth and wired USB-C controllers natively."
        )
        XCTAssertEqual(ControllersDrawerSpec.bluetoothButtonLabel, "Bluetooth Settings")
    }

    // MARK: - 22. Pure Native Swift Engine, Quickselect Frametime Ring, Log Ring & Zero-Fork GPU Guard

    func testFrametimeRingProfilerQuickselectMatchesExactSortAndFiltersLoadingPauses() {
        let profiler = FrametimeRingProfiler(capacityPowerOfTwo: 512)
        var rawMicros: [UInt32] = []
        for i in 0..<400 {
            let us: UInt32 = (i % 40 == 0) ? 28_500 : UInt32(15_800 + (i * 37) % 1_900)
            rawMicros.append(us)
            profiler.record(frametimeMicros: us, width: 1920, height: 1080)
        }
        // Loading stall (>500ms) and bogus (<0.2ms) must be filtered out
        profiler.record(frametimeMicros: 900_000)
        profiler.record(frametimeMicros: 50)

        let m = profiler.computeMetrics()
        XCTAssertEqual(m.sampleCount, 400)
        XCTAssertEqual(m.stutterCount, 10)
        XCTAssertEqual(m.renderResolutionLabel, "1920x1080")

        let sorted = rawMicros.sorted()
        let expectedP50 = Double(sorted[Int((399.0 * 0.50).rounded())]) / 1000.0
        let expectedP99 = Double(sorted[Int((399.0 * 0.99).rounded())]) / 1000.0
        XCTAssertEqual(m.p50Ms, expectedP50, accuracy: 0.002)
        XCTAssertEqual(m.p99Ms, expectedP99, accuracy: 0.002)
        XCTAssertGreaterThan(m.avgFps, 50.0)
        XCTAssertGreaterThan(m.low1PctFps, 30.0)
    }

    func testSteaMetalLogStoreRingWrapFilteringAndPlainTextExport() {
        let store = SteaMetalLogStore(capacityPowerOfTwo: 16)
        for i in 0..<24 {
            store.append(
                level: i % 5 == 0 ? .warning : .info,
                category: i % 2 == 0 ? .metal : .engine,
                message: "Event \(i) DXMT shader pipeline"
            )
        }
        // Capacity capped cleanly at 16 (zero unbounded memory growth)
        XCTAssertEqual(store.count, 16)
        let metalOnly = store.entries(category: .metal, query: "shader")
        XCTAssertEqual(metalOnly.count, 8)
        let warnings = store.entries(minimumLevel: .warning)
        XCTAssertGreaterThanOrEqual(warnings.count, 3)

        let exported = store.exportPlainText()
        XCTAssertTrue(exported.contains("# SteaMetal Runtime Log (16 entries)"))
        XCTAssertTrue(exported.contains("[Metal]"))
    }

    func testNativeGpuGuardDenylistProtectsSystemMessagingAndAllowlistsBrowserGpuOnly() {
        let protected = [
            "/Applications/WhatsApp.app/Contents/MacOS/WhatsApp",
            "/tmp/.waconnect/waconnect-server",
            "/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer -daemon",
            "/Applications/Antigravity.app/Contents/Frameworks/Antigravity Helper --type=gpu-process",
            "/opt/wine/bin/wine64 ItTakesTwo.exe"
        ]
        for cmd in protected {
            XCTAssertTrue(NativeGpuGuard.isProtected(commandLowercased: cmd.lowercased()))
            XCTAssertNil(NativeGpuGuard.classifySafeGpuHog(commandLowercased: cmd.lowercased()))
        }

        let chromeGpu = "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper --type=gpu-process"
        let match = NativeGpuGuard.classifySafeGpuHog(commandLowercased: chromeGpu.lowercased())
        XCTAssertEqual(match?.appName, "Chrome")
        XCTAssertEqual(match?.role, "GPU")
    }

    func testNativeSwiftEngineRegeditPayloadAndLaunchPlanEnv() {
        let reg = SteaMetalNativeEngine.buildPrefixInitReg()
        XCTAssertTrue(reg.hasPrefix("REGEDIT4\r\n\r\n"))
        XCTAssertTrue(reg.contains("[HKEY_LOCAL_MACHINE\\System\\CurrentControlSet\\Services\\winebus]"))
        let valueLines = reg.split(separator: "\r\n").filter { $0.hasPrefix("\"") && $0.contains("=") }
        XCTAssertEqual(valueLines.count, 13)

        let paths = SteaMetalRuntimePaths.discover(homeDirectory: URL(fileURLWithPath: "/tmp/steametal_test_home"))
        let plan = SteaMetalNativeEngine.buildLaunchPlan(
            paths: paths,
            config: SteaMetalLaunchConfig(appID: "1426210", mode: .dxmt, targetFPS: 60, metalFXScale: 1.35, enableHUD: true),
            gameArguments: ["ItTakesTwo.exe"]
        )
        XCTAssertEqual(plan.environment["WINEMSYNC"], "1")
        XCTAssertEqual(plan.environment["ROSETTA_ADVERTISE_AVX"], "1")
        XCTAssertEqual(plan.environment["MTL_SHADER_VALIDATION"], "0")
        XCTAssertEqual(plan.environment["DXMT_METALFX_SPATIAL_SWAPCHAIN"], "1")
        XCTAssertTrue(plan.environment["DXMT_CONFIG"]?.contains("1.35") == true)
        XCTAssertEqual(plan.environment["MTL_HUD_ENABLED"], "1")
    }

    func testAppleSiliconTelemetrySamplerReturnsBoundedRealMetrics() {
        let sampler = AppleSiliconTelemetrySampler()
        let snap = sampler.sample(includeWineProcessScan: false)
        XCTAssertGreaterThanOrEqual(snap.gpuPercent, 0.0)
        XCTAssertLessThanOrEqual(snap.gpuPercent, 100.0)
        XCTAssertGreaterThan(snap.memoryTotalGB, 4.0)
        XCTAssertGreaterThan(snap.metalWorkingSetMaxGB, 1.0)
    }

    // MARK: - 23. Pre-Install Playability Engine (5 Optimization Loops)

    func testPlayabilityEngineFiveOptimizationLoopsAcrossMacTiersAndAntiCheat() {
        let m4Base16 = MacHardwareSpec.presetM4Base16GB(availableStorageGB: 140)
        let m1Base8 = MacHardwareSpec.presetM1Base8GB(availableStorageGB: 60)
        let m4Max64 = MacHardwareSpec.presetM4Max64GB(availableStorageGB: 512)
        let lowDiskM4 = MacHardwareSpec.presetM4Base16GB(availableStorageGB: 12)

        // Loop 2: Kernel Anti-Cheat hard-blocks BEFORE wasting 75 GB download
        let apexProfile = GameHardwareRequirementProfile(
            appID: "1172470", title: "Apex Legends",
            graphicsAPI: .dx11, antiCheat: .kernelEAC,
            installSizeGB: 75.0, estimatedWorkingSetGB: 8.0,
            gpuComputeDemand1080p60: 0.85, bandwidthDemand1080p60GBs: 95.0
        )
        let apexReport = PlayabilityEngine.evaluate(profile: apexProfile, hardware: m4Max64)
        XCTAssertEqual(apexReport.verdict, .unsupported)
        XCTAssertEqual(apexReport.primaryBottleneck, .antiCheat)
        XCTAssertFalse(apexReport.verdict.isInstallRecommended)

        // Loop 1 & 4: Native Metal & M4 Base vs M4 Max scaling
        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        let itTakesTwo = games[0] // 1426210
        let cyberpunk = games[8]  // 1091500
        let ittM4 = PlayabilityEngine.evaluate(game: itTakesTwo, hardware: m4Base16)
        XCTAssertEqual(ittM4.verdict, .runsGreat)
        XCTAssertGreaterThanOrEqual(ittM4.predictedAvgFPS, 58)
        XCTAssertEqual(ittM4.recommendedBackend, "DXMT + MSync")

        // Loop 3: Low storage gate catches insufficient disk before install
        let ittLowDisk = PlayabilityEngine.evaluate(game: itTakesTwo, hardware: lowDiskM4)
        XCTAssertEqual(ittLowDisk.verdict, .lowStorage)
        XCTAssertEqual(ittLowDisk.primaryBottleneck, .storage)

        // Loop 3: 8 GB UMA pressure warns on heavy DX12 Cyberpunk while 64 GB M4 Max runs great
        let cpM1 = PlayabilityEngine.evaluate(game: cyberpunk, hardware: m1Base8)
        let cpMax = PlayabilityEngine.evaluate(game: cyberpunk, hardware: m4Max64)
        XCTAssertLessThan(cpM1.predictedAvgFPS, cpMax.predictedAvgFPS)
        XCTAssertEqual(cpMax.verdict, .runsGreat)
        XCTAssertEqual(ittM4.verdict.displayBadgeTitle, "Optimal")
        XCTAssertEqual(ittM4.primaryActionTitle, "Install with Preset")
        XCTAssertEqual(apexReport.primaryActionTitle, "Not Supported")
        XCTAssertTrue(ittLowDisk.primaryActionTitle.hasPrefix("Free "))

        // Recorded Original Benchmark: populates only after real gameplay and persists cleanly
        let sampleBench = RecordedGameBenchmark.sampleRecorded(for: itTakesTwo, report: ittM4, hardware: m4Base16)
        XCTAssertNotNil(sampleBench)
        XCTAssertEqual(sampleBench?.delta(vsExpected: ittM4.predictedAvgFPS), 4)
        XCTAssertEqual(sampleBench?.deltaLabel(vsExpected: ittM4.predictedAvgFPS), "+4 vs Expected")
        XCTAssertEqual(sampleBench?.stutterLabel, "0 hitches")
        XCTAssertEqual(sampleBench?.sessionDurationLabel, "42m recorded")
        XCTAssertNil(RecordedGameBenchmark.sampleRecorded(for: games[0], report: apexReport, hardware: m4Max64))

        let tempBenchURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("steametal_bench_test_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempBenchURL) }
        let store = RecordedBenchmarkStore(storageURL: tempBenchURL)
        XCTAssertNil(store.benchmark(for: itTakesTwo.id))
        if let sampleBench {
            store.save(sampleBench)
            let reloaded = RecordedBenchmarkStore(storageURL: tempBenchURL)
            XCTAssertEqual(reloaded.benchmark(for: itTakesTwo.id)?.averageFPS, sampleBench.averageFPS)
            reloaded.clear(for: itTakesTwo.id)
            XCTAssertNil(reloaded.benchmark(for: itTakesTwo.id))
        }

        // Fixed locked sheet geometry (zero jump across Expected and Benchmark)
        XCTAssertEqual(PlayabilityReportSheetView.windowWidth, 680)
        XCTAssertEqual(PlayabilityReportSheetView.windowHeight, 446)
    }

    // MARK: - 24. Background Auto-Update Checker (SemVer, ETag 304, Offline Silence, SHA-256)

    private struct MockUpdateTransport: UpdateHTTPTransport {
        let handler: @Sendable (URL, String?) throws -> UpdateHTTPResponse
        func fetchLatestRelease(url: URL, etag: String?) async throws -> UpdateHTTPResponse {
            try handler(url, etag)
        }
    }

    @MainActor
    func testAutoUpdateCheckerSemVerETagCachingSHA256AndOfflineSilence() async {
        XCTAssertTrue(SteaMetalVersion(parsing: "v0.4.0")! < SteaMetalVersion(parsing: "v0.5.0")!)
        XCTAssertTrue(SteaMetalVersion(parsing: "0.5.0-beta.1")! < SteaMetalVersion(parsing: "0.5.0")!)

        let samplePayload = Data("steametal-release-binary".utf8)
        let validSHA = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        XCTAssertTrue(AutoUpdateChecker.verifySHA256(data: Data(), expectedHex: validSHA))
        XCTAssertFalse(AutoUpdateChecker.verifySHA256(data: samplePayload, expectedHex: validSHA))

        let releaseJSON = """
        {
          "tag_name": "v0.5.0",
          "name": "SteaMetal 0.5.0",
          "html_url": "https://github.com/anandakrishnone/steametal/releases/tag/v0.5.0",
          "body": "Native Swift engine.\\nSHA256: \(validSHA)"
        }
        """.data(using: .utf8)!

        let checker = AutoUpdateChecker(
            currentVersion: SteaMetalVersion(major: 0, minor: 4, patch: 0),
            transport: MockUpdateTransport { _, etag in
                if etag == "\"etag-v050\"" {
                    return UpdateHTTPResponse(statusCode: 304, etag: "\"etag-v050\"", body: Data())
                }
                return UpdateHTTPResponse(statusCode: 200, etag: "\"etag-v050\"", body: releaseJSON)
            }
        )

        let first = await checker.checkNow(silentIfOffline: true)
        if case .updateAvailable(let info) = first {
            XCTAssertEqual(info.version, SteaMetalVersion(major: 0, minor: 5, patch: 0))
            XCTAssertEqual(info.expectedSHA256, validSHA)
        } else {
            XCTFail("Expected updateAvailable, got \(first)")
        }

        // Second check sends cached If-None-Match ETag and hits 304 Not Modified
        let second = await checker.checkNow(silentIfOffline: true)
        if case .upToDate = second {
            XCTAssertEqual(checker.cachedETag, "\"etag-v050\"")
        } else {
            XCTFail("Expected 304 upToDate, got \(second)")
        }

        // Offline failure stays silent during startup background checks
        let offlineChecker = AutoUpdateChecker(
            transport: MockUpdateTransport { _, _ in throw URLError(.notConnectedToInternet) }
        )
        let off = await offlineChecker.checkNow(silentIfOffline: true)
        if case .offlineSilent = off {
            XCTAssertNotNil(offlineChecker.lastCheckedAt)
        } else {
            XCTFail("Expected offlineSilent, got \(off)")
        }
    }

    // MARK: - 25. Full Controller Navigation Layer, Live Circularity Math & Splash Choreography

    @MainActor
    func testControllerNavigationCircularityMathAndSplashChoreographyPhases() {
        // 36-sector circularity analyzer accuracy on unit circle vs square gate
        var perfect = CircularityAnalyzer()
        for i in 0..<36 {
            let theta = (Double(i) / 36.0) * 2.0 * .pi
            perfect.record(StickAxisVector(x: cos(theta), y: sin(theta)))
        }
        XCTAssertEqual(perfect.coveredSectors, 36)
        XCTAssertLessThan(perfect.averageErrorPercent, 0.05)

        let realistic = CircularityAnalyzer.sampleRealisticTrace()
        XCTAssertEqual(realistic.coveredSectors, 36)
        XCTAssertGreaterThan(realistic.averageErrorPercent, 1.0)
        XCTAssertLessThan(realistic.averageErrorPercent, 12.0)

        // Full Gamepad Navigation controls tabs, carousel, drawer, and tester window
        let hub = ControllerHubModel(initialDevices: ConnectedControllerDevice.samplePreviewDevices())
        let model = AppFlowModel(
            games: GameLibraryCatalog.defaultGames(resolveLocalArt: false),
            initialBeat: .home,
            controllerHub: hub
        )
        XCTAssertEqual(model.activeTab, .library)
        XCTAssertEqual(model.activeGameIndex, 0)

        hub.dispatchNav(.moveRight)
        XCTAssertEqual(model.activeGameIndex, 1)
        hub.dispatchNav(.nextTab)
        XCTAssertEqual(model.activeTab, .performance)
        hub.dispatchNav(.nextTab)
        XCTAssertEqual(model.activeTab, .system)
        hub.dispatchNav(.previousTab)
        hub.dispatchNav(.previousTab)
        XCTAssertEqual(model.activeTab, .library)

        hub.dispatchNav(.controllers)
        XCTAssertTrue(model.isControllersPanelOpen)
        hub.dispatchNav(.confirm)
        XCTAssertTrue(hub.isTesterWindowOpen)
        hub.closeConfigureTester()
        hub.dispatchNav(.back)
        XCTAssertFalse(model.isControllersPanelOpen)

        // Locked 02 Crank Unfold choreography: Steam crank settles first (0.28) BEFORE titanium M wings unfold from both hubs (0.56 -> 1.0)
        let phase1 = SplashChoreographyFrame.evaluate(progress: 0.28)
        let phase2 = SplashChoreographyFrame.evaluate(progress: 0.56)
        let phase3 = SplashChoreographyFrame.evaluate(progress: 1.0)
        XCTAssertGreaterThan(phase1.crankOpacity, 0.9)
        XCTAssertEqual(phase1.unfoldProgress, 0.0, accuracy: 1e-6)
        XCTAssertEqual(phase1.leftSweepDegrees, 0.0, accuracy: 1e-6)
        XCTAssertEqual(phase1.rightSweepDegrees, 0.0, accuracy: 1e-6)
        XCTAssertGreaterThan(phase2.unfoldProgress, 0.35)
        XCTAssertGreaterThan(phase2.leftSweepDegrees, 60.0)
        XCTAssertGreaterThan(phase2.rightSweepDegrees, 75.0)
        XCTAssertEqual(phase3.crankRotationDegrees, 0.0, accuracy: 1e-6)
        XCTAssertEqual(phase3.leftSweepDegrees, 184.0, accuracy: 1e-6)
        XCTAssertEqual(phase3.rightSweepDegrees, 214.0, accuracy: 1e-6)
        XCTAssertEqual(phase3.ringTrim, 1.0, accuracy: 1e-6)
        XCTAssertEqual(phase3.wordmarkOpacity, 1.0, accuracy: 1e-6)
    }

    // MARK: - 26. Locked Controller Tester CAD Geometry & Dual Precision Tune Engine

    @MainActor
    func testLockedDualAngleCADGeometryAndDualPrecisionTuningState() {
        // 1. All 4 locked controller CAD paths parse to non-empty, accurately proportioned geometry
        let xboxBounds = ControllerCADGeometry.xboxShell.boundingRect
        XCTAssertGreaterThan(xboxBounds.width, 780)
        XCTAssertGreaterThan(xboxBounds.height, 520)
        XCTAssertEqual(xboxBounds.width / xboxBounds.height, 1.47, accuracy: 0.08)

        let ds5Bounds = ControllerCADGeometry.ds5LeftHat.boundingRect.union(ControllerCADGeometry.ds5RightHat.boundingRect)
        XCTAssertGreaterThan(ds5Bounds.width, 950)
        XCTAssertGreaterThan(ds5Bounds.height, 680)

        let ds4Bounds = ControllerCADGeometry.ds4Shell.boundingRect
        XCTAssertGreaterThan(ds4Bounds.width, 520)
        XCTAssertEqual(ds4Bounds.width / ds4Bounds.height, 1.65, accuracy: 0.12)

        let swBounds = ControllerCADGeometry.swProShell.boundingRect
        XCTAssertGreaterThan(swBounds.width, 800)
        XCTAssertEqual(swBounds.width / swBounds.height, 1.56, accuracy: 0.08)

        // 2. Hardware-accurate motor tables (4 motors on Xbox/DualSense, 2 motors on DS4/Switch Pro)
        XCTAssertEqual(HardwareControllerKind.xbox.tuneMotors.count, 4)
        XCTAssertEqual(HardwareControllerKind.dualsense.tuneMotors.count, 4)
        XCTAssertEqual(HardwareControllerKind.ds4.tuneMotors.count, 2)
        XCTAssertEqual(HardwareControllerKind.switchPro.tuneMotors.count, 2)
        XCTAssertEqual(HardwareControllerKind.dualsense.tuneMotors[2].title, "L2 Trigger")
        XCTAssertEqual(HardwareControllerKind.switchPro.tuneMotors[0].subtitle, "HD Rumble")

        // 3. StickResponseCurve deadzone clamping & shaping order (Snappy > Linear > Balanced at mid tilt)
        let dz = 0.10
        XCTAssertEqual(StickResponseCurve.linear.evaluate(input: 0.05, deadzoneFraction: dz), 0.0, accuracy: 1e-6)
        XCTAssertEqual(StickResponseCurve.balanced.evaluate(input: 0.10, deadzoneFraction: dz), 0.0, accuracy: 1e-6)
        XCTAssertEqual(StickResponseCurve.snappy.evaluate(input: 1.0, deadzoneFraction: dz), 1.0, accuracy: 1e-6)
        let midBal = StickResponseCurve.balanced.evaluate(input: 0.55, deadzoneFraction: dz)
        let midLin = StickResponseCurve.linear.evaluate(input: 0.55, deadzoneFraction: dz)
        let midSnp = StickResponseCurve.snappy.evaluate(input: 0.55, deadzoneFraction: dz)
        XCTAssertLessThan(midBal, midLin)
        XCTAssertLessThan(midLin, midSnp)

        // 4. ControllerHubModel tuning updates & Reset Defaults restoration
        let hub = ControllerHubModel(initialDevices: ConnectedControllerDevice.samplePreviewDevices())
        guard let xboxID = hub.devices.first?.id else {
            XCTFail("Expected Xbox preview device")
            return
        }
        hub.updateDeadzone(for: xboxID, percent: 18)
        hub.updateResponseCurve(for: xboxID, curve: .snappy)
        hub.updateVibrationIntensity(for: xboxID, percent: 45)
        hub.updatePromptStyle(for: xboxID, style: .nintendo)
        XCTAssertEqual(hub.devices[0].deadzonePercent, 18)
        XCTAssertEqual(hub.devices[0].responseCurve, .snappy)
        XCTAssertEqual(hub.devices[0].vibrationIntensity, 45)
        XCTAssertEqual(hub.devices[0].promptStyle, .nintendo)

        hub.resetTuningDefaults(for: xboxID)
        XCTAssertEqual(hub.devices[0].deadzonePercent, 8)
        XCTAssertEqual(hub.devices[0].responseCurve, .balanced)
        XCTAssertEqual(hub.devices[0].vibrationIntensity, 80)
        XCTAssertEqual(hub.devices[0].promptStyle, .auto)
        XCTAssertTrue(hub.devices[0].vibrationEnabled)
    }

    // MARK: - 27. Locked Pure Floating Performance & Logs Tab

    func testPerformanceSubTabsAndZeroEmDashHygiene() throws {
        XCTAssertEqual(PerformanceSubTab.allCases, [.live, .background, .logs])
        XCTAssertEqual(PerformanceSubTab.allCases.map(\.rawValue), ["Live", "Background", "Logs"])

        // Verify zero em dashes across touched Performance & Logs Swift files using portable #filePath resolution
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let relativePaths = [
            "Sources/SteaMetalCore/PerformanceStageView.swift",
            "Sources/SteaMetalCore/HomeStageView.swift",
            "Sources/SteaMetalSnapshots/main.swift"
        ]
        for rel in relativePaths {
            let fileURL = packageRoot.appendingPathComponent(rel)
            let contents = try String(contentsOf: fileURL, encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    // MARK: - 28. Locked Console Mode (`Cinema Shelf` + `[M]enu` 03 Split Header + Real Open-Source SVGs)

    @MainActor
    func testBundledOpenSourceGamepadSVGsLoadForAll24AssetsAndColorRules() {
        XCTAssertEqual(GamepadPromptGlyph.allCases.count, 8)
        let styles: [ControllerPromptStyle] = [.xbox, .playstation, .nintendo]

        var loadedCount = 0
        for style in styles {
            for glyph in GamepadPromptGlyph.allCases {
                let url = GamepadGlyphPack.resourceURL(glyph: glyph, style: style)
                XCTAssertNotNil(url, "Missing bundled SVG resource for \(style.rawValue) \(glyph.rawValue)")

                let image = GamepadGlyphCache.shared.image(glyph: glyph, style: style)
                XCTAssertNotNil(image, "NSImage failed to decode bundled SVG for \(style.rawValue) \(glyph.rawValue)")
                if let image {
                    XCTAssertGreaterThan(image.size.width, 0)
                    XCTAssertGreaterThan(image.size.height, 0)

                    // All 24 bundled glyphs (Tabler PS5 Outline, Kenney Outline, Simple Icons) are monochrome templates
                    XCTAssertFalse(GamepadGlyphPack.preservesOriginalColor(glyph: glyph, style: style))
                    XCTAssertTrue(image.isTemplate)
                    loadedCount += 1
                }
            }
        }
        XCTAssertEqual(loadedCount, 24)

        // Optical frame proportions match the locked Console Mode specification (1.12x Tabler PS5 Outline)
        let psCross = GamepadGlyphPack.opticalSize(glyph: .a, style: .playstation, baseSize: 20)
        XCTAssertEqual(psCross.width, 22, accuracy: 0.5)
        XCTAssertEqual(psCross.height, 22, accuracy: 0.5)

        let psHome = GamepadGlyphPack.opticalSize(glyph: .home, style: .playstation, baseSize: 20)
        XCTAssertEqual(psHome.width, 21, accuracy: 0.5)
        XCTAssertEqual(psHome.height, 18, accuracy: 0.5)

        let xboxBumper = GamepadGlyphPack.opticalSize(glyph: .lb, style: .xbox, baseSize: 20)
        XCTAssertEqual(xboxBumper.width, 30, accuracy: 0.5)
        XCTAssertEqual(xboxBumper.height, 30, accuracy: 0.5)

        let xboxFace = GamepadGlyphPack.opticalSize(glyph: .a, style: .xbox, baseSize: 20)
        XCTAssertEqual(xboxFace.width, 26, accuracy: 0.5)
        XCTAssertEqual(xboxFace.height, 26, accuracy: 0.5)
    }

    @MainActor
    func testConsoleModeEntryExitMenuWrappingLastPlayedCopyAndZeroEmDashHygiene() throws {
        // 1. Standalone M-piston glyph geometry for `[M]enu` fits cleanly inside viewBox (16, 20, 88, 80)
        let leftRect = BrandIconGeometry.glyphLeftPillarPath().boundingRect
        let rightRect = BrandIconGeometry.glyphRightPillarPath().boundingRect
        XCTAssertGreaterThan(leftRect.width, 20)
        XCTAssertGreaterThan(rightRect.width, 20)
        XCTAssertGreaterThanOrEqual(leftRect.minX, 16)
        XCTAssertLessThanOrEqual(rightRect.maxX, 104)

        // 2. Cinema Shelf last-played subtitle is strictly clean recency with zero telemetry/FPS/preset clutter
        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        let forbiddenClutter = ["OPTIMAL", "FPS", "DXMT", "MSync", "1080p", "1440p", "·"]
        for game in games {
            let label = game.consoleLastPlayedLabel
            XCTAssertFalse(label.isEmpty)
            for token in forbiddenClutter {
                XCTAssertFalse(label.localizedCaseInsensitiveContains(token), "\(label) must not contain \(token)")
            }
        }
        XCTAssertEqual(games[0].consoleLastPlayedLabel, "Last played 2h ago")
        XCTAssertEqual(games[8].consoleLastPlayedLabel, "Not played yet")

        // 3. Pure ConsoleModeState state machine: 4-row focus wrap, Performance HUD, Frame Limit, Volume clamping
        var state = ConsoleModeState()
        XCTAssertFalse(state.isActive)
        state.toggleConsoleMode()
        XCTAssertTrue(state.isActive)

        state.switchTab(delta: 1)
        XCTAssertEqual(state.activeTab, .performance)
        state.switchTab(delta: 1)
        XCTAssertEqual(state.activeTab, .system)
        state.switchTab(delta: 1)
        XCTAssertEqual(state.activeTab, .library)
        state.switchTab(delta: -1)
        XCTAssertEqual(state.activeTab, .system)
        state.switchTab(delta: 1)
        XCTAssertEqual(state.activeTab, .library)

        state.isMenuOpen = true
        XCTAssertEqual(state.focusedRow, .controller)
        state.moveMenuFocus(delta: 1)
        XCTAssertEqual(state.focusedRow, .performanceHUD)
        state.moveMenuFocus(delta: 1)
        XCTAssertEqual(state.focusedRow, .frameLimit)
        state.moveMenuFocus(delta: 1)
        XCTAssertEqual(state.focusedRow, .volume)
        state.moveMenuFocus(delta: 1)
        XCTAssertEqual(state.focusedRow, .controller)
        state.moveMenuFocus(delta: -1)
        XCTAssertEqual(state.focusedRow, .volume)

        // Volume stepping & 0...100 clamping
        state.volumePercent = 95
        state.stepFocusedMenuSetting(delta: 1)
        XCTAssertEqual(state.volumePercent, 100)
        state.volumePercent = 5
        state.stepFocusedMenuSetting(delta: -1)
        XCTAssertEqual(state.volumePercent, 0)

        // Frame Limit cycling (60 FPS -> 120 FPS -> Uncapped -> 60 FPS)
        state.menuFocusIndex = ConsoleMenuRow.frameLimit.rawValue
        XCTAssertEqual(state.frameLimit, .fps60)
        state.stepFocusedMenuSetting(delta: 1)
        XCTAssertEqual(state.frameLimit, .fps120)
        state.stepFocusedMenuSetting(delta: 1)
        XCTAssertEqual(state.frameLimit, .uncapped)
        state.stepFocusedMenuSetting(delta: 1)
        XCTAssertEqual(state.frameLimit, .fps60)

        // Performance HUD toggle
        state.menuFocusIndex = ConsoleMenuRow.performanceHUD.rawValue
        XCTAssertTrue(state.isPerformanceHUDEnabled)
        XCTAssertEqual(state.activateFocusedMenuRow(), .updatedSetting)
        XCTAssertFalse(state.isPerformanceHUDEnabled)

        // Row 0 activates Controller Tester & Tune and closes [M]enu
        state.menuFocusIndex = ConsoleMenuRow.controller.rawValue
        XCTAssertEqual(state.activateFocusedMenuRow(), .openControllerTune)
        XCTAssertFalse(state.isMenuOpen)

        // 4. End-to-end AppFlowModel + physical Guide/PS/Home frame ingestion + Console navigation
        let dualSense = ConnectedControllerDevice(
            id: "test-ds5",
            kind: .dualsense,
            name: "DualSense",
            connection: .bluetooth,
            batteryPercent: 84
        )
        let hub = ControllerHubModel(initialDevices: [dualSense])
        let model = AppFlowModel(games: games, initialBeat: .home, controllerHub: hub)
        XCTAssertFalse(model.consoleMode.isActive)

        // Physical Guide/PS/Home press enters Console Mode
        hub.ingestLiveFrame(
            deviceID: dualSense.id,
            timestampNs: 1_000_000,
            pressed: [.home],
            leftStick: StickAxisVector(x: 0, y: 0),
            rightStick: StickAxisVector(x: 0, y: 0),
            leftTrigger: 0,
            rightTrigger: 0
        )
        XCTAssertTrue(model.consoleMode.isActive)

        // Release Home button before next press
        hub.ingestLiveFrame(
            deviceID: dualSense.id,
            timestampNs: 16_000_000,
            pressed: [],
            leftStick: StickAxisVector(x: 0, y: 0),
            rightStick: StickAxisVector(x: 0, y: 0),
            leftTrigger: 0,
            rightTrigger: 0
        )

        // Browse Cinema Shelf right, switch tab to Performance and back, open [M]enu via Y (.controllers)
        hub.dispatchNav(.moveRight)
        XCTAssertEqual(model.activeGameIndex, 1)
        hub.dispatchNav(.nextTab)
        XCTAssertEqual(model.consoleMode.activeTab, .performance)
        hub.dispatchNav(.previousTab)
        XCTAssertEqual(model.consoleMode.activeTab, .library)

        hub.dispatchNav(.controllers)
        XCTAssertTrue(model.consoleMode.isMenuOpen)
        XCTAssertEqual(model.consoleMode.focusedRow, .controller)

        // Move down to Row 1 (Performance HUD), toggle Off via A (.confirm), return to Row 0, open Controller Tune
        hub.dispatchNav(.moveDown)
        XCTAssertEqual(model.consoleMode.focusedRow, .performanceHUD)
        hub.dispatchNav(.confirm)
        XCTAssertFalse(model.consoleMode.isPerformanceHUDEnabled)

        hub.dispatchNav(.moveUp)
        XCTAssertEqual(model.consoleMode.focusedRow, .controller)
        hub.dispatchNav(.confirm)
        XCTAssertFalse(model.consoleMode.isMenuOpen)
        XCTAssertTrue(hub.isTesterWindowOpen)
        hub.closeConfigureTester()

        // Press Guide/PS/Home again to exit Console Mode cleanly
        hub.dispatchNav(.toggleConsoleMode)
        XCTAssertFalse(model.consoleMode.isActive)
        XCTAssertFalse(model.consoleMode.isMenuOpen)

        // 5. Verify zero em dashes across all Console Mode files and THIRD_PARTY_LICENSES.md
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let repoRoot = packageRoot
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        let packageFiles = [
            "Package.swift",
            "Sources/SteaMetalCore/GamepadGlyphView.swift",
            "Sources/SteaMetalCore/ConsoleModeView.swift",
            "Sources/SteaMetalCore/BrandIconView.swift",
            "Sources/SteaMetalCore/GameLibraryItem.swift",
            "Sources/SteaMetalCore/HomeHeaderView.swift",
            "Sources/SteaMetalCore/HomeStageView.swift",
            "Sources/SteaMetalCore/RootFlowView.swift",
            "Sources/SteaMetalCore/ControllerNavigationEngine.swift",
            "Sources/SteaMetalApp/SteaMetalApp.swift"
        ]
        for rel in packageFiles {
            let contents = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
        let licenses = try String(contentsOf: repoRoot.appendingPathComponent("THIRD_PARTY_LICENSES.md"), encoding: .utf8)
        XCTAssertFalse(licenses.contains("\u{2014}"), "THIRD_PARTY_LICENSES.md must not contain em dashes")
    }

    // MARK: - 29. Console Mode Performance (`Pure Floating`), System (`Editorial About`), MacHardwareArtwork & Zero Disturbance

    @MainActor
    func testConsolePerformanceSubTabSwitchingAndZeroCopyLogsRule() throws {
        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        let dualSense = ConnectedControllerDevice(
            id: "test-ds5-perf",
            kind: .dualsense,
            name: "DualSense",
            connection: .bluetooth,
            batteryPercent: 84
        )
        let hub = ControllerHubModel(initialDevices: [dualSense])
        let model = AppFlowModel(games: games, initialBeat: .home, controllerHub: hub)

        model.enterConsoleMode()
        XCTAssertTrue(model.consoleMode.isActive)
        XCTAssertEqual(model.consoleMode.activeTab, .library)

        // RB switches to Performance tab, starting on Live sub-pane
        hub.dispatchNav(.nextTab)
        XCTAssertEqual(model.consoleMode.activeTab, .performance)
        XCTAssertEqual(model.consoleMode.performanceSubTab, .live)

        // D-pad Right / Left cycles Live -> Background -> Logs -> Live -> Logs cleanly
        hub.dispatchNav(.moveRight)
        XCTAssertEqual(model.consoleMode.performanceSubTab, .background)
        hub.dispatchNav(.moveRight)
        XCTAssertEqual(model.consoleMode.performanceSubTab, .logs)
        hub.dispatchNav(.moveRight)
        XCTAssertEqual(model.consoleMode.performanceSubTab, .live)
        hub.dispatchNav(.moveLeft)
        XCTAssertEqual(model.consoleMode.performanceSubTab, .logs)

        // Back (B/Circle) resets Logs -> Live first, then Live -> Library
        hub.dispatchNav(.back)
        XCTAssertEqual(model.consoleMode.activeTab, .performance)
        XCTAssertEqual(model.consoleMode.performanceSubTab, .live)
        hub.dispatchNav(.back)
        XCTAssertEqual(model.consoleMode.activeTab, .library)

        // Locked Rule: ZERO "Copy Logs" button, hint, or shortcut anywhere in ConsoleModeView.swift
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let consoleSource = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/SteaMetalCore/ConsoleModeView.swift"),
            encoding: .utf8
        )
        XCTAssertFalse(consoleSource.localizedCaseInsensitiveContains("Copy Logs"))
    }

    @MainActor
    func testConsoleSystemEditorialAboutNavigationSilentUpdatesAndZeroDisturbanceGuard() async throws {
        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        let dualSense = ConnectedControllerDevice(
            id: "test-ds5-sys",
            kind: .dualsense,
            name: "DualSense",
            connection: .bluetooth,
            batteryPercent: 84
        )
        let hub = ControllerHubModel(initialDevices: [dualSense])
        let center = PopupToastCenter(autoScheduleTimers: false)
        let upToDateChecker = AutoUpdateChecker(
            currentVersion: SteaMetalVersion(major: 0, minor: 4, patch: 0),
            transport: MockUpdateTransport { _, _ in
                UpdateHTTPResponse(statusCode: 304, etag: "\"v040\"", body: Data())
            }
        )
        let model = AppFlowModel(
            games: games,
            toastCenter: center,
            initialBeat: .home,
            updateChecker: upToDateChecker,
            controllerHub: hub
        )

        // Desktop mode permits non-console notifications; Console Mode suppresses ALL interrupting desktop popups
        XCTAssertTrue(model.canInterruptWithDesktopNotifications)
        model.enterConsoleMode()
        XCTAssertFalse(model.canInterruptWithDesktopNotifications)
        XCTAssertFalse(ConsoleWindowManager.shared.isInteractiveDesktopProcess)

        // Background update discovery during Console Mode updates System -> Updates silently with ZERO Desktop popups
        let release = ReleaseUpdateInfo(
            version: SteaMetalVersion(major: 0, minor: 4, patch: 1),
            tagName: "v0.4.1",
            title: "SteaMetal 0.4.1",
            releaseNotes: "Silent update.",
            downloadURL: URL(string: "https://github.com/anandakrishnone/steametal/releases/tag/v0.4.1")!
        )
        model.handleBackgroundUpdateDiscovered(release)
        XCTAssertTrue(center.items.isEmpty, "Console Mode must never pop Desktop toast overlays")
        XCTAssertEqual(model.consoleMode.systemUpdateStage, .available(version: "0.4.1"))
        XCTAssertEqual(model.consoleMode.systemUpdateStage.valueLabel, "Install & Restart")
        XCTAssertEqual(model.consoleMode.systemUpdateStage.valueTone, .blue)

        // Switch to System tab (Library -> Performance -> System)
        hub.dispatchNav(.previousTab)
        XCTAssertEqual(model.consoleMode.activeTab, .system)
        XCTAssertEqual(model.consoleMode.focusedSystemRow, .steamAccount)

        // Move down to Updates row and activate while available: available -> installing -> installed silently
        hub.dispatchNav(.moveDown)
        XCTAssertEqual(model.consoleMode.focusedSystemRow, .updates)
        model.activateConsoleSystemRow(.updates, silentDelayMs: 25)
        XCTAssertEqual(model.consoleMode.systemUpdateStage, .installing(version: "0.4.1"))
        XCTAssertEqual(model.consoleMode.systemUpdateStage.valueLabel, "Installing...")
        try? await Task.sleep(for: .milliseconds(70))
        XCTAssertEqual(model.consoleMode.systemUpdateStage, .installed(version: "0.4.1"))
        XCTAssertEqual(model.consoleMode.systemUpdateStage.valueLabel, "Ready")
        XCTAssertEqual(model.consoleMode.systemUpdateStage.valueTone, .ok)

        // Reset to current and verify silent check: current -> checking -> current
        model.consoleMode.systemUpdateStage = .current
        model.activateConsoleSystemRow(.updates, silentDelayMs: 10)
        XCTAssertEqual(model.consoleMode.systemUpdateStage, .checking)
        XCTAssertEqual(model.consoleMode.systemUpdateStage.valueLabel, "Checking...")
        try? await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(model.consoleMode.systemUpdateStage, .current)
        XCTAssertEqual(model.consoleMode.systemUpdateStage.valueLabel, "Up to date")

        // D-pad Up/Down navigation wraps cleanly across all 5 rows (steamAccount -> updates -> gpuGuard -> graphicsEngine -> shaderCache -> steamAccount)
        hub.dispatchNav(.moveDown)
        XCTAssertEqual(model.consoleMode.focusedSystemRow, .gpuGuard)
        XCTAssertTrue(model.isGpuGuardEnabled)
        hub.dispatchNav(.moveRight)
        XCTAssertFalse(model.isGpuGuardEnabled)
        hub.dispatchNav(.confirm)
        XCTAssertTrue(model.isGpuGuardEnabled)

        hub.dispatchNav(.moveDown)
        XCTAssertEqual(model.consoleMode.focusedSystemRow, .graphicsEngine)
        XCTAssertEqual(model.consoleMode.graphicsEngine, .autoMetal)
        hub.dispatchNav(.moveRight)
        XCTAssertEqual(model.consoleMode.graphicsEngine, .d3dMetal4)
        hub.dispatchNav(.confirm)
        XCTAssertEqual(model.consoleMode.graphicsEngine, .dxmt)
        hub.dispatchNav(.moveLeft)
        XCTAssertEqual(model.consoleMode.graphicsEngine, .d3dMetal4)

        hub.dispatchNav(.moveDown)
        XCTAssertEqual(model.consoleMode.focusedSystemRow, .shaderCache)
        XCTAssertEqual(model.consoleMode.displayShaderCacheLabel, "2.4 GB")
        hub.dispatchNav(.confirm)
        XCTAssertTrue(model.consoleMode.shaderCacheCleared)
        XCTAssertEqual(model.consoleMode.displayShaderCacheLabel, "Clean")

        hub.dispatchNav(.moveDown)
        XCTAssertEqual(model.consoleMode.focusedSystemRow, .steamAccount)
        hub.dispatchNav(.moveUp)
        XCTAssertEqual(model.consoleMode.focusedSystemRow, .shaderCache)

        // Back returns cleanly from System to Library
        hub.dispatchNav(.back)
        XCTAssertEqual(model.consoleMode.activeTab, .library)

        // Exiting Console Mode restores Desktop notification eligibility
        model.exitConsoleMode()
        XCTAssertTrue(model.canInterruptWithDesktopNotifications)
        model.handleBackgroundUpdateDiscovered(release)
        XCTAssertEqual(center.items.count, 1)
    }

    @MainActor
    func testMacHardwareArtworkPortraitCompositingIdentityAndZeroEmDashHygiene() throws {
        let m4Spec = MacHardwareSpec.presetM4Base16GB(availableStorageGB: 148)

        // 1. Dynamic MacDeviceIdentity resolves screen-bearing MacBook Pro 14" & headless Mac mini cleanly
        let mbp = MacDeviceIdentity.resolve(
            modelIdentifier: "Mac16,1",
            hardware: m4Spec,
            osVersion: OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 1)
        )
        XCTAssertEqual(mbp.displayName, "MacBook Pro 14\" (M4)")
        XCTAssertEqual(mbp.macOSDisplayVersion, "macOS Golden Gate (27.0.1)")
        XCTAssertFalse(mbp.isHeadlessDesktop)

        let mini = MacDeviceIdentity.resolve(
            modelIdentifier: "Mac16,10",
            hardware: m4Spec,
            osVersion: OperatingSystemVersion(majorVersion: 15, minorVersion: 3, patchVersion: 0)
        )
        XCTAssertEqual(mini.displayName, "Mac mini (M4)")
        XCTAssertEqual(mini.macOSDisplayVersion, "macOS Sequoia (15.3)")
        XCTAssertTrue(mini.isHeadlessDesktop)

        // 2. Real Retina hardware portraits render non-empty trimmed images for both laptop & headless desktop
        let mbpPortrait = MacHardwareArtwork.shared.portrait(forModelIdentifier: "Mac16,1", pixelSize: 512)
        XCTAssertGreaterThan(mbpPortrait.size.width, 120)
        XCTAssertGreaterThan(mbpPortrait.size.height, 80)

        let miniPortrait = MacHardwareArtwork.shared.portrait(forModelIdentifier: "Mac16,10", pixelSize: 512)
        XCTAssertGreaterThan(miniPortrait.size.width, 100)
        XCTAssertGreaterThan(miniPortrait.size.height, 50)

        // 3. Zero em dashes across all newly added & updated files
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let files = [
            "Sources/SteaMetalCore/MacHardwareArtwork.swift",
            "Sources/SteaMetalCore/ConsoleWindowManager.swift",
            "Sources/SteaMetalCore/ConsoleModeView.swift",
            "Sources/SteaMetalCore/HomeHeaderView.swift",
            "Sources/SteaMetalCore/HomeStageView.swift",
            "Sources/SteaMetalCore/RootFlowView.swift",
            "Sources/SteaMetalSnapshots/main.swift"
        ]
        for rel in files {
            let text = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(text.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    // MARK: - 30. Real Steam Protobuf Auth, RSA PKCS#1, Keychain, VDF Sync, Profiles & Benchmark CSV

    private final class MockSteamURLProtocol: URLProtocol, @unchecked Sendable {
        nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            guard let handler = Self.handler else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            do {
                let (response, data) = try handler(request)
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            } catch {
                client?.urlProtocol(self, didFailWithError: error)
            }
        }

        override func stopLoading() {}
    }

    private func makeMockSession() -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [MockSteamURLProtocol.self]
        return URLSession(configuration: cfg)
    }

    private func makeTestJWT(steamID: String, exp: TimeInterval) -> String {
        let header = Data("{\"typ\":\"JWT\",\"alg\":\"EdDSA\"}".utf8).base64EncodedString()
        let payloadJSON = "{\"sub\":\"\(steamID)\",\"exp\":\(Int(exp)),\"iss\":\"steam\"}"
        let payload = Data(payloadJSON.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "\(header).\(payload).signature"
    }

    func testSteamProtoWriterJWTPayloadAndPureSwiftRSAEncryption() throws {
        // 1. Wire bytes: field 1 string "hi" (0x0a 0x02 0x68 0x69), field 2 varint 1 (0x10 0x01), field 3 fixed64 1 (0x19 + 8 LE bytes)
        var writer = SteamProtoWriter()
        writer.writeString(field: 1, value: "hi")
        writer.writeVarint(field: 2, value: 1)
        writer.writeFixed64(field: 3, value: 1)
        let expected: [UInt8] = [0x0A, 0x02, 0x68, 0x69, 0x10, 0x01, 0x19, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]
        XCTAssertEqual(Array(writer.data), expected)

        // 2. JWT base64url middle segment decoding
        let jwt = makeTestJWT(steamID: "76561198012345678", exp: 1_900_000_000)
        let decoded = SteamJWTPayload.decode(token: jwt)
        XCTAssertEqual(decoded?.sub, "76561198012345678")
        XCTAssertEqual(decoded?.exp ?? 0, 1_900_000_000, accuracy: 1.0)
        XCTAssertEqual(decoded?.iss, "steam")

        // 3. Generate real 2048-bit RSA keypair via Security framework, extract modulus+exp hex, rebuild PKCS#1 DER, encrypt & decrypt!
        let keyAttrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeySizeInBits as String: 2048
        ]
        var err: Unmanaged<CFError>?
        let privKey = try XCTUnwrap(SecKeyCreateRandomKey(keyAttrs as CFDictionary, &err))
        let pubKey = try XCTUnwrap(SecKeyCopyPublicKey(privKey))
        let pubDER = try XCTUnwrap(SecKeyCopyExternalRepresentation(pubKey, &err) as Data?)

        // Parse RSAPublicKey DER SEQUENCE { INTEGER n, INTEGER e } to get raw hex modulus & exponent
        let (modHex, expHex) = try extractRSAModulusAndExponentHex(fromPKCS1DER: pubDER)
        let encryptedB64 = try SteamRSAEncryptor.encryptPassword("SteaMetal2026!", modulusHex: modHex, exponentHex: expHex)
        let cipherData = try XCTUnwrap(Data(base64Encoded: encryptedB64))
        let plainData = try XCTUnwrap(SecKeyCreateDecryptedData(privKey, .rsaEncryptionPKCS1, cipherData as CFData, &err) as Data?)
        XCTAssertEqual(String(data: plainData, encoding: .utf8), "SteaMetal2026!")

        // 4. Scannable CoreImage QR matrix generation produces >=25x25 square matrix
        let qrGrid = LiquidCeramicQRMatrix.generateGrid(for: "https://s.team/q/1/88231924")
        XCTAssertNotNil(qrGrid)
        if let qrGrid {
            XCTAssertGreaterThanOrEqual(qrGrid.count, 25)
            XCTAssertEqual(qrGrid.count, qrGrid[0].count)
        }
    }

    private func extractRSAModulusAndExponentHex(fromPKCS1DER der: Data) throws -> (String, String) {
        let bytes = Array(der)
        var i = 0
        func readLength() -> Int {
            let first = Int(bytes[i]); i += 1
            if first < 0x80 { return first }
            let count = first & 0x7F
            var len = 0
            for _ in 0..<count { len = (len << 8) | Int(bytes[i]); i += 1 }
            return len
        }
        XCTAssertEqual(bytes[i], 0x30); i += 1
        _ = readLength()
        XCTAssertEqual(bytes[i], 0x02); i += 1
        let modLen = readLength()
        let modBytes = bytes[i..<(i + modLen)]; i += modLen
        XCTAssertEqual(bytes[i], 0x02); i += 1
        let expLen = readLength()
        let expBytes = bytes[i..<(i + expLen)]
        let modHex = modBytes.map { String(format: "%02x", $0) }.joined()
        let expHex = expBytes.map { String(format: "%02x", $0) }.joined()
        return (modHex, expHex)
    }

    func testLiveSteamAuthServiceQRRotationCredentialsGuardAndTokenRefresh() async throws {
        // Generate real RSA key for mocked GetPasswordRSAPublicKey response
        let keyAttrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeySizeInBits as String: 2048
        ]
        var err: Unmanaged<CFError>?
        let privKey = try XCTUnwrap(SecKeyCreateRandomKey(keyAttrs as CFDictionary, &err))
        let pubKey = try XCTUnwrap(SecKeyCopyPublicKey(privKey))
        let pubDER = try XCTUnwrap(SecKeyCopyExternalRepresentation(pubKey, &err) as Data?)
        let (modHex, expHex) = try extractRSAModulusAndExponentHex(fromPKCS1DER: pubDER)

        let refreshJWT = makeTestJWT(steamID: "76561198099887766", exp: Date().timeIntervalSince1970 + 86_400)
        let accessJWT = makeTestJWT(steamID: "76561198099887766", exp: Date().timeIntervalSince1970 + 3600)
        var pollCount = 0

        MockSteamURLProtocol.handler = { req in
            let urlStr = req.url?.absoluteString ?? ""
            func okJSON(_ json: String) -> (HTTPURLResponse, Data) {
                let resp = HTTPURLResponse(
                    url: req.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: ["x-eresult": "1", "Content-Type": "application/json"]
                )!
                return (resp, Data(json.utf8))
            }

            if urlStr.contains("BeginAuthSessionViaQR") {
                return okJSON("""
                {"response":{"client_id":"9001","challenge_url":"https://s.team/q/1/9001","request_id":"AQIDBA==","interval":5.0}}
                """)
            }
            if urlStr.contains("PollAuthSessionStatus") {
                pollCount += 1
                if pollCount == 1 {
                    return okJSON("""
                    {"response":{"new_client_id":"9002","new_challenge_url":"https://s.team/q/1/9002","had_remote_interaction":true}}
                    """)
                }
                return okJSON("""
                {"response":{"refresh_token":"\(refreshJWT)","access_token":"\(accessJWT)","account_name":"player.m4"}}
                """)
            }
            if urlStr.contains("GetPasswordRSAPublicKey") {
                return okJSON("""
                {"response":{"publickey_mod":"\(modHex)","publickey_exp":"\(expHex)","timestamp":"1735000000"}}
                """)
            }
            if urlStr.contains("BeginAuthSessionViaCredentials") {
                return okJSON("""
                {"response":{"client_id":"9100","request_id":"BQYHCA==","interval":5.0,"steamid":"76561198099887766","allowed_confirmations":[{"confirmation_type":2}]}}
                """)
            }
            if urlStr.contains("UpdateAuthSessionWithSteamGuardCode") {
                return okJSON("""
                {"response":{}}
                """)
            }
            if urlStr.contains("GenerateAccessTokenForApp") {
                return okJSON("""
                {"response":{"access_token":"refreshed.jwt.token"}}
                """)
            }
            return okJSON("{\"response\":{}}")
        }
        defer { MockSteamURLProtocol.handler = nil }

        let auth = LiveSteamAuthService(session: makeMockSession())

        // 1. QR begin + rotation + completion
        let qr = try await auth.beginQRSession()
        XCTAssertEqual(qr.clientID, "9001")
        XCTAssertEqual(qr.challengeURL, "https://s.team/q/1/9001")

        let poll1 = try await auth.pollAuthSession(clientID: qr.clientID, requestID: qr.requestID)
        XCTAssertEqual(poll1, .pending(newClientID: "9002", newChallengeURL: "https://s.team/q/1/9002", hadRemoteInteraction: true))

        let poll2 = try await auth.pollAuthSession(clientID: "9002", requestID: qr.requestID)
        if case .completed(let session) = poll2 {
            XCTAssertEqual(session.steamID, "76561198099887766")
            XCTAssertEqual(session.accountName, "player.m4")
            XCTAssertEqual(session.refreshToken, refreshJWT)
        } else {
            XCTFail("Expected completed session, got \(poll2)")
        }

        // 2. Credentials -> Email Steam Guard challenge -> submit code -> refresh token
        let credResult = try await auth.signInWithCredentials(accountName: "player.m4", password: "secret")
        XCTAssertEqual(credResult.challenge?.codeType, .emailCode)
        XCTAssertEqual(credResult.challenge?.clientID, 9100)
        try await auth.submitSteamGuardCode(clientID: 9100, steamID: 76561198099887766, code: "AB12C", codeType: .emailCode)

        let fresh = try await auth.refreshAccessToken(refreshToken: refreshJWT, steamID: "76561198099887766")
        XCTAssertEqual(fresh, "refreshed.jwt.token")
    }

    func testSteamVDFParserFilteringAndLibraryMergeSorting() {
        let libVDF = """
        // Steam library folders
        "libraryfolders"
        {
            "0"
            {
                "path"      "/Volumes/GamesSSD/SteamLibrary"
                "apps"
                {
                    "1426210"   "48000000000"
                    "228980"    "320000000"
                }
            }
        }
        """
        let folders = SteamVDFParser.parseLibraryFolders(libVDF)
        XCTAssertEqual(folders.count, 1)
        XCTAssertEqual(folders[0].path.path, "/Volumes/GamesSSD/SteamLibrary")
        XCTAssertTrue(folders[0].mountedAppIDs.contains("1426210"))

        let manifestACF = """
        "AppState"
        {
            "appid"             "1426210"
            "name"              "It Takes Two"
            "StateFlags"        "4"
            "installdir"        "ItTakesTwo"
            "SizeOnDisk"        "51969104281"
            "BytesDownloaded"   "51969104281"
            "BytesToDownload"   "51969104281"
            "LastPlayed"        "1735000000"
            "LastOwner"         "76561198012345678"
        }
        """
        let fakeSteamapps = URL(fileURLWithPath: "/tmp/steamapps")
        let manifest = SteamVDFParser.parseAppManifest(manifestACF, steamappsURL: fakeSteamapps)
        XCTAssertEqual(manifest?.appID, "1426210")
        XCTAssertEqual(manifest?.name, "It Takes Two")
        XCTAssertTrue(manifest?.isFullyInstalled == true)
        XCTAssertEqual(manifest?.downloadProgress ?? 0, 1.0, accuracy: 1e-6)

        let loginVDF = """
        "users"
        {
            "76561198011111111"
            {
                "AccountName"   "older_user"
                "PersonaName"   "Older"
                "MostRecent"    "0"
                "Timestamp"     "1700000000"
            }
            "76561198022222222"
            {
                "AccountName"   "active_m4"
                "PersonaName"   "Active M4"
                "MostRecent"    "1"
                "Timestamp"     "1735000000"
            }
        }
        """
        let users = SteamVDFParser.parseLoginUsers(loginVDF)
        XCTAssertEqual(users.first?.accountName, "active_m4")
        XCTAssertEqual(users.first?.steamID, "76561198022222222")

        // Non-game tools & redistributables must be excluded
        XCTAssertTrue(SteamAppFilter.isNonGameTool(appID: "228980", name: "Steamworks Common Redistributables"))
        XCTAssertTrue(SteamAppFilter.isNonGameTool(appID: "1493710", name: "Proton Experimental"))
        XCTAssertFalse(SteamAppFilter.isNonGameTool(appID: "1426210", name: "It Takes Two"))

        // Merge & deterministic sort: Installed+recent > Installed alpha > Cloud+recent > Cloud alpha
        let winManifest = manifest!
        let macManifest = SteamAppManifest(
            appID: "367520", name: "Hollow Knight", stateFlags: 4,
            installDir: "Hollow Knight", sizeOnDiskBytes: 9_800_000_000,
            lastPlayedEpoch: 0, steamappsURL: fakeSteamapps
        )
        let redistManifest = SteamAppManifest(
            appID: "228980", name: "Steamworks Common Redistributables", stateFlags: 4,
            installDir: "Steamworks Shared", sizeOnDiskBytes: 300_000_000,
            steamappsURL: fakeSteamapps
        )
        let cloudGames = [
            SteamOwnedGameRecord(appID: "1091500", name: "Cyberpunk 2077", playtimeMinutes: 240, lastPlayedEpoch: 1_734_000_000),
            SteamOwnedGameRecord(appID: "504230", name: "Celeste", playtimeMinutes: 0, lastPlayedEpoch: 0)
        ]

        let merged = LiveSteamLibrarySyncService.mergeAndSort(
            windowsManifests: [winManifest, redistManifest],
            macManifests: [macManifest],
            cloudGames: cloudGames,
            hardware: .presetM4Base16GB(),
            homeDirectory: URL(fileURLWithPath: "/tmp/no_home")
        )
        XCTAssertEqual(merged.map(\.id), ["1426210", "367520", "1091500", "504230"])
        XCTAssertEqual(merged[0].installPlatform, .windowsMetal)
        XCTAssertEqual(merged[1].installPlatform, .macOSNative)
        XCTAssertEqual(merged[2].installPlatform, .cloudOnly)
    }

    func testGameProfileLoaderLauncherArgumentsUEIniAndBenchmarkCSVParsing() throws {
        // 1. Parse real repo `profiles/1426210.toml`
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let ittProfile = try XCTUnwrap(GameProfileLoader.load(
            appID: "1426210",
            profilesDirectory: repoRoot.appendingPathComponent("profiles")
        ))
        XCTAssertEqual(ittProfile.name, "It Takes Two")
        XCTAssertEqual(ittProfile.preferredBackend, .metal4)
        XCTAssertTrue(ittProfile.directLaunch)
        XCTAssertEqual(ittProfile.installDirName, "ItTakesTwo")
        XCTAssertEqual(ittProfile.exeRelPath, "Nuts/Binaries/Win64/ItTakesTwo.exe")
        XCTAssertEqual(ittProfile.launchArgs, ["-dx12"])
        XCTAssertEqual(ittProfile.ueEngineINI["r.VSync"], "0")
        XCTAssertEqual(ittProfile.env["DXMT_ENABLE_NVEXT"], "0")

        // 2. Backend resolution & direct launch `-dx12` filtering under DXMT
        let tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("steametal_launcher_test_\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempHome) }
        let paths = SteaMetalRuntimePaths.discover(homeDirectory: tempHome)
        let fakeExe = paths.sharedSteamapps.appendingPathComponent("common/ItTakesTwo/Nuts/Binaries/Win64/ItTakesTwo.exe")
        try FileManager.default.createDirectory(at: fakeExe.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("PE".utf8).write(to: fakeExe)

        let game = GameLibraryCatalog.defaultGames(resolveLocalArt: false)[0]
        let dxmtArgs = LiveGameLauncherService.buildLaunchArguments(game: game, profile: ittProfile, mode: .dxmt, paths: paths)
        XCTAssertEqual(dxmtArgs, [fakeExe.path])
        let m4Args = LiveGameLauncherService.buildLaunchArguments(game: game, profile: ittProfile, mode: .metal4, paths: paths)
        XCTAssertEqual(m4Args, [fakeExe.path, "-dx12"])

        // 3. Unreal Engine INI generation
        let prefixURL = tempHome.appendingPathComponent("prefix")
        LiveGameLauncherService.applyUnrealEngineTuning(prefixURL: prefixURL, profile: ittProfile)
        let engineINI = prefixURL.appendingPathComponent("drive_c/users/steamuser/AppData/Local/ItTakesTwo/Saved/Config/WindowsNoEditor/Engine.ini")
        let engineText = try String(contentsOf: engineINI, encoding: .utf8)
        XCTAssertTrue(engineText.contains("r.Streaming.PoolSize=2048"))
        XCTAssertTrue(engineText.contains("r.VSync=0"))

        // 4. Frametime CSV -> RecordedGameBenchmark (24-point curve) + DepotDownloader percent parser
        let csvURL = tempHome.appendingPathComponent("frames.csv")
        var csvLines = ["timestamp,frametime_ms,width,height"]
        for i in 0..<48 {
            let ms = 14.2 + sin(Double(i) * 0.3) * 0.6
            csvLines.append("\(1000 + i),\(String(format: "%.2f", ms)),1920,1080")
        }
        try csvLines.joined(separator: "\n").write(to: csvURL, atomically: true, encoding: .utf8)

        let bench = try XCTUnwrap(LiveGameLauncherService.parseFrametimeCSVToBenchmark(
            csvURL: csvURL,
            appID: "1426210",
            hardware: .presetM4Base16GB(),
            presetLabel: "1080p · D3DMetal 4",
            durationMinutes: 15
        ))
        XCTAssertEqual(bench.appID, "1426210")
        XCTAssertEqual(bench.fpsSamples.count, 24)
        XCTAssertGreaterThanOrEqual(bench.averageFPS, 65)
        XCTAssertEqual(bench.stutterCount, 0)
        XCTAssertEqual(LiveGameLauncherService.parseDepotDownloaderPercent(from: " 42.50% depot/file.pak") ?? 0, 0.425, accuracy: 1e-4)
    }

    @MainActor
    func testSessionRestoreOnSplashFinishSignOutAndMilestoneZeroEmDashHygiene() throws {
        let saved = SteamAuthSession(
            steamID: "76561198012345678",
            accountName: "player.m4",
            refreshToken: "refresh.tok",
            accessToken: "access.tok"
        )
        let store = InMemorySteamSessionStore(initialSession: saved)
        let model = AppFlowModel(
            sessionStore: store,
            games: GameLibraryCatalog.defaultGames(resolveLocalArt: false),
            initialBeat: .splash
        )

        // Splash completion restores Keychain session directly into Home
        model.handleSplashCompleted()
        XCTAssertEqual(model.beat, .home)
        XCTAssertEqual(model.signedInAccountName, "player.m4")

        // Sign out clears store and returns to Welcome
        model.signOut()
        XCTAssertNil(store.load())
        XCTAssertNil(model.signedInAccountName)
        XCTAssertEqual(model.beat, .welcome)

        // Verify zero em dashes across all milestone Swift files
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let milestoneFiles = [
            "Sources/SteaMetalCore/SteamKeychainStore.swift",
            "Sources/SteaMetalCore/SteamAuthService.swift",
            "Sources/SteaMetalCore/LiquidCeramicQRView.swift",
            "Sources/SteaMetalCore/SignInView.swift",
            "Sources/SteaMetalCore/GameLibraryItem.swift",
            "Sources/SteaMetalCore/SteamVDFParser.swift",
            "Sources/SteaMetalCore/SteamLibrarySyncService.swift",
            "Sources/SteaMetalCore/GameProfileLoader.swift",
            "Sources/SteaMetalCore/GameLauncherService.swift",
            "Sources/SteaMetalCore/SystemStageView.swift",
            "Sources/SteaMetalCore/HomeStageView.swift",
            "Sources/SteaMetalCore/RootFlowView.swift",
            "Sources/SteaMetalApp/SteaMetalApp.swift"
        ]
        for rel in milestoneFiles {
            let text = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(text.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    // MARK: - 31. Locked Tabler PS5 Outline & Flush Action Column Steam Navy Console Popups

    func testConsoleFlushSteamNavyPopupGeometryPlacementAndInlineFeedbackSynthesis() throws {
        // Exact Flush Action Column geometry tokens
        XCTAssertEqual(SteamNavyPopupSpec.consoleFlushWidth, 326.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.consoleFlushCornerRadius, 20.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.consoleFlushPadding.top, 11.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.consoleFlushPadding.leading, 12.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.consoleFlushPadding.bottom, 11.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.consoleFlushPadding.trailing, 13.0, accuracy: 1e-6)
        XCTAssertEqual(SteamNavyPopupSpec.consoleActionGlyphSize, 14.0, accuracy: 1e-6)

        // Zero-occlusion placement across all 3 Console tabs
        XCTAssertEqual(
            ConsoleModeSpec.popupPlacement(for: .library),
            .libraryFlushAboveActions(gapAboveActions: 10.0, trailingInset: 36.0)
        )
        XCTAssertEqual(
            ConsoleModeSpec.popupPlacement(for: .performance),
            .performanceTopRight(topInset: 66.0, trailingInset: 36.0)
        )
        XCTAssertEqual(
            ConsoleModeSpec.popupPlacement(for: .system),
            .systemBottomRight(bottomInset: 64.0, trailingInset: 36.0)
        )

        // Inline setting feedback synthesizes a passive Steam Navy ring card (zero mouse close X)
        let feedback = ConsoleModeSpec.inlineFeedbackPopupItem(message: "GPU Guard · On")
        XCTAssertEqual(feedback.kind, .sync)
        XCTAssertEqual(feedback.title, "GPU Guard")
        XCTAssertEqual(feedback.subtitle, "On")
        XCTAssertNil(feedback.actionLabel)

        // Verify Tabler Icons credit in THIRD_PARTY_LICENSES.md and zero em dashes across touched files
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let repoRoot = packageRoot
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let licenses = try String(contentsOf: repoRoot.appendingPathComponent("THIRD_PARTY_LICENSES.md"), encoding: .utf8)
        XCTAssertTrue(licenses.contains("Tabler Icons"))
        XCTAssertFalse(licenses.contains("\u{2014}"))

        for rel in [
            "Sources/SteaMetalCore/GamepadGlyphView.swift",
            "Sources/SteaMetalCore/PopupToastSystem.swift",
            "Sources/SteaMetalCore/ConsoleModeView.swift",
            "Sources/SteaMetalCore/HomeHeaderView.swift",
            "Sources/SteaMetalCore/HomeStageView.swift",
            "Sources/SteaMetalCore/RootFlowView.swift",
            "Sources/SteaMetalCore/UpdateCheckerService.swift",
            "Sources/SteaMetalCore/SteamLibrarySyncService.swift",
            "Sources/SteaMetalCore/SystemStageView.swift"
        ] {
            let contents = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    // MARK: - 36. Real Auto-Update Download, SHA-256 Verification, Staging & Atomic Swap

    @MainActor
    func testAutoUpdateRealDownloadStageVerifyChecksumAndAtomicSwapScript() async throws {
        let shaHex = "abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789"
        let releaseJSON = """
        {
          "tag_name": "v0.4.2",
          "name": "SteaMetal 0.4.2",
          "html_url": "https://github.com/anandakrishnone/steametal/releases/tag/v0.4.2",
          "body": "Silent update release.",
          "assets": [
            {
              "name": "SteaMetal-0.4.2-AppleSilicon.dmg",
              "browser_download_url": "https://github.com/anandakrishnone/steametal/releases/download/v0.4.2/SteaMetal-0.4.2-AppleSilicon.dmg"
            },
            {
              "name": "SteaMetal-0.4.2-AppleSilicon.dmg.sha256",
              "browser_download_url": "https://github.com/anandakrishnone/steametal/releases/download/v0.4.2/SteaMetal-0.4.2-AppleSilicon.dmg.sha256"
            }
          ]
        }
        """.data(using: .utf8)!

        let parsed = try XCTUnwrap(AutoUpdateChecker.parseGitHubRelease(data: releaseJSON))
        XCTAssertEqual(parsed.version, SteaMetalVersion(major: 0, minor: 4, patch: 2))
        XCTAssertTrue(parsed.downloadURL.absoluteString.hasSuffix("SteaMetal-0.4.2-AppleSilicon.dmg"))
        XCTAssertTrue(parsed.sha256AssetURL?.absoluteString.hasSuffix(".dmg.sha256") == true)

        XCTAssertEqual(
            LiveAutoUpdateInstaller.parseSHA256Text("\(shaHex)  SteaMetal-0.4.2-AppleSilicon.dmg\n"),
            shaHex
        )

        let swapScript = LiveAutoUpdateInstaller.buildAtomicSwapScript(
            pid: 4242,
            stagedAppPath: "/tmp/Staged/SteaMetal.app",
            currentAppPath: "/Applications/SteaMetal.app",
            updatesRootPath: "/tmp/Updates",
            relaunch: true
        )
        XCTAssertTrue(swapScript.contains("PID=4242"))
        XCTAssertTrue(swapScript.contains("/usr/bin/ditto"))
        XCTAssertTrue(swapScript.contains("com.apple.quarantine"))
        XCTAssertTrue(swapScript.contains("/usr/bin/open -a '/Applications/SteaMetal.app'"))

        let suiteName = "in.airaai.steametal.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        final class MockUpdateInstaller: UpdateInstalling, @unchecked Sendable {
            var storedRecord: StagedUpdateRecord?
            var clearedCount = 0
            var scheduledRelaunch: Bool?
            var failWithChecksumMismatch = false

            func loadStagedRecord() -> StagedUpdateRecord? { storedRecord }
            func clearStagedUpdates() {
                clearedCount += 1
                storedRecord = nil
            }
            func downloadAndStage(
                release: ReleaseUpdateInfo,
                onProgress: @escaping @Sendable (Double) -> Void,
                onVerifying: @escaping @Sendable () -> Void
            ) async throws -> StagedUpdateRecord {
                onProgress(0.5)
                onVerifying()
                if failWithChecksumMismatch {
                    throw AutoUpdateError.checksumMismatch(expected: "aaaa", actual: "bbbb")
                }
                let rec = StagedUpdateRecord(
                    release: release,
                    stagedAppPath: "/tmp/mock-staged/SteaMetal.app",
                    verifiedSHA256: "abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789"
                )
                storedRecord = rec
                return rec
            }
            func scheduleInstallAndRelaunch(stagedAppURL: URL, currentAppURL: URL, relaunch: Bool) throws {
                scheduledRelaunch = relaunch
            }
        }

        let mockInstaller = MockUpdateInstaller()
        let checker = AutoUpdateChecker(
            currentVersion: SteaMetalVersion(major: 0, minor: 4, patch: 0),
            transport: MockUpdateTransport { _, _ in
                UpdateHTTPResponse(statusCode: 200, etag: "\"v042\"", body: releaseJSON)
            },
            installer: mockInstaller,
            autoStageOnDiscovery: true,
            persistPreferences: true,
            userDefaults: defaults
        )

        // Preference persistence roundtrip
        checker.isAutoCheckEnabled = false
        XCTAssertFalse(defaults.bool(forKey: AutoUpdateChecker.autoCheckPreferenceKey))
        checker.isAutoCheckEnabled = true
        XCTAssertTrue(defaults.bool(forKey: AutoUpdateChecker.autoCheckPreferenceKey))

        // Full check -> download -> verify -> stage -> schedule atomic swap on `.app` bundle
        let status = await checker.checkNow(silentIfOffline: false)
        guard case .updateAvailable(let found) = status else {
            return XCTFail("Expected updateAvailable, got \(status)")
        }
        let staged = await checker.downloadAndStage(found)
        XCTAssertNotNil(staged)
        if case .staged(let info, _) = checker.status {
            XCTAssertEqual(info.version, SteaMetalVersion(major: 0, minor: 4, patch: 2))
            XCTAssertEqual(ConsoleSystemUpdateStage.from(checkerStatus: checker.status), .installed(version: "0.4.2"))
        } else {
            XCTFail("Expected staged status, got \(checker.status)")
        }

        // Non-.app path refuses safely; .app path schedules atomic swap cleanly
        XCTAssertFalse(checker.applyStagedUpdateOnQuit(relaunch: true, currentAppURL: URL(fileURLWithPath: "/usr/local/bin/SteaMetalApp")))
        XCTAssertTrue(checker.applyStagedUpdateOnQuit(relaunch: true, currentAppURL: URL(fileURLWithPath: "/Applications/SteaMetal.app")))
        XCTAssertEqual(mockInstaller.scheduledRelaunch, true)

        // Restarting on new version v0.4.2 cleans up already-applied staged folder automatically
        let postUpdateChecker = AutoUpdateChecker(
            currentVersion: SteaMetalVersion(major: 0, minor: 4, patch: 2),
            installer: mockInstaller
        )
        XCTAssertEqual(mockInstaller.clearedCount, 1)
        XCTAssertNil(postUpdateChecker.stagedRecord)

        // Tampered payload fails with checksum mismatch and never enters staged state
        mockInstaller.failWithChecksumMismatch = true
        let tamperChecker = AutoUpdateChecker(
            currentVersion: SteaMetalVersion(major: 0, minor: 4, patch: 0),
            installer: mockInstaller
        )
        let failedRecord = await tamperChecker.downloadAndStage(found)
        XCTAssertNil(failedRecord)
        if case .failed(let msg) = tamperChecker.status {
            XCTAssertTrue(msg.lowercased().contains("checksum"))
        } else {
            XCTFail("Expected failed checksum status, got \(tamperChecker.status)")
        }
    }

    // MARK: - 37. Steam localconfig.vdf, Hashed LibraryCache Art & Standalone Bundle Resource Discovery

    func testLocalConfigVDFHashedLibraryCacheAndBundleResourceDiscovery() throws {
        let localConfigVDF = """
        "UserLocalConfigStore"
        {
            "Software"
            {
                "Valve"
                {
                    "Steam"
                    {
                        "apps"
                        {
                            "367520"
                            {
                                "LastPlayed"    "1798200000"
                                "Playtime"      "420"
                            }
                        }
                    }
                }
            }
        }
        """

        let usage = SteamVDFParser.parseLocalConfigApps(localConfigVDF)
        let hkUsage = try XCTUnwrap(usage["367520"])
        XCTAssertEqual(hkUsage.lastPlayedEpoch, 1_798_200_000)
        XCTAssertEqual(hkUsage.playtimeMinutes, 420)

        let fm = FileManager.default
        let tmpHome = fm.temporaryDirectory.appendingPathComponent("steametal-sync-\(UUID().uuidString)", isDirectory: true)
        let tmpBundleRes = fm.temporaryDirectory.appendingPathComponent("steametal-bundle-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? fm.removeItem(at: tmpHome)
            try? fm.removeItem(at: tmpBundleRes)
        }

        // Create Steam's modern hashed librarycache subfolder (`librarycache/367520/<hash>/library_hero.jpg`)
        let hashedDir = tmpHome.appendingPathComponent("Library/Application Support/Steam/appcache/librarycache/367520/0daf3933d392d7bb7c5a890917e20c917fcc458e", isDirectory: true)
        try fm.createDirectory(at: hashedDir, withIntermediateDirectories: true)
        let heroFile = hashedDir.appendingPathComponent("library_hero.jpg")
        let headerFile = hashedDir.appendingPathComponent("header.jpg")
        try Data([0xFF, 0xD8, 0xFF]).write(to: heroFile)
        try Data([0xFF, 0xD8, 0xFF]).write(to: headerFile)

        XCTAssertEqual(
            GameLibraryCatalog.discoverLocalArtworkURL(appId: "367520", homeDirectory: tmpHome)?.standardizedFileURL,
            heroFile.standardizedFileURL
        )
        XCTAssertEqual(
            GameLibraryCatalog.discoverLocalHeaderURL(appId: "367520", homeDirectory: tmpHome)?.standardizedFileURL,
            headerFile.standardizedFileURL
        )

        // Verify localconfig.vdf usage enriches manifests with LastPlayed == 0
        let manifest = SteamAppManifest(
            appID: "367520",
            name: "Hollow Knight",
            stateFlags: 4,
            installDir: "Hollow Knight",
            sizeOnDiskBytes: 9_600_000_000,
            lastPlayedEpoch: 0,
            steamappsURL: tmpHome.appendingPathComponent("steamapps")
        )
        let merged = LiveSteamLibrarySyncService.mergeAndSort(
            windowsManifests: [],
            macManifests: [manifest],
            cloudGames: [],
            localUsage: usage,
            hardware: MacHardwareSpec.detectCurrent(),
            homeDirectory: tmpHome,
            now: Date(timeIntervalSince1970: 1_798_207_200)
        )
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].lastPlayedEpoch, 1_798_200_000)
        XCTAssertEqual(merged[0].playtimeMinutes, 420)
        XCTAssertTrue(merged[0].playedDetail.contains("2h ago"))
        XCTAssertEqual(merged[0].localArtworkURL?.standardizedFileURL, heroFile.standardizedFileURL)

        // Verify standalone SteaMetal.app bundle resource fallback for libm4bench.dylib
        let bundledLibDir = tmpBundleRes.appendingPathComponent("lib", isDirectory: true)
        try fm.createDirectory(at: bundledLibDir, withIntermediateDirectories: true)
        let bundledDylib = bundledLibDir.appendingPathComponent("libm4bench.dylib")
        try Data([0xCF, 0xFA, 0xED, 0xFE]).write(to: bundledDylib)

        let discoveredPaths = SteaMetalRuntimePaths.discover(
            homeDirectory: tmpHome,
            bundleResourceURL: tmpBundleRes
        )
        XCTAssertEqual(discoveredPaths.benchDylib.standardizedFileURL, bundledDylib.standardizedFileURL)
    }

    // MARK: - 38. Locked Notifications Bell, 02 Steam Navy Hero Drawer & Manual-Only Updates

    @MainActor
    func testNotificationsDrawerStateBadgesMutualExclusionManualOnlyUpdatesAndHygiene() throws {
        // 1. Locked 03 Full-Height Bell Drawer geometry & copy tokens (zero Steam Navy card)
        XCTAssertEqual(NotificationsDrawerSpec.width, 372)
        XCTAssertEqual(NotificationsDrawerSpec.cornerRadius, 28)
        XCTAssertEqual(NotificationsDrawerSpec.emptyTitle, "No recent notifications")
        XCTAssertEqual(NotificationsDrawerSpec.emptySubtitle, "You are all caught up")

        // 2. Relative timestamps
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(
            NotificationActivityItem(kind: .sync, title: "A", subtitle: "B", timestamp: now.addingTimeInterval(-15)).relativeTimeLabel(now: now),
            "Just now"
        )
        XCTAssertEqual(
            NotificationActivityItem(kind: .sync, title: "A", subtitle: "B", timestamp: now.addingTimeInterval(-300)).relativeTimeLabel(now: now),
            "5m"
        )
        XCTAssertEqual(
            NotificationActivityItem(kind: .sync, title: "A", subtitle: "B", timestamp: now.addingTimeInterval(-10_800)).relativeTimeLabel(now: now),
            "3h"
        )
        XCTAssertEqual(
            NotificationActivityItem(kind: .sync, title: "A", subtitle: "B", timestamp: now.addingTimeInterval(-172_800)).relativeTimeLabel(now: now),
            "2d"
        )

        // 3. AppFlowModel notifications state, badges, mutual exclusion, and clearing
        let checker = AutoUpdateChecker(currentVersion: SteaMetalVersion(major: 0, minor: 4, patch: 0))
        let model = AppFlowModel(
            games: GameLibraryCatalog.defaultGames(resolveLocalArt: false),
            initialBeat: .home,
            updateChecker: checker
        )
        XCTAssertFalse(model.isNotificationsPanelOpen)
        XCTAssertFalse(model.hasNotificationBadge)
        XCTAssertFalse(model.isUpdateReadyBadge)

        // Recording unread activity lights up the Bell badge
        model.recordNotificationActivity(kind: .sync, title: "Library synced", subtitle: "4 games ready", markUnread: true)
        XCTAssertEqual(model.notificationActivities.count, 1)
        XCTAssertTrue(model.hasUnreadNotifications)
        XCTAssertTrue(model.hasNotificationBadge)
        XCTAssertFalse(model.isUpdateReadyBadge)

        // Opening Notifications clears unread badge and closes Controllers drawer
        model.isControllersPanelOpen = true
        model.toggleNotificationsPanel()
        XCTAssertTrue(model.isNotificationsPanelOpen)
        XCTAssertFalse(model.isControllersPanelOpen)
        XCTAssertFalse(model.hasUnreadNotifications)
        XCTAssertFalse(model.hasNotificationBadge)

        // Opening Controllers closes Notifications drawer
        model.toggleControllersPanel()
        XCTAssertTrue(model.isControllersPanelOpen)
        XCTAssertFalse(model.isNotificationsPanelOpen)

        // Update available lights up blue Bell badge; staged lights up emerald ready badge
        let release = ReleaseUpdateInfo(
            version: SteaMetalVersion(major: 0, minor: 4, patch: 1),
            tagName: "v0.4.1",
            title: "SteaMetal 0.4.1",
            releaseNotes: "Manual update test.",
            downloadURL: URL(string: "https://github.com/anandakrishnone/steametal/releases/download/v0.4.1/SteaMetal-0.4.1-AppleSilicon.dmg")!
        )
        checker.status = .updateAvailable(release)
        XCTAssertTrue(model.hasNotificationBadge)
        XCTAssertFalse(model.isUpdateReadyBadge)

        checker.status = .staged(release, stagedAppURL: URL(fileURLWithPath: "/tmp/SteaMetal.app"))
        XCTAssertTrue(model.hasNotificationBadge)
        XCTAssertTrue(model.isUpdateReadyBadge)

        // Entering Console Mode closes Notifications drawer; Clear empties feed
        model.toggleNotificationsPanel()
        XCTAssertTrue(model.isNotificationsPanelOpen)
        model.enterConsoleMode()
        XCTAssertFalse(model.isNotificationsPanelOpen)
        model.exitConsoleMode()

        model.clearNotifications()
        XCTAssertTrue(model.notificationActivities.isEmpty)

        // 4. Production model strictly enforces manual user-triggered updates (never auto-stages)
        let prod = AppFlowModel.makeLiveProductionModel(initialBeat: .home)
        XCTAssertFalse(prod.updateChecker.autoStageOnDiscovery)

        // 5. GitHub /releases array parser discovers beta pre-releases, skips drafts, and ranks SemVer cleanly
        let betaArrayJSON = """
        [
          {
            "tag_name": "v0.9.0-beta",
            "name": "Draft Future Beta",
            "draft": true,
            "prerelease": true,
            "html_url": "https://github.com/anandakrishnone/steametal/releases/tag/v0.9.0-beta",
            "body": "Draft",
            "assets": []
          },
          {
            "tag_name": "v0.1.0-beta",
            "name": "SteaMetal v0.1.0-beta",
            "draft": false,
            "prerelease": true,
            "html_url": "https://github.com/anandakrishnone/steametal/releases/tag/v0.1.0-beta",
            "body": "Initial beta.",
            "assets": [
              {
                "name": "SteaMetal-0.1.0-beta-AppleSilicon.dmg",
                "browser_download_url": "https://github.com/anandakrishnone/steametal/releases/download/v0.1.0-beta/SteaMetal-0.1.0-beta-AppleSilicon.dmg"
              }
            ]
          },
          {
            "tag_name": "v0.2.0-beta",
            "name": "SteaMetal v0.2.0-beta",
            "draft": false,
            "prerelease": true,
            "html_url": "https://github.com/anandakrishnone/steametal/releases/tag/v0.2.0-beta",
            "body": "Current beta.",
            "assets": [
              {
                "name": "SteaMetal-0.2.0-beta-AppleSilicon.dmg",
                "browser_download_url": "https://github.com/anandakrishnone/steametal/releases/download/v0.2.0-beta/SteaMetal-0.2.0-beta-AppleSilicon.dmg"
              },
              {
                "name": "SteaMetal-0.2.0-beta-AppleSilicon.dmg.sha256",
                "browser_download_url": "https://github.com/anandakrishnone/steametal/releases/download/v0.2.0-beta/SteaMetal-0.2.0-beta-AppleSilicon.dmg.sha256"
              }
            ]
          }
        ]
        """.data(using: .utf8)!
        let parsedBeta = try XCTUnwrap(AutoUpdateChecker.parseGitHubRelease(data: betaArrayJSON))
        XCTAssertEqual(parsedBeta.version, SteaMetalVersion(major: 0, minor: 2, patch: 0, prerelease: "beta"))
        XCTAssertTrue(SteaMetalVersion(parsing: "v0.1.0-beta")! < parsedBeta.version)
        XCTAssertTrue(parsedBeta.version < SteaMetalVersion(parsing: "v0.2.0")!)
        XCTAssertTrue(parsedBeta.downloadURL.absoluteString.hasSuffix("SteaMetal-0.2.0-beta-AppleSilicon.dmg"))
        XCTAssertTrue(parsedBeta.sha256AssetURL?.absoluteString.hasSuffix("SteaMetal-0.2.0-beta-AppleSilicon.dmg.sha256") == true)

        // 6. No "Auto-Update" toggle remains in Notifications or System UI, and zero em dashes across touched files
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let notifSrc = try String(contentsOf: packageRoot.appendingPathComponent("Sources/SteaMetalCore/NotificationsSideDrawerView.swift"), encoding: .utf8)
        let sysSrc = try String(contentsOf: packageRoot.appendingPathComponent("Sources/SteaMetalCore/SystemStageView.swift"), encoding: .utf8)
        XCTAssertFalse(notifSrc.localizedCaseInsensitiveContains("Auto-Update"))
        XCTAssertFalse(sysSrc.localizedCaseInsensitiveContains("Auto-Update"))

        for rel in [
            "Sources/SteaMetalCore/NotificationsSideDrawerView.swift",
            "Sources/SteaMetalCore/HomeHeaderView.swift",
            "Sources/SteaMetalCore/HomeStageView.swift",
            "Sources/SteaMetalCore/RootFlowView.swift",
            "Sources/SteaMetalCore/SystemStageView.swift",
            "Sources/SteaMetalSnapshots/main.swift"
        ] {
            let contents = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    // MARK: - 39. Locked 01 Magic Keycap Outline (Console Mode Keyboard Fallback)

    func testConsoleKeyboardMagicKeycapOutlineSpecMappingAndHygiene() throws {
        // 1. MagicKeycapOutlineSpec exact locked geometry constants
        XCTAssertEqual(MagicKeycapOutlineSpec.regularHeight, 21.0, accuracy: 1e-6)
        XCTAssertEqual(MagicKeycapOutlineSpec.regularMinWidth, 21.0, accuracy: 1e-6)
        XCTAssertEqual(MagicKeycapOutlineSpec.regularWideMinWidth, 28.0, accuracy: 1e-6)
        XCTAssertEqual(MagicKeycapOutlineSpec.regularCornerRadius, 5.5, accuracy: 1e-6)
        XCTAssertEqual(MagicKeycapOutlineSpec.regularBorderWidth, 1.45, accuracy: 1e-6)

        XCTAssertEqual(MagicKeycapOutlineSpec.compactHeight, 18.0, accuracy: 1e-6)
        XCTAssertEqual(MagicKeycapOutlineSpec.compactMinWidth, 18.0, accuracy: 1e-6)
        XCTAssertEqual(MagicKeycapOutlineSpec.compactWideMinWidth, 25.0, accuracy: 1e-6)
        XCTAssertEqual(MagicKeycapOutlineSpec.compactCornerRadius, 5.0, accuracy: 1e-6)
        XCTAssertEqual(MagicKeycapOutlineSpec.compactBorderWidth, 1.3, accuracy: 1e-6)
        XCTAssertEqual(MagicKeycapOutlineSpec.pairSpacing, 3.0, accuracy: 1e-6)

        // 2. Exhaustive GamepadPromptGlyph -> ConsoleKeyboardPromptGlyph mapping (all 8 cases + modifiers)
        XCTAssertEqual(GamepadPromptGlyph.allCases.count, 8)
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.from(gamepadGlyph: .lb), .previousTab)
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.from(gamepadGlyph: .rb), .nextTab)
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.from(gamepadGlyph: .a), .confirm)
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.from(gamepadGlyph: .b), .back)
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.from(gamepadGlyph: .x), .check)
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.from(gamepadGlyph: .y), .menu)
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.from(gamepadGlyph: .dpad, verticalArrows: false), .browseHorizontal)
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.from(gamepadGlyph: .dpad, verticalArrows: true), .navigateVertical)
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.from(gamepadGlyph: .home, useDesktopShortcut: false), .exitConsole)
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.from(gamepadGlyph: .home, useDesktopShortcut: true), .desktopShortcut)

        // Verify keycap labels and wide keycap classification
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.previousTab.keyLabel, "[")
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.nextTab.keyLabel, "]")
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.confirm.keyLabel, "Return")
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.check.keyLabel, "I")
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.menu.keyLabel, "M")
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.back.keyLabel, "Esc")
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.exitConsole.keyLabel, "Esc")
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.desktopShortcut.keyLabel, "⇧⌘C")
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.browseHorizontal.keyLabel, "← →")
        XCTAssertEqual(ConsoleKeyboardPromptGlyph.navigateVertical.keyLabel, "↑ ↓")

        XCTAssertTrue(ConsoleKeyboardPromptGlyph.back.isWideKeycap)
        XCTAssertTrue(ConsoleKeyboardPromptGlyph.exitConsole.isWideKeycap)
        XCTAssertTrue(ConsoleKeyboardPromptGlyph.desktopShortcut.isWideKeycap)
        XCTAssertFalse(ConsoleKeyboardPromptGlyph.previousTab.isWideKeycap)
        XCTAssertFalse(ConsoleKeyboardPromptGlyph.nextTab.isWideKeycap)
        XCTAssertFalse(ConsoleKeyboardPromptGlyph.check.isWideKeycap)
        XCTAssertFalse(ConsoleKeyboardPromptGlyph.menu.isWideKeycap)

        // 3. ConsolePromptInputMode keyboard vs gamepad discrimination
        XCTAssertTrue(ConsolePromptInputMode.keyboard.isKeyboard)
        XCTAssertFalse(ConsolePromptInputMode.gamepad(.playstation).isKeyboard)
        XCTAssertFalse(ConsolePromptInputMode.gamepad(.xbox).isKeyboard)
        XCTAssertFalse(ConsolePromptInputMode.gamepad(.nintendo).isKeyboard)
        XCTAssertFalse(ConsolePromptInputMode.gamepad(.auto).isKeyboard)

        // 4. Zero em dashes across all Console keyboard fallback files + snapshot runner
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        for rel in [
            "Sources/SteaMetalCore/GamepadGlyphView.swift",
            "Sources/SteaMetalCore/PopupToastSystem.swift",
            "Sources/SteaMetalCore/ConsoleModeView.swift",
            "Sources/SteaMetalCore/HomeHeaderView.swift",
            "Sources/SteaMetalCore/HomeStageView.swift",
            "Sources/SteaMetalSnapshots/main.swift"
        ] {
            let contents = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    // MARK: - 40. Steam Store Spec Parser, Expanded 70+ Profiles & Per-Game Playability Calibration

    func testSteamStoreSpecParserHeavyAAABattlEyeNativeMacAndMidWeightGames() throws {
        let m4Base16 = MacHardwareSpec.presetM4Base16GB(availableStorageGB: 250)

        // 1. Heavy UE5 DX12 AAA (Black Myth: Wukong: RTX 2060 + 16 GB RAM + 130 GB + DLSS note)
        let wukongJSON = """
        {
          "2358720": {
            "success": true,
            "data": {
              "name": "Black Myth: Wukong",
              "platforms": { "windows": true, "mac": false, "linux": false },
              "release_date": { "coming_soon": false, "date": "20 Aug, 2024" },
              "pc_requirements": {
                "minimum": "<strong>Minimum:</strong><br><ul><li><strong>Memory:</strong> 16 GB RAM</li><li><strong>Graphics:</strong> NVIDIA GeForce GTX 1060 6GB / AMD Radeon RX 580 8GB</li><li><strong>DirectX:</strong> Version 11</li><li><strong>Storage:</strong> 130 GB available space</li></ul>",
                "recommended": "<strong>Recommended:</strong><br><ul><li><strong>Memory:</strong> 16 GB RAM</li><li><strong>Graphics:</strong> NVIDIA GeForce RTX 2060 / AMD Radeon RX 5700 XT / INTEL Arc A750</li><li><strong>DirectX:</strong> Version 12</li><li><strong>Storage:</strong> 130 GB available space</li><li><strong>Additional Notes:</strong> Tested with DLSS / FSR upscaling enabled.</li></ul>"
              }
            }
          }
        }
        """.data(using: .utf8)!

        let wukongProfile = try XCTUnwrap(
            SteamStoreSpecParser.parseProfile(appID: "2358720", fallbackTitle: "Wukong", data: wukongJSON)
        )
        XCTAssertEqual(wukongProfile.title, "Black Myth: Wukong")
        XCTAssertEqual(wukongProfile.graphicsAPI, .dx12)
        XCTAssertEqual(wukongProfile.antiCheat, .none)
        XCTAssertEqual(wukongProfile.installSizeGB, 130.0, accuracy: 0.1)
        XCTAssertGreaterThanOrEqual(wukongProfile.gpuComputeDemand1080p60, 1.12)
        let wukongReport = PlayabilityEngine.evaluate(profile: wukongProfile, hardware: m4Base16)
        XCTAssertGreaterThanOrEqual(wukongReport.predictedAvgFPS, 32)
        XCTAssertLessThanOrEqual(wukongReport.predictedAvgFPS, 58)
        XCTAssertNotEqual(wukongReport.predictedAvgFPS, 79)
        XCTAssertNotEqual(wukongReport.recommendedMetalFX, "Off")

        // 2. BattlEye Kernel Anti-Cheat Game (Rainbow Six Siege -> Unsupported, 0 FPS, .antiCheat)
        let siegeJSON = """
        {
          "359550": {
            "success": true,
            "data": {
              "name": "Tom Clancy's Rainbow Six Siege",
              "platforms": { "windows": true, "mac": false, "linux": false },
              "drm_notice": "Uses BattlEye anti-cheat protection.",
              "pc_requirements": {
                "recommended": "<ul><li>Memory: 8 GB RAM</li><li>Graphics: NVIDIA GeForce GTX 670</li><li>DirectX: Version 11</li><li>Storage: 61 GB available space</li></ul>"
              }
            }
          }
        }
        """.data(using: .utf8)!

        let siegeProfile = try XCTUnwrap(
            SteamStoreSpecParser.parseProfile(appID: "359550", fallbackTitle: "Siege", data: siegeJSON)
        )
        XCTAssertEqual(siegeProfile.antiCheat, .kernelBattlEye)
        XCTAssertTrue(siegeProfile.antiCheat.blocksMacOSPlay)
        let siegeReport = PlayabilityEngine.evaluate(profile: siegeProfile, hardware: m4Base16)
        XCTAssertEqual(siegeReport.verdict, .unsupported)
        XCTAssertEqual(siegeReport.predictedAvgFPS, 0)
        XCTAssertEqual(siegeReport.primaryBottleneck, .antiCheat)

        // 3. Native Apple Silicon Indie (Dressmaker: mac: true, Apple M1, 8 GB RAM, Intel UHD 630)
        let dressmakerJSON = """
        {
          "4019220": {
            "success": true,
            "data": {
              "name": "Dressmaker",
              "platforms": { "windows": true, "mac": true, "linux": false },
              "release_date": { "coming_soon": false, "date": "12 Mar, 2026" },
              "pc_requirements": {
                "minimum": "<ul><li>Memory: 8 GB RAM</li><li>Graphics: Intel UHD 630</li><li>Storage: 1500 MB available space</li></ul>"
              },
              "mac_requirements": {
                "minimum": "<ul><li>Processor: Apple M1</li><li>Memory: 8 GB RAM</li><li>Graphics: Apple M1</li><li>Storage: 1500 MB available space</li></ul>"
              }
            }
          }
        }
        """.data(using: .utf8)!

        let dressmakerProfile = try XCTUnwrap(
            SteamStoreSpecParser.parseProfile(appID: "4019220", fallbackTitle: "Dressmaker", data: dressmakerJSON)
        )
        XCTAssertEqual(dressmakerProfile.graphicsAPI, .nativeMetal)
        XCTAssertEqual(dressmakerProfile.installSizeGB, 1.5, accuracy: 0.15)
        let dressmakerReport = PlayabilityEngine.evaluate(profile: dressmakerProfile, hardware: m4Base16)
        XCTAssertEqual(dressmakerReport.recommendedBackend, "Native Metal")
        XCTAssertGreaterThanOrEqual(dressmakerReport.predictedAvgFPS, 100)

        // 4. Mid-weight 3D game parsed via Store specs (Overcooked! 2 -> distinct FPS from Hollow Knight and It Takes Two)
        let overcookedJSON = """
        {
          "728880": {
            "success": true,
            "data": {
              "name": "Overcooked! 2",
              "platforms": { "windows": true, "mac": true, "linux": true },
              "release_date": { "coming_soon": false, "date": "7 Aug, 2018" },
              "pc_requirements": {
                "recommended": "<ul><li>Memory: 8 GB RAM</li><li>Graphics: NVIDIA GeForce GTX 650 / AMD Radeon HD 7850</li><li>DirectX: Version 11</li><li>Storage: 3 GB available space</li></ul>"
              },
              "mac_requirements": {
                "minimum": "<ul><li>Processor: Intel Core i5</li><li>Memory: 4 GB RAM</li><li>Graphics: Intel HD Graphics 530</li><li>Storage: 3 GB available space</li></ul>"
              }
            }
          }
        }
        """.data(using: .utf8)!

        let overcookedParsed = try XCTUnwrap(
            SteamStoreSpecParser.parseProfile(appID: "728880", fallbackTitle: "Overcooked! 2", data: overcookedJSON, localSizeGB: 7.9)
        )
        XCTAssertEqual(overcookedParsed.installSizeGB, 7.9, accuracy: 0.1, "localSizeGB takes priority when > 0")
        XCTAssertEqual(overcookedParsed.graphicsAPI, .nativeMetal)

        // 5. Release year fallback differentiates 2012 indie from 2025 AAA when GPU string is missing
        let indie2012JSON = """
        {
          "990001": {
            "success": true,
            "data": {
              "name": "Retro Indie 2012",
              "platforms": { "windows": true, "mac": false, "linux": false },
              "release_date": { "coming_soon": false, "date": "14 Feb, 2012" },
              "pc_requirements": {
                "minimum": "<ul><li>Memory: 2 GB RAM</li><li>Graphics: Shader Model 3.0 compatible</li><li>Storage: 800 MB available space</li></ul>"
              }
            }
          }
        }
        """.data(using: .utf8)!
        let aaa2025JSON = """
        {
          "990002": {
            "success": true,
            "data": {
              "name": "Modern AAA 2025",
              "platforms": { "windows": true, "mac": false, "linux": false },
              "release_date": { "coming_soon": false, "date": "10 Nov, 2025" },
              "pc_requirements": {
                "recommended": "<ul><li>Memory: 32 GB RAM</li><li>Graphics: 12 GB VRAM DirectX 12 GPU</li><li>DirectX: Version 12</li><li>Storage: 95 GB available space</li></ul>"
              }
            }
          }
        }
        """.data(using: .utf8)!

        let p2012 = try XCTUnwrap(SteamStoreSpecParser.parseProfile(appID: "990001", fallbackTitle: "Old", data: indie2012JSON))
        let p2025 = try XCTUnwrap(SteamStoreSpecParser.parseProfile(appID: "990002", fallbackTitle: "New", data: aaa2025JSON))
        let r2012 = PlayabilityEngine.evaluate(profile: p2012, hardware: m4Base16)
        let r2025 = PlayabilityEngine.evaluate(profile: p2025, hardware: m4Base16)
        XCTAssertGreaterThan(r2012.predictedAvgFPS, r2025.predictedAvgFPS + 30)

        // 6. Store cache persistence + 30-day TTL + zero-disk mode
        let memService = SteamStoreSpecService(cacheURL: nil)
        memService.store(dressmakerProfile)
        XCTAssertEqual(memService.cachedProfile(for: "4019220"), dressmakerProfile)

        let tmpCacheURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("steametal-spec-cache-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmpCacheURL) }

        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let writer = SteamStoreSpecService(cacheURL: tmpCacheURL, now: { t0 })
        writer.store(wukongProfile)

        let readerFresh = SteamStoreSpecService(cacheURL: tmpCacheURL, now: { t0.addingTimeInterval(10 * 86_400) })
        XCTAssertEqual(readerFresh.cachedProfile(for: "2358720"), wukongProfile)

        let readerExpired = SteamStoreSpecService(cacheURL: tmpCacheURL, now: { t0.addingTimeInterval(31 * 86_400) })
        XCTAssertNil(readerExpired.cachedProfile(for: "2358720"))
    }

    func testPlayabilityEngineExpandedCatalogDistinctMonotonicFPSAndOfflineFallback() throws {
        let m4Base16 = MacHardwareSpec.presetM4Base16GB(availableStorageGB: 250)
        XCTAssertGreaterThanOrEqual(PlayabilityEngine.indexedProfileCount, 55)
        XCTAssertTrue(PlayabilityEngine.hasKnownProfile(appID: "728880"))
        XCTAssertTrue(PlayabilityEngine.hasKnownProfile(appID: "2358720"))
        XCTAssertTrue(PlayabilityEngine.hasKnownProfile(appID: "359550"))
        XCTAssertFalse(PlayabilityEngine.hasKnownProfile(appID: "99999999"))

        func dummyItem(_ id: String, _ title: String, size: String = "Steam Library") -> GameLibraryItem {
            GameLibraryItem(
                id: id,
                title: title,
                installed: false,
                tag: "Owned",
                fpsLabel: "60 FPS",
                engineLabel: "DXMT + MSync",
                resolutionLabel: "1080p",
                sizeLabel: size,
                playedDetail: "Not installed",
                metaSummary: "Owned",
                cover: GameLibraryCatalog.coverSpec(forAppID: 367520)
            )
        }

        let hollow = PlayabilityEngine.evaluate(game: dummyItem("367520", "Hollow Knight"), hardware: m4Base16)
        let overcooked = PlayabilityEngine.evaluate(game: dummyItem("728880", "Overcooked! 2"), hardware: m4Base16)
        let itTakesTwo = PlayabilityEngine.evaluate(game: dummyItem("1426210", "It Takes Two"), hardware: m4Base16)
        let rdr2 = PlayabilityEngine.evaluate(game: dummyItem("1174180", "Red Dead Redemption 2"), hardware: m4Base16)
        let wukong = PlayabilityEngine.evaluate(game: dummyItem("2358720", "Black Myth: Wukong"), hardware: m4Base16)
        let siege = PlayabilityEngine.evaluate(game: dummyItem("359550", "Rainbow Six Siege"), hardware: m4Base16)

        // Strict monotonic ordering across real workloads on Apple M4 Base 16 GB
        XCTAssertGreaterThan(hollow.predictedAvgFPS, overcooked.predictedAvgFPS)
        XCTAssertGreaterThan(overcooked.predictedAvgFPS, itTakesTwo.predictedAvgFPS)
        XCTAssertGreaterThan(itTakesTwo.predictedAvgFPS, rdr2.predictedAvgFPS)
        XCTAssertGreaterThan(rdr2.predictedAvgFPS, wukong.predictedAvgFPS)
        XCTAssertEqual(siege.verdict, .unsupported)
        XCTAssertEqual(siege.predictedAvgFPS, 0)
        XCTAssertEqual(siege.primaryBottleneck, .antiCheat)

        // Overcooked! 2 hits realistic ~88-96 FPS 1440p range (distinct from Hollow Knight & It Takes Two)
        XCTAssertGreaterThanOrEqual(overcooked.predictedAvgFPS, 84)
        XCTAssertLessThanOrEqual(overcooked.predictedAvgFPS, 102)
        XCTAssertEqual(overcooked.recommendedResolution, "1440p")

        // Improved offline fallback scales smoothly by real install size (no flat 0.25 clamp)
        let dSmall = PlayabilityEngine.fallbackComputeDemand(forSizeGB: 0.8)
        let d2GB = PlayabilityEngine.fallbackComputeDemand(forSizeGB: 2.0)
        let d8GB = PlayabilityEngine.fallbackComputeDemand(forSizeGB: 8.0)
        let d25GB = PlayabilityEngine.fallbackComputeDemand(forSizeGB: 25.0)
        let d55GB = PlayabilityEngine.fallbackComputeDemand(forSizeGB: 55.0)
        let d90GB = PlayabilityEngine.fallbackComputeDemand(forSizeGB: 90.0)
        XCTAssertLessThan(dSmall, d2GB)
        XCTAssertLessThan(d2GB, d8GB)
        XCTAssertLessThan(d8GB, d25GB)
        XCTAssertLessThan(d25GB, d55GB)
        XCTAssertLessThan(d55GB, d90GB)

        let unprofiledTiny = PlayabilityEngine.evaluate(game: dummyItem("998001", "Tiny Indie", size: "0.8 GB"), hardware: m4Base16)
        let unprofiledMid = PlayabilityEngine.evaluate(game: dummyItem("998002", "Mid Action", size: "18.0 GB"), hardware: m4Base16)
        let unprofiledHuge = PlayabilityEngine.evaluate(game: dummyItem("998003", "Huge Open World", size: "95.0 GB"), hardware: m4Base16)
        XCTAssertGreaterThan(unprofiledTiny.predictedAvgFPS, unprofiledMid.predictedAvgFPS)
        XCTAssertGreaterThan(unprofiledMid.predictedAvgFPS, unprofiledHuge.predictedAvgFPS)

        // Zero em dashes across all touched files in this fix
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        for rel in [
            "Sources/SteaMetalCore/SteamStoreSpecService.swift",
            "Sources/SteaMetalCore/PlayabilityEngine.swift",
            "Sources/SteaMetalCore/GameLibraryItem.swift",
            "Sources/SteaMetalCore/AllGamesLibraryView.swift",
            "Sources/SteaMetalCore/SteamLibrarySyncService.swift",
            "Sources/SteaMetalCore/RootFlowView.swift",
            "Tests/SteaMetalTests/SteaMetalTests.swift"
        ] {
            let contents = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    // MARK: - 41. Locked 03 Dead-Center Primary CTA Hero Bar, Install Download Glyph & Long Title Fit

    func testHeroBarDeadCenterSpecDownloadGlyphBoundsAndRemovedInfoClutter() throws {
        // 1. Grid-locked wing symmetry & long-title scale constants
        XCTAssertEqual(MinimalSymmetricHeroBarSpec.wingWidth, 112.0, accuracy: 1e-6)
        XCTAssertEqual(MinimalSymmetricHeroBarSpec.wingSpacing, 12.0, accuracy: 1e-6)
        XCTAssertEqual(MinimalSymmetricHeroBarSpec.rightWingInnerSpacing, 10.0, accuracy: 1e-6)
        XCTAssertEqual(MinimalSymmetricHeroBarSpec.titleFontSize, 42.0, accuracy: 1e-6)
        XCTAssertEqual(MinimalSymmetricHeroBarSpec.titleMaxWidth, 840.0, accuracy: 1e-6)
        XCTAssertEqual(MinimalSymmetricHeroBarSpec.titleHorizontalPadding, 44.0, accuracy: 1e-6)
        XCTAssertEqual(MinimalSymmetricHeroBarSpec.titleMinimumScaleFactor, 0.62, accuracy: 1e-6)

        // 2. HeroDownloadGlyph vector path bounds inside 24x24 unit frame
        let downloadBounds = HeroDownloadGlyph().path(in: CGRect(x: 0, y: 0, width: 24, height: 24)).boundingRect
        XCTAssertEqual(downloadBounds.minX, 5.2, accuracy: 0.05)
        XCTAssertEqual(downloadBounds.maxX, 18.8, accuracy: 0.05)
        XCTAssertEqual(downloadBounds.minY, 4.5, accuracy: 0.05)
        XCTAssertEqual(downloadBounds.maxY, 19.0, accuracy: 0.05)

        // 3. Removed (i) info button & whisper tray + zero em dashes across touched files
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let heroSrc = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/SteaMetalCore/MinimalSymmetricHeroBarView.swift"),
            encoding: .utf8
        )
        XCTAssertFalse(heroSrc.contains("HeroInfoCircleGlyph"))
        XCTAssertFalse(heroSrc.contains("infoWhisperTray"))

        for rel in [
            "Sources/SteaMetalCore/MinimalSymmetricHeroBarView.swift",
            "Sources/SteaMetalCore/HomeStageView.swift",
            "Sources/SteaMetalSnapshots/main.swift",
            "Tests/SteaMetalTests/SteaMetalTests.swift"
        ] {
            let contents = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    // MARK: - 42. Universal Multi-Monitor Responsive Scaling, Edge-Pinned Header & Full Overlay Blur

    func testMultiMonitorViewportScalingOverlayBlurAndZeroEmDashes() throws {
        let compact = SteaMetalViewport(size: CGSize(width: 880, height: 620))
        let desktopDefault = SteaMetalViewport(size: CGSize(width: 1200, height: 780))
        let laptop14 = SteaMetalViewport(size: CGSize(width: 1440, height: 900))
        let ultrawide34 = SteaMetalViewport(size: CGSize(width: 2560, height: 1080))
        let studio5K = SteaMetalViewport(size: CGSize(width: 2560, height: 1440))

        // Exact 1.0x reference baselines
        XCTAssertEqual(desktopDefault.scale, 1.0, accuracy: 1e-6)
        XCTAssertEqual(laptop14.consoleScale, 1.0, accuracy: 1e-6)

        // Monotonic scale & consoleScale across display tiers
        XCTAssertLessThan(compact.scale, desktopDefault.scale)
        XCTAssertLessThan(desktopDefault.scale, laptop14.scale)
        XCTAssertLessThanOrEqual(laptop14.scale, ultrawide34.scale)
        XCTAssertLessThanOrEqual(ultrawide34.scale, studio5K.scale)

        XCTAssertLessThan(compact.consoleScale, laptop14.consoleScale)
        XCTAssertLessThan(laptop14.consoleScale, ultrawide34.consoleScale)
        XCTAssertLessThan(ultrawide34.consoleScale, studio5K.consoleScale)

        // Monotonic container & drawer widths
        XCTAssertLessThan(compact.headerMaxWidth, desktopDefault.headerMaxWidth)
        XCTAssertLessThan(desktopDefault.headerMaxWidth, laptop14.headerMaxWidth)
        XCTAssertLessThan(laptop14.headerMaxWidth, studio5K.headerMaxWidth)
        XCTAssertEqual(studio5K.headerMaxWidth, 1840.0, accuracy: 1e-6)

        XCTAssertLessThan(compact.contentMaxWidth, desktopDefault.contentMaxWidth)
        XCTAssertLessThan(desktopDefault.contentMaxWidth, laptop14.contentMaxWidth)
        XCTAssertLessThan(laptop14.contentMaxWidth, studio5K.contentMaxWidth)
        XCTAssertEqual(studio5K.contentMaxWidth, 1680.0, accuracy: 1e-6)

        XCTAssertLessThan(compact.drawerWidth, studio5K.drawerWidth)
        XCTAssertGreaterThanOrEqual(compact.drawerWidth, 300.0)

        // Responsive All Games column breakpoints (2..6 columns)
        XCTAssertEqual(SteaMetalViewport.allGamesColumns(for: 620), 2)
        XCTAssertEqual(SteaMetalViewport.allGamesColumns(for: 840), 3)
        XCTAssertEqual(SteaMetalViewport.allGamesColumns(for: 1200), 4)
        XCTAssertEqual(SteaMetalViewport.allGamesColumns(for: 1540), 5)
        XCTAssertEqual(SteaMetalViewport.allGamesColumns(for: 1840), 6)

        // Sparse Console shelf tile width equals exact 1/6th usable monitor width across displays
        for vp in [compact, laptop14, ultrawide34, studio5K] {
            let expectedTileW = max(120, (vp.size.width - vp.consoleEdgePadding * 2 - 5 * vp.consoleShelfSpacing) / 6.0)
            XCTAssertEqual(vp.consoleShelfTileWidth(forCount: 3), expectedTileW, accuracy: 1e-6)
        }

        // Height-and-width-aware Carousel card sizing preserves exact 16:9 ratio & scales monotonically
        let expectedRatio = CarouselLayoutEngine.maxCardWidth / CarouselLayoutEngine.maxCardHeight
        let sizes = [compact, desktopDefault, laptop14, ultrawide34, studio5K].map {
            CarouselLayoutEngine.cardSize(forViewportSize: $0.size)
        }
        for card in sizes {
            XCTAssertEqual(card.width / card.height, expectedRatio, accuracy: 0.002)
        }
        XCTAssertLessThan(sizes[0].width, sizes[1].width)
        XCTAssertLessThan(sizes[1].width, sizes[2].width)
        XCTAssertLessThan(sizes[2].width, sizes[4].width)

        // Centered modals (Controller Tester 960x560 & Playability Sheet 680x446) NEVER exceed compact viewport bounds
        let testerBase = CGSize(width: 960, height: 560)
        let playabilityBase = CGSize(
            width: PlayabilityReportSheetView.windowWidth,
            height: PlayabilityReportSheetView.windowHeight
        )
        let compactAudit = SteaMetalViewport(size: CGSize(width: 920, height: 640))
        for vp in [compact, compactAudit, desktopDefault, studio5K] {
            let testerFit = vp.modalFitScale(baseSize: testerBase)
            XCTAssertLessThanOrEqual(testerBase.width * testerFit, vp.size.width - 48 + 0.5)
            XCTAssertLessThanOrEqual(testerBase.height * testerFit, vp.size.height - 48 + 0.5)

            let sheetFit = vp.modalFitScale(baseSize: playabilityBase)
            XCTAssertLessThanOrEqual(playabilityBase.width * sheetFit, vp.size.width - 48 + 0.5)
            XCTAssertLessThanOrEqual(playabilityBase.height * sheetFit, vp.size.height - 48 + 0.5)
        }
        XCTAssertGreaterThan(studio5K.modalFitScale(baseSize: testerBase), desktopDefault.modalFitScale(baseSize: testerBase))

        // Header edge pinning + full-viewport overlay blur + zero em dashes across every touched file
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        let homeStageSrc = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/SteaMetalCore/HomeStageView.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(homeStageSrc.contains(".blur(radius: hasDesktopOverlay ? 18 : 0)"))
        XCTAssertTrue(homeStageSrc.contains(".blur(radius: hasConsoleOverlay ? 18 : 0)"))
        XCTAssertTrue(homeStageSrc.contains(".frame(maxWidth: .infinity)"))

        for rel in [
            "Sources/SteaMetalCore/SteaMetalViewport.swift",
            "Sources/SteaMetalCore/CarouselLayoutMath.swift",
            "Sources/SteaMetalCore/CenterStageCarouselView.swift",
            "Sources/SteaMetalCore/MinimalSymmetricHeroBarView.swift",
            "Sources/SteaMetalCore/AllGamesLibraryView.swift",
            "Sources/SteaMetalCore/PerformanceStageView.swift",
            "Sources/SteaMetalCore/SystemStageView.swift",
            "Sources/SteaMetalCore/ConsoleModeView.swift",
            "Sources/SteaMetalCore/HomeHeaderView.swift",
            "Sources/SteaMetalCore/HomeStageView.swift",
            "Sources/SteaMetalCore/RootFlowView.swift",
            "Sources/SteaMetalCore/WelcomeView.swift",
            "Sources/SteaMetalCore/SignInView.swift",
            "Sources/SteaMetalApp/SteaMetalApp.swift",
            "Sources/SteaMetalSnapshots/main.swift",
            "Tests/SteaMetalTests/SteaMetalTests.swift"
        ] {
            let contents = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    // MARK: - 43. Unreported Controller Battery Resolution, Home Gesture Deferral & Select+Start Console Chord

    @MainActor
    func testControllerBatteryResolutionSelectStartComboAndZeroEmDashes() throws {
        // 1. Pure battery resolver never produces fake red 0% on unreported firmware
        XCTAssertNil(ControllerHubModel.resolveBatteryPercent(level: 0.0, state: .unknown, isWired: false))
        XCTAssertNil(ControllerHubModel.resolveBatteryPercent(level: -1.0, state: .unknown, isWired: false))
        XCTAssertNil(ControllerHubModel.resolveBatteryPercent(level: 0.0, state: .discharging, isWired: false))
        XCTAssertEqual(ControllerHubModel.resolveBatteryPercent(level: 0.84, state: .discharging, isWired: false), 84)
        XCTAssertEqual(ControllerHubModel.resolveBatteryPercent(level: 0.50, state: .charging, isWired: false), 50)
        XCTAssertEqual(ControllerHubModel.resolveBatteryPercent(level: 1.0, state: .full, isWired: false), 100)
        XCTAssertNil(ControllerHubModel.resolveBatteryPercent(level: 0.84, state: .discharging, isWired: true))

        // 2. Select + Start (View + Menu) chord dispatches toggleConsoleMode without firing info
        let hub = ControllerHubModel(initialDevices: [
            ConnectedControllerDevice(id: "evofox-1", kind: .xbox, name: "Xbox Wireless", connection: .bluetooth, batteryPercent: nil)
        ])
        var commands: [ControllerNavCommand] = []
        hub.onNavCommand = { cmd in commands.append(cmd) }

        // Staggered press: hold Select (.options), then press Start (.menu)
        hub.ingestLiveFrame(
            deviceID: "evofox-1",
            timestampNs: 1_000_000,
            pressed: [.options],
            leftStick: .init(),
            rightStick: .init(),
            leftTrigger: 0,
            rightTrigger: 0
        )
        XCTAssertTrue(commands.isEmpty)

        hub.ingestLiveFrame(
            deviceID: "evofox-1",
            timestampNs: 20_000_000,
            pressed: [.options, .menu],
            leftStick: .init(),
            rightStick: .init(),
            leftTrigger: 0,
            rightTrigger: 0
        )
        XCTAssertEqual(commands, [.toggleConsoleMode])

        // Release both, then simultaneous Select + Start press in a single frame
        commands.removeAll()
        hub.ingestLiveFrame(
            deviceID: "evofox-1",
            timestampNs: 40_000_000,
            pressed: [],
            leftStick: .init(),
            rightStick: .init(),
            leftTrigger: 0,
            rightTrigger: 0
        )
        hub.ingestLiveFrame(
            deviceID: "evofox-1",
            timestampNs: 60_000_000,
            pressed: [.options, .menu],
            leftStick: .init(),
            rightStick: .init(),
            leftTrigger: 0,
            rightTrigger: 0
        )
        XCTAssertEqual(commands, [.toggleConsoleMode])

        // Release both, then solo Start (.menu) still fires .info cleanly
        commands.removeAll()
        hub.ingestLiveFrame(
            deviceID: "evofox-1",
            timestampNs: 80_000_000,
            pressed: [],
            leftStick: .init(),
            rightStick: .init(),
            leftTrigger: 0,
            rightTrigger: 0
        )
        hub.ingestLiveFrame(
            deviceID: "evofox-1",
            timestampNs: 100_000_000,
            pressed: [.menu],
            leftStick: .init(),
            rightStick: .init(),
            leftTrigger: 0,
            rightTrigger: 0
        )
        XCTAssertEqual(commands, [.info])

        // 3. Zero em dashes across all touched files
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        for rel in [
            "Sources/SteaMetalCore/ControllerNavigationEngine.swift",
            "Sources/SteaMetalCore/ConsoleModeView.swift",
            "Sources/SteaMetalCore/ControllerTesterWindowView.swift",
            "Tests/SteaMetalTests/SteaMetalTests.swift"
        ] {
            let contents = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    func testZeroClickHomeKeyActionMapping() throws {
        // 1. Hardware arrow keys include .numericPad and .function flags on macOS and must work cleanly
        let arrowFlags: NSEvent.ModifierFlags = [.numericPad, .function]
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 123, characters: nil, charactersIgnoringModifiers: nil, modifierFlags: arrowFlags, isEditingText: false),
            .leftArrow
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 124, characters: nil, charactersIgnoringModifiers: nil, modifierFlags: arrowFlags, isEditingText: false),
            .rightArrow
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 125, characters: nil, charactersIgnoringModifiers: nil, modifierFlags: arrowFlags, isEditingText: false),
            .downArrow
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 126, characters: nil, charactersIgnoringModifiers: nil, modifierFlags: arrowFlags, isEditingText: false),
            .upArrow
        )

        // 2. Literal < and > keys also step left and right when not typing in a text field
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 43, characters: "<", charactersIgnoringModifiers: ",", modifierFlags: [.shift], isEditingText: false),
            .leftArrow
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 47, characters: ">", charactersIgnoringModifiers: ".", modifierFlags: [.shift], isEditingText: false),
            .rightArrow
        )

        // 3. Return, numpad Enter, Escape, Console toggle, and single-key shortcuts work even with Caps Lock active
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 36, characters: "\r", charactersIgnoringModifiers: "\r", modifierFlags: [.capsLock], isEditingText: false),
            .returnKey
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 76, characters: "\u{3}", charactersIgnoringModifiers: "\u{3}", modifierFlags: [.numericPad], isEditingText: false),
            .returnKey
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 53, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", modifierFlags: [], isEditingText: false),
            .escape
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 8, characters: "C", charactersIgnoringModifiers: "c", modifierFlags: [.command, .shift], isEditingText: false),
            .toggleConsoleMode
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 33, characters: "[", charactersIgnoringModifiers: "[", modifierFlags: [], isEditingText: false),
            .previousConsoleTab
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 30, characters: "]", charactersIgnoringModifiers: "]", modifierFlags: [], isEditingText: false),
            .nextConsoleTab
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 44, characters: "/", charactersIgnoringModifiers: "/", modifierFlags: [], isEditingText: false),
            .openAllGames
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 34, characters: "i", charactersIgnoringModifiers: "i", modifierFlags: [.capsLock], isEditingText: false),
            .openCheck
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 46, characters: "m", charactersIgnoringModifiers: "m", modifierFlags: [], isEditingText: false),
            .openConsoleMenu
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 8, characters: "c", charactersIgnoringModifiers: "c", modifierFlags: [], isEditingText: false),
            .toggleControllers
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 45, characters: "n", charactersIgnoringModifiers: "n", modifierFlags: [], isEditingText: false),
            .toggleNotifications
        )

        // 4. Editing text (e.g. All Games Search) passes through arrows, letters, <, >, and Return untouched; Escape still works
        XCTAssertNil(
            HomeKeyAction.from(keyCode: 123, characters: nil, charactersIgnoringModifiers: nil, modifierFlags: arrowFlags, isEditingText: true)
        )
        XCTAssertNil(
            HomeKeyAction.from(keyCode: 43, characters: "<", charactersIgnoringModifiers: ",", modifierFlags: [.shift], isEditingText: true)
        )
        XCTAssertNil(
            HomeKeyAction.from(keyCode: 8, characters: "c", charactersIgnoringModifiers: "c", modifierFlags: [], isEditingText: true)
        )
        XCTAssertNil(
            HomeKeyAction.from(keyCode: 36, characters: "\r", charactersIgnoringModifiers: "\r", modifierFlags: [], isEditingText: true)
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 53, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", modifierFlags: [], isEditingText: true),
            .escape
        )

        // 5. Standard macOS shortcuts (Cmd+Q, Cmd+W, Cmd+C, Shift+Cmd+S) are never hijacked
        XCTAssertNil(
            HomeKeyAction.from(keyCode: 12, characters: "q", charactersIgnoringModifiers: "q", modifierFlags: [.command], isEditingText: false)
        )
        XCTAssertNil(
            HomeKeyAction.from(keyCode: 13, characters: "w", charactersIgnoringModifiers: "w", modifierFlags: [.command], isEditingText: false)
        )
        XCTAssertNil(
            HomeKeyAction.from(keyCode: 8, characters: "c", charactersIgnoringModifiers: "c", modifierFlags: [.command], isEditingText: false)
        )
        XCTAssertNil(
            HomeKeyAction.from(keyCode: 1, characters: "S", charactersIgnoringModifiers: "s", modifierFlags: [.command, .shift], isEditingText: false)
        )

        // 6. Zero em dashes across touched keyboard focus files
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        for rel in [
            "Sources/SteaMetalCore/HomeStageView.swift",
            "Sources/SteaMetalCore/CenterStageCarouselView.swift",
            "Sources/SteaMetalApp/SteaMetalApp.swift",
            "Tests/SteaMetalTests/SteaMetalTests.swift"
        ] {
            let contents = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    // MARK: - 45. Size-Only Uninstalled Cards, Full Console Library Shelf, Drawer Header Clarity & Home Logo

    @MainActor
    func testSizeOnlyUninstalledEyebrowFullConsoleShelfWrappingAndZeroEmDashes() throws {
        let baseCover = GameLibraryCatalog.defaultGames(resolveLocalArt: false)[0].cover

        // 1. Uninstalled gridEyebrowLine renders size only (or empty string when size is unknown), never "Owned"
        let sizedUninstalled = GameLibraryItem(
            id: "20920",
            title: "The Witcher 2",
            installed: false,
            tag: "Owned",
            fpsLabel: "84 FPS",
            engineLabel: "DXMT + MSync",
            resolutionLabel: "1440p",
            sizeLabel: "25.0 GB",
            playedDetail: "Not installed",
            metaSummary: "25.0 GB",
            cover: baseCover
        )
        XCTAssertEqual(sizedUninstalled.gridEyebrowLine, "25.0 GB")
        XCTAssertFalse(sizedUninstalled.gridEyebrowLine.contains("Owned"))
        XCTAssertEqual(sizedUninstalled.infoSummary, "25.0 GB · DXMT + MSync · 84 FPS")

        let unknownSizeUninstalled = GameLibraryItem(
            id: "999201",
            title: "Cloud Only Title",
            installed: false,
            tag: "Owned",
            fpsLabel: "60 FPS",
            engineLabel: "DXMT + MSync",
            resolutionLabel: "1080p",
            sizeLabel: "Steam Library",
            playedDetail: "Not installed",
            metaSummary: "",
            cover: baseCover
        )
        XCTAssertEqual(unknownSizeUninstalled.gridEyebrowLine, "")
        XCTAssertFalse(unknownSizeUninstalled.gridEyebrowLine.contains("Owned"))
        XCTAssertEqual(unknownSizeUninstalled.infoSummary, "DXMT + MSync · 60 FPS")

        let enrichedWithSize = unknownSizeUninstalled.withPlayabilityEnrichment(
            fpsLabel: "90 FPS",
            engineLabel: "DXMT + MSync",
            resolutionLabel: "1440p",
            sizeLabel: "18.5 GB"
        )
        XCTAssertEqual(enrichedWithSize.metaSummary, "18.5 GB")
        XCTAssertEqual(enrichedWithSize.gridEyebrowLine, "18.5 GB")

        let enrichedStillUnknown = unknownSizeUninstalled.withPlayabilityEnrichment(
            fpsLabel: "60 FPS",
            engineLabel: "DXMT + MSync",
            resolutionLabel: "1080p",
            sizeLabel: nil
        )
        XCTAssertEqual(enrichedStillUnknown.metaSummary, "")
        XCTAssertEqual(enrichedStillUnknown.gridEyebrowLine, "")

        // 2. Console Mode shelf navigation wraps cleanly across all 20 games (not truncated at 6!)
        let twentyGames: [GameLibraryItem] = (0..<20).map { i in
            GameLibraryItem(
                id: "\(1000 + i)",
                title: "Game \(i + 1)",
                installed: i < 8,
                tag: i < 8 ? "Metal" : "Owned",
                fpsLabel: "60 FPS",
                engineLabel: "DXMT + MSync",
                resolutionLabel: "1080p",
                sizeLabel: "\(10 + i).0 GB",
                playedDetail: i < 8 ? "Played today" : "Not installed",
                metaSummary: i < 8 ? "DXMT + MSync · 60 FPS" : "\(10 + i).0 GB",
                cover: baseCover
            )
        }
        let model = AppFlowModel(games: twentyGames, initialBeat: .home)
        model.consoleMode.isActive = true
        model.activeGameIndex = 5

        // Stepping right past index 5 advances to 6..19 and wraps 19 -> 0
        for expected in 6..<20 {
            model.handleControllerCommand(.moveRight)
            XCTAssertEqual(model.activeGameIndex, expected)
        }
        model.handleControllerCommand(.moveRight)
        XCTAssertEqual(model.activeGameIndex, 0)

        // Stepping left from 0 wraps cleanly to 19
        model.handleControllerCommand(.moveLeft)
        XCTAssertEqual(model.activeGameIndex, 19)

        // Snapshot sliding window stays exactly 6 tiles wide and always contains activeIndex
        for idx in 0..<20 {
            let window = ConsoleModeSpec.snapshotShelfWindow(gamesCount: 20, activeIndex: idx)
            XCTAssertEqual(window.count, ConsoleModeSpec.shelfVisibleCount)
            XCTAssertTrue(window.contains(idx))
        }
        XCTAssertEqual(ConsoleModeSpec.snapshotShelfWindow(gamesCount: 4, activeIndex: 2), 0..<4)

        // 3. Zero em dashes across all touched files in this batch
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        for rel in [
            "Sources/SteaMetalCore/HomeHeaderView.swift",
            "Sources/SteaMetalCore/HomeStageView.swift",
            "Sources/SteaMetalCore/GameLibraryItem.swift",
            "Sources/SteaMetalCore/SteamLibrarySyncService.swift",
            "Sources/SteaMetalCore/AllGamesLibraryView.swift",
            "Sources/SteaMetalCore/ConsoleModeView.swift",
            "Sources/SteaMetalCore/RootFlowView.swift",
            "Sources/SteaMetalCore/MinimalSymmetricHeroBarView.swift",
            "Tests/SteaMetalTests/SteaMetalTests.swift"
        ] {
            let contents = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    // MARK: - 46. Locked 03 Lucide Fine Line Monochrome System Tab, Perimeter Trace & Appearance Preference

    @MainActor
    func testSystemTabMonochromePrecisionCleanHeadlineDirectEngineSelectAndZeroEmDashes() throws {
        // 1. Clean hardware headline removes duplicate chip suffix already listed in the hardware ledger
        XCTAssertEqual(
            SystemStageView.cleanDeviceHeadline(from: "MacBook Pro 14\" (M4)", chipName: "Apple M4"),
            "MacBook Pro 14\""
        )
        XCTAssertEqual(
            SystemStageView.cleanDeviceHeadline(from: "MacBook Pro 16\" (M4 Max)", chipName: "Apple M4 Max"),
            "MacBook Pro 16\""
        )
        XCTAssertEqual(
            SystemStageView.cleanDeviceHeadline(from: "Mac mini (M3 Pro)", chipName: "Apple M3 Pro"),
            "Mac mini"
        )
        XCTAssertEqual(
            SystemStageView.cleanDeviceHeadline(from: "MacBook Air 13\"", chipName: "Apple M4"),
            "MacBook Air 13\""
        )

        // 2. Canonical segmented Graphics Engine options order (Auto | DXMT | D3DMetal)
        XCTAssertEqual(SystemStageView.engineOptions.map(\.label), ["Auto", "DXMT", "D3DMetal"])
        XCTAssertEqual(SystemStageView.engineOptions.map(\.engine), [.autoMetal, .dxmt, .d3dMetal4])

        // 3. Direct graphics engine selection updates AppFlowModel without blind cycling
        let model = AppFlowModel(games: GameLibraryCatalog.defaultGames(resolveLocalArt: false), initialBeat: .home)
        XCTAssertEqual(model.consoleMode.graphicsEngine, .autoMetal)
        model.selectGraphicsEngine(.dxmt)
        XCTAssertEqual(model.consoleMode.graphicsEngine, .dxmt)
        model.selectGraphicsEngine(.d3dMetal4)
        XCTAssertEqual(model.consoleMode.graphicsEngine, .d3dMetal4)
        model.selectGraphicsEngine(.autoMetal)
        XCTAssertEqual(model.consoleMode.graphicsEngine, .autoMetal)

        // 4. SteaMetalAppearancePreference resolves System / Dark / Light cleanly
        XCTAssertEqual(SteaMetalAppearancePreference.system.resolvedAppearance(systemIsDark: true), .dark)
        XCTAssertEqual(SteaMetalAppearancePreference.system.resolvedAppearance(systemIsDark: false), .light)
        XCTAssertEqual(SteaMetalAppearancePreference.dark.resolvedAppearance(systemIsDark: false), .dark)
        XCTAssertEqual(SteaMetalAppearancePreference.light.resolvedAppearance(systemIsDark: true), .light)
        XCTAssertNil(SteaMetalAppearancePreference.system.preferredColorScheme)
        XCTAssertEqual(SteaMetalAppearancePreference.dark.preferredColorScheme, .dark)
        XCTAssertEqual(SteaMetalAppearancePreference.light.preferredColorScheme, .light)

        XCTAssertEqual(model.appearancePreference, .dark)
        model.selectAppearancePreference(.system, systemIsDark: false)
        XCTAssertEqual(model.appearancePreference, .system)
        XCTAssertEqual(model.appearance, .light)
        model.selectAppearancePreference(.system, systemIsDark: true)
        XCTAssertEqual(model.appearance, .dark)
        model.selectAppearancePreference(.light, systemIsDark: true)
        XCTAssertEqual(model.appearancePreference, .light)
        XCTAssertEqual(model.appearance, .light)
        // Switching back from Light -> System when macOS is in Dark Mode restores Dark immediately
        model.selectAppearancePreference(.system, systemIsDark: true)
        XCTAssertEqual(model.appearancePreference, .system)
        XCTAssertEqual(model.appearance, .dark)

        // True macOS global AppleInterfaceStyle parser (unaffected by in-app preferredColorScheme)
        XCTAssertTrue(SteaMetalSystemAppearance.parseOSIsDarkMode(appleInterfaceStyle: "Dark"))
        XCTAssertTrue(SteaMetalSystemAppearance.parseOSIsDarkMode(appleInterfaceStyle: "dark"))
        XCTAssertFalse(SteaMetalSystemAppearance.parseOSIsDarkMode(appleInterfaceStyle: nil))
        XCTAssertFalse(SteaMetalSystemAppearance.parseOSIsDarkMode(appleInterfaceStyle: "Light"))

        // 5. Pure monochrome update readouts: clean "v0.4.0-beta" (no "available"), empty status for Restart (no "Ready to restart")
        let upToDate = SystemStageView.resolveUpdateDisplay(checkerStatus: .idle, stageOverride: .current)
        XCTAssertEqual(upToDate.statusText, "Up to date")
        XCTAssertEqual(upToDate.actionTitle, "Check")
        XCTAssertFalse(upToDate.isBlueStatus)
        XCTAssertFalse(upToDate.isBluePill)

        let dummyRelease = ReleaseUpdateInfo(
            version: SteaMetalVersion(major: 0, minor: 4, patch: 0, prerelease: "beta"),
            tagName: "v0.4.0-beta",
            title: "SteaMetal 0.4.0-beta",
            releaseNotes: "",
            downloadURL: URL(string: "https://example.com/SteaMetal.dmg")!
        )
        let available = SystemStageView.resolveUpdateDisplay(
            checkerStatus: .updateAvailable(dummyRelease),
            stageOverride: nil
        )
        XCTAssertEqual(available.statusText, "v0.4.0-beta")
        XCTAssertFalse(available.statusText.lowercased().contains("available"))
        XCTAssertEqual(available.actionTitle, "Update")
        XCTAssertTrue(available.isBlueStatus)
        XCTAssertTrue(available.isBluePill)

        let downloading = SystemStageView.resolveUpdateDisplay(
            checkerStatus: .downloading(dummyRelease, progress: 0.42),
            stageOverride: nil
        )
        XCTAssertEqual(downloading.statusText, "42%")
        XCTAssertEqual(downloading.actionTitle, "Updating")
        XCTAssertTrue(downloading.isTracing)
        XCTAssertTrue(downloading.isBluePill)

        let staged = SystemStageView.resolveUpdateDisplay(
            checkerStatus: .staged(dummyRelease, stagedAppURL: URL(fileURLWithPath: "/tmp/SteaMetal.app")),
            stageOverride: nil
        )
        XCTAssertEqual(staged.statusText, "")
        XCTAssertEqual(staged.actionTitle, "Restart")
        XCTAssertFalse(staged.isTracing)

        // 6. Shader cache numeric GB parsing for fast tabular drain countdown + Lucide glyph path bounds
        XCTAssertEqual(SystemStageView.parseShaderCacheGB(from: "2.4 GB"), 2.4, accuracy: 0.001)
        XCTAssertEqual(SystemStageView.parseShaderCacheGB(from: "0.0 GB"), 0.0, accuracy: 0.001)
        XCTAssertEqual(SystemStageView.parseShaderCacheGB(from: "512 MB"), 0.5, accuracy: 0.001)
        XCTAssertEqual(SystemStageView.formatShaderCacheGB(2.4), "2.4 GB")
        XCTAssertEqual(SystemStageView.formatShaderCacheGB(0.0), "0.0 GB")

        let unitRect = CGRect(x: 0, y: 0, width: 24, height: 24)
        XCTAssertFalse(LucideLaptopMinimalShape().path(in: unitRect).isEmpty)
        XCTAssertFalse(LucideMoonStarShape().path(in: unitRect).isEmpty)
        XCTAssertFalse(LucideSunShape().path(in: unitRect).isEmpty)

        // 7. Zero em dashes across all touched System 03 files
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        for rel in [
            "Sources/SteaMetalCore/Theme.swift",
            "Sources/SteaMetalCore/SystemStageView.swift",
            "Sources/SteaMetalCore/HomeStageView.swift",
            "Sources/SteaMetalCore/RootFlowView.swift",
            "Tests/SteaMetalTests/SteaMetalTests.swift"
        ] {
            let contents = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    // MARK: - 47. Locked 01 Expected FPS 3D Flip Preset Matrix (Ghost Reset + Matte Done)

    func testPlayabilityPresetMatrixMonotonicZeroDotAndZeroEmDashes() throws {
        // 1. Canonical 4-stop Resolution & Quality tube labels and dimensions
        XCTAssertEqual(PlayabilityResolutionTarget.allCases.map(\.tubeLabel), ["720p", "HD", "2K", "4K"])
        XCTAssertEqual(PlayabilityResolutionTarget.allCases.map(\.dimensionsLabel), ["1280x720", "1920x1080", "2560x1440", "3840x2160"])
        XCTAssertEqual(PlayabilityQualityTarget.allCases.map(\.tubeLabel), ["Low", "Med", "High", "Ultra"])

        let m4 = MacHardwareSpec.presetM4Base16GB()
        let m1 = MacHardwareSpec.presetM1Base8GB()
        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        let itTakesTwo = try XCTUnwrap(games.first(where: { $0.id == "1426210" }))
        let cyberpunk = try XCTUnwrap(games.first(where: { $0.id == "1091500" }))

        // 2. Strict monotonicity across all 16 (Resolution x Quality) presets on M4 & M1
        for hw in [m4, m1] {
            for game in [itTakesTwo, cyberpunk] {
                for qual in PlayabilityQualityTarget.allCases {
                    var prevAvg = Int.max
                    var prevLow1 = Int.max
                    for res in PlayabilityResolutionTarget.allCases {
                        let rep = PlayabilityEngine.evaluate(game: game, hardware: hw, resolution: res, quality: qual)
                        XCTAssertLessThanOrEqual(rep.predictedAvgFPS, prevAvg, "\(game.title) \(hw.chipName) \(qual) \(res) avgFPS must not increase with resolution")
                        XCTAssertLessThanOrEqual(rep.predictedLow1PctFPS, prevLow1, "\(game.title) \(hw.chipName) \(qual) \(res) low1 must not increase with resolution")
                        XCTAssertFalse(rep.graphicsPresetLabel.contains("·"), "graphicsPresetLabel must not contain a middot")
                        XCTAssertEqual(rep.graphicsPresetLabel, "\(res.shortLabel) \(qual.displayLabel)")
                        prevAvg = rep.predictedAvgFPS
                        prevLow1 = rep.predictedLow1PctFPS
                    }
                }

                for res in PlayabilityResolutionTarget.allCases {
                    var prevAvg = Int.max
                    var prevLow1 = Int.max
                    for qual in PlayabilityQualityTarget.allCases {
                        let rep = PlayabilityEngine.evaluate(game: game, hardware: hw, resolution: res, quality: qual)
                        XCTAssertLessThanOrEqual(rep.predictedAvgFPS, prevAvg, "\(game.title) \(hw.chipName) \(res) \(qual) avgFPS must not increase with quality")
                        XCTAssertLessThanOrEqual(rep.predictedLow1PctFPS, prevLow1, "\(game.title) \(hw.chipName) \(res) \(qual) low1 must not increase with quality")
                        prevAvg = rep.predictedAvgFPS
                        prevLow1 = rep.predictedLow1PctFPS
                    }
                }
            }
        }

        // 3. Meaningful headroom spread across 720p Low vs 1080p High vs 4K Ultra on M4 Base
        let itt720Low = PlayabilityEngine.evaluate(game: itTakesTwo, hardware: m4, resolution: .hd720, quality: .low)
        let itt1080High = PlayabilityEngine.evaluate(game: itTakesTwo, hardware: m4, resolution: .hd1080, quality: .high)
        let itt4kUltra = PlayabilityEngine.evaluate(game: itTakesTwo, hardware: m4, resolution: .uhd4k, quality: .ultra)
        XCTAssertGreaterThan(itt720Low.predictedAvgFPS, itt1080High.predictedAvgFPS)
        XCTAssertGreaterThan(itt1080High.predictedAvgFPS, itt4kUltra.predictedAvgFPS)
        XCTAssertEqual(itt1080High.graphicsPresetLabel, "1080p High")
        XCTAssertEqual(itt4kUltra.graphicsPresetLabel, "4K Ultra")

        // 4. Default auto-recommended evaluation also emits clean dot-free preset label
        let defaultReport = PlayabilityEngine.evaluate(game: itTakesTwo, hardware: m4)
        XCTAssertFalse(defaultReport.graphicsPresetLabel.contains("·"))

        // 5. Kernel anti-cheat games remain blocked across preset selections
        let apexProfile = try XCTUnwrap(PlayabilityEngine.knownProfile(for: "1172470"))
        let apexBlocked = PlayabilityEngine.evaluate(profile: apexProfile, hardware: m4, resolution: .hd720, quality: .low)
        XCTAssertEqual(apexBlocked.verdict, .unsupported)
        XCTAssertEqual(apexBlocked.predictedAvgFPS, 0)
        XCTAssertEqual(apexBlocked.graphicsPresetLabel, "Unavailable")

        // 6. Lucide sliders icon geometry is non-empty and zero em dashes exist in touched files
        let unitRect = CGRect(x: 0, y: 0, width: 24, height: 24)
        XCTAssertFalse(LucideSlidersHorizontalShape().path(in: unitRect).isEmpty)

        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        for rel in [
            "Sources/SteaMetalCore/PlayabilityEngine.swift",
            "Sources/SteaMetalCore/PlayabilityReportSheetView.swift",
            "Tests/SteaMetalTests/SteaMetalTests.swift"
        ] {
            let contents = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    // MARK: - 48. Steam Game Logo Alpha-Trimming & Optical Area Normalization

    func testSteamLogoTransparentTrimAndOpticalSizing() throws {
        // Build a synthetic 200x100 transparent PNG with opaque ink strictly inside top-left x:20..<80, y:10..<36
        let width = 200
        let height = 100
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for y in 10..<36 {
            for x in 20..<80 {
                let idx = (y * width + x) * 4
                pixels[idx] = 255     // R
                pixels[idx + 1] = 240 // G
                pixels[idx + 2] = 230 // B
                pixels[idx + 3] = 255 // A
            }
        }
        // Add faint alpha=5 noise pixel near bottom-right corner that should be ignored by alphaThreshold=16
        let noiseIdx = (95 * width + 190) * 4
        pixels[noiseIdx + 3] = 5

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let ctx = try XCTUnwrap(CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ))
        let cg = try XCTUnwrap(ctx.makeImage())
        let paddedImage = NSImage(cgImage: cg, size: NSSize(width: width, height: height))

        let trimmed = SteamImageCache.trimTransparentMargins(from: paddedImage, alphaThreshold: 16, padding: 2)
        // Ink was 60x26; with 2px padding on all 4 sides expected size is 64x30
        XCTAssertEqual(trimmed.size.width, 64, accuracy: 0.5)
        XCTAssertEqual(trimmed.size.height, 30, accuracy: 0.5)

        // Verify the cropped center pixel is actually the opaque ink (confirms zero vertical flip bug!)
        var rect = CGRect(origin: .zero, size: trimmed.size)
        let croppedCG = try XCTUnwrap(trimmed.cgImage(forProposedRect: &rect, context: nil, hints: nil))
        var checkBuf = [UInt8](repeating: 0, count: croppedCG.width * croppedCG.height * 4)
        let checkCtx = try XCTUnwrap(CGContext(
            data: &checkBuf,
            width: croppedCG.width,
            height: croppedCG.height,
            bitsPerComponent: 8,
            bytesPerRow: croppedCG.width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ))
        checkCtx.draw(croppedCG, in: CGRect(x: 0, y: 0, width: croppedCG.width, height: croppedCG.height))
        let centerIdx = ((croppedCG.height / 2) * croppedCG.width + (croppedCG.width / 2)) * 4
        XCTAssertEqual(checkBuf[centerIdx + 3], 255)
        XCTAssertEqual(checkBuf[centerIdx], 255)

        // Optical size normalization balances compact emblems, stacked lockups, and wide scripts
        let compact = SteamImageCache.opticalLogoSize(for: CGSize(width: 386, height: 271), maxWidth: 480, minHeight: 54, maxHeight: 74, targetArea: 17_500)
        let deathStranding = SteamImageCache.opticalLogoSize(for: CGSize(width: 609, height: 196), maxWidth: 480, minHeight: 54, maxHeight: 74, targetArea: 17_500)
        let gettingOverIt = SteamImageCache.opticalLogoSize(for: CGSize(width: 624, height: 124), maxWidth: 480, minHeight: 54, maxHeight: 74, targetArea: 17_500)
        let ultraWide = SteamImageCache.opticalLogoSize(for: CGSize(width: 433, height: 54), maxWidth: 480, minHeight: 54, maxHeight: 74, targetArea: 17_500)

        XCTAssertEqual(compact.height, 74)
        XCTAssertGreaterThanOrEqual(deathStranding.height, 70)
        XCTAssertGreaterThanOrEqual(gettingOverIt.height, 56)
        XCTAssertLessThanOrEqual(gettingOverIt.width, 480)
        XCTAssertLessThanOrEqual(ultraWide.width, 480)
        XCTAssertGreaterThanOrEqual(ultraWide.height, 50)

        // Zero em dashes across touched logo & notification files
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        XCTAssertGreaterThanOrEqual(NotificationsSideDrawerView.minimumCheckAnimationMs, 800)
        XCTAssertEqual(PerformanceMiniDialView.parseNumericValue(from: "21%"), 21.0)
        XCTAssertEqual(PerformanceMiniDialView.parseNumericValue(from: "10.7"), 10.7)
        XCTAssertNil(PerformanceMiniDialView.parseNumericValue(from: "Cool"))
        for rel in [
            "Sources/SteaMetalCore/GameLibraryItem.swift",
            "Sources/SteaMetalCore/MinimalSymmetricHeroBarView.swift",
            "Sources/SteaMetalCore/ConsoleModeView.swift",
            "Sources/SteaMetalCore/NotificationsSideDrawerView.swift",
            "Sources/SteaMetalCore/PerformanceStageView.swift",
            "Tests/SteaMetalTests/SteaMetalTests.swift"
        ] {
            let contents = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    // MARK: - 49. Full Console Mode & Keyboard/Controller Parity Across Playability 3D Flip & System

    @MainActor
    func testConsoleModeFullParityPlayabilityFlipPresetTuningAndSystemResync() throws {
        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        let model = AppFlowModel(games: games, initialBeat: .home)
        model.enterConsoleMode()

        // 1. Open Playability sheet via controller X (.tune) on Console Library
        model.handleControllerCommand(.tune)
        XCTAssertNotNil(model.playabilitySheetGame)
        XCTAssertEqual(model.playabilitySheetControl.selectedTab, .expected)
        XCTAssertFalse(model.playabilitySheetControl.isPresetFlipped)

        // 2. LB / RB switches Expected <-> Benchmark cleanly
        model.handleControllerCommand(.nextTab)
        XCTAssertEqual(model.playabilitySheetControl.selectedTab, .benchmark)
        model.handleControllerCommand(.previousTab)
        XCTAssertEqual(model.playabilitySheetControl.selectedTab, .expected)

        // 3. X (.tune) flips 3D cover to Graphics Preset; Up/Down selects Resolution vs Quality; Left/Right tunes presets
        model.handleControllerCommand(.tune)
        XCTAssertTrue(model.playabilitySheetControl.isPresetFlipped)
        XCTAssertEqual(model.playabilitySheetControl.focusedPresetRow, .resolution)

        let initialRes = model.playabilitySheetControl.selectedResolution
        model.handleControllerCommand(.moveRight)
        XCTAssertTrue(model.playabilitySheetControl.hasCustomPreset)
        if initialRes != .uhd4k {
            XCTAssertNotEqual(model.playabilitySheetControl.selectedResolution, initialRes)
        }

        model.handleControllerCommand(.moveDown)
        XCTAssertEqual(model.playabilitySheetControl.focusedPresetRow, .quality)
        model.handleControllerCommand(.moveLeft)
        XCTAssertTrue(model.playabilitySheetControl.hasCustomPreset)

        // 4. Y (.controllers) resets preset cleanly back to recommended
        model.handleControllerCommand(.controllers)
        XCTAssertFalse(model.playabilitySheetControl.hasCustomPreset)
        XCTAssertEqual(model.playabilitySheetControl.selectedResolution, model.playabilitySheetReport?.targetResolution)
        XCTAssertEqual(model.playabilitySheetControl.selectedQuality, model.playabilitySheetReport?.targetQuality)

        // 5. A (.confirm) flips back Done without closing sheet; B (.back) then closes sheet
        model.handleControllerCommand(.confirm)
        XCTAssertFalse(model.playabilitySheetControl.isPresetFlipped)
        XCTAssertNotNil(model.playabilitySheetGame)
        model.handleControllerCommand(.back)
        XCTAssertNil(model.playabilitySheetGame)

        // 6. Keyboard F / R shortcuts map cleanly when not editing text
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 3, characters: "f", charactersIgnoringModifiers: "f", modifierFlags: [], isEditingText: false),
            .flipPreset
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 15, characters: "r", charactersIgnoringModifiers: "r", modifierFlags: [], isEditingText: false),
            .resetPreset
        )
        XCTAssertNil(
            HomeKeyAction.from(keyCode: 3, characters: "f", charactersIgnoringModifiers: "f", modifierFlags: [], isEditingText: true)
        )

        // 7. Controller Tester Test tab keeps solo buttons free for testing; chords LB+RB, LB+X, LB+B act cleanly
        let pad = ConnectedControllerDevice(id: "pad-1", kind: .xbox, name: "Xbox Wireless", connection: .bluetooth, batteryPercent: 80)
        let padHub = ControllerHubModel(initialDevices: [pad])
        let padModel = AppFlowModel(games: games, initialBeat: .home, controllerHub: padHub)
        padModel.enterConsoleMode()
        padHub.openConfigureTester(for: pad.id)
        padModel.syncControllerHubInputModes()
        XCTAssertTrue(padHub.isTesterWindowOpen)
        XCTAssertEqual(padModel.activeTesterTab, .test)
        XCTAssertTrue(padHub.isTesterOnTestTab)

        // Solo B, LB, RB on Test tab light up diagnostics WITHOUT closing or switching tabs!
        padHub.ingestLiveFrame(deviceID: pad.id, timestampNs: 1_000_000, pressed: [.east], leftStick: .init(), rightStick: .init(), leftTrigger: 0, rightTrigger: 0)
        XCTAssertTrue(padHub.isTesterWindowOpen)
        XCTAssertEqual(padModel.activeTesterTab, .test)
        padHub.ingestLiveFrame(deviceID: pad.id, timestampNs: 2_000_000, pressed: [.leftShoulder], leftStick: .init(), rightStick: .init(), leftTrigger: 0, rightTrigger: 0)
        XCTAssertEqual(padModel.activeTesterTab, .test)

        // Chord LB + RB switches Test -> Tune
        padHub.ingestLiveFrame(deviceID: pad.id, timestampNs: 3_000_000, pressed: [.leftShoulder, .rightShoulder], leftStick: .init(), rightStick: .init(), leftTrigger: 0, rightTrigger: 0)
        XCTAssertEqual(padModel.activeTesterTab, .tune)
        XCTAssertFalse(padHub.isTesterOnTestTab)

        // On Tune tab: single D-Pad Down moves focus to Response Curve, Right changes curve, LB returns to Test
        padHub.ingestLiveFrame(deviceID: pad.id, timestampNs: 4_000_000, pressed: [], leftStick: .init(), rightStick: .init(), leftTrigger: 0, rightTrigger: 0)
        padHub.ingestLiveFrame(deviceID: pad.id, timestampNs: 5_000_000, pressed: [.dpadDown], leftStick: .init(), rightStick: .init(), leftTrigger: 0, rightTrigger: 0)
        XCTAssertEqual(padModel.focusedTuneRow, .responseCurve)
        padHub.ingestLiveFrame(deviceID: pad.id, timestampNs: 6_000_000, pressed: [.dpadRight], leftStick: .init(), rightStick: .init(), leftTrigger: 0, rightTrigger: 0)
        XCTAssertEqual(padHub.activeDevice?.responseCurve, .snappy)
        padHub.ingestLiveFrame(deviceID: pad.id, timestampNs: 7_000_000, pressed: [.leftShoulder], leftStick: .init(), rightStick: .init(), leftTrigger: 0, rightTrigger: 0)
        XCTAssertEqual(padModel.activeTesterTab, .test)
        XCTAssertTrue(padHub.isTesterOnTestTab)

        // Chord LB + B closes Tester from Test tab cleanly
        padHub.ingestLiveFrame(deviceID: pad.id, timestampNs: 8_000_000, pressed: [.leftShoulder, .east], leftStick: .init(), rightStick: .init(), leftTrigger: 0, rightTrigger: 0)
        XCTAssertFalse(padHub.isTesterWindowOpen)

        // 8. Continuous Console Menu Volume supports smooth fractional values without step quantization
        padModel.consoleMode.setVolumeContinuous(0.425)
        XCTAssertEqual(padModel.consoleMode.volumeLevel, 0.425, accuracy: 1e-6)
        padModel.consoleMode.nudgeVolumeContinuous(delta: 0.025)
        XCTAssertEqual(padModel.consoleMode.volumeLevel, 0.450, accuracy: 1e-6)

        // 9. Zero em dashes across all Console Mode parity files
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        for rel in [
            "Sources/SteaMetalCore/ConsoleWindowManager.swift",
            "Sources/SteaMetalCore/GameLibraryItem.swift",
            "Sources/SteaMetalCore/PlayabilityReportSheetView.swift",
            "Sources/SteaMetalCore/ControllerTesterWindowView.swift",
            "Sources/SteaMetalCore/NotificationsSideDrawerView.swift",
            "Sources/SteaMetalCore/ControllersSideDrawerView.swift",
            "Sources/SteaMetalCore/ConsoleModeView.swift",
            "Sources/SteaMetalCore/HomeStageView.swift",
            "Sources/SteaMetalCore/RootFlowView.swift",
            "Sources/SteaMetalCore/SteamAuthService.swift",
            "Sources/SteaMetalCore/SteamLibrarySyncService.swift",
            "Sources/SteaMetalCore/SteamKeychainStore.swift",
            "Tests/SteaMetalTests/SteaMetalTests.swift"
        ] {
            let contents = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    func testSteamTokenRefreshFinalizeLoginFallback401RetryAndOwnedLibraryCache() async throws {
        // 1. JWT audience decoding & steamLoginSecure cookie extraction
        let mobileHeader = Data("{\"typ\":\"JWT\",\"alg\":\"EdDSA\"}".utf8).base64EncodedString()
        let mobileBody = Data("{\"sub\":\"76561198012345678\",\"exp\":1900000000,\"iss\":\"steam\",\"aud\":[\"web\",\"mobile\",\"derive\"]}".utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let mobileJWT = "\(mobileHeader).\(mobileBody).sig"
        let decodedMobile = try XCTUnwrap(SteamJWTPayload.decode(token: mobileJWT))
        XCTAssertTrue(decodedMobile.supportsMobileTokenRefresh)
        XCTAssertEqual(decodedMobile.aud, ["web", "mobile", "derive"])

        let extracted = LiveSteamAuthService.extractAccessToken(
            fromSteamLoginSecureValue: "76561198012345678%7C%7Cfresh.finalize.access.jwt"
        )
        XCTAssertEqual(extracted, "fresh.finalize.access.jwt")

        // 2. When GenerateAccessTokenForApp returns EResult 15 (AccessDenied on legacy SteamClient token),
        //    refreshAccessToken automatically falls back to login.steampowered.com/jwt/finalizelogin!
        let expiredAccess = makeTestJWT(steamID: "76561198012345678", exp: Date().timeIntervalSince1970 - 3600)
        let freshAccess = makeTestJWT(steamID: "76561198012345678", exp: Date().timeIntervalSince1970 + 86_400)
        let legacyRefresh = makeTestJWT(steamID: "76561198012345678", exp: Date().timeIntervalSince1970 + 86_400 * 180)
        var ownedCallCount = 0

        MockSteamURLProtocol.handler = { req in
            let urlStr = req.url?.absoluteString ?? ""
            if urlStr.contains("GenerateAccessTokenForApp") {
                let resp = HTTPURLResponse(
                    url: req.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: ["x-eresult": "15", "Content-Type": "application/json"]
                )!
                return (resp, Data("{\"response\":{}}".utf8))
            }
            if urlStr.contains("jwt/finalizelogin") {
                let resp = HTTPURLResponse(
                    url: req.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: ["Content-Type": "application/json"]
                )!
                let payload = """
                {"steamID":"76561198012345678","transfer_info":[{"url":"https://steamcommunity.com/login/settoken","params":{"nonce":"n123","auth":"a456"}}]}
                """
                return (resp, Data(payload.utf8))
            }
            if urlStr.contains("steamcommunity.com/login/settoken") {
                let resp = HTTPURLResponse(
                    url: req.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: [
                        "Content-Type": "application/json",
                        "Set-Cookie": "steamLoginSecure=76561198012345678%7C%7C\(freshAccess); Path=/; Secure; HttpOnly"
                    ]
                )!
                return (resp, Data("{\"result\":1}".utf8))
            }
            if urlStr.contains("IPlayerService/GetOwnedGames") {
                ownedCallCount += 1
                if urlStr.contains("access_token=\(freshAccess)") {
                    let resp = HTTPURLResponse(
                        url: req.url!,
                        statusCode: 200,
                        httpVersion: nil,
                        headerFields: ["Content-Type": "application/json"]
                    )!
                    let payload = """
                    {"response":{"games":[{"appid":1426210,"name":"It Takes Two","playtime_forever":120,"rtime_last_played":1735000000},{"appid":1850570,"name":"Death Stranding Director's Cut","playtime_forever":45,"rtime_last_played":1734900000}]}}
                    """
                    return (resp, Data(payload.utf8))
                }
                let resp = HTTPURLResponse(url: req.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
                return (resp, Data())
            }
            let resp = HTTPURLResponse(url: req.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!
            return (resp, Data())
        }
        defer { MockSteamURLProtocol.handler = nil }

        let mockSession = makeMockSession()
        let authService = LiveSteamAuthService(session: mockSession)
        let recoveredToken = try await authService.refreshAccessToken(
            refreshToken: legacyRefresh,
            steamID: "76561198012345678"
        )
        XCTAssertEqual(recoveredToken, freshAccess)

        // 3. Full LiveSteamLibrarySyncService sync: refreshes expired token -> fetches owned games -> persists cache
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("steametal-sync-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let cacheURL = tempRoot.appendingPathComponent("owned-library-cache.json")
        let cacheStore = SteamOwnedLibraryCacheStore(cacheURL: cacheURL)
        let syncService = LiveSteamLibrarySyncService(
            homeDirectory: tempRoot,
            session: mockSession,
            ownedCacheStore: cacheStore
        )

        let expiredSession = SteamAuthSession(
            steamID: "76561198012345678",
            accountName: "anandakrishnone",
            refreshToken: legacyRefresh,
            accessToken: expiredAccess
        )
        let liveResult = await syncService.syncLibrary(
            session: expiredSession,
            authService: authService,
            hardware: .presetM4Base16GB()
        )
        XCTAssertTrue(liveResult.syncedFromCloud)
        XCTAssertFalse(liveResult.usedCachedCloudLibrary)
        XCTAssertFalse(liveResult.needsReauthentication)
        XCTAssertEqual(liveResult.updatedSession?.accessToken, freshAccess)
        XCTAssertEqual(liveResult.cloudOwnedCount, 2)
        XCTAssertEqual(Set(liveResult.games.map(\.id)), Set(["1426210", "1850570"]))
        XCTAssertEqual(ownedCallCount, 1)

        // 4. Subsequent offline/401 failure falls back seamlessly to cached owned games instead of wiping library!
        MockSteamURLProtocol.handler = { req in
            let status = (req.url?.absoluteString.contains("GetOwnedGames") == true) ? 401 : 500
            let resp = HTTPURLResponse(url: req.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (resp, Data())
        }
        let offlineResult = await syncService.syncLibrary(
            session: expiredSession,
            authService: authService,
            hardware: .presetM4Base16GB()
        )
        XCTAssertFalse(offlineResult.syncedFromCloud)
        XCTAssertTrue(offlineResult.usedCachedCloudLibrary)
        XCTAssertTrue(offlineResult.needsReauthentication)
        XCTAssertEqual(offlineResult.cloudOwnedCount, 2)
        XCTAssertEqual(Set(offlineResult.games.map(\.id)), Set(["1426210", "1850570"]))

        // 5. Clearing cache on sign out removes cached owned games
        syncService.clearOwnedCache()
        XCTAssertTrue(cacheStore.load(steamID: "76561198012345678").isEmpty)

        // 6. SteamKeychainStore fallback file persists cleanly with 0600 permissions and clears completely
        let fallbackURL = tempRoot.appendingPathComponent("session.json")
        let store = SteamKeychainStore(
            service: "in.airaai.steametal.test.\(UUID().uuidString)",
            account: "test-primary",
            fallbackFileURL: fallbackURL
        )
        defer { try? store.clear() }
        let sampleSession = SteamAuthSession(
            steamID: "76561198012345678",
            accountName: "anandakrishnone",
            refreshToken: legacyRefresh,
            accessToken: freshAccess
        )
        try store.save(sampleSession)
        let attrs = try FileManager.default.attributesOfItem(atPath: fallbackURL.path)
        XCTAssertEqual((attrs[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        XCTAssertEqual(store.load()?.accessToken, freshAccess)
        try store.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: fallbackURL.path))

        // 7. When Valve offers both deviceCode (3) and deviceConfirmation (4), prefer one-tap mobile approval with code fallback
        let keyAttrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeySizeInBits as String: 2048
        ]
        var rsaErr: Unmanaged<CFError>?
        let privKey = try XCTUnwrap(SecKeyCreateRandomKey(keyAttrs as CFDictionary, &rsaErr))
        let pubKey = try XCTUnwrap(SecKeyCopyPublicKey(privKey))
        let pubDER = try XCTUnwrap(SecKeyCopyExternalRepresentation(pubKey, &rsaErr) as Data?)
        let (modHex, expHex) = try extractRSAModulusAndExponentHex(fromPKCS1DER: pubDER)

        MockSteamURLProtocol.handler = { req in
            let urlStr = req.url?.absoluteString ?? ""
            let resp = HTTPURLResponse(
                url: req.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["x-eresult": "1", "Content-Type": "application/json"]
            )!
            if urlStr.contains("GetPasswordRSAPublicKey") {
                return (resp, Data("{\"response\":{\"publickey_mod\":\"\(modHex)\",\"publickey_exp\":\"\(expHex)\",\"timestamp\":\"1735000000\"}}".utf8))
            }
            if urlStr.contains("BeginAuthSessionViaCredentials") {
                return (resp, Data("{\"response\":{\"client_id\":\"9999\",\"request_id\":\"AQIDBA==\",\"interval\":5.0,\"steamid\":\"76561198012345678\",\"allowed_confirmations\":[{\"confirmation_type\":3},{\"confirmation_type\":4}]}}".utf8))
            }
            return (resp, Data("{\"response\":{}}".utf8))
        }
        let guardResult = try await authService.signInWithCredentials(accountName: "anandakrishnone", password: "secret")
        XCTAssertEqual(guardResult.challenge?.codeType, .deviceConfirmation)
        XCTAssertEqual(guardResult.challenge?.allowsCodeFallback, true)
    }

    @MainActor
    func testOverallOptimizationsUTF8VDFIdleGamepadDiagnosticsRAMBudgetAndArtworkIndex() throws {
        // 1. UTF-8 SteamVDFParser accurately parses escapes, comments, unquoted tokens, and multibyte titles at scale
        var largeVDF = "\"UserLocalConfigStore\"\n{\n  // Steam local config\n  \"Software\"\n  {\n    \"Valve\"\n    {\n      \"Steam\"\n      {\n        \"apps\"\n        {\n"
        largeVDF += "          \"587620\" { \"name\" \"Ōkami HD \\\"Edition\\\"\" \"LastPlayed\" \"1735001111\" \"Playtime\" \"420\" }\n"
        for i in 1...1200 {
            largeVDF += "          \"\(100_000 + i)\" { \"LastPlayed\" \"\(1_700_000_000 + i)\" \"Playtime\" \"\(i)\" }\n"
        }
        largeVDF += "        }\n      }\n    }\n  }\n}\n"

        let start = CFAbsoluteTimeGetCurrent()
        let parsedUsage = SteamVDFParser.parseLocalConfigApps(largeVDF)
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        XCTAssertEqual(parsedUsage.count, 1201)
        XCTAssertEqual(parsedUsage["587620"]?.playtimeMinutes, 420)
        XCTAssertEqual(parsedUsage["101200"]?.playtimeMinutes, 1200)
        XCTAssertLessThan(elapsedMs, 500.0, "UTF-8 VDF parser should parse 1200 apps well under 500ms")

        let escapeNode = SteamVDFParser.parse("\"root\" { \"title\" \"NieR:Automata™ \\\"YoRHa\\\"\\\\Path\" }")
        XCTAssertEqual(escapeNode[ci: "root"]?[ci: "title"]?.stringValue, "NieR:Automata™ \"YoRHa\"\\Path")

        // 2. ControllerHubModel suppresses high-frequency diagnostics mutations when Hardware Tester is closed
        let pad = ConnectedControllerDevice(id: "opt-pad", kind: .xbox, name: "Xbox Wireless", connection: .bluetooth, batteryPercent: 80)
        let hub = ControllerHubModel(initialDevices: [pad])
        var navEvents: [ControllerNavCommand] = []
        hub.onNavCommand = { navEvents.append($0) }
        XCTAssertFalse(hub.isTesterWindowOpen)

        hub.ingestLiveFrame(deviceID: pad.id, timestampNs: 1_000_000, pressed: [.dpadRight], leftStick: StickAxisVector(x: 0.02, y: -0.01), rightStick: .init(), leftTrigger: 0, rightTrigger: 0)
        XCTAssertEqual(navEvents, [.moveRight])
        XCTAssertEqual(hub.diagnostics.totalEvents, 0, "Idle/navigation frames must not trigger @Observable diagnostics churn when Tester is closed")

        hub.openConfigureTester(for: pad.id)
        hub.ingestLiveFrame(deviceID: pad.id, timestampNs: 16_000_000, pressed: [.south], leftStick: StickAxisVector(x: 0.5, y: 0.2), rightStick: .init(), leftTrigger: 0, rightTrigger: 0)
        XCTAssertEqual(hub.diagnostics.totalEvents, 1)
        XCTAssertTrue(hub.diagnostics.pressedButtons.contains(.south))

        // 3. SteamImageCache enforces a 128 MB RAM budget and computes exact bitmap byte costs
        XCTAssertEqual(SteamImageCache.maxMemoryBudgetBytes, 128 * 1024 * 1024)
        let sampleImg = NSImage(size: NSSize(width: 200, height: 100))
        XCTAssertEqual(SteamImageCache.estimatedByteCost(of: sampleImg), 200 * 100 * 4)

        // 4. LocalArtworkIndex resolves direct & hashed Steam librarycache assets in a single directory pass
        let tempHome = FileManager.default.temporaryDirectory.appendingPathComponent("steametal-artidx-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempHome) }
        let m4Art = tempHome.appendingPathComponent(".m4run/art", isDirectory: true)
        let hashedDir = tempHome.appendingPathComponent("Library/Application Support/Steam/appcache/librarycache/1850570/deadbeef", isDirectory: true)
        try FileManager.default.createDirectory(at: m4Art, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: hashedDir, withIntermediateDirectories: true)
        try Data([0xFF, 0xD8]).write(to: m4Art.appendingPathComponent("1426210_library_hero.jpg"))
        try Data([0x89, 0x50]).write(to: hashedDir.appendingPathComponent("logo.png"))
        try Data([0xFF, 0xD8]).write(to: hashedDir.appendingPathComponent("header.jpg"))

        let index = GameLibraryCatalog.LocalArtworkIndex(homeDirectory: tempHome)
        let ittArt = index.resolve(appId: "1426210")
        XCTAssertEqual(ittArt.hero?.lastPathComponent, "1426210_library_hero.jpg")
        let dsArt = index.resolve(appId: "1850570")
        XCTAssertEqual(dsArt.hero?.lastPathComponent, "header.jpg")
        XCTAssertEqual(dsArt.logo?.lastPathComponent, "logo.png")
        XCTAssertEqual(dsArt.header?.lastPathComponent, "header.jpg")

        // 5. Zero em dashes across all optimization-touched files
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        for rel in [
            "Sources/SteaMetalCore/SteamVDFParser.swift",
            "Sources/SteaMetalCore/GameLibraryItem.swift",
            "Sources/SteaMetalCore/AppleSiliconTelemetry.swift",
            "Sources/SteaMetalCore/ControllerNavigationEngine.swift",
            "Sources/SteaMetalCore/SteamKeychainStore.swift",
            "Sources/SteaMetalCore/SteamLibrarySyncService.swift",
            "Sources/SteaMetalCore/RootFlowView.swift",
            "Sources/SteaMetalCore/CenterStageCarouselView.swift",
            "Sources/SteaMetalCore/ControllersSideDrawerView.swift",
            "Sources/SteaMetalCore/PopupToastSystem.swift",
            "Sources/SteaMetalCore/Theme.swift",
            "Sources/SteaMetalCore/PlayabilityEngine.swift",
            "Sources/SteaMetalCore/SteamStoreSpecService.swift",
            "Sources/SteaMetalCore/GameLauncherService.swift",
            "Sources/SteaMetalCore/MinimalSymmetricHeroBarView.swift",
            "Sources/SteaMetalCore/HomeStageView.swift"
        ] {
            let contents = try String(contentsOf: packageRoot.appendingPathComponent(rel), encoding: .utf8)
            XCTAssertFalse(contents.contains("\u{2014}"), "\(rel) must not contain em dashes")
        }
    }

    func testUpgradedGuessingEngineNativeMacOSDirectLaunchEnvAndInstallProgress() throws {
        let m4 = MacHardwareSpec.presetM4Base16GB(availableStorageGB: 250)

        // 1. Expanded catalog accurately distinguishes Getting Over It (2D indie) vs Detroit: Become Human (heavy Vulkan AAA)
        XCTAssertGreaterThanOrEqual(PlayabilityEngine.indexedProfileCount, 95)
        let gettingOverIt = try XCTUnwrap(PlayabilityEngine.knownProfile(for: "240720"))
        let detroit = try XCTUnwrap(PlayabilityEngine.knownProfile(for: "1222140"))
        let goiReport = PlayabilityEngine.evaluate(profile: gettingOverIt, hardware: m4)
        let detroitReport = PlayabilityEngine.evaluate(profile: detroit, hardware: m4)
        XCTAssertGreaterThanOrEqual(goiReport.predictedAvgFPS, 100)
        XCTAssertLessThan(detroitReport.predictedAvgFPS, 70)
        XCTAssertGreaterThan(goiReport.predictedAvgFPS, detroitReport.predictedAvgFPS + 40)

        // 2. Smooth continuous UMA memory penalty is strictly monotonically non-increasing without cliff jumps
        var prevPenalty = 1.0
        for step in stride(from: 0.70, through: 1.70, by: 0.05) {
            let p = PlayabilityEngine.smoothMemoryPenalty(memRatio: step)
            XCTAssertLessThanOrEqual(p, prevPenalty + 1e-9)
            prevPenalty = p
        }
        XCTAssertGreaterThan(
            PlayabilityEngine.effectiveTranslationEfficiency(for: .dx12, hardware: MacHardwareSpec(
                chipName: "Apple M4", family: .m4, tier: .base, gpuCores: 10, performanceCores: 4, efficiencyCores: 6,
                unifiedMemoryGB: 16, metalWorkingSetGB: 10.67, estimatedTFLOPS: 4.3, memoryBandwidthGBs: 120,
                availableStorageGB: 200, macOSMajorVersion: 26, supportsRayTracing: true
            )),
            PlayabilityEngine.effectiveTranslationEfficiency(for: .dx12, hardware: m4)
        )

        // 3. SteamStoreSpecParser prevents inflated placeholder rec GPU on tiny indies + parses VRAM & VR-only
        let inflatedIndieJSON = """
        {
          "888001": {
            "success": true,
            "data": {
              "name": "Tiny Physics Indie",
              "platforms": { "windows": true, "mac": true, "linux": false },
              "release_date": { "date": "6 Dec, 2017" },
              "pc_requirements": {
                "minimum": "<ul><li>Memory: 2 GB RAM</li><li>Graphics: Intel HD Graphics 4000</li><li>Storage: 2 GB available space</li></ul>",
                "recommended": "<ul><li>Memory: 4 GB RAM</li><li>Graphics: NVIDIA GeForce GTX 1060</li><li>Storage: 2 GB available space</li></ul>"
              }
            }
          }
        }
        """.data(using: .utf8)!
        let indieParsed = try XCTUnwrap(SteamStoreSpecParser.parseProfile(appID: "888001", fallbackTitle: "Indie", data: inflatedIndieJSON))
        XCTAssertLessThanOrEqual(indieParsed.gpuComputeDemand1080p60, 0.36, "Tiny <=4GB indie with Intel HD min must not score like AAA")

        XCTAssertEqual(SteamStoreSpecParser.parseVRAMGB(in: "Graphics: 8 GB VRAM DirectX 12 GPU"), 8.0)
        XCTAssertEqual(SteamStoreSpecParser.detectAntiCheat(in: "Uses Anti-Cheat Expert kernel driver"), .kernelACE)

        let vrOnlyJSON = """
        {
          "888002": {
            "success": true,
            "data": {
              "name": "PCVR Arena",
              "platforms": { "windows": true, "mac": false, "linux": false },
              "categories": [{ "id": 54, "description": "VR Only" }],
              "pc_requirements": { "recommended": "<ul><li>Memory: 16 GB RAM</li><li>Graphics: RTX 3060</li><li>Storage: 30 GB</li></ul>" }
            }
          }
        }
        """.data(using: .utf8)!
        let vrParsed = try XCTUnwrap(SteamStoreSpecParser.parseProfile(appID: "888002", fallbackTitle: "VR", data: vrOnlyJSON))
        XCTAssertEqual(vrParsed.antiCheat, .vrHeadsetOnly)
        XCTAssertEqual(PlayabilityEngine.evaluate(profile: vrParsed, hardware: m4).verdict, .unsupported)

        // 4. Native macOS direct launch environment sets SteamAppId/SteamGameId to bypass Steam profile chooser stall
        let nativeEnv = LiveGameLauncherService.buildNativeMacOSLaunchEnvironment(
            appID: "367520",
            baseEnvironment: ["HOME": "/Users/test"]
        )
        XCTAssertEqual(nativeEnv["SteamAppId"], "367520")
        XCTAssertEqual(nativeEnv["SteamGameId"], "367520")
        XCTAssertEqual(nativeEnv["SteamOverlayGameId"], "367520")
        XCTAssertEqual(nativeEnv["SteamEnv"], "1")
        XCTAssertEqual(nativeEnv["HOME"], "/Users/test")

        // 5. locateMacOSAppBundle discovers the .app cleanly inside steamapps/common/<installDir>
        let tmpSteamapps = FileManager.default.temporaryDirectory.appendingPathComponent("steametal-hk-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpSteamapps) }
        let hkApp = tmpSteamapps.appendingPathComponent("common/Hollow Knight/hollow_knight.app", isDirectory: true)
        try FileManager.default.createDirectory(at: hkApp, withIntermediateDirectories: true)
        let hkItem = GameLibraryItem(
            id: "367520", title: "Hollow Knight", installed: true, tag: "Native",
            fpsLabel: "120 FPS", engineLabel: "Native Metal", resolutionLabel: "1440p",
            sizeLabel: "5.3 GB", playedDetail: "Played today", metaSummary: "Native Metal · 120 FPS",
            cover: GameLibraryCatalog.coverSpec(forAppID: 367520),
            installPlatform: .macOSNative, installDirName: "Hollow Knight", installLibraryPath: tmpSteamapps
        )
        XCTAssertEqual(LiveGameLauncherService.locateMacOSAppBundle(for: hkItem)?.lastPathComponent, "hollow_knight.app")
    }

    // MARK: - 55. Locked Install Telemetry, Full-Height Bell Drawer, Console Hero Lockup & Shelf-Down All Games

    @MainActor
    func testLockedInstallTelemetryNotificationsAndConsoleShelfDownAllGames() throws {
        let games = GameLibraryCatalog.defaultGames(resolveLocalArt: false)
        let uninstalled = games[8] // Cyberpunk 2077, 70.1 GB
        XCTAssertFalse(uninstalled.installed)

        // 1. ActiveInstallSnapshot math, ETA, speed, and paused/completed states
        let activeSnap = ActiveInstallSnapshot(
            game: uninstalled,
            progress: 0.54,
            isPaused: false,
            isCompleted: false,
            speedMBs: 118
        )
        XCTAssertEqual(activeSnap.roundedPercent, 54)
        XCTAssertEqual(activeSnap.totalGB, 70.1, accuracy: 0.01)
        XCTAssertTrue(activeSnap.downloadedOfTotalLabel.contains("of 70.1 GB"))
        XCTAssertTrue(activeSnap.etaLabel.hasSuffix("left"))
        XCTAssertEqual(activeSnap.speedLabel, "118 MB/s")

        let pausedSnap = ActiveInstallSnapshot(game: uninstalled, progress: 0.54, isPaused: true, speedMBs: 0)
        XCTAssertEqual(pausedSnap.etaLabel, "Paused")

        let completedSnap = ActiveInstallSnapshot(game: uninstalled, progress: 1.0, isPaused: false, isCompleted: true, speedMBs: 0)
        XCTAssertEqual(completedSnap.etaLabel, "Installed")

        XCTAssertEqual(ActiveInstallSnapshot.parseTotalGB(from: "512 MB") ?? 0, 0.5, accuracy: 0.01)
        XCTAssertNil(ActiveInstallSnapshot.parseTotalGB(from: "Steam Library"))

        // 2. AppFlowModel install -> pause -> resume -> cancel lifecycle
        let model = AppFlowModel(games: games, initialBeat: .home)
        model.activeGameIndex = 8
        model.installGame(uninstalled, initialProgress: 0.42)
        XCTAssertEqual(model.installingGameID, uninstalled.id)
        XCTAssertEqual(model.installingGameProgress, 0.42, accuracy: 0.001)
        XCTAssertFalse(model.isInstallPaused)
        XCTAssertEqual(model.activeInstallSnapshot?.roundedPercent, 42)
        XCTAssertEqual(model.activeInstallSnapshot?.isPaused, false)

        model.togglePauseInstall()
        XCTAssertTrue(model.isInstallPaused)
        XCTAssertEqual(model.installingGameID, uninstalled.id)
        XCTAssertEqual(model.activeInstallSnapshot?.isPaused, true)
        XCTAssertEqual(model.activeInstallSnapshot?.etaLabel, "Paused")

        model.togglePauseInstall()
        XCTAssertFalse(model.isInstallPaused)
        XCTAssertEqual(model.installingGameID, uninstalled.id)

        model.cancelInstall()
        XCTAssertNil(model.installingGameID)
        XCTAssertNil(model.activeInstallSnapshot)
        XCTAssertFalse(model.isInstallPaused)

        // 3. ConsoleModeState 01 Shelf-Down All Games 2D navigation, filter cycle, and top-row return to shelf
        var consoleState = ConsoleModeState(isActive: true, activeTab: .library)
        XCTAssertFalse(consoleState.isAllGamesOpen)
        XCTAssertEqual(consoleState.allGamesFilter, .all)

        consoleState.openAllGames(focusedIndex: 1)
        XCTAssertTrue(consoleState.isAllGamesOpen)
        XCTAssertEqual(consoleState.allGamesFocusIndex, 1)

        // Move right -> index 2, move down -> index 6
        XCTAssertTrue(consoleState.moveAllGamesFocus(deltaRow: 0, deltaCol: 1, columns: 4, itemCount: 12))
        XCTAssertEqual(consoleState.allGamesFocusIndex, 2)
        XCTAssertTrue(consoleState.moveAllGamesFocus(deltaRow: 1, deltaCol: 0, columns: 4, itemCount: 12))
        XCTAssertEqual(consoleState.allGamesFocusIndex, 6)

        // Move up -> index 2 (still row 0)
        XCTAssertTrue(consoleState.moveAllGamesFocus(deltaRow: -1, deltaCol: 0, columns: 4, itemCount: 12))
        XCTAssertEqual(consoleState.allGamesFocusIndex, 2)

        // Move up from row 0 glides seamlessly back to Cinema Shelf
        XCTAssertFalse(consoleState.moveAllGamesFocus(deltaRow: -1, deltaCol: 0, columns: 4, itemCount: 12))
        XCTAssertFalse(consoleState.isAllGamesOpen)

        // Filter tube cycles All -> Installed -> Not Installed -> All (never "Owned")
        consoleState.openAllGames(focusedIndex: 0)
        consoleState.cycleAllGamesFilter(delta: 1)
        XCTAssertEqual(consoleState.allGamesFilter, .installed)
        consoleState.cycleAllGamesFilter(delta: 1)
        XCTAssertEqual(consoleState.allGamesFilter, .cloud)
        XCTAssertEqual(consoleState.allGamesFilter.rawValue, "Not Installed")
        consoleState.cycleAllGamesFilter(delta: 1)
        XCTAssertEqual(consoleState.allGamesFilter, .all)

        // 4. Controller Shelf-Down flow end-to-end on AppFlowModel (LT/RT filters, Y search focus, LB/RB tabs, dynamic cols)
        model.enterConsoleMode()
        XCTAssertTrue(model.consoleMode.isActive)
        XCTAssertFalse(model.consoleMode.isAllGamesOpen)

        model.handleControllerCommand(.moveDown)
        XCTAssertTrue(model.consoleMode.isAllGamesOpen)
        model.handleControllerCommand(.nextFilter)
        XCTAssertEqual(model.consoleMode.allGamesFilter, .installed)
        model.handleControllerCommand(.previousFilter)
        XCTAssertEqual(model.consoleMode.allGamesFilter, .all)

        let beforeSearchReq = model.consoleMode.allGamesSearchRequestID
        model.handleControllerCommand(.controllers)
        XCTAssertEqual(model.consoleMode.allGamesSearchRequestID, beforeSearchReq + 1)
        XCTAssertFalse(model.consoleMode.isMenuOpen, "Y in All Games must focus Search, not open Menu")

        model.consoleMode.allGamesColumns = 3
        model.consoleMode.allGamesFocusIndex = 0
        model.handleControllerCommand(.moveDown)
        XCTAssertEqual(model.consoleMode.allGamesFocusIndex, 3, "Vertical move must honor live 3-column viewport width")

        model.handleControllerCommand(.confirm)
        XCTAssertFalse(model.consoleMode.isAllGamesOpen)

        // 4b. Hardware LT/RT analog trigger hysteresis on ControllerHubModel
        var emittedCommands: [ControllerNavCommand] = []
        let hub = ControllerHubModel()
        hub.onNavCommand = { cmd in emittedCommands.append(cmd) }
        hub.ingestLiveFrame(deviceID: "pad", timestampNs: 1_000_000, pressed: [], leftStick: .init(), rightStick: .init(), leftTrigger: 0.65, rightTrigger: 0.0)
        hub.ingestLiveFrame(deviceID: "pad", timestampNs: 2_000_000, pressed: [], leftStick: .init(), rightStick: .init(), leftTrigger: 0.80, rightTrigger: 0.0)
        hub.ingestLiveFrame(deviceID: "pad", timestampNs: 3_000_000, pressed: [], leftStick: .init(), rightStick: .init(), leftTrigger: 0.10, rightTrigger: 0.72)
        XCTAssertEqual(emittedCommands, [.previousFilter, .nextFilter])

        // 4c. Keyboard X binding + Unified [M]enu .download row focus/pause/cancel + launchGame stale banner clear
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 7, characters: "x", charactersIgnoringModifiers: "x", modifierFlags: [], isEditingText: false),
            .openCheck
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 12, characters: "q", charactersIgnoringModifiers: "q", modifierFlags: [], isEditingText: false),
            .previousFilter
        )
        XCTAssertEqual(
            HomeKeyAction.from(keyCode: 14, characters: "e", charactersIgnoringModifiers: "e", modifierFlags: [], isEditingText: false),
            .nextFilter
        )
        XCTAssertEqual(MinimalSymmetricHeroBarSpec.primaryPillWidth, 188.0, accuracy: 1e-6)
        XCTAssertEqual(MinimalSymmetricHeroBarSpec.installingWingWidth, 168.0, accuracy: 1e-6)

        model.installGame(uninstalled, initialProgress: 0.54)
        model.consoleMode.isMenuOpen = true
        model.consoleMode.menuFocusIndex = ConsoleMenuRow.controller.rawValue
        model.handleControllerCommand(.moveUp)
        XCTAssertEqual(model.consoleMode.focusedRow, .download)
        model.handleControllerCommand(.confirm)
        XCTAssertTrue(model.isInstallPaused)
        model.handleControllerCommand(.tune)
        XCTAssertNil(model.installingGameID)
        XCTAssertEqual(model.consoleMode.focusedRow, .controller)
        model.consoleMode.isMenuOpen = false

        model.completedInstallGame = games[0]
        model.showInstallCompletionBanner = true
        model.launchGame(games[0])
        XCTAssertNil(model.completedInstallGame)
        XCTAssertFalse(model.showInstallCompletionBanner)

        // 5. Strict hygiene: zero em-dashes, zero Steam Navy 0x162A45 card in NotificationsSideDrawerView, zero banned "Owned" filter
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/SteaMetalCore")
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
            let src = try String(contentsOf: root.appendingPathComponent(filename), encoding: .utf8)
            XCTAssertFalse(src.contains("\u{2014}"), "\(filename) must not contain em-dash characters")
            XCTAssertFalse(src.contains("\u{2013}"), "\(filename) must not contain en-dash characters")
        }
        let notifSrc = try String(contentsOf: root.appendingPathComponent("NotificationsSideDrawerView.swift"), encoding: .utf8)
        XCTAssertFalse(notifSrc.contains("0x162A45"), "NotificationsSideDrawerView must use monochrome bottom-pinned footer, not Steam Navy card")
        XCTAssertFalse(notifSrc.contains("0x34D399"), "NotificationsSideDrawerView must not use loud green Up to date copy")
        XCTAssertFalse(notifSrc.contains("SHA-256"), "NotificationsSideDrawerView must not expose SHA-256 jargon")
    }
}
