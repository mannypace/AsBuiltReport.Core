function Format-PowerStoreDriftReport {
    <#
    .SYNOPSIS
        Formats drift comparison results into structured output objects for PowerStore.
    .DESCRIPTION
        Takes raw comparison data and produces DriftResult objects. Used internally
        by Compare-PowerStoreConfig.
    .PARAMETER Section
        The configuration section name (e.g., 'Cluster', 'Volumes').
    .PARAMETER Property
        The property or setting name that differs.
    .PARAMETER ReferenceValue
        The value from the reference (baseline) array.
    .PARAMETER DifferenceValue
        The value from the difference (compared) array.
    .PARAMETER ReferenceArray
        The name/target of the reference array.
    .PARAMETER DifferenceArray
        The name/target of the difference array.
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
        [string]$ReferenceArray,

        [Parameter(Mandatory)]
        [string]$DifferenceArray
    )

    [PSCustomObject]@{
        PSTypeName       = 'PowerStoreDriftResult'
        Section          = $Section
        Property         = $Property
        ReferenceArray   = $ReferenceArray
        ReferenceValue   = $ReferenceValue
        DifferenceArray  = $DifferenceArray
        DifferenceValue  = $DifferenceValue
        Drift            = $true
    }
}
