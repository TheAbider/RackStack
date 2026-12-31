# Get-RackStackExePath

## SYNOPSIS
Finds the installed RackStack.exe.

## SYNTAX

```
Get-RackStackExePath [<CommonParameters>]
```

## DESCRIPTION
Returns the full path to RackStack.exe.
It looks at the environment variable RACKSTACK_EXE first, then at
the entry under installed programs, then on the PATH.
If it isn't in any of them, you get an error that says
how to install it or how to set the variable.

## EXAMPLES

### EXAMPLE 1
```
Get-RackStackExePath
```

Shows where RackStack.exe is.

## PARAMETERS

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

## NOTES

## RELATED LINKS
