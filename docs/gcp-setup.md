# GCEインスタンス作成設定

GCEコンソールでe2-microインスタンスを作成する際の設定一覧です。

## Always Free 無料枠の条件（2026年12月26日現在）

出典: [Always Free枠の詳細](https://docs.cloud.google.com/free/docs/free-cloud-features?hl=ja#compute)

- e2-micro 1台（月の合計時間まで。複数台の合算で計算）
- 対象リージョン: `us-west1`（Oregon）、`us-central1`（Iowa）、`us-east1`（South Carolina）
- 標準永続ディスク 30GBまで
- アウトバウンド通信 1GB/月まで（北米→全リージョン、中国・オーストラリアを除く）。スタンダード ティアは別枠で200GiB/月まで無料
- **外部IPv4アドレスは無料枠に含まれない**（下記）

> **注意**: 90日の無料トライアル終了後に有料アカウントへのアップグレードが必要。しないとアカウントごと削除される。アップグレード後も無料枠は使える。

> **外部IPv4アドレスの料金**: [料金表](https://cloud.google.com/vpc/network-pricing)では、VMで使用中の外部IPv4アドレスは $0.005/時間で、無料なのは月1時間のみ（エフェメラルも対象）。1か月つけっぱなしだと**約$3.65**になる。e2-microを例外とする記載は見当たらない。作成画面の月間予測にも表示されないため、請求レポートの `External IP` の項目で確認すること。

---

## マシンの構成

| 項目 | 設定値 | 備考 |
|---|---|---|
| 名前 | `vaultwarden`（任意） | |
| リージョン | `us-west1`（Oregon） | Always Free対象。日本から最も近い無料枠リージョン |
| ゾーン | `us-west1-b` | どのゾーンでも可 |
| マシンタイプ | `e2-micro`（共有コア） | Always Free対象。実質1台専用 |

---

## OSとストレージ

| 項目 | 設定値 | 備考 |
|---|---|---|
| OS | Debian GNU/Linux 12 (bookworm) **x86/64** | arm64は不可。Debian 13はまだ不安定 |
| ディスク種類 | 標準永続ディスク | バランス永続ディスクは有料 |
| サイズ | 10 GB | 後から増やせる（減らせない）。30GBまで無料だが10GBで十分 |

---

## データの保護

| 項目 | 設定値 | 備考 |
|---|---|---|
| バックアップ | **バックアップなし** | GCSへ独自バックアップスクリプトを使用。GCEのバックアップ機能は有料 |
| レプリケーション | すべてチェックなし | |

---

## セキュリティ（IDとAPIへのアクセス）

| 項目 | 設定値 | 備考 |
|---|---|---|
| アクセススコープ | **APIごとにアクセス権を設定** | |
| ストレージ | **読み書き** | GCSバックアップ用。**インスタンス停止中のみ変更可** |
| その他のAPI | デフォルト（変更しない） | |
| Ops エージェント | **チェックなし** | 不要。Loggingコスト発生を防ぐ |
| Shielded VM | デフォルトのまま | |

---

## ネットワーキング

| 項目 | 設定値 | 備考 |
|---|---|---|
| HTTPトラフィックを許可 | チェックなし | Tailscale経由のみのため不要 |
| HTTPSトラフィックを許可 | チェックなし | 同上 |
| IPスタックタイプ | IPv4（シングルスタック） | |
| 外部IPv4アドレス | エフェメラル | Tailscaleが外部IPを自動追跡するため固定不要。料金は約$3.65/月（無料枠の対象外） |
| ネットワークサービスティア | スタンダード | スタンダードは200GiB/月、プレミアムは1GB/月まで無料。今回の用途では月数MBのため、どちらでも通信料は$0 |

> `scripts/check-bandwidth.sh` の警告は、プレミアム ティアの1GB/月を基準にしている。スタンダード ティアなら、`.env` の `BANDWIDTH_THRESHOLD_MB` を増やしてよい。

---

## 詳細

| 項目 | 設定値 | 備考 |
|---|---|---|
| 削除からの保護 | **有効** | 誤削除防止 |

---

---

# GCS（Cloud Storage）設定

## Always Free 無料枠の条件（2026年3月20日現在）

出典: [Always Free枠の詳細](https://cloud.google.com/free/docs/free-cloud-features?hl=ja#storage)

- ストレージ: **5 GB / 月**（**Standard クラスのみ**・対象リージョンのみ）
- 書き込み操作（Class A）: **5,000回 / 月**
- 読み込み操作（Class B）: **50,000回 / 月**
- 対象リージョン: `us-east1`（South Carolina）、`us-west1`（Oregon）、`us-central1`（Iowa）

> **注意**: Nearline / Coldline / Archive は無料枠対象外（1バイトから課金）。バケットのストレージクラスは **Standard** にすること。
> `asia-northeast1`（東京）も無料枠対象外。GCEと同じリージョン（`us-west1` 等）にバケットを作成することで無料枠が適用される。

### Vaultwardenバックアップでの実際のコスト

Vaultwardenのデータは数MB〜数十MB程度のため、毎日バックアップしても無料枠（5GB）に収まる。バケットを `us-west1` に作成すれば実質 **$0**。

---

## バケットの作成

1. [console.cloud.google.com](https://console.cloud.google.com) → **Cloud Storage** → **バケット** → **「バケットを作成」**
2. 設定：

| 項目 | 設定値 | 備考 |
|---|---|---|
| リージョン | `us-west1`（Oregon） | Always Free対象。GCEと同じリージョン |
| ストレージクラス | Standard | |
| アクセス制御 | 均一（Uniform） | |

3. バケット名（例: `vaultwarden-backup-yourname`）をメモしておく → 後で `.env` の `GCS_BUCKET` に設定する（`gs://` なし）

---

## 参考

- [GCE料金](https://cloud.google.com/products/compute/pricing?hl=ja)
- [Always Free枠の詳細](https://docs.cloud.google.com/free/docs/free-cloud-features?hl=ja#compute)
- [GCS料金](https://cloud.google.com/storage/pricing?hl=ja#cloud-storage-always-free)
- [ネットワークサービスティア料金](https://cloud.google.com/network-tiers/pricing?hl=ja)
- [エグレス料金](https://cloud.google.com/vpc/network-pricing?hl=ja#internet_egress)
- [リージョン・ゾーン一覧](https://docs.cloud.google.com/compute/docs/regions-zones?hl=ja)
- [GCPの無料枠でVMインスタンスを作成](https://qiita.com/ynack/items/03c6af3bb5c04e6ffb56)
