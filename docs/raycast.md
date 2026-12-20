# macOS の Raycast セットアップ

Raycast 本体は [nix-darwin の Homebrew 設定](../config/home-manager/darwin-homebrew.nix)で導入する。新しい Mac では [README の macOS 向け手順](../README.md#適用方法)を適用し、Raycast を起動する。

## 設定手順

1. Raycast を開き、`⌘,` で Settings を開く。
2. この手順書に記録した設定値を適用する。拡張機能は Raycast Store から入れ、コマンドのホットキーやエイリアスを設定する。
3. Google などの連携が必要な拡張機能は、新しい Mac で拡張機能を開いて認証する。

## 設定の記録

設定を変更するたびに、Settings の画面名、項目名、設定値を記録する。拡張機能については、Store 上の名前、対象コマンド、ホットキー、エイリアス、必要な連携先を記録する。設定値に秘密情報が必要な場合は、入力先と取得手順だけを記録する。

### ブラウザのブックマークを `b` → `Space` で検索する

1. Raycast Store で [Browser Bookmarks](https://www.raycast.com/raycast/browser-bookmarks) をインストールする。
2. Settings → Shortcuts で `Search Browser Bookmarks` を探し、Alias に `b` を設定する。[Raycast のエイリアス設定](https://manual.raycast.com/command-aliases-and-hotkeys)
3. Raycast の最初の検索画面で `b` → `Space` と順に押し、続けて検索語を入力する。検索結果から目的のブックマークを選び、`Enter` で開く。

既定のブラウザ以外も検索する場合は、ブックマーク検索画面で `⌘⇧S` を押し、`Select Browsers` で対象を有効にする。[Browser Bookmarks の設定](https://www.raycast.com/raycast/browser-bookmarks#configuration)

## エクスポートの扱い

Raycast の公式変更履歴によると、暗号化エクスポートには拡張機能の OAuth `TokenSet` が含まれる。Google 連携が Raycast の OAuth API を使って保存したアクセストークンや、発行されていればリフレッシュトークンも含まれ得る。[Raycast API 変更履歴](https://developers.raycast.com/misc/changelog#id-1.34.0-2022-05-04) · [OAuth API](https://developers.raycast.com/api-reference/oauth)

`.rayconfig` は個人用の暗号化バックアップとして扱い、dotfiles にはこの手順書を置く。エクスポートにはクリップボード履歴やノートなどのデータも含まれる。[Raycast のインポート・エクスポート](https://manual.raycast.com/import-export)
