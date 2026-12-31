# Export-RackStackLogs

## SYNOPSIS
Packs the logs, the session, and facts about the machine into a zip for support.

## SYNTAX

```
Export-RackStackLogs [[-OutputDirectory] <String>] [<CommonParameters>]
```

## DESCRIPTION
Runs the ExportLogs action and returns the path of the zip.

## EXAMPLES

### EXAMPLE 1
```
Export-RackStackLogs -OutputDirectory C:\Support
```

Leaves the zip in C:\Support and returns its path.

## PARAMETERS

### -OutputDirectory
Where the zip goes.
Without it, that's the TempPath from the settings.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: 1
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

### System.String. The path of the zip.
## NOTES

## RELATED LINKS
