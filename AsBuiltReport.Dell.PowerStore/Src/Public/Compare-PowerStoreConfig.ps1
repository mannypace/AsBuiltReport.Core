function Compare-PowerStoreConfig {
    <#
    .SYNOPSIS
        Compares Dell PowerStore configurations to detect settings drift.
    .DESCRIPTION
        Takes a reference (baseline) array configuration and one or more difference
        (target) configurations, then compares them section by section to identify
        any configuration drift.

        Supports comparing cluster settings, volume configurations, host mappings,
        protection policies, replication rules, network, hardware, and software versions.
    .PARAMETER ReferenceConfig
        The baseline array configuration object (output of Get-PowerStoreConfig).
    .PARAMETER DifferenceConfig
        One or more array configurations to compare against the baseline.
    .PARAMETER Section
        Limit comparison to specific sections. If not specified, all available sections are compared.
    .PARAMETER IncludeEqual
        Include properties that are equal (no drift) in the output.
    .EXAMPLE
        $baseline = Get-PowerStoreConfig -Target '10.0.0.50' -Credential $cred -SkipCertificateCheck
        $target = Get-PowerStoreConfig -Target '10.0.0.51' -Credential $cred -SkipCertificateCheck
        $drift = Compare-PowerStoreConfig -ReferenceConfig $baseline -DifferenceConfig $target
        $drift | Format-Table

        Compares two PowerStore arrays and shows all differences.
    .OUTPUTS
        PSCustomObject with properties: Section, Property, ReferenceArray, ReferenceValue,
        DifferenceArray, DifferenceValue, Drift.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [PSTypeName('PowerStoreConfig')]
        $ReferenceConfig,

        [Parameter(Mandatory)]
        [PSTypeName('PowerStoreConfig')]
        $DifferenceConfig,

        [ValidateSet('Cluster', 'Appliances', 'Volumes', 'Hosts', 'Protection', 'Network', 'Hardware', 'FileSystems', 'Replication', 'Software')]
        [string[]]$Section,

        [switch]$IncludeEqual
    )

    $AllSections = @('Cluster', 'Appliances', 'Volumes', 'Hosts', 'Protection', 'Network', 'Hardware', 'FileSystems', 'Replication', 'Software')
    if ($Section) {
        $SectionsToCompare = $Section
    } else {
        $SectionsToCompare = $AllSections
    }

    $RefArray = $ReferenceConfig.ArrayName
    if (-not $RefArray) { $RefArray = $ReferenceConfig.Target }

    $DiffConfigs = @($DifferenceConfig)

    foreach ($DiffConfig in $DiffConfigs) {
        $DiffArray = $DiffConfig.ArrayName
        if (-not $DiffArray) { $DiffArray = $DiffConfig.Target }

        Write-Verbose "Comparing '$RefArray' (reference) vs '$DiffArray' (difference)..."

        # --- Cluster ---
        if ('Cluster' -in $SectionsToCompare -and $ReferenceConfig.Cluster -and $DiffConfig.Cluster) {
            $ClusterProps = @('Name', 'State', 'CompatibilityLevel', 'DataReductionRatio')
            foreach ($Prop in $ClusterProps) {
                $RefVal = $ReferenceConfig.Cluster.$Prop
                $DiffVal = $DiffConfig.Cluster.$Prop
                if ("$RefVal" -ne "$DiffVal") {
                    Format-PowerStoreDriftReport -Section 'Cluster' -Property $Prop -ReferenceValue $RefVal -DifferenceValue $DiffVal -ReferenceArray $RefArray -DifferenceArray $DiffArray
                } elseif ($IncludeEqual) {
                    [PSCustomObject]@{
                        PSTypeName      = 'PowerStoreDriftResult'
                        Section         = 'Cluster'
                        Property        = $Prop
                        ReferenceArray  = $RefArray
                        ReferenceValue  = $RefVal
                        DifferenceArray = $DiffArray
                        DifferenceValue = $DiffVal
                        Drift           = $false
                    }
                }
            }

            # Compare capacity utilization
            if ($ReferenceConfig.Cluster.PhysicalUsedPercent -and $DiffConfig.Cluster.PhysicalUsedPercent) {
                $RefPct = $ReferenceConfig.Cluster.PhysicalUsedPercent
                $DiffPct = $DiffConfig.Cluster.PhysicalUsedPercent
                if ([math]::Abs($RefPct - $DiffPct) -gt 5) {
                    Format-PowerStoreDriftReport -Section 'Cluster' -Property 'PhysicalUsedPercent' -ReferenceValue "${RefPct}%" -DifferenceValue "${DiffPct}%" -ReferenceArray $RefArray -DifferenceArray $DiffArray
                }
            }
        }

        # --- Volumes ---
        if ('Volumes' -in $SectionsToCompare -and $ReferenceConfig.Volumes -and $DiffConfig.Volumes) {
            # Compare volume count
            $RefVolCount = @($ReferenceConfig.Volumes).Count
            $DiffVolCount = @($DiffConfig.Volumes).Count
            if ($RefVolCount -ne $DiffVolCount) {
                Format-PowerStoreDriftReport -Section 'Volumes' -Property 'VolumeCount' -ReferenceValue $RefVolCount -DifferenceValue $DiffVolCount -ReferenceArray $RefArray -DifferenceArray $DiffArray
            }

            # Compare volumes by name
            $RefVolIndex = @{}
            foreach ($V in $ReferenceConfig.Volumes) { if ($V.Name) { $RefVolIndex[$V.Name] = $V } }
            $DiffVolIndex = @{}
            foreach ($V in $DiffConfig.Volumes) { if ($V.Name) { $DiffVolIndex[$V.Name] = $V } }

            $AllVolNames = ($RefVolIndex.Keys + $DiffVolIndex.Keys) | Sort-Object -Unique
            foreach ($VolName in $AllVolNames) {
                $RefVol = $RefVolIndex[$VolName]
                $DiffVol = $DiffVolIndex[$VolName]

                if ($RefVol -and $DiffVol) {
                    foreach ($Prop in @('SizeGB', 'State', 'Type')) {
                        $RefVal = $RefVol.$Prop
                        $DiffVal = $DiffVol.$Prop
                        if ("$RefVal" -ne "$DiffVal") {
                            Format-PowerStoreDriftReport -Section 'Volumes' -Property "${VolName}.${Prop}" -ReferenceValue $RefVal -DifferenceValue $DiffVal -ReferenceArray $RefArray -DifferenceArray $DiffArray
                        }
                    }
                } elseif ($RefVol -and -not $DiffVol) {
                    Format-PowerStoreDriftReport -Section 'Volumes' -Property $VolName -ReferenceValue "Present ($($RefVol.SizeGB)GB)" -DifferenceValue '(not present)' -ReferenceArray $RefArray -DifferenceArray $DiffArray
                } elseif (-not $RefVol -and $DiffVol) {
                    Format-PowerStoreDriftReport -Section 'Volumes' -Property $VolName -ReferenceValue '(not present)' -DifferenceValue "Present ($($DiffVol.SizeGB)GB)" -ReferenceArray $RefArray -DifferenceArray $DiffArray
                }
            }
        }

        # --- Hosts ---
        if ('Hosts' -in $SectionsToCompare -and $ReferenceConfig.Hosts -and $DiffConfig.Hosts) {
            $RefHostCount = @($ReferenceConfig.Hosts).Count
            $DiffHostCount = @($DiffConfig.Hosts).Count
            if ($RefHostCount -ne $DiffHostCount) {
                Format-PowerStoreDriftReport -Section 'Hosts' -Property 'HostCount' -ReferenceValue $RefHostCount -DifferenceValue $DiffHostCount -ReferenceArray $RefArray -DifferenceArray $DiffArray
            }
        }

        # --- Protection ---
        if ('Protection' -in $SectionsToCompare -and $ReferenceConfig.Protection -and $DiffConfig.Protection) {
            $RefPolCount = @($ReferenceConfig.Protection.Policies).Count
            $DiffPolCount = @($DiffConfig.Protection.Policies).Count
            if ($RefPolCount -ne $DiffPolCount) {
                Format-PowerStoreDriftReport -Section 'Protection' -Property 'PolicyCount' -ReferenceValue $RefPolCount -DifferenceValue $DiffPolCount -ReferenceArray $RefArray -DifferenceArray $DiffArray
            }

            # Compare policies by name
            $RefPolIndex = @{}
            foreach ($P in $ReferenceConfig.Protection.Policies) { if ($P.Name) { $RefPolIndex[$P.Name] = $P } }
            $DiffPolIndex = @{}
            foreach ($P in $DiffConfig.Protection.Policies) { if ($P.Name) { $DiffPolIndex[$P.Name] = $P } }

            $AllPolNames = ($RefPolIndex.Keys + $DiffPolIndex.Keys) | Sort-Object -Unique
            foreach ($PolName in $AllPolNames) {
                if ($RefPolIndex.ContainsKey($PolName) -and -not $DiffPolIndex.ContainsKey($PolName)) {
                    Format-PowerStoreDriftReport -Section 'Protection' -Property $PolName -ReferenceValue 'Present' -DifferenceValue '(not present)' -ReferenceArray $RefArray -DifferenceArray $DiffArray
                } elseif (-not $RefPolIndex.ContainsKey($PolName) -and $DiffPolIndex.ContainsKey($PolName)) {
                    Format-PowerStoreDriftReport -Section 'Protection' -Property $PolName -ReferenceValue '(not present)' -DifferenceValue 'Present' -ReferenceArray $RefArray -DifferenceArray $DiffArray
                }
            }
        }

        # --- Hardware ---
        if ('Hardware' -in $SectionsToCompare -and $ReferenceConfig.Hardware -and $DiffConfig.Hardware) {
            # Node count
            $RefNodeCount = @($ReferenceConfig.Hardware.Nodes).Count
            $DiffNodeCount = @($DiffConfig.Hardware.Nodes).Count
            if ($RefNodeCount -ne $DiffNodeCount) {
                Format-PowerStoreDriftReport -Section 'Hardware' -Property 'NodeCount' -ReferenceValue $RefNodeCount -DifferenceValue $DiffNodeCount -ReferenceArray $RefArray -DifferenceArray $DiffArray
            }

            # Drive count
            $RefDriveCount = @($ReferenceConfig.Hardware.Drives).Count
            $DiffDriveCount = @($DiffConfig.Hardware.Drives).Count
            if ($RefDriveCount -ne $DiffDriveCount) {
                Format-PowerStoreDriftReport -Section 'Hardware' -Property 'DriveCount' -ReferenceValue $RefDriveCount -DifferenceValue $DiffDriveCount -ReferenceArray $RefArray -DifferenceArray $DiffArray
            }

            # Compare drive firmware versions
            $RefFwVersions = @($ReferenceConfig.Hardware.Drives | Where-Object { $_.FirmwareVersion } | Select-Object -ExpandProperty FirmwareVersion -Unique | Sort-Object)
            $DiffFwVersions = @($DiffConfig.Hardware.Drives | Where-Object { $_.FirmwareVersion } | Select-Object -ExpandProperty FirmwareVersion -Unique | Sort-Object)
            if (($RefFwVersions -join ',') -ne ($DiffFwVersions -join ',')) {
                Format-PowerStoreDriftReport -Section 'Hardware' -Property 'DriveFirmwareVersions' -ReferenceValue ($RefFwVersions -join ', ') -DifferenceValue ($DiffFwVersions -join ', ') -ReferenceArray $RefArray -DifferenceArray $DiffArray
            }
        }

        # --- Replication ---
        if ('Replication' -in $SectionsToCompare -and $ReferenceConfig.Replication -and $DiffConfig.Replication) {
            $RefRemoteCount = @($ReferenceConfig.Replication.RemoteSystems).Count
            $DiffRemoteCount = @($DiffConfig.Replication.RemoteSystems).Count
            if ($RefRemoteCount -ne $DiffRemoteCount) {
                Format-PowerStoreDriftReport -Section 'Replication' -Property 'RemoteSystemCount' -ReferenceValue $RefRemoteCount -DifferenceValue $DiffRemoteCount -ReferenceArray $RefArray -DifferenceArray $DiffArray
            }

            $RefSessionCount = @($ReferenceConfig.Replication.Sessions).Count
            $DiffSessionCount = @($DiffConfig.Replication.Sessions).Count
            if ($RefSessionCount -ne $DiffSessionCount) {
                Format-PowerStoreDriftReport -Section 'Replication' -Property 'SessionCount' -ReferenceValue $RefSessionCount -DifferenceValue $DiffSessionCount -ReferenceArray $RefArray -DifferenceArray $DiffArray
            }

            # Compare replication rules
            $RefRuleIndex = @{}
            foreach ($R in $ReferenceConfig.Replication.Rules) { if ($R.Name) { $RefRuleIndex[$R.Name] = $R } }
            $DiffRuleIndex = @{}
            foreach ($R in $DiffConfig.Replication.Rules) { if ($R.Name) { $DiffRuleIndex[$R.Name] = $R } }

            $AllRuleNames = ($RefRuleIndex.Keys + $DiffRuleIndex.Keys) | Sort-Object -Unique
            foreach ($RuleName in $AllRuleNames) {
                $RefRule = $RefRuleIndex[$RuleName]
                $DiffRule = $DiffRuleIndex[$RuleName]
                if ($RefRule -and $DiffRule) {
                    if ("$($RefRule.RPO)" -ne "$($DiffRule.RPO)") {
                        Format-PowerStoreDriftReport -Section 'Replication' -Property "${RuleName}.RPO" -ReferenceValue $RefRule.RPO -DifferenceValue $DiffRule.RPO -ReferenceArray $RefArray -DifferenceArray $DiffArray
                    }
                } elseif ($RefRule -and -not $DiffRule) {
                    Format-PowerStoreDriftReport -Section 'Replication' -Property $RuleName -ReferenceValue 'Present' -DifferenceValue '(not present)' -ReferenceArray $RefArray -DifferenceArray $DiffArray
                } elseif (-not $RefRule -and $DiffRule) {
                    Format-PowerStoreDriftReport -Section 'Replication' -Property $RuleName -ReferenceValue '(not present)' -DifferenceValue 'Present' -ReferenceArray $RefArray -DifferenceArray $DiffArray
                }
            }
        }

        # --- Software ---
        if ('Software' -in $SectionsToCompare -and $ReferenceConfig.Software -and $DiffConfig.Software) {
            $RefSw = $ReferenceConfig.Software | Where-Object { $_.IsClusterVersion } | Select-Object -First 1
            $DiffSw = $DiffConfig.Software | Where-Object { $_.IsClusterVersion } | Select-Object -First 1
            if ($RefSw -and $DiffSw) {
                if ("$($RefSw.Version)" -ne "$($DiffSw.Version)") {
                    Format-PowerStoreDriftReport -Section 'Software' -Property 'ClusterVersion' -ReferenceValue $RefSw.Version -DifferenceValue $DiffSw.Version -ReferenceArray $RefArray -DifferenceArray $DiffArray
                }
                if ("$($RefSw.BuildVersion)" -ne "$($DiffSw.BuildVersion)") {
                    Format-PowerStoreDriftReport -Section 'Software' -Property 'BuildVersion' -ReferenceValue $RefSw.BuildVersion -DifferenceValue $DiffSw.BuildVersion -ReferenceArray $RefArray -DifferenceArray $DiffArray
                }
            }
        }
    }
}
