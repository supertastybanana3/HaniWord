import XCTest
@testable import KanaKanjiConverterModule
@testable import azookey_server

/// 2026-11-27: 成句・四字熟語を残す (ZenzIdiomKeep.swift の決め方・語の頭の表) と、表の読み込み・融合で成句を崩す候補を選ばない (azookey_server.swift)
final class IdiomKeepTests: XCTestCase {
    func testWordStartTable() {
        let t = zenzWordStartTable(promptCount: 2, wordTokenCounts: [1, 3, 0, 2])
        XCTAssertEqual(t.map(\.word), [-1, -1, 0, 1, 1, 1, 3, 3])
        XCTAssertEqual(t.map(\.first), [false, false, true, true, false, false, true, false])
    }

    func testKeepDecision() {
        let word = DicdataElement(word: "断腸の思い", ruby: "ダンチョウノオモイ", cid: 1285, mid: 479, value: -13.7)
        let entries: Set<String> = ["ダンチョウノオモイ\t断腸の思い", "イットウチヲヌイ\t一頭地を抜い"]
        let none: (String, String) -> PValue? = { _, _ in nil }
        // 頭で zenz が 団 を好み、同じ読みで 団 から始まる辞書の語が無い → 残す
        XCTAssertTrue(zenzIdiomKeepDecision(word: word, prefixInWord: "", piece: "団", entries: entries, lookup: none))
        // 同じ読みで zenz の字に合う辞書の語がある → 残さない (今までどおり直しを求める)
        XCTAssertFalse(zenzIdiomKeepDecision(word: word, prefixInWord: "", piece: "団", entries: entries,
                                             lookup: { r, p in r == "ダンチョウノオモイ" && p == "団" ? -12 : nil }))
        // 表に無い語は残さない
        XCTAssertFalse(zenzIdiomKeepDecision(word: DicdataElement(word: "団長", ruby: "ダンチョウ", cid: 1285, mid: 1, value: -9), prefixInWord: "",
                                             piece: "断", entries: entries, lookup: none))
        // 語の途中: 一頭地を抜い の 一 のあとで zenz が 等 を好む (一等 から始まる同じ読みの語が無い) → 残す
        let mid = DicdataElement(word: "一頭地を抜い", ruby: "イットウチヲヌイ", cid: 687, mid: 258, value: -11)
        XCTAssertTrue(zenzIdiomKeepDecision(word: mid, prefixInWord: "一", piece: "等", entries: entries, lookup: none))
        // トークンの切り方が違うだけ (zenz の字が下書きの続き) → 残す
        XCTAssertTrue(zenzIdiomKeepDecision(word: mid, prefixInWord: "一", piece: "頭", entries: entries, lookup: { _, _ in -5 }))
        // バイトの切れ端は比べない
        XCTAssertFalse(zenzIdiomKeepDecision(word: word, prefixInWord: "", piece: "\u{FFFD}", entries: entries, lookup: none))
    }

    /// 2026-11-28: 々 と同じ字のくり返しの違いだけなら、同じ成句の別の書き方として、下書きを残さない (zenz の好む形に直させる)
    func testIterationMarkIsTheSameIdiom() {
        XCTAssertEqual(expandingIterationMark("唯々諾々"), "唯唯諾諾")
        XCTAssertEqual(expandingIterationMark("人々の時々"), "人人の時時")
        XCTAssertEqual(expandingIterationMark("々"), "々")
        XCTAssertEqual(expandingIterationMark("断腸の思い"), "断腸の思い")
        let entries: Set<String> = ["イイダクダク\t唯唯諾諾", "イイダクダク\t唯々諾々", "イキヨウヨウ\t意気揚々"]
        let none: (String, String) -> PValue? = { _, _ in nil }
        let repeated = DicdataElement(word: "唯唯諾諾", ruby: "イイダクダク", cid: 1285, mid: 1, value: -14)
        // 下書き 唯唯諾諾 の 唯 のあとで zenz が 々 を好む: 同じ読みで 唯々 から始まる本体の辞書の語が無くても残さない (前は残して 唯唯諾諾 のまま)
        XCTAssertFalse(zenzIdiomKeepDecision(word: repeated, prefixInWord: "唯", piece: "々", entries: entries, lookup: none))
        XCTAssertFalse(zenzIdiomKeepDecision(word: repeated, prefixInWord: "唯", piece: "々諾", entries: entries, lookup: none))
        // 逆向き (下書き 意気揚々 の 揚 のあとで zenz が 揚 を好む) も同じ成句の書き方
        let mark = DicdataElement(word: "意気揚々", ruby: "イキヨウヨウ", cid: 1285, mid: 1, value: -12)
        XCTAssertFalse(zenzIdiomKeepDecision(word: mark, prefixInWord: "意気揚", piece: "揚", entries: entries, lookup: none))
        // くり返しの後ろで別の字に崩れるなら、今までどおり残す
        XCTAssertTrue(zenzIdiomKeepDecision(word: repeated, prefixInWord: "唯", piece: "々駄", entries: entries, lookup: none))
        XCTAssertTrue(zenzIdiomKeepDecision(word: mark, prefixInWord: "意気", piece: "洋", entries: entries, lookup: none))
        // 融合: 表に片方の形しか無くても、々 とくり返しの違いだけなら崩していない
        XCTAssertTrue(keepsIdioms("上の命令に唯々諾々と従う", idioms: [["唯唯諾諾"]]))
        XCTAssertTrue(keepsIdioms("意気揚揚と引き上げた", idioms: [["意気揚々"]]))
        XCTAssertFalse(keepsIdioms("意気洋々と引き上げた", idioms: [["意気揚々"]]))
    }

    func testLoadEntries() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("idiom_words_test_\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: url) }
        try "# 説明\nダンチョウノオモイ\t断腸の思い\nいっとうちをぬい\t一頭地を抜い\n\t空\nひとつ\n".write(to: url, atomically: true, encoding: .utf8)
        XCTAssertEqual(loadIdiomEntries(url), ["ダンチョウノオモイ\t断腸の思い", "イットウチヲヌイ\t一頭地を抜い"])
        XCTAssertEqual(loadIdiomEntries(url.appendingPathExtension("missing")), [])
    }

    func testKeepsIdioms() {
        XCTAssertTrue(keepsIdioms("改革を待つのは、百年河清を待つようなものだ。", idioms: [["百年河清"]]))
        XCTAssertFalse(keepsIdioms("改革を待つのは、100年火星を待つようなものだ。", idioms: [["百年河清"]]))
        XCTAssertTrue(keepsIdioms("何でも", idioms: []))
        // 同じ読みのほかの表記なら崩していない (Zenzai が 整さず を残しても 正さず の候補は選べる)
        let variants = idiomVariants(["リカニカンムリヲタダサズ\t李下に冠を正さず", "リカニカンムリヲタダサズ\t李下に冠を整さず", "ヒャクネンカセイ\t百年河清"])
        XCTAssertEqual(Set(variants["リカニカンムリヲタダサズ"] ?? []), ["李下に冠を正さず", "李下に冠を整さず"])
        XCTAssertEqual(variants["ヒャクネンカセイ"], ["百年河清"])
        let kept = [variants["リカニカンムリヲタダサズ"]!]
        XCTAssertTrue(keepsIdioms("李下に冠を正さずで、疑われる行動は避けるべきだ。", idioms: kept))
        XCTAssertTrue(keepsIdioms("李下に冠を整さずで、疑われる行動は避けるべきだ。", idioms: kept))
        XCTAssertFalse(keepsIdioms("李下に冠を直さずで、疑われる行動は避けるべきだ。", idioms: kept))
    }

    func testDefaultOn() {
        // 既定で入る (開発用のビルドの AZK_ZENZ_IDIOM_KEEP=0 で外せる)
        if ProcessInfo.processInfo.environment["AZK_ZENZ_IDIOM_KEEP"] == nil {
            XCTAssertTrue(zenzIdiomKeepEnabled)
        }
    }
}
