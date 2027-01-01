# Scope

A native macOS and iOS workspace for programming study, personal development, and agentic coding. Track tasks, learning progress, and development logs.

Scope はプログラミング学習・実践開発・Agentic Coding を整理するための個人向け開発ワークスペースです。

## Screenshots / 画面イメージ

Scope v6.0 · Build 40 の開発用プレビューです。MacのネイティブSwiftUI描画とiPhone Simulatorで、同じ架空タスクを表示しています。個人の学習・開発データは使用していません。

### macOS

<img src="docs/screenshots/home-macos.png" alt="Scope Mac版：今日の開発・学習目標とToDoのホーム画面" width="800">

### iPhone

<img src="docs/screenshots/home-iphone.png" alt="Scope iPhone版：架空の学習・開発タスクを表示したホーム画面" width="320">

## Public release

Scope is planned for a future public release on macOS and iOS. The project is currently in development, and the release date and distribution method have not yet been announced.

Scopeは将来的にmacOS・iOS向けアプリとして一般公開を予定しています。現在は開発中であり、公開時期・配布方法は未定です。

## Features

- 今日の作業、単発タスク、未完了作業の繰り越し
- JavaScript / TypeScript 体系学習、実践開発、復習の連携
- 学習記録（履修・理解度・自力実装・復習）と案件別進捗
- 開発報告の取り込み・確認・履歴、クイックメモ
- Mac / iPhone のローカル保存、手動の LAN 同期
- FOLD のロゴ、起動アニメーション、Reduce Motion 対応

## Development and verification history

[開発・品質検証の履歴](docs/history/README.md) では、初期試作から v6.0 Build 36 の FOLD＋LIGHT まで、各版での変更、差し戻し、再検収、実際の導入先を確認できます。

- **版別の検収**　[初期試作〜Build 30](docs/history/early.md) · [Scope Lab〜Build 36](docs/history/releases.md)
- **テスト**　[成功・失敗・スキップと再試行](docs/history/tests.md) · [全221件とソース](docs/history/test-cases.md)
- **不具合と修正**　[初期の台帳](docs/history/early-issues.md) · [Lab 以降の台帳](docs/history/issues.md) · [証拠の索引](docs/history/evidence.md)

- **追跡**　[遡及Issue台帳](docs/history/retrospective-issues.md) · [Build 37〜39の検収](docs/history/build37-39.md) · [Build 40の検収](docs/history/build40.md)

## Development

Current baseline: **v6.0 · Build 40** (2026-12-30; FOLD background correction). This repository is a public-safe source export, not a signed app distribution. The public export replaces the original personal login identifier with `Scope` and removes the developer's signing team. It does not contain anyone's private data, credentials, signing certificates or live device backups.

Open `DevPost.xcodeproj` in Xcode. Select the shared `DevPost` scheme and the appropriate target. Configure your own signing team, bundle identifier, and device when installing on a physical device. For the first login to a fresh installation of this export, enter ID `Scope` and choose your own password. Use a separate bundle identifier when testing alongside an existing install.

Core tests:

```sh
swift test
swift test -c release
```

For design, architecture and the recorded acceptance history, see [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and [docs/VERIFICATION.md](docs/VERIFICATION.md).

## Data and privacy

The source code, fixtures and public design documentation are separated from the user's device data. Password verifier records are stored by the device's Keychain; data files are local. The app lock does not itself guarantee that every stored file is encrypted. Do not commit personal data, exported memos, developer credentials, device identifiers, signed binaries or backup files.

## License

No license for third-party redistribution is granted by this README. The repository is source-visible; a separate licensing decision will be made by the author.

Detailed historical reports: [docs/historical-reports/](docs/historical-reports/). Public export tests: [docs/PUBLIC-EXPORT-TESTS.md](docs/PUBLIC-EXPORT-TESTS.md).
