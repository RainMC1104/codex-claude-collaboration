#Requires -Version 7.0

[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$skillName = 'claude-collaboration'
$relativeSkillPath = ".agents/skills/$skillName"
$localSource = Join-Path -Path $PSScriptRoot -ChildPath $relativeSkillPath
$agentsDirectory = Join-Path -Path $HOME -ChildPath '.agents'
$skillsDirectory = Join-Path -Path $agentsDirectory -ChildPath 'skills'
$skillDirectory = Join-Path -Path $skillsDirectory -ChildPath $skillName
$legacyDirectory = Join-Path -Path $HOME -ChildPath ".codex/skills/$skillName"
$backupsDirectory = Join-Path -Path $agentsDirectory -ChildPath 'skill-backups'
$installId = '{0}-{1}' -f (Get-Date -Format 'yyyyMMdd-HHmmss'), [guid]::NewGuid().ToString('N').Substring(0, 8)
$stagingDirectory = Join-Path -Path $backupsDirectory -ChildPath "$skillName-$installId-staging"
$currentBackup = Join-Path -Path $backupsDirectory -ChildPath "$skillName-$installId"
$legacyBackup = Join-Path -Path $backupsDirectory -ChildPath "$skillName-$installId-legacy"
$skillFiles = @('SKILL.md', 'agents/openai.yaml', 'references/desktop.md', 'scripts/claude-desktop.ps1')

$mutex = [System.Threading.Mutex]::new($false, 'CodexClaudeCollaborationInstall')
$lockAcquired = $false
$archive = $null
$archiveStream = $null
$previousSaved = $false
$legacySaved = $false

try {
    try {
        $lockAcquired = $mutex.WaitOne(0)
    } catch [System.Threading.AbandonedMutexException] {
        $lockAcquired = $true
    }
    if (-not $lockAcquired) { throw 'Claude連携スキルの別のインストールが実行中です。' }

    $useLocalSource = Test-Path -LiteralPath $localSource -PathType Container
    if (-not $useLocalSource) {
        $archiveUrl = 'https://github.com/RainMC1104/codex-claude-collaboration/archive/refs/heads/main.zip'
        $response = Invoke-WebRequest -Uri $archiveUrl -TimeoutSec 60
        $archiveStream = [System.IO.MemoryStream]::new([byte[]] $response.Content)
        $archive = [System.IO.Compression.ZipArchive]::new($archiveStream, [System.IO.Compression.ZipArchiveMode]::Read)
    }

    [void][System.IO.Directory]::CreateDirectory($stagingDirectory)
    foreach ($relativeFile in $skillFiles) {
        $stagedFile = Join-Path -Path $stagingDirectory -ChildPath $relativeFile
        $stagedParent = Split-Path -Path $stagedFile -Parent
        [void][System.IO.Directory]::CreateDirectory($stagedParent)

        if ($useLocalSource) {
            $sourceFile = Join-Path -Path $localSource -ChildPath $relativeFile
            Copy-Item -LiteralPath $sourceFile -Destination $stagedFile
        } else {
            $entry = $archive.GetEntry("codex-claude-collaboration-main/$relativeSkillPath/$relativeFile")
            if ($null -eq $entry -or $entry.Length -eq 0) { throw "GitHubのZIPに $relativeFile がありません。" }
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $stagedFile)
        }
    }

    $skillDefinition = Get-Content -LiteralPath (Join-Path $stagingDirectory 'SKILL.md') -Raw
    if ($skillDefinition -notmatch '(?m)^name:\s*claude-collaboration\s*$') {
        throw 'claude-collaboration のスキル定義を確認できませんでした。'
    }

    # Backups stay outside both locations that Codex searches for skills.
    [void][System.IO.Directory]::CreateDirectory($skillsDirectory)
    if (Test-Path -LiteralPath $skillDirectory -PathType Container) {
        [System.IO.Directory]::Move($skillDirectory, $currentBackup)
        $previousSaved = $true
    }
    if (Test-Path -LiteralPath $legacyDirectory -PathType Container) {
        [System.IO.Directory]::Move($legacyDirectory, $legacyBackup)
        $legacySaved = $true
    }
    [System.IO.Directory]::Move($stagingDirectory, $skillDirectory)
} catch {
    if ($legacySaved) { [System.IO.Directory]::Move($legacyBackup, $legacyDirectory) }
    if ($previousSaved) { [System.IO.Directory]::Move($currentBackup, $skillDirectory) }
    throw
} finally {
    if ($null -ne $archive) { $archive.Dispose() }
    if ($null -ne $archiveStream) { $archiveStream.Dispose() }
    if ($lockAcquired) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}

Write-Host "インストール先 $skillDirectory"
if ($previousSaved) { Write-Host "旧版の保存先 $currentBackup" }
if ($legacySaved) { Write-Host "旧版の保存先（.codex） $legacyBackup" }
Write-Host 'Codexデスクトップでは @Claude と入力して Claude-collab を選びます。'
Write-Host 'Codex CLIでは /skills または $claude-collaboration を使います。'
