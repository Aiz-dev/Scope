> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# 署名済みScope Labの再検収

対象は 4bc22b48。記録にパスワード、秘密鍵、Appleアカウント、端末識別子、通常の記録を含めない。起動の確認ではパスワードを入力しない。以降の認証検収には隔離版に限ったテスト情報を使用する。

```mermaid
flowchart TD
 A[候補のIDと署名を確認] --> B{対象の環境で利用可能か}
 B -->|未確認| C[端末サービスとLab専用署名を確認]
 C --> A
 B -->|はい| D[隔離版のみ起動]
 D --> E{キーチェーンを利用できるか}
 E -->|いいえ| F[エラー番号と版を記録し認証を維持]
 F --> A
 E -->|はい| G[初回設定と終了後の再ログイン]
 G --> H{手入力と保存と再読込が一致するか}
 H -->|不一致| I[修正して再署名]
 I --> A
 H -->|一致| J{隔離した両端末での手動同期を検収できたか}
 J -->|未確認| K[送受信を停止し隔離条件を確認]
 K --> J
 J -->|合格| L[独立検収とバックアップ復元条件を再照合]
```

専用Simulatorでは[認証と再ログイン](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-auth.md)まで合格。続きは下記3・4の操作検収。ログイン済みの「Scope Lab 検証用」を使い、再インストールや認証情報の共有は行わない。認証情報の入力中は撮影しない。

## 起動対象
- [Mac](Signed/macOS/ScopeLab.app)と[Simulator](Signed/Simulator/ScopeLab.app)は各専用のローカル署名版。[プロジェクト](Workspace/DevPost.xcodeproj)はDevPostスキームで生成物名がScopeLab。Bundle IDは local.devpost.notebook.sandbox20261226。通常版 local.devpost.notebook の実行・上書きはしない。
- 実機ではCoreDeviceが許可された環境で対象iPhoneを選択し、LabのIDに対応したApple Development署名と開発用プロファイルを確認する。本人のAppleアカウント設定、証明書の削除、端末設定は変更しない。対象が一致しない場合はインストールしない。
- アプリを開く前に[署名検査](Validation/check-app.py)を使用できる。第1引数に対象の .app、第2引数に macosx、iphonesimulator、iphoneos のいずれかを指定する。実機側は開発用署名、埋込プロファイル、Lab専用の権限を別途Xcodeでも照合する。現環境で試せたのはMacとSimulatorの検査のみ。

## 認証と実操作の合格条件
1. 専用の空のSimulatorとMac・実機で対象を区別し、画面下の「Scope Lab」を確認。通常版に登録した情報を使わない。記録のない状態で初回設定が可能であること。読めない場合は入力不可、再確認可能であること。記録を消さず、エラー番号と画面を保存して中断する。
2. 初回設定後にホームが開き、完全終了後の再起動では通常のログイン画面になること。再確認や他窓の設定変更でパスワードが残らず、二重登録されないこと。操作中のパスワードを撮影しない。
3. 架空の5件を用意し、開始で2/5、完了で3/5、取消で2/5になること。日課の日付変更、タブ遷移、メモの開閉、進捗の数字とバーを通常と「視差効果を減らす」の両条件で確認する。OSの読み上げ・大きな文字、標準幅と小画面も確認する。
4. Macでは物理キー、iPhoneではフリックで未確定文字を途中に挿入し、保存・閉じる・移動・再起動後に本文が欠落しないこと。報告は取消で0件、確認後の連打で報告・学習各1件、保存失敗後に選択が復元されること。実機とSimulatorの結果を別に保存する。

## 通信と移行の保留条件
現時点の[隔離設定](Workspace/App/LabEnvironment.swift)は送受信停止。フラグの単純な解除や通常版とのペアリングは行わない。実機間の試験には通常版へ向かない接続先の識別と、架空データだけの隔離が必要。Mac→iPhone、iPhone→Mac、再同期差分ゼロ、競合時の両側保持を確認する。将来の共有拡張の検収には、確認済み学習概要とタスクの担当・活動・予定だけが追加され、原文・下書き・未確認の候補が送信されないことを含める。
実機・通信・復元の未確認が残る間、通常版への移行判定は保留。一般公開、通常版の更新、実データの移行にはこの検収用プロジェクトを直接使わない。
