# Test-RackStackUpdate

## SYNOPSIS
Says whether there's a newer version of RackStack.

## SYNTAX

```
Test-RackStackUpdate [<CommonParameters>]
```

## DESCRIPTION
Runs the CheckForUpdate action and returns its result.
UpdateAvailable is $true or $false, and Status is
up-to-date, update-available, or ahead-of-release.

## EXAMPLES

### EXAMPLE 1
```
(Test-RackStackUpdate).UpdateAvailable
```

Returns $true if there's a newer version.

## PARAMETERS

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

## NOTES

## RELATED LINKS
