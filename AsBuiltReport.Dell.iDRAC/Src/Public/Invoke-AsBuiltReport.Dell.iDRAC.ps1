function Invoke-AsBuiltReport.Dell.iDRAC {
    <#
    .SYNOPSIS
        Generates a Dell iDRAC As Built Report using PScribo.
    .DESCRIPTION
        Collects Dell server configuration from iDRAC via the Redfish API and renders
        a formatted report in Word/HTML/Text using PScribo. Supports all sections:
        System, BIOS, Firmware, Storage, Network, Memory, Power, Thermal, and iDRAC.

        This function is called by New-AsBuiltReport from AsBuiltReport.Core and should
        not normally be invoked directly.
    .PARAMETER Target
        One or more iDRAC hostnames or IP addresses.
    .PARAMETER Credential
        PSCredential object for iDRAC authentication.
    .PARAMETER UseInteractiveAuth
        Not supported for iDRAC. Included for interface compatibility.
    .NOTES
        Version:        0.1.0
        Author:         Manny Pace
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]]$Target,

        [Parameter(Mandatory)]
        [PSCredential]$Credential,

        [switch]$UseInteractiveAuth
    )

    # Collect configuration from all targets
    $AllConfigs = @()
    foreach ($iDRACTarget in $Target) {
        Write-PScriboMessage -Plugin "Module" -Message "Collecting configuration from iDRAC '$iDRACTarget'..."
        try {
            $Config = Get-DellServerConfig -Target $iDRACTarget -Credential $Credential -SkipCertificateCheck
            $AllConfigs += $Config
        } catch {
            Write-PScriboMessage -Plugin "Module" -IsWarning "Failed to connect to iDRAC '$iDRACTarget': $($_.Exception.Message)"
        }
    }

    if ($AllConfigs.Count -eq 0) {
        Paragraph "No iDRAC targets could be reached. Please verify connectivity and credentials." -Bold
        return
    }

    # Report InfoLevel settings from config
    $InfoLevel = if ($Global:ReportConfig.InfoLevel) { $Global:ReportConfig.InfoLevel } else { $null }

    foreach ($ServerConfig in $AllConfigs) {
        $ServerName = $ServerConfig.ServerName
        if (-not $ServerName) { $ServerName = $ServerConfig.Target }

        Section -Style Heading1 "$ServerName" {
            Paragraph "Configuration report for Dell server '$ServerName' collected from iDRAC at $($ServerConfig.Target) on $($ServerConfig.CollectedAt.ToString('yyyy-MM-dd HH:mm:ss')) UTC."
            BlankLine

            #region System Overview
            if ($ServerConfig.System) {
                $ShowSystem = $true
                if ($InfoLevel -and $null -ne $InfoLevel.System -and $InfoLevel.System -eq 0) { $ShowSystem = $false }

                if ($ShowSystem) {
                    Section -Style Heading2 'System Overview' {
                        $SystemData = [ordered]@{
                            'Host Name'       = $ServerConfig.System.HostName
                            'Manufacturer'    = $ServerConfig.System.Manufacturer
                            'Model'           = $ServerConfig.System.Model
                            'Service Tag'     = $ServerConfig.System.ServiceTag
                            'Serial Number'   = $ServerConfig.System.SerialNumber
                            'BIOS Version'    = $ServerConfig.System.BiosVersion
                            'Power State'     = $ServerConfig.System.PowerState
                            'Health Status'   = $ServerConfig.System.Status
                            'Processor Model' = $ServerConfig.System.ProcessorModel
                            'Processor Count' = $ServerConfig.System.ProcessorCount
                            'Total Memory (GiB)' = $ServerConfig.System.TotalMemoryGiB
                            'Memory Status'   = $ServerConfig.System.MemoryStatus
                        }
                        $SystemData | Table -Name "$ServerName - System Overview" -List -ColumnWidths 40, 60

                        # Health Check highlighting
                        if ($Global:Healthcheck) {
                            if ($ServerConfig.System.Status -ne 'OK') {
                                Paragraph "System health status is '$($ServerConfig.System.Status)'." -Bold -Color 'CC0000'
                            }
                        }
                    }
                }
            }
            #endregion System Overview

            #region BIOS Settings
            if ($ServerConfig.BIOS) {
                $ShowBIOS = $true
                if ($InfoLevel -and $null -ne $InfoLevel.BIOS -and $InfoLevel.BIOS -eq 0) { $ShowBIOS = $false }

                if ($ShowBIOS) {
                    Section -Style Heading2 'BIOS Settings' {
                        $BiosProps = $ServerConfig.BIOS.PSObject.Properties | Sort-Object Name
                        $DetailedBIOS = $true
                        if ($InfoLevel -and $null -ne $InfoLevel.BIOS -and $InfoLevel.BIOS -lt 2) { $DetailedBIOS = $false }

                        if ($DetailedBIOS) {
                            # Full BIOS dump — every setting
                            $BiosTable = foreach ($Prop in $BiosProps) {
                                [PSCustomObject]@{
                                    'Setting' = $Prop.Name
                                    'Value'   = "$($Prop.Value)"
                                }
                            }
                            $BiosTable | Table -Name "$ServerName - BIOS Settings" -ColumnWidths 50, 50
                        } else {
                            # Summary: key BIOS settings only
                            $KeySettings = @('BootMode', 'SysProfile', 'LogicalProc', 'VirtualizationTechnology',
                                'SriovGlobalEnable', 'PxeDev1EnDis', 'MemOpMode', 'SystemModelName')
                            $BiosSummary = foreach ($Prop in $BiosProps) {
                                if ($Prop.Name -in $KeySettings) {
                                    [PSCustomObject]@{
                                        'Setting' = $Prop.Name
                                        'Value'   = "$($Prop.Value)"
                                    }
                                }
                            }
                            if ($BiosSummary) {
                                $BiosSummary | Table -Name "$ServerName - Key BIOS Settings" -ColumnWidths 50, 50
                            }
                        }
                    }
                }
            }
            #endregion BIOS Settings

            #region Firmware Inventory
            if ($ServerConfig.Firmware) {
                $ShowFirmware = $true
                if ($InfoLevel -and $null -ne $InfoLevel.Firmware -and $InfoLevel.Firmware -eq 0) { $ShowFirmware = $false }

                if ($ShowFirmware) {
                    Section -Style Heading2 'Firmware Inventory' {
                        $FwTable = foreach ($Fw in $ServerConfig.Firmware) {
                            [PSCustomObject]@{
                                'Component'   = $Fw.Name
                                'Version'     = $Fw.Version
                                'Updateable'  = $Fw.Updateable
                                'Status'      = $Fw.Status
                            }
                        }
                        $FwTable | Sort-Object Component | Table -Name "$ServerName - Firmware Inventory" -ColumnWidths 40, 25, 15, 20
                    }
                }
            }
            #endregion Firmware Inventory

            #region Storage
            if ($ServerConfig.Storage) {
                $ShowStorage = $true
                if ($InfoLevel -and $null -ne $InfoLevel.Storage -and $InfoLevel.Storage -eq 0) { $ShowStorage = $false }

                if ($ShowStorage) {
                    Section -Style Heading2 'Storage' {
                        foreach ($Controller in $ServerConfig.Storage) {
                            Section -Style Heading3 "$($Controller.Name)" {
                                if ($Controller.Controller) {
                                    $CtrlData = [ordered]@{
                                        'Name'             = $Controller.Controller.Name
                                        'Model'            = $Controller.Controller.Model
                                        'Firmware Version' = $Controller.Controller.FirmwareVersion
                                        'Status'           = $Controller.Controller.Status
                                        'Speed (Gbps)'     = $Controller.Controller.SpeedGbps
                                        'Cache Size (GB)'  = $Controller.Controller.CacheSizeGB
                                    }
                                    $CtrlData | Table -Name "$ServerName - $($Controller.Id) Controller" -List -ColumnWidths 40, 60
                                }

                                if ($Controller.Drives -and $Controller.Drives.Count -gt 0) {
                                    Section -Style Heading4 'Physical Drives' {
                                        $DriveTable = foreach ($Drive in $Controller.Drives) {
                                            [PSCustomObject]@{
                                                'Name'       = $Drive.Name
                                                'Model'      = $Drive.Model
                                                'Capacity (GB)' = $Drive.CapacityGB
                                                'Media Type' = $Drive.MediaType
                                                'Protocol'   = $Drive.Protocol
                                                'Status'     = $Drive.Status
                                            }
                                        }
                                        $DriveTable | Table -Name "$ServerName - $($Controller.Id) Drives" -ColumnWidths 15, 20, 15, 15, 15, 20

                                        if ($Global:Healthcheck) {
                                            foreach ($Drive in $Controller.Drives) {
                                                if ($Drive.FailurePredicted) {
                                                    Paragraph "Drive '$($Drive.Name)' has predictive failure alert." -Bold -Color 'CC0000'
                                                }
                                            }
                                        }
                                    }
                                }

                                if ($Controller.Volumes -and $Controller.Volumes.Count -gt 0) {
                                    Section -Style Heading4 'Virtual Disks' {
                                        $VolTable = foreach ($Vol in $Controller.Volumes) {
                                            [PSCustomObject]@{
                                                'Name'          = $Vol.Name
                                                'RAID Type'     = $Vol.RAIDType
                                                'Capacity (GB)' = $Vol.CapacityGB
                                                'Status'        = $Vol.Status
                                                'Encrypted'     = $Vol.Encrypted
                                            }
                                        }
                                        $VolTable | Table -Name "$ServerName - $($Controller.Id) Volumes" -ColumnWidths 20, 20, 20, 20, 20
                                    }
                                }
                            }
                        }
                    }
                }
            }
            #endregion Storage

            #region Network Adapters
            if ($ServerConfig.Network) {
                $ShowNetwork = $true
                if ($InfoLevel -and $null -ne $InfoLevel.Network -and $InfoLevel.Network -eq 0) { $ShowNetwork = $false }

                if ($ShowNetwork) {
                    Section -Style Heading2 'Network Adapters' {
                        foreach ($Adapter in $ServerConfig.Network) {
                            Section -Style Heading3 "$($Adapter.Name)" {
                                $NicData = [ordered]@{
                                    'Id'           = $Adapter.Id
                                    'Manufacturer' = $Adapter.Manufacturer
                                    'Model'        = $Adapter.Model
                                    'Part Number'  = $Adapter.PartNumber
                                    'Serial Number' = $Adapter.SerialNumber
                                    'Status'       = $Adapter.Status
                                }
                                $NicData | Table -Name "$ServerName - $($Adapter.Id)" -List -ColumnWidths 40, 60

                                if ($Adapter.Ports -and $Adapter.Ports.Count -gt 0) {
                                    $PortTable = foreach ($Port in $Adapter.Ports) {
                                        [PSCustomObject]@{
                                            'Port Id'     = $Port.Id
                                            'Link Status' = $Port.LinkStatus
                                            'Speed (Mbps)' = $Port.CurrentSpeedGbps
                                            'MAC Address'  = ($Port.AssociatedMAC -join ', ')
                                        }
                                    }
                                    $PortTable | Table -Name "$ServerName - $($Adapter.Id) Ports" -ColumnWidths 20, 25, 25, 30
                                }
                            }
                        }
                    }
                }
            }
            #endregion Network Adapters

            #region Memory
            if ($ServerConfig.Memory) {
                $ShowMemory = $true
                if ($InfoLevel -and $null -ne $InfoLevel.Memory -and $InfoLevel.Memory -eq 0) { $ShowMemory = $false }

                if ($ShowMemory) {
                    Section -Style Heading2 'Memory' {
                        $MemTable = foreach ($Dimm in $ServerConfig.Memory) {
                            [PSCustomObject]@{
                                'Slot'          = $Dimm.Id
                                'Capacity (GB)' = $Dimm.CapacityGB
                                'Type'          = $Dimm.MemoryType
                                'Speed (MHz)'   = $Dimm.SpeedMHz
                                'Manufacturer'  = $Dimm.Manufacturer
                                'Part Number'   = $Dimm.PartNumber
                                'Status'        = $Dimm.Status
                            }
                        }
                        $MemTable | Table -Name "$ServerName - Memory DIMMs" -ColumnWidths 18, 12, 10, 12, 16, 20, 12

                        if ($Global:Healthcheck) {
                            foreach ($Dimm in $ServerConfig.Memory) {
                                if ($Dimm.Status -and $Dimm.Status -ne 'OK') {
                                    Paragraph "DIMM '$($Dimm.Id)' health status is '$($Dimm.Status)'." -Bold -Color 'CC0000'
                                }
                            }
                        }
                    }
                }
            }
            #endregion Memory

            #region Power
            if ($ServerConfig.Power) {
                $ShowPower = $true
                if ($InfoLevel -and $null -ne $InfoLevel.Power -and $InfoLevel.Power -eq 0) { $ShowPower = $false }

                if ($ShowPower) {
                    Section -Style Heading2 'Power' {
                        if ($ServerConfig.Power.PowerSupplies -and $ServerConfig.Power.PowerSupplies.Count -gt 0) {
                            Section -Style Heading3 'Power Supplies' {
                                $PsuTable = foreach ($PSU in $ServerConfig.Power.PowerSupplies) {
                                    [PSCustomObject]@{
                                        'Name'          = $PSU.Name
                                        'Model'         = $PSU.Model
                                        'Capacity (W)'  = $PSU.PowerCapacityWatts
                                        'Input (V)'     = $PSU.LineInputVoltage
                                        'Output (W)'    = $PSU.PowerOutputWatts
                                        'Firmware'      = $PSU.FirmwareVersion
                                        'Status'        = $PSU.Status
                                    }
                                }
                                $PsuTable | Table -Name "$ServerName - Power Supplies" -ColumnWidths 14, 16, 14, 12, 12, 16, 16
                            }
                        }

                        if ($ServerConfig.Power.PowerControl) {
                            Section -Style Heading3 'Power Consumption' {
                                $PcData = [ordered]@{
                                    'Current Consumed (W)' = $ServerConfig.Power.PowerControl.ConsumedWatts
                                    'Capacity (W)'         = $ServerConfig.Power.PowerControl.CapacityWatts
                                    'Min Consumed (W)'     = $ServerConfig.Power.PowerControl.MinConsumed
                                    'Max Consumed (W)'     = $ServerConfig.Power.PowerControl.MaxConsumed
                                    'Avg Consumed (W)'     = $ServerConfig.Power.PowerControl.AvgConsumed
                                }
                                $PcData | Table -Name "$ServerName - Power Consumption" -List -ColumnWidths 40, 60
                            }
                        }
                    }
                }
            }
            #endregion Power

            #region Thermal
            if ($ServerConfig.Thermal) {
                $ShowThermal = $true
                if ($InfoLevel -and $null -ne $InfoLevel.Thermal -and $InfoLevel.Thermal -eq 0) { $ShowThermal = $false }

                if ($ShowThermal) {
                    Section -Style Heading2 'Thermal' {
                        if ($ServerConfig.Thermal.Temperatures -and $ServerConfig.Thermal.Temperatures.Count -gt 0) {
                            Section -Style Heading3 'Temperature Sensors' {
                                $TempTable = foreach ($Temp in $ServerConfig.Thermal.Temperatures) {
                                    [PSCustomObject]@{
                                        'Sensor'              = $Temp.Name
                                        'Reading (C)'         = $Temp.ReadingCelsius
                                        'Critical Threshold'  = $Temp.UpperThresholdCritical
                                        'Fatal Threshold'     = $Temp.UpperThresholdFatal
                                        'Status'              = $Temp.Status
                                    }
                                }
                                $TempTable | Table -Name "$ServerName - Temperature Sensors" -ColumnWidths 30, 15, 20, 20, 15

                                if ($Global:Healthcheck) {
                                    foreach ($Temp in $ServerConfig.Thermal.Temperatures) {
                                        if ($Temp.Status -and $Temp.Status -ne 'OK') {
                                            Paragraph "Temperature sensor '$($Temp.Name)' status is '$($Temp.Status)' at $($Temp.ReadingCelsius)C." -Bold -Color 'CC0000'
                                        }
                                    }
                                }
                            }
                        }

                        if ($ServerConfig.Thermal.Fans -and $ServerConfig.Thermal.Fans.Count -gt 0) {
                            Section -Style Heading3 'Fans' {
                                $FanTable = foreach ($Fan in $ServerConfig.Thermal.Fans) {
                                    [PSCustomObject]@{
                                        'Fan'        = $Fan.Name
                                        'Speed (RPM)' = $Fan.ReadingRPM
                                        'Status'     = $Fan.Status
                                    }
                                }
                                $FanTable | Table -Name "$ServerName - Fans" -ColumnWidths 40, 30, 30
                            }
                        }
                    }
                }
            }
            #endregion Thermal

            #region iDRAC
            if ($ServerConfig.iDRAC) {
                $ShowiDRAC = $true
                if ($InfoLevel -and $null -ne $InfoLevel.iDRAC -and $InfoLevel.iDRAC -eq 0) { $ShowiDRAC = $false }

                if ($ShowiDRAC) {
                    Section -Style Heading2 'iDRAC Configuration' {
                        $iDRACData = [ordered]@{
                            'Firmware Version' = $ServerConfig.iDRAC.FirmwareVersion
                            'Model'            = $ServerConfig.iDRAC.Model
                            'Health Status'    = $ServerConfig.iDRAC.Status
                            'Date / Time'      = $ServerConfig.iDRAC.DateTime
                            'Time Zone Offset' = $ServerConfig.iDRAC.DateTimeOffset
                        }
                        $iDRACData | Table -Name "$ServerName - iDRAC" -List -ColumnWidths 40, 60

                        if ($ServerConfig.iDRAC.EthernetInterfaces -and $ServerConfig.iDRAC.EthernetInterfaces.Count -gt 0) {
                            Section -Style Heading3 'iDRAC Network Interfaces' {
                                $EthTable = foreach ($Eth in $ServerConfig.iDRAC.EthernetInterfaces) {
                                    [PSCustomObject]@{
                                        'Interface'    = $Eth.Name
                                        'MAC Address'  = $Eth.MACAddress
                                        'IPv4 Address' = $Eth.IPv4Address
                                        'Subnet Mask'  = $Eth.IPv4Subnet
                                        'Gateway'      = $Eth.IPv4Gateway
                                        'DHCP'         = $Eth.DHCP
                                        'Speed (Mbps)' = $Eth.SpeedMbps
                                    }
                                }
                                $EthTable | Table -Name "$ServerName - iDRAC Network" -ColumnWidths 16, 16, 16, 14, 14, 10, 14
                            }
                        }
                    }
                }
            }
            #endregion iDRAC
        }
    }

    #region Drift Comparison
    # If multiple targets, automatically include a drift comparison section
    if ($AllConfigs.Count -gt 1) {
        Section -Style Heading1 'Configuration Drift Analysis' {
            Paragraph "Comparison of all servers against '$($AllConfigs[0].ServerName)' as the baseline reference."
            BlankLine

            $BaselineConfig = $AllConfigs[0]

            for ($i = 1; $i -lt $AllConfigs.Count; $i++) {
                $CompareConfig = $AllConfigs[$i]
                $CompareName = $CompareConfig.ServerName
                if (-not $CompareName) { $CompareName = $CompareConfig.Target }

                $DriftResults = Compare-DellServerConfig -ReferenceConfig $BaselineConfig -DifferenceConfig $CompareConfig

                Section -Style Heading2 "Drift: $($BaselineConfig.ServerName) vs $CompareName" {
                    if ($DriftResults -and $DriftResults.Count -gt 0) {
                        Paragraph "$($DriftResults.Count) configuration difference(s) detected." -Bold

                        # Group by section for cleaner output
                        $GroupedDrift = $DriftResults | Group-Object -Property Section

                        foreach ($Group in $GroupedDrift) {
                            Section -Style Heading3 "$($Group.Name) ($($Group.Count) difference(s))" {
                                $DriftTable = foreach ($Item in $Group.Group) {
                                    [PSCustomObject]@{
                                        'Property'        = $Item.Property
                                        'Baseline Value'  = "$($Item.ReferenceValue)"
                                        'Current Value'   = "$($Item.DifferenceValue)"
                                    }
                                }
                                $DriftTable | Table -Name "Drift - $($Group.Name)" -ColumnWidths 40, 30, 30
                            }
                        }
                    } else {
                        Paragraph 'No configuration drift detected. Servers are identical.' -Bold -Color '009900'
                    }
                }
            }
        }
    }
    #endregion Drift Comparison
}
