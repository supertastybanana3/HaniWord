import KanaKanjiConverterModule
import XCTest
@testable import azookey_server

/// 2026-11-25: 融合採点の写しの罰の数え方 (repeatedContentWords)。同じ読みの同じ字の内容語のくり返しと、左の文脈の終わりにある同じ字の内容語を数える
final class FusionCopyTests: XCTestCase {
    private func words(_ items: [(String, String, Int)]) -> [DicdataElement] {
        items.map { DicdataElement(word: $0.0, ruby: $0.1, cid: $0.2, mid: 501, value: -10) }
    }

    func testRepeatedContentWordsAreCounted() {
        // 公園で公園を聞いた: 2 つ目の 公園 がくり返し。助詞 (で・を) は数えない
        let copied = words([("公園", "コウエン", 1285), ("で", "デ", 261), ("公園", "コウエン", 1285), ("を", "ヲ", 261), ("聞いた", "キイタ", 600)])
        XCTAssertEqual(repeatedContentWords(copied, left: "").within, 1)
        // 公園で講演を聞いた: 同じ読みでも字が違えばくり返しではない
        let plain = words([("公園", "コウエン", 1285), ("で", "デ", 261), ("講演", "コウエン", 1285), ("を", "ヲ", 261), ("聞いた", "キイタ", 600)])
        XCTAssertEqual(repeatedContentWords(plain, left: "").within, 0)
        // 1 字の語・かなだけの語は数えない (人と人・こと)
        let short = words([("人", "ヒト", 1285), ("と", "ト", 261), ("人", "ヒト", 1285), ("こと", "コト", 1285), ("こと", "コト", 1285)])
        XCTAssertEqual(repeatedContentWords(short, left: "").within, 0)
    }

    func testContextCopiesAreCountedFromTheEndOfTheLeftContext() {
        let train = words([("汽車", "キシャ", 1285)])
        XCTAssertEqual(repeatedContentWords(train, left: "汽車の").context, 1)
        XCTAssertEqual(repeatedContentWords(train, left: "記者の").context, 0)
        // 終わりの 40 字より前にあるものは数えない
        XCTAssertEqual(repeatedContentWords(train, left: "汽車" + String(repeating: "あ", count: 40)).context, 0)
    }
}
