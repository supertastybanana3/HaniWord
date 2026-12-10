import XCTest
@testable import azookey_server

/// 2026-11-27 (c/settings-safe): settings.json の zenzai.learning の読み方。項目が無ければオンのまま、真偽ならその値、型が違えば切る
final class SettingsSafeTests: XCTestCase {
    func testLearningSetting() {
        XCTAssertNil(learningSetting(nil))
        XCTAssertEqual(learningSetting(true), true)
        XCTAssertEqual(learningSetting(false), false)
        XCTAssertEqual(learningSetting("no"), false)
        XCTAssertEqual(learningSetting("yes"), false)
        XCTAssertEqual(learningSetting(["a"]), false)
    }

    func testLearningSettingFromJSON() throws {
        let json = try JSONSerialization.jsonObject(with: Data(#"{"a": false, "b": true, "c": "no", "d": null}"#.utf8)) as! [String: Any]
        XCTAssertEqual(learningSetting(json["a"]), false)
        XCTAssertEqual(learningSetting(json["b"]), true)
        XCTAssertEqual(learningSetting(json["c"]), false)
        XCTAssertEqual(learningSetting(json["d"]), false)
        XCTAssertNil(learningSetting(json["missing"]))
    }

    @MainActor func testDefaultsMatchSharedAppConfig() {
        // shared の AppConfig::default (AI あり・上限 3・zenz-v3.2-small.gguf) と同じ
        XCTAssertEqual(config["enable"] as? Bool, true)
        XCTAssertEqual(config["inferenceLimit"] as? Int, 3)
        XCTAssertEqual(config["model"] as? String, "zenz-v3.2-small.gguf")
    }
}
