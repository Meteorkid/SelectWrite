import AppKit
import XCTest
@testable import SelectionTranslator

final class ApplicationDragSourceTests: XCTestCase {
    func testDragCarriesTheExistingAppFileURL() throws {
        let root = try temporaryFolder()
        let app = root.appendingPathComponent("划词智写 SelectWrite.app", isDirectory: true)
        try makeBundle(at: app, packageType: "APPL")

        let item = try XCTUnwrap(ApplicationBundleLink.draggingItem(for: app))
        let writer = try XCTUnwrap(item.item as? NSURL)
        let encoded = try XCTUnwrap(writer.pasteboardPropertyList(forType: .fileURL) as? String)
        XCTAssertEqual(URL(string: encoded), app)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [app.lastPathComponent])
    }

    func testDoesNotOfferInvalidOrNonAppURLs() throws {
        let root = try temporaryFolder()
        let bundle = root.appendingPathComponent("Plugin.app")
        try makeBundle(at: bundle, packageType: "BNDL")
        let file = root.appendingPathComponent("File.app")
        try Data().write(to: file)
        let remote = try XCTUnwrap(URL(string: "https://example.org/SelectWrite.app"))
        for url in [root, bundle, file, root.appendingPathComponent("Missing.app"), remote] {
            XCTAssertNil(ApplicationBundleLink.draggingItem(for: url))
        }
    }

    func testExternalDragNeverOffersMoveOrDelete() {
        let operations = ApplicationBundleLink.operations(for: .outsideApplication)
        XCTAssertTrue(operations.contains(.copy))
        XCTAssertTrue(operations.intersection([.move, .delete]).isEmpty)
        XCTAssertTrue(ApplicationBundleLink.operations(for: .withinApplication).isEmpty)
    }

    func testBundleIconMatchesDragPayload() throws {
        let root = try temporaryFolder()
        let app = root.appendingPathComponent("SelectWrite.app", isDirectory: true)
        try makeBundle(at: app, packageType: "APPL")

        let displayName = ApplicationBundleLink.displayName(for: app)
        XCTAssertFalse(displayName.isEmpty)
        let bundleInfo = try XCTUnwrap(Bundle(url: app)?.infoDictionary)
        if let name = bundleInfo["CFBundleDisplayName"] as? String, !name.isEmpty {
            XCTAssertEqual(displayName, name)
        } else if let name = bundleInfo["CFBundleName"] as? String, !name.isEmpty {
            XCTAssertEqual(displayName, name)
        } else {
            XCTAssertEqual(displayName, "SelectWrite")
        }

        XCTAssertNotNil(ApplicationBundleLink.icon(for: app))
        let file = root.appendingPathComponent("NotAnApp.app")
        try Data().write(to: file)
        XCTAssertNil(ApplicationBundleLink.icon(for: file))
    }

    func testDragPreviewUsesNamedCardAtLogicalSize() throws {
        let root = try temporaryFolder()
        let app = root.appendingPathComponent("SelectWrite.app", isDirectory: true)
        try makeBundle(at: app, packageType: "APPL")

        let image = try XCTUnwrap(ApplicationBundleLink.draggingImage(for: app, scale: 2))
        XCTAssertEqual(image.size, CGSize(width: 188, height: 58))
        let representation = try XCTUnwrap(image.representations.first as? NSBitmapImageRep)
        XCTAssertEqual(representation.pixelsWide, 376)
        XCTAssertEqual(representation.pixelsHigh, 116)
        XCTAssertNil(ApplicationBundleLink.draggingImage(for: root))
    }

    private func temporaryFolder() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        return root
    }

    private func makeBundle(at url: URL, packageType: String) throws {
        let contents = url.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info = ["CFBundlePackageType": packageType, "CFBundleIdentifier": "com.example.dragtest"]
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
    }
}
