import SwiftUI
import XCTest
@testable import Pesty

@MainActor
final class ClipOrganizationTests: XCTestCase {
    private func makeStore() -> ClipboardStore {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("pesty-organization-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        return ClipboardStore(baseDirectory: directory)
    }

    func testCardTitleOnlyOverridesTheTypeWhenNonempty() {
        for type in ClipType.allCases {
            var item = ClipItem(type: type, customTitle: " \n")
            XCTAssertEqual(item.cardTitle, type.label)
            item.customTitle = "  Personal  "
            XCTAssertEqual(item.cardTitle, "Personal")
            XCTAssertEqual(item.displayTitle, "Personal")
        }
        let files = ClipItem(type: .file, fileURLs: ["file:///tmp/a", "file:///tmp/b"])
        XCTAssertEqual(files.cardTitle, String(localized: "\(files.fileURLs.count) files"))
    }

    func testRenamePreservesLinkHostAndFileName() {
        let link = ClipItem(type: .link, text: "https://example.com/product", customTitle: "Docs")
        let file = ClipItem(type: .file, fileURLs: ["file:///tmp/report.pdf"], customTitle: "Latest")
        XCTAssertEqual(link.contentTitle, "example.com")
        XCTAssertEqual(file.contentTitle, "report.pdf")
        XCTAssertEqual(link.cardTitle, "Docs")
        XCTAssertEqual(file.cardTitle, "Latest")
    }

    func testRenameAndResetPreserveClipboardContentAndRepairSearchSelection() {
        let store = makeStore()
        let first = ClipItem(type: .text, text: "Message")
        let second = ClipItem(type: .text, text: "Brand draft")
        store.addCaptured(second)
        store.addCaptured(first)
        store.setTitle(" Brand ", for: first)
        store.searchText = "brand"
        store.selectFirst()
        XCTAssertEqual(store.selectedItem?.cardTitle, "Brand")
        XCTAssertEqual(store.selectedItem?.plainText, "Message")
        store.setTitle("   ", for: first)
        XCTAssertNil(store.history.first?.customTitle)
        XCTAssertEqual(store.history.first?.cardTitle, first.type.label)
        XCTAssertEqual(store.selectedID, second.id)
        XCTAssertEqual(store.selectedItems, [second])
    }

    func testPinboardEditsSurviveReloadWithoutEditingHistory() throws {
        let store = makeStore()
        let item = ClipItem(type: .text, text: "Message")
        store.addCaptured(item)
        let board = store.addPinboard(name: "Replies")
        store.saveToPinboard(item, boardID: board.id)
        store.source = .pinboard(board.id)
        let pinned = try XCTUnwrap(store.sourceItems.first)
        store.setTitle("Welcome", for: pinned)
        store.setPinboardColor(board.id, to: .green)
        store.saveNow()
        let reloaded = ClipboardStore(baseDirectory: store.dataDirectory)
        XCTAssertEqual(reloaded.history, [item])
        XCTAssertEqual(reloaded.pinboards.first?.colorHex, PinboardColor.green.rawValue)
        reloaded.source = .pinboard(board.id)
        reloaded.searchText = "welcome"
        XCTAssertEqual(reloaded.visibleItems.first?.id, pinned.id)
        XCTAssertEqual(reloaded.visibleItems.first?.cardTitle, "Welcome")
    }

    func testNewPinboardsPreferUnusedColorsAndHonorExplicitColors() {
        let store = makeStore()
        for choice in PinboardColor.allCases {
            XCTAssertEqual(store.addPinboard(name: choice.name).colorHex, choice.rawValue)
        }
        XCTAssertEqual(store.addPinboard(name: "Extra").colorHex, PinboardColor.blue.rawValue)
        XCTAssertEqual(store.addPinboard(name: "Import", colorHex: "#FEABED").colorHex, "#FEABED")
        let imported = Pinboard(name: "Imported", colorHex: PinboardColor.blue.rawValue.lowercased())
        XCTAssertEqual(PinboardColor.suggested(for: [imported]), .orange)
    }

    func testRetentionPreviewCanSwitchToForeverWithoutPruning() {
        let store = makeStore()
        let old = ClipItem(type: .text, text: "Older", createdAt: Date(timeIntervalSince1970: 0))
        store.addCaptured(old)
        store.addCaptured(ClipItem(type: .text, text: "Today"))
        let before = store.history
        XCTAssertEqual(store.retentionRemovalCount(mode: .timeInterval, limit: 500, days: 30), 1)
        let forever = HistoryRetentionPreset(sliderIndex: HistoryRetentionPreset.forever.sliderIndex)
        XCTAssertEqual(store.retentionRemovalCount(mode: .timeInterval, limit: 500, days: forever.days), 0)
        XCTAssertEqual(store.history, before)
    }

    func testLabelContrastAdaptsToHeaderAndSwatchColors() {
        XCTAssertEqual(Theme.textColor(on: .white), .black)
        XCTAssertEqual(Theme.textColor(on: .yellow), .black)
        XCTAssertEqual(Theme.textColor(on: .black), .white)
        XCTAssertEqual(Theme.textColor(on: Color(white: 0.1)), .white)
    }
}
