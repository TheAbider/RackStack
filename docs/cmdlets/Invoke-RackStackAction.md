# Invoke-RackStackAction

## SYNOPSIS
Runs a CLI action of RackStack and returns what it says.

## SYNTAX

```
Invoke-RackStackAction [-Name] <String> [-Tier <String>] [-Config <String>] [-OutputFormat <String>] [-Silent]
 [-Quiet] [-Stream] [-OutputFile <String>] [<CommonParameters>]
```

## DESCRIPTION
Runs RackStack.exe with -Action.
With -OutputFormat JSON you get objects instead of text, and with -Stream
an array of events.
The exit code is in $LASTEXITCODE afterwards.

## EXAMPLES

### EXAMPLE 1
```
Invoke-RackStackAction SelfTest -OutputFormat JSON
```

Runs the self-test and returns its result as an object.

### EXAMPLE 2
```
Invoke-RackStackAction Batch -Config C:\configs\prod.json -Silent -OutputFormat JSON -Stream
```

Sets up a server from a file without asking anything, and returns an event for each step.

## PARAMETERS

### -Name
The name of the action.
Get-RackStackActionList has all of them.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: True
Position: 1
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Tier
Light, Standard, or Aggressive for Cleanup and Debloat.
Register, Unregister, or Status for ScheduledExport, Save or Status for Baseline, and Watch, Diff, or Test for Alert.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Config
The action's own setting, such as a path, a port, or a number.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -OutputFormat
Console for text, or JSON for objects.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: Console
Accept pipeline input: False
Accept wildcard characters: False
```

### -Silent
Asks nothing, for scripts that nobody watches.
Every question gets its default answer, which is often no.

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

### -Stream
Returns events while the action runs instead of one summary, for actions that support it.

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

### -OutputFile
Also saves the output to this file.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

## NOTES

## RELATED LINKS
