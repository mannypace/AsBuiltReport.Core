function Format-DriftReport {
    <#
    .SYNOPSIS
        Formats drift comparison results into structured output objects.
    .DESCRIPTION
        Takes raw comparison data and produces DriftResult objects that can be
        filtered, sorted, and displayed. Used internally by Compare-DellServerConfig.
    .PARAMETER Section
        The configuration section name (e.g., 'BIOS', 'Firmware').
    .PARAMETER Property
        The property or setting name that differs.
    .PARAMETER ReferenceValue
        The value from the reference (baseline) server.
    .PARAMETER DifferenceValue
        The value from the difference (compared) server.
    .PARAMETER ReferenceServer
        The name/target of the reference server.
    .PARAMETER DifferenceServer
        The name/target of the difference server.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Section,

        [Parameter(Mandatory)]
        [string]$Property,

        [AllowNull()]
        $ReferenceValue,

        [AllowNull()]
        $DifferenceValue,

        [Parameter(Mandatory)]
        [string]$ReferenceServer,

        [Parameter(Mandatory)]
        [string]$DifferenceServer
    )

    [PSCustomObject]@{
        PSTypeName      = 'DellServerDriftResult'
        Section         = $Section
        Property        = $Property
        ReferenceServer = $ReferenceServer
        ReferenceValue  = $ReferenceValue
        DifferenceServer = $DifferenceServer
        DifferenceValue  = $DifferenceValue
        Drift           = $true
    }
}
