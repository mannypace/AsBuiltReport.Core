function Compare-DellServerConfig {
    <#
    .SYNOPSIS
        Compares Dell server configurations to detect settings drift.
    .DESCRIPTION
        Takes a reference (baseline) server configuration and one or more difference
        (target) configurations, then compares them section by section to identify
        any settings drift.

        Supports comparing BIOS settings, firmware versions, system info, storage,
        network, memory, power, and iDRAC configuration.

        Returns DriftResult objects for every property that differs between the
        reference and each difference server.
    .PARAMETER ReferenceConfig
        The baseline server configuration object (output of Get-DellServerConfig).
    .PARAMETER DifferenceConfig
        One or more server configurations to compare against the baseline.
    .PARAMETER Section
        Limit comparison to specific sections. Valid values:
        System, BIOS, Firmware, Storage, Network, Memory, Power, Thermal, iDRAC.
        If not specified, all available sections are compared.
    .PARAMETER IncludeEqual
        Include properties that are equal (no drift) in the output.
    .EXAMPLE
        $baseline = Get-DellServerConfig -Target '192.168.1.100' -Credential $cred -SkipCertificateCheck
        $target = Get-DellServerConfig -Target '192.168.1.101' -Credential $cred -SkipCertificateCheck
        $drift = Compare-DellServerConfig -ReferenceConfig $baseline -DifferenceConfig $target
        $drift | Format-Table

        Compares two servers and shows all differences.
    .EXAMPLE
        $servers = '192.168.1.101', '192.168.1.102', '192.168.1.103' | Get-DellServerConfig -Credential $cred -SkipCertificateCheck
        $drift = Compare-DellServerConfig -ReferenceConfig $baseline -DifferenceConfig $servers -Section BIOS
        $drift | Format-Table -AutoSize

        Compares BIOS settings of three servers against a baseline.
    .EXAMPLE
        Compare-DellServerConfig -ReferenceConfig $baseline -DifferenceConfig $target -Section Firmware |
            Where-Object { $_.Property -like '*BIOS*' -or $_.Property -like '*iDRAC*' }

        Filters firmware drift for specific components.
    .OUTPUTS
        PSCustomObject with properties: Section, Property, ReferenceServer, ReferenceValue,
        DifferenceServer, DifferenceValue, Drift.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [PSTypeName('DellServerConfig')]
        $ReferenceConfig,

        [Parameter(Mandatory)]
        [PSTypeName('DellServerConfig')]
        $DifferenceConfig,

        [ValidateSet('System', 'BIOS', 'Firmware', 'Storage', 'Network', 'Memory', 'Power', 'Thermal', 'iDRAC')]
        [string[]]$Section,

        [switch]$IncludeEqual
    )

    $AllSections = @('System', 'BIOS', 'Firmware', 'Storage', 'Network', 'Memory', 'Power', 'Thermal', 'iDRAC')
    if ($Section) {
        $SectionsToCompare = $Section
    } else {
        $SectionsToCompare = $AllSections
    }

    $RefServer = $ReferenceConfig.ServerName
    if (-not $RefServer) { $RefServer = $ReferenceConfig.Target }

    # Support single object or array for DifferenceConfig
    $DiffConfigs = @($DifferenceConfig)

    foreach ($DiffConfig in $DiffConfigs) {
        $DiffServer = $DiffConfig.ServerName
        if (-not $DiffServer) { $DiffServer = $DiffConfig.Target }

        Write-Verbose "Comparing '$RefServer' (reference) vs '$DiffServer' (difference)..."

        # --- System ---
        if ('System' -in $SectionsToCompare -and $ReferenceConfig.System -and $DiffConfig.System) {
            $SystemProps = @('Manufacturer', 'Model', 'BiosVersion', 'ProcessorModel', 'ProcessorCount', 'TotalMemoryGiB')
            foreach ($Prop in $SystemProps) {
                $RefVal = $ReferenceConfig.System.$Prop
                $DiffVal = $DiffConfig.System.$Prop
                if ("$RefVal" -ne "$DiffVal") {
                    Format-DriftReport -Section 'System' -Property $Prop -ReferenceValue $RefVal -DifferenceValue $DiffVal -ReferenceServer $RefServer -DifferenceServer $DiffServer
                } elseif ($IncludeEqual) {
                    [PSCustomObject]@{
                        PSTypeName       = 'DellServerDriftResult'
                        Section          = 'System'
                        Property         = $Prop
                        ReferenceServer  = $RefServer
                        ReferenceValue   = $RefVal
                        DifferenceServer = $DiffServer
                        DifferenceValue  = $DiffVal
                        Drift            = $false
                    }
                }
            }
        }

        # --- BIOS Settings ---
        if ('BIOS' -in $SectionsToCompare -and $ReferenceConfig.BIOS -and $DiffConfig.BIOS) {
            # Get all unique property names from both configs
            $RefProps = @($ReferenceConfig.BIOS.PSObject.Properties.Name)
            $DiffProps = @($DiffConfig.BIOS.PSObject.Properties.Name)
            $AllProps = ($RefProps + $DiffProps) | Sort-Object -Unique

            foreach ($Prop in $AllProps) {
                $RefVal = $ReferenceConfig.BIOS.$Prop
                $DiffVal = $DiffConfig.BIOS.$Prop
                if ("$RefVal" -ne "$DiffVal") {
                    Format-DriftReport -Section 'BIOS' -Property $Prop -ReferenceValue $RefVal -DifferenceValue $DiffVal -ReferenceServer $RefServer -DifferenceServer $DiffServer
                } elseif ($IncludeEqual) {
                    [PSCustomObject]@{
                        PSTypeName       = 'DellServerDriftResult'
                        Section          = 'BIOS'
                        Property         = $Prop
                        ReferenceServer  = $RefServer
                        ReferenceValue   = $RefVal
                        DifferenceServer = $DiffServer
                        DifferenceValue  = $DiffVal
                        Drift            = $false
                    }
                }
            }
        }

        # --- Firmware ---
        if ('Firmware' -in $SectionsToCompare -and $ReferenceConfig.Firmware -and $DiffConfig.Firmware) {
            # Index firmware by component name for comparison
            $RefFwIndex = @{}
            foreach ($Fw in $ReferenceConfig.Firmware) {
                $Key = $Fw.Name
                if ($Key) { $RefFwIndex[$Key] = $Fw }
            }
            $DiffFwIndex = @{}
            foreach ($Fw in $DiffConfig.Firmware) {
                $Key = $Fw.Name
                if ($Key) { $DiffFwIndex[$Key] = $Fw }
            }

            $AllFwNames = ($RefFwIndex.Keys + $DiffFwIndex.Keys) | Sort-Object -Unique
            foreach ($FwName in $AllFwNames) {
                $RefVer = if ($RefFwIndex.ContainsKey($FwName)) { $RefFwIndex[$FwName].Version } else { '(not present)' }
                $DiffVer = if ($DiffFwIndex.ContainsKey($FwName)) { $DiffFwIndex[$FwName].Version } else { '(not present)' }

                if ("$RefVer" -ne "$DiffVer") {
                    Format-DriftReport -Section 'Firmware' -Property $FwName -ReferenceValue $RefVer -DifferenceValue $DiffVer -ReferenceServer $RefServer -DifferenceServer $DiffServer
                } elseif ($IncludeEqual) {
                    [PSCustomObject]@{
                        PSTypeName       = 'DellServerDriftResult'
                        Section          = 'Firmware'
                        Property         = $FwName
                        ReferenceServer  = $RefServer
                        ReferenceValue   = $RefVer
                        DifferenceServer = $DiffServer
                        DifferenceValue  = $DiffVer
                        Drift            = $false
                    }
                }
            }
        }

        # --- Storage ---
        if ('Storage' -in $SectionsToCompare -and $ReferenceConfig.Storage -and $DiffConfig.Storage) {
            # Compare controllers by Id
            $RefCtrlIndex = @{}
            foreach ($Ctrl in $ReferenceConfig.Storage) { if ($Ctrl.Id) { $RefCtrlIndex[$Ctrl.Id] = $Ctrl } }
            $DiffCtrlIndex = @{}
            foreach ($Ctrl in $DiffConfig.Storage) { if ($Ctrl.Id) { $DiffCtrlIndex[$Ctrl.Id] = $Ctrl } }

            $AllCtrlIds = ($RefCtrlIndex.Keys + $DiffCtrlIndex.Keys) | Sort-Object -Unique
            foreach ($CtrlId in $AllCtrlIds) {
                $RefCtrl = $RefCtrlIndex[$CtrlId]
                $DiffCtrl = $DiffCtrlIndex[$CtrlId]

                if ($RefCtrl -and $DiffCtrl) {
                    # Compare controller properties
                    if ($RefCtrl.Controller -and $DiffCtrl.Controller) {
                        foreach ($Prop in @('Name', 'Model', 'FirmwareVersion')) {
                            $RefVal = $RefCtrl.Controller.$Prop
                            $DiffVal = $DiffCtrl.Controller.$Prop
                            if ("$RefVal" -ne "$DiffVal") {
                                Format-DriftReport -Section 'Storage' -Property "${CtrlId}.Controller.${Prop}" -ReferenceValue $RefVal -DifferenceValue $DiffVal -ReferenceServer $RefServer -DifferenceServer $DiffServer
                            }
                        }
                    }

                    # Compare drive count
                    $RefDriveCount = @($RefCtrl.Drives).Count
                    $DiffDriveCount = @($DiffCtrl.Drives).Count
                    if ($RefDriveCount -ne $DiffDriveCount) {
                        Format-DriftReport -Section 'Storage' -Property "${CtrlId}.DriveCount" -ReferenceValue $RefDriveCount -DifferenceValue $DiffDriveCount -ReferenceServer $RefServer -DifferenceServer $DiffServer
                    }

                    # Compare volume configuration
                    $RefVolCount = @($RefCtrl.Volumes).Count
                    $DiffVolCount = @($DiffCtrl.Volumes).Count
                    if ($RefVolCount -ne $DiffVolCount) {
                        Format-DriftReport -Section 'Storage' -Property "${CtrlId}.VolumeCount" -ReferenceValue $RefVolCount -DifferenceValue $DiffVolCount -ReferenceServer $RefServer -DifferenceServer $DiffServer
                    }
                } elseif ($RefCtrl -and -not $DiffCtrl) {
                    Format-DriftReport -Section 'Storage' -Property "${CtrlId}" -ReferenceValue $RefCtrl.Name -DifferenceValue '(not present)' -ReferenceServer $RefServer -DifferenceServer $DiffServer
                } elseif (-not $RefCtrl -and $DiffCtrl) {
                    Format-DriftReport -Section 'Storage' -Property "${CtrlId}" -ReferenceValue '(not present)' -DifferenceValue $DiffCtrl.Name -ReferenceServer $RefServer -DifferenceServer $DiffServer
                }
            }
        }

        # --- Network ---
        if ('Network' -in $SectionsToCompare -and $ReferenceConfig.Network -and $DiffConfig.Network) {
            $RefNicIndex = @{}
            foreach ($Nic in $ReferenceConfig.Network) { if ($Nic.Id) { $RefNicIndex[$Nic.Id] = $Nic } }
            $DiffNicIndex = @{}
            foreach ($Nic in $DiffConfig.Network) { if ($Nic.Id) { $DiffNicIndex[$Nic.Id] = $Nic } }

            $AllNicIds = ($RefNicIndex.Keys + $DiffNicIndex.Keys) | Sort-Object -Unique
            foreach ($NicId in $AllNicIds) {
                $RefNic = $RefNicIndex[$NicId]
                $DiffNic = $DiffNicIndex[$NicId]

                if ($RefNic -and $DiffNic) {
                    foreach ($Prop in @('Name', 'Model', 'Manufacturer')) {
                        $RefVal = $RefNic.$Prop
                        $DiffVal = $DiffNic.$Prop
                        if ("$RefVal" -ne "$DiffVal") {
                            Format-DriftReport -Section 'Network' -Property "${NicId}.${Prop}" -ReferenceValue $RefVal -DifferenceValue $DiffVal -ReferenceServer $RefServer -DifferenceServer $DiffServer
                        }
                    }
                } elseif ($RefNic -and -not $DiffNic) {
                    Format-DriftReport -Section 'Network' -Property $NicId -ReferenceValue $RefNic.Name -DifferenceValue '(not present)' -ReferenceServer $RefServer -DifferenceServer $DiffServer
                } elseif (-not $RefNic -and $DiffNic) {
                    Format-DriftReport -Section 'Network' -Property $NicId -ReferenceValue '(not present)' -DifferenceValue $DiffNic.Name -ReferenceServer $RefServer -DifferenceServer $DiffServer
                }
            }
        }

        # --- Memory ---
        if ('Memory' -in $SectionsToCompare -and $ReferenceConfig.Memory -and $DiffConfig.Memory) {
            # Compare DIMM count
            $RefDimmCount = @($ReferenceConfig.Memory).Count
            $DiffDimmCount = @($DiffConfig.Memory).Count
            if ($RefDimmCount -ne $DiffDimmCount) {
                Format-DriftReport -Section 'Memory' -Property 'DIMMCount' -ReferenceValue $RefDimmCount -DifferenceValue $DiffDimmCount -ReferenceServer $RefServer -DifferenceServer $DiffServer
            }

            # Compare DIMMs by slot (Id)
            $RefMemIndex = @{}
            foreach ($Dimm in $ReferenceConfig.Memory) { if ($Dimm.Id) { $RefMemIndex[$Dimm.Id] = $Dimm } }
            $DiffMemIndex = @{}
            foreach ($Dimm in $DiffConfig.Memory) { if ($Dimm.Id) { $DiffMemIndex[$Dimm.Id] = $Dimm } }

            $AllDimmIds = ($RefMemIndex.Keys + $DiffMemIndex.Keys) | Sort-Object -Unique
            foreach ($DimmId in $AllDimmIds) {
                $RefDimm = $RefMemIndex[$DimmId]
                $DiffDimm = $DiffMemIndex[$DimmId]

                if ($RefDimm -and $DiffDimm) {
                    foreach ($Prop in @('CapacityGB', 'MemoryType', 'SpeedMHz', 'Manufacturer')) {
                        $RefVal = $RefDimm.$Prop
                        $DiffVal = $DiffDimm.$Prop
                        if ("$RefVal" -ne "$DiffVal") {
                            Format-DriftReport -Section 'Memory' -Property "${DimmId}.${Prop}" -ReferenceValue $RefVal -DifferenceValue $DiffVal -ReferenceServer $RefServer -DifferenceServer $DiffServer
                        }
                    }
                } elseif ($RefDimm -and -not $DiffDimm) {
                    Format-DriftReport -Section 'Memory' -Property $DimmId -ReferenceValue "$($RefDimm.CapacityGB)GB $($RefDimm.MemoryType)" -DifferenceValue '(not present)' -ReferenceServer $RefServer -DifferenceServer $DiffServer
                } elseif (-not $RefDimm -and $DiffDimm) {
                    Format-DriftReport -Section 'Memory' -Property $DimmId -ReferenceValue '(not present)' -DifferenceValue "$($DiffDimm.CapacityGB)GB $($DiffDimm.MemoryType)" -ReferenceServer $RefServer -DifferenceServer $DiffServer
                }
            }
        }

        # --- Power ---
        if ('Power' -in $SectionsToCompare -and $ReferenceConfig.Power -and $DiffConfig.Power) {
            # Compare PSU count
            $RefPsuCount = @($ReferenceConfig.Power.PowerSupplies).Count
            $DiffPsuCount = @($DiffConfig.Power.PowerSupplies).Count
            if ($RefPsuCount -ne $DiffPsuCount) {
                Format-DriftReport -Section 'Power' -Property 'PSUCount' -ReferenceValue $RefPsuCount -DifferenceValue $DiffPsuCount -ReferenceServer $RefServer -DifferenceServer $DiffServer
            }

            # Compare PSU wattage and model
            $MaxPSU = [Math]::Max($RefPsuCount, $DiffPsuCount)
            for ($i = 0; $i -lt $MaxPSU; $i++) {
                $RefPSU = if ($i -lt $RefPsuCount) { $ReferenceConfig.Power.PowerSupplies[$i] } else { $null }
                $DiffPSU = if ($i -lt $DiffPsuCount) { $DiffConfig.Power.PowerSupplies[$i] } else { $null }

                if ($RefPSU -and $DiffPSU) {
                    foreach ($Prop in @('Model', 'PowerCapacityWatts', 'FirmwareVersion')) {
                        $RefVal = $RefPSU.$Prop
                        $DiffVal = $DiffPSU.$Prop
                        if ("$RefVal" -ne "$DiffVal") {
                            Format-DriftReport -Section 'Power' -Property "PSU${i}.${Prop}" -ReferenceValue $RefVal -DifferenceValue $DiffVal -ReferenceServer $RefServer -DifferenceServer $DiffServer
                        }
                    }
                }
            }
        }

        # --- Thermal ---
        if ('Thermal' -in $SectionsToCompare -and $ReferenceConfig.Thermal -and $DiffConfig.Thermal) {
            # Compare fan count
            $RefFanCount = @($ReferenceConfig.Thermal.Fans).Count
            $DiffFanCount = @($DiffConfig.Thermal.Fans).Count
            if ($RefFanCount -ne $DiffFanCount) {
                Format-DriftReport -Section 'Thermal' -Property 'FanCount' -ReferenceValue $RefFanCount -DifferenceValue $DiffFanCount -ReferenceServer $RefServer -DifferenceServer $DiffServer
            }

            # Compare temperature sensor health
            $RefTempIndex = @{}
            foreach ($T in $ReferenceConfig.Thermal.Temperatures) { if ($T.Name) { $RefTempIndex[$T.Name] = $T } }
            $DiffTempIndex = @{}
            foreach ($T in $DiffConfig.Thermal.Temperatures) { if ($T.Name) { $DiffTempIndex[$T.Name] = $T } }

            $AllTempNames = ($RefTempIndex.Keys + $DiffTempIndex.Keys) | Sort-Object -Unique
            foreach ($TempName in $AllTempNames) {
                $RefTemp = $RefTempIndex[$TempName]
                $DiffTemp = $DiffTempIndex[$TempName]
                if ($RefTemp -and $DiffTemp) {
                    if ("$($RefTemp.Status)" -ne "$($DiffTemp.Status)") {
                        Format-DriftReport -Section 'Thermal' -Property "${TempName}.Status" -ReferenceValue $RefTemp.Status -DifferenceValue $DiffTemp.Status -ReferenceServer $RefServer -DifferenceServer $DiffServer
                    }
                }
            }
        }

        # --- iDRAC ---
        if ('iDRAC' -in $SectionsToCompare -and $ReferenceConfig.iDRAC -and $DiffConfig.iDRAC) {
            foreach ($Prop in @('FirmwareVersion', 'Model')) {
                $RefVal = $ReferenceConfig.iDRAC.$Prop
                $DiffVal = $DiffConfig.iDRAC.$Prop
                if ("$RefVal" -ne "$DiffVal") {
                    Format-DriftReport -Section 'iDRAC' -Property $Prop -ReferenceValue $RefVal -DifferenceValue $DiffVal -ReferenceServer $RefServer -DifferenceServer $DiffServer
                } elseif ($IncludeEqual) {
                    [PSCustomObject]@{
                        PSTypeName       = 'DellServerDriftResult'
                        Section          = 'iDRAC'
                        Property         = $Prop
                        ReferenceServer  = $RefServer
                        ReferenceValue   = $RefVal
                        DifferenceServer = $DiffServer
                        DifferenceValue  = $DiffVal
                        Drift            = $false
                    }
                }
            }
        }
    }
}
