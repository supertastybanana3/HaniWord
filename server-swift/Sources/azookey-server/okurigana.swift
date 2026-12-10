import Foundation
import KanaKanjiConverterModule

/// 2026-12-04 (のべ じゃなくて → 延 じゃなくて の直し): 送り仮名の付け方 (内閣告示) の本則の形 (延べ) と、送り仮名を省いた許容の形 (延) が、
/// 同じ読み・同じ品詞 (左右の品詞の番号) で辞書にあるとき、辞書だけの変換 (打っている途中の仮表示・AI を切った設定) で選ばれた許容の形を本則の形にする。
/// 告示の「本文の見方」五: 許容に従ってよいかどうか判断し難い場合には、本則によるものとする。
/// 組の表は DLL の横の okurigana_honsoku.tsv (1 行 = 読み<TAB>許容の形<TAB>本則の形。tools/extra_dict/okurigana_honsoku.py が作る)。
/// 辞書の値は変えない (値を下げると、熟語の部品 (手延式) や、間に入るかな・別の語 (守 → まもり) まで動いた)。熟語・AI ありの変換・候補の一覧の順も変えない。
/// 利用者が選んだ語 (学習した語) と登録した語は替えない。本則の形が同じ読み・同じ品詞で辞書に無ければ替えない。
/// AZK_OKURI_HONSOKU=0 なら替えない (開発用のビルドだけ。直す前と同じ動きで測るため)
let okuriHonsokuEnabled = devEnvironment["AZK_OKURI_HONSOKU"] != "0"

/// "読み (カタカナ)\t許容の形" → 本則の形
@MainActor var okuriHonsokuPairs: [String: String] = [:]

/// 表を読む。読みはひらがなかカタカナ。許容の形と本則の形が同じ行・本則の形が許容の形で始まらない行は捨てる
func loadOkuriHonsokuPairs(_ url: URL) -> [String: String] {
    var pairs: [String: String] = [:]
    for cols in BoundedTable.rows(url, maxLines: 10_000, columns: 3 ... 3, maxFieldLength: 32) {
        let (reading, allowed, standard) = (cols[0], cols[1], cols[2])
        guard !reading.isEmpty, !allowed.isEmpty, standard != allowed, standard.hasPrefix(allowed) else { continue }
        pairs[hiraganaToKatakana(reading) + "\t" + allowed] = standard
    }
    return pairs
}

/// 語の並びの中の許容の形を、lookup (読み・本則の形・左右の品詞 → 辞書の語) で見つかった本則の形に替えた並び。替える所が無ければ nil
func preferringOkuriHonsoku(_ data: [DicdataElement], pairs: [String: String],
                            lookup: (_ ruby: String, _ word: String, _ lcid: Int, _ rcid: Int) -> DicdataElement?) -> [DicdataElement]? {
    var out = data
    var changed = false
    for i in data.indices {
        let e = data[i]
        guard let standard = pairs[e.ruby + "\t" + e.word],
              !e.metadata.contains(.isLearned), !e.metadata.contains(.isUserRegistered),
              let found = lookup(e.ruby, standard, e.lcid, e.rcid), found.word == standard, found.ruby == e.ruby,
              found.lcid == e.lcid, found.rcid == e.rcid else { continue }
        out[i] = DicdataElement(word: standard, ruby: e.ruby, lcid: e.lcid, rcid: e.rcid, mid: found.mid, value: e.value())
        changed = true
    }
    return changed ? out : nil
}

/// 読み (カタカナ)・表記・左右の品詞 → 辞書だけの変換で読み全体が 1 語になる、その表記・品詞の語 (変換の間は覚えておく)
@MainActor var okuriHonsokuMemo: [String: DicdataElement?] = [:]

@MainActor func okuriHonsokuLookup(ruby: String, word: String, lcid: Int, rcid: Int) -> DicdataElement? {
    let key = "\(ruby)\t\(word)\t\(lcid)\t\(rcid)"
    if let hit = okuriHonsokuMemo[key] { return hit }
    let reading = String(String.UnicodeScalarView(ruby.unicodeScalars.map { scalar in
        (0x30A1...0x30F6).contains(scalar.value) ? Unicode.Scalar(scalar.value - 0x60)! : scalar
    }))
    let composing = directComposingText(reading)
    let count = composing.input.count
    let found = converter.requestCandidates(composing, options: getOptions(context: "", prediction: false, zenzai: false, nBest: 30)).mainResults
        .first { $0.correspondingCount == count && $0.data.count == 1 && $0.data[0].ruby == ruby && $0.data[0].word == word
            && $0.data[0].lcid == lcid && $0.data[0].rcid == rcid }?.data.first
    if okuriHonsokuMemo.count >= 256 { okuriHonsokuMemo.removeAll() }
    okuriHonsokuMemo[key] = found
    return found
}

/// 変換で選んだ候補に preferringOkuriHonsoku をかけた候補 (替える所が無ければ nil)
@MainActor func okuriHonsokuApplied(_ candidate: Candidate) -> Candidate? {
    guard okuriHonsokuEnabled, !okuriHonsokuPairs.isEmpty,
          candidate.data.contains(where: { okuriHonsokuPairs[$0.ruby + "\t" + $0.word] != nil }),
          let data = preferringOkuriHonsoku(candidate.data, pairs: okuriHonsokuPairs,
                                            lookup: { okuriHonsokuLookup(ruby: $0, word: $1, lcid: $2, rcid: $3) }) else { return nil }
    return Candidate(text: data.map(\.word).joined(), value: candidate.value, correspondingCount: candidate.correspondingCount,
                     lastMid: candidate.lastMid, data: data)
}
