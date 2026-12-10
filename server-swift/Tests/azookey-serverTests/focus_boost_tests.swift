import XCTest
import KanaKanjiConverterModule
@testable import azookey_server

/// 2026-11-27: よく打つ分野の加点を、差し替えた候補だけでなくほかの候補にも付ける (focusedDomainWordGain)
final class FocusBoostTests: XCTestCase {
    func element(_ word: String, _ ruby: String) -> DicdataElement {
        DicdataElement(word: word, ruby: ruby, lcid: 1285, rcid: 1285, mid: 0, value: -10)
    }

    func boost(focused: Bool) -> DomainBoost {
        var b = DomainBoost(boost: "極値\tキョクチ\n象限\tショウゲン\n点\tテン\n", signals: "帰納法\n関数\n")!
        b.focused = focused
        return b
    }

    func testGainCountsFocusedPairs() {
        let base = [element("極地", "キョクチ"), element("を", "ヲ"), element("求める", "モトメル")]
        let cand = [element("極値", "キョクチ"), element("を", "ヲ"), element("求める", "モトメル")]
        XCTAssertEqual(focusedDomainWordGain(cand, base: base, boosts: [boost(focused: true)]), 1)
        // 目印だけで有効な分野 (よく打つ分野でない) は数えない
        XCTAssertEqual(focusedDomainWordGain(cand, base: base, boosts: [boost(focused: false)]), 0)
        // もとの並びのほうが多いときは 0
        XCTAssertEqual(focusedDomainWordGain(base, base: cand, boosts: [boost(focused: true)]), 0)
    }

    func testGainIgnoresSignals() {
        // 目印の語 (表記だけ) は数えない (整礎帰納法 → 清楚＋帰納法 のように、切れ目の違う候補だけが数えられるため)
        let base = [element("機能", "キノウ"), element("法", "ホウ"), element("で", "デ")]
        let cand = [element("帰納法", "キノウホウ"), element("で", "デ")]
        XCTAssertEqual(focusedDomainWordGain(cand, base: base, boosts: [boost(focused: true)]), 0)
    }

    func testGainSameWordBothSides() {
        // 光法和店 (店) より 光飽和点 (点) の候補に 1。両方に 点 があれば 0
        let z = [element("光", "コウ"), element("法和", "ホウワ"), element("店", "テン")]
        let c = [element("光", "コウ"), element("飽和", "ホウワ"), element("点", "テン")]
        XCTAssertEqual(focusedDomainWordGain(c, base: z, boosts: [boost(focused: true)]), 1)
        XCTAssertEqual(focusedDomainWordGain(c, base: c, boosts: [boost(focused: true)]), 0)
    }
}
