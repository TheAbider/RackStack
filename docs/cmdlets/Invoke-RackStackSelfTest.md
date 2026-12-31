# Invoke-RackStackSelfTest

## SYNOPSIS
Runs RackStack's self-test.

## SYNTAX

```
Invoke-RackStackSelfTest [<CommonParameters>]
```

## DESCRIPTION
Returns its result as an object.
Success is $true if every check passed, and Checks has each of them with
Name, Passed, and Detail.

## EXAMPLES

### EXAMPLE 1
```
(Invoke-RackStackSelfTest).Checks | Where-Object { -not $_.Passed }
```

Shows only the checks that failed.

## PARAMETERS

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

## NOTES

## RELATED LINKS
