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

このリポジトリ内で使う場合は、クローンしたフォルダをCodexで開きます。別のプロジェクトでも使う場合は、`claude-collaboration` フォルダを丸ごと `%USERPROFILE%\.agents\skills\` にコピーします。 [Codexのローカルスキル配置](https://learn.chatgpt.com/docs/build-skills#where-codex-loads-local-skills)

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

Codexの入力欄に、たとえば次のように入力します。

```text
$claude-collaboration を使い、Claudeと照合しながらこの修正を進めてください。
```

動作する版と失敗する版がある場合は、両方と再現条件を渡すと確認範囲を絞れます。Claudeへ渡す情報は、関連する差分やログを本文で送るのが既定です。添付や送信は依頼で許可された範囲で行います。

- [スキルの定義](.agents/skills/claude-collaboration/SKILL.md)
- [PowerShellヘルパーの操作例](.agents/skills/claude-collaboration/references/desktop.md)

本プロジェクトはOpenAI・Anthropicの非公式スキルです。
