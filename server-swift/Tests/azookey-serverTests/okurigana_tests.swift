import XCTest
import KanaKanjiConverterModule
@testable import azookey_server

/// 2026-12-04: 辞書だけの変換で、送り仮名を省いた許容の形 (延) を、同じ読み・同じ品詞の本則の形 (延べ) にする (okurigana.swift)
final class OkuriHonsokuTests: XCTestCase {
    func element(_ word: String, _ ruby: String, _ lcid: Int, _ rcid: Int? = nil) -> DicdataElement {
        DicdataElement(word: word, ruby: ruby, lcid: lcid, rcid: rcid ?? lcid, mid: 0, value: -10)
    }

    let pairs = ["ノベ\t延": "延べ", "アタリ\t辺": "辺り"]

    func testReplacesWhenStandardFormExists() {
        let data = [element("延", "ノベ", 1285), element("じゃ", "ジャ", 400), element("なく", "ナク", 500)]
        let fixed = preferringOkuriHonsoku(data, pairs: pairs) { ruby, word, lcid, rcid in
            ruby == "ノベ" && word == "延べ" && lcid == 1285 && rcid == 1285 ? self.element("延べ", "ノベ", 1285) : nil
        }
        XCTAssertEqual(fixed?.map(\.word), ["延べ", "じゃ", "なく"])
        XCTAssertEqual(fixed?.first?.lcid, 1285)
        XCTAssertEqual(fixed?.first?.ruby, "ノベ")
    }

    func testKeepsWhenNoStandardFormOrDifferentPOS() {
        let data = [element("延", "ノベ", 1285)]
        // 本則の形が辞書に無い
        XCTAssertNil(preferringOkuriHonsoku(data, pairs: pairs) { _, _, _, _ in nil })
        // 品詞が違う本則の形 (動詞の連用形) では替えない
        XCTAssertNil(preferringOkuriHonsoku(data, pairs: pairs) { _, _, _, _ in self.element("延べ", "ノベ", 625) })
        // 表に無い語・読みの違う語は替えない
        XCTAssertNil(preferringOkuriHonsoku([element("述べ", "ノベ", 625), element("延", "エン", 1285)], pairs: pairs) { _, _, _, _ in
            self.element("延べ", "ノベ", 1285)
        })
    }

    func testKeepsLearnedAndRegisteredWords() {
        var learned = element("延", "ノベ", 1285)
        learned.metadata.insert(.isLearned)
        var registered = element("辺", "アタリ", 1285)
        registered.metadata.insert(.isUserRegistered)
        let lookup: (String, String, Int, Int) -> DicdataElement? = { ruby, word, lcid, _ in self.element(word, ruby, lcid) }
        XCTAssertNil(preferringOkuriHonsoku([learned], pairs: pairs, lookup: lookup))
        XCTAssertNil(preferringOkuriHonsoku([registered], pairs: pairs, lookup: lookup))
    }

    func testLoadingTable() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("okurigana_honsoku_test_\(UUID().uuidString).tsv")
        defer { try? FileManager.default.removeItem(at: url) }
        // ひらがなの読みはカタカナに。本則の形が許容の形で始まらない行・同じ形の行・列の足りない行は捨てる
        try "# 説明\nのべ\t延\t延べ\nアタリ\t辺\t辺り\nまもり\t守\t護り\nかり\t刈\t刈\nうち\t打\n".write(to: url, atomically: true, encoding: .utf8)
        XCTAssertEqual(loadOkuriHonsokuPairs(url), ["ノベ\t延": "延べ", "アタリ\t辺": "辺り"])
    }
}
