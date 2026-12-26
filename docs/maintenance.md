# メンテナンス

## Vaultwarden のアップデート

```bash
docker compose pull vaultwarden
docker compose up -d vaultwarden
```

アップデート後は `docker compose ps` でコンテナが正常に起動していることを確認してください。
`docker-compose.yml` の image タグも新しいバージョンに更新してください。

---

## バックアップ

### GCSへの自動バックアップ（推奨）

crontab に以下を追加することで毎日午前3時に自動実行されます（`YOUR_USER` は実際のユーザー名に置き換える）:

```
0 3 * * * /home/YOUR_USER/vaultwarden-selfhost/scripts/backup-to-gcs.sh >> /home/YOUR_USER/vaultwarden-gcs-backup.log 2>&1
```

> **ヒント**: `YOUR_USER` の確認は `whoami` で行えます。crontab は `$HOME` 等の環境変数展開が保証されないため、フルパスでの記述を推奨します。

手動実行:

```bash
./scripts/backup-to-gcs.sh
```

バックアップは `gs://<GCS_BUCKET>/vaultwarden/` に保存され、直近 `GCS_BACKUP_RETENTION`（デフォルト30）件を保持します。

### バックアップの復元テスト（月1回推奨）

```bash
# 1. GCSから最新バックアップをダウンロード
gsutil cp $(gsutil ls gs://<GCS_BUCKET>/vaultwarden/vaultwarden-backup-*.tar.gz | sort | tail -1) /tmp/restore-test.tar.gz

# 2. アーカイブの整合性確認
tar -tzf /tmp/restore-test.tar.gz

# 3. テスト展開（元データを上書きしないよう /tmp に展開）
mkdir -p /tmp/restore-test
tar -xzf /tmp/restore-test.tar.gz -C /tmp/restore-test
ls /tmp/restore-test/data/
test -f /tmp/restore-test/data/db.sqlite3 && echo "OK: db.sqlite3 found" || echo "ERROR: db.sqlite3 not found"

# 4. 後片付け
rm -rf /tmp/restore-test.tar.gz /tmp/restore-test
```

### ローカルへの手動バックアップ

```bash
docker compose stop vaultwarden
tar -czf "vaultwarden-backup-$(date +%Y%m%d).tar.gz" data/
docker compose start vaultwarden
```

---

## 今月の帯域確認

```bash
vnstat --iface $(ip route show default | awk '/default/ {print $5; exit}') --months
```

---

## トラブルシューティング

**「サーバーに接続できません」と表示される**
- `.env` の `DOMAIN` が Tailscale FQDN と完全一致しているか確認
- `tailscale serve status` で転送設定が有効か確認
- 接続端末が Tailscale に接続されているか確認

**Tailscale Android アプリで「DNS unavailable」警告が出る**

MagicDNS が有効なとき、Android が Tailscale の DNS サーバー（`100.100.100.100`）に到達できない場合に表示されます。フォールバック DNS を追加することで解消できます。

1. [https://login.tailscale.com/admin/dns](https://login.tailscale.com/admin/dns) を開く
2. **"Nameservers"** → **"Add nameserver"** → **"Custom..."** をクリック
3. `1.1.1.1`（Cloudflare）または `8.8.8.8`（Google）を追加
4. **"Override local DNS"** は **オフ** のままにする（オンにすると全 DNS トラフィックが tailnet 経由になり別の問題が起きる可能性がある）

> **注意**: この警告が出ていても Tailscale IP（例: `100.x.y.z`）への直接通信は機能しているため、
> Bitwarden アプリは通常どおり使えます。ただし `*.ts.net` ホスト名の解決が不安定になる場合があります。

**SMTP テストが失敗する**
- Gmailのアプリパスワードにスペースが入っていないか確認（GUIには表示されるが不要）
- `SMTP_SECURITY=starttls` と `SMTP_PORT=587` であることを確認

---

## 参考

### Vaultwarden
- [Vaultwarden GitHub リポジトリ](https://github.com/dani-garcia/vaultwarden)
- [Vaultwarden Wiki — 環境変数一覧](https://github.com/dani-garcia/vaultwarden/wiki/Configuration-overview)
- [Vaultwarden Wiki — 管理者パネルと ADMIN_TOKEN](https://github.com/dani-garcia/vaultwarden/wiki/Enabling-admin-page)
- [Vaultwarden Wiki — SMTP の設定](https://github.com/dani-garcia/vaultwarden/wiki/SMTP-Configuration)

### Tailscale
- [Tailscale Serve — ドキュメント](https://tailscale.com/kb/1242/tailscale-serve)
- [Tailscale — HTTPS の有効化](https://tailscale.com/kb/1153/enabling-https)

### Docker
- [Docker Engine — Debian へのインストール手順](https://docs.docker.com/engine/install/debian/)

### Google Cloud
- [GCE 料金](https://cloud.google.com/products/compute/pricing?hl=ja)
- [Always Free 枠の詳細](https://docs.cloud.google.com/free/docs/free-cloud-features?hl=ja#compute)

### Bitwarden クライアント
- [Bitwarden 公式クライアントダウンロード](https://bitwarden.com/download/)

### Gmail
- [Google アカウント — アプリパスワードの作成](https://support.google.com/accounts/answer/185833)
