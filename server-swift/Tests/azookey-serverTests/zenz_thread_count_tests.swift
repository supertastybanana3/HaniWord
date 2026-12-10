import XCTest
@testable import KanaKanjiConverterModule

/// 2026-12-02: llama のスレッドの数 (ZenzContext.threadCount)。CPU だけで AI を回す版は 4 本まで、GPU に載せる版は 8 本まで、
/// どちらも論理 CPU の数 − 2 (1 以上)。開発用のつまみ (AZK_ZENZ_THREADS) があればその数
final class ZenzThreadCountTests: XCTestCase {
    func testCPUBackendsUseAtMostFourThreads() {
        XCTAssertEqual(ZenzContext.threadCount(processors: 16, gpuOffload: false, knob: nil), 4)
        XCTAssertEqual(ZenzContext.threadCount(processors: 8, gpuOffload: false, knob: nil), 4)
        XCTAssertEqual(ZenzContext.threadCount(processors: 4, gpuOffload: false, knob: nil), 2)
        XCTAssertEqual(ZenzContext.threadCount(processors: 2, gpuOffload: false, knob: nil), 1)
        XCTAssertEqual(ZenzContext.threadCount(processors: 1, gpuOffload: false, knob: nil), 1)
    }

    func testGPUBackendsKeepTheirLimit() {
        XCTAssertEqual(ZenzContext.threadCount(processors: 16, gpuOffload: true, knob: nil), 8)
        XCTAssertEqual(ZenzContext.threadCount(processors: 8, gpuOffload: true, knob: nil), 6)
        XCTAssertEqual(ZenzContext.threadCount(processors: 4, gpuOffload: true, knob: nil), 2)
    }

    func testKnobOverridesOnlyWithAValidNumber() {
        XCTAssertEqual(ZenzContext.threadCount(processors: 8, gpuOffload: false, knob: "6"), 6)
        XCTAssertEqual(ZenzContext.threadCount(processors: 8, gpuOffload: true, knob: "2"), 2)
        XCTAssertEqual(ZenzContext.threadCount(processors: 8, gpuOffload: false, knob: "0"), 4)
        XCTAssertEqual(ZenzContext.threadCount(processors: 8, gpuOffload: false, knob: "65"), 4)
        XCTAssertEqual(ZenzContext.threadCount(processors: 8, gpuOffload: false, knob: "x"), 4)
    }
}
