import Foundation

// MARK: - Lightweight Game Profile TOML Loader (`profiles/<appID>.toml`)

public struct GameLaunchProfile: Sendable, Equatable {
    public let appID: String
    public let name: String
    public let preferredBackend: SteaMetalRunMode
    public let directLaunch: Bool
    public let installDirName: String?
    public let exeRelPath: String?
    public let targetFPS: Int
    public let internalRes: String?
    public let metalFXScale: Double
    public let ueConfigSubpath: String?
    public let launchArgs: [String]
    public let env: [String: String]
    public let ueEngineINI: [String: String]

    public init(
        appID: String,
        name: String,
        preferredBackend: SteaMetalRunMode = .dxmt,
        directLaunch: Bool = false,
        installDirName: String? = nil,
        exeRelPath: String? = nil,
        targetFPS: Int = 60,
        internalRes: String? = nil,
        metalFXScale: Double = 1.0,
        ueConfigSubpath: String? = nil,
        launchArgs: [String] = [],
        env: [String: String] = [:],
        ueEngineINI: [String: String] = [:]
    ) {
        self.appID = appID
        self.name = name
        self.preferredBackend = preferredBackend
        self.directLaunch = directLaunch
        self.installDirName = installDirName
        self.exeRelPath = exeRelPath
        self.targetFPS = targetFPS
        self.internalRes = internalRes
        self.metalFXScale = metalFXScale
        self.ueConfigSubpath = ueConfigSubpath
        self.launchArgs = launchArgs
        self.env = env
        self.ueEngineINI = ueEngineINI
    }

    public var resolutionDimensions: (width: Int, height: Int)? {
        guard let raw = internalRes else { return nil }
        let parts = raw.lowercased().split(separator: "x")
        guard parts.count == 2, let w = Int(parts[0]), let h = Int(parts[1]), w > 0, h > 0 else {
            return nil
        }
        return (w, h)
    }
}

public enum GameProfileLoader {
    public static func load(
        appID: String,
        profilesDirectory: URL? = nil,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> GameLaunchProfile? {
        let filename = "\(appID).toml"
        var candidates: [URL] = []
        if let profilesDirectory {
            candidates.append(profilesDirectory.appendingPathComponent(filename))
        }
        candidates.append(homeDirectory.appendingPathComponent(".m4run/profiles/\(filename)"))
        if let bundledProfiles = Bundle.main.resourceURL?.appendingPathComponent("profiles/\(filename)") {
            candidates.append(bundledProfiles)
        }

        // Walk up from current working directory to locate repo `profiles/` when running locally
        var dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        for _ in 0..<5 {
            candidates.append(dir.appendingPathComponent("profiles/\(filename)"))
            let parent = dir.deletingLastPathComponent()
            if parent.path == dir.path { break }
            dir = parent
        }

        for url in candidates {
            if FileManager.default.isReadableFile(atPath: url.path),
               let raw = try? String(contentsOf: url, encoding: .utf8) {
                return parse(raw, appID: appID)
            }
        }
        return nil
    }

    public static func parse(_ raw: String, appID: String) -> GameLaunchProfile {
        var section = ""
        var topStrings: [String: String] = [:]
        var topArrays: [String: [String]] = [:]
        var envTable: [String: String] = [:]
        var ueTable: [String: String] = [:]

        for rawLine in raw.components(separatedBy: .newlines) {
            let line = stripTOMLComment(rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            if line.hasPrefix("[") && line.hasSuffix("]") {
                section = String(line.dropFirst().dropLast())
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                continue
            }

            guard let eqIdx = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<eqIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
            let valRaw = String(line[line.index(after: eqIdx)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { continue }

            if section == "env" {
                envTable[key] = unquote(valRaw)
            } else if section == "ue_engine_ini" {
                ueTable[key] = unquote(valRaw)
            } else if section.isEmpty {
                if valRaw.hasPrefix("[") && valRaw.hasSuffix("]") {
                    topArrays[key] = parseStringArray(valRaw)
                } else {
                    topStrings[key] = unquote(valRaw)
                }
            }
        }

        let name = topStrings["name"] ?? "Steam App \(appID)"
        let backendRaw = (topStrings["preferred_backend"] ?? "dxmt").lowercased()
        let backend = SteaMetalRunMode(rawValue: backendRaw) ?? .dxmt
        let direct = (topStrings["direct_launch"] ?? "false").lowercased() == "true"
        let targetFPS = Int(topStrings["target_fps"] ?? "") ?? 60
        let metalFX = Double(topStrings["metalfx_scale"] ?? "") ?? 1.0

        return GameLaunchProfile(
            appID: appID,
            name: name,
            preferredBackend: backend,
            directLaunch: direct,
            installDirName: nonEmpty(topStrings["install_dir_name"]),
            exeRelPath: nonEmpty(topStrings["exe_rel_path"]),
            targetFPS: max(30, min(240, targetFPS)),
            internalRes: nonEmpty(topStrings["internal_res"]),
            metalFXScale: max(1.0, min(2.0, metalFX)),
            ueConfigSubpath: nonEmpty(topStrings["ue_config_subpath"]),
            launchArgs: topArrays["launch_args"] ?? [],
            env: envTable,
            ueEngineINI: ueTable
        )
    }

    private static func stripTOMLComment(_ line: String) -> String {
        var inQuotes = false
        var escaped = false
        var out = ""
        for ch in line {
            if escaped {
                out.append(ch)
                escaped = false
                continue
            }
            if ch == "\\" && inQuotes {
                out.append(ch)
                escaped = true
                continue
            }
            if ch == "\"" {
                inQuotes.toggle()
                out.append(ch)
                continue
            }
            if ch == "#" && !inQuotes {
                break
            }
            out.append(ch)
        }
        return out
    }

    private static func unquote(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count >= 2 && trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"") {
            let inner = String(trimmed.dropFirst().dropLast())
            return inner
                .replacingOccurrences(of: "\\\"", with: "\"")
                .replacingOccurrences(of: "\\\\", with: "\\")
        }
        return trimmed
    }

    private static func parseStringArray(_ raw: String) -> [String] {
        let inner = String(raw.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !inner.isEmpty else { return [] }
        var items: [String] = []
        var current = ""
        var inQuotes = false
        for ch in inner {
            if ch == "\"" {
                inQuotes.toggle()
                current.append(ch)
            } else if ch == "," && !inQuotes {
                let cleaned = unquote(current)
                if !cleaned.isEmpty { items.append(cleaned) }
                current = ""
            } else {
                current.append(ch)
            }
        }
        let tail = unquote(current)
        if !tail.isEmpty { items.append(tail) }
        return items
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }
}
