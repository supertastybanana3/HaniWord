"""azooKey の辞書に活用形 (未然・連用・音便・命令・仮定など) はあるのに、基本形が無い動詞・形容詞を探し、基本形と、ほかに足りない形を作る
(2026-11-28。割ら・割り・割っ・割ろ はあるが 割る (五段・ラ行 基本形) が無く、わるよね が 悪よね になった)。missing_forms.py (基本形だけあって
活用形が無い語) の逆の向き。手本の選び方・Mozc で残す決まり・値の式は missing_forms.py にそろえる:
  - 手本: 同じ品詞の並び (活用形を除いた品詞・活用型) の基本形の語のうち、形が 3 つ以上あって点数がいちばん高い語。手本の形の決まりも
    missing_forms.py と同じ (品詞の番号ごとにいちばん短い語尾の形は残し、長い語尾の形は語幹が同じ別の語の形なら外す)
  - 語幹: 辞書の各形を、手本の同じ品詞の番号の語尾で切って出す (割ら → 割 + ら)。語幹に漢字があること
  - 基本形の無い語 (同じ語幹・同じ品詞の並びの形が 2 つ以上あり、基本形の読み・表記の組が辞書のどこにも無い) に、手本にあって無い形を作る
  - Mozc の公開辞書に同じ読み・表記がある形だけ残す (基本形が Mozc に無い語は足さない)。辞書か core_forms.tsv に同じ読み・表記があれば作らない
  - 値: 語にある形でいちばん点数の高い形 p に手本の差 (手本の作る形 − 手本の p と同じ番号の形) を足し、1 低く、どれだけ高くても -10 まで
品詞の名前は IPADIC の left-id.def ($HANIWORD_BUILD/data_ext/ipadic/left-id.utf8.def。azooKey の品詞の番号はこの並び)。
missing_forms.py は azk_pos.tsv で引くが、ここでは基本形の番号を品詞の並びから引くので、番号が全部そろう left-id.def を使う
出力 <作業の置き場>/missing_bases.tsv: missing_forms.tsv と同じ列 (読み<TAB>表記<TAB>lcid<TAB>rcid<TAB>mid<TAB>点数<TAB>元の語 (基本形)<TAB>手本)
使い方: HANIWORD_BUILD=<作業場所> python3 missing_bases.py <作業の置き場 (azookey_dict.tsv のある所)> <core_forms.tsv (作らない形)>"""
import collections, glob, os, sys
from common import B, MOZC as M
work, core_p = sys.argv[1:3]


def hira(s): return "".join(chr(ord(c) - 0x60) if "ァ" <= c <= "ヶ" else c for c in s)
def kanji(s): return any("一" <= c <= "鿿" or c == "々" for c in s)
def is_hira(s): return all("ぁ" <= c <= "ゖ" for c in s)


label = {}
for l in open(os.path.join(B, "data_ext", "ipadic", "left-id.utf8.def"), encoding="utf-8"):
    i, name = l.rstrip("\n").split(" ", 1)
    label[int(i)] = (name.split(",") + ["*"] * 7)[:7]
def para(c):  # 活用形を除いた品詞の並び
    f = label.get(c, ["*"] * 7)
    return tuple(f[:5] + [f[6]])
def cform(c): return label.get(c, ["*"] * 7)[5]
def conj(c):
    f = label.get(c, ["*"] * 7)
    return f[0] in ("動詞", "形容詞") and f[4] != "*" and f[5] != "*"


mozc = set()
for p in sorted(glob.glob(f"{M}/dictionary0*.txt")):
    for l in open(p, encoding="utf-8"):
        x = l.rstrip("\n").split("\t")
        if len(x) >= 5: mozc.add((x[0], x[4]))
entries, have, noun_only = [], set(), set()   # 同じ読み・表記の項目が名詞だけなら、動詞・形容詞の形は作る (missing_forms.py と同じ)
for l in open(os.path.join(work, "azookey_dict.tsv"), encoding="utf-8"):
    ruby, word, lc, rc, mid, v = l.rstrip("\n").split("\t")
    entries.append((ruby, word, int(lc), int(rc), int(mid), float(v)))
    (noun_only if label.get(int(lc), [""])[0] == "名詞" else have).add((ruby, word))
for l in open(core_p, encoding="utf-8"):
    c = l.rstrip("\n").split("\t")
    if len(c) > 1 and not c[0].startswith("#"): have.add((c[1], c[0]))
noun_only -= have
forms_all = [e for e in entries if e[2] == e[3] and conj(e[2])]

# 1. 手本 (missing_forms.py と同じ選び方と形の決まり)
by_stem, by_exact, base_pairs = collections.defaultdict(list), collections.defaultdict(list), collections.defaultdict(set)
for e in forms_all:
    by_exact[(e[1], e[0])].append(e)
    if cform(e[2]) == "基本形": base_pairs[para(e[2])].add((e[0], e[1]))
    for k in range(1, len(e[1])):
        if len(e[0]) - (len(e[1]) - k) > 0: by_stem[(e[1][:k], e[0][:len(e[0]) - (len(e[1]) - k)])].append(e)
templates = collections.defaultdict(list)
for b in forms_all:
    if cform(b[2]) != "基本形" or len(b[1]) < 2 or len(b[0]) < 2 or hira(b[0][-1]) != b[1][-1] or not kanji(b[1][:-1]):
        continue
    ws, rs, P = b[1][:-1], b[0][:-1], para(b[2])
    fs = [e for e in by_stem.get((ws, rs), []) + by_exact.get((ws, rs), []) if e is not b and e[2] != b[2] and para(e[2]) == P
          and 0 <= len(e[1]) - len(ws) <= 2 and is_hira(e[1][len(ws):]) and hira(e[0][len(rs):]) == e[1][len(ws):]]
    shortest = {}
    for e in fs: shortest[e[2]] = min(shortest.get(e[2], 9), len(e[1]) - len(ws))
    def other_stem(e):
        return any((e[0][:len(e[0]) - (len(e[1]) - k)] + b[0][-1], e[1][:k] + b[1][-1]) in base_pairs[P] for k in range(len(ws) + 1, len(e[1]) + 1))
    fs = [e for e in fs if len(e[1]) - len(ws) == shortest[e[2]] or not other_stem(e)]
    templates[P].append((len(fs), b, fs))
best = {k: max([x for x in v if x[0] >= 3] or v, key=lambda x: x[1][5]) for k, v in templates.items()}
endings = collections.defaultdict(list)   # 品詞の番号 -> [(手本の語尾, 手本の形)]
for P, (n, t, tfs) in best.items():
    if n == 0: continue
    for f in [t] + tfs: endings[f[2]].append((f[1][len(t[1]) - 1:], f))

# 2. 辞書の形を語幹に切り、語ごとにまとめる
groups = collections.defaultdict(dict)   # (品詞の並び, 語幹, 読みの語幹) -> {品詞の番号: 形}
for e in forms_all:
    for end, tf in endings.get(e[2], []):
        if e[1].endswith(end) and hira(e[0]).endswith(end):
            ws, rs = (e[1][:-len(end)], e[0][:-len(end)]) if end else (e[1], e[0])
            if ws and rs and kanji(ws): groups[(para(e[2]), ws, rs)].setdefault(e[2], e)

# 3. 基本形の無い語に、手本にあって無い形を作る
out, words, skipped = [], [], 0
for (P, ws, rs), got in groups.items():
    if P not in best or best[P][0] == 0 or len(got) < 2: continue
    n, t, tfs = best[P]
    tws, trs = t[1][:-1], t[0][:-1]
    if (rs + t[0][len(trs):], ws + t[1][len(tws):]) in have: continue   # 基本形の読み・表記が辞書のどこかにある
    p = max(got.values(), key=lambda e: e[5])
    tp = next((f for end, f in endings[p[2]] if p[1].endswith(end)), None)
    if tp is None: continue
    made = []
    for f in [t] + tfs:
        word, ruby = ws + f[1][len(tws):], rs + f[0][len(trs):]
        if f[2] in got or (ruby, word) in have or (hira(ruby), word) not in mozc: continue   # f は動詞・形容詞の形なので、名詞だけの組には作る
        if (ruby, word) in noun_only and any("ァ" <= c <= "ヺ" for c in word): continue   # ただしカタカナまじりの表記には作らない (missing_forms.py と同じ)
        made.append((ruby, word, f[2], f[3], p[4], round(min(p[5] + (f[5] - tp[5]) - 1.0, -10.0), 3), ws + t[1][len(tws):], t[1]))
    if not any(m[2] == t[2] for m in made):
        skipped += 1; continue
    out += made; words.append(ws + t[1][len(tws):])
merged = {}
for o in out:
    if o[:4] not in merged or o[5] > merged[o[:4]][5]: merged[o[:4]] = o
out = sorted(merged.values())
with open(os.path.join(work, "missing_bases.tsv"), "w", encoding="utf-8") as fo:
    for o in out: fo.write("\t".join(map(str, o)) + "\n")
print("基本形の無い語", len(words), "足す形", len(out), "基本形が Mozc に無いので足さない語", skipped)
print("語:", "・".join(words))
