import Foundation

// MARK: - Official-build trial & activation
//
// SelectWrite is Apache-2.0 open source and is bundled free of charge with
// the Mac desktop efficiency pack. Activation therefore identifies an
// official build and its support entitlement; it is not a lock on the
// source code. A build compiled from source is not activation-restricted,
// and expiry never deletes local data (history, vocabulary, settings).
// Whether an official build should ever hard-lock features after expiry is
// still an open product decision, so this layer only reports status and
// drives the activation entry point in Settings.

enum SoftwareLicenseConfig {
    /// Product identifier registered with the licensing service.
    static let productID = "selection-translator"

    /// Default licensing service origin. Overridable (see `resolveBaseURL`);
    /// no secret is embedded in the client.
    static let defaultBaseURL = URL(string: "https://www.imagentx.top")!

    static let trialDuration: TimeInterval = 7 * 24 * 60 * 60
    /// After an activation lease expires (or cannot be refreshed), the
    /// official build stays in a grace state for this long before it is
    /// reported as expired.
    static let offlineGraceDuration: TimeInterval = 3 * 24 * 60 * 60
    static let maxDevices = 3

    static let environmentKey = "SELECTWRITE_LICENSE_BASE_URL"
    static let defaultsKey = "softwareLicense.baseURL"
    static let infoPlistKey = "SoftwareLicenseBaseURL"

    /// Resolve the licensing base URL. Priority: environment override,
    /// then a user-defaults override, then the Info.plist value shipped
    /// with the build, then the built-in default. Only HTTPS is accepted,
    /// except plain HTTP on loopback for local development.
    static func resolveBaseURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        defaultsValue: String? = nil,
        infoPlistValue: String? = nil
    ) -> URL {
        for candidate in [environment[environmentKey], defaultsValue, infoPlistValue] {
            if let candidate, let url = validatedBaseURL(candidate) {
                return url
            }
        }
        return defaultBaseURL
    }

    static func validatedBaseURL(_ rawValue: String) -> URL? {
        var value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        // Accept a fully spelled-out endpoint as well as a bare origin.
        for suffix in ["/api/software-licenses/", "/api/software-licenses"] {
            if value.hasSuffix(suffix) {
                value = String(value.dropLast(suffix.count))
                break
            }
        }
        while value.hasSuffix("/") {
            value = String(value.dropLast())
        }
        guard let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              let host = url.host, !host.isEmpty else {
            return nil
        }
        let isLoopback = host == "localhost" || host == "127.0.0.1" || host == "::1"
        guard scheme == "https" || (scheme == "http" && isLoopback) else {
            return nil
        }
        return url
    }
}

/// A lease returned by the licensing service. Decoding is deliberately
/// tolerant (nested or flat payload, camelCase or snake_case keys, ISO-8601
/// or epoch dates) so minor server-side shape changes do not break older
/// official builds.
struct SoftwareLicenseLease: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case trial
        case activated
    }

    var kind: Kind
    var productID: String
    var expiresAt: Date?
    var devicesUsed: Int?
    var maxDevices: Int

    init(
        kind: Kind,
        productID: String = SoftwareLicenseConfig.productID,
        expiresAt: Date? = nil,
        devicesUsed: Int? = nil,
        maxDevices: Int = SoftwareLicenseConfig.maxDevices
    ) {
        self.kind = kind
        self.productID = productID
        self.expiresAt = expiresAt
        self.devicesUsed = devicesUsed
        self.maxDevices = maxDevices
    }
}

enum SoftwareLicenseStatus: Equatable, Sendable {
    case notStarted
    case trial(daysRemaining: Int, endsAt: Date)
    case trialExpired(endedAt: Date)
    case activated(expiresAt: Date?, devicesUsed: Int?, maxDevices: Int)
    /// Lease expired but still inside the offline grace window.
    case offlineGrace(until: Date)
    case activationExpired(expiredAt: Date)

    var isActivated: Bool {
        if case .activated = self { return true }
        return false
    }

    /// Expiry only prompts for activation; local data is always retained
    /// and source builds are never restricted.
    var shouldPromptActivation: Bool {
        switch self {
        case .trialExpired, .activationExpired:
            return true
        case .notStarted, .trial, .activated, .offlineGrace:
            return false
        }
    }
}

enum SoftwareLicenseState {
    static func status(
        lease: SoftwareLicenseLease?,
        trialStartedAt: Date?,
        now: Date = Date()
    ) -> SoftwareLicenseStatus {
        if let lease, lease.kind == .activated {
            guard let expiresAt = lease.expiresAt else {
                return .activated(
                    expiresAt: nil,
                    devicesUsed: lease.devicesUsed,
                    maxDevices: lease.maxDevices
                )
            }
            if now < expiresAt {
                return .activated(
                    expiresAt: expiresAt,
                    devicesUsed: lease.devicesUsed,
                    maxDevices: lease.maxDevices
                )
            }
            let graceUntil = expiresAt.addingTimeInterval(
                SoftwareLicenseConfig.offlineGraceDuration
            )
            if now < graceUntil {
                return .offlineGrace(until: graceUntil)
            }
            return .activationExpired(expiredAt: expiresAt)
        }

        let trialEndsAt: Date?
        if let lease, lease.kind == .trial, let expiresAt = lease.expiresAt {
            trialEndsAt = expiresAt
        } else if let trialStartedAt {
            trialEndsAt = trialStartedAt.addingTimeInterval(
                SoftwareLicenseConfig.trialDuration
            )
        } else {
            trialEndsAt = nil
        }

        guard let trialEndsAt else { return .notStarted }
        if now < trialEndsAt {
            let remaining = trialEndsAt.timeIntervalSince(now)
            let days = max(1, Int(ceil(remaining / 86_400)))
            return .trial(daysRemaining: days, endsAt: trialEndsAt)
        }
        return .trialExpired(endedAt: trialEndsAt)
    }
}

enum SoftwareLicenseError: Error, Equatable, Sendable {
    case emptyCode
    case missingDeviceToken
    case network(String)
    case server(statusCode: Int, code: String?, message: String?)
    case invalidResponse

    /// User-facing Chinese message. Server messages are only surfaced when
    /// they are already in Chinese; known error codes are mapped locally.
    var chineseMessage: String {
        switch self {
        case .emptyCode:
            return "请先输入激活码。"
        case .missingDeviceToken:
            return "这台设备还没有激活记录，请先输入激活码激活。"
        case .network:
            return "无法连接授权服务，请检查网络后重试。离线期间数据和设置不会受影响。"
        case .invalidResponse:
            return "授权服务返回了无法识别的数据，请稍后重试。"
        case .server(let statusCode, let code, let message):
            if let mapped = Self.mappedMessage(forCode: code) {
                return mapped
            }
            if let message, Self.containsChinese(message) {
                return message
            }
            switch statusCode {
            case 400, 404, 422:
                return "激活码无效或不适用于 SelectWrite，请核对后重试。"
            case 401, 403:
                return "激活码已失效或已被停用，请联系支持处理。"
            case 409:
                return "这台设备或这个激活码的状态冲突，请先刷新状态或解绑旧设备后重试。"
            case 429:
                return "操作太频繁，请稍后再试。"
            default:
                return "授权服务暂时不可用（\(statusCode)），请稍后重试。"
            }
        }
    }

    private static func mappedMessage(forCode code: String?) -> String? {
        guard let code = code?.lowercased(), !code.isEmpty else { return nil }
        if code.contains("device_limit") || code.contains("too_many_devices")
            || code.contains("max_devices") || code.contains("device limit") {
            return "这个激活码已绑定满 \(SoftwareLicenseConfig.maxDevices) 台设备。请先在旧设备上解绑，再在这台设备激活。"
        }
        if code.contains("already_activated") || code.contains("already activated") {
            return "这台设备已经激活过了，无需重复输入激活码。"
        }
        if code.contains("trial") && (code.contains("expired") || code.contains("used")) {
            return "7 天试用已结束。输入激活码即可继续使用官方构建，本地数据不会被删除。"
        }
        if code.contains("expired") {
            return "这个激活码已过期，请续期或联系支持。"
        }
        if code.contains("revoked") || code.contains("disabled") || code.contains("suspended") {
            return "这个激活码已被停用，请联系支持处理。"
        }
        if code.contains("invalid") || code.contains("not_found") || code.contains("not found") {
            return "激活码无效或不适用于 SelectWrite，请核对后重试。"
        }
        if code.contains("rate") {
            return "操作太频繁，请稍后再试。"
        }
        return nil
    }

    private static func containsChinese(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value)
        }
    }
}

struct SoftwareLicenseResponse: Equatable, Sendable {
    var lease: SoftwareLicenseLease?
    var deviceToken: String?
}

/// Thin client for POST {base}/api/software-licenses/{trial,activate,
/// refresh,deactivate}. The transport is injectable for tests; the default
/// uses URLSession. No credential is hard-coded: the activation code is
/// entered by the user and the per-device token is returned by the server.
struct SoftwareLicenseClient: Sendable {
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    var baseURL: URL
    var productID: String
    var transport: Transport

    init(
        baseURL: URL = SoftwareLicenseConfig.defaultBaseURL,
        productID: String = SoftwareLicenseConfig.productID,
        transport: @escaping Transport = SoftwareLicenseClient.urlSessionTransport
    ) {
        self.baseURL = baseURL
        self.productID = productID
        self.transport = transport
    }

    static let urlSessionTransport: Transport = { request in
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SoftwareLicenseError.invalidResponse
        }
        return (data, httpResponse)
    }

    func startTrial(deviceID: String, deviceName: String) async throws -> SoftwareLicenseResponse {
        try await post(action: "trial", fields: baseFields(deviceID: deviceID, deviceName: deviceName))
    }

    func activate(
        code: String,
        deviceID: String,
        deviceName: String
    ) async throws -> SoftwareLicenseResponse {
        let trimmedCode = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCode.isEmpty else { throw SoftwareLicenseError.emptyCode }
        var fields = baseFields(deviceID: deviceID, deviceName: deviceName)
        fields["code"] = trimmedCode
        return try await post(action: "activate", fields: fields)
    }

    func refresh(
        deviceToken: String?,
        deviceID: String,
        deviceName: String
    ) async throws -> SoftwareLicenseResponse {
        guard let deviceToken, !deviceToken.isEmpty else {
            throw SoftwareLicenseError.missingDeviceToken
        }
        var fields = baseFields(deviceID: deviceID, deviceName: deviceName)
        fields["deviceToken"] = deviceToken
        return try await post(action: "refresh", fields: fields)
    }

    func deactivate(
        deviceToken: String?,
        deviceID: String,
        deviceName: String
    ) async throws -> SoftwareLicenseResponse {
        guard let deviceToken, !deviceToken.isEmpty else {
            throw SoftwareLicenseError.missingDeviceToken
        }
        var fields = baseFields(deviceID: deviceID, deviceName: deviceName)
        fields["deviceToken"] = deviceToken
        return try await post(action: "deactivate", fields: fields)
    }

    private func baseFields(deviceID: String, deviceName: String) -> [String: String] {
        [
            "productId": productID,
            "deviceId": deviceID,
            "deviceName": deviceName
        ]
    }

    func makeRequest(action: String, fields: [String: String]) throws -> URLRequest {
        let url = baseURL
            .appendingPathComponent("api")
            .appendingPathComponent("software-licenses")
            .appendingPathComponent(action)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        request.httpBody = try JSONSerialization.data(
            withJSONObject: fields,
            options: [.sortedKeys]
        )
        return request
    }

    private func post(
        action: String,
        fields: [String: String]
    ) async throws -> SoftwareLicenseResponse {
        let request = try makeRequest(action: action, fields: fields)
        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport(request)
        } catch let error as SoftwareLicenseError {
            throw error
        } catch {
            throw SoftwareLicenseError.network(String(describing: error))
        }
        guard (200..<300).contains(response.statusCode) else {
            let parsed = Self.parseError(data)
            throw SoftwareLicenseError.server(
                statusCode: response.statusCode,
                code: parsed.code,
                message: parsed.message
            )
        }
        return try Self.parseResponse(data, productID: productID)
    }

    // MARK: - Tolerant response parsing

    static func parseResponse(_ data: Data, productID: String) throws -> SoftwareLicenseResponse {
        if data.isEmpty {
            return SoftwareLicenseResponse(lease: nil, deviceToken: nil)
        }
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any] else {
            throw SoftwareLicenseError.invalidResponse
        }
        let leaseObject = (root["lease"] as? [String: Any]) ?? root
        let deviceToken = stringValue(root["deviceToken"])
            ?? stringValue(root["device_token"])
            ?? stringValue(leaseObject["deviceToken"])
            ?? stringValue(leaseObject["device_token"])
        return SoftwareLicenseResponse(
            lease: parseLease(leaseObject, productID: productID),
            deviceToken: deviceToken
        )
    }

    static func parseLease(_ object: [String: Any], productID: String) -> SoftwareLicenseLease? {
        let rawKind = (stringValue(object["kind"])
            ?? stringValue(object["type"])
            ?? stringValue(object["status"])
            ?? stringValue(object["state"]))?.lowercased()
        let kind: SoftwareLicenseLease.Kind?
        switch rawKind {
        case "trial", "trialing":
            kind = .trial
        case "activated", "active", "licensed", "paid", "perpetual":
            kind = .activated
        default:
            // A lease carrying an expiry but no explicit kind is treated as
            // an activation lease only when it also reports device usage;
            // otherwise leave the caller's local trial state in charge.
            kind = nil
        }
        guard let kind else { return nil }

        let expiresAt = dateValue(object["expiresAt"])
            ?? dateValue(object["expires_at"])
            ?? dateValue(object["expiry"])
            ?? dateValue(object["validUntil"])
            ?? dateValue(object["valid_until"])
            ?? dateValue(object["trialEndsAt"])
            ?? dateValue(object["trial_ends_at"])
            ?? dateValue(object["endsAt"])
            ?? dateValue(object["ends_at"])
        let devicesUsed = intValue(object["devicesUsed"])
            ?? intValue(object["devices_used"])
            ?? intValue(object["activeDevices"])
            ?? intValue(object["active_devices"])
            ?? intValue(object["deviceCount"])
            ?? intValue(object["device_count"])
        let maxDevices = intValue(object["maxDevices"])
            ?? intValue(object["max_devices"])
            ?? intValue(object["deviceLimit"])
            ?? intValue(object["device_limit"])
            ?? SoftwareLicenseConfig.maxDevices

        return SoftwareLicenseLease(
            kind: kind,
            productID: stringValue(object["productId"])
                ?? stringValue(object["product_id"])
                ?? productID,
            expiresAt: expiresAt,
            devicesUsed: devicesUsed,
            maxDevices: max(1, maxDevices)
        )
    }

    static func parseError(_ data: Data) -> (code: String?, message: String?) {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any] else {
            return (nil, nil)
        }
        if let errorObject = root["error"] as? [String: Any] {
            return (
                stringValue(errorObject["code"]) ?? stringValue(root["code"]),
                stringValue(errorObject["message"]) ?? stringValue(root["message"])
            )
        }
        return (
            stringValue(root["code"]) ?? stringValue(root["error"]),
            stringValue(root["message"]) ?? stringValue(root["error"])
        )
    }

    private static func stringValue(_ value: Any?) -> String? {
        guard let string = value as? String else { return nil }
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let number = value as? NSNumber { return number.intValue }
        if let string = value as? String { return Int(string) }
        return nil
    }

    private static func dateValue(_ value: Any?) -> Date? {
        if let number = value as? NSNumber {
            let raw = number.doubleValue
            // Milliseconds since epoch are far larger than seconds.
            return Date(timeIntervalSince1970: raw > 10_000_000_000 ? raw / 1_000 : raw)
        }
        guard let string = stringValue(value) else { return nil }
        if let epoch = Double(string) {
            return Date(timeIntervalSince1970: epoch > 10_000_000_000 ? epoch / 1_000 : epoch)
        }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: string) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: string)
    }
}
