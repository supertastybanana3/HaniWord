"""count_latin_in_ja.py の出力から、IME 本体が読む表 (crates/client/src/engine/latin_ja_counts.txt) を作る (2026-12-04)。
使い方: python make_table.py <full.json> <英単語の表の置き場 (english_words_scowl.txt などがある所)> <latin_ja_counts.txt> [all]
  回数は大文字小文字をまとめた小文字の語ごと。入れるのは、表の英単語 (4 字以上) とその 1 字短い形 (3 字以上) がどちらも表の英単語で、
  終わりの字が子音 (n・y を除く) の組の 2 語だけ (IME 本体の extension_score が引く分)。all を付けると、表の語に限らず全部の語を書く (大きさを見るため)"""
import collections, json, sys
from pathlib import Path

src, words_dir, dst = sys.argv[1], Path(sys.argv[2]), sys.argv[3]
c = json.load(open(src, encoding="utf-8"))
counts = collections.Counter()
for form, n in c["exact"].items():
    counts[form.lower()] += n
lexicon = set()
for name in ["english_words_scowl.txt", "english_terms.txt", "english_romaji_priority.txt", "english_case.txt", "english_brands.txt",
             "english_products.txt", "english_boundary_words.txt", "english_words_context.txt"]:
    p = words_dir / name
    if not p.exists():
        continue
    for line in p.read_text(encoding="utf-8").splitlines():
        w = line.strip().lstrip("~^").replace(" ", "") if name == "english_products.txt" else line.strip().lstrip("~^")
        if w and not w.startswith("#") and w.isascii() and w.isalpha():
            lexicon.add(w.lower())
if "all" in sys.argv[4:]:
    keep = set(counts)
else:
    keep = set()
    for w in lexicon:
        if len(w) >= 4 and w[-1] not in "aeiouny" and w[:-1] in lexicon:
            keep.update((w, w[:-1]))
rows = sorted((w, counts[w]) for w in keep if counts[w] > 0)
with open(dst, "w", encoding="utf-8", newline="\n") as f:
    f.write("# HaniWord: 日本語の文の中に英字のまま出てくる語の回数 (大文字小文字をまとめた小文字の語ごと)。1 字伸ばすと別の英単語になる所 (car + p) で、伸ばさない形と比べるのに使う\n")
    f.write("# 出典: 日本語版ウィキペディアの本文 (wikimedia/wikipedia 20231101.ja、CC BY-SA 4.0) で、すぐ左か右が かな・漢字 の英字の語を数えたもの (tools/latin_ja)。回数だけで本文は含まない\n")
    f.write(f"# 数えた所 {c['occurrences']}・記事 {c['articles']}。表記ごとに 2 回以上の物をまとめた。表の英単語とその 1 字短い形の組の語だけ\n")
    for w, n in rows:
        f.write(f"{w}\t{n}\n")
print(f"語 {len(rows)} (組の語 {len(keep)}・回数の無い語 {len(keep) - len(rows)})・表の語 {len(lexicon)}・大きさ {Path(dst).stat().st_size:,} バイト")
