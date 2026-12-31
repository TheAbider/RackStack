# Test-RackStackInstalled

## SYNOPSIS
Says whether RackStack.exe can be found on this machine.

## SYNTAX

```
Test-RackStackInstalled [<CommonParameters>]
```

## DESCRIPTION
Returns $true or $false.
It looks in the same places as Get-RackStackExePath, but never gives an error.

## EXAMPLES

### EXAMPLE 1
```
if (-not (Test-RackStackInstalled)) { throw 'Install RackStack first.' }
```

Stops a script on a machine without RackStack.

## PARAMETERS

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

## NOTES

## RELATED LINKS
