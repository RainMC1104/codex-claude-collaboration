# Codex × Claude 連携スキル

Windowsで、CodexからClaudeデスクトップアプリに修正やレビューを依頼するためのスキルです。選んだチャットに必要な情報をMarkdownで渡し、回答をCodexの実装と検証につなげます。

## できること

- 新規チャットと既存チャットを選んで連携できます。指定がない場合は、送信前にチャットを確認します。
- PowerShellとWindows UI Automationで、Claudeの起動、チャットの切り替え、下書き、添付、送信、回答の読み取りを補助します。
- 通常はCodexも独自に調査してClaudeの回答と照合します。「実装だけ」と指定した場合は、診断や修正案をClaudeに依頼し、Codexが適用と検証を担当します。
- 送信する差分やログを絞り、質問を一通にまとめます。送信結果が不明な場合は、チャットの状態を確認して二重送信を防ぎます。

## 動作環境

- WindowsとPowerShell 7
- ローカルでスキルとPowerShellを実行できるCodex
- サインイン済みのClaudeデスクトップアプリ

Windows 11のClaude日本語UIで、新規・既存チャットの切り替え、Markdownの下書き、ファイル選択画面、既存回答の読み取りを確認しています。入力欄が空行を詰めるため、自動入力では空行のないMarkdownを使います。

ChatGPT FreeでもCodexを利用できます。CodexとClaudeの利用には、それぞれのプランの上限が適用されます。ヘルパーはClaudeデスクトップアプリの画面を操作するため、ClaudeのAPIキーは不要です。 [Codexのプラン案内](https://help.openai.com/en/articles/11369540-using-codex-with-your-chatgpt-plan) · [Claudeのプラン案内](https://support.claude.com/en/articles/11049762-choose-a-claude-plan)

## インストール

### PowerShellだけでインストール

Windowsの **PowerShell 7** で次を実行します。ダウンロードしたスクリプトの内容を事前に確認できます。[インストーラーのソース](Install-ClaudeCollab.ps1)

```powershell
$installer = Join-Path $env:TEMP ('Install-ClaudeCollab-{0}.ps1' -f [guid]::NewGuid())
$url = 'https://raw.githubusercontent.com/RainMC1104/codex-claude-collaboration/main/Install-ClaudeCollab.ps1'
Invoke-WebRequest -Uri $url -OutFile $installer -ErrorAction Stop
& $installer
```

GitHubからスキルを取得し、`%USERPROFILE%\.agents\skills\claude-collaboration\` にインストールします。以前の版が `.agents\skills` または `.codex\skills` にあれば、`%USERPROFILE%\.agents\skill-backups\` に退避します。管理者権限やGitは不要です。

### ZIPをダウンロードしてインストール

1. GitHubの **Code → Download ZIP** を選び、ダウンロードしたZIPをエクスプローラーの **すべて展開** で展開します。[ZIPをダウンロード](https://github.com/RainMC1104/codex-claude-collaboration/archive/refs/heads/main.zip)
2. このリポジトリの中だけで使う場合は、展開後の `README.md` があるフォルダをCodexで開きます。Gitでクローンした場合も同じです。
3. ほかのプロジェクトでも使う場合は、展開先の `README.md` があるフォルダでPowerShell 7を開き、`& '.\Install-ClaudeCollab.ps1'` を実行します。スキル単体のZIPを持っている場合は、展開した `claude-collaboration` フォルダを `%USERPROFILE%\.agents\skills\` にコピーする方法もあります。

コピー後に `%USERPROFILE%\.agents\skills\claude-collaboration\SKILL.md` があることを確認します。入力欄の候補に出ない場合は、Codexを再起動してからもう一度探してください。[Codexのローカルスキル配置](https://learn.chatgpt.com/docs/build-skills#where-codex-loads-local-skills)

```text
.agents/
└── skills/
    └── claude-collaboration/
        ├── SKILL.md
        ├── agents/openai.yaml
        ├── references/desktop.md
        └── scripts/claude-desktop.ps1
```

## 使い方

Codexの入力欄で `$claude-collaboration` を指定し、依頼内容を書きます。

```text
$claude-collaboration を使い、Claudeと照合しながらこの修正を進めてください。
```

- **Codexデスクトップ**では、入力欄に `@Claude` と入力し、候補から **Claude-collab** を選んで依頼を書きます。ローカルスキルは `@` の候補に並ぶため、`/Claude-collab` では呼び出せません。[OpenAIによるデスクトップの仕様説明](https://github.com/openai/codex/issues/62700)
- **Codex CLI**では、`/skills` を入力して一覧から `claude-collaboration` を選び、依頼内容を書いて送信します。[CLIのスキル一覧](https://learn.chatgpt.com/docs/developer-commands#use-skills-with-skills)

動作する版と失敗する版がある場合は、両方と再現条件を渡すと確認範囲を絞れます。Claudeへ渡す情報は、関連する差分やログを本文で送るのが既定です。添付や送信は依頼で許可された範囲で行います。

- [スキルの定義](.agents/skills/claude-collaboration/SKILL.md)
- [PowerShellヘルパーの操作例](.agents/skills/claude-collaboration/references/desktop.md)

本プロジェクトはOpenAI・Anthropicの非公式スキルです。
