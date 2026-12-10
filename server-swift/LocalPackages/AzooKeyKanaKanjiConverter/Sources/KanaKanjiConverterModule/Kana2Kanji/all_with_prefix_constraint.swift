import Foundation
import SwiftUtils

extension Kana2Kanji {
    /// 制約 (Zenzai の直し) を素通しする語。元はユーザ辞書と学習データの両方だったが、学習データが数万語あると
    /// 関係のない学習語まで素通りして「雪が深井」のような候補が残るので、ユーザ辞書だけにする (azooKey-Windows の調整)。
    /// AZK_LEARN_BYPASS=1 で元に戻る。
    /// 読み間違いの本来の形 (ふいんき → 雰囲気) も素通しする。モデルは読みどおりの字 (ふいんき・不インキ) を好むので、制約で毎回落ちていた (2026-10-31)
    static let constraintBypass: DicdataElementMetadata = azkDevEnvironment["AZK_LEARN_BYPASS"] == "1" ? [.isLearned, .isFromUserDictionary, .isReadingCorrection] : [.isFromUserDictionary, .isReadingCorrection]

    /// azooKey-Windows (2026-12-04。本家 AzooKeyKanaKanjiConverter 5a9c4f6 の computeMatchedAndTotalLength・extendMatched の考え方を写す):
    /// 経路の表記の (制約と頭から一致したバイト数 matched, 全体のバイト数 total) に word をつないだときの (matched, total)。
    /// それまで経路が制約の頭と一致していれば (matched == total)、つなぐ語のバイトだけを制約の続きと比べる。一致が切れていれば matched は増えない
    @inline(__always)
    static func extendConstraintMatch(matched: Int, total: Int, word: String, constraint: [UInt8]) -> (matched: Int, total: Int) {
        var m = matched
        var t = total
        var extending = matched == total
        for byte in word.utf8 {
            if extending {
                if m < constraint.count && constraint[m] == byte {
                    m += 1
                } else {
                    extending = false
                }
            }
            t += 1
        }
        return (m, t)
    }

    /// カナを漢字に変換する関数, 前提はなくかな列が与えられた場合。
    /// - Parameters:
    ///   - inputData: 入力データ。
    ///   - N_best: N_best。
    /// - Returns:
    ///   変換候補。
    /// ### 実装状況
    /// (0)多用する変数の宣言。
    ///
    /// (1)まず、追加された一文字に繋がるノードを列挙する。
    ///
    /// (2)次に、計算済みノードから、(1)で求めたノードにつながるようにregisterして、N_bestを求めていく。
    ///
    /// (3)(1)のregisterされた結果をresultノードに追加していく。この際EOSとの連接計算を行っておく。
    ///
    /// (4)ノードをアップデートした上で返却する。
    ///
    /// azooKey-Windows (2026-12-04): 制約の照合を、経路の表記をたどり直す形 (つなぐノードごとに getCandidateData で文節の情報まで作り直し、
    /// 表記をつないで hasPrefix で比べる) から、ノードに持たせた (一致したバイト数, 全体のバイト数) につなぐ語の分だけ足す形にした。
    /// あわせて、値で N_best に入らない組は照合しない (本家 5a9c4f6 と同じ順)。照合の結果は前と同じ (変換の答えを変えない)
    func kana2lattice_all_with_prefix_constraint(_ inputData: ComposingText, N_best: Int, constraint: PrefixConstraint) -> (result: LatticeNode, nodes: Nodes) {
        debug("新規に計算を行います。inputされた文字列は\(inputData.input.count)文字分の\(inputData.convertTarget)。制約は\(constraint)")
        let count: Int = inputData.input.count
        let result: LatticeNode = LatticeNode.EOSNode
        let nodes: [[LatticeNode]] = (.zero ..< count).map {dicdataStore.getLOUDSDataInRange(inputData: inputData, from: $0, needTypoCorrection: false)}
        let constraintBytes = constraint.constraint
        let constraintLength = constraintBytes.count
        // 「i文字目から始まるnodes」に対して
        for (i, nodeArray) in nodes.enumerated() {
            // それぞれのnodeに対して
            for node in nodeArray {
                if node.prevs.isEmpty {
                    continue
                }
                // 生起確率を取得する。
                let wValue: PValue = node.data.value()
                if i == 0 {
                    // valuesを更新する
                    node.values = node.prevs.map {$0.totalValue + wValue + self.dicdataStore.getCCValue($0.data.rcid, node.data.lcid)}
                } else {
                    // valuesを更新する
                    node.values = node.prevs.map {$0.totalValue + wValue}
                }
                // prev までの経路の表記 + この語 の (一致, 全体)。始点のノードは (0, 0) (始点の語は表記に入らない)
                let states = node.prevs.map {
                    Self.extendConstraintMatch(matched: $0.constraintMatched, total: $0.constraintTotal, word: node.data.word, constraint: constraintBytes)
                }
                // 変換した文字数
                let nextIndex: Int = node.inputRange.endIndex
                // 文字数がcountと等しい場合登録する
                if nextIndex == count {
                    for index in node.prevs.indices {
                        let state = states[index]
                        // 学習データやユーザ辞書由来の場合は素通しする
                        if node.data.metadata.isDisjoint(with: Self.constraintBypass) {
                            // 最終チェック。前の形 (本家 7d5dd99) と同じく、この語を含む経路の表記にこの語をもう一度つないだ表記で比べる
                            // (getRegisteredNode の候補にこの語が入ったうえに、もう一度足していた。本家 5a9c4f6 では 1 回)
                            let final = Self.extendConstraintMatch(matched: state.matched, total: state.total, word: node.data.word, constraint: constraintBytes)
                            let condition = (!constraint.hasEOS && final.matched == constraintLength)
                                || (constraint.hasEOS && final.matched == constraintLength && final.total == constraintLength)
                            guard condition else {
                                continue
                            }
                        }
                        let newnode: RegisteredNode = node.getRegisteredNode(index, value: node.values[index], constraintMatched: state.matched, constraintTotal: state.total)
                        result.prevs.append(newnode)
                    }
                } else {
                    // nodeの繋がる次にあり得る全てのnextnodeに対して
                    for nextnode in nodes[nextIndex] {
                        // クラスの連続確率を計算する。
                        let ccValue: PValue = self.dicdataStore.getCCValue(node.data.rcid, nextnode.data.lcid)
                        let checksConstraint = nextnode.data.metadata.isDisjoint(with: Self.constraintBypass)
                        // nodeの持っている全てのprevnodeに対して
                        for (index, value) in node.values.enumerated() {
                            let newValue: PValue = ccValue + value
                            // 追加すべきindexを取得する (N_best に入らない組は、制約を照合しない)
                            let lastindex: Int = (nextnode.prevs.lastIndex(where: {$0.totalValue >= newValue}) ?? -1) + 1
                            if lastindex == N_best {
                                continue
                            }
                            // 制約を少なくとも満たしている必要がある
                            // common prefixが単語か制約のどちらかに一致している必要
                            // 制約 AB 単語 ABC (OK)
                            // 制約 AB 単語 A   (OK)
                            // 制約 AB 単語 AC  (NG)
                            // ただし、学習データやユーザ辞書由来の場合は素通しする
                            if checksConstraint {
                                let next = Self.extendConstraintMatch(matched: states[index].matched, total: states[index].total, word: nextnode.data.word, constraint: constraintBytes)
                                // 表記が制約で始まる (一致 == 制約の長さ) か、制約が表記で始まる (一致 == 表記の長さ)。EOS つきは表記が制約より短く、制約が表記で始まる
                                let condition = (!constraint.hasEOS && (next.matched == constraintLength || next.matched == next.total))
                                    || (constraint.hasEOS && next.total < constraintLength && next.matched == next.total)
                                guard condition else {
                                    continue
                                }
                            }
                            let newnode: RegisteredNode = node.getRegisteredNode(index, value: newValue, constraintMatched: states[index].matched, constraintTotal: states[index].total)
                            // カウントがオーバーしている場合は除去する
                            if nextnode.prevs.count >= N_best {
                                nextnode.prevs.removeLast()
                            }
                            // removeしてからinsertした方が速い (insertはO(N)なので)
                            nextnode.prevs.insert(newnode, at: lastindex)
                        }
                    }
                }
            }
        }
        return (result: result, nodes: nodes)
    }

}
