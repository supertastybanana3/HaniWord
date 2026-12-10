import XCTest
@testable import azookey_server

/// 2026-12-04: 変換の AI モデルの写し (zenz_edit.swift)。設定が取得したモデルの名前で写しがあるときだけ写しを読む
final class ZenzEditTests: XCTestCase {
    func testUsesEditedCopyOnlyForDownloadedModel() {
        let both: (String) -> Bool = { _ in true }
        let none: (String) -> Bool = { _ in false }
        XCTAssertEqual(zenzModelFileName(configured: "zenz-v3.2-small.gguf", editedExists: both), "zenz-v3.2-small-hw.gguf")
        // 写しが無ければ (表が合わずに置かれなかった・前の版のまま) 取得したモデル
        XCTAssertEqual(zenzModelFileName(configured: "zenz-v3.2-small.gguf", editedExists: none), "zenz-v3.2-small.gguf")
        // 設定でほかのモデルを選んでいる人はそのまま
        XCTAssertEqual(zenzModelFileName(configured: "my-model.gguf", editedExists: both), "my-model.gguf")
        XCTAssertEqual(zenzModelFileName(configured: "zenz.gguf", editedExists: both), "zenz.gguf")
        // 開発用に元のまま読む
        XCTAssertEqual(zenzModelFileName(configured: "zenz-v3.2-small.gguf", editedExists: both, useEdited: false), "zenz-v3.2-small.gguf")
    }

    /// 写しの名前を確かめるのは、写しの名前そのもの (元の名前を見て true を返すと写しにしない)
    func testChecksTheEditedName() {
        var asked: [String] = []
        _ = zenzModelFileName(configured: "zenz-v3.2-small.gguf", editedExists: { asked.append($0); return false })
        XCTAssertEqual(asked, ["zenz-v3.2-small-hw.gguf"])
    }

    /// 配る表 (リポジトリの直下の zenz_edit.tsv) の元と写しの名前が、変換サーバーの名前と同じ
    func testTableNamesMatchServer() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: repo.appendingPathComponent("zenz_edit.tsv"), encoding: .utf8)
        let rows = text.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.hasPrefix("#") }
            .map { $0.split(separator: "\t").map(String.init) }
        XCTAssertEqual(rows.first { $0.first == "source" }?[1], downloadedZenzName)
        XCTAssertEqual(rows.first { $0.first == "result" }?[1], editedZenzName)
        // 位置と新しいバイトの行がある
        XCTAssertGreaterThan(rows.filter { $0.count == 2 && Int($0[0]) != nil }.count, 0)
    }
}
