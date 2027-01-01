<#
.SYNOPSIS
    Finds actions in the menus that change the server although dry-run mode is on.

.DESCRIPTION
    In dry-run mode an action has two ways: it puts itself into the queue with Push-DryRunStep, or it
    stops with Test-DryRunStop. This script reads the modules and runs nothing in them. It follows every
    call from the main menu and the favorites, and reports each command that changes something and has
    neither of the two in front of it.

    What may run in dry-run mode is in the list $allowed, with the reason. The actions of the command line
    and batch mode aren't checked here: they don't know the queue.

    The exit code is 0 if it finds nothing and 1 if it finds something.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File Tests\dryrun-check.ps1
#>
param([string]$Path)

if (-not $Path) { $Path = Join-Path (Split-Path -Parent $PSScriptRoot) 'Modules' }

# A command that starts with one of these words changes something, unless it's in the list after it.
$changes = '^(Set|New|Remove|Install|Uninstall|Enable|Disable|Add|Stop|Start|Restart|Rename|Clear|Format|Initialize|Resize|Move|Register|Unregister|Grant|Revoke|Update|Repair|Suspend|Resume|Connect|Disconnect|Import|Restore|Reset|Invoke|Checkpoint|Optimize|Merge|Convert|Mount|Dismount|Export|Complete|Save|Sync|Switch|Undo|Unblock|Write-Volume|Limit|Approve|Deny|Expand|Publish|Unpublish|Use|Backup|Protect|Unprotect|Lock|Unlock|Join|Copy|Edit|Block|Compress|Out-File)(-|$)'
$harmless = '^(Start-Sleep|New-Object|Add-Type|Add-Member|Set-Variable|New-Variable|Remove-Variable|Clear-Host|Import-Module|Remove-Module|Start-Job|Stop-Job|Remove-Job|New-TimeSpan|Set-StrictMode|Start-Transcript|Stop-Transcript|Invoke-Command|Import-Csv|Import-Clixml|Invoke-RestMethod|Invoke-WebRequest|New-CimSession|Remove-CimSession|New-PSSession|Remove-PSSession|New-ScheduledTask(Action|Trigger|SettingsSet|Principal)|New-PSSessionOption|New-CimSessionOption|Format-(Table|List|Wide|Custom|Hex)|Set-Clipboard|Join-Path|Export-ScheduledTask)$'
# Programs that change something, unless they're only asked to show it.
$programs = '^(netsh|reg|sc|bcdedit|dism|powercfg|w32tm|auditpol|secedit|certutil|msiexec|shutdown|slmgr|cscript|wevtutil|icacls|takeown|diskpart|mpclaim|vssadmin|winrm|gpupdate|cmd|schtasks|net|fsutil|manage-bde|azcmagent|iscsicli|repadmin|dcdiag|nltest|ipconfig|wmic|defrag|sfc|chkdsk|wusa|cleanmgr|setx|attrib|route|arp|logman|wecutil|ntdsutil|dsregcmd|lodctr|winmgmt|regsvr32|tzutil|klist|cipher)(\.exe)?$'
$asks = '^ (/query|/stripchart|/getactivescheme|/list|list|nps show)\b'
$methods = '^(Save|Delete|Put|SetValue|CreateSubKey|DeleteSubKey|DeleteSubKeyTree|DeleteValue|CommitChanges|SetInfo|Kill|ChangeStartMode|WriteAllText|WriteAllBytes|WriteAllLines|AppendAllText|CreateDirectory|Move|Copy|SetAccessControl)$'

# Allowed in dry-run mode: a function, and the commands it may use without a check.
$files = 'Add-Content|Set-Content|New-Item|Move-Item|Rename-Item|Copy-Item|Remove-Item|Out-File|Export-Csv|\[System\.IO\.'
$allowed = @{}
# RackStack's own files: log, history, favorites, settings, and its protected folder
foreach ($name in 'Write-LogMessage', 'Write-StructuredLog', 'Add-SessionChange', 'Export-CommandHistory', 'Export-Favorites', 'Initialize-AppConfigDir', 'Save-SessionState', 'Export-Defaults', 'Show-FirstRunWizard', 'New-ProtectedFilePath') { $allowed[$name] = $files }
$allowed['Get-ProtectedDirectory'] = "$files|\`$item\.SetAccessControl"
# Reports and exports: they write the file somebody asked for
foreach ($name in 'Export-FirewallRuleAudit', 'Show-EventLogViewer', 'Show-InstalledSoftware', 'Export-BatchConfigFromState', 'New-BatchConfigTemplate', 'New-ScenarioBatchConfig', 'Export-ServerConfiguration', 'Save-ConfigurationProfile', 'Save-DriftBaseline', 'Show-SessionSummary', 'Save-PerformanceSnapshot', 'Export-ScheduledTaskXML', 'Export-DryRunQueueToJson', 'New-AlwaysOnVpnProfile', 'Export-CISComplianceHTML', 'Resolve-GPOBackupRoot') { $allowed[$name] = $files }
foreach ($name in 'Export-HTMLHealthReport', 'Export-HTMLReadinessReport', 'Export-HTMLTrendReport', 'Export-ProfileComparisonHTML') { $allowed[$name] = "$files|Start-Process \`$OutputPath" }
$allowed['Show-CertificateMenu'] = "$files|Export-Certificate"
$allowed['Invoke-GPOBackupAll'] = "$files|Backup-GPO"
$allowed['Show-BitLockerManagement'] = $files                # a workstation's recovery key, in a file the user names
$allowed['Invoke-NetshNps'] = '& netsh nps'                  # without a check only Export-NPSConfig gets there
# Only reads, or looks for new disks
$allowed['Show-RebootPendingDetails'] = 'Invoke-CimMethod .*DetermineIfRebootPending'
$allowed['Get-CISSecurityPolicy'] = '& \$seceditExe /export|Remove-Item -LiteralPath \$tmp'
$allowed['Get-CISAuditPolicy'] = '& \$auditpolExe /get'
$allowed['Get-AzureArcStatus'] = '& \$agent show'
$allowed['Invoke-FCScan'] = $allowed['Start-NVMeoFMenu'] = 'Update-HostStorageCache'
# A test file on the share that is measured, deleted afterwards
$allowed['Invoke-NetworkThroughputBenchmark'] = $files
# Downloads and checks the installer, the installation itself goes into the queue
$allowed['Get-WACMsiDownload'] = $allowed['Install-WAC'] = $files
# Checks the steps of the queue and applies them
foreach ($name in 'Push-DryRunStep', 'Update-DryRunStepPreflight', 'Invoke-DryRunStep', 'Invoke-DryRunCommitAtomic', 'Invoke-DryRunCommitStepByStep') { $allowed[$name] = 'Invoke-CapturedBlock' }
# Run inside the queued step
$allowed['Write-SIEMConfigFile'] = $allowed['Restore-SIEMConfig'] = $files
$allowed['Add-SIEMReadRight'] = "& \(Join-Path \`$env:SystemRoot 'System32\\icacls\.exe'\)"
# Run a block they're given, or one from a table. What's in it is checked where it's written.
$allowed['Get-CachedValue'] = '& \$FetchScript'
$allowed['Get-ValidatedInput'] = '& \$ValidationScript'
$allowed['Invoke-CISComplianceScan'] = '& \$c\.Check'
$allowed['Show-Favorites'] = '& \$funcName'
# Leaving: each step has its own question
$allowed['Exit-Script'] = "$files|New-EventLog|Register-ScheduledTask|Restart-Computer"

function Find-Node {
    param($In, [scriptblock]$Where)
    return @($In.FindAll($Where, $true))
}
$isCommand = { $args[0] -is [System.Management.Automation.Language.CommandAst] }

# Does everything after this statement stay undone while the mode is on? $Label is the menu entry it's about.
function Test-Gate {
    param($Statement, [string]$Label)
    if ($Statement -isnot [System.Management.Automation.Language.IfStatementAst]) { return $false }
    $condition = $Statement.Clauses[0].Item1
    $body = $Statement.Clauses[0].Item2
    if ($body.Statements.Count -and $body.Statements[-1].GetType().Name -match '^(Return|Continue|Break)StatementAst$') {
        $text = $condition.Extent.Text
        if ($text -match '^\$script:DryRunMode\s+-and\s+-not\s+\$script:ApplyingDryRunQueue$' -or $text -match '^Test-DryRunStop ') { return $true }
        # "if ($choice -in '1', '2' -and (Test-DryRunStop ...))" counts for the entries it names
        if ($text -match '^(?<entries>\$choice .+) -and \(Test-DryRunStop [^()]+\)$' -and $Label) {
            $entries = [System.Management.Automation.Language.Parser]::ParseInput($Matches.entries, [ref]$null, [ref]$null)
            if (-not (Find-Node $entries $isCommand)) { return [bool]$entries.GetScriptBlock().InvokeWithContext($null, [psvariable[]]@(New-Object psvariable 'choice', $Label))[0] }
        }
    }
    # or every branch has one of its own
    if ($Statement.ElseClause) {
        foreach ($branch in @($Statement.Clauses | ForEach-Object { $_.Item2 }) + $Statement.ElseClause) {
            if (-not ($branch.Statements | Where-Object { Test-Gate $_ $Label })) { return $false }
        }
        return $true
    }
    return $false
}

# Goes from a command up to its function. Returns the function's name, or nothing if the command is covered.
function Get-OpenFunction {
    param($Node)
    $label = ''
    for ($n = $Node; $n; $n = $parent) {
        $parent = $n.Parent
        if ($n -is [System.Management.Automation.Language.FunctionDefinitionAst]) { return $n.Name }
        if ($n -is [System.Management.Automation.Language.ScriptBlockExpressionAst]) {
            # a step of the queue, or a way back that's stored for later
            $value = if ($parent -is [System.Management.Automation.Language.InvokeMemberExpressionAst]) { $parent } else { $n }
            if ($value.Parent -is [System.Management.Automation.Language.CommandAst] -and $value.Parent.GetCommandName() -in 'Push-DryRunStep', 'Add-UndoAction') { return }
        }
        if ($parent -is [System.Management.Automation.Language.SwitchStatementAst]) {
            foreach ($entry in $parent.Clauses) { if ($entry.Item2 -eq $n) { $label = $entry.Item1.Extent.Text.Trim('"', "'") -replace '^\^\[(\w).*$', '$1' } }
        }
        if ($parent -is [System.Management.Automation.Language.StatementBlockAst] -or $parent -is [System.Management.Automation.Language.NamedBlockAst]) {
            foreach ($before in $parent.Statements) {
                if ($before.Extent.StartOffset -ge $n.Extent.StartOffset) { break }
                if (Test-Gate $before $label) { return }
            }
        }
        if ($parent -is [System.Management.Automation.Language.IfStatementAst]) {
            foreach ($clause in $parent.Clauses) { if ($clause.Item2 -eq $n -and $clause.Item1.Extent.Text -match '-not \(Test-DryRunStop |^-not (\$script:DryRunMode|\(\$script:DryRunMode -and -not \$script:ApplyingDryRunQueue\))$') { return } }
            if ($parent.ElseClause -eq $n -and $parent.Clauses[0].Item1.Extent.Text -match '^\$script:DryRunMode(\s+-and\s+-not\s+\$script:ApplyingDryRunQueue)?$') { return }
        }
    }
}

# "& $name": is that a block from the same function? What's in it is checked there.
function Test-BlockOfFunction {
    param($Node)
    $name = $Node.CommandElements[0].Extent.Text
    for ($n = $Node.Parent; $n -and $n -isnot [System.Management.Automation.Language.FunctionDefinitionAst]; $n = $n.Parent) { }
    if (-not $n) { return $true }
    return [bool](Find-Node $n { $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] -and $args[0].Left.Extent.Text -eq $name -and $args[0].Right.Extent.Text.StartsWith('{') })
}

$asts = @{}
$from = @{}                 # function -> its file
$start = @('Start-Show-Mainmenu')
foreach ($file in Get-ChildItem -LiteralPath $Path -Filter '*.ps1' -File) {
    $ast = $asts[$file.Name] = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
    foreach ($f in Find-Node $ast { $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }) { $from[$f.Name] = $file.Name }
    foreach ($a in Find-Node $ast { $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] -and $args[0].Left.Extent.Text -eq '$script:FavoriteDispatch' }) {
        $start += Find-Node $a.Right { $args[0] -is [System.Management.Automation.Language.StringConstantExpressionAst] } | ForEach-Object { $_.Value }
    }
}
$calls = @{}; $open = @{}
foreach ($name in $from.Keys) { $calls[$name] = @{}; $open[$name] = @() }
foreach ($name in $asts.Keys) {
    foreach ($node in Find-Node $asts[$name] { $args[0] -is [System.Management.Automation.Language.CommandAst] -or $args[0] -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }) {
        $text = $node.Extent.Text -replace '\s+', ' '
        if ($node -is [System.Management.Automation.Language.CommandAst]) {
            $command = "$($node.GetCommandName())" -replace '^.*[\\/]', ''
            # what a stored block does can't be seen here, so running one counts as a change
            $own = $from.ContainsKey($command) -and $command -ne 'Invoke-CapturedBlock'
            if ($own) { }
            elseif (-not $command) { if (Test-BlockOfFunction $node) { continue } }
            elseif ($command -match $programs) { if (($text -replace '^& ', '').Substring($command.Length) -match $asks) { continue } }
            elseif ($command -notmatch $changes -or $command -match $harmless) { continue }
        }
        elseif ("$($node.Member)" -match $methods) { $own = $false }
        else { continue }
        $function = Get-OpenFunction $node
        if (-not $function) { continue }
        if ($own) { $calls[$function][$command] = $true }
        elseif (-not ($allowed.ContainsKey($function) -and $text -match "^(& )?($($allowed[$function]))")) {
            $open[$function] += '{0}:{1} {2}: {3}' -f $name, $node.Extent.StartLineNumber, $function, $text.Substring(0, [Math]::Min(90, $text.Length))
        }
    }
}

$todo = New-Object System.Collections.Queue
$way = @{}
foreach ($name in $start) { if ($from.ContainsKey($name) -and -not $way.ContainsKey($name)) { $way[$name] = $name; $todo.Enqueue($name) } }
while ($todo.Count) {
    $name = $todo.Dequeue()
    foreach ($next in $calls[$name].Keys) { if (-not $way.ContainsKey($next)) { $way[$next] = "$($way[$name]) > $next"; $todo.Enqueue($next) } }
}
$found = @(foreach ($name in $way.Keys | Sort-Object) { foreach ($line in $open[$name]) { "$line`n    $($way[$name])" } })
$unused = @($allowed.Keys | Where-Object { -not $from.ContainsKey($_) } | ForEach-Object { "The list names $_, and there's no such function" })

$found + $unused
"$($way.Count) functions can be reached from the menus in dry-run mode, $($found.Count) changes without a check"
if ($found.Count -or $unused.Count) { exit 1 }
exit 0
