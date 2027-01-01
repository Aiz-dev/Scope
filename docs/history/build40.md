# Scope v6.0 · Build 40

2026-12-30 — FOLD背景の修正。機能・保存・同期・認証の仕様は変更していません。

- アプリアイコンの背景色を本体と共通の sRGB `#121314` に揃え、アプリ内ロゴを透明背景へ変更。
- 立体的なFOLDの形・色・質感、起動演出の時間、Reduce Motionを維持。影をロゴのアルファでマスクし、背景の色面をなくした。
- 開発時の検収：Debug・Releaseそれぞれ277件合格。macOS、iOS Simulator、iPhone向けビルド成功。隔離したMac GUI・iOS Simulatorで起動演出を検査。通常版の実ログインや実Wi-Fi同期はこの変更では未確認。
- 既知のBuild 39のキーボード操作に関する問題は今回の変更対象外（Issue #3）。
- 公開用ソースは個人の認証IDを一般名に置き換え、署名チーム・私的な実データ・バイナリ・バックアップを含めない。ホーム画面の画像はBuild 40のネイティブビューで架空のデータを表示し、Mac向けSwiftUI描画とiPhone Simulatorから取得した開発プレビュー。

[Macホーム画面](../screenshots/home-macos.png) · [iPhoneホーム画面](../screenshots/home-iphone.png)
