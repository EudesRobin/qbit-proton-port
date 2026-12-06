#Requires -Version 7.3
<#
.SYNOPSIS
    Tests the harness checks: each rule fails on a case built to break it,
    and the real repository passes. Exit 0 = all cases pass, 1 = a case failed.

.DESCRIPTION
    A case runs one check against a target, then expects an exit code and a message fragment:
      real   the repository itself;
      copy   a copy of the repository files (tracked and untracked, minus git-ignored ones), altered;
      empty  an empty folder, filled by the alteration (commit messages).
    Each case gets its own empty data folder through QBIT_PROTON_PORT_HOME, so the local .env never
    changes a result. GITHUB_ACTIONS and GITHUB_STEP_SUMMARY are cleared for each case, unless the case
    sets them: a broken copy must not annotate the pull request. Every rule added to a check gets its
    broken case here.

    Literals that look private (addresses, user paths, fingerprints, keys) are built by concatenation,
    so that Test-Secrets.ps1 passes on this file.

    The targets are prepared one after the other, then the checks run in parallel, one process per case with its own
    environment, and the results are reported in the order of the cases.

.PARAMETER Check
    Runs only the cases of this check, such as Test-Consistency.ps1, while working on it. The pre-commit hook and CI
    run every case.
#>
param([string] $Check)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$Root = Split-Path $PSScriptRoot -Parent
# The checks write UTF-8 (GitHubActions.ps1): read their output as such.
try { [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false) } catch { Write-Verbose "Output encoding unchanged: $_" }

# Listed once: every copy has the same files.
$RepoFiles = @(git -C $Root ls-files --cached --others --exclude-standard)
function Copy-Repository([string] $Destination) {
    foreach ($rel in $RepoFiles) {
        $source = Join-Path $Root $rel
        if (-not (Test-Path $source -PathType Leaf)) { continue }   # deleted in the working tree
        $target = Join-Path $Destination $rel
        New-Item -ItemType Directory -Path (Split-Path $target -Parent) -Force | Out-Null
        Copy-Item $source $target
    }
}

# --- Alterations, applied to the target folder ---------------------------------------------
function Add-Text([string] $Rel, [string] $Text) {
    {
        param($d)
        $path = Join-Path $d $Rel
        New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
        Add-Content -Path $path -Value $Text -Encoding utf8
    }.GetNewClosure()
}
function Edit-Text([string] $Rel, [string] $Before, [string] $After) {
    {
        param($d)
        $path = Join-Path $d $Rel
        $text = Get-Content $path -Raw -Encoding utf8
        if (-not $text.Contains($Before)) { throw "pattern not found in ${Rel}: $Before" }
        $i = $text.IndexOf($Before)
        Set-Content -Path $path -Value ($text.Substring(0, $i) + $After + $text.Substring($i + $Before.Length)) -NoNewline -Encoding utf8
    }.GetNewClosure()
}
# Adds a release to CHANGELOG.md, with its link reference, before the latest one: whatever [Unreleased] holds stays in
# [Unreleased].
function Add-Release([string] $Version, [string] $Date, [string] $Body) {
    {
        param($d)
        $path = Join-Path $d 'CHANGELOG.md'
        $text = Get-Content $path -Raw -Encoding utf8
        $i = [regex]::Match($text, '(?m)^## \[\d').Index
        $text = $text.Substring(0, $i) + "## [$Version] - $Date`n`n$Body`n`n" + $text.Substring($i)
        Set-Content -Path $path -Value $text -NoNewline -Encoding utf8
        Add-Content -Path $path -Value "[$Version]: https://example.com" -Encoding utf8
    }.GetNewClosure()
}
# Makes the copy a git repository with everything staged, then applies $Then and stages it too (-f: ignored files).
function Stage([scriptblock] $Then) {
    {
        param($d)
        git -C $d init -q; git -C $d -c core.autocrlf=false add -A
        & $Then $d
        git -C $d -c core.autocrlf=false add -A -f
    }.GetNewClosure()
}
function Message([string] $Text) { Add-Text 'MSG' $Text }
function Remove-File([string] $Rel) { { param($d) Remove-Item (Join-Path $d $Rel) }.GetNewClosure() }
# Several alterations, in order.
function Steps([scriptblock[]] $Alterations) { { param($d) foreach ($a in $Alterations) { & $a $d } }.GetNewClosure() }
# Makes the folder a git repository: a commit tagged base, then one commit per message, then one commit authored by
# Dependabot per -Dependabot message, then a merge commit with a message breaking every rule when -Merge is set.
function Commits([string[]] $Messages, [string[]] $Dependabot = @(), [switch] $Merge) {
    {
        param($d)
        $git = @('-C', $d, '-c', 'user.name=Test', '-c', 'user.email=test@example.com', '-c', 'commit.gpgsign=false')
        git -C $d init -q -b main
        git @git commit -q --allow-empty -m 'chore: base'
        git -C $d tag base
        foreach ($m in $Messages) { git @git commit -q --allow-empty -m $m }
        foreach ($m in $Dependabot) {
            git @git commit -q --allow-empty -m $m --author 'dependabot[bot] <49699333+dependabot[bot]@users.noreply.github.com>'
        }
        if ($Merge) {
            git -C $d switch -q -c side base
            git @git commit -q --allow-empty -m 'test: side'
            git -C $d switch -q main
            git @git merge -q --no-ff side -m 'bad merge message.'
        }
    }.GetNewClosure()
}

function Case {
    param([string] $Name, [string] $Check, [ValidateSet('real', 'copy', 'empty')] [string] $Target,
          [scriptblock] $Alter, [int] $Exit, [string] $Expect,
          [string[]] $Arguments = @('-Root', '{root}'), [hashtable] $Data = @{},
          [hashtable] $Env = @{}, [string] $Absent, [scriptblock] $Requires)
    # Absent: a text the output must not contain. Requires: true when the tool the check needs is installed; the case is
    # skipped without it, the check itself then reporting exit 2 through Invoke-Harness.
    [pscustomobject]@{ Name = $Name; Check = $Check; Target = $Target; Alter = $Alter; Exit = $Exit
                       Expect = $Expect; Arguments = $Arguments; Data = $Data; Env = $Env; Absent = $Absent
                       Requires = $Requires }
}

$Script = 'Sync-QbitProtonPort.ps1'
$C = 'Test-Consistency.ps1'
$W = 'Test-Workflows.ps1'
$U = 'Test-Unit.ps1'
$L = 'Test-Lint.ps1'
$HasAnalyzer = { Get-Module -ListAvailable PSScriptAnalyzer }
$HasZizmor = { Get-Command zizmor -ErrorAction SilentlyContinue }
$HasPester = { Get-Module -ListAvailable Pester | Where-Object { $_.Version.Major -eq 6 } }
$S = 'Test-Secrets.ps1'
$M = 'Test-CommitMessage.ps1'
$MsgArgs = @('-Path', '{root}/MSG')
$RangeArgs = @('-Range', 'base..HEAD', '-Root', '{root}')
$Ip = '192.168.' + '1.20'
$UserPath = 'C:\Us' + 'ers\alice\Downloads'
$PemKey = '-----BEGIN RSA ' + 'PRIVATE KEY-----'
$Fence = '```'
$Sect = [string][char]0xA7

$Cases = @(
    # --- Test-Consistency.ps1
    Case 'consistency: real repository' $C real $null 0 'PASSED'
    Case 'consistency: valid anchors' $C copy (Add-Text 'README.md' "`n[a](#troubleshooting) [b](AGENTS.md#definition-of-done--verification-loop)`n[c]: AGENTS.md#layout") 0 'PASSED'
    Case 'consistency: parse error' $C copy (Add-Text $Script "`nfunction Broken {") 1 '[parse]'
    Case 'consistency: undocumented parameter' $C copy (Edit-Text $Script '[switch] $ShowConfig' "[switch] `$ShowConfig,`n    [switch] `$UndocumentedSwitch") 1 '[params] parameter -UndocumentedSwitch'
    Case 'consistency: undocumented setting' $C copy (Add-Text '.env.example' 'UNDOCUMENTED_SETTING=1') 1 '[settings] setting UNDOCUMENTED_SETTING'
    Case 'consistency: undocumented environment variable' $C copy (Add-Text $Script "`n`$x = `$env:QBIT_UNDOCUMENTED_VAR") 1 '[settings] environment variable QBIT_UNDOCUMENTED_VAR'
    Case 'consistency: setting missing from template' $C copy (Add-Text $Script "`n`$x = Get-Setting -Settings @{} -Name 'MISSING_FROM_TEMPLATE'") 1 '[template]'
    Case 'consistency: undocumented error' $C copy (Add-Text $Script "`nthrow 'A brand new error nobody documented.'") 1 '[omission]'
    Case 'consistency: undocumented warning, named arguments' $C copy (Add-Text $Script "`nWrite-Log -Level WARN -Message 'A brand new warning nobody documented.'") 1 '[omission]'
    Case 'consistency: stale troubleshooting entry' $C copy (Edit-Text 'docs/user/TROUBLESHOOTING.md' '`Proton VPN log reports an invalid port`' '`Proton VPN log reports a bogus port`') 1 '[stale]'
    Case 'consistency: troubleshooting file missing' $C copy (Remove-File 'docs/user/TROUBLESHOOTING.md') 1 '[troubleshooting]'
    Case 'consistency: dead inline link' $C copy (Add-Text 'README.md' "`n[x](./absent.md)") 1 '[links]'
    Case 'consistency: dead reference link' $C copy (Add-Text 'README.md' "`n[r]: ./absent.md") 1 '[links]'
    Case 'consistency: dead link from a subfolder' $C copy (Add-Text 'docs/HARNESS.md' "`n[x](./AGENTS.md)") 1 '[links] docs/HARNESS.md'
    Case 'consistency: dead anchor, same file' $C copy (Add-Text 'README.md' "`n[x](#nowhere)") 1 '[anchors]'
    Case 'consistency: dead anchor, other file' $C copy (Add-Text 'README.md' "`n[x](AGENTS.md#nowhere)") 1 '[anchors]'
    Case 'consistency: table without rows' $C copy (Add-Text 'AGENTS.md' "`n| A | B |`n|---|---|`nText") 1 '[tables]'
    Case 'consistency: text after a closing fence' $C copy (Add-Text 'README.md' "`n$($Fence)text`nx`n$Fence See the rest.") 1 '[fences]'
    Case 'consistency: section sign in Markdown' $C copy (Add-Text 'README.md' "`nAs in $($Sect)2.") 1 '[section-sign] README.md'
    Case 'consistency: section sign in a script' $C copy (Add-Text 'harness/Test-Lint.ps1' "`n# As in $($Sect)2.") 1 '[section-sign] harness/Test-Lint.ps1'
    Case 'consistency: line over 120 characters' $C copy (Add-Text 'docs/HARNESS.md' "`n$('word ' * 30)") 1 '[width] docs/HARNESS.md'
    Case 'consistency: marker mentioned in the text' $C copy (Add-Text 'README.md' "`nThe ``<!-- @formatter:off -->`` marker.`n$('word ' * 30)") 1 '[width] README.md'
    Case 'consistency: comment over 120 characters' $C copy (Add-Text '.github/dependabot.yml' "`n# $('word ' * 30)") 1 '[width] .github/dependabot.yml'
    Case 'consistency: line starting with punctuation' $C copy (Add-Text 'README.md' "`nText`n: more") 1 "starts with ':'"
    Case 'consistency: exempt long lines, section sign in code' $C copy (Add-Text 'README.md' "`n<!-- @formatter:off -->`n$('x' * 130)`n<!-- @formatter:on -->`n`n| A |`n|---|`n| $('y' * 130) |`n`n``$Sect``") 0 'PASSED'
    Case 'consistency: long document without contents' $C copy (Edit-Text 'docs/CONTRIBUTING.md' '## Contents' '## Summary') 1 'no ## Contents section'
    Case 'consistency: contents missing a section' $C copy (Add-Text 'docs/CONTRIBUTING.md' "`n## New section`n") 1 "doesn't link to #new-section"
    Case 'consistency: section named instead of its anchor' $C copy (Add-Text 'harness/Test-Lint.ps1' "`n# (see docs/CONTRIBUTING.md, Tools)") 1 "[refs] harness/Test-Lint.ps1: '(see docs/CONTRIBUTING.md, Tools)'"
    Case 'consistency: dead anchor in a hook' $C copy (Add-Text '.githooks/pre-commit' "`n# docs/HARNESS.md#nowhere") 1 'anchor matches no heading of HARNESS.md'
    Case 'consistency: dead file in a workflow' $C copy (Add-Text '.github/dependabot.yml' "`n# docs/ABSENT.md#setup") 1 'no file docs/ABSENT.md'
    Case 'consistency: heading as a clause' $C copy (Add-Text 'docs/HARNESS.md' "`n## Where to look`n") 1 "[wording] docs/HARNESS.md"
    Case 'consistency: column header as a clause' $C copy (Add-Text 'README.md' "`n| Option | What it does |`n|---|---|`n| a | b |") 1 "'What it does' starts with 'What'"
    Case 'consistency: clauses allowed in the changelog' $C copy (Edit-Text 'CHANGELOG.md' '## [Unreleased]' "## [Unreleased]`n`n- How it works, where to look.") 0 'PASSED'
    Case 'consistency: valid references in a script' $C copy (Add-Text 'harness/Test-Lint.ps1' "`n# docs/CONTRIBUTING.md#tools https://example.com/x/README.md#nowhere") 0 'PASSED'
    Case 'consistency: annotation in CI' $C copy (Add-Text 'docs/HARNESS.md' "`n[x](./absent.md)") 1 '::error file=docs/HARNESS.md,line=' -Env @{ GITHUB_ACTIONS = 'true' }
    Case 'consistency: no annotation outside CI' $C copy (Add-Text 'docs/HARNESS.md' "`n[x](./absent.md)") 1 '[links]' -Absent '::error'
    Case 'consistency: changelog missing' $C copy (Remove-File 'CHANGELOG.md') 1 '[changelog] CHANGELOG.md is missing'
    Case 'consistency: changelog without Unreleased first' $C copy (Edit-Text 'CHANGELOG.md' '## [Unreleased]' '## [Next]') 1 'the first section must be ## [Unreleased]'
    Case 'consistency: changelog heading without date' $C copy (Edit-Text 'CHANGELOG.md' '## [1.0.0] - 2026-09-27' '## [1.0.0]') 1 "'## [1.0.0]' is not"
    Case 'consistency: changelog unknown subsection' $C copy (Edit-Text 'CHANGELOG.md' '### 🚀 Added' '### Added') 1 "'### Added' is not one of"
    Case 'consistency: changelog link reference missing' $C copy (Edit-Text 'CHANGELOG.md' '[1.0.0]: https' '[1.0]: https') 1 'no link reference for [1.0.0]'
    Case 'consistency: changelog versions not decreasing' $C copy (Add-Release '0.0.1' '2099-01-01' "### 🐛 Fixed`n`n- x") 1 'versions must be in decreasing order ('
    Case 'consistency: changelog dates increasing' $C copy (Add-Release '99.0.0' '2000-01-01' "### 💥 Upgrade`n`n- x") 1 'dates must not increase'
    Case 'consistency: changelog major without Upgrade' $C copy (Add-Release '99.0.0' '2099-01-01' "### 🔥 Removed`n`n- x") 1 '99.0.0 raises MAJOR and has no ### 💥 Upgrade'
    Case 'consistency: changelog major with Upgrade' $C copy (Add-Release '99.0.0' '2099-01-01' "### 💥 Upgrade`n`n- x`n`n### 🔥 Removed`n`n- x") 0 'PASSED'
    Case 'consistency: changelog subsections out of order' $C copy (Add-Release '99.0.0' '2099-01-01' "### 💥 Upgrade`n`n- x`n`n### 🐛 Fixed`n`n- x`n`n### 🚀 Added`n`n- x") 1 "'### 🚀 Added' must come before '### 🐛 Fixed'"
    Case 'consistency: changelog subsection twice' $C copy (Add-Release '99.0.0' '2099-01-01' "### 💥 Upgrade`n`n- x`n`n### 🚀 Added`n`n- x`n`n### 🚀 Added`n`n- x") 1 "'### 🚀 Added' must come before '### 🚀 Added'"

    # --- Test-Workflows.ps1 (zizmor)
    Case 'workflows: real repository' $W real $null 0 'PASSED' -Requires $HasZizmor
    Case 'workflows: checkout keeps the token' $W copy (Edit-Text '.github/workflows/validate.yml' 'persist-credentials: false' '') 1 '[artipacked] .github/workflows/validate.yml:' -Requires $HasZizmor
    Case 'workflows: expression expanded in a script' $W copy (Edit-Text '.github/workflows/validate.yml' 'run: .\harness\Invoke-Harness.ps1 -CommitRange $env:COMMIT_RANGE' 'run: .\harness\Invoke-Harness.ps1 -CommitRange ${{ github.head_ref }}') 1 '[template-injection]' -Requires $HasZizmor
    Case 'workflows: annotation in CI' $W copy (Edit-Text '.github/workflows/validate.yml' 'persist-credentials: false' '') 1 '::error file=.github/workflows/validate.yml,line=' -Env @{ GITHUB_ACTIONS = 'true' } -Requires $HasZizmor

    # --- Test-Lint.ps1 (PSScriptAnalyzer)
    Case 'lint: real repository' $L real $null 0 'PASSED' -Requires $HasAnalyzer
    Case 'lint: Invoke-Expression' $L copy (Add-Text $Script "`nInvoke-Expression `$env:QBIT_PATH") 1 '[PSAvoidUsingInvokeExpression] Sync-QbitProtonPort.ps1:' -Requires $HasAnalyzer
    Case 'lint: empty catch block' $L copy (Add-Text 'harness/Test-Secrets.ps1' "`ntry { 1 } catch { }") 1 '[PSAvoidUsingEmptyCatchBlock] harness/Test-Secrets.ps1:' -Requires $HasAnalyzer
    Case 'lint: suppression that matches nothing' $L copy (Edit-Text $Script "SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', ''," "SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', 'Nothing',") 2 'PSScriptAnalyzer failed' -Requires $HasAnalyzer
    Case 'lint: annotation in CI' $L copy (Add-Text $Script "`nInvoke-Expression `$env:QBIT_PATH") 1 '::error file=Sync-QbitProtonPort.ps1,line=' -Env @{ GITHUB_ACTIONS = 'true' } -Requires $HasAnalyzer

    # --- Test-Unit.ps1 (Pester)
    Case 'unit: real repository' $U real $null 0 'PASSED' -Requires $HasPester
    Case 'unit: port added in the wrong section' $U copy (Edit-Text $Script '$lines.Insert($sectionEnd + 1, "Session\Port=$Port")' '$lines.Add("Session\Port=$Port")') 1 'FAILED: 1 test(s) failed' -Requires $HasPester
    Case 'unit: stale port accepted' $U copy (Edit-Text $Script 'if ($age -gt $MaxPortAge) {' 'if ($false) {') 1 'FAILED: 1 test(s) failed' -Requires $HasPester
    Case 'unit: main block run when dot-sourced' $U copy (Edit-Text $Script "if (`$MyInvocation.InvocationName -eq '.') { return }" '') 1 'FAILED: 1 test(s) failed' -Requires $HasPester
    Case 'unit: annotation in CI' $U copy (Edit-Text $Script 'if ($age -gt $MaxPortAge) {' 'if ($false) {') 1 '::error file=tests/Sync-QbitProtonPort.Tests.ps1,line=' -Env @{ GITHUB_ACTIONS = 'true' } -Requires $HasPester

    # --- Test-Secrets.ps1
    Case 'secrets: real repository' $S real $null 0 'PASSED'
    Case 'secrets: settings file' $S copy (Add-Text '.env' 'QBIT_API_PORT=1') 1 '[files] .env'
    Case 'secrets: log file' $S copy (Add-Text 'logs/sync.log' 'INFO') 1 '[files] logs/sync.log'
    Case 'secrets: certificate key file' $S copy (Add-Text 'ssl/webui.key' 'x') 1 '[files] ssl/webui.key'
    Case 'secrets: private key block' $S copy (Add-Text 'README.md' $PemKey) 1 '[private-key] README.md'
    Case 'secrets: fingerprint' $S copy (Add-Text 'README.md' ('AB' * 32)) 1 '[fingerprint] README.md'
    Case 'secrets: fingerprint with colons' $S copy (Add-Text 'README.md' ((@('AB') * 32) -join ':')) 1 '[fingerprint] README.md'
    Case 'secrets: user folder path' $S copy (Add-Text 'README.md' $UserPath) 1 '[paths] README.md'
    Case 'secrets: path placeholder allowed' $S copy (Add-Text 'README.md' 'C:\Users\<you>\x and %LOCALAPPDATA%') 0 'PASSED'
    Case 'secrets: IPv4 address' $S copy (Add-Text 'AGENTS.md' "WebUI on $Ip") 1 '[ip] AGENTS.md'
    Case 'secrets: annotation without the value' $S copy (Add-Text 'AGENTS.md' "WebUI on $Ip") 1 '::error file=AGENTS.md,line=' -Env @{ GITHUB_ACTIONS = 'true' } -Absent $Ip
    Case 'secrets: local API port' $S copy (Add-Text 'README.md' 'Port 45678 here.') 1 '[local] README.md' -Data @{ '.env' = "QBIT_API_PORT=45678`nQBIT_CERT_SHA256=" }
    Case 'secrets: staged settings file' $S copy (Stage (Add-Text '.env' 'QBIT_API_PORT=1')) 1 '[files] .env is staged' @('-Root', '{root}', '-Staged')
    Case 'secrets: staged IPv4 address' $S copy (Stage (Add-Text 'README.md' "`nWebUI on $Ip")) 1 '[ip] README.md' @('-Root', '{root}', '-Staged')
    Case 'secrets: staged clean change' $S copy (Stage (Add-Text 'README.md' "`nA harmless line.")) 0 'PASSED' @('-Root', '{root}', '-Staged')

    # --- Test-CommitMessage.ps1
    Case 'commit: valid message' $M empty (Message "fix: corrige la lecture du port`n`nLe journal tourne plus tôt que prévu.") 0 '' $MsgArgs
    Case 'commit: comments and scissors ignored' $M empty (Message "docs: précise le README`n# Please enter the commit message`n# ------------------------ >8`n$('mot ' * 80)") 0 '' $MsgArgs
    Case 'commit: merge commit not checked' $M empty (Message "Merge pull request #1 from x/y") 0 '' $MsgArgs
    Case 'commit: tool named by a generator allowed' $M empty (Message "docs: PDF généré par pandoc") 0 '' $MsgArgs
    Case 'commit: no prefix' $M empty (Message 'corrige la lecture du port') 1 'must start with' $MsgArgs
    Case 'commit: unknown prefix' $M empty (Message 'feature: ajoute un réglage') 1 'must start with' $MsgArgs
    Case 'commit: final period' $M empty (Message 'fix: corrige la lecture du port.') 1 'period' $MsgArgs
    Case 'commit: too many words' $M empty (Message "fix: x`n`n$('mot ' * 50)") 1 '52 words' $MsgArgs
    Case 'commit: Co-Authored-By an AI' $M empty (Message "fix: x`n`nCo-Authored-By: Claude <noreply@anthropic.com>") 1 'AI attribution' $MsgArgs
    Case 'commit: generated with an AI' $M empty (Message "fix: x`n`nGenerated with Claude Code") 1 'AI attribution' $MsgArgs
    Case 'commit: path by position, as the hook passes it' $M empty (Message 'corrige la lecture du port') 1 'must start with' @('{root}/MSG')
    Case 'commit range: valid commits' $M empty (Commits 'feat: ajoute un réglage', 'fix: corrige la lecture') 0 'PASSED: 2 commit(s)' $RangeArgs
    Case 'commit range: bad message' $M empty (Commits 'feat: ajoute un réglage', 'corrige la lecture') 1 'must start with' $RangeArgs
    Case 'commit range: merge commit not checked' $M empty (Commits 'feat: ajoute un réglage' -Merge) 0 'PASSED: 2 commit(s)' $RangeArgs
    Case 'commit range: Dependabot commit not checked' $M empty (Commits 'feat: ajoute un réglage' -Dependabot "Bump x from 1.0.0 to 1.0.1.`n`n$('notes ' * 60)") 0 'PASSED: 1 commit(s)' $RangeArgs
    Case 'commit range: unknown range' $M empty (Commits 'feat: ajoute un réglage') 2 'Cannot read the commits' @('-Range', 'nowhere..HEAD', '-Root', '{root}')
    Case 'commit range: annotation in CI' $M empty (Commits 'corrige la lecture') 1 '::error title=commit ' $RangeArgs -Env @{ GITHUB_ACTIONS = 'true' }
)

if ($Check) {
    $Check = [IO.Path]::ChangeExtension($Check, '.ps1')
    $Cases = @($Cases | Where-Object Check -eq $Check)
    if (-not $Cases) { Write-Host "No case for check '$Check'." -ForegroundColor Red; exit 1 }
}

# --- Preparation, one case after the other: alterations are script blocks bound to this session ---------------------
$skipped = 0
$CiVariables = 'GITHUB_ACTIONS', 'GITHUB_STEP_SUMMARY'
$runs = [Collections.Generic.List[object]]::new()
$works = [Collections.Generic.List[string]]::new()
try {
    foreach ($c in $Cases) {
        if ($c.Requires -and -not (& $c.Requires)) {
            Write-Host "skip  $($c.Name) : needs {$($c.Requires.ToString().Trim())}" -ForegroundColor Yellow
            $skipped++
            continue
        }
        $work = Join-Path ([IO.Path]::GetTempPath()) "qbit-harness-$([Guid]::NewGuid().ToString('N').Substring(0, 8))"
        $target = if ($c.Target -eq 'real') { $Root } else { Join-Path $work 'target' }
        $dataDir = Join-Path $work 'data'
        $works.Add($work)
        New-Item -ItemType Directory -Path $dataDir -Force | Out-Null
        foreach ($name in $c.Data.Keys) { Set-Content -Path (Join-Path $dataDir $name) -Value $c.Data[$name] -Encoding utf8 }
        if ($c.Target -ne 'real') { New-Item -ItemType Directory -Path $target | Out-Null }
        if ($c.Target -eq 'copy') { Copy-Repository $target }
        if ($c.Alter) { & $c.Alter $target | Out-Null }
        # The environment of the check's process: its own data folder, and only the CI variables the case sets.
        $environment = @{ QBIT_PROTON_PORT_HOME = $dataDir }
        foreach ($name in $CiVariables) { $environment[$name] = $c.Env[$name] }
        $runs.Add([pscustomobject]@{
            Index       = $runs.Count
            Case        = $c
            Work        = $work
            Script      = Join-Path $PSScriptRoot $c.Check
            Arguments   = @($c.Arguments | ForEach-Object { $_.Replace('{root}', $target) })
            Environment = $environment
        })
    }

    # --- Checks in parallel: one process per case, its environment set on the process, never on this one ------------
    $results = $runs | ForEach-Object -ThrottleLimit ([Environment]::ProcessorCount) -Parallel {
        $info = [Diagnostics.ProcessStartInfo]::new('pwsh')
        foreach ($a in @('-NoProfile', '-File', $_.Script) + $_.Arguments) { $info.ArgumentList.Add($a) }
        $info.UseShellExecute = $false
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
        $info.StandardOutputEncoding = [Text.UTF8Encoding]::new($false)
        $info.StandardErrorEncoding = [Text.UTF8Encoding]::new($false)
        foreach ($name in $_.Environment.Keys) {
            if ($null -eq $_.Environment[$name]) { [void]$info.Environment.Remove($name) }
            else { $info.Environment[$name] = $_.Environment[$name] }
        }
        $process = [Diagnostics.Process]::Start($info)
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        [pscustomobject]@{ Index = $_.Index; Exit = $process.ExitCode; Output = $stdout.Result + $stderr.Result }
    }
} finally {
    foreach ($work in $works) { if (Test-Path $work) { Remove-Item $work -Recurse -Force } }
}

# --- Results, in the order of the cases -----------------------------------------------------------------------------
$failed = 0
foreach ($run in $runs) {
    $result = $results | Where-Object Index -eq $run.Index | Select-Object -First 1
    $c = $run.Case
    $output = if ($result) { $result.Output } else { '' }
    $exit = if ($result) { $result.Exit } else { $null }
    if ($exit -eq $c.Exit -and $output.Contains($c.Expect) -and -not ($c.Absent -and $output.Contains($c.Absent))) {
        Write-Host "ok    $($c.Name)" -ForegroundColor Gray
    } else {
        $failed++
        $without = if ($c.Absent) { ", without '$($c.Absent)'" } else { '' }
        Write-Host "FAIL  $($c.Name) : expected exit $($c.Exit) and '$($c.Expect)'$without, got exit $exit" -ForegroundColor Red
        Write-Host ($output.TrimEnd() -replace '(?m)^', '      ')
    }
}

if ($failed) { Write-Host "FAILED: $failed of $($Cases.Count) case(s) failed." -ForegroundColor Red; exit 1 }
Write-Host "PASSED: $($Cases.Count - $skipped) cases$(if ($skipped) { ", $skipped skipped" })." -ForegroundColor Green
exit 0
