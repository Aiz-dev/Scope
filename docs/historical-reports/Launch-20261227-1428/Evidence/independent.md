> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# 独立検収　Scope 6.0 Build 36

2026年12月27日 JST　**隔離環境の技術検収は合格**　候補 4719ba634ad3c92f9c7bfc7e887da16a0c247fc80135be878bee3de9fae337d5

設計 mark_arch、実装 mark_code、独立検収 mark_verifier。統括が読取専用の検収担当から受けた結果を保存。検収担当はコードと証拠に書き込まず、通信・書き込みを拒否した実行環境でSwiftの独自試験と動画の復号を行った。

## 差し戻しと修正

1. e2ddbcc5 はiPhone初回録画の3,745msでロゴ上の6点が同時に出現した。表示準備前に時間を消費していた。描画更新を基準に改修。[再現](timing-r2-red.log)
2. 8d2f6fe5 は初回録画の3,488msで4点同時に出現し、既に約65％が描かれていた。描画ビューを最初から維持して、長い更新間隔を制限した。[再現](timing-r3-red.log)
3. b07ef197 はMacで1.05秒から2.001秒まで更新が途切れる入力で完成静止を飛ばした。両OSの時計と退場処理を統一。[再現](timing-r4-red.log) ／ [修正後](timing-r4-green.log)

## 再検収の根拠

- マニフェストと差分、各ビルドのソース68点、生成plistを独自照合。認証・ロック・形・色・その他の機能を保持。6.0と36を確認した。
- 実装から抽出した計算を通常・低減各40,001点、起動72状態、割り込み128条件、停止と非アクティブを含む40系列で検査。差し戻し時の停止条件で両OSとも95.703%から97.702%に進み、完成静止24更新、フェード24更新を経て退場した。実時間2.918秒、演出時間2.008秒。低速時に実時間が延びる。丸めで入力再開に最大1更新の差が出る場合がある。
- MacのAPNG全72枚のRGBAと間隔、旧完成像との一致、1.1秒停止と3段階のクリック、再ロックを検証。低減は136ms。iPhone初回231枚、再起動203枚、低減用ホスト68枚を復号。初回・再起動とも描画中の認証欄の露出なし。低減時は完成形を約143ms表示。タップ前後の撮影間隔は671msで、スキップで短縮した時間は特定していない。
- 両構成とも同名の221件すべて合格。失敗・スキップなし。[結果と個別記録](../RESULTS.md)

実機、実認証、正式署名、本人承認と通常版の更新は今回の合格範囲外。
