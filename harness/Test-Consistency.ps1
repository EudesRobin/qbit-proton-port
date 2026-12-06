#Requires -Version 7.3
<#
.SYNOPSIS
    Checks that Sync-QbitProtonPort.ps1, its settings template and the Markdown files agree. Exit 0 = passed, 1 = failed.

.DESCRIPTION
    Rules:
      1. The script parses without errors.
      2. Every script parameter appears in the user documentation (README.md and docs/user/*.md) as -Name.
      3. Every setting in .env.example and every overriding environment variable appears in the user documentation.
      4. No omission: every error (throw), warning (Write-Log WARN) and WebUI diagnostic of the script
         is matched by a row of the tables of docs/user/TROUBLESHOOTING.md.
      5. No stale entry: every message fragment quoted in the troubleshooting tables exists in the script.
      6. Every relative link in the Markdown files resolves, inline or reference-style.
      7. Every anchor (#heading) of a link to a Markdown file matches a heading of that file.
      8. Every setting the script reads (Get-Setting) is in .env.example.
      9. Every Markdown table has at least one data row.
     10. No text follows a closing code fence on its line: GitHub would keep the block open to the end of the file.
     11. CHANGELOG.md follows Keep a Changelog: its first section is ## [Unreleased], the others are
         ## [X.Y.Z] - YYYY-MM-DD with decreasing versions and dates, subsections are among 💥 Upgrade,
         🚀 Added, 🔄 Changed, ⏳ Deprecated, 🔥 Removed, 🐛 Fixed, 🔒 Security, 📝 Documentation, 🧹 Maintenance,
         each once and in that order, every section has a link reference, and a version raising MAJOR has a
         💥 Upgrade subsection.
     12. No section sign (U+00A7) outside code, in the Markdown files and in the files of rule 15: a reference to a
         section is a link to its anchor.
     13. A Markdown line outside code blocks, tables and @formatter:off/on blocks is 120 characters at most, and doesn't
         start with ':', ';', '?' or '!'. A full-line comment of the files of rule 15 is 120 characters at most.
     14. A file under docs/ over 100 lines has a ## Contents section that links to each of its other level-2 sections.
     15. In the PowerShell files, workflows, git hooks and harness/requirements.txt, a section is referred to as
         <file>.md#<anchor>, path from the root: the form ([see ]<file>.md, <Section>) is refused, and the file and the
         anchor exist. harness/Test-Harness.ps1 is skipped: its broken cases are written on purpose.
     16. Outside CHANGELOG.md, no Markdown heading or table column header starts with What, When, Where, Why or How:
         a heading is a noun phrase.

    Troubleshooting rows quote the static part of a message in backticks; "..." stands for a variable part.
    A message is matched when one of its static parts (10+ characters) and a quoted fragment contain each other.

    On GitHub Actions, each problem is also an error annotation on its file, and on its line when known.

.PARAMETER Root
    Repository root. Defaults to the parent of this folder; point it to a copy to see a rule fail.
#>
param([string] $Root = (Split-Path $PSScriptRoot -Parent))

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$ScriptFile = 'Sync-QbitProtonPort.ps1'
$ScriptPath = Join-Path $Root $ScriptFile
$ReadmePath = Join-Path $Root 'README.md'
$UserDocsDir = Join-Path $Root 'docs/user'
$TroubleshootingFile = 'docs/user/TROUBLESHOOTING.md'
$EnvExample = Join-Path $Root '.env.example'
$Failures   = [Collections.Generic.List[string]]::new()
. (Join-Path $PSScriptRoot 'GitHubActions.ps1')
# File is relative to Root, with forward slashes: the annotation points to it in the pull request.
function Fail([string] $Rule, [string] $Message, [string] $File, [int] $Line) {
    $Failures.Add("[$Rule] $Message")
    Write-GitHubError $Rule $Message $File $Line
}

# Environment variables the script only reads from Windows, not user-facing settings.
$SystemEnv = 'LOCALAPPDATA', 'APPDATA', 'USERNAME', 'USERDOMAIN'
$MinLength = 10
$TrimChars = [char[]]" `t.,:;()'`"!?"

# User documentation: the README and the files under docs/user/.
$userDocs = (@(Get-Item $ReadmePath) + @(Get-ChildItem $UserDocsDir -Filter *.md -File -ErrorAction SilentlyContinue) |
    ForEach-Object { Get-Content $_.FullName -Raw -Encoding utf8 }) -join "`n"
$scriptText = Get-Content $ScriptPath -Raw -Encoding utf8
$templateNames = foreach ($line in Get-Content $EnvExample -Encoding utf8) {
    if ($line -match '^\s*([A-Z0-9_]+)\s*=') { $Matches[1] }
}

# --- 1. Parse --------------------------------------------------------------------
$tokens = $null; $parseErrors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$tokens, [ref]$parseErrors)
foreach ($e in $parseErrors) { Fail 'parse' "line $($e.Extent.StartLineNumber): $($e.Message)" $ScriptFile $e.Extent.StartLineNumber }

# --- 2. Parameters ---------------------------------------------------------------------
foreach ($p in $ast.ParamBlock.Parameters) {
    $name = $p.Name.VariablePath.UserPath
    if ($userDocs -notmatch "-$name\b") { Fail 'params' "parameter -$name is not documented in the user documentation" $ScriptFile $p.Extent.StartLineNumber }
}

# --- 3. Settings and environment variables ------------------------------------------
foreach ($name in $templateNames) {
    if ($userDocs -notmatch "``$name``") { Fail 'settings' "setting $name (.env.example) is not documented in the user documentation" '.env.example' }
}
$envVars = $ast.FindAll({ param($n) $n -is [Management.Automation.Language.VariableExpressionAst] -and
        $n.VariablePath.DriveName -eq 'env' }, $true) |
    ForEach-Object { $_.VariablePath.UserPath -replace '^env:', '' } | Sort-Object -Unique
foreach ($v in $envVars | Where-Object { $_ -notin $SystemEnv }) {
    if ($userDocs -notmatch "``$v``") { Fail 'settings' "environment variable $v is not documented in the user documentation" $ScriptFile }
}

# --- Arguments of a command call, by parameter name then by position ----------------------
function Get-CommandArguments([Management.Automation.Language.CommandAst] $Command, [string[]] $Positional) {
    $bound = @{}; $position = 0
    $elements = $Command.CommandElements
    for ($i = 1; $i -lt $elements.Count; $i++) {
        $e = $elements[$i]
        if ($e -is [Management.Automation.Language.CommandParameterAst]) {
            if ($e.Argument) { $bound[$e.ParameterName] = $e.Argument }
            elseif ($i + 1 -lt $elements.Count) { $bound[$e.ParameterName] = $elements[++$i] }
        } elseif ($position -lt $Positional.Count) {
            while ($position -lt $Positional.Count -and $bound.ContainsKey($Positional[$position])) { $position++ }
            if ($position -lt $Positional.Count) { $bound[$Positional[$position++]] = $e }
        }
    }
    return $bound
}

# --- 8. Settings read by the script are in the template -----------------------------------
foreach ($c in $ast.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] -and
        $n.GetCommandName() -eq 'Get-Setting' }, $true)) {
    $name = (Get-CommandArguments $c 'Settings', 'Name')['Name']
    if ($name -is [Management.Automation.Language.StringConstantExpressionAst] -and $name.Value -notin $templateNames) {
        Fail 'template' "line $($c.Extent.StartLineNumber): setting $($name.Value) is read by the script but missing from .env.example" $ScriptFile $c.Extent.StartLineNumber
    }
}

# --- Messages of the script ----------------------------------------------------------
function Get-StaticParts([Management.Automation.Language.Ast] $Node) {
    # Unwrap ('format {0}' -f ...) and (...) to the string literal.
    while ($Node -is [Management.Automation.Language.ParenExpressionAst] -or
           $Node -is [Management.Automation.Language.PipelineAst] -or
           $Node -is [Management.Automation.Language.CommandExpressionAst] -or
           $Node -is [Management.Automation.Language.BinaryExpressionAst]) {
        $Node = switch ($Node.GetType().Name) {
            'ParenExpressionAst'    { $Node.Pipeline }
            'PipelineAst'           { $Node.PipelineElements[0] }
            'CommandExpressionAst'  { $Node.Expression }
            'BinaryExpressionAst'   { $Node.Left }
        }
    }
    if ($Node -isnot [Management.Automation.Language.StringConstantExpressionAst] -and
        $Node -isnot [Management.Automation.Language.ExpandableStringExpressionAst]) { return @() }
    $raw = $Node.Extent.Text.Substring(1, $Node.Extent.Text.Length - 2)
    # Cut at variables, subexpressions and format placeholders: what remains is always shown as is.
    return @($raw -split '\$\((?>[^()]|\((?<d>)|\)(?<-d>))*\)|\$[\w:]+|\{\d+(:[^}]*)?\}' |
        ForEach-Object { $_.Trim($TrimChars) } | Where-Object { $_.Length -ge $MinLength })
}

$messages = [Collections.Generic.List[object]]::new()
foreach ($t in $ast.FindAll({ param($n) $n -is [Management.Automation.Language.ThrowStatementAst] -and $n.Pipeline }, $true)) {
    $messages.Add([pscustomobject]@{ Line = $t.Extent.StartLineNumber; Parts = @(Get-StaticParts $t.Pipeline) })
}
foreach ($c in $ast.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] -and
        $n.GetCommandName() -eq 'Write-Log' }, $true)) {
    $arguments = Get-CommandArguments $c 'Level', 'Message'
    if ($arguments['Level'] -and $arguments['Level'].Extent.Text.Trim("'`"") -eq 'WARN' -and $arguments['Message']) {
        $messages.Add([pscustomobject]@{ Line = $c.Extent.StartLineNumber; Parts = @(Get-StaticParts $arguments['Message']) })
    }
}
$diag = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-WebUiDiagnostic' }, $true)
if ($diag) {
    foreach ($r in $diag.FindAll({ param($n) $n -is [Management.Automation.Language.ReturnStatementAst] -and $n.Pipeline }, $true)) {
        $messages.Add([pscustomobject]@{ Line = $r.Extent.StartLineNumber; Parts = @(Get-StaticParts $r.Pipeline) })
    }
}

# --- Troubleshooting fragments ----------------------------------------------------------
$troubleshootingPath = Join-Path $Root $TroubleshootingFile
$section = if (Test-Path $troubleshootingPath) { Get-Content $troubleshootingPath -Raw -Encoding utf8 } else { '' }
if (-not $section) { Fail 'troubleshooting' "$TroubleshootingFile is missing or empty" $TroubleshootingFile }
$fragments = foreach ($row in $section -split "`r?`n" | Where-Object { $_ -match '^\|\s*`' }) {
    $firstCell = ($row -split '(?<!\\)\|')[1]
    foreach ($m in [regex]::Matches($firstCell, '`([^`]+)`')) {
        foreach ($piece in $m.Groups[1].Value -split '\.\.\.') {
            $piece = $piece.Trim($TrimChars)
            if ($piece.Length -ge 3) { $piece }
        }
    }
}

# --- 4. No omission --------------------------------------------------------------------
foreach ($msg in $messages) {
    if (-not $msg.Parts) { continue }   # bare rethrow or fully dynamic message
    $covered = $msg.Parts | Where-Object { $part = $_
        $fragments | Where-Object { $_.Length -ge $MinLength -and ($part.Contains($_) -or $_.Contains($part)) } }
    if (-not $covered) { Fail 'omission' "line $($msg.Line): '$($msg.Parts[0])' has no row in $TroubleshootingFile" $ScriptFile $msg.Line }
}

# --- 5. No stale entry -------------------------------------------------------------------
foreach ($f in $fragments | Sort-Object -Unique) {
    if (-not $scriptText.Contains($f)) { Fail 'stale' "$TroubleshootingFile quotes '$f', which the script no longer contains" $TroubleshootingFile }
}

# --- Markdown files: lines outside fenced code blocks ----------------------------------------
function Get-LineNumber([string] $Text, [int] $Index) { ($Text.Substring(0, $Index) -split "`n").Count }

function Get-ProseLines([string] $Text) {
    $inFence = $false
    foreach ($line in $Text -split "`r?`n") {
        if ($line -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
        if (-not $inFence) { $line }
    }
}

# GitHub heading anchors: lower case, punctuation dropped, spaces to hyphens, -1, -2... for duplicates.
function Get-Slug([string] $Heading) { ($Heading.ToLowerInvariant() -replace '[^\p{L}\p{Nd}\s_-]', '') -replace '\s', '-' }

function Get-Anchors([string] $Path) {
    $seen = @{}
    foreach ($line in Get-ProseLines (Get-Content $Path -Raw -Encoding utf8)) {
        if ($line -notmatch '^#{1,6}\s+(.+?)\s*#*\s*$') { continue }
        $slug = Get-Slug $Matches[1]
        if ($seen.ContainsKey($slug)) { $seen[$slug]++; "$slug-$($seen[$slug])" } else { $seen[$slug] = 0; $slug }
    }
}

$mdFiles = Get-ChildItem $Root -Recurse -Filter *.md -File | Where-Object FullName -notmatch '\\\.git\\'
$anchorCache = @{}
$SectionSign = [string][char]0xA7
$MaxWidth = 120
$ContentsMinLines = 100
foreach ($md in $mdFiles) {
    $rel = [IO.Path]::GetRelativePath($Root, $md.FullName) -replace '\\', '/'
    $text = Get-Content $md.FullName -Raw -Encoding utf8
    $prose = @(Get-ProseLines $text)

    # --- 10. Closing fences carry no text ----------------------------------------------------------
    $inFence = $false
    $n = 0
    foreach ($line in $text -split "`r?`n") {
        $n++
        if ($line -notmatch '^\s*(```|~~~)') { continue }
        if ($inFence -and $line -match '^\s*(```|~~~)\s*\S') { Fail 'fences' "${rel}: line ${n}: text after a closing fence" $rel $n }
        $inFence = -not $inFence
    }

    # --- 12. Section sign and 13. line width ---------------------------------------------------
    $inFence = $false; $off = $false; $n = 0
    foreach ($line in $text -split "`r?`n") {
        $n++
        if ($line -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
        if ($inFence) { continue }
        if (($line -replace '`[^`]*`', '').Contains($SectionSign)) {
            Fail 'section-sign' "${rel}: line ${n}: section sign outside code: link to the section's anchor instead" $rel $n
        }
        # A marker is a line of its own: a mention in the text doesn't count.
        if ($line -match '^\s*<!-- @formatter:off -->\s*$') { $off = $true; continue }
        if ($line -match '^\s*<!-- @formatter:on -->\s*$') { $off = $false; continue }
        if ($off -or $line -match '^\s*\|') { continue }
        $width = [Globalization.StringInfo]::new($line).LengthInTextElements
        if ($width -gt $MaxWidth) { Fail 'width' "${rel}: line ${n}: $width characters, over $MaxWidth" $rel $n }
        if ($line -match '^\s*([:;?!])') { Fail 'width' "${rel}: line ${n}: starts with '$($Matches[1])'" $rel $n }
    }

    # --- 16. Headings and column headers are noun phrases ---------------------------------------
    if ($rel -ne 'CHANGELOG.md') {
        $n = 0; $inFence = $false; $previous = $null
        foreach ($line in $text -split "`r?`n") {
            $n++
            if ($line -match '^\s*(```|~~~)') { $inFence = -not $inFence; $previous = $null; continue }
            if ($inFence) { continue }
            $titles = @(); $at = $n
            if ($line -cmatch '^#{1,6}\s+(.+?)\s*$') { $titles = @($Matches[1]) }
            # A column header is the row above a separator row.
            if ($previous -match '^\s*\|' -and $line -match '^\s*\|?\s*:?-{3,}:?\s*(\|\s*:?-{3,}:?\s*)+\|?\s*$') {
                $titles = @($previous.Trim().Trim('|') -split '\|' | ForEach-Object { $_.Trim() }); $at = $n - 1
            }
            foreach ($title in $titles) {
                if ($title -cmatch '^(\d+(\.\d+)*\.?\s+)?(What|When|Where|Why|How)\b') {
                    Fail 'wording' "${rel}: line ${at}: '$title' starts with '$($Matches[3])': write a noun phrase" $rel $at
                }
            }
            $previous = $line
        }
    }

    # --- 14. Contents of a long document ----------------------------------------------------------
    if ($rel -like 'docs/*' -and ($text.TrimEnd() -split "`r?`n").Count -gt $ContentsMinLines) {
        $sections = @($prose | Where-Object { $_ -match '^##\s+[^#]' } | ForEach-Object { Get-Slug ($_ -replace '^##\s+', '').Trim() })
        $contents = [regex]::Match($text, '(?ms)^##\s+Contents\s*$(.*?)(?=^##\s|\z)')
        if (-not $contents.Success) { Fail 'contents' "${rel}: over $ContentsMinLines lines and no ## Contents section" $rel }
        else {
            foreach ($slug in $sections | Where-Object { $_ -ne 'contents' }) {
                if (-not $contents.Groups[1].Value.Contains("(#$slug)")) {
                    Fail 'contents' "${rel}: ## Contents doesn't link to #$slug" $rel (Get-LineNumber $text $contents.Index)
                }
            }
        }
    }

    # --- 6. Relative links and 7. anchors ------------------------------------------------------
    $links = @([regex]::Matches($text, '\]\(([^)\s#]*)(#[^)\s]*)?\)')) +
             @([regex]::Matches($text, '(?m)^ {0,3}\[[^\]]+\]:\s*<?([^>\s#]*)(#[^>\s]*)?>?'))
    foreach ($m in $links) {
        $target = $m.Groups[1].Value
        $anchor = $m.Groups[2].Value.TrimStart('#')
        if ($target -match '^[a-z]+:') { continue }   # http:, https:, mailto:
        $path = if ($target) { Join-Path $md.DirectoryName $target } else { $md.FullName }
        if (-not (Test-Path $path)) { Fail 'links' "${rel}: link '$target' doesn't resolve" $rel (Get-LineNumber $text $m.Index); continue }
        if (-not $anchor -or $path -notmatch '\.md$') { continue }
        $full = (Resolve-Path $path).Path
        if (-not $anchorCache.ContainsKey($full)) { $anchorCache[$full] = @(Get-Anchors $full) }
        if ($anchor -notin $anchorCache[$full]) {
            Fail 'anchors' "${rel}: anchor '#$anchor' matches no heading of $(Split-Path $full -Leaf)" $rel (Get-LineNumber $text $m.Index)
        }
    }

    # --- 9. Tables have rows ---------------------------------------------------------------------
    for ($i = 0; $i -lt $prose.Count; $i++) {
        # A separator row has at least one pipe; a bare --- is a horizontal rule.
        if ($prose[$i] -notmatch '\|' -or $prose[$i] -notmatch '^\s*\|?\s*:?-{3,}:?\s*(\|\s*:?-{3,}:?\s*)*\|?\s*$') { continue }
        if ($i + 1 -ge $prose.Count -or $prose[$i + 1] -notmatch '^\s*\|') {
            Fail 'tables' "${rel}: table header '$($prose[$i - 1].Trim())' has no row" $rel
        }
    }
}

# --- 15. Section references and 12. section sign in scripts, workflows and hooks -----------------
$refFiles = @(Get-ChildItem $Root -Recurse -File -Include *.ps1, *.psd1, *.yml, *.yaml) +
            @(Get-ChildItem (Join-Path $Root '.githooks') -File -ErrorAction SilentlyContinue) +
            @(Get-Item (Join-Path $Root 'harness/requirements.txt') -ErrorAction SilentlyContinue) |
    Where-Object { $_.FullName -notmatch '\\\.git\\' -and $_.Name -ne 'Test-Harness.ps1' }
foreach ($file in $refFiles) {
    $rel = [IO.Path]::GetRelativePath($Root, $file.FullName) -replace '\\', '/'
    $text = Get-Content $file.FullName -Raw -Encoding utf8
    if ($text.Contains($SectionSign)) { Fail 'section-sign' "${rel}: section sign: refer to a section as <file>.md#<anchor>" $rel }
    $n = 0
    foreach ($line in $text -split "`r?`n") {
        $n++
        if ($line -match '^\s*#' -and $line.Length -gt $MaxWidth) { Fail 'width' "${rel}: line ${n}: comment of $($line.Length) characters, over $MaxWidth" $rel $n }
    }
    foreach ($m in [regex]::Matches($text, '\((?:see )?([\w./-]+\.md), [A-Z][^)]*\)')) {
        Fail 'refs' "${rel}: '$($m.Value)': write the section as <file>.md#<anchor>" $rel (Get-LineNumber $text $m.Index)
    }
    foreach ($m in [regex]::Matches($text, '(?<![\w/:.-])([\w./-]+\.md)#([\w-]+)')) {
        $line = Get-LineNumber $text $m.Index
        $path = Join-Path $Root $m.Groups[1].Value
        if (-not (Test-Path $path)) { Fail 'refs' "${rel}: '$($m.Value)': no file $($m.Groups[1].Value) from the root" $rel $line; continue }
        $full = (Resolve-Path $path).Path
        if (-not $anchorCache.ContainsKey($full)) { $anchorCache[$full] = @(Get-Anchors $full) }
        if ($m.Groups[2].Value -notin $anchorCache[$full]) {
            Fail 'refs' "${rel}: '$($m.Value)': anchor matches no heading of $(Split-Path $full -Leaf)" $rel $line
        }
    }
}

# --- 11. Changelog -----------------------------------------------------------------------------
$ChangelogFile = 'CHANGELOG.md'
# Keep a Changelog categories, plus Documentation and Maintenance, each with its emoji (docs/CONTRIBUTING.md#changelog).
$ChangelogSections = '💥 Upgrade', '🚀 Added', '🔄 Changed', '⏳ Deprecated', '🔥 Removed', '🐛 Fixed', '🔒 Security',
                     '📝 Documentation', '🧹 Maintenance'
$changelogPath = Join-Path $Root $ChangelogFile
$releases = [Collections.Generic.List[object]]::new()
if (-not (Test-Path $changelogPath)) { Fail 'changelog' "$ChangelogFile is missing" $ChangelogFile }
else {
    $changelog = Get-Content $changelogPath -Raw -Encoding utf8
    $n = 0; $headings = 0; $current = $null
    foreach ($line in $changelog -split "`r?`n") {
        $n++
        if ($line -match '^##\s+(.+?)\s*$') {
            $heading = $Matches[1]; $headings++; $current = $null
            if ($headings -eq 1) {
                if ($heading -ne '[Unreleased]') { Fail 'changelog' "${ChangelogFile}: line ${n}: the first section must be ## [Unreleased]" $ChangelogFile $n }
                continue
            }
            $date = [datetime]::MinValue
            if ($heading -match '^\[(\d+\.\d+\.\d+)\] - (\d{4}-\d\d-\d\d)$' -and
                [datetime]::TryParseExact($Matches[2], 'yyyy-MM-dd', $null, 'None', [ref]$date)) {
                $current = [pscustomobject]@{ Version = [version]$Matches[1]; Date = $date; Line = $n
                                              Sections = [Collections.Generic.List[string]]::new() }
                $releases.Add($current)
            } else {
                Fail 'changelog' "${ChangelogFile}: line ${n}: '## $heading' is not '## [X.Y.Z] - YYYY-MM-DD'" $ChangelogFile $n
            }
        } elseif ($line -match '^###\s+(.+?)\s*$') {
            if ($Matches[1] -notin $ChangelogSections) {
                Fail 'changelog' "${ChangelogFile}: line ${n}: '### $($Matches[1])' is not one of: $($ChangelogSections -join ', ')" $ChangelogFile $n
            } elseif ($current) {
                $previous = if ($current.Sections.Count) { $ChangelogSections.IndexOf($current.Sections[-1]) } else { -1 }
                if ($ChangelogSections.IndexOf($Matches[1]) -le $previous) {
                    Fail 'changelog' "${ChangelogFile}: line ${n}: '### $($Matches[1])' must come before '### $($current.Sections[-1])', once" $ChangelogFile $n
                }
                $current.Sections.Add($Matches[1])
            }
        }
    }
    if (-not $headings) { Fail 'changelog' "$ChangelogFile has no ## [Unreleased] section" $ChangelogFile }
    for ($i = 1; $i -lt $releases.Count; $i++) {
        $newer = $releases[$i - 1]; $older = $releases[$i]
        if ($older.Version -ge $newer.Version) {
            Fail 'changelog' "${ChangelogFile}: line $($older.Line): versions must be in decreasing order ($($older.Version) after $($newer.Version))" $ChangelogFile $older.Line
        }
        if ($older.Date -gt $newer.Date) {
            Fail 'changelog' "${ChangelogFile}: line $($older.Line): dates must not increase down the file" $ChangelogFile $older.Line
        }
        if ($newer.Version.Major -gt $older.Version.Major -and '💥 Upgrade' -notin $newer.Sections) {
            Fail 'changelog' "${ChangelogFile}: line $($newer.Line): $($newer.Version) raises MAJOR and has no ### 💥 Upgrade section" $ChangelogFile $newer.Line
        }
    }
    foreach ($name in @('Unreleased') + @($releases | ForEach-Object { "$($_.Version)" })) {
        if ($changelog -notmatch "(?m)^\[$([regex]::Escape($name))\]:\s*https://") {
            Fail 'changelog' "${ChangelogFile}: no link reference for [$name]" $ChangelogFile
        }
    }
}

# --- Result ---------------------------------------------------------------------------------
if ($Failures.Count) {
    $Failures | ForEach-Object { Write-Host $_ -ForegroundColor Red }
    Write-Host "FAILED: $($Failures.Count) problem(s)." -ForegroundColor Red
    exit 1
}
Write-Host ("PASSED: {0} parameters, {1} messages, {2} troubleshooting fragments, {3} Markdown files, {4} releases checked." -f
    $ast.ParamBlock.Parameters.Count, $messages.Count, @($fragments).Count, @($mdFiles).Count, $releases.Count) -ForegroundColor Green
exit 0
