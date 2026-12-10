import Foundation

/// 2026-12-04: 変換の AI モデルは HaniWord が手を加えたもの (CC BY-SA 4.0、元は Miwa-Keita 氏の zenz-v3.2-small)。
/// インストールのとき install_user_files.ps1 (zenz_edit.ps1) が、取得した zenz-v3.2-small.gguf に書き換えの表 (zenz_edit.tsv) を当てた写しを
/// 同じ置き場に置く (元と写しの SHA-256 が表のとおりのときだけ。どこかで合わなければ写しを置かず、元のまま使う)。
/// 取得したモデルのファイルは替えない (インストーラーが、前の版や %APPDATA% のモデルを SHA-256 で照らして使い回す)
let downloadedZenzName = "zenz-v3.2-small.gguf"
let editedZenzName = "zenz-v3.2-small-hw.gguf"

/// 設定のモデルの名前 → 読むファイルの名前。設定が取得したモデルの名前 (初期値) で、写しがあれば写し。
/// 設定でほかのモデルを選んでいる人はそのまま。useEdited = false (開発用の AZK_ZENZ_EDITED=0) なら元のまま
func zenzModelFileName(configured: String, editedExists: (String) -> Bool, useEdited: Bool = true) -> String {
    guard useEdited, configured == downloadedZenzName, editedExists(editedZenzName) else { return configured }
    return editedZenzName
}

/// 置き場と設定の名前ごとに 1 度だけファイルを確かめる (getOptions は打鍵のたびに呼ばれる)
@MainActor var zenzModelURLMemo: (key: String, url: URL)? = nil

@MainActor func resolvedZenzURL(configured: String) -> URL {
    let key = execURL.path + "\t" + configured
    if let memo = zenzModelURLMemo, memo.key == key { return memo.url }
    let base = execURL
    let name = zenzModelFileName(configured: configured,
                                 editedExists: { FileManager.default.fileExists(atPath: base.appendingPathComponent($0).path) },
                                 useEdited: devEnvironment["AZK_ZENZ_EDITED"] != "0")
    let url = base.appendingPathComponent(name)
    zenzModelURLMemo = (key, url)
    debugWrite("zenz model: \(name)\n".data(using: .utf8)!)
    return url
}
