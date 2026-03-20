# Vaultwarden Self-Host on GCE e2-micro + Tailscale

家族用パスワードマネージャーをGCE無料枠でセルフホストする構成です。

## 構成概要

```
[Bitwarden クライアント（スマホ / PC）]
        |
        | WireGuard (Tailscale VPN / UDP)
        v
[GCE e2-micro — Debian 12]
  Tailscale FQDN: your-hostname.tailnet-name.ts.net
        |
   :443 HTTPS (Tailscale Serve — TLS終端・証明書自動管理)
        |
   :8080 HTTP (127.0.0.1 のみ / Docker コンテナ)
        |
   vaultwarden/server (Docker)
        |
   ./data/db.sqlite3 (SQLite3 — ホストにマウント)
```

| コンポーネント | 詳細 |
|---|---|
| サーバー | GCE e2-micro (us-west1/us-central1/us-east1 — 無料枠) |
| OS | Debian 12 |
| コンテナ | Docker + docker compose |
| パスワードDB | SQLite3 (`./data/`) |
| ネットワーク/SSL | Tailscale Serve（TLS証明書を自動管理） |
| アカウント登録 | 管理者招待のみ (`SIGNUPS_ALLOWED=false`) |
| メール送信 | Gmail SMTP (アプリパスワード) |

> **HTTPS が必要な理由**
> Bitwarden クライアントは HTTPS エンドポイントしか受け付けません（HTTP だと接続を弾きます）。
> Tailscale の WireGuard トンネルがデバイス間通信を暗号化しますが、それとは別に
> HTTPS が必要です。Tailscale Serve がこれを自動的に処理します。

---

## ドキュメント

| # | ドキュメント | 内容 |
|---|---|---|
| 1 | [docs/setup.md](docs/setup.md) | セットアップ手順（Step 1〜8） |
| 2 | [docs/gcp-setup.md](docs/gcp-setup.md) | GCEインスタンス・GCSバケットの作成設定 |
| 3 | [docs/maintenance.md](docs/maintenance.md) | メンテナンス・バックアップ・トラブルシューティング |
