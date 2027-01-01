using namespace System.Management.Automation.Language
<#
.SYNOPSIS
    Finds names in the modules that Windows doesn't know.

.DESCRIPTION
    PowerShell says nothing about a wrong field name. It's just empty, so a count of errors is always 0.
    And a wrong parameter only shows once somebody gets to that line. This reads the modules, without
    running anything in them, and compares both with the commands on this PC:

    - Every parameter has to exist, and there has to be a set that has all of a call's parameters.
    - Every field that's read from what a command returned has to be one it can have.
    - A text has to end where somebody meant it to. \" doesn't put a quote into it, it ends it.

    Commands that this PC doesn't have are left out. So is everything where only running it would show
    what comes out. Writes a line for every wrong name, and the number of names it looked at.

.PARAMETER Modules
    The folder with the modules.
#>
param([string]$Modules = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Modules'))

# Started from PowerShell 7, this would look for its modules in the wrong place.
$env:PSModulePath = [Environment]::GetEnvironmentVariable('PSModulePath', 'Machine')
$ProgressPreference = 'SilentlyContinue'

$wrong = New-Object System.Collections.Generic.HashSet[string]
$trees = [ordered]@{}
$own = @{}
foreach ($file in Get-ChildItem -LiteralPath $Modules -Filter '*.ps1') {
    $trees[$file.Name] = [Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
    foreach ($function in $trees[$file.Name].FindAll({ $args[0] -is [FunctionDefinitionAst] }, $true)) { $own[$function.Name] = $true }
}

$commands = @{}
function Get-RealCommand {
    param([string]$Name)
    if (-not $Name -or $own[$Name] -or $Name -match '[\\/:]|\.\w+$') { return }
    if (-not $commands.ContainsKey($Name)) {
        $found = Get-Command $Name -CommandType Cmdlet, Function, Alias -ErrorAction SilentlyContinue | Select-Object -First 1
        $commands[$Name] = if ($found.CommandType -eq 'Alias') { $found.ResolvedCommand } else { $found }
    }
    $commands[$Name]
}

# ---- Parameters

# A command's parameters by every name they have, and its sets
$takes = @{}
function Get-Parameter {
    param($Command)
    if (-not $takes.ContainsKey($Command.Name)) {
        $names = @{}
        foreach ($parameter in $Command.Parameters.Values) { foreach ($name in @($parameter.Name) + @($parameter.Aliases)) { if ($name) { $names[$name] = $parameter.Name } } }
        $sets = New-Object System.Collections.Generic.List[object]
        foreach ($set in $Command.ParameterSets) { $sets.Add([System.Collections.Generic.HashSet[string]][string[]]@($set.Parameters.Name)) }
        $takes[$Command.Name] = @{ Names = $names; Sets = $sets }
    }
    $takes[$Command.Name]
}
$parameters = 0
foreach ($file in $trees.Keys) {
    foreach ($call in $trees[$file].FindAll({ $args[0] -is [CommandAst] }, $true)) {
        $end = -1
        foreach ($part in $call.CommandElements) {
            if ($part.Extent.StartOffset -eq $end) { $null = $wrong.Add("${file}:$($call.Extent.StartLineNumber) $($call.GetCommandName()): a text ends too early, before $($part.Extent.Text)") }
            $end = if ($part.StringConstantType -match 'Quoted') { $part.Extent.EndOffset } else { -1 }
        }
        $command = Get-RealCommand $call.GetCommandName()
        if (-not $command) { continue }
        # Code for another PowerShell than this one
        for ($around = $call.Parent; $around; $around = $around.Parent) { if ($around -is [IfStatementAst] -and "$($around.Clauses.Item1)" -match 'PSVersionTable') { break } }
        if ($around) { continue }
        $about = Get-Parameter $command
        $names = @()
        foreach ($given in $call.CommandElements) {
            if ($given -isnot [CommandParameterAst]) { continue }
            $parameters++
            $name = $given.ParameterName
            $fits = @($about.Names[$name] | Where-Object { $_ })
            # PowerShell takes the beginning of a name, if there's only one like it
            if (-not $fits) { $fits = @($about.Names.Keys | Where-Object { $_ -like "$name*" } | ForEach-Object { $about.Names[$_] } | Select-Object -Unique) }
            if ($fits.Count -eq 1) { $names += $fits; continue }
            # This one comes from the registry, and only there
            if ($command.Name -match 'ItemProperty$' -and $name -eq 'Type') { continue }
            $null = $wrong.Add("${file}:$($call.Extent.StartLineNumber) $($command.Name) has no -$name$(if ($fits) { ", it could be $($fits -join ', ')" })")
        }
        if ($names.Count -lt 2 -or $about.Sets.Count -eq 0) { continue }
        $one = $false
        foreach ($set in $about.Sets) { if ($set.IsSupersetOf([string[]]$names)) { $one = $true; break } }
        if (-not $one) { $null = $wrong.Add("${file}:$($call.Extent.StartLineNumber) $($command.Name) doesn't take these together: $($names -join ', ')") }
    }
}

# ---- Fields

# These return more, or something else, than they or Windows' classes say
$unclear = '^(Get-Acl|Get-AppxProvisionedPackage|Get-DfsnRoot|Get-HotFix|Get-Partition|Get-PrinterPort|Get-PSSessionConfiguration|Get-ScheduledTaskInfo|Get-SmbShareAccess|Get-WindowsCapability|Get-WindowsUpdate|New-\w+|Test-Connection)$'
# These hand on what they get
$same = '^(Where-Object|Sort-Object|Select-Object -(First|Last|Skip) \S+$)'

# Which command or class an expression comes from: Get-NetAdapter, or root/cimv2:Win32_Processor
function Get-Origin {
    param($Ast)
    switch ($Ast.GetType().Name) {
        'PipelineAst' {
            if (@($Ast.PipelineElements | Select-Object -Skip 1) | Where-Object { $_.Extent.Text -notmatch $same }) { return }
            $first = $Ast.PipelineElements[0]
            if ($first -is [CommandAst]) { Get-CommandOrigin $first } else { Get-Origin $first.Expression }
        }
        'CommandExpressionAst' { Get-Origin $Ast.Expression }
        'ParenExpressionAst' { Get-Origin $Ast.Pipeline }
        'IndexExpressionAst' { Get-Origin $Ast.Target }
        { $_ -in 'ArrayExpressionAst', 'SubExpressionAst' } { if ($Ast.SubExpression.Statements.Count -eq 1) { Get-Origin $Ast.SubExpression.Statements[0] } }
        'IfStatementAst' {
            # $value = if ($answer.TimedOut) { $null } else { $answer.Result }
            $from = @(foreach ($block in @($Ast.Clauses.Item2) + @($Ast.ElseClause)) { if ($block.Statements.Count -eq 1) { Get-Origin $block.Statements[0] } }) | Select-Object -Unique
            if (@($from).Count -eq 1) { $from }
        }
        'MemberExpressionAst' {
            # What ran in Invoke-WithTimeout is in its Result
            if ("$($Ast.Member)" -eq 'Result') { $from = Get-Origin $Ast.Expression; if ($from -like 'within *') { $from.Substring(7) } }
        }
        'VariableExpressionAst' {
            if ($Ast.VariablePath.UserPath -ne '_') {
                $at = $Ast.Extent.StartOffset
                $last = $null
                foreach ($value in $values[$Ast.VariablePath.UserPath]) { if ($value.Set -lt $at -and $value.From -le $at -and $value.To -ge $at) { $last = $value.Origin } }
                return $last
            }
            # $_ is what comes down the pipeline to the block around it
            for ($block = $Ast.Parent; $block -and $block -isnot [ScriptBlockExpressionAst]; $block = $block.Parent) { if ($block -is [CatchClauseAst] -or $block -is [SwitchStatementAst]) { return } }
            $call = $block.Parent
            if ($call -isnot [CommandAst] -or $call.GetCommandName() -notmatch '^(Where|ForEach|Sort)-Object$' -or $call.Parent -isnot [PipelineAst]) { return }
            Get-PipedOrigin $call
        }
    }
}
function Get-CommandOrigin {
    param([CommandAst]$Call)
    $name = $Call.GetCommandName()
    if ($name -eq 'Invoke-WithTimeout') {
        $block = ($Call.CommandElements | Where-Object { $_ -is [ScriptBlockExpressionAst] } | Select-Object -First 1).ScriptBlock.EndBlock
        $from = if ($block.Statements.Count -eq 1) { Get-Origin $block.Statements[0] }
        if ($from) { return "within $from" }
    }
    if ($name -eq 'Get-CimInstance') {
        $bound = [StaticParameterBinder]::BindCommand($Call, $true).BoundParameters
        $class = $bound['ClassName'].ConstantValue
        if (-not $class) { return }
        $namespace = if ($bound['Namespace'].ConstantValue) { $bound['Namespace'].ConstantValue -replace '\\', '/' } else { 'root/cimv2' }
        return "${namespace}:$class"
    }
    if ($name -match '^Get-' -and $name -notmatch $unclear -and $name -notmatch '^Get-(Content|ChildItem|Item|ItemProperty|ItemPropertyValue|Command|Variable|Module|Credential|Date|Random)$' -and (Get-RealCommand $name)) { $name }
}
# What reaches a command in the middle of a pipeline
function Get-PipedOrigin {
    param([CommandAst]$Call)
    $line = $Call.Parent.PipelineElements
    $place = $line.IndexOf($Call)
    if ($place -lt 1) { return }
    for ($i = 1; $i -lt $place; $i++) { if ($line[$i].Extent.Text -notmatch $same) { return } }
    if ($line[0] -is [CommandAst]) { Get-CommandOrigin $line[0] } else { Get-Origin $line[0].Expression }
}

# The class behind a command, from the definitions that come with Windows
$classes = @{}
foreach ($definition in Get-ChildItem "$env:SystemRoot\System32\WindowsPowerShell\v1.0\Modules" -Recurse -Filter '*.cdxml' -ErrorAction SilentlyContinue) {
    try { $about = ([xml](Get-Content -LiteralPath $definition.FullName -Raw)).PowerShellMetadata.Class } catch { continue }
    if (-not $about.InstanceCmdlets) { continue }
    $nouns = @($about.InstanceCmdlets.GetCmdlet.CmdletMetadata.Noun) + @($about.DefaultNoun) + @($about.InstanceCmdlets.Cmdlet.CmdletMetadata | Where-Object { $_.Verb -eq 'Get' } | ForEach-Object { $_.Noun })
    foreach ($noun in $nouns | Where-Object { $_ }) { $classes["Get-$noun"] = $about.ClassName -replace '\\', '/' }
}
$types = @{ 'Get-LocalUser' = 'Microsoft.PowerShell.Commands.LocalUser'; 'Get-LocalGroup' = 'Microsoft.PowerShell.Commands.LocalGroup'; 'Get-LocalGroupMember' = 'Microsoft.PowerShell.Commands.LocalPrincipal'; 'Get-VMNetworkAdapter' = 'Microsoft.HyperV.PowerShell.VMNetworkAdapter' }

$known = @{}
function Get-KnownField {
    param([string]$Origin)
    if ($known.ContainsKey($Origin)) { return $known[$Origin] }
    $sources = @(if ($Origin -match ':') { $Origin -replace ':', '/' } else { $command = Get-RealCommand $Origin; $classes[$Origin]; $types[$Origin]; $command.OutputType.Name })
    $known[$Origin] = @(foreach ($source in $sources | Where-Object { $_ }) {
        $source = $source -replace '^.*CimInstance#' -replace '\[\]$'
        if ($source -match '^(.+)/([^/]+)$') {
            $name = $Matches[2]
            $class = Get-CimClass -Namespace $Matches[1] -ClassName $name -ErrorAction SilentlyContinue
            if (-not $class) { continue }
            $class.CimClassProperties.Name
            # The names that PowerShell adds to it
            foreach ($type in $source, $name) { (Get-TypeData "Microsoft.Management.Infrastructure.CimInstance#$type").Members.Keys }
        }
        elseif ($source -notmatch '^System\.(Object|Void)$|CimInstance$') {
            # Asking for the type first loads the module it comes from
            $type = $source -as [type]
            if ($type) { $type.GetProperties().Name; $type.GetFields().Name }
            (Get-TypeData $source).Members.Keys
        }
    })
    $known[$Origin]
}

$fields = 0
foreach ($file in $trees.Keys) {
    # What the variables hold, and where that's true: from there on, in the same function
    $values = @{}
    foreach ($set in $trees[$file].FindAll({ $args[0] -is [AssignmentStatementAst] -or $args[0] -is [ForEachStatementAst] }, $true) | Sort-Object { $_.Extent.StartOffset }) {
        $loop = $set -is [ForEachStatementAst]
        $variable = if ($loop) { $set.Variable } elseif ($set.Left -is [ConvertExpressionAst]) { $set.Left.Child } else { $set.Left }
        if ($variable -isnot [VariableExpressionAst]) { continue }
        $area = $set
        if (-not $loop) { while ($area.Parent -and $area -isnot [FunctionDefinitionAst]) { $area = $area.Parent } }
        $value = if ($loop) { $set.Condition } elseif ($set.Operator -eq 'Equals') { $set.Right }
        $name = $variable.VariablePath.UserPath
        $origin = if ($value) { Get-Origin $value }
        if (-not $values.ContainsKey($name)) { $values[$name] = New-Object System.Collections.Generic.List[object] }
        $values[$name].Add(@{ Set = $(if ($loop) { $variable } else { $set }).Extent.EndOffset - 1; From = $area.Extent.StartOffset; To = $area.Extent.EndOffset; Origin = $origin })
    }
    $read = @(
        foreach ($member in $trees[$file].FindAll({ $args[0] -is [MemberExpressionAst] -and $args[0] -isnot [InvokeMemberExpressionAst] -and -not $args[0].Static }, $true)) {
            if ($member.Member -is [StringConstantExpressionAst]) { @{ Ast = $member; Field = $member.Member.Value; Origin = Get-Origin $member.Expression } }
        }
        # ... | Measure-Object -Property FreeSpace -Sum
        foreach ($call in $trees[$file].FindAll({ $args[0] -is [CommandAst] -and $args[0].GetCommandName() -match '^(Select|Sort|Measure|Where|Group)-Object$' -and $args[0].Parent -is [PipelineAst] }, $true)) {
            $bound = [StaticParameterBinder]::BindCommand($call, $true).BoundParameters
            foreach ($given in $bound['Property'], $bound['ExpandProperty']) {
                foreach ($word in @($given.Value.Elements) + @($given.Value)) { if ($word -is [StringConstantExpressionAst] -and $word.Value -match '^\w+$') { @{ Ast = $call; Field = $word.Value; Origin = Get-PipedOrigin $call } } }
            }
        }
    )
    foreach ($one in $read) {
        if (-not $one.Origin -or $one.Origin -like 'within *') { continue }
        $has = @(Get-KnownField $one.Origin)
        if (-not $has) { continue }
        $fields++
        if ($one.Field -notin $has -and $one.Field -notin 'Count', 'Length', 'PSComputerName') { $null = $wrong.Add("${file}:$($one.Ast.Extent.StartLineNumber) $($one.Origin) has no field $($one.Field)") }
    }
}
$wrong
"Looked at $parameters parameters and $fields fields"
exit [int]($wrong.Count -gt 0)
