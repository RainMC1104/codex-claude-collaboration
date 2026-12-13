# Claudeデスクトップの操作例

Windows PowerShell環境のUI Automationを使う。下記のパスは使用時の絶対パスで指定する。

```powershell
# 新規チャットを開き、Markdownを下書きする
& "C:\path\claude-collaboration\scripts\claude-desktop.ps1" -Action Prepare -NewChat -PromptPath "C:\path\work\request.md"

# 名前で既存チャットを開く。必要な場合だけ、承認済みの1ファイルを添付する
& "C:\path\claude-collaboration\scripts\claude-desktop.ps1" -Action Prepare -ChatTitle "修正レビュー" -PromptPath "C:\path\work\request.md" -AttachmentPath "C:\path\work\evidence.txt" -AllowUpload

# 下書きと同じファイルを指定し、送信が依頼範囲に含まれる場合だけ実行する
& "C:\path\claude-collaboration\scripts\claude-desktop.ps1" -Action Send -ChatTitle "修正レビュー" -PromptPath "C:\path\work\request.md" -AllowSend

# 直近の応答を読み取る。送信したMarkdownの本文から識別しやすい一節を使う
& "C:\path\claude-collaboration\scripts\claude-desktop.ps1" -Action Read -Anchor "v250では光線が移動する"
```

- 新規チャットで送信するときは、準備結果から取得したチャット名を `-ChatTitle` に使う。添付済みの依頼は送信時にも `-AttachmentPath` を渡す。送信時の `-AttachmentPath` は照合にだけ使用する。
- `-Action Open` はチャットを開くところまで、`-Action Inspect` は現在のタイトルと生成状況の確認だけを行う。
- Claudeの入力欄は自動入力時に空行を詰めるため、ヘルパーは空行のないMarkdownだけを受け付ける。原文の空行にも意味がある場合は、原文を保持する入力方法で下書きを作る。
- 既存チャットは、表示中のタイトルまたは一覧・検索の一意な完全一致から選ぶ。見つからなければClaudeで対象チャットを選んでもらってから続ける。
- `-Action Read` が `Generating` の間は、少し待ってからもう一度読む。タイトルは送信後に変わることがあるため、回答との対応は送信本文の一節で確認する。
- Claudeの画面更新で操作対象が変わったときは、エラーの段階を確認する。送信結果が不明な場合は会話画面を先に確認する。
