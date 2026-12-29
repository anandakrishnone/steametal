import Foundation
import Security
import os

// MARK: - Pure-Swift Protobuf Encoder for Valve IAuthenticationService

public struct SteamProtoWriter: Sendable {
    public private(set) var data = Data()

    public init() {}

    public mutating func writeVarint(field: Int, value: UInt64) {
        let tag = (UInt64(field) << 3) | 0
        appendRawVarint(tag)
        appendRawVarint(value)
    }

    public mutating func writeFixed64(field: Int, value: UInt64) {
        let tag = (UInt64(field) << 3) | 1
        appendRawVarint(tag)
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { raw in
            data.append(contentsOf: raw)
        }
    }

    public mutating func writeBytes(field: Int, bytes: Data) {
        let tag = (UInt64(field) << 3) | 2
        appendRawVarint(tag)
        appendRawVarint(UInt64(bytes.count))
        data.append(bytes)
    }

    public mutating func writeString(field: Int, value: String) {
        writeBytes(field: field, bytes: Data(value.utf8))
    }

    public func base64EncodedString() -> String {
        data.base64EncodedString()
    }

    private mutating func appendRawVarint(_ input: UInt64) {
        var v = input
        while v >= 0x80 {
            data.append(UInt8((v & 0x7F) | 0x80))
            v >>= 7
        }
        data.append(UInt8(v & 0x7F))
    }
}

// MARK: - Steam JWT Payload Decoder (SteamID + Expiration + Audience)

public struct SteamJWTPayload: Sendable, Equatable {
    public let sub: String
    public let exp: TimeInterval?
    public let iss: String?
    public let aud: [String]

    public init(sub: String, exp: TimeInterval? = nil, iss: String? = nil, aud: [String] = []) {
        self.sub = sub
        self.exp = exp
        self.iss = iss
        self.aud = aud
    }

    public var supportsMobileTokenRefresh: Bool {
        aud.contains("mobile")
    }

    public static func decode(token: String) -> SteamJWTPayload? {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2 else { return nil }
        var b64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = b64.count % 4
        if rem > 0 {
            b64.append(String(repeating: "=", count: 4 - rem))
        }
        guard let decoded = Data(base64Encoded: b64),
              let json = try? JSONSerialization.jsonObject(with: decoded) as? [String: Any],
              let sub = json["sub"] as? String, !sub.isEmpty else {
            return nil
        }
        let exp: TimeInterval? = {
            if let num = json["exp"] as? Double { return num }
            if let num = json["exp"] as? Int { return TimeInterval(num) }
            return nil
        }()
        let iss = json["iss"] as? String
        let aud: [String] = {
            if let arr = json["aud"] as? [String] { return arr }
            if let single = json["aud"] as? String { return [single] }
            return []
        }()
        return SteamJWTPayload(sub: sub, exp: exp, iss: iss, aud: aud)
    }
}

// MARK: - Pure-Swift RSA PKCS#1 ASN.1 DER Public Key Encoder & Encryptor

public enum SteamRSAEncryptor {
    public static func hexToBytes(_ hex: String) -> Data? {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        let padded = cleaned.count % 2 == 0 ? cleaned : "0" + cleaned
        var out = Data()
        out.reserveCapacity(padded.count / 2)
        var idx = padded.startIndex
        while idx < padded.endIndex {
            let next = padded.index(idx, offsetBy: 2)
            guard let byte = UInt8(padded[idx..<next], radix: 16) else { return nil }
            out.append(byte)
            idx = next
        }
        return out
    }

    /// Encodes hex RSA modulus + exponent as ASN.1 DER `RSAPublicKey` (`SEQUENCE { INTEGER n, INTEGER e }`)
    /// directly consumable by macOS `SecKeyCreateWithData` with zero third-party crypto dependencies.
    public static func buildPKCS1PublicKeyDER(modulusHex: String, exponentHex: String) -> Data? {
        guard let modBytes = hexToBytes(modulusHex),
              let expBytes = hexToBytes(exponentHex),
              !modBytes.isEmpty, !expBytes.isEmpty else {
            return nil
        }
        let modInt = derInteger(modBytes)
        let expInt = derInteger(expBytes)
        var body = Data()
        body.append(modInt)
        body.append(expInt)
        return derSequence(body)
    }

    public static func encryptPassword(
        _ password: String,
        modulusHex: String,
        exponentHex: String
    ) throws -> String {
        guard let der = buildPKCS1PublicKeyDER(modulusHex: modulusHex, exponentHex: exponentHex) else {
            throw SteamAuthError.malformedResponse
        }
        let attrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic
        ]
        var keyError: Unmanaged<CFError>?
        guard let secKey = SecKeyCreateWithData(der as CFData, attrs as CFDictionary, &keyError) else {
            throw SteamAuthError.malformedResponse
        }
        var encError: Unmanaged<CFError>?
        guard let encrypted = SecKeyCreateEncryptedData(
            secKey,
            .rsaEncryptionPKCS1,
            Data(password.utf8) as CFData,
            &encError
        ) as Data? else {
            throw SteamAuthError.malformedResponse
        }
        return encrypted.base64EncodedString()
    }

    private static func derInteger(_ rawBytes: Data) -> Data {
        var bytes = Array(rawBytes)
        while bytes.count > 1 && bytes.first == 0x00 {
            bytes.removeFirst()
        }
        if let first = bytes.first, (first & 0x80) != 0 {
            bytes.insert(0x00, at: 0)
        }
        var out = Data([0x02])
        out.append(derLength(bytes.count))
        out.append(contentsOf: bytes)
        return out
    }

    private static func derSequence(_ body: Data) -> Data {
        var out = Data([0x30])
        out.append(derLength(body.count))
        out.append(body)
        return out
    }

    private static func derLength(_ length: Int) -> Data {
        if length < 0x80 {
            return Data([UInt8(length)])
        }
        var temp = length
        var octets: [UInt8] = []
        while temp > 0 {
            octets.insert(UInt8(temp & 0xFF), at: 0)
            temp >>= 8
        }
        return Data([UInt8(0x80 | octets.count)] + octets)
    }
}

// MARK: - Steam Authentication Domain Types

public enum SteamGuardCodeType: Int, Sendable, Equatable {
    case emailCode = 2
    case deviceCode = 3
    case deviceConfirmation = 4

    public var promptLabel: String {
        switch self {
        case .emailCode: return "Enter the 5-character Steam Guard code sent to your email."
        case .deviceCode: return "Enter the 5-character Steam Guard code from your Steam mobile app."
        case .deviceConfirmation: return "Approve this sign-in in your Steam mobile app."
        }
    }
}

public struct SteamAuthChallenge: Sendable, Equatable {
    public let clientID: UInt64
    public let steamID: UInt64
    public let requestID: String
    public let accountName: String
    public let codeType: SteamGuardCodeType
    public let pollIntervalSeconds: Double
    public let allowsCodeFallback: Bool

    public init(
        clientID: UInt64,
        steamID: UInt64,
        requestID: String,
        accountName: String,
        codeType: SteamGuardCodeType,
        pollIntervalSeconds: Double = 5.0,
        allowsCodeFallback: Bool = false
    ) {
        self.clientID = clientID
        self.steamID = steamID
        self.requestID = requestID
        self.accountName = accountName
        self.codeType = codeType
        self.pollIntervalSeconds = pollIntervalSeconds
        self.allowsCodeFallback = allowsCodeFallback
    }
}

public enum SteamAuthPollOutcome: Sendable, Equatable {
    case pending(newClientID: String?, newChallengeURL: String?, hadRemoteInteraction: Bool)
    case completed(SteamAuthSession)
    case expired
}

public enum SteamAuthState: Sendable, Equatable {
    case idle
    case awaitingQRScan(challengeURL: String)
    case authenticating
    case awaitingGuardCode(challenge: SteamAuthChallenge, message: String)
    case awaitingDeviceConfirmation(challenge: SteamAuthChallenge)
    case invalidCredentials(message: String)
    case authenticated(accountName: String)

    public var isAuthenticated: Bool {
        if case .authenticated = self { return true }
        return false
    }

    public var errorMessage: String? {
        if case let .invalidCredentials(msg) = self { return msg }
        return nil
    }

    public var activeGuardChallenge: SteamAuthChallenge? {
        switch self {
        case .awaitingGuardCode(let challenge, _): return challenge
        case .awaitingDeviceConfirmation(let challenge): return challenge
        default: return nil
        }
    }
}

public struct SteamQRSession: Sendable, Equatable {
    public let clientID: String
    public let challengeURL: String
    public let requestID: String
    public let pollIntervalSeconds: Double

    public init(
        clientID: String,
        challengeURL: String,
        requestID: String,
        pollIntervalSeconds: Double = 5.0
    ) {
        self.clientID = clientID
        self.challengeURL = challengeURL
        self.requestID = requestID
        self.pollIntervalSeconds = pollIntervalSeconds
    }
}

public struct SteamAuthResult: Sendable, Equatable {
    public let accountName: String
    public let refreshToken: String?
    public let accessToken: String?
    public let steamID: String?
    public let challenge: SteamAuthChallenge?

    public init(
        accountName: String,
        refreshToken: String? = nil,
        accessToken: String? = nil,
        steamID: String? = nil,
        challenge: SteamAuthChallenge? = nil
    ) {
        self.accountName = accountName
        self.refreshToken = refreshToken
        self.accessToken = accessToken
        self.steamID = steamID
        self.challenge = challenge
    }

    public var session: SteamAuthSession? {
        guard let refreshToken, !refreshToken.isEmpty else { return nil }
        let resolvedSteamID = steamID
            ?? SteamJWTPayload.decode(token: refreshToken)?.sub
            ?? SteamJWTPayload.decode(token: accessToken ?? "")?.sub
            ?? ""
        guard !resolvedSteamID.isEmpty else { return nil }
        return SteamAuthSession(
            steamID: resolvedSteamID,
            accountName: accountName,
            refreshToken: refreshToken,
            accessToken: accessToken ?? ""
        )
    }
}

public enum SteamAuthError: Error, Sendable, Equatable {
    case invalidCredentials
    case invalidGuardCode
    case steamGuardRequired(SteamAuthChallenge)
    case sessionExpired
    case networkFailure(String)
    case malformedResponse
}

public protocol SteamAuthServicing: Sendable {
    func beginQRSession() async throws -> SteamQRSession
    func pollAuthSession(clientID: String, requestID: String) async throws -> SteamAuthPollOutcome
    func signInWithCredentials(accountName: String, password: String) async throws -> SteamAuthResult
    func submitSteamGuardCode(
        clientID: UInt64,
        steamID: UInt64,
        code: String,
        codeType: SteamGuardCodeType
    ) async throws
    func refreshAccessToken(refreshToken: String, steamID: String) async throws -> String
}

public extension SteamAuthServicing {
    func pollAuthSession(clientID: String, requestID: String) async throws -> SteamAuthPollOutcome {
        .pending(newClientID: nil, newChallengeURL: nil, hadRemoteInteraction: false)
    }

    func submitSteamGuardCode(
        clientID: UInt64,
        steamID: UInt64,
        code: String,
        codeType: SteamGuardCodeType
    ) async throws {}

    func refreshAccessToken(refreshToken: String, steamID: String) async throws -> String {
        ""
    }
}

// MARK: - Live Valve IAuthenticationService Implementation (Pure-Swift Protobuf + RSA)

public struct LiveSteamAuthService: SteamAuthServicing {
    public static let baseURL = URL(string: "https://api.steampowered.com/IAuthenticationService")!
    public static let deviceFriendlyName = "SteaMetal on Apple Silicon"

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public static var beginQRURL: URL {
        baseURL.appendingPathComponent("BeginAuthSessionViaQR/v1/")
    }

    public static var beginCredentialsURL: URL {
        baseURL.appendingPathComponent("BeginAuthSessionViaCredentials/v1/")
    }

    public static var pollStatusURL: URL {
        baseURL.appendingPathComponent("PollAuthSessionStatus/v1/")
    }

    public static var rsaPublicKeyURL: URL {
        baseURL.appendingPathComponent("GetPasswordRSAPublicKey/v1/")
    }

    public static var updateGuardCodeURL: URL {
        baseURL.appendingPathComponent("UpdateAuthSessionWithSteamGuardCode/v1/")
    }

    public static var generateAccessTokenURL: URL {
        baseURL.appendingPathComponent("GenerateAccessTokenForApp/v1/")
    }

    public static let finalizeLoginURL = URL(
        string: "https://login.steampowered.com/jwt/finalizelogin"
    )!

    /// MobileApp platform headers required by Valve for HTTP Web API `GenerateAccessTokenForApp/v1/`.
    public static let mobileAppHeaders: [String: String] = [
        "User-Agent": "okhttp/4.9.2",
        "Cookie": "mobileClient=android; mobileClientVersion=777777 3.10.3"
    ]

    public func beginQRSession() async throws -> SteamQRSession {
        var deviceDetails = SteamProtoWriter()
        deviceDetails.writeString(field: 1, value: Self.deviceFriendlyName)
        deviceDetails.writeVarint(field: 2, value: 3) // EAuthTokenPlatformType_MobileApp

        var writer = SteamProtoWriter()
        writer.writeString(field: 1, value: Self.deviceFriendlyName)
        writer.writeVarint(field: 2, value: 3) // EAuthTokenPlatformType_MobileApp
        writer.writeBytes(field: 3, bytes: deviceDetails.data)
        writer.writeString(field: 4, value: "Mobile")

        let (data, http) = try await postProtobuf(
            to: Self.beginQRURL,
            writer: writer,
            extraHeaders: Self.mobileAppHeaders
        )
        try validateHTTPAndEResult(http)

        struct QRPayload: Decodable {
            struct Body: Decodable {
                let client_id: String?
                let challenge_url: String?
                let request_id: String?
                let interval: Double?
            }
            let response: Body
        }

        guard let decoded = try? JSONDecoder().decode(QRPayload.self, from: data),
              let clientID = decoded.response.client_id, !clientID.isEmpty,
              let challengeURL = decoded.response.challenge_url, !challengeURL.isEmpty,
              let requestID = decoded.response.request_id, !requestID.isEmpty else {
            throw SteamAuthError.malformedResponse
        }

        return SteamQRSession(
            clientID: clientID,
            challengeURL: challengeURL,
            requestID: requestID,
            pollIntervalSeconds: decoded.response.interval ?? 5.0
        )
    }

    public func pollAuthSession(clientID: String, requestID: String) async throws -> SteamAuthPollOutcome {
        guard let clientIDNum = UInt64(clientID),
              let requestBytes = Data(base64Encoded: requestID) else {
            throw SteamAuthError.malformedResponse
        }

        var writer = SteamProtoWriter()
        writer.writeVarint(field: 1, value: clientIDNum)
        writer.writeBytes(field: 2, bytes: requestBytes)

        let (data, http) = try await postProtobuf(
            to: Self.pollStatusURL,
            writer: writer,
            extraHeaders: Self.mobileAppHeaders
        )
        if let eResult = httpEResult(http), eResult == 27 || eResult == 42 {
            return .expired
        }
        try validateHTTPAndEResult(http)

        struct PollPayload: Decodable {
            struct Body: Decodable {
                let new_client_id: String?
                let new_challenge_url: String?
                let refresh_token: String?
                let access_token: String?
                let had_remote_interaction: Bool?
                let account_name: String?
            }
            let response: Body
        }

        guard let decoded = try? JSONDecoder().decode(PollPayload.self, from: data) else {
            throw SteamAuthError.malformedResponse
        }
        let body = decoded.response

        if let refresh = body.refresh_token, !refresh.isEmpty {
            let access = body.access_token ?? ""
            let steamID = SteamJWTPayload.decode(token: refresh)?.sub
                ?? SteamJWTPayload.decode(token: access)?.sub
                ?? ""
            let account = body.account_name ?? "Steam Player"
            let session = SteamAuthSession(
                steamID: steamID,
                accountName: account,
                refreshToken: refresh,
                accessToken: access
            )
            return .completed(session)
        }

        return .pending(
            newClientID: body.new_client_id,
            newChallengeURL: body.new_challenge_url,
            hadRemoteInteraction: body.had_remote_interaction ?? false
        )
    }

    public func signInWithCredentials(accountName: String, password: String) async throws -> SteamAuthResult {
        let trimmedAccount = accountName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedAccount.isEmpty && !trimmedPassword.isEmpty else {
            throw SteamAuthError.invalidCredentials
        }

        // Step 1: Fetch account RSA public key + timestamp via GET protobuf
        var rsaWriter = SteamProtoWriter()
        rsaWriter.writeString(field: 1, value: trimmedAccount)
        let (rsaData, rsaHTTP) = try await getProtobuf(from: Self.rsaPublicKeyURL, writer: rsaWriter)
        try validateHTTPAndEResult(rsaHTTP)

        struct RSAPayload: Decodable {
            struct Body: Decodable {
                let publickey_mod: String?
                let publickey_exp: String?
                let timestamp: String?
            }
            let response: Body
        }

        guard let rsaDecoded = try? JSONDecoder().decode(RSAPayload.self, from: rsaData),
              let modHex = rsaDecoded.response.publickey_mod,
              let expHex = rsaDecoded.response.publickey_exp,
              let tsString = rsaDecoded.response.timestamp,
              let timestamp = UInt64(tsString) else {
            throw SteamAuthError.malformedResponse
        }

        // Step 2: Encrypt password with pure-Swift ASN.1 DER RSA PKCS#1
        let encryptedPassword = try SteamRSAEncryptor.encryptPassword(
            trimmedPassword,
            modulusHex: modHex,
            exponentHex: expHex
        )

        // Step 3: Begin credentials auth session via POST protobuf (MobileApp platform enables HTTP token refresh)
        var deviceDetails = SteamProtoWriter()
        deviceDetails.writeString(field: 1, value: Self.deviceFriendlyName)
        deviceDetails.writeVarint(field: 2, value: 3) // EAuthTokenPlatformType_MobileApp

        var credWriter = SteamProtoWriter()
        credWriter.writeString(field: 1, value: Self.deviceFriendlyName)
        credWriter.writeString(field: 2, value: trimmedAccount)
        credWriter.writeString(field: 3, value: encryptedPassword)
        credWriter.writeVarint(field: 4, value: timestamp)
        credWriter.writeVarint(field: 5, value: 1) // remember_login = true
        credWriter.writeVarint(field: 6, value: 3) // platform_type = MobileApp
        credWriter.writeVarint(field: 7, value: 1) // persistence = Persistent
        credWriter.writeString(field: 8, value: "Mobile") // website_id
        credWriter.writeBytes(field: 9, bytes: deviceDetails.data)

        let (credData, credHTTP) = try await postProtobuf(
            to: Self.beginCredentialsURL,
            writer: credWriter,
            extraHeaders: Self.mobileAppHeaders
        )
        if let eResult = httpEResult(credHTTP), eResult == 5 || eResult == 20 {
            throw SteamAuthError.invalidCredentials
        }
        try validateHTTPAndEResult(credHTTP)

        struct CredPayload: Decodable {
            struct Confirmation: Decodable {
                let confirmation_type: Int
            }
            struct Body: Decodable {
                let client_id: String?
                let request_id: String?
                let interval: Double?
                let steamid: String?
                let allowed_confirmations: [Confirmation]?
            }
            let response: Body
        }

        guard let credDecoded = try? JSONDecoder().decode(CredPayload.self, from: credData),
              let clientIDStr = credDecoded.response.client_id,
              let clientID = UInt64(clientIDStr),
              let requestID = credDecoded.response.request_id, !requestID.isEmpty else {
            throw SteamAuthError.invalidCredentials
        }

        let steamID = UInt64(credDecoded.response.steamid ?? "") ?? 0
        let interval = credDecoded.response.interval ?? 5.0
        let confirmations = credDecoded.response.allowed_confirmations ?? []

        // Check if Steam Guard confirmation is required (prefer one-tap Mobile App approval when offered)
        let confTypes = Set(confirmations.map(\.confirmation_type))
        if confTypes.contains(SteamGuardCodeType.deviceConfirmation.rawValue) {
            let challenge = SteamAuthChallenge(
                clientID: clientID,
                steamID: steamID,
                requestID: requestID,
                accountName: trimmedAccount,
                codeType: .deviceConfirmation,
                pollIntervalSeconds: interval,
                allowsCodeFallback: confTypes.contains(SteamGuardCodeType.deviceCode.rawValue)
            )
            return SteamAuthResult(accountName: trimmedAccount, steamID: "\(steamID)", challenge: challenge)
        }
        if confTypes.contains(SteamGuardCodeType.emailCode.rawValue) {
            let challenge = SteamAuthChallenge(
                clientID: clientID,
                steamID: steamID,
                requestID: requestID,
                accountName: trimmedAccount,
                codeType: .emailCode,
                pollIntervalSeconds: interval
            )
            return SteamAuthResult(accountName: trimmedAccount, steamID: "\(steamID)", challenge: challenge)
        }
        if confTypes.contains(SteamGuardCodeType.deviceCode.rawValue) {
            let challenge = SteamAuthChallenge(
                clientID: clientID,
                steamID: steamID,
                requestID: requestID,
                accountName: trimmedAccount,
                codeType: .deviceCode,
                pollIntervalSeconds: interval
            )
            return SteamAuthResult(accountName: trimmedAccount, steamID: "\(steamID)", challenge: challenge)
        }

        // No extra confirmation needed: poll immediately for tokens
        let poll = try await pollAuthSession(clientID: clientIDStr, requestID: requestID)
        switch poll {
        case .completed(let session):
            return SteamAuthResult(
                accountName: session.accountName,
                refreshToken: session.refreshToken,
                accessToken: session.accessToken,
                steamID: session.steamID
            )
        case .pending:
            let challenge = SteamAuthChallenge(
                clientID: clientID,
                steamID: steamID,
                requestID: requestID,
                accountName: trimmedAccount,
                codeType: .deviceConfirmation,
                pollIntervalSeconds: interval
            )
            return SteamAuthResult(accountName: trimmedAccount, steamID: "\(steamID)", challenge: challenge)
        case .expired:
            throw SteamAuthError.sessionExpired
        }
    }

    public func submitSteamGuardCode(
        clientID: UInt64,
        steamID: UInt64,
        code: String,
        codeType: SteamGuardCodeType
    ) async throws {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !trimmed.isEmpty else {
            throw SteamAuthError.invalidGuardCode
        }

        var writer = SteamProtoWriter()
        writer.writeVarint(field: 1, value: clientID)
        writer.writeFixed64(field: 2, value: steamID)
        writer.writeString(field: 3, value: trimmed)
        writer.writeVarint(field: 4, value: UInt64(codeType.rawValue))

        let (_, http) = try await postProtobuf(
            to: Self.updateGuardCodeURL,
            writer: writer,
            extraHeaders: Self.mobileAppHeaders
        )
        if let eResult = httpEResult(http), eResult == 65 || eResult == 88 {
            throw SteamAuthError.invalidGuardCode
        }
        try validateHTTPAndEResult(http)
    }

    public func refreshAccessToken(refreshToken: String, steamID: String) async throws -> String {
        guard !refreshToken.isEmpty, let steamIDNum = UInt64(steamID) else {
            throw SteamAuthError.malformedResponse
        }

        // Strategy 1: IAuthenticationService/GenerateAccessTokenForApp/v1/ (works natively for MobileApp tokens)
        var writer = SteamProtoWriter()
        writer.writeString(field: 1, value: refreshToken)
        writer.writeFixed64(field: 2, value: steamIDNum)
        writer.writeVarint(field: 3, value: 0) // k_ETokenRenewalType_None

        let payload = SteamJWTPayload.decode(token: refreshToken)
        let extraHeaders = (payload?.supportsMobileTokenRefresh == true) ? Self.mobileAppHeaders : [:]

        var primaryError: Error?
        do {
            let (data, http) = try await postProtobuf(
                to: Self.generateAccessTokenURL,
                writer: writer,
                extraHeaders: extraHeaders
            )
            try validateHTTPAndEResult(http)

            struct TokenPayload: Decodable {
                struct Body: Decodable {
                    let access_token: String?
                }
                let response: Body
            }

            if let decoded = try? JSONDecoder().decode(TokenPayload.self, from: data),
               let token = decoded.response.access_token, !token.isEmpty {
                return token
            }
            primaryError = SteamAuthError.malformedResponse
        } catch {
            primaryError = error
        }

        // Strategy 2: Steam web session finalizelogin exchange (recovers existing SteamClient / WebBrowser tokens
        // when Valve rejects direct HTTP GenerateAccessTokenForApp with EResult 15 AccessDenied)
        if let finalizedToken = try? await refreshAccessTokenViaFinalizeLogin(
            refreshToken: refreshToken,
            steamID: steamID
        ), !finalizedToken.isEmpty {
            return finalizedToken
        }

        throw primaryError ?? SteamAuthError.sessionExpired
    }

    private static let authLogger = Logger(subsystem: "in.airaai.steametal", category: "SteamAuth")

    /// Exchanges a web-capable refresh token (`SteamClient` / `WebBrowser`) via `login.steampowered.com/jwt/finalizelogin`
    /// and extracts the freshly minted access token from the `steamLoginSecure` Set-Cookie header.
    public func refreshAccessTokenViaFinalizeLogin(refreshToken: String, steamID: String) async throws -> String {
        let sessionID = Self.randomHexSessionID()
        let boundary = "SteaMetalBoundary\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
        let finalizeBody = Self.multipartFormData(
            fields: [
                ("nonce", refreshToken),
                ("sessionid", sessionID),
                ("redir", "https://steamcommunity.com/login/home/?goto=")
            ],
            boundary: boundary
        )

        var req = URLRequest(url: Self.finalizeLoginURL)
        req.httpMethod = "POST"
        req.timeoutInterval = 12.0
        req.httpShouldHandleCookies = false
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.setValue("https://steamcommunity.com", forHTTPHeaderField: "Origin")
        req.setValue("https://steamcommunity.com/", forHTTPHeaderField: "Referer")
        req.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        req.setValue("cross-site", forHTTPHeaderField: "Sec-Fetch-Site")
        req.setValue("cors", forHTTPHeaderField: "Sec-Fetch-Mode")
        req.setValue("empty", forHTTPHeaderField: "Sec-Fetch-Dest")
        req.httpBody = finalizeBody

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw SteamAuthError.networkFailure("Steam finalize login failed.")
        }

        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            Self.authLogger.warning("finalizelogin non-JSON response bytes=\(data.count, privacy: .public)")
            throw SteamAuthError.malformedResponse
        }

        let topKeys = root.keys.sorted().joined(separator: ",")
        let errorCode: Int? = {
            if let num = root["error"] as? Int { return num }
            if let str = root["error"] as? String { return Int(str) }
            return nil
        }()
        let rawTransfers = root["transfer_info"] as? [[String: Any]] ?? []
        Self.authLogger.notice("finalizelogin keys=\(topKeys, privacy: .public) transfers=\(rawTransfers.count, privacy: .public) error=\(errorCode ?? -1, privacy: .public)")

        if let errCode = errorCode, errCode != 0 && errCode != 1 {
            throw SteamAuthError.sessionExpired
        }
        guard !rawTransfers.isEmpty else {
            throw SteamAuthError.malformedResponse
        }

        let resolvedSteamID: String = {
            if let s = root["steamID"] as? String, !s.isEmpty { return s }
            if let n = root["steamID"] as? NSNumber { return n.stringValue }
            return steamID
        }()

        let prioritized = rawTransfers.sorted { lhs, rhs in
            let lURL = (lhs["url"] as? String) ?? ""
            let rURL = (rhs["url"] as? String) ?? ""
            let lPref = lURL.contains("steamcommunity.com") || lURL.contains("store.steampowered.com")
            let rPref = rURL.contains("steamcommunity.com") || rURL.contains("store.steampowered.com")
            return lPref && !rPref
        }

        for transfer in prioritized {
            guard let urlStr = transfer["url"] as? String,
                  let transferURL = URL(string: urlStr),
                  let rawParams = transfer["params"] as? [String: Any],
                  !rawParams.isEmpty else {
                continue
            }

            var fields: [(String, String)] = [("steamID", resolvedSteamID)]
            for key in rawParams.keys.sorted() {
                if let val = rawParams[key] as? String {
                    fields.append((key, val))
                } else if let num = rawParams[key] as? NSNumber {
                    fields.append((key, num.stringValue))
                }
            }

            let tBoundary = "SteaMetalTransfer\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
            var tReq = URLRequest(url: transferURL)
            tReq.httpMethod = "POST"
            tReq.timeoutInterval = 12.0
            tReq.httpShouldHandleCookies = false
            tReq.setValue("multipart/form-data; boundary=\(tBoundary)", forHTTPHeaderField: "Content-Type")
            tReq.setValue("https://steamcommunity.com", forHTTPHeaderField: "Origin")
            tReq.setValue("https://steamcommunity.com/", forHTTPHeaderField: "Referer")
            tReq.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
            tReq.httpBody = Self.multipartFormData(fields: fields, boundary: tBoundary)

            guard let (_, tResponse) = try? await session.data(for: tReq),
                  let tHTTP = tResponse as? HTTPURLResponse,
                  (200...399).contains(tHTTP.statusCode) else {
                continue
            }

            if let token = Self.extractAccessToken(fromHTTPResponse: tHTTP, url: transferURL) {
                Self.authLogger.notice("finalizelogin recovered fresh access token via \(transferURL.host ?? "steam", privacy: .public)")
                return token
            }
        }

        throw SteamAuthError.sessionExpired
    }

    /// Parses a freshly minted access token from `Set-Cookie: steamLoginSecure=<steamid>%7C%7C<access_token>`.
    public static func extractAccessToken(fromHTTPResponse http: HTTPURLResponse, url: URL) -> String? {
        var stringHeaders: [String: String] = [:]
        for (k, v) in http.allHeaderFields {
            stringHeaders[String(describing: k)] = String(describing: v)
        }
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: stringHeaders, for: url)
        for cookie in cookies where cookie.name.caseInsensitiveCompare("steamLoginSecure") == .orderedSame {
            if let token = extractAccessToken(fromSteamLoginSecureValue: cookie.value) {
                return token
            }
        }
        for (k, v) in stringHeaders where k.lowercased() == "set-cookie" {
            for segment in v.components(separatedBy: ";") {
                let trimmed = segment.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.lowercased().hasPrefix("steamloginsecure=") {
                    let rawVal = String(trimmed.dropFirst("steamloginsecure=".count))
                    if let token = extractAccessToken(fromSteamLoginSecureValue: rawVal) {
                        return token
                    }
                }
            }
        }
        return nil
    }

    public static func extractAccessToken(fromSteamLoginSecureValue rawValue: String) -> String? {
        let decoded = rawValue.removingPercentEncoding ?? rawValue
        guard let separator = decoded.range(of: "||") else { return nil }
        let token = String(decoded[separator.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return nil }
        return token
    }

    // MARK: - HTTP Helpers

    private func getProtobuf(from baseURL: URL, writer: SteamProtoWriter) async throws -> (Data, HTTPURLResponse) {
        var comps = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        comps.queryItems = [
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "input_protobuf_encoded", value: writer.base64EncodedString())
        ]
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "GET"
        req.timeoutInterval = 12.0
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw SteamAuthError.networkFailure("No HTTP response from Steam.")
        }
        return (data, http)
    }

    private func postProtobuf(
        to baseURL: URL,
        writer: SteamProtoWriter,
        extraHeaders: [String: String] = [:]
    ) async throws -> (Data, HTTPURLResponse) {
        var comps = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "format", value: "json")]

        var req = URLRequest(url: comps.url!)
        req.httpMethod = "POST"
        req.timeoutInterval = 12.0
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        for (header, value) in extraHeaders {
            req.setValue(value, forHTTPHeaderField: header)
        }

        let encodedProto = Self.formPercentEncode(writer.base64EncodedString())
        req.httpBody = Data("input_protobuf_encoded=\(encodedProto)".utf8)

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw SteamAuthError.networkFailure("No HTTP response from Steam.")
        }
        return (data, http)
    }

    private static func randomHexSessionID() -> String {
        (0..<12).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
    }

    private static func multipartFormData(fields: [(String, String)], boundary: String) -> Data {
        var body = Data()
        for (name, value) in fields {
            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".utf8))
            body.append(Data("\(value)\r\n".utf8))
        }
        body.append(Data("--\(boundary)--\r\n".utf8))
        return body
    }

    private func httpEResult(_ http: HTTPURLResponse) -> Int? {
        for (k, v) in http.allHeaderFields {
            if String(describing: k).lowercased() == "x-eresult" {
                return Int(String(describing: v).trimmingCharacters(in: .whitespaces))
            }
        }
        return nil
    }

    private func validateHTTPAndEResult(_ http: HTTPURLResponse) throws {
        guard (200...299).contains(http.statusCode) else {
            throw SteamAuthError.networkFailure("Steam returned HTTP \(http.statusCode).")
        }
        if let eResult = httpEResult(http), eResult != 1 {
            if eResult == 5 || eResult == 20 {
                throw SteamAuthError.invalidCredentials
            }
            if eResult == 65 || eResult == 88 {
                throw SteamAuthError.invalidGuardCode
            }
            throw SteamAuthError.networkFailure("Steam authentication error (EResult \(eResult)).")
        }
    }

    private static func formPercentEncode(_ raw: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return raw.addingPercentEncoding(withAllowedCharacters: allowed) ?? raw
    }
}

// MARK: - Local Preview Auth Service (Deterministic Local Verification)

public struct PreviewSteamAuthService: SteamAuthServicing {
    public init() {}

    public func beginQRSession() async throws -> SteamQRSession {
        SteamQRSession(
            clientID: "preview-client",
            challengeURL: "https://s.team/q/1/preview",
            requestID: "preview-request",
            pollIntervalSeconds: 5.0
        )
    }

    public func signInWithCredentials(accountName: String, password: String) async throws -> SteamAuthResult {
        let trimmedPass = password.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let trimmedUser = accountName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedPass.isEmpty || trimmedPass == "wrong" || trimmedPass == "wrongpass12" {
            throw SteamAuthError.invalidCredentials
        }
        let resolvedUser = trimmedUser.isEmpty ? "Steam Player" : trimmedUser
        return SteamAuthResult(accountName: resolvedUser, refreshToken: nil)
    }
}
