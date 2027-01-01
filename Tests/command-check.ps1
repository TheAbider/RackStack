<#
.SYNOPSIS
    Finds commands in the scripts that can't work.

.DESCRIPTION
    PowerShell only notices these mistakes when the line runs, and a catch around it can hide them
    even then. This script reads the files and runs nothing in them. It reports:
    - an option the command doesn't have, for example New-Item -LiteralPath
    - a function that is called with the options of a Windows command of the same name
    - an operator that became an option, as in: if (Test-Something -and $other)
    - a name that swallows the character behind it in a text, as in "Remove $name?"
    - a value stored under the name of a switch, as in: param([switch]$Version) $version = 'v1.2'

    It belongs into Windows PowerShell 5.1, because that's what RackStack runs in. Commands this
    computer doesn't have are left out, so a server with more roles checks more of them.

    The exit code is 0 if it finds nothing and 1 if it finds something.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File Tests\command-check.ps1
#>
param([string]$Path)

$root = Split-Path -Parent $PSScriptRoot
$files = if ($Path) { Get-ChildItem -LiteralPath $Path -Filter '*.ps1' -File }
else { @(Get-ChildItem -LiteralPath (Join-Path $root 'Modules') -Filter '*.ps1' -File) + @(Get-Item -LiteralPath "$root\Install-RackStack.ps1", "$root\RackStack.ps1", "$root\RackStack.psm1", "$root\sync-to-monolithic.ps1") }

# Started from PowerShell 7, this would look for its modules in the wrong place.
$env:PSModulePath = [Environment]::GetEnvironmentVariable('PSModulePath', 'Machine')

$operators = 'and', 'or', 'xor', 'not', 'eq', 'ne', 'gt', 'ge', 'lt', 'le', 'like', 'notlike', 'match', 'notmatch', 'contains', 'notcontains', 'in', 'notin', 'replace', 'is', 'isnot'
$common = [System.Management.Automation.PSCmdlet]::CommonParameters + [System.Management.Automation.PSCmdlet]::OptionalCommonParameters
$own = @{}                  # function -> its options
$uses = @{}                 # command -> option -> places
$found = [System.Collections.ArrayList]@()

foreach ($file in $files) {
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
    $nodes = $ast.FindAll({
            $args[0] -is [System.Management.Automation.Language.CommandAst] -or
            $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -or
            $args[0] -is [System.Management.Automation.Language.ExpandableStringExpressionAst]
        }, $true)
    foreach ($scope in @($ast) + @($nodes | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] } | ForEach-Object { $_.Body })) {
        $switches = @(if ($scope.ParamBlock) { $scope.ParamBlock.Parameters | Where-Object { $_.StaticType -eq [switch] } | ForEach-Object { $_.Name.VariablePath.UserPath } })
        if (-not $switches) { continue }
        foreach ($set in $scope.FindAll({ $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)) {
            if ($set.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and $set.Left.VariablePath.UserPath -in $switches) {
                $null = $found.Add("$($file.Name):$($set.Extent.StartLineNumber) $($set.Left.Extent.Text) is a switch, so it can't hold a value")
            }
        }
    }
    foreach ($node in $nodes) {
        if ($node -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
            $params = if ($node.Body.ParamBlock) { $node.Body.ParamBlock.Parameters } else { $node.Parameters }
            $attributes = @($params | ForEach-Object { $_.Attributes }) + @(if ($node.Body.ParamBlock) { $node.Body.ParamBlock.Attributes })
            if (-not $own.ContainsKey($node.Name)) { $own[$node.Name] = @() }
            $own[$node.Name] += @($params | ForEach-Object { $_.Name.VariablePath.UserPath })
            $own[$node.Name] += @($attributes | Where-Object { "$($_.TypeName)" -eq 'Alias' } | ForEach-Object { $_.PositionalArguments.Value })
            if ($attributes | Where-Object { "$($_.TypeName)" -in 'Parameter', 'CmdletBinding' }) { $own[$node.Name] += $common }
        }
        elseif ($node -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) {
            foreach ($part in $node.NestedExpressions) {
                if ($part -is [System.Management.Automation.Language.VariableExpressionAst] -and $part.VariablePath.UserPath -match '.\?$') {
                    $null = $found.Add("$($file.Name):$($part.Extent.StartLineNumber) $($part.Extent.Text) in a text: the question mark counts as part of the name")
                }
            }
        }
        else {
            $name = $node.GetCommandName()
            if (-not $name) { continue }
            foreach ($element in $node.CommandElements) {
                if ($element -isnot [System.Management.Automation.Language.CommandParameterAst]) { continue }
                $place = "$($file.Name):$($element.Extent.StartLineNumber)"
                if ($element.ParameterName -in $operators) { $null = $found.Add("$place $name -$($element.ParameterName): an operator is read as an option, put brackets around the command"); continue }
                if (-not $uses.ContainsKey($name)) { $uses[$name] = @{} }
                $uses[$name][$element.ParameterName] = @($uses[$name][$element.ParameterName]) + $place
            }
        }
    }
}

$checked = 0
foreach ($name in $uses.Keys) {
    if ($own.ContainsKey($name)) { $options = $own[$name] }
    else {
        $command = Get-Command -Name $name -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($command.ResolvedCommand) { $command = $command.ResolvedCommand }
        if (-not $command -or -not $command.Parameters) { continue }   # not here, or a program
        $options = @($command.Parameters.Keys) + @($command.Parameters.Values | ForEach-Object { $_.Aliases }) + $common
        # Some options exist only for a file, a registry key or a certificate.
        if ($command.CommandType -eq 'Cmdlet' -and $name -match '-(Child)?Item|-Content|-Path|-Location') {
            foreach ($place in "$env:SystemDrive\", 'HKLM:\', 'Cert:\LocalMachine') {
                $more = Get-Command -Name $command.Name -ArgumentList $place -ErrorAction SilentlyContinue
                if ($more) { $options += @($more.Parameters.Keys) }
            }
        }
    }
    foreach ($option in $uses[$name].Keys) {
        $checked++
        if (-not ($options | Where-Object { $_ -like "$option*" } | Select-Object -First 1)) {
            foreach ($place in $uses[$name][$option] | Where-Object { $_ }) { $null = $found.Add("$place $name has no -$option") }
        }
    }
}

"$checked options of $($uses.Count) commands read, $($found.Count) can't work"
$found | Sort-Object
if ($found.Count) { exit 1 }
exit 0
