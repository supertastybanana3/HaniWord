import XCTest
import KanaKanjiConverterModule
@testable import azookey_server

/// 2026-12-04 (文の終わりの句): 文の終わりの かな・かね などを 名詞＋家＋な (写真家な) にせず、句を終助詞 1 語の項として同じ物差しで比べる
final class FinalPhraseTests: XCTestCase {
    func e(_ word: String, _ ruby: String, _ lcid: Int, _ rcid: Int? = nil, value: Float = -10) -> DicdataElement {
        DicdataElement(word: word, ruby: ruby, lcid: lcid, rcid: rcid ?? lcid, mid: 0, value: PValue(value))
    }
    func c(_ data: [DicdataElement]) -> Candidate {
        Candidate(text: data.map(\.word).joined(), value: -10, correspondingCount: data.reduce(0) { $0 + $1.ruby.count }, lastMid: 0, data: data)
    }

    func testMatchesOnlyTheEndOfTheReading() {
        XCTAssertEqual(finalPhraseMatch("すきなぶんやはしゃしんかな")?.phrase.reading, "かな")
        XCTAssertEqual(finalPhraseMatch("すきなぶんやはしゃしんかな")?.trailing, 0)
        XCTAssertEqual(finalPhraseMatch("つぎのりょこうさきはおきなわかなあ")?.phrase.reading, "かなあ")
        XCTAssertEqual(finalPhraseMatch("こんやのこんだてはなべかね。")?.phrase.reading, "かね")
        XCTAssertEqual(finalPhraseMatch("こんやのこんだてはなべかね。")?.trailing, 1)
        XCTAssertEqual(finalPhraseMatch("このはなはほんものかしら？")?.phrase.reading, "かしら")
        XCTAssertEqual(finalPhraseMatch("はんにんはねこかも")?.phrase.reading, "かも")
        // 句の読みだけの読み・文の途中・表に入れていない句 (だな) は当てない
        XCTAssertNil(finalPhraseMatch("かな"))
        XCTAssertNil(finalPhraseMatch("しゅうまつはあめかなとおもった"))
        XCTAssertNil(finalPhraseMatch("これはあたらしいほんだな"))
    }

    func testPhraseTailBecomesOneWord() throws {
        let kana = try XCTUnwrap(finalPhraseMatch("しゃしんかな")).phrase
        // 写真|か|な → 写真|かな (左は か 359、右は な 275。表記は替えない)
        let split = c([e("写真", "シャシン", 1285), e("か", "カ", 359), e("な", "ナ", 275)])
        let data = try XCTUnwrap(finalPhraseCandidateData(split.data, phrase: kana, trailing: 0))
        XCTAssertEqual(data.map(\.word), ["写真", "かな"])
        XCTAssertEqual(data.last?.lcid, 359)
        XCTAssertEqual(data.last?.rcid, 275)
        // 辞書の 2 語ぶんの値の句の項 (か→な) も、1 語の値の項に替える
        let merged = c([e("写真", "シャシン", 1285), e("かな", "カナ", 359, 275, value: -6.803)])
        XCTAssertGreaterThan(try XCTUnwrap(finalPhraseCandidateData(merged.data, phrase: kana, trailing: 0)?.last).value(), -6.803)
        // 名詞＋家＋な・かなの名詞・カタカナの ナ は句でない
        XCTAssertNil(finalPhraseCandidateData(c([e("写真家", "シャシンカ", 1285, 1298), e("な", "ナ", 454)]).data, phrase: kana, trailing: 0))
        XCTAssertNil(finalPhraseCandidateData(c([e("文字", "モジ", 1285), e("かな", "カナ", 1285)]).data, phrase: kana, trailing: 0))
        XCTAssertNil(finalPhraseCandidateData(c([e("写真", "シャシン", 1285), e("か", "カ", 359), e("ナ", "ナ", 1285)]).data, phrase: kana, trailing: 0))
        // 句のすぐ前が助詞 (問題は|か|ね・お寺の|か|ね) の候補は、句の候補にしない
        let kane = try XCTUnwrap(finalPhraseMatch("よさんかね")).phrase
        XCTAssertNil(finalPhraseCandidateData(c([e("問題", "モンダイ", 1285), e("は", "ハ", 261), e("か", "カ", 359), e("ね", "ネ", 279)]).data,
                                              phrase: kane, trailing: 0))
        XCTAssertNil(finalPhraseCandidateData(c([e("お寺", "オテラ", 1285), e("の", "ノ", 368), e("か", "カ", 359), e("ね", "ネ", 279)]).data,
                                              phrase: kane, trailing: 0))
        // 文の終わりの記号の語は後ろに残す。記号の字数がずれるときは比べない
        let withPeriod = c([e("鍋", "ナベ", 1285), e("か", "カ", 359), e("ね", "ネ", 279), e("。", "。", 1317)])
        XCTAssertEqual(finalPhraseCandidateData(withPeriod.data, phrase: kane, trailing: 1)?.map(\.word), ["鍋", "かね", "。"])
        XCTAssertNil(finalPhraseCandidateData(withPeriod.data, phrase: kane, trailing: 0))
    }

    /// 2026-12-05: 句の頭が最後の語の途中 (魚 = さ|かな・お金 = お|かね) なら句の足しを当てない。句の頭から始まる語 (家・兼ね) と、最後の語でない語 (建築家|な) は当てる
    func testNoUpliftWhenThePhraseHeadIsInsideTheLastWord() throws {
        let kana = try XCTUnwrap(finalPhraseMatch("しゃしんかな")).phrase
        let kane = try XCTUnwrap(finalPhraseMatch("おかね")).phrase
        XCTAssertTrue(finalPhraseInsideLastWord([e("夕飯", "ユウハン", 1285), e("は", "ハ", 261), e("魚", "サカナ", 1285)], phrase: kana))
        XCTAssertTrue(finalPhraseInsideLastWord([e("必要", "ヒツヨウ", 1285), e("お金", "オカネ", 1285)], phrase: kane))
        XCTAssertFalse(finalPhraseInsideLastWord([e("写真", "シャシン", 1285), e("家", "カ", 1298), e("な", "ナ", 454)], phrase: kana))
        XCTAssertFalse(finalPhraseInsideLastWord([e("予算", "ヨサン", 1285), e("兼ね", "カネ", 610)], phrase: kane))
        XCTAssertFalse(finalPhraseInsideLastWord([e("建築家", "ケンチクカ", 1285, 1298), e("な", "ナ", 454)], phrase: kana))
        XCTAssertEqual(kana.withoutUplift.value, kana.value - finalPhraseUplift, accuracy: 0.0001)
        XCTAssertEqual(kana.withoutUplift.uplift, 0)
        let kamo = try XCTUnwrap(finalPhraseMatch("ねこかも")).phrase
        XCTAssertEqual(kamo.withoutUplift.value, kamo.value)
    }

    func testAlternativeLooksUpTheHeadOfTheSplitWord() throws {
        let kana = try XCTUnwrap(finalPhraseMatch("とざんかな")).phrase
        // 目標|は|登山家|な → 目標|は|登山|かな (登山家 の頭の とざん だけを引き直す)
        let z = c([e("目標", "モクヒョウ", 1285), e("は", "ハ", 261), e("登山家", "トザンカ", 1285, 1298), e("な", "ナ", 454)])
        var asked: [String] = []
        let alternative = finalPhraseAlternative(z, phrase: kana, trailing: 0) { (reading: String) -> [DicdataElement]? in
            asked.append(reading)
            return reading == "とざん" ? [self.e("登山", "トザン", 1285)] : nil
        }
        XCTAssertEqual(asked, ["とざん"])
        XCTAssertEqual(alternative?.text, "目標は登山かな")
        XCTAssertEqual(alternative?.correspondingCount, z.correspondingCount)
        XCTAssertEqual(alternative?.data.last?.word, "かな")
        // 句の読みが語の頭から始まるときは引かない (予算|兼ね → 予算|かね)
        let kane = try XCTUnwrap(finalPhraseMatch("よさんかね")).phrase
        let budget = c([e("次", "ツギ", 1285), e("の", "ノ", 368), e("議題", "ギダイ", 1285), e("は", "ハ", 261), e("予算", "ヨサン", 1283), e("兼ね", "カネ", 625)])
        XCTAssertEqual(finalPhraseAlternative(budget, phrase: kane, trailing: 0) { (_: String) -> [DicdataElement]? in
            XCTFail("引かない")
            return nil
        }?.text, "次の議題は予算かね")
        // 引いた語の読みの字数が合わない・引けないときは作らない
        XCTAssertNil(finalPhraseAlternative(z, phrase: kana, trailing: 0) { (_: String) -> [DicdataElement]? in [self.e("登", "ト", 1285)] })
        XCTAssertNil(finalPhraseAlternative(z, phrase: kana, trailing: 0) { (_: String) -> [DicdataElement]? in nil })
        // 句のすぐ前が助詞になるなら作らない (問題は|金 を 問題は|かね にしない)
        let money = c([e("問題", "モンダイ", 1285), e("は", "ハ", 261), e("金", "カネ", 1285)])
        XCTAssertNil(finalPhraseAlternative(money, phrase: kane, trailing: 0) { (_: String) -> [DicdataElement]? in nil })
    }

    func testDictionaryOnlyComparesWithTheSameValue() {
        let reading = "すきなぶんやはしゃしんかな"
        let best = c([e("好きな", "スキナ", 1285), e("分野", "ブンヤ", 1285), e("は", "ハ", 261), e("写真家", "シャシンカ", 1288), e("な", "ナ", 454)])
        let lookup: (String) -> [DicdataElement]? = { $0 == "しゃしん" ? [self.e("写真", "シャシン", 1285)] : nil }
        // 句の候補の辞書の値 (句は 1 語) が高ければ替える
        let better = finalPhraseDictionaryChosen(best, reading: reading, atSentenceEnd: true, others: [best], lookup: lookup) { data in
            data.last?.word == "かな" ? -50 : -55
        }
        XCTAssertEqual(better?.text, "好きな分野は写真かな")
        XCTAssertEqual(better?.data.last?.lcid, 359)
        // 低い・同じなら替えない。文の終わりでなければ替えない
        XCTAssertNil(finalPhraseDictionaryChosen(best, reading: reading, atSentenceEnd: true, others: [best], lookup: lookup) { _ in -55 })
        XCTAssertNil(finalPhraseDictionaryChosen(best, reading: reading, atSentenceEnd: false, others: [best], lookup: lookup) { data in
            data.last?.word == "かな" ? -50 : -55
        })
        // ほかの候補に、句の前の表記が同じ句の候補があれば、それを使う (引かない)
        let other = c([e("好きな", "スキナ", 1285), e("分野", "ブンヤ", 1285), e("は", "ハ", 261), e("写真", "シャシン", 1285), e("か", "カ", 359), e("な", "ナ", 275)])
        let fromOther = finalPhraseDictionaryChosen(best, reading: reading, atSentenceEnd: true, others: [best, other],
                                                    lookup: { (_: String) -> [DicdataElement]? in
                                                        XCTFail("引かない")
                                                        return nil
                                                    }) { data in data.last?.word == "かな" ? -50 : -55 }
        XCTAssertEqual(fromOther?.data.map(\.word), ["好きな", "分野", "は", "写真", "かな"])
        // 1 番がもう句で終わるなら替えない
        XCTAssertNil(finalPhraseDictionaryChosen(other, reading: reading, atSentenceEnd: true, others: [other], lookup: lookup) { _ in 0 })
    }

    func testFusionTargetOnlyWhenZenzaiDoesNotEndWithThePhrase() throws {
        let reading = "つぎのぎだいはよさんかね"
        let z = c([e("次", "ツギ", 1285), e("の", "ノ", 368), e("議題", "ギダイ", 1285), e("は", "ハ", 261), e("予算", "ヨサン", 1283), e("兼ね", "カネ", 625)])
        let target = try XCTUnwrap(finalPhraseFusionTarget(hiragana: reading, zenzBest: z, atSentenceEnd: true))
        XCTAssertEqual(target.prefix, "次の議題は予算")
        // 句の前の表記が最終候補と同じ句の候補だけ比べる (語数は句を 1 語に)
        let same = c([e("次", "ツギ", 1285), e("の", "ノ", 368), e("議題", "ギダイ", 1285), e("は", "ハ", 261), e("予算", "ヨサン", 1283),
                      e("か", "カ", 359), e("ね", "ネ", 279)])
        XCTAssertEqual(target.candidateData(same)?.count, 6)
        let otherHead = c([e("つぎ", "ツギ", 1285), e("の", "ノ", 368), e("議題", "ギダイ", 1285), e("は", "ハ", 261), e("予算", "ヨサン", 1283),
                           e("か", "カ", 359), e("ね", "ネ", 279)])
        XCTAssertNil(target.candidateData(otherHead))
        // 最終候補が句で終わるなら比べない (何も替えない)。文の終わりでなければ比べない
        XCTAssertNil(finalPhraseFusionTarget(hiragana: reading, zenzBest: same, atSentenceEnd: true))
        XCTAssertNil(finalPhraseFusionTarget(hiragana: reading, zenzBest: z, atSentenceEnd: false))
        // 読みの終わりに 。 があれば、部分の後ろの字にかかわらず文の終わり
        let withPeriod = c(z.data + [e("。", "。", 1317)])
        XCTAssertNotNil(finalPhraseFusionTarget(hiragana: reading + "。", zenzBest: withPeriod, atSentenceEnd: false))
    }

    func testFusionGainIsCappedAndNeverNegative() {
        XCTAssertEqual(finalPhraseGain(3.0, weight: 1, cap: 3), 3)
        XCTAssertEqual(finalPhraseGain(25.0, weight: 1, cap: 3), 3)
        XCTAssertEqual(finalPhraseGain(-4.0, weight: 1, cap: 3), 0)
        XCTAssertEqual(finalPhraseGain(2.0, weight: 0.5, cap: 3), 1)
    }

    /// 本体の辞書で (置き場があるときだけ): 名詞が正しい文 (新鮮な魚・古いお寺の鐘・足りないのはお金) は替えない。
    /// 句で終わる文を替えるときは、句の前の表記を替えず、句で終わる。結果は試験の書き出しに 1 行ずつ出す
    @MainActor
    func testWithDictionaryStage() throws {
        guard let path = ProcessInfo.processInfo.environment["AZK_TEST_DICTIONARY_STAGE"] else {
            throw XCTSkip("Run with an isolated dictionary stage")
        }
        let root = URL(filePath: path)
        let converter = KanaKanjiConverter()
        let options = ConvertRequestOptions(requireJapanesePrediction: false, requireEnglishPrediction: false,
            keyboardLanguage: .ja_JP, learningType: .nothing, dictionaryResourceURL: root.appendingPathComponent("Dictionary"),
            memoryDirectoryURL: root.appendingPathComponent("memory"), sharedContainerURL: root.appendingPathComponent("shared"),
            textReplacer: .empty, metadata: nil)
        func choose(_ reading: String) throws -> (best: Candidate, fixed: Candidate?) {
            var input = ComposingText()
            input.insertAtCursorPosition(reading, inputStyle: .direct)
            let results = converter.requestCandidates(input, options: options).mainResults
            let best = try XCTUnwrap(results.first { $0.correspondingCount == input.input.count })
            let fixed = finalPhraseDictionaryChosen(best, reading: reading, atSentenceEnd: true, others: results, lookup: { reading in
                var sub = ComposingText()
                sub.insertAtCursorPosition(reading, inputStyle: .direct)
                return converter.dictionaryBestCandidate(sub, options: options)?.data
            }, pathValue: { converter.fusionPathValue($0) })
            print("final phrase stage: \(reading) \(best.text) -> \(fixed?.text ?? "(替えない)")")
            return (best, fixed)
        }
        for reading in ["しんせんなさかな", "ふるいおてらのかね", "たりないのはおかね"] {
            XCTAssertNil(try choose(reading).fixed, reading)
        }
        for reading in ["すきなぶんやはしゃしんかな", "らいねんのもくひょうはとざんかな", "あしたのとうばんはそうじかね"] {
            let (best, fixed) = try choose(reading)
            guard let fixed, let match = finalPhraseMatch(reading),
                  let prefix = finalPhraseRegionPrefix(best.data, phrase: match.phrase) else { continue }
            XCTAssertTrue(fixed.text.hasPrefix(prefix), reading)
            XCTAssertTrue(fixed.text.hasSuffix(match.phrase.reading), reading)
        }
    }
}
