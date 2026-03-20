# セットアップ手順

## Step 1 — GCE e2-micro のプロビジョニング

詳細な設定項目は [gcp-setup.md](gcp-setup.md) を参照してください。

**ポイント:**
- Tailscale経由のみのアクセスのため、ファイアウォールでポート443・80を公開**しない**
- ストレージのアクセス権を「読み書き」に設定（GCSバックアップ用。インスタンス停止中のみ変更可）

---

## Step 2 — 依存ツールのインストール（Debian 12）

```bash
# システム更新
sudo apt update && sudo apt upgrade -y

# Docker のインストール
sudo apt install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] \
  https://download.docker.com/linux/debian $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin

# Docker を起動・自動起動設定
sudo systemctl enable --now docker

# 自分のユーザーを docker グループに追加
sudo usermod -aG docker $USER
```

> **注意**: 次のコマンドで docker グループを現セッションに反映します。`newgrp` は新しいサブシェルを開くため、**以降のコマンドは新しく開いたシェル内で実行してください**。
> ```bash
> newgrp docker
> ```

```bash
# 帯域監視ツールのインストール
sudo apt install -y vnstat jq curl
sudo systemctl enable --now vnstat

# Google Cloud CLI のインストール（GCSバックアップ用）
# NOTE: GCE の Debian イメージには google-cloud-cli がプリインストール済みのため、
#       以下のコマンドは通常スキップできます。インストールされているか確認:
#         gcloud --version
curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg \
  | sudo gpg --dearmor -o /usr/share/keyrings/cloud.google.gpg
echo "deb [signed-by=/usr/share/keyrings/cloud.google.gpg] \
  https://packages.cloud.google.com/apt cloud-sdk main" \
  | sudo tee /etc/apt/sources.list.d/google-cloud-sdk.list > /dev/null
sudo apt update
sudo apt install -y google-cloud-cli
```

> **補足**: GCEインスタンスにはサービスアカウントとストレージ読み書き権限が設定済みのため、`gcloud auth` は不要です。

---

## Step 3 — Tailscale のインストールと Serve の設定

[Tailscale アカウント](https://login.tailscale.com/start) をまだ持っていない場合は事前に作成してください（無料プランで使用可能）。

```bash
# Tailscale インストール
curl -fsSL https://tailscale.com/install.sh | sh

# 認証と起動（ターミナルに表示される URL をブラウザで開いてログイン）
sudo tailscale up

# 自分のFQDNを確認
tailscale status --json | jq -r '.Self.DNSName' | sed 's/\.$//'
# 例: myvault.tail1234.ts.net
```

> **HTTPS の有効化（初回のみ）:**
> 1. スマホ等の2台目のデバイスに Tailscale をインストールしてログイン
>    （初回はオンボーディングウィザードが管理コンソールをブロックするため）
> 2. [https://login.tailscale.com/admin/dns](https://login.tailscale.com/admin/dns) → **[Enable HTTPS]** をオン

```bash
# 自分のユーザーを Tailscale オペレーターに設定（初回のみ。以降 sudo 不要）
sudo tailscale set --operator=$USER

# Tailscale Serve の設定（vaultwarden の 8080 ポートを HTTPS で公開）
tailscale serve --bg http://localhost:8080

# 設定の確認
tailscale serve status
# https://myvault.tail1234.ts.net -> http://localhost:8080 と表示されればOK
```

> **Tailscale Serve について**: TLS証明書の取得・更新が自動化されるため、証明書管理は不要です。

---

## Step 4 — リポジトリのクローン

```bash
git clone https://github.com/shamshikie/vaultwarden-selfhost.git
cd vaultwarden-selfhost
```

---

## Step 5 — 環境変数の設定

```bash
cp .env.example .env
chmod 600 .env
nano .env  # または vim
```

| 変数 | 値の取得方法 |
|---|---|
| `DOMAIN` | 下記コマンドで取得 |
| `ADMIN_TOKEN` | 下記の注意を参照 |
| `SMTP_HOST` | Gmail: `smtp.gmail.com` / Outlook: `smtp-mail.outlook.com`（**Gmail 以外は要変更**） |
| `SMTP_FROM` / `SMTP_USERNAME` | 送信元メールアドレス |
| `SMTP_PASSWORD` | SMTP認証パスワード（アプリパスワード） |
| `WEBHOOK_URL` | Slack / Mattermost インカミングWebhook URL |
| `GCS_BUCKET` | GCSバケット名（`gs://` なし） |

```bash
# DOMAIN の取得（https:// なしの FQDN）
tailscale status --json | jq -r '.Self.DNSName' | sed 's/\.$//'
# 例: myvault.tail1234.ts.net
```

> **ADMIN_TOKEN について（Vaultwarden 1.28.0 以降）**
>
> `ADMIN_TOKEN` は Vaultwarden の管理者パネル（`https://<ドメイン>/admin`）にアクセスするための認証トークンです。
> 管理者パネルではユーザーの招待・管理やサーバー設定の変更ができます。
> 全ユーザーの管理権限を持つため、強力なトークンの設定が重要です。
>
> プレーンな base64 トークンも機能しますが、管理者パネルにセキュリティ警告が表示されます。
> 推奨は argon2 ハッシュ化したトークンを使用する方法です。
>
> **方法 A — 推奨（argon2 ハッシュ）:**
> ```bash
> docker run --rm -it vaultwarden/server:1.35.4 /vaultwarden hash --preset owasp
> # プロンプトに任意のパスワードを入力すると ADMIN_TOKEN='$argon2id$...' の形で出力される
> # ADMIN_TOKEN=' ' の中の $argon2id$... の部分だけを .env の ADMIN_TOKEN に設定する
> # 例: ADMIN_TOKEN="$argon2id$v=19$..."  ← ダブルクォートで囲む
> ```
>
> **注意**: argon2 ハッシュには `$` が含まれるため、docker compose が変数として誤解釈しWARNが出るため `.env` 内の `$` をすべて `$$` にエスケープすること:
>
> **方法 B — 簡易（プレーンテキスト、警告あり）:**
> ```bash
> openssl rand -base64 48
> # 出力をそのまま ADMIN_TOKEN に設定する（警告は表示されるが機能は正常）
> ```

> **SMTP_PASSWORD について（Gmail アプリパスワード）**
>
> `SMTP_PASSWORD` は Vaultwarden がメールを送信する際に使用する Gmail の認証パスワードです。
> 通常の Gmail ログインパスワードとは別物で、Google アカウントで発行する16文字の専用パスワードです。
>
> **用途：**
> - 家族・メンバーへの招待メール送信
> - パスワードリセットメールの送信
> - 2段階認証コードのメール送信
>
> **アプリパスワードの発行手順：**
> 1. [myaccount.google.com/apppasswords](https://myaccount.google.com/apppasswords)
> 2. 2段階認証を有効化（済みなら不要）
> 3. 検索欄で「アプリパスワード」と検索
> 4. 名前を適当に入力（例: `vaultwarden`）して作成
> 5. 表示された16文字をスペースなしで `SMTP_PASSWORD` に設定

> **Gmail 以外の SMTP プロバイダーについて**
>
> SMTP はメール送信の汎用プロトコルのため、Gmail 以外でも設定できます。
>
> **代替の選択肢：**
> - **別の Google アカウント（推奨）** — メインアカウントを使わず、Vaultwarden 専用の Google アカウントを作成する。漏洩してもメインアカウントへの影響なし
> - **Resend** (`smtp.resend.com`) — 無料枠あり、APIキーにスコープ制限があるため安全性が高い
> - **Sendgrid** (`smtp.sendgrid.net`) — 無料枠あり、同様にスコープ制限あり
> - **Outlook / Hotmail** — Microsoft アカウントでも利用可能
>
> `SMTP_HOST` を各プロバイダーのホスト名に変更すること。`SMTP_PORT` はプロバイダーによって異なる場合があるため、必要に応じて変更すること。
>
> Gmail App Password はアカウント全体への権限を持つため、可能であれば Vaultwarden 専用アカウントや専用 SMTP サービスの利用を推奨します。

---

## Step 6 — デプロイ

```bash
# データディレクトリ作成
mkdir -p data
chmod 700 data

# コンテナ起動
docker compose up -d

# 状態確認
docker compose ps

# ログ確認
docker compose logs -f
```

---

## Step 7 — 管理者パネルからユーザーを招待

1. Tailscale に接続したデバイスのブラウザで `https://<FQDN>/admin` を開く
2. argon2 ハッシュ生成時に入力した**元のパスワード**でログイン（`.env` に設定したハッシュではない）
3. **Users → Invite User** から招待したいメールアドレスを入力して招待
4. 招待メールを受け取ったユーザーは Bitwarden アプリからアカウントを作成

---

## Step 8 — cron の設定

GCE インスタンス上で、自分のユーザーの crontab に登録します。

```bash
# crontab を開く（GCE インスタンス上で実行）
crontab -e
```

以下を追加（`YOUR_USER` は実際のユーザー名に置き換える）:

```
# GCS バックアップ（毎日午前3時）
0 3 * * * /home/YOUR_USER/vaultwarden-selfhost/scripts/backup-to-gcs.sh >> /home/YOUR_USER/vaultwarden-gcs-backup.log 2>&1

# 帯域監視（毎時）
0 * * * * /home/YOUR_USER/vaultwarden-selfhost/scripts/check-bandwidth.sh >> /home/YOUR_USER/vaultwarden-bandwidth.log 2>&1
```

> **ヒント**: `YOUR_USER` の確認は `whoami` で行えます。crontab は `$HOME` 等の環境変数展開が保証されないため、フルパスでの記述を推奨します。

手動テスト:

```bash
./scripts/backup-to-gcs.sh
./scripts/check-bandwidth.sh
```

---

## セットアップ完了後

アップデート手順・バックアップの復元・トラブルシューティングは [maintenance.md](maintenance.md) を参照してください。
