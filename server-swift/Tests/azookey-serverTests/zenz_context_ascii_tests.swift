import XCTest
@testable import KanaKanjiConverterModule

/// 2026-11-26: zenz に渡す左の文脈の上付き・下付きの数字と記号を ASCII に直す (zenzContextText)。
/// zenz の語彙ではこれらの多くが 2 つの切れ端になり、左の化学式が化学の手がかりとして読まれにくかった
final class ZenzContextASCIITests: XCTestCase {
    func testScriptsBecomeASCII() throws {
        try XCTSkipUnless(zenzContextASCIIEnabled, "AZK_ZENZ_CONTEXT_ASCII=0 で直さない形にしている")
        XCTAssertEqual(zenzContextText("SO₄²⁻が"), "SO42-が")
        XCTAssertEqual(zenzContextText("Fe²⁺は"), "Fe2+は")
        XCTAssertEqual(zenzContextText("MnO₄⁻と⁰¹³⁴⁵⁶⁷⁸⁹₀₁₂₃₅₆₇₈₉⁼⁽⁾₊₋₌₍₎"), "MnO4-と013456789012356789=()+-=()")
    }

    func testOtherTextUnchanged() {
        for s in ["", "今日は晴れ。", "H2SO4", "Fe2+", "ｍ２", "①②", "x^2", "ⁿ", "℃", "ー＋－"] {
            XCTAssertEqual(zenzContextText(s), s)
        }
    }
}
