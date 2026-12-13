param(
    [Parameter(Mandatory)]
    [ValidateSet('Inspect', 'Open', 'Prepare', 'Send', 'Read')]
    [string]$Action,

    [switch]$NewChat,
    [string]$ChatTitle,
    [string]$PromptPath,
    [string]$AttachmentPath,
    [string]$Anchor,
    [switch]$AllowUpload,
    [switch]$AllowSend
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$scope = [System.Windows.Automation.TreeScope]::Descendants

function Wait-ForUi([scriptblock]$Find, [string]$Description, [int]$Seconds = 7) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        try {
            $result = & $Find
            if ($null -ne $result) { return $result }
        } catch [System.Windows.Automation.ElementNotAvailableException] {
            # A web control can be recreated while the window is loading.
        }
        Start-Sleep -Milliseconds 200
    } while ($timer.Elapsed.TotalSeconds -lt $Seconds)
    throw "$Description を確認できません。Claudeの画面を確認してください。"
}

function Find-Named($Parent, [string[]]$Names, $Type) {
    $typed = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty, $Type)
    foreach ($name in $Names) {
        $named = [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::NameProperty, $name)
        $condition = [System.Windows.Automation.AndCondition]::new($named, $typed)
        $matches = @($Parent.FindAll($scope, $condition) | Where-Object { -not $_.Current.IsOffscreen })
        if ($matches.Count -gt 1) { throw "同名の操作対象が複数あります ($name)。" }
        if ($matches.Count -eq 1) { return $matches[0] }
    }
}

function Find-ById($Parent, [string]$Id) {
    $condition = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::AutomationIdProperty, $Id)
    $Parent.FindFirst($scope, $condition)
}

function Read-ValuePattern($Element) {
    $Element.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
}

function Invoke-Ui($Element) {
    if (-not $Element.Current.IsEnabled) { throw "操作できません ($($Element.Current.Name))。" }
    $Element.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
}

function Get-ClaudeWindow {
    $window = Get-Process -Name 'Claude' -ErrorAction SilentlyContinue |
        Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
    if ($window) {
        [System.Windows.Automation.AutomationElement]::FromHandle($window.MainWindowHandle)
    }
}

function Get-ClaudePage($Window, [string]$Title) {
    $condition = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::AutomationIdProperty, 'RootWebArea')
    $pages = @($Window.FindAll($scope, $condition) | Where-Object {
        -not $_.Current.IsOffscreen -and $_.Current.Name -match ' - Claude$' -and
        (-not $Title -or $_.Current.Name -ceq "$Title - Claude")
    })
    if ($pages.Count -gt 1) { throw 'Claudeのチャット画面を一意に特定できません。' }
    if ($pages.Count -eq 1) { return $pages[0] }
}

function Open-Sidebar($Window) {
    $show = Find-Named $Window @('サイドバーを表示', 'Show sidebar') ([System.Windows.Automation.ControlType]::Button)
    if ($show) { $show.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Expand() }
}

function Open-Chat($Window) {
    $linkType = [System.Windows.Automation.ControlType]::Hyperlink
    $buttonType = [System.Windows.Automation.ControlType]::Button
    if ($NewChat) {
        Open-Sidebar $Window
        $link = Wait-ForUi { Find-Named $Window @('新規作成', 'New chat') $linkType } '新規チャットのボタン'
        Invoke-Ui $link
        return (Wait-ForUi {
            foreach ($name in @('新規セッション', 'New session', 'New chat')) {
                $page = Get-ClaudePage $Window $name
                if ($page) { return $page }
            }
        } '新規チャット')
    }
    $selected = Get-ClaudePage $Window $ChatTitle
    if ($selected) { return $selected }

    Open-Sidebar $Window
    $link = Find-Named $Window @($ChatTitle) $linkType
    if ($link) {
        Invoke-Ui $link
    } else {
        $searchButton = Wait-ForUi { Find-Named $Window @('検索', 'Search') $buttonType } '検索ボタン'
        Invoke-Ui $searchButton
        $dialog = Wait-ForUi {
            Find-Named $Window @('検索', 'Search') ([System.Windows.Automation.ControlType]::Window)
        } '検索画面'
        try {
            $inputBox = Wait-ForUi { Find-ById $dialog 'command-palette-input' } '検索欄'
            (Read-ValuePattern $inputBox).SetValue($ChatTitle)
            $item = Wait-ForUi {
                Find-Named $dialog @($ChatTitle) ([System.Windows.Automation.ControlType]::ListItem)
            } 'タイトルが完全一致する検索結果'
            Invoke-Ui $item
        } catch {
            $close = Find-Named $dialog @('閉じる', 'Close') $buttonType
            if ($close) { Invoke-Ui $close }
            throw
        }
    }
    Wait-ForUi { Get-ClaudePage $Window $ChatTitle } '指定された既存チャット'
}

function Read-Prompt {
    if (-not $PromptPath) { throw '-PromptPath にMarkdownファイルを指定してください。' }
    $raw = Get-Content -LiteralPath $PromptPath -Encoding utf8 -Raw
    if ([string]::IsNullOrWhiteSpace($raw)) { throw 'プロンプトが空です。' }
    $normalized = Normalize-Prompt $raw
    if ($normalized -match '(?m)^[\t ]*$') {
        throw 'Claudeの自動入力は空行を詰めます。空行のないMarkdownを用意してください。'
    }
    $normalized
}

function Normalize-Prompt([string]$Text) {
    ($Text -replace '\r\n?', [string][char]10).Trim()
}

function Set-ClaudeDraft($Value, [string]$Prompt) {
    $normalized = Normalize-Prompt $Prompt
    $Value.SetValue($normalized)
    $null = Wait-ForUi { if ((Normalize-Prompt $Value.Current.Value) -ceq $normalized) { $true } } '入力したMarkdown'
}
function Get-AttachmentButtons($Page) {
    $typed = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::Button)
    $visible = @($Page.FindAll($scope, $typed) | Where-Object { -not $_.Current.IsOffscreen })
    $names = @($visible | ForEach-Object { $_.Current.Name })
    foreach ($name in $names) {
        if ($name -match '^(.+)を削除$|^Remove (?:attachment )?(.+)$') {
            $file = if ($Matches[1]) { $Matches[1] } else { $Matches[2] }
            if ($names -ccontains $file) { $file }
        }
    }
}

function Test-Attachments($Page, [string]$Expected) {
    $attachments = @(Get-AttachmentButtons $Page)
    if ($Expected) {
        return ($attachments.Count -eq 1 -and $attachments[0] -ceq $Expected)
    }
    $attachments.Count -eq 0
}

function Add-ClaudeAttachment($Window, $Page, [string]$FilePath) {
    $button = [System.Windows.Automation.ControlType]::Button
    $menuItem = [System.Windows.Automation.ControlType]::MenuItem
    $windowType = [System.Windows.Automation.ControlType]::Window
    $add = Wait-ForUi { Find-Named $Page @('ファイルやコネクタなどを追加', 'Add files, connectors, and more') $button } '添付ボタン'
    $add.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Expand()
    Invoke-Ui (Wait-ForUi { Find-Named $Page @('ファイルをアップロードまたは追加', 'Upload or add files') $menuItem } '添付メニュー')
    $choice = Wait-ForUi {
        $choose = Find-Named $Page @('ファイルを選択', 'Choose files', 'Choose file') $button
        if ($choose) { return $choose }
        Find-Named $Page @('パソコンからアップロード', 'Upload from computer') ([System.Windows.Automation.ControlType]::ListItem)
    } 'ファイル選択ボタン'
    Invoke-Ui $choice
    $dialog = Wait-ForUi { Find-Named $Window @('開く', 'Open') $windowType } 'Windowsのファイル選択画面'

    $editClass = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::ClassNameProperty, 'Edit')
    $fileNameId = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::AutomationIdProperty, '1148')
    $field = $dialog.FindFirst($scope, [System.Windows.Automation.AndCondition]::new($editClass, $fileNameId))
    $okClass = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::ClassNameProperty, 'Button')
    $okId = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::AutomationIdProperty, '1')
    $ok = $dialog.FindFirst($scope, [System.Windows.Automation.AndCondition]::new($okClass, $okId))
    if (-not $field -or -not $ok -or -not $ok.Current.IsEnabled) { throw 'ファイル選択画面を操作できません。' }

    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class ClaudeAttachmentDialog {
    [DllImport("user32.dll", EntryPoint="SendMessageTimeoutW", CharSet=CharSet.Unicode)]
    public static extern IntPtr Write(IntPtr handle, uint msg, UIntPtr param, string text, uint flags, uint ms, out UIntPtr result);
    [DllImport("user32.dll", EntryPoint="SendMessageTimeoutW", CharSet=CharSet.Unicode)]
    public static extern IntPtr Read(IntPtr handle, uint msg, UIntPtr size, StringBuilder text, uint flags, uint ms, out UIntPtr result);
    [DllImport("user32.dll", EntryPoint="PostMessageW")]
    public static extern bool Post(IntPtr handle, uint msg, IntPtr first, IntPtr second);
}
'@
    $handle = [IntPtr]$field.Current.NativeWindowHandle
    $result = [UIntPtr]::Zero
    if ([ClaudeAttachmentDialog]::Write($handle, 0x000C, [UIntPtr]::Zero, $FilePath, 2, 1500, [ref]$result) -eq [IntPtr]::Zero -or $result.ToUInt64() -eq 0) {
        throw '選択画面にファイル名を入力できません。'
    }
    $buffer = [Text.StringBuilder]::new([Math]::Max(1024, $FilePath.Length + 2))
    if ([ClaudeAttachmentDialog]::Read($handle, 0x000D, [UIntPtr]::new([uint64]$buffer.Capacity), $buffer, 2, 1500, [ref]$result) -eq [IntPtr]::Zero -or $buffer.ToString() -cne $FilePath) {
        throw '選択したファイルのパスが一致しません。'
    }
    if (-not [ClaudeAttachmentDialog]::Post([IntPtr]$ok.Current.NativeWindowHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
        throw 'ファイルの選択を確定できません。'
    }
    $expected = [IO.Path]::GetFileName($FilePath)
    $null = Wait-ForUi { if (Test-Attachments $Page $expected) { $true } } '添付ファイル名' 10
}

if ($Action -in @('Open', 'Prepare') -and ($NewChat.IsPresent -eq [bool]$ChatTitle)) {
    throw '-NewChat と -ChatTitle のどちらか一つを指定してください。'
}
if ($Action -eq 'Prepare' -and $AttachmentPath -and -not $AllowUpload) {
    throw '添付に送信先への転送が伴います。許可済みの場合だけ -AllowUpload を指定してください。'
}
if ($Action -eq 'Send' -and (-not $AllowSend -or -not $ChatTitle)) {
    throw '送信には -AllowSend と -ChatTitle が必要です。'
}
if ($Action -eq 'Read' -and -not $Anchor) {
    throw '-Anchor に送信した本文の一節を指定してください。'
}

$prompt = $null
if ($Action -in @('Prepare', 'Send')) { $prompt = Read-Prompt }
$attachment = $null
$attachmentName = ''
if ($AttachmentPath -and $Action -in @('Prepare', 'Send')) {
    $file = Get-Item -LiteralPath $AttachmentPath
    if ($file.PSIsContainer) { throw '添付するファイルのパスを指定してください。' }
    $attachment = $file.FullName
    $attachmentName = $file.Name
}

$window = Get-ClaudeWindow
if (-not $window -and $Action -in @('Open', 'Prepare')) {
    $entry = Get-StartApps -Name 'Claude' | Where-Object { $_.Name -eq 'Claude' } | Select-Object -First 1
    if (-not $entry) { throw 'Claudeデスクトップアプリが見つかりません。' }
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('shell:AppsFolder\' + $entry.AppID) -WindowStyle Hidden
    $window = Wait-ForUi { Get-ClaudeWindow } 'Claudeの起動' 16
}
if (-not $window) { throw 'Claudeのウィンドウが開いていません。' }

if ($Action -in @('Open', 'Prepare')) {
    $page = Open-Chat $window
} else {
    $page = Wait-ForUi { Get-ClaudePage $window $ChatTitle } '対象のチャット'
}
$title = $page.Current.Name -replace ' - Claude$', ''
$buttonType = [System.Windows.Automation.ControlType]::Button
$stop = Find-Named $page @('応答を停止', 'Stop response', 'Stop generating') $buttonType

switch ($Action) {
    'Inspect' {
        [pscustomobject]@{ Status = if ($stop) { 'Generating' } else { 'Ready' }; Title = $title }
    }
    'Open' {
        [pscustomobject]@{ Status = 'Opened'; Title = $title }
    }
    'Prepare' {
        if ($stop) { throw 'Claudeが回答中です。' }
        $editor = Wait-ForUi { Find-ById $page 'box' } '入力欄'
        $value = Read-ValuePattern $editor
        if (-not [string]::IsNullOrWhiteSpace($value.Current.Value) -or -not (Test-Attachments $page '')) {
            throw '既存の下書きまたは添付が残っています。'
        }
        if ($attachment) { Add-ClaudeAttachment $window $page $attachment }
        Set-ClaudeDraft $value $prompt
        [pscustomobject]@{ Status = 'DraftReady'; Title = $title; Attachment = $attachmentName }
    }
    'Send' {
        if ($stop) { throw 'Claudeが回答中です。' }
        $editor = Wait-ForUi { Find-ById $page 'box' } '入力欄'
        $value = Read-ValuePattern $editor
        if ((Normalize-Prompt $value.Current.Value) -cne (Normalize-Prompt $prompt) -or
            -not (Test-Attachments $page $attachmentName)) {
            throw '現在の下書きまたは添付が指定と一致しません。'
        }
        $send = Wait-ForUi { Find-Named $page @('メッセージを送信', 'Send message') $buttonType } '送信ボタン'
        Invoke-Ui $send
        [pscustomobject]@{ Status = 'SendInvoked'; Title = $title }
    }
    'Read' {
        if ($stop) {
            [pscustomobject]@{ Status = 'Generating'; Title = $title }
            break
        }
        $pattern = $page.GetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern)
        $body = $pattern.DocumentRange.GetText(-1)
        $start = $body.LastIndexOf($Anchor, [StringComparison]::Ordinal)
        if ($start -lt 0) { throw '送信本文の目印が見つかりません。' }
        $tail = $body.Substring($start)
        $match = [regex]::Match($tail, 'Claude の応答[：:]|Claude.s (?:response|reply):')
        if (-not $match.Success) {
            [pscustomobject]@{ Status = 'AnswerNotFound'; Title = $title }
            break
        }
        $answer = $tail.Substring($match.Index)
        $toolbar = [regex]::Match($answer, '(?m)^(?:コピー|Copy)\r?\n(?:読み上げ|Read aloud)\r?$')
        if ($toolbar.Success) { $answer = $answer.Substring(0, $toolbar.Index) }
        [pscustomobject]@{ Status = 'AnswerFound'; Title = $title; Text = $answer.Trim() }
    }
}
