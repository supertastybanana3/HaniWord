"""成句・四字熟語の表 (idiom_words.txt) を作る (2026-11-27)。変換サーバーが使う (一式の DLL の横に置く。開発用のビルドの AZK_ZENZ_IDIOM_KEEP=0 で使わない):
Zenzai の確かめで、下書きの語がこの表の語で、zenz が別の字を好んでも、同じ読みでその字に合う本体の辞書の語が無ければ、下書きの語を残す。
表に入れるもの (どれも表記に漢字が 3 字以上のものだけ):
  - JMdict (EDRDG、CC BY-SA 4.0。https://www.edrdg.org/edrdg/licence.html) の表現 (pos が exp)・慣用句 (misc が id)・四字熟語 (misc が yoji) の、表記と読みの組
    (読みの制限 re_restr を守り、かなだけの読み re_nokanji は除く)
  - オフにできない追加辞書の成句 (extra_dictionaries/core_phrases.tsv。JMdict の表現・慣用句から作ったもの。活用形も入っている) の表記と読み
出力: 1 行 = 読み (カタカナ)<TAB>表記。# で始まる行は説明
使い方: python3 make_idiom_words.py <JMdict_e.gz> <core_phrases.tsv> <出力 idiom_words.txt> [<azookey_dict.tsv>]
  azookey_dict.tsv (dump_azookey_dict.py の出力) を渡すと、JMdict の組のうち azooKey の辞書にある数・四字熟語の数を標準エラーに出す (表の中身は変えない)"""
import gzip, re, sys
from collections import Counter

src, phrases, out = sys.argv[1:4]
azk = sys.argv[4] if len(sys.argv) > 4 else None


def kata(s):
    return "".join(chr(ord(c) + 0x60) if "ぁ" <= c <= "ゖ" else c for c in s)


def kanji_count(s):
    return sum(1 for c in s if 0x4E00 <= ord(c) <= 0x9FFF or 0x3400 <= ord(c) <= 0x4DBF or c in "々〆ヶ")


xml = gzip.open(src, "rt", encoding="utf-8").read()
pairs, kinds = {}, Counter()
for e in re.findall(r"<entry>(.*?)</entry>", xml, re.S):
    pos = set(re.findall(r"<pos>&([^;]+);</pos>", e))
    misc = set(re.findall(r"<misc>&([^;]+);</misc>", e))
    kind = "yoji" if "yoji" in misc else "id" if "id" in misc else "exp" if "exp" in pos else None
    if kind is None:
        continue
    kebs = re.findall(r"<keb>([^<]+)</keb>", e)
    for r_ele in re.findall(r"<r_ele>(.*?)</r_ele>", e, re.S):
        if "<re_nokanji/>" in r_ele:
            continue
        reb = re.search(r"<reb>([^<]+)</reb>", r_ele).group(1)
        restr = re.findall(r"<re_restr>([^<]+)</re_restr>", r_ele)
        for k in kebs:
            if (not restr or k in restr) and kanji_count(k) >= 3:
                key = (kata(reb), k)
                if key not in pairs:
                    pairs[key] = kind
                    kinds[kind] += 1
n_phrase = 0
for line in open(phrases, encoding="utf-8"):
    if line.startswith("#") or not line.strip():
        continue
    c = line.rstrip("\n").split("\t")
    if len(c) >= 2 and kanji_count(c[0]) >= 3 and (kata(c[1]), c[0]) not in pairs:
        pairs[(kata(c[1]), c[0])] = "core_phrases"
        n_phrase += 1
with open(out, "w", encoding="utf-8", newline="\n") as f:
    f.write("# 成句・四字熟語の表 (読み<TAB>表記)。tools/extra_dict/make_idiom_words.py で作る。JMdict (EDRDG、CC BY-SA 4.0) の表現・慣用句・四字熟語と、"
            "core_phrases.tsv の成句のうち、表記に漢字が 3 字以上のもの\n")
    for (reb, k) in sorted(pairs):
        f.write(f"{reb}\t{k}\n")
print(f"JMdict: yoji {kinds['yoji']}・id {kinds['id']}・exp {kinds['exp']}、core_phrases から足した {n_phrase}、合わせて {len(pairs)}", file=sys.stderr)
if azk:
    have = set()
    yoji_value = set()
    for l in open(azk, encoding="utf-8"):
        p = l.rstrip("\n").split("\t")
        if len(p) >= 2:
            have.add((p[0], p[1]))
            if len(p) >= 6 and p[5] == "-15.612" and len(p[1]) == 4 and kanji_count(p[1]) == 4:
                yoji_value.add((p[0], p[1]))
    inside = Counter(v for kk, v in pairs.items() if kk in have)
    print(f"azooKey の辞書にある組: {dict(inside)}", file=sys.stderr)
    yoji = {kk for kk, v in pairs.items() if v == "yoji"}
    print(f"参考: azooKey の辞書の「漢字 4 字・値 −15.612」の組 {len(yoji_value)}、うち JMdict の yoji と重なる {len(yoji_value & yoji)}", file=sys.stderr)
