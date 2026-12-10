"""配布物の辞書 (files/Dictionary と files/EmojiDictionary) が、そろっているかを確かめる。
サブモジュールが初期化されていない作業木から配布物を作ると、Dictionary が louds/charID.chid だけになっても put_tree は通ってしまう。
主辞書の louds・cb・p・mm.binary と絵文字の辞書の数と大きさが、下限 (今の辞書のおよそ半分) より少なければ問題として返す。
package.py が配布物を書く前に呼ぶ。単独でも使える: python3 dict_check.py <release/files>"""
import glob, os, sys

# 下限。今の主辞書 (azooKey_dictionary_storage b05798b) は .louds 160 個・louds の合計 21.1MB・cb 1,320 個・p 1,406 個・mm.binary 1.0MB、
# 絵文字の辞書は emoji_all_*.txt 4 つ (どれも 178KB 以上)
MIN_LOUDS_SETS = 80
MIN_LOUDS_BYTES = 10_000_000
MIN_CB_FILES = 600
MIN_P_FILES = 700
MIN_MM_BYTES = 500_000
MIN_EMOJI_ALL_BYTES = 100_000


def _files(folder):
    return [p for p in glob.glob(os.path.join(folder, "**", "*"), recursive=True) if os.path.isfile(p)]


def check(files_dir):
    problems = []
    d = os.path.join(files_dir, "Dictionary")
    louds = os.path.join(d, "louds")
    sets = glob.glob(os.path.join(louds, "*.louds"))
    louds_bytes = sum(os.path.getsize(p) for p in _files(louds)) if os.path.isdir(louds) else 0
    if len(sets) < MIN_LOUDS_SETS:
        problems.append(f"Dictionary/louds: {len(sets)} .louds files (expected at least {MIN_LOUDS_SETS})")
    if louds_bytes < MIN_LOUDS_BYTES:
        problems.append(f"Dictionary/louds: {louds_bytes:,} bytes (expected at least {MIN_LOUDS_BYTES:,})")
    for sub, least in (("cb", MIN_CB_FILES), ("p", MIN_P_FILES)):
        n = len(_files(os.path.join(d, sub))) if os.path.isdir(os.path.join(d, sub)) else 0
        if n < least:
            problems.append(f"Dictionary/{sub}: {n} files (expected at least {least})")
    mm = os.path.join(d, "mm.binary")
    mm_bytes = os.path.getsize(mm) if os.path.isfile(mm) else 0
    if mm_bytes < MIN_MM_BYTES:
        problems.append(f"Dictionary/mm.binary: {mm_bytes:,} bytes (expected at least {MIN_MM_BYTES:,})")
    emoji = glob.glob(os.path.join(files_dir, "EmojiDictionary", "emoji_all_*.txt"))
    if not emoji or max(os.path.getsize(p) for p in emoji) < MIN_EMOJI_ALL_BYTES:
        problems.append(f"EmojiDictionary: no emoji_all_*.txt of at least {MIN_EMOJI_ALL_BYTES:,} bytes ({len(emoji)} found)")
    return problems


if __name__ == "__main__":
    found = check(sys.argv[1])
    for p in found:
        print(p)
    print("dictionary ok" if not found else f"{len(found)} dictionary problems")
    sys.exit(1 if found else 0)
