# Based on the OpenAI Codex status line provider example (Apache-2.0).
# Adapted for Windows PowerShell with three-line rendering, Git branch lookup, and JST reset times.

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Console]::InputEncoding = [Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

$resourceUri = 'ui://ichikawa-statusline/footer'
$snapshotKey = 'com.openai/codex-statusline-state'
$separator = [string][char]0x00B7
$gitCommand = Get-Command git.exe -CommandType Application -ErrorAction SilentlyContinue |
    Select-Object -First 1 -ExpandProperty Source
$gitCache = @{}
$japanTime = [TimeZoneInfo]::FindSystemTimeZoneById('Tokyo Standard Time')
# RGB colors from ichikawa's palette, with a darker cyan for the weekly limit.
$palette = @{
    Model = '#87AFD7'
    Metadata = '#A8A8A8'
    Branch = '#FF5F00'
    Context = '#5FFF00'
    FiveHour = '#87D7D7'
    Weekly = '#659F9F'
    Cost = '#D7AF5F'
    Warning = 'yellow'
    Critical = 'red'
}
$effortColors = @{
    low = '#FFC107'
    medium = '#4EBA65'
    high = '#B1B9F9'
    xhigh = '#AF87FF'
}
$footerTool = @{
    name = 'statusline'
    title = 'Ichikawa-style three-line status'
    description = 'Display model, workspace, context, and usage limits in the Codex footer.'
    inputSchema = @{ type = 'object'; properties = @{} }
    _meta = @{ 'openai/ui' = @{ entrypoints = @(@{ type = 'statusline'; resourceUri = $resourceUri }) } }
}

function New-Text([string]$Text, [string]$Color) {
    @{ type = 'text'; props = @{ color = $Color }; children = @($Text) }
}

function New-Line([object[]]$Fields) {
    $children = @(
        for ($i = 0; $i -lt $Fields.Count; $i++) {
            if ($i -gt 0) { New-Text $separator $palette.Metadata }
            $Fields[$i]
        }
    )
    @{ type = 'row'; props = @{ gap = 1; wrap = 'nowrap' }; children = $children }
}

function Get-GitBranch([string]$Directory) {
    if (!$gitCommand -or !$Directory) { return }
    $now = [DateTimeOffset]::UtcNow
    $cached = $gitCache[$Directory]
    if ($cached -and $cached.Expires -gt $now) { return $cached.Branch }

    # Stdio belongs to MCP. Capture Git's output without inheriting its stderr.
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $gitCommand
    $start.WorkingDirectory = $Directory
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = [Text.Encoding]::UTF8
    $start.Arguments = 'symbolic-ref --quiet --short HEAD'
    $branch = $null
    $process = $null
    try {
        $process = [Diagnostics.Process]::Start($start)
        if (!$process.WaitForExit(500)) { $process.Kill() }
        elseif ($process.ExitCode -eq 0) { $branch = $process.StandardOutput.ReadToEnd().Trim() }
    } catch [ComponentModel.Win32Exception] {
        # A missing or inaccessible directory can occur when switching chats.
    } finally {
        if ($process) { $process.Dispose() }
    }
    if ($gitCache.Count -ge 128) { $gitCache.Clear() }
    $gitCache[$Directory] = @{ Branch = $branch; Expires = $now.AddSeconds(3) }
    return $branch
}

function New-Limit([string]$Label, $Window, [string]$TimeFormat, [string]$NormalColor) {
    if ($null -eq $Window.used_percent) { return }
    $used = [math]::Round([double]$Window.used_percent, [MidpointRounding]::AwayFromZero)
    $labelText = "$Label ${used}% used"
    if ($Window.resets_at -gt 0) {
        $reset = [DateTimeOffset]::FromUnixTimeSeconds([long]$Window.resets_at)
        $localReset = [TimeZoneInfo]::ConvertTime($reset, $japanTime)
        $labelText += " $([char]0x21BB) $($localReset.ToString($TimeFormat, [Globalization.CultureInfo]::InvariantCulture)) JST"
    }
    $color = if ($used -ge 90) { $palette.Critical } else { $NormalColor }
    New-Text $labelText $color
}

function New-Footer($State) {
    $model = $State.thread.model
    $version = $State.app.cli_version
    $identity = @(
        if ($model.display_name) { New-Text $model.display_name $palette.Model }
        elseif ($model.id) { New-Text $model.id $palette.Model }
        else { New-Text 'Codex' $palette.Model }
        if ($model.reasoning_level) {
            $color = $effortColors[$model.reasoning_level]
            if (!$color) { $color = $palette.Metadata }
            New-Text $model.reasoning_level $color
        }
        if ($version) { New-Text "Codex $version" $palette.Metadata }
    )

    $directory = [string]$State.thread.workspace.cwd
    $folder = if ($directory) { Split-Path -Path $directory -Leaf }
    if (!$folder) { $folder = $directory }
    if (!$folder) { $folder = 'Workspace pending' }
    $location = @(
        New-Text $folder 'primary'
        $branch = Get-GitBranch $directory
        if ($branch) { New-Text $branch $palette.Branch }
    )

    $buckets = @($State.account.rate_limits | Where-Object { $_ })
    $bucket = $buckets | Where-Object limit_id -EQ 'codex' | Select-Object -First 1
    if (!$bucket -and $buckets.Count -eq 1) { $bucket = $buckets[0] }
    $windows = @($bucket.primary_limit, $bucket.secondary_limit)
    $usage = @(
        $context = $State.thread.usage.context.used_percentage
        if ($null -ne $context) {
            $used = [math]::Round([double]$context, [MidpointRounding]::AwayFromZero)
            $color = if ($used -ge 90) { $palette.Critical }
                elseif ($used -ge 80) { $palette.Warning }
                else { $palette.Context }
            New-Text "Context ${used}% used" $color
        }
        $cost = $State.thread.usage.cost.total_cost_usd
        if ($null -ne $cost) {
            $dollars = ([double]$cost).ToString('F2', [Globalization.CultureInfo]::InvariantCulture)
            New-Text ('USD ' + $dollars) $palette.Cost
        }
        New-Limit '5h' ($windows | Where-Object window_minutes -EQ 300 | Select-Object -First 1) 'HH:mm' $palette.FiveHour
        New-Limit '7d' ($windows | Where-Object window_minutes -EQ 10080 | Select-Object -First 1) 'ddd HH:mm' $palette.Weekly
    )
    if (!$usage.Count) { $usage = @(New-Text 'Usage pending' $palette.Metadata) }
    @{
        type = 'col'
        props = @{ gap = 0 }
        children = @((New-Line $identity), (New-Line $location), (New-Line $usage))
    }
}

while ($null -ne ($line = [Console]::ReadLine())) {
    $reply = @{ jsonrpc = '2.0'; id = $null }
    try {
        $request = ConvertFrom-Json -InputObject $line -ErrorAction Stop
    } catch {
        $reply.error = @{ code = -32700; message = 'Parse error' }
        [Console]::WriteLine((ConvertTo-Json -InputObject $reply -Compress -Depth 20))
        continue
    }
    if ($request -isnot [pscustomobject] -or $request.method -isnot [string]) {
        $reply.error = @{ code = -32600; message = 'Invalid request' }
    } elseif (!$request.PSObject.Properties['id']) {
        continue
    } else {
        $reply.id = $request.id
        try {
            switch -Exact ($request.method) {
                'initialize' {
                    $reply.result = @{
                        protocolVersion = '2025-06-18'
                        capabilities = @{ tools = @{}; resources = @{} }
                        serverInfo = @{ name = 'ichikawa-statusline'; version = '1.0.0' }
                    }
                }
                'ping' { $reply.result = @{} }
                'tools/list' { $reply.result = @{ tools = @($footerTool) } }
                'tools/call' {
                    $reply.result = @{ content = @(@{ type = 'text'; text = "Footer resource: $resourceUri" }) }
                }
                'resources/list' {
                    $reply.result = @{ resources = @(@{ name = 'footer'; uri = $resourceUri; mimeType = 'application/json' }) }
                }
                'resources/templates/list' { $reply.result = @{ resourceTemplates = @() } }
                'resources/read' {
                    if ($request.params.uri -ne $resourceUri) {
                        $reply.error = @{ code = -32602; message = 'Unknown footer resource' }
                        break
                    }
                    $tree = New-Footer $request.params._meta.$snapshotKey
                    $reply.result = @{ contents = @(@{
                        uri = $resourceUri
                        mimeType = 'application/json'
                        text = ConvertTo-Json -InputObject $tree -Compress -Depth 20
                    }) }
                }
                default { $reply.error = @{ code = -32601; message = 'Method not found' } }
            }
        } catch {
            [Console]::Error.WriteLine($_.Exception.Message)
            $reply.error = @{ code = -32603; message = 'Footer rendering failed' }
        }
    }
    [Console]::WriteLine((ConvertTo-Json -InputObject $reply -Compress -Depth 20))
}
