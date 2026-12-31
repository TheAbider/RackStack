# Get-RackStackActionList

## SYNOPSIS
Lists the CLI actions of the installed RackStack.exe.

## SYNTAX

```
Get-RackStackActionList [<CommonParameters>]
```

## DESCRIPTION
Returns an object for each action, with its name (Action) and what it does (Description).

## EXAMPLES

### EXAMPLE 1
```
Get-RackStackActionList | Where-Object Action -like '*Backup*'
```

Finds the actions that have to do with backups.

## PARAMETERS

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

## NOTES

## RELATED LINKS
