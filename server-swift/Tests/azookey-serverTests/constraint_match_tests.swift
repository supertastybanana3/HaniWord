import XCTest
@testable import KanaKanjiConverterModule

/// 2026-12-04: 制約つきの格子の照合を、経路の表記をたどり直す形から (一致したバイト数, 全体のバイト数) を足していく形にした (all_with_prefix_constraint.swift)。
/// 足していく形が、表記をつないで hasPrefix で比べた結果と同じになることを、いろいろな語の並びで確かめる
final class ConstraintMatchTests: XCTestCase {
    /// 足していく形で、words をつないだ経路の (一致, 全体)
    func state(_ words: [String], _ constraint: [UInt8]) -> (matched: Int, total: Int) {
        words.reduce((matched: 0, total: 0)) { Kana2Kanji.extendConstraintMatch(matched: $0.matched, total: $0.total, word: $1, constraint: constraint) }
    }

    /// 表記と制約の頭からの一致のバイト数
    func lcp(_ a: [UInt8], _ b: [UInt8]) -> Int {
        var i = 0
        while i < a.count && i < b.count && a[i] == b[i] { i += 1 }
        return i
    }

    func testMatchesConcatenation() {
        let constraints = ["", "延べ", "延べ人数", "辺りは", "a", "ab", "東京都"].map { Array($0.utf8) }
        let pieces = ["", "延", "べ", "延べ", "人数", "は", "辺り", "a", "b", "ab", "c", "東京", "都", "東"]
        // 3 語までの並びを全部
        var sequences: [[String]] = [[]]
        for _ in 0 ..< 3 { sequences += sequences.flatMap { s in pieces.map { s + [$0] } } }
        for c in constraints {
            for words in sequences {
                let text = Array(words.joined().utf8)
                let s = state(words, c)
                XCTAssertEqual(s.total, text.count, "\(words)")
                XCTAssertEqual(s.matched, lcp(text, c), "\(words) \(String(decoding: c, as: UTF8.self))")
                // 前の形の条件と同じになること
                XCTAssertEqual(s.matched == c.count, text.starts(with: c))
                XCTAssertEqual(s.matched == s.total, c.starts(with: text))
            }
        }
    }

    func testStopsAfterMismatch() {
        let c = Array("ab".utf8)
        // a の次に c で一致が切れたら、あとで b が来ても一致は増えない
        XCTAssertEqual(state(["a", "c", "b"], c).matched, 1)
        // 制約を越えた分は一致に入らない
        XCTAssertEqual(state(["ab", "ab"], c).matched, 2)
        XCTAssertEqual(state(["ab", "ab"], c).total, 4)
    }
}
