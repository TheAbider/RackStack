# Get-RackStackVersion

## SYNOPSIS
Returns the installed version, or the latest published one.

## SYNTAX

```
Get-RackStackVersion [-Remote] [<CommonParameters>]
```

## DESCRIPTION
Asks RackStack.exe for its version.
With -Remote it asks GitHub for the latest release instead, and
RackStack doesn't have to be installed for that.

## EXAMPLES

### EXAMPLE 1
```
Get-RackStackVersion
```

Returns the installed version, for example 1.123.1.

### EXAMPLE 2
```
Get-RackStackVersion -Remote
```

Returns the latest version there is.

## PARAMETERS

### -Remote
Returns the latest version published on GitHub.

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
