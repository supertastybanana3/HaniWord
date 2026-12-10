"""日本語の文の中に英字のまま出てくる語の回数を、日本語の Wikipedia の本文で数える (2026-12-04)。
英字の語 (2 字以上、大文字小文字はそのまま) のうち、すぐ左かすぐ右 (空白なし) が かな・漢字 の物だけを数える
(括弧の中の英語の言い換え「(英: car park)」や英文の引用は数えない)。
使い方: python count_latin_in_ja.py <out.json> <parquet>... [limit=記事の数]
出力: {"articles", "occurrences", "exact": {表記: 回数 (2 回以上)}}"""
import collections, json, re, sys
import pyarrow.parquet as pq

out_path = sys.argv[1]
paths = [a for a in sys.argv[2:] if not a.startswith("limit=")]
limit = next((int(a[6:]) for a in sys.argv[2:] if a.startswith("limit=")), None)
JA = "ぁ-ゖァ-ヺー一-鿿々"
PAT = re.compile(rf"(?<![A-Za-z0-9_\-'.])([A-Za-z]{{2,}})(?![A-Za-z0-9_\-'])")
JA_CHAR = re.compile(rf"[{JA}]")
exact = collections.Counter()
articles = occurrences = 0
done = False
for path in paths:
    for batch in pq.ParquetFile(path).iter_batches(batch_size=500, columns=["text"]):
        for text in batch.column(0).to_pylist():
            articles += 1
            for m in PAT.finditer(text):
                s, e = m.span(1)
                left = text[s - 1] if s > 0 else ""
                right = text[e] if e < len(text) else ""
                if (left and JA_CHAR.match(left)) or (right and JA_CHAR.match(right)):
                    exact[m.group(1)] += 1
                    occurrences += 1
            if limit and articles >= limit:
                done = True
                break
        if done:
            break
    if done:
        break
json.dump({"articles": articles, "occurrences": occurrences, "exact": {k: v for k, v in exact.most_common() if v >= 2}},
          open(out_path, "w", encoding="utf-8"), ensure_ascii=False)
print(f"articles {articles} occurrences {occurrences} distinct {len(exact)} kept {sum(1 for v in exact.values() if v >= 2)}")
