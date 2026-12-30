# Codex three-line status line

Windows の Codex CLI 向けの3行 status line です。WezTerm + Git Bash と Codex CLI 0.180.0 で動作を確認しました。表示プロバイダーの実行には Windows PowerShell を使います。

```text
GPT-6.2 Sol · medium · Codex 0.180.0
example-project · main
Context 24% used · 5h 29% used ↻ 14:30 JST · 7d 5% used ↻ Mon 16:25 JST
```

3行目は使用済みの割合を表示します。コンテキストは80%で黄、90%で赤になります。5時間枠と週間枠は90%で赤になります。リセット時刻は日本時間で表示します。利用枠のデータが提供される場合に、その項目を表示します。Git リポジトリ内にいる場合は、ブランチ名も表示します。

プロバイダーは Codex から渡されたデータを使い、外部サービスには接続しません。

## 導入

1. WezTerm の Git Bash でクローンします。公開リポジトリなので、取得時の GitHub ログインは不要です。

   ```bash
   mkdir -p "$HOME/workspace"
   git clone https://github.com/norinorinoripee/codex-three-line-statusline.git "$HOME/workspace/codex-three-line-statusline"
   cd "$HOME/workspace/codex-three-line-statusline"
   cygpath -am ./codex-three-line-statusline.ps1
   ```

2. [設定例](config.example.toml)の内容を Codex のユーザー設定 `config.toml` に追記します。設定ファイルは通常 `~/.codex/config.toml`、`CODEX_HOME` を使っている場合はそのディレクトリの `config.toml` です。既存の `[tui]` があれば、そこに `status_line_provider` の行を追加または更新します。`[mcp_servers.ichikawa-statusline]` の `args` にあるスクリプトのパスは、手順1で表示されたパスに置き換えます。
3. 新しいローカル Codex チャットを開きます。必要なら `/statusline` → **Choose a status line provider** → **Ichikawa-style three-line status** を選びます。

## 更新

クローンしたディレクトリで `git pull` します。古い表示が出る場合は、Codex のバックグラウンドサーバーを再起動してプロバイダーを読み込み直します。

## クレジット

- [ist-j-ichikawa/claude-code-statusline](https://github.com/ist-j-ichikawa/claude-code-statusline) の3行構成と配色を参考にしました。
- MCP プロバイダーは [OpenAI Codex の status line サンプル](https://github.com/openai/codex/tree/rust-v0.180.0/codex-rs/skills/src/assets/samples/create-statusline) を参考に、Windows PowerShell 用に実装しました。

ライセンスは [Apache 2.0](LICENSE) です。[参考元の通知](THIRD_PARTY_NOTICES.md)も参照してください。
