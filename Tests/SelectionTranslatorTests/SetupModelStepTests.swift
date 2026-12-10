import Foundation
import XCTest
@testable import SelectionTranslator

final class SetupModelStepTests: XCTestCase {
    func testLocalDiscoveryExcludesCloudAndRepeats() throws {
        let tags = Data("""
        {"models":[{"name":"my:latest"},{"name":"  "},{"name":"my:latest"},
        {"name":"other:cloud"},{"name":"big:123b-cloud"},{"name":"alias","remote_model":"big"},
        {"name":"alias2","remote_host":"https://example.org"},{"name":"qwen2.5:3b"}]}
        """.utf8)
        XCTAssertEqual(try LocalOllama.modelNames(from: tags), ["my:latest", "qwen2.5:3b"])
        XCTAssertEqual(try LocalOllama.modelNames(from: Data(#"{"models":[]}"#.utf8)), [])
        XCTAssertThrowsError(try LocalOllama.modelNames(from: Data("{}".utf8)))
    }

    func testPreferenceKeepsCurrentModelAndNeverInventsAnInstalledModel() {
        let models = ["my:latest", "qwen2.5:3b"]
        XCTAssertEqual(LocalOllama.preferred(in: models, current: "my:latest"), "my:latest")
        XCTAssertEqual(LocalOllama.preferred(in: models, current: "other"), "qwen2.5:3b")
        XCTAssertNil(LocalOllama.preferred(in: [], current: "my:latest"))
    }

    func testCandidateOnlyChangesProviderFieldsAndNeedsNoCredentials() {
        var original = AppSettings()
        original.targetLanguage = "English"
        original.contextLength = 231
        let candidate = LocalOllama.configured(original, model: "my:latest")
        XCTAssertTrue(WritingEngine.isLoopback(candidate.apiBaseURL))
        XCTAssertTrue(candidate.isLocalProvider)
        original.providerName = "Ollama"
        original.model = "my:latest"
        original.apiBaseURL = "http://127.0.0.1:11434/v1"
        XCTAssertEqual(candidate, original)
    }
}
