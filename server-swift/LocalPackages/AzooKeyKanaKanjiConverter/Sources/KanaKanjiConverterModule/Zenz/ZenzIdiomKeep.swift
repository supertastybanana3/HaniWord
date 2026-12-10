import Foundation

/// 2026-11-27 (azooKey-Windows): 成句・四字熟語を残す。
/// Zenzai の確かめ (evaluate_candidate) で、下書きの語が成句・四字熟語の表 (zenzIdiomEntries。変換サーバーが idiom_words.txt から読む) の語のとき、
/// その語の頭か途中で zenz が別の字を好んでも、同じ読みで「語のそこまでの字＋zenz の好む字」から始まる本体の辞書の語が無ければ、直しを求めずに下書きの語を残す。
/// 成句は辞書に句ごとの 1 項目 (断腸の思い・人後に落ちない) で載り、zenz は別の切れ目 (団長／の・人語) を好むので、直しを求めると崩れていた
/// (成句の文 160 で、辞書だけの変換が当たり AI ありが外れる 19 のうち 11 が戻り、AI ありが当たっていた形は崩れなかった。一般の文 1,000・同音 475 は変わらず)。
/// 既定で入る。開発用のビルドの AZK_ZENZ_IDIOM_KEEP=0 で外せる
public let zenzIdiomKeepEnabled: Bool = azkDevEnvironment["AZK_ZENZ_IDIOM_KEEP"] != "0"

/// 成句・四字熟語の表 ("読み (カタカナ)\t表記")。表記に漢字が 3 字以上のものだけ (表を作る道具 tools/extra_dict/make_idiom_words.py が絞る)
nonisolated(unsafe) public var zenzIdiomEntries: Set<String> = []

/// 読み (カタカナ) と字の頭から、本体の辞書のいちばん良い値を引く口。変換器 (KanaKanjiConverter) が、表が空でないときに置く
nonisolated(unsafe) var zenzIdiomValueLookup: ((_ ruby: String, _ wordPrefix: String) -> PValue?)?

/// 確かめで成句を見るか (つまみがあり、表が空でない)
var zenzIdiomKeepActive: Bool { zenzIdiomKeepEnabled && !zenzIdiomEntries.isEmpty }

extension DicdataStore {
    /// 読み (カタカナ) が ruby の、本体の辞書の語のうち、字が wordPrefix で始まるもののいちばん良い値 (value())。無ければ nil。
    /// 学習・利用者の辞書・分野辞書は見ない
    func bestMainDictionaryValue(ruby: String, wordPrefix: String) -> PValue? {
        guard let first = ruby.first, let louds = self.loadLOUDS(query: String(first)) else { return nil }
        guard let index = louds.searchNodeIndex(chars: ruby.map(self.character2charId)) else { return nil }
        return self.getDicdataFromLoudstxt3(identifier: String(first), indices: [index])
            .filter { $0.word.hasPrefix(wordPrefix) }
            .map { $0.value() }
            .max()
    }
}

/// 候補の語ごとのトークンの並び (プロンプトの分は -1)。語ごとに別に数えるので、文全体のトークン化と合わないことがある (is_learned_token と同じ近似)
func zenzWordStartTable(promptCount: Int, wordTokenCounts: [Int]) -> [(word: Int, first: Bool)] {
    var table: [(word: Int, first: Bool)] = Array(repeating: (-1, false), count: promptCount)
    for (k, n) in wordTokenCounts.enumerated() where n > 0 {
        table.append((k, true))
        table += Array(repeating: (k, false), count: n - 1)
    }
    return table
}

func zenzPieceText(_ piece: [CChar]) -> String {
    String(decoding: piece.map { UInt8(bitPattern: $0) }, as: UTF8.self)
}

/// 下書きの語 word の中の、字 prefixInWord のあとで zenz が piece を好んだとき、下書きを残すか
func zenzIdiomKeep(word: DicdataElement, prefixInWord: String, piece: [CChar]) -> Bool {
    guard zenzIdiomKeepEnabled, let lookup = zenzIdiomValueLookup else { return false }
    return zenzIdiomKeepDecision(word: word, prefixInWord: prefixInWord, piece: zenzPieceText(piece), entries: zenzIdiomEntries, lookup: lookup)
}

/// zenzIdiomKeep の決め方 (表と辞書の口を引数で受ける。試験用)
func zenzIdiomKeepDecision(word: DicdataElement, prefixInWord: String, piece text: String, entries: Set<String>,
                           lookup: (_ ruby: String, _ wordPrefix: String) -> PValue?) -> Bool {
    guard entries.contains(word.ruby + "\t" + word.word) else { return false }
    // 字の途中で切れた切れ端 (バイトの切れ端) が混ざるときは、比べられないので残さない
    guard !text.isEmpty, !text.unicodeScalars.contains("\u{FFFD}"), !prefixInWord.unicodeScalars.contains("\u{FFFD}") else { return false }
    // zenz の好む形が、下書きの語の続きそのもの (トークンの切り方が違うだけ) なら、食い違いではないので残す
    if word.word.hasPrefix(prefixInWord + text) { return true }
    // 2026-11-28: zenz の好む形が、々 と同じ字のくり返しの違いだけの、同じ成句の別の書き方 (下書き 唯唯諾諾 の 唯 のあとで zenz が 々 を好む) なら、
    // 崩したとは見なさず、残さない (直しを求める)。前は本体の辞書に「唯々」から始まる語が無いので下書きを残し、唯唯諾諾 のままになっていた
    if expandingIterationMark(word.word).hasPrefix(expandingIterationMark(prefixInWord + text)) { return false }
    return lookup(word.ruby, prefixInWord + text) == nil
}

/// 2026-11-28: 々 を前の字のくり返しに開く (唯々諾々 → 唯唯諾諾、人々 → 人人)。成句の同じ書き方かを比べるのに使う。頭の 々 はそのまま
public func expandingIterationMark(_ text: String) -> String {
    guard text.contains("々") else { return text }
    var out: [Character] = []
    for c in text {
        if c == "々", let previous = out.last { out.append(previous) } else { out.append(c) }
    }
    return String(out)
}
