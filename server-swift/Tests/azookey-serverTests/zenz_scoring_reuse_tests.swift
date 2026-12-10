import XCTest
@testable import KanaKanjiConverterModule

/// 2026-11-28: 採点を作り直したときと同じにする 2 つの決まり。GPU に載せる版ではフラッシュアテンションを切る (CPU の版は llama の auto のまま)、
/// KV の頭は共通の頭が 8 トークン以上のときだけ使い回す
final class ZenzScoringReuseTests: XCTestCase {
    func testGPUDisablesFlashAttention() {
        XCTAssertEqual(ZenzContext.flashAttention(gpuOffload: true, knob: nil), .disabled)
    }

    func testCPUKeepsAuto() {
        XCTAssertEqual(ZenzContext.flashAttention(gpuOffload: false, knob: nil), .auto)
    }

    func testDevKnobOverrides() {
        XCTAssertEqual(ZenzContext.flashAttention(gpuOffload: true, knob: "1"), .enabled)
        XCTAssertEqual(ZenzContext.flashAttention(gpuOffload: false, knob: "0"), .disabled)
        XCTAssertEqual(ZenzContext.flashAttention(gpuOffload: true, knob: "x"), .disabled)
    }

    func testShortCommonPrefixIsNotReused() {
        XCTAssertEqual(ZenzContext.reusablePrefix(0), 0)
        XCTAssertEqual(ZenzContext.reusablePrefix(2), 0)
        XCTAssertEqual(ZenzContext.reusablePrefix(7), 0)
        XCTAssertEqual(ZenzContext.reusablePrefix(8), 8)
        XCTAssertEqual(ZenzContext.reusablePrefix(38), 38)
    }
}
