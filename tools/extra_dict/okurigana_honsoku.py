"""送り仮名の付け方 (昭和 48 年内閣告示、平成 22 年一部改正) で送り仮名を付ける形が本則の単独の語 (漢字 1 字＋送り仮名の名詞) と、
同じ読みで送り仮名を省いた形 (許容の形。漢字 1 字だけ) の組を、変換サーバーが読む表 okurigana_honsoku.tsv (読み<TAB>許容の形<TAB>本則の形) に書く。
変換サーバーは、辞書だけの変換で許容の形が選ばれたとき、同じ読み・同じ品詞の本則の形が辞書にあれば本則の形にする (server-swift の okurigana.swift)。
  - 対象: 名詞 (品詞の番号 1285、名詞・一般) で、辞書の値が本則の形より許容の形のほうが高い組 (辞書だけの変換で許容の形が選ばれる組)
      通則 4 の本則: 漢字 X の常用漢字表の訓 語幹-送り仮名 (動詞・形容詞) から転じた名詞 (連用形、形容詞＋さ・み・げ・く) が、読み＝語幹＋送り仮名の部分、表記＝X＋送り仮名の部分
      通則 3 の例外 (1): 告示に挙がった 18 語 (辺り・哀れ・勢い …)
  - 除く: 通則 4 の例外 (送り仮名を付けない 28 語: 謡 虞 趣 氷 印 頂 帯 畳 卸 煙 恋 志 次 隣 富 恥 話 光 舞 折 係 掛 組 肥 並 巻 割)、
      漢字 2 字以上の語 (通則 6・7。受付・取扱 のように慣用で付けない語が多い)、常用漢字表に無い字・訓
使い方: python3 okurigana_honsoku.py <辞書の書き出し azookey_dict.tsv> <常用漢字表の訓の表> <出力 okurigana_honsoku.tsv>
  azookey_dict.tsv は dump_azookey_dict.py の出力 (読みはカタカナ)。常用漢字表の訓の表は、R で始まる行 (R<TAB>字<TAB>語幹<TAB>送り仮名) を読む
  (常用漢字表 (平成 22 年内閣告示) の訓を、送り仮名の所で分けたもの)"""
import collections, re, sys

dump, kanji_info, out = sys.argv[1:4]
NOUN = 1285
I_ROW = dict(zip('うくぐすつぬぶむる', 'いきぎしちにびみり'))
E_I = set('えけげせぜてでねへべぺめれいきぎしじちぢにひびぴみり')
EXC4 = set('謡虞趣氷印頂帯畳卸煙恋志次隣富恥話光舞折係掛組肥並巻割')
RULE3 = set('辺り 哀れ 勢い 幾ら 後ろ 傍ら 幸い 幸せ 全て 互い 便り 半ば 情け 斜め 独り 誉れ 自ら 災い'.split())


def k2h(s):
    return ''.join(chr(ord(c) - 0x60) if 'ァ' <= c <= 'ヶ' else c for c in s)


def noun_tails(okuri):
    """訓の送り仮名から、通則 4 の名詞の送り仮名を返す"""
    res = set()
    if okuri.endswith('る') and len(okuri) >= 2 and okuri[-2] in E_I:
        res.add(okuri[:-1])                                  # 一段: 延べる → 延べ
    if okuri[-1] in I_ROW:
        res.add(okuri[:-1] + I_ROW[okuri[-1]])               # 五段: 終わる → 終わり
    if okuri.endswith('い'):
        res |= {okuri[:-1] + x for x in ('さ', 'み', 'げ', 'く')}  # 形容詞: 重い → 重み・近い → 近く
    return res


kun = collections.defaultdict(set)
for line in open(kanji_info, encoding='utf-8'):
    c = line.rstrip('\n').split('\t')
    if c[0] == 'R' and len(c) >= 4 and c[3]:
        kun[c[1]].add((c[2], c[3]))

vals = collections.defaultdict(lambda: collections.defaultdict(list))  # 読み → 表記 → [(品詞, 値)]
for line in open(dump, encoding='utf-8'):
    r, w, l, rc, m, v = line.rstrip('\n').split('\t')
    vals[k2h(r)][w].append((int(l), float(v)))

rows = []
for reading, words in vals.items():
    for x, ex in words.items():
        if len(x) != 1 or not re.match(r'[一-鿿]', x) or x in EXC4:
            continue
        vx_noun = max((v for l, v in ex if l == NOUN), default=None)
        if vx_noun is None:
            continue
        for k in (1, 2, 3):
            if len(reading) <= k:
                break
            tail, y = reading[-k:], x + reading[-k:]
            vy_noun = max((v for l, v in words.get(y, []) if l == NOUN), default=None)
            if vy_noun is None or vx_noun <= vy_noun:
                continue
            why = '通則3 例外' if y in RULE3 else next((f'通則4 {s}-{o}' for s, o in sorted(kun[x]) if s == reading[:-k] and tail in noun_tails(o)), '')
            if not why:
                continue
            rows.append((reading, x, y))

HEADER = '# 送り仮名の付け方 (昭和 48 年内閣告示) の本則の形と、送り仮名を省いた形 (許容) の組。1 行 = 読み<TAB>許容の形<TAB>本則の形。\n# 辞書だけの変換 (打っている途中の仮表示・AI を切った設定) で許容の形が選ばれたとき、同じ読み・同じ品詞の本則の形が辞書にあれば本則の形にする (変換サーバーの okurigana.swift)。\n# 辞書の値・熟語・AI ありの変換・候補の一覧の順は変えない。\n# 組は tools/extra_dict/okurigana_honsoku.py が azooKey の辞書と常用漢字表の訓から作る: 漢字 1 字の名詞 (許容) と、その字＋読みの終わりのかなの名詞 (本則) が同じ読みで辞書にあり、\n# 本則の形の値のほうが低い組。本則の形は、通則 3 の例外 (辺り など) と、通則 4 (活用のある語から転じた名詞は、もとの語の送り仮名の付け方によって送る) による。通則 4 の例外の字 (話・光 など) は除く。\n'
with open(out, 'w', encoding='utf-8') as f:
    f.write(HEADER)
    for r in sorted(set(rows)):
        f.write('\t'.join(r) + '\n')
print(len(set(rows)), 'rows')
