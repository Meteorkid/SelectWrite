import Foundation
import XCTest
@testable import SelectionTranslator

final class SoftwareLicenseTests: XCTestCase {
    private let day: TimeInterval = 24 * 60 * 60
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: - Trial / expiry status

    func testTrialRunsSevenDaysFromFirstLaunch() {
        XCTAssertEqual(
            SoftwareLicenseState.status(lease: nil, trialStartedAt: start, now: start),
            .trial(daysRemaining: 7, endsAt: start.addingTimeInterval(7 * day))
        )
        XCTAssertEqual(
            SoftwareLicenseState.status(
                lease: nil,
                trialStartedAt: start,
                now: start.addingTimeInterval(6 * day + 3_600)
            ),
            .trial(daysRemaining: 1, endsAt: start.addingTimeInterval(7 * day))
        )
    }

    func testTrialExpiryPromptsActivationButKeepsDataContract() {
        let status = SoftwareLicenseState.status(
            lease: nil,
            trialStartedAt: start,
            now: start.addingTimeInterval(7 * day)
        )
        XCTAssertEqual(status, .trialExpired(endedAt: start.addingTimeInterval(7 * day)))
        XCTAssertTrue(status.shouldPromptActivation)
        XCTAssertFalse(status.isActivated)
    }

    func testServerTrialLeaseOverridesLocalStart() {
        let lease = SoftwareLicenseLease(
            kind: .trial,
            expiresAt: start.addingTimeInterval(2 * day)
        )
        XCTAssertEqual(
            SoftwareLicenseState.status(
                lease: lease,
                trialStartedAt: start.addingTimeInterval(-30 * day),
                now: start
            ),
            .trial(daysRemaining: 2, endsAt: start.addingTimeInterval(2 * day))
        )
    }

    func testActivatedLeaseWithoutExpiryStaysActivated() {
        let lease = SoftwareLicenseLease(kind: .activated, devicesUsed: 2, maxDevices: 3)
        XCTAssertEqual(
            SoftwareLicenseState.status(
                lease: lease,
                trialStartedAt: start,
                now: start.addingTimeInterval(365 * day)
            ),
            .activated(expiresAt: nil, devicesUsed: 2, maxDevices: 3)
        )
    }

    func testOfflineGraceLastsThreeDaysAfterLeaseExpiry() {
        let expiry = start.addingTimeInterval(30 * day)
        let lease = SoftwareLicenseLease(kind: .activated, expiresAt: expiry)
        XCTAssertEqual(
            SoftwareLicenseState.status(
                lease: lease,
                trialStartedAt: start,
                now: expiry.addingTimeInterval(day)
            ),
            .offlineGrace(until: expiry.addingTimeInterval(3 * day))
        )
        let expired = SoftwareLicenseState.status(
            lease: lease,
            trialStartedAt: start,
            now: expiry.addingTimeInterval(3 * day)
        )
        XCTAssertEqual(expired, .activationExpired(expiredAt: expiry))
        XCTAssertTrue(expired.shouldPromptActivation)
    }

    func testNoTrialNoLeaseIsNotStarted() {
        XCTAssertEqual(
            SoftwareLicenseState.status(lease: nil, trialStartedAt: nil, now: start),
            .notStarted
        )
    }

    // MARK: - Base URL configuration

    func testBaseURLDefaultsToLicensingService() {
        XCTAssertEqual(
            SoftwareLicenseConfig.resolveBaseURL(environment: [:]),
            URL(string: "https://www.imagentx.top")
        )
    }

    func testBaseURLOverridePriorityAndValidation() {
        XCTAssertEqual(
            SoftwareLicenseConfig.resolveBaseURL(
                environment: ["SELECTWRITE_LICENSE_BASE_URL": "https://license.example.com/"],
                defaultsValue: "https://defaults.example.com",
                infoPlistValue: "https://plist.example.com"
            ),
            URL(string: "https://license.example.com")
        )
        // Plain HTTP is only allowed on loopback; anything else falls back.
        XCTAssertEqual(
            SoftwareLicenseConfig.resolveBaseURL(
                environment: ["SELECTWRITE_LICENSE_BASE_URL": "http://example.com"]
            ),
            SoftwareLicenseConfig.defaultBaseURL
        )
        XCTAssertEqual(
            SoftwareLicenseConfig.resolveBaseURL(
                environment: ["SELECTWRITE_LICENSE_BASE_URL": "http://127.0.0.1:3000"]
            ),
            URL(string: "http://127.0.0.1:3000")
        )
        // A fully spelled-out endpoint is normalized to its origin.
        XCTAssertEqual(
            SoftwareLicenseConfig.resolveBaseURL(
                environment: [
                    "SELECTWRITE_LICENSE_BASE_URL":
                        "https://www.imagentx.top/api/software-licenses"
                ]
            ),
            URL(string: "https://www.imagentx.top")
        )
    }

    // MARK: - Client requests

    private final class RequestRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var requests: [URLRequest] = []

        func record(_ request: URLRequest) {
            lock.lock()
            requests.append(request)
            lock.unlock()
        }

        var last: URLRequest? {
            lock.lock()
            defer { lock.unlock() }
            return requests.last
        }
    }

    private func makeClient(
        recorder: RequestRecorder,
        statusCode: Int = 200,
        body: String
    ) -> SoftwareLicenseClient {
        SoftwareLicenseClient(
            baseURL: URL(string: "https://www.imagentx.top")!,
            transport: { request in
                recorder.record(request)
                let response = HTTPURLResponse(
                    url: request.url!,
                    statusCode: statusCode,
                    httpVersion: nil,
                    headerFields: ["Content-Type": "application/json"]
                )!
                return (Data(body.utf8), response)
            }
        )
    }

    private func bodyFields(_ request: URLRequest?) throws -> [String: String] {
        let data = try XCTUnwrap(request?.httpBody)
        let object = try JSONSerialization.jsonObject(with: data)
        return try XCTUnwrap(object as? [String: String])
    }

    func testActivatePostsCodeAndParsesNestedLease() async throws {
        let recorder = RequestRecorder()
        let client = makeClient(
            recorder: recorder,
            body: """
            {"lease":{"kind":"activated","productId":"selection-translator",\
            "devicesUsed":1,"maxDevices":3},"deviceToken":"token-123"}
            """
        )
        let response = try await client.activate(
            code: "  ABCD-1234 ",
            deviceID: "device-1",
            deviceName: "MacBook"
        )
        XCTAssertEqual(recorder.last?.url?.absoluteString,
                       "https://www.imagentx.top/api/software-licenses/activate")
        XCTAssertEqual(recorder.last?.httpMethod, "POST")
        XCTAssertEqual(try bodyFields(recorder.last), [
            "productId": "selection-translator",
            "deviceId": "device-1",
            "deviceName": "MacBook",
            "code": "ABCD-1234"
        ])
        XCTAssertEqual(response.deviceToken, "token-123")
        XCTAssertEqual(response.lease?.kind, .activated)
        XCTAssertEqual(response.lease?.devicesUsed, 1)
        XCTAssertEqual(response.lease?.maxDevices, 3)
        XCTAssertNil(response.lease?.expiresAt)
    }

    func testTrialRefreshAndDeactivateEndpoints() async throws {
        let recorder = RequestRecorder()
        let client = makeClient(
            recorder: recorder,
            body: #"{"lease":{"status":"trial","trial_ends_at":1800604800}}"#
        )
        let trial = try await client.startTrial(deviceID: "device-1", deviceName: "Mac")
        XCTAssertEqual(recorder.last?.url?.path, "/api/software-licenses/trial")
        XCTAssertEqual(trial.lease?.kind, .trial)
        XCTAssertEqual(trial.lease?.expiresAt, Date(timeIntervalSince1970: 1_800_604_800))

        _ = try await client.refresh(
            deviceToken: "token-123",
            deviceID: "device-1",
            deviceName: "Mac"
        )
        XCTAssertEqual(recorder.last?.url?.path, "/api/software-licenses/refresh")
        XCTAssertEqual(try bodyFields(recorder.last)["deviceToken"], "token-123")

        _ = try await client.deactivate(
            deviceToken: "token-123",
            deviceID: "device-1",
            deviceName: "Mac"
        )
        XCTAssertEqual(recorder.last?.url?.path, "/api/software-licenses/deactivate")
        XCTAssertEqual(try bodyFields(recorder.last)["deviceToken"], "token-123")
    }

    func testFlatSnakeCaseLeaseWithMillisecondExpiry() throws {
        let body = """
        {"status":"active","product_id":"selection-translator",\
        "expires_at":1802592000000,"active_devices":3,"device_limit":3,\
        "device_token":"token-xyz"}
        """
        let response = try SoftwareLicenseClient.parseResponse(
            Data(body.utf8),
            productID: "selection-translator"
        )
        XCTAssertEqual(response.deviceToken, "token-xyz")
        XCTAssertEqual(response.lease?.kind, .activated)
        XCTAssertEqual(response.lease?.expiresAt, Date(timeIntervalSince1970: 1_802_592_000))
        XCTAssertEqual(response.lease?.devicesUsed, 3)
    }

    func testEmptyCodeAndMissingTokenFailBeforeNetwork() async {
        let recorder = RequestRecorder()
        let client = makeClient(recorder: recorder, body: "{}")
        do {
            _ = try await client.activate(code: "   ", deviceID: "d", deviceName: "Mac")
            XCTFail("empty code should throw")
        } catch let error as SoftwareLicenseError {
            XCTAssertEqual(error, .emptyCode)
            XCTAssertTrue(error.chineseMessage.contains("激活码"))
        } catch {
            XCTFail("unexpected error: \(error)")
        }
        do {
            _ = try await client.deactivate(deviceToken: nil, deviceID: "d", deviceName: "Mac")
            XCTFail("missing token should throw")
        } catch let error as SoftwareLicenseError {
            XCTAssertEqual(error, .missingDeviceToken)
        } catch {
            XCTFail("unexpected error: \(error)")
        }
        XCTAssertNil(recorder.last)
    }

    // MARK: - Chinese error mapping

    func testDeviceLimitErrorExplainsUnbindInChinese() async {
        let recorder = RequestRecorder()
        let client = makeClient(
            recorder: recorder,
            statusCode: 409,
            body: #"{"error":{"code":"device_limit_reached","message":"Device limit reached"}}"#
        )
        do {
            _ = try await client.activate(code: "ABCD", deviceID: "d", deviceName: "Mac")
            XCTFail("device limit should throw")
        } catch let error as SoftwareLicenseError {
            XCTAssertTrue(error.chineseMessage.contains("3 台"))
            XCTAssertTrue(error.chineseMessage.contains("解绑"))
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testInvalidCodeErrorIsChinese() async {
        let recorder = RequestRecorder()
        let client = makeClient(
            recorder: recorder,
            statusCode: 404,
            body: #"{"code":"invalid_code","message":"Invalid code"}"#
        )
        do {
            _ = try await client.activate(code: "NOPE", deviceID: "d", deviceName: "Mac")
            XCTFail("invalid code should throw")
        } catch let error as SoftwareLicenseError {
            XCTAssertTrue(error.chineseMessage.contains("激活码无效"))
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testNetworkFailureKeepsOfflineMessage() async {
        let client = SoftwareLicenseClient(
            baseURL: URL(string: "https://www.imagentx.top")!,
            transport: { _ in throw URLError(.notConnectedToInternet) }
        )
        do {
            _ = try await client.startTrial(deviceID: "d", deviceName: "Mac")
            XCTFail("network failure should throw")
        } catch let error as SoftwareLicenseError {
            XCTAssertTrue(error.chineseMessage.contains("无法连接授权服务"))
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }
}
