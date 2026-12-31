# Update-RackStack

## SYNOPSIS
Updates the installed RackStack.exe.

## SYNTAX

```
Update-RackStack [-Quiet] [<CommonParameters>]
```

## DESCRIPTION
Runs the UpdateSelf action.
RackStack must have been installed with Install-RackStack.ps1 -Install, and
you need administrator rights.

## EXAMPLES

### EXAMPLE 1
```
if ((Test-RackStackUpdate).UpdateAvailable) { Update-RackStack }
```

Updates only if there's something newer.

## PARAMETERS

### -Quiet
Leaves out the banner and the boxes.

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: False
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

## NOTES

## RELATED LINKS
