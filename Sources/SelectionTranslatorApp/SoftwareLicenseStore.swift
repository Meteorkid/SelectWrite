import Foundation
import Combine

/// Drives the official-build trial / activation section in Settings.
///
/// SelectWrite is Apache-2.0 and bundled free with the Mac desktop
/// efficiency pack, so this store never blocks features or touches local
/// data: it records the 7-day trial, talks to the licensing service only
/// when the user syncs/activates/refreshes/deactivates (plus a once-a-day
/// silent refresh of an existing activation), and surfaces Chinese status
/// text. The per-device token lives in the Keychain; the activation code
/// itself is never stored.
@MainActor
final class SoftwareLicenseStore: ObservableObject {
    static let shared = SoftwareLicenseStore()

    @Published private(set) var status: SoftwareLicenseStatus = .notStarted
    @Published private(set) var message: String?
    @Published private(set) var isBusy = false

    private let defaults: UserDefaults
    private let client: SoftwareLicenseClient
    private var lease: SoftwareLicenseLease?
    private var trialStartedAt: Date?
    private var didLoad = false

    private enum Keys {
        static let deviceID = "softwareLicense.deviceID"
        static let trialStartedAt = "softwareLicense.trialStartedAt"
        static let leaseJSON = "softwareLicense.leaseJSON"
        static let lastRefreshAt = "softwareLicense.lastRefreshAt"
        static let deviceTokenKeychainKey = "softwareLicenseDeviceToken"
    }

    init(defaults: UserDefaults = .standard, client: SoftwareLicenseClient? = nil) {
        self.defaults = defaults
        self.client = client ?? SoftwareLicenseClient(
            baseURL: SoftwareLicenseConfig.resolveBaseURL(
                defaultsValue: defaults.string(forKey: SoftwareLicenseConfig.defaultsKey),
                infoPlistValue: Bundle.main.object(
                    forInfoDictionaryKey: SoftwareLicenseConfig.infoPlistKey
                ) as? String
            )
        )
    }

    var deviceID: String {
        if let existing = defaults.string(forKey: Keys.deviceID), !existing.isEmpty {
            return existing
        }
        // A random per-install identifier, not a hardware serial.
        let generated = UUID().uuidString
        defaults.set(generated, forKey: Keys.deviceID)
        return generated
    }

    private var deviceName: String {
        Host.current().localizedName ?? ProcessInfo.processInfo.hostName
    }

    private var deviceToken: String? {
        KeychainStore.read(key: Keys.deviceTokenKeychainKey)
    }

    var hasActivation: Bool {
        lease?.kind == .activated && deviceToken != nil
    }

    /// Load local state, starting the 7-day trial on first launch of a
    /// build that carries this feature. Existing users therefore get a
    /// fresh trial window rather than an instantly expired one.
    func load(now: Date = Date()) {
        guard !didLoad else {
            recomputeStatus(now: now)
            return
        }
        didLoad = true
        if let stored = defaults.object(forKey: Keys.trialStartedAt) as? Date {
            trialStartedAt = stored
        } else {
            trialStartedAt = now
            defaults.set(now, forKey: Keys.trialStartedAt)
        }
        if let data = defaults.data(forKey: Keys.leaseJSON) {
            lease = try? JSONDecoder().decode(SoftwareLicenseLease.self, from: data)
        }
        recomputeStatus(now: now)
        refreshIfStale(now: now)
    }

    func syncTrial() async {
        let client = self.client
        let deviceID = self.deviceID
        let deviceName = self.deviceName
        await perform(successMessage: "已同步 7 天试用状态。") {
            try await client.startTrial(deviceID: deviceID, deviceName: deviceName)
        }
    }

    func activate(code: String) async -> Bool {
        let client = self.client
        let deviceID = self.deviceID
        let deviceName = self.deviceName
        return await perform(successMessage: "激活成功，这台设备已绑定。最多可绑定 \(SoftwareLicenseConfig.maxDevices) 台，可随时解绑。") {
            try await client.activate(
                code: code,
                deviceID: deviceID,
                deviceName: deviceName
            )
        }
    }

    func refresh() async {
        let client = self.client
        let deviceToken = self.deviceToken
        let deviceID = self.deviceID
        let deviceName = self.deviceName
        await perform(successMessage: "授权状态已刷新。") {
            try await client.refresh(
                deviceToken: deviceToken,
                deviceID: deviceID,
                deviceName: deviceName
            )
        }
    }

    /// Unbind this device so the slot can be used elsewhere. Local data,
    /// history and settings are intentionally left untouched.
    func deactivate() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            _ = try await client.deactivate(
                deviceToken: deviceToken,
                deviceID: deviceID,
                deviceName: deviceName
            )
            KeychainStore.delete(key: Keys.deviceTokenKeychainKey)
            lease = nil
            defaults.removeObject(forKey: Keys.leaseJSON)
            defaults.removeObject(forKey: Keys.lastRefreshAt)
            recomputeStatus()
            message = "已解绑这台设备，激活名额已释放。本地历史、生词本和设置都保留。"
        } catch {
            message = chineseMessage(for: error)
        }
    }

    // MARK: - Status text

    var statusTitle: String {
        switch status {
        case .notStarted:
            return "尚未开始试用"
        case .trial(let daysRemaining, _):
            return "官方构建试用中 · 还剩 \(daysRemaining) 天"
        case .trialExpired:
            return "7 天试用已结束"
        case .activated(_, let devicesUsed, let maxDevices):
            if let devicesUsed {
                return "已激活 · 已绑定 \(devicesUsed)/\(maxDevices) 台设备"
            }
            return "已激活"
        case .offlineGrace:
            return "已激活 · 离线宽限中"
        case .activationExpired:
            return "激活已过期"
        }
    }

    var statusDetail: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        switch status {
        case .notStarted:
            return "首次打开设置后开始计算 7 天试用。"
        case .trial(_, let endsAt):
            return "试用到期日：\(formatter.string(from: endsAt))。到期不会删除历史、生词本或设置。"
        case .trialExpired(let endedAt):
            return "试用已于 \(formatter.string(from: endedAt)) 结束。输入激活码可确认官方构建与支持权益；本地数据完整保留。"
        case .activated(let expiresAt, _, _):
            if let expiresAt {
                return "激活有效期至 \(formatter.string(from: expiresAt))。换设备前先在这里解绑。"
            }
            return "这台设备已绑定激活码。换设备前先在这里解绑，释放名额。"
        case .offlineGrace(let until):
            return "暂时无法确认授权状态，离线宽限至 \(formatter.string(from: until))。联网后点「刷新状态」即可。"
        case .activationExpired(let expiredAt):
            return "激活已于 \(formatter.string(from: expiredAt)) 过期。本地数据完整保留，续期后重新激活即可。"
        }
    }

    // MARK: - Internals

    private func refreshIfStale(now: Date) {
        guard hasActivation else { return }
        let lastRefresh = defaults.object(forKey: Keys.lastRefreshAt) as? Date
        if let lastRefresh, now.timeIntervalSince(lastRefresh) < 24 * 60 * 60 {
            return
        }
        Task { [weak self] in
            guard let self else { return }
            // Silent: a failed background refresh keeps the cached lease
            // and the offline-grace logic decides what to show.
            let client = self.client
            let deviceToken = self.deviceToken
            let deviceID = self.deviceID
            let deviceName = self.deviceName
            _ = await self.perform(successMessage: nil) {
                try await client.refresh(
                    deviceToken: deviceToken,
                    deviceID: deviceID,
                    deviceName: deviceName
                )
            }
        }
    }

    @discardableResult
    private func perform(
        successMessage: String?,
        operation: () async throws -> SoftwareLicenseResponse
    ) async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        do {
            let response = try await operation()
            var warning: String?
            if let newLease = response.lease {
                lease = newLease
                if let data = try? JSONEncoder().encode(newLease) {
                    defaults.set(data, forKey: Keys.leaseJSON)
                }
            }
            if let token = response.deviceToken, !token.isEmpty {
                if !KeychainStore.save(token, key: Keys.deviceTokenKeychainKey) {
                    warning = "授权已确认，但设备令牌没能写入钥匙串，重启后可能需要重新激活。"
                }
            }
            defaults.set(Date(), forKey: Keys.lastRefreshAt)
            recomputeStatus()
            message = warning ?? successMessage
            return true
        } catch {
            recomputeStatus()
            // Background refresh failures stay silent; user-initiated
            // actions always explain what happened in Chinese.
            if successMessage != nil {
                message = chineseMessage(for: error)
            }
            return false
        }
    }

    private func recomputeStatus(now: Date = Date()) {
        status = SoftwareLicenseState.status(
            lease: lease,
            trialStartedAt: trialStartedAt,
            now: now
        )
    }

    private func chineseMessage(for error: Error) -> String {
        if let licenseError = error as? SoftwareLicenseError {
            return licenseError.chineseMessage
        }
        return "操作失败，请检查网络后重试。本地数据不会受影响。"
    }
}
