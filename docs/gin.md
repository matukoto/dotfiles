# Gin の設定と操作

Gin（`lambdalisue/vim-gin`）は、エディタ内で Git の状態、履歴、ブランチを確認し、ステージやコミットを操作するプラグイン。Neovim では `<C-g>s` で上段に変更ファイル一覧、下段に選択中のファイルのプレビューを開く。Vim のキーマップと表示先は [Vim の設定](#vim-の設定) を参照。

## Neovim の起動とキーマップ

`lazy.nvim` は `VeryLazy` イベント、登録済みのキー、または `:Gin`、`:GinStatus`、`:GinLog`、`:GinBranch`、`:GinDiff`、`:GinPatch` の実行で Gin を読み込む。実行基盤の `denops.vim` は起動時に読み込み、Deno から `git` と `delta` の実行を許可する。`lazy-lock.json` の Gin 固定先は `3d53775cb96f9be124486ec9ed38861b6fdaa802`。 [Gin の設定](../config/nvim/lua/plugins/gin.lua) · [Denops の設定](../config/nvim/lua/plugins/denops.lua) · [ロックファイル](../config/nvim/lazy-lock.json)

| ノーマルモードのキー | コマンド | 動作 |
| --- | --- | --- |
| `<C-g>s` | `:GinFloat GinStatus` | 変更ファイル一覧とプレビューを開く |
| `<C-g>l` | `:GinFloat GinLog` | コミット履歴をフローティングウィンドウで開く |
| `<C-g>b` | `:GinFloat GinBranch --all` | ローカルとリモート追跡ブランチをフローティングウィンドウで開く |
| `<C-g>a` | `:Gin add --all` | 追加・変更・削除をまとめてステージする |
| `<C-g>c` | `:Gin commit --quiet` | ステージ済みの変更をコミットする |
| `<C-g>p` | `:Gin push --quiet` | Git の設定に従って push する |
| `<C-g>P` | `:GinPatch ++no-head %` | 現在のファイルの index と作業ツリーを縦分割で比較する |

Snacks ダッシュボードの `s` も `:GinFloat GinStatus` を実行する。差分コマンドは `:GinDiff` で直接呼び出せる。コマンドラインでは `GIn` と `GIN` が `Gin` に展開され、`gsc` は Gin の読み込み後に `Gin switch -c` に展開される。 [ダッシュボードの設定](../config/nvim/lua/plugins/snacks.lua) · [Gin の設定](../config/nvim/lua/plugins/gin.lua)

`:GinFloat` は画面の幅と高さの約 85% を使う角丸のウィンドウを中央に作り、その中で指定のコマンドを実行する。Gin の既定の `edit` で結果をそのウィンドウに表示し、元の編集ウィンドウを記録する。通常ウィンドウで一覧を開く場合は `:GinStatus` を直接使える。`GinFloat` は空のバッファからコマンドを実行するため、リポジトリの自動検出には現在の作業ディレクトリが使われる。対象を指定する場合は `:GinFloat GinStatus ++worktree=/path/to/repo` を使う。 [Gin の設定](../config/nvim/lua/plugins/gin.lua)

## Neovim の変更ファイル一覧とプレビュー

フローティング表示の `GinStatus` では、上段にファイル一覧を表示し、下段に変更前（`Before`）と変更後（`After`）を左右に並べる。枠を除いた高さの配分は一覧とプレビューでおよそ 3 対 7。初回表示時と、カーソル移動・ウィンドウへの表示・一覧テキストの変更から 120 ms 後にプレビューを更新する。連続したイベントは最後の選択にまとめ、更新後のフォーカスは一覧に戻る。画面サイズが変わると両段を再配置する。 [プレビューの実装](../config/nvim/lua/config/gin_preview.lua)

| 一覧での操作 | 動作 |
| --- | --- |
| `p` | 自動判定でプレビューを更新する。ステージ済みの変更があればその差分を優先し、それ以外は未ステージの差分を表示する |
| `gS` / `gU` | ステージ済み / 未ステージの差分を表示する。次の自動更新では自動判定に戻る |
| `Ctrl-d` / `Ctrl-u` | 一覧にフォーカスしたままプレビューを半画面ずつ下 / 上にスクロールする |
| `Tab` / `Shift-Tab` | 変更後 / 変更前のペインにフォーカスを移す。プレビューが 1 ペインのときはそのペインに移す |
| `Enter` | 選択ファイルを元の編集ウィンドウで開き、フローティング表示を閉じる。元のウィンドウを使えない場合は現在のタブ内の通常ウィンドウを使う。通常表示の `GinStatus` では、そのウィンドウでファイルを開く |
| `<<` / `>>` | Gin 標準のキーで、選択対象をステージ / アンステージする |
| `?` | Gin 標準の操作一覧を表示する |
| `co` | `Gin checkout -- <ファイル>` を実行し、作業ツリーの変更を index の内容で上書きする |

`co` はその行の先頭にある大文字の状態コードに続く最初の空白区切りの語をファイル名として使う。空白を含むパスや引用符付きのパスを正しく扱えない場合があり、行が条件に合わない場合は `No file found on the current line` と表示する。 [Gin の設定](../config/nvim/lua/plugins/gin.lua)

- `??` の未追跡ファイルでは `p`、`gS`、`gU` のいずれも実ファイルのバッファを開き、通常の行番号を表示する。ヘッダーなどではファイル選択を促すメッセージを表示する。
- 各ペインにはソース行番号を表示する。片側だけにある行の位置には空行を置く。左右の縦スクロールは連動し、フォーカスしたペインでは通常の移動キーやマウスホイールでスクロールできる。
- テキスト差分のペインでは `Tab` で一覧へ戻り、`Shift-Tab` で反対側へ移る。`Enter` は選択した行の変更前または変更後の内容を編集ウィンドウで開く。
- バイナリ変更など、テキストの差分行がない場合は Git の出力を 1 ペインに表示する。
- 差分側の `q`、または下段の `<C-w>c` でプレビューを閉じると、一覧が元のサイズに戻る。次に一覧でカーソルを移動すると下段が再表示される。一覧を閉じると下段も閉じる。
- 通常ウィンドウの `:GinStatus` でプレビューのキーを押すと、`GinFloat` で開くよう案内が表示される。 [プレビューの実装](../config/nvim/lua/config/gin_preview.lua)

## 共通のバッファ操作と表示設定

- `GinLog` ではカーソル行を強調表示する。`Enter` で選択したコミットの詳細を元の編集ウィンドウに開く。ログがフローティング表示の場合は、詳細にフォーカスしてから、同じタブで開いていた `GinFloat` の画面と差分プレビューを閉じる。`if` と `ir` はそれぞれ Gin の即時 fixup と即時 reword を実行する。
- `GinPatch` の `ginedit://` バッファでは、`dp` が現在の差分を比較先へ反映し、`do` が比較先の差分を取り込む。
- `gin_proxy_apply_without_confirm = 1` により、Gin のプロキシエディタを `:quit` で閉じる際の変更適用確認を省略する。`GinComponentPost` ではタブラインを再描画する。 [Neovim の Gin 設定](../config/nvim/lua/plugins/gin.lua) · [Vim の設定](../config/vim/vimrc)

Neovim で `delta` が実行可能なら、`GinDiff` に `delta --diff-highlight --no-gitconfig --color-only` を適用する。左右のプレビューは Gin の差分を使い、Neovim の `DiffDelete` と `DiffAdd` で変更行を色付けする。Gin の URI バッファは非同期更新のために保持し、bufferline では `^gin[%w-]*://` に一致するものを非表示にする。プレビュー表示用の一時バッファは非表示になった時点で破棄する。 [Gin の設定](../config/nvim/lua/plugins/gin.lua) · [bufferline の設定](../config/nvim/lua/plugins/bufferline.lua) · [フローティングプレビューの設計記録](adr/0001-neovim-gin-floating-preview.md)

## Vim の設定

Vim では `vim-jetpack` で `vim-gin` と `denops.vim` を登録する。`<C-g>a`、`<C-g>c`、`<C-g>p` と、一覧の `co`、履歴の `if`・`ir` は同じ操作を割り当てている。Vim の履歴で `Enter` を押すと詳細を縦分割で開く。Vim の `co` は抽出したパスをエスケープせずにコマンドへ渡す。 [Vim の設定](../config/vim/vimrc)

| ノーマルモードのキー | コマンド | 表示先 |
| --- | --- | --- |
| `<C-g>s` | `:GinStatus` | 現在のウィンドウに変更ファイル一覧を開く |
| `<C-g>l` | `:GinLog ++opener=tabnew` | 新しいタブにコミット履歴を開く |
| `<C-g>b` | `:GinBranch --all` | 現在のウィンドウにブランチ一覧を開く |
| `<C-g>d` | `:GinDiff` | 現在のウィンドウに差分を開く |
| `<C-g>P` | `:GinPatch ++opener=tabnew ++no-head %` | 新しいタブで現在のファイルの index と作業ツリーを比較する |

Vim 側の `vimrc` には `nvim-gin-preview` の登録もある。このプラグインのプレビューは Neovim の Lua API を使うため、Vim での `GinStatus` は通常の一覧表示となる。`delta` が実行可能なら、Vim は `delta --diff-highlight --keep-plus-minus-markers` を差分処理に使う。 [Vim の設定](../config/vim/vimrc)
