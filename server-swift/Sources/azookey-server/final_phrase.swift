import Foundation
import KanaKanjiConverterModule

/// 2026-12-04 (文の終わりの句、a/finalphrase): 読みが かな・かね などで文が終わるとき、名詞＋接尾＋な (写真家な) や 名詞＋動詞の連用形 (予算兼ね) に
/// 化けていた (AI ありでも辞書だけでも)。本体の辞書は かな・かね を、か|な の 2 語か、2 語ぶんの値の句の項 (左 か 359・右 な 275、−6.803) でしか持たず、
/// 1 語の 写真家 (名詞＋接尾が 1 語) と比べると、か の 1 語ぶん (語の値と連接で約 3) 損をする。辞書が 1 語で持つ かしら (終助詞 266、−3.711)・
/// かも (副助詞 330、−2.735) は崩れない。そこで、文の終わりでだけ、句を終助詞 1 語の項として扱い、名詞＋家＋な の候補と同じ物差しで比べる:
///  - 辞書だけの道: 句で終わる候補 (ほかの候補か、1 番の句の読みの所を句の項にしたもの) と 1 番を、同じ式の辞書の値 (語の値＋品詞の連接、BOS/EOS 込み。
///    fusionPathValue) で比べ、句のほうが高ければ替える (句の項が文の終わりにだけあるとしたときに、辞書の格子が選ぶ方)
///  - 融合: Zenzai の最終候補が句で終わらないときだけ、句の候補の語数を句を 1 語にして数え、辞書の値の差を lat (語数が少ない候補だけ) の代わりに、
///    上限つきで足す (FusionWeights.finalPhrase・finalPhraseCap)。句の前の表記が最終候補と同じ候補だけ (ほかの所の違いを句の点で通さない)
/// 格子 (辞書を引く所) には入れない: 変換器は打ち足しのたびに前の格子を使い回すので、読みの終わりでだけある語を入れると、打ち足したあとも残る。
/// 句のすぐ前が助詞の形 (問題は|かね・お寺の|かね) は句にしない (直すのは 名詞・述語＋句。は の後ろの 金 を かね にしない)。
/// 開発用の切り替え: AZK_FINAL_PHRASE=0 で前と同じ (辞書だけの道も融合も)。融合だけ切るのは AZK_FUSION_FINAL_PHRASE=0
let finalPhraseFix = devEnvironment["AZK_FINAL_PHRASE"] != "0"

/// 辞書が 2 語ぶんの値でしか持たない句に足す幅。かな の句の項 (−6.803) を、辞書が か で始まる 1 語の終助詞として持つ かしら (−3.711) の値にそろえる
/// (−3.711 − (−6.803))。開発用のビルドの AZK_FINAL_PHRASE_UPLIFT で試せる
let finalPhraseUplift: Float = devEnvironment["AZK_FINAL_PHRASE_UPLIFT"].flatMap { Float($0) } ?? 3.092

/// 文の終わりの句 1 つ (読みはひらがな、表記は読みと同じかな)
struct FinalPhrase {
    let reading: String
    let lcid: Int
    let rcid: Int
    let mid: Int
    let value: Float
    /// value に足した幅 (finalPhraseUplift。辞書に 1 語の項があるものは 0)
    var uplift: Float = 0

    var element: DicdataElement {
        DicdataElement(word: reading, ruby: hiraganaToKatakana(reading), lcid: lcid, rcid: rcid, mid: mid, value: PValue(value))
    }

    /// 足した幅を抜いた句 (辞書の句の項の値のまま)
    var withoutUplift: FinalPhrase {
        FinalPhrase(reading: reading, lcid: lcid, rcid: rcid, mid: mid, value: value - uplift, uplift: 0)
    }
}

/// 文の終わりの句。品詞・意味の番号・値は、本体の辞書 (0.1.2 の候補 0357538) の同じ読みの項から (品詞は IPADIC の left-id.def の並び)。長い読みから
let finalPhrases: [FinalPhrase] = [
    // 辞書に 2 語ぶんの値の句の項しかないもの (か＋な・か＋ね と、のばした形)。左は か (359)、右は終わりの終助詞 (な 275・なー 276・ね 279)。
    // 値は辞書の句の項の値に finalPhraseUplift を足す
    FinalPhrase(reading: "かな", lcid: 359, rcid: 275, mid: 17, value: -6.803 + finalPhraseUplift, uplift: finalPhraseUplift),
    FinalPhrase(reading: "かなあ", lcid: 359, rcid: 275, mid: 17, value: -9.557 + finalPhraseUplift, uplift: finalPhraseUplift),
    FinalPhrase(reading: "かなぁ", lcid: 359, rcid: 275, mid: 17, value: -8.543 + finalPhraseUplift, uplift: finalPhraseUplift),
    FinalPhrase(reading: "かなー", lcid: 359, rcid: 276, mid: 17, value: -9.264 + finalPhraseUplift, uplift: finalPhraseUplift),
    FinalPhrase(reading: "かね", lcid: 359, rcid: 279, mid: 17, value: -7.996 + finalPhraseUplift, uplift: finalPhraseUplift),
    // 辞書に 1 語の項があるもの。値は辞書のまま (辞書だけの道では替わらず、融合で句の候補として比べるため)
    FinalPhrase(reading: "かも", lcid: 330, rcid: 330, mid: 252, value: -2.735),
    FinalPhrase(reading: "かしら", lcid: 266, rcid: 266, mid: 420, value: -3.711),
].sorted { $0.reading.count > $1.reading.count }

/// 読み (後ろに 。！？ など finalParticleFollowers が付いていることがある) の終わりが句の読みで、その前に 1 字以上あるとき、句と、後ろの記号の字数
func finalPhraseMatch(_ reading: String) -> (phrase: FinalPhrase, trailing: Int)? {
    let chars = Array(reading)
    var end = chars.count
    while end > 0 && finalParticleFollowers.contains(chars[end - 1]) { end -= 1 }
    let core = String(chars[..<end])
    guard let phrase = finalPhrases.first(where: { core.hasSuffix($0.reading) && core.count > $0.reading.count }) else { return nil }
    return (phrase, chars.count - end)
}

/// 候補の語の並びを、後ろの文の終わりの記号だけの語 (読み trailing 字ぶん) と、その前 (body) に分ける。字数がずれるときは nil
func splittingFinalFollowers(_ data: [DicdataElement], trailing: Int) -> (body: [DicdataElement], tail: [DicdataElement])? {
    var k = data.count
    var n = 0
    while k > 0, n < trailing, !data[k - 1].word.isEmpty, data[k - 1].word.allSatisfy({ finalParticleFollowers.contains($0) }) {
        n += data[k - 1].ruby.count
        k -= 1
    }
    guard n == trailing else { return nil }
    return (Array(data[..<k]), Array(data[k...]))
}

/// body が句の読みのかなの助詞 (か|な の 2 語・辞書の句の項・1 語の項) で終わるなら、その始まりの位置 (前に語が無ければ nil)
func finalPhraseStart(_ body: [DicdataElement], phrase: FinalPhrase) -> Int? {
    var k = body.count
    var length = 0
    while k > 0 && length < phrase.reading.count {
        k -= 1
        length += body[k].ruby.count
    }
    guard k > 0, length == phrase.reading.count else { return nil }
    let span = body[k...]
    guard span.allSatisfy({ CIDData.isJoshi(cid: $0.lcid) && CIDData.isJoshi(cid: $0.rcid) }), span.map(\.word).joined() == phrase.reading else { return nil }
    return k
}

/// 句の候補として比べる並び: 句で終わり、句のすぐ前の語が助詞でないとき、句を 1 語の項 (phrase.element) にした並び (後ろの記号の語は残す)
func finalPhraseCandidateData(_ data: [DicdataElement], phrase: FinalPhrase, trailing: Int) -> [DicdataElement]? {
    guard let split = splittingFinalFollowers(data, trailing: trailing), let k = finalPhraseStart(split.body, phrase: phrase),
          !CIDData.isJoshi(cid: split.body[k - 1].rcid) else { return nil }
    return Array(split.body[..<k]) + [phrase.element] + split.tail
}

/// body の中で、読みの位置 position (字) を含む語の番号と、その語の始まりの位置
func finalPhraseWord(_ body: [DicdataElement], at position: Int) -> (index: Int, start: Int)? {
    var at = 0
    for (i, e) in body.enumerated() {
        if position < at + e.ruby.count { return (i, at) }
        at += e.ruby.count
    }
    return nil
}

/// 2026-12-05: 句の頭 (か) が、body の最後の語 (文の終わりの記号の手前まで続く 1 語) の途中にあるか (高菜・魚・お金 = た|かな・さ|かな・お|かね)。
/// そのときは句の足し (uplift) を当てず、句の項の辞書の値のまま比べる (足すと、好物は高菜 が辞書だけで 好物は多かな になっていた)。
/// 句の頭から始まる語 (写真|家|な の 家・予算|兼ね の 兼ね) と、句の頭を含んでも最後の語でないもの (建築家|な) は今までどおり足す
func finalPhraseInsideLastWord(_ body: [DicdataElement], phrase: FinalPhrase) -> Bool {
    let position = body.reduce(0) { $0 + $1.ruby.count } - phrase.reading.count
    guard position > 0, let word = finalPhraseWord(body, at: position) else { return false }
    return word.start < position && word.index == body.count - 1
}

/// body の、句の読みの始まりを含む語より前の表記 (句の候補は、ここまでが同じものだけ比べる)。句の前に読みが無ければ nil
func finalPhraseRegionPrefix(_ body: [DicdataElement], phrase: FinalPhrase) -> String? {
    let position = body.reduce(0) { $0 + $1.ruby.count } - phrase.reading.count
    guard position > 0, let word = finalPhraseWord(body, at: position) else { return nil }
    return body[..<word.index].map(\.word).joined()
}

/// 句で終わらない候補 base の、句の読みの所を句の 1 語の項にした候補 (登山家|な → 登山|かな、予算|兼ね → 予算|かね)。句の読みの始まりが語の途中なら、
/// その語の頭の読みを lookup (辞書だけの最良の語の並び) で引き直す。句のすぐ前が助詞になる・引いた語の読みの字数が合わない・引けないときは nil
func finalPhraseAlternative(_ base: Candidate, phrase: FinalPhrase, trailing: Int, lookup: (String) -> [DicdataElement]?) -> Candidate? {
    guard let split = splittingFinalFollowers(base.data, trailing: trailing) else { return nil }
    let body = split.body
    let position = body.reduce(0) { $0 + $1.ruby.count } - phrase.reading.count
    guard position > 0, let word = finalPhraseWord(body, at: position) else { return nil }
    var head = Array(body[..<word.index])
    if word.start < position {
        let reading = String(body[word.index].ruby.prefix(position - word.start)).toHiragana()
        guard let words = lookup(reading), !words.isEmpty, words.reduce(0, { $0 + $1.ruby.count }) == position - word.start else { return nil }
        head += words
    }
    guard let last = head.last, !CIDData.isJoshi(cid: last.rcid) else { return nil }
    let data = head + [phrase.element] + split.tail
    return Candidate(text: data.map(\.word).joined(), value: base.value, correspondingCount: base.correspondingCount,
                     lastMid: data.last?.mid ?? base.lastMid, data: data)
}

/// 句の読みの始まりが語の途中のとき、その語の頭の読みを辞書だけで引く (格子・AI の持ち物は替えない。dictionaryBestCandidate)
@MainActor func finalPhraseLookup(_ reading: String, context: String, fast: Bool) -> [DicdataElement]? {
    converter.dictionaryBestCandidate(directComposingText(reading), options: getOptions(context: context, prediction: false, zenzai: false, fast: fast))?.data
}

/// 辞書だけの道: 文の終わりの句の読みで終わるのに 1 番 best が句で終わらないとき、句の候補 (others のうち句の前の表記が best と同じもの。
/// 無ければ best の句の読みの所を句の項にしたもの) を、同じ式の辞書の値 pathValue (句は 1 語の項) で比べ、句の方が高ければ句の候補。替えないときは nil
func finalPhraseDictionaryChosen(_ best: Candidate, reading: String, atSentenceEnd: Bool, others: [Candidate],
                                 lookup: (String) -> [DicdataElement]?, pathValue: ([DicdataElement]) -> PValue) -> Candidate? {
    guard finalPhraseFix, let match = finalPhraseMatch(reading), match.trailing > 0 || atSentenceEnd,
          let split = splittingFinalFollowers(best.data, trailing: match.trailing), finalPhraseStart(split.body, phrase: match.phrase) == nil,
          let prefix = finalPhraseRegionPrefix(split.body, phrase: match.phrase) else { return nil }
    let phrase = finalPhraseInsideLastWord(split.body, phrase: match.phrase) ? match.phrase.withoutUplift : match.phrase
    let fromOthers = others.lazy.filter { $0.correspondingCount == best.correspondingCount && $0.text.hasPrefix(prefix) }
        .compactMap { finalPhraseCandidateData($0.data, phrase: phrase, trailing: match.trailing) }.first
    guard let data = fromOthers ?? finalPhraseAlternative(best, phrase: phrase, trailing: match.trailing, lookup: lookup)?.data,
          pathValue(data) > pathValue(best.data) else { return nil }
    return Candidate(text: data.map(\.word).joined(), value: best.value, correspondingCount: best.correspondingCount,
                     lastMid: data.last?.mid ?? best.lastMid, data: data)
}

/// 融合で句を比べる相手。Zenzai の最終候補が句で終わらないときだけ作る (句で終わるなら何も替えない)
struct FinalPhraseFusion {
    let phrase: FinalPhrase
    let trailing: Int
    /// 最終候補の、句の読みの始まりを含む語より前の表記
    let prefix: String

    /// 句の候補なら、句を 1 語の項にした並び (句の前の表記が最終候補と違う候補・句で終わらない候補は nil)
    func candidateData(_ c: Candidate) -> [DicdataElement]? {
        guard c.text.hasPrefix(prefix) else { return nil }
        return finalPhraseCandidateData(c.data, phrase: phrase, trailing: trailing)
    }
}

/// 融合の前に: 読みが文の終わりの句で終わり、Zenzai の最終候補 zenzBest が句で終わらないとき、比べる相手 (そうでなければ nil)
func finalPhraseFusionTarget(hiragana: String, zenzBest: Candidate, atSentenceEnd: Bool) -> FinalPhraseFusion? {
    guard finalPhraseFix, fusion.finalPhrase != 0, let match = finalPhraseMatch(hiragana), match.trailing > 0 || atSentenceEnd,
          let split = splittingFinalFollowers(zenzBest.data, trailing: match.trailing), finalPhraseStart(split.body, phrase: match.phrase) == nil,
          let prefix = finalPhraseRegionPrefix(split.body, phrase: match.phrase) else { return nil }
    let phrase = finalPhraseInsideLastWord(split.body, phrase: match.phrase) ? match.phrase.withoutUplift : match.phrase
    return FinalPhraseFusion(phrase: phrase, trailing: match.trailing, prefix: prefix)
}

/// 融合で句の候補に足す点: 辞書の値 (句は 1 語の項) が最終候補より高い分 difference に weight を掛け、上限 cap (低いときは 0)
func finalPhraseGain(_ difference: Float, weight: Float, cap: Float) -> Float {
    weight * min(max(difference, 0), cap)
}
