function Get-DellServerConfig {
    <#
    .SYNOPSIS
        Collects Dell server configuration from iDRAC via the Redfish API.
    .DESCRIPTION
        Connects to one or more Dell iDRAC endpoints and collects server configuration
        including BIOS settings, firmware inventory, storage, network adapters, memory,
        power supplies, thermal sensors, and iDRAC configuration.

        Returns a structured object per server that can be used for documentation,
        auditing, or drift detection via Compare-DellServerConfig.
    .PARAMETER Target
        One or more iDRAC hostnames or IP addresses.
    .PARAMETER Credential
        PSCredential object for iDRAC authentication (typically root/calvin by default).
    .PARAMETER SkipCertificateCheck
        Skip SSL certificate validation. Common for self-signed iDRAC certificates.
    .PARAMETER Port
        HTTPS port for iDRAC. Defaults to 443.
    .PARAMETER Section
        Limit collection to specific sections. Valid values:
        System, BIOS, Firmware, Storage, Network, Memory, Power, Thermal, iDRAC.
        If not specified, all sections are collected.
    .EXAMPLE
        $cred = Get-Credential
        $config = Get-DellServerConfig -Target '192.168.1.100' -Credential $cred -SkipCertificateCheck

        Collects full server configuration from a single iDRAC.
    .EXAMPLE
        $configs = '192.168.1.100', '192.168.1.101' | Get-DellServerConfig -Credential $cred -SkipCertificateCheck

        Collects configuration from multiple iDRACs via pipeline.
    .EXAMPLE
        Get-DellServerConfig -Target '192.168.1.100' -Credential $cred -Section BIOS, Firmware -SkipCertificateCheck

        Collects only BIOS settings and firmware inventory.
    .OUTPUTS
        PSCustomObject with properties: ServerName, Target, CollectedAt, System, BIOS,
        Firmware, Storage, Network, Memory, Power, Thermal, iDRAC.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('iDRAC', 'Hostname', 'IPAddress')]
        [string[]]$Target,

        [Parameter(Mandatory)]
        [PSCredential]$Credential,

        [switch]$SkipCertificateCheck,

        [int]$Port = 443,

        [ValidateSet('System', 'BIOS', 'Firmware', 'Storage', 'Network', 'Memory', 'Power', 'Thermal', 'iDRAC')]
        [string[]]$Section
    )

    begin {
        $RedfishParams = @{
            Credential          = $Credential
            SkipCertificateCheck = $SkipCertificateCheck
            Port                = $Port
        }

        $AllSections = @('System', 'BIOS', 'Firmware', 'Storage', 'Network', 'Memory', 'Power', 'Thermal', 'iDRAC')
        if ($Section) {
            $SectionsToCollect = $Section
        } else {
            $SectionsToCollect = $AllSections
        }
    }

    process {
        foreach ($iDRACTarget in $Target) {
            Write-Verbose "Connecting to iDRAC at '$iDRACTarget'..."

            $ServerConfig = [PSCustomObject]@{
                PSTypeName  = 'DellServerConfig'
                ServerName  = $null
                Target      = $iDRACTarget
                CollectedAt = (Get-Date).ToUniversalTime()
                System      = $null
                BIOS        = $null
                Firmware    = $null
                Storage     = $null
                Network     = $null
                Memory      = $null
                Power       = $null
                Thermal     = $null
                iDRAC       = $null
            }

            # --- System Information ---
            if ('System' -in $SectionsToCollect) {
                Write-Verbose "[$iDRACTarget] Collecting system information..."
                $SystemData = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint '/redfish/v1/Systems/System.Embedded.1' @RedfishParams
                if ($SystemData) {
                    $ServerConfig.ServerName = $SystemData.HostName
                    if (-not $ServerConfig.ServerName) {
                        $ServerConfig.ServerName = $iDRACTarget
                    }
                    $ServerConfig.System = [PSCustomObject]@{
                        HostName       = $SystemData.HostName
                        Manufacturer   = $SystemData.Manufacturer
                        Model          = $SystemData.Model
                        SKU            = $SystemData.SKU
                        SerialNumber   = $SystemData.SerialNumber
                        ServiceTag     = $SystemData.SKU
                        BiosVersion    = $SystemData.BiosVersion
                        PowerState     = $SystemData.PowerState
                        Status         = $SystemData.Status.Health
                        ProcessorModel = $SystemData.ProcessorSummary.Model
                        ProcessorCount = $SystemData.ProcessorSummary.Count
                        TotalMemoryGiB = $SystemData.MemorySummary.TotalSystemMemoryGiB
                        MemoryStatus   = $SystemData.MemorySummary.Status.Health
                    }
                }
            }

            # Set ServerName fallback if System was skipped
            if (-not $ServerConfig.ServerName) {
                $ServerConfig.ServerName = $iDRACTarget
            }

            # --- BIOS Settings ---
            if ('BIOS' -in $SectionsToCollect) {
                Write-Verbose "[$iDRACTarget] Collecting BIOS settings..."
                $BiosData = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint '/redfish/v1/Systems/System.Embedded.1/Bios' @RedfishParams
                if ($BiosData -and $BiosData.Attributes) {
                    $BiosSettings = [ordered]@{}
                    foreach ($Property in ($BiosData.Attributes.PSObject.Properties | Sort-Object Name)) {
                        $BiosSettings[$Property.Name] = $Property.Value
                    }
                    $ServerConfig.BIOS = [PSCustomObject]$BiosSettings
                }
            }

            # --- Firmware Inventory ---
            if ('Firmware' -in $SectionsToCollect) {
                Write-Verbose "[$iDRACTarget] Collecting firmware inventory..."
                $FwCollection = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint '/redfish/v1/UpdateService/FirmwareInventory' @RedfishParams
                if ($FwCollection -and $FwCollection.Members) {
                    $FirmwareList = @()
                    foreach ($Member in $FwCollection.Members) {
                        $FwUri = $Member.'@odata.id'
                        if ($FwUri) {
                            $FwDetail = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint $FwUri @RedfishParams
                            if ($FwDetail) {
                                $FirmwareList += [PSCustomObject]@{
                                    Name         = $FwDetail.Name
                                    Id           = $FwDetail.Id
                                    Version      = $FwDetail.Version
                                    Updateable   = $FwDetail.Updateable
                                    Status       = $FwDetail.Status.Health
                                    ReleaseDate  = $FwDetail.ReleaseDate
                                    Manufacturer = $FwDetail.Manufacturer
                                }
                            }
                        }
                    }
                    $ServerConfig.Firmware = $FirmwareList
                }
            }

            # --- Storage ---
            if ('Storage' -in $SectionsToCollect) {
                Write-Verbose "[$iDRACTarget] Collecting storage configuration..."
                $StorageCollection = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint '/redfish/v1/Systems/System.Embedded.1/Storage' @RedfishParams
                if ($StorageCollection -and $StorageCollection.Members) {
                    $StorageControllers = @()
                    foreach ($Member in $StorageCollection.Members) {
                        $CtrlUri = $Member.'@odata.id'
                        if ($CtrlUri) {
                            $CtrlData = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint $CtrlUri @RedfishParams
                            if ($CtrlData) {
                                # Collect physical drives
                                $Drives = @()
                                if ($CtrlData.Drives) {
                                    foreach ($DriveRef in $CtrlData.Drives) {
                                        $DriveUri = $DriveRef.'@odata.id'
                                        if ($DriveUri) {
                                            $DriveData = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint $DriveUri @RedfishParams
                                            if ($DriveData) {
                                                $Drives += [PSCustomObject]@{
                                                    Name              = $DriveData.Name
                                                    Model             = $DriveData.Model
                                                    Manufacturer      = $DriveData.Manufacturer
                                                    SerialNumber      = $DriveData.SerialNumber
                                                    CapacityBytes     = $DriveData.CapacityBytes
                                                    CapacityGB        = if ($DriveData.CapacityBytes) { [math]::Round($DriveData.CapacityBytes / 1GB, 2) } else { $null }
                                                    MediaType         = $DriveData.MediaType
                                                    Protocol          = $DriveData.Protocol
                                                    Status            = $DriveData.Status.Health
                                                    FirmwareVersion   = $DriveData.Revision
                                                    RotationSpeedRPM  = $DriveData.RotationSpeedRPM
                                                    FailurePredicted  = $DriveData.FailurePredicted
                                                }
                                            }
                                        }
                                    }
                                }

                                # Collect virtual disks / volumes
                                $Volumes = @()
                                if ($CtrlData.Volumes) {
                                    $VolCollection = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint $CtrlData.Volumes.'@odata.id' @RedfishParams
                                    if ($VolCollection -and $VolCollection.Members) {
                                        foreach ($VolRef in $VolCollection.Members) {
                                            $VolData = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint $VolRef.'@odata.id' @RedfishParams
                                            if ($VolData) {
                                                $Volumes += [PSCustomObject]@{
                                                    Name         = $VolData.Name
                                                    RAIDType     = $VolData.RAIDType
                                                    CapacityBytes = $VolData.CapacityBytes
                                                    CapacityGB   = if ($VolData.CapacityBytes) { [math]::Round($VolData.CapacityBytes / 1GB, 2) } else { $null }
                                                    Status       = $VolData.Status.Health
                                                    VolumeType   = $VolData.VolumeType
                                                    Encrypted    = $VolData.Encrypted
                                                }
                                            }
                                        }
                                    }
                                }

                                # Controller info
                                $ControllerInfo = $null
                                if ($CtrlData.StorageControllers) {
                                    $Ctrl = $CtrlData.StorageControllers[0]
                                    $ControllerInfo = [PSCustomObject]@{
                                        Name            = $Ctrl.Name
                                        Manufacturer    = $Ctrl.Manufacturer
                                        Model           = $Ctrl.Model
                                        FirmwareVersion = $Ctrl.FirmwareVersion
                                        Status          = $Ctrl.Status.Health
                                        SpeedGbps       = $Ctrl.SpeedGbps
                                        CacheSizeGB     = if ($Ctrl.CacheSummary.TotalCacheSizeMiB) { [math]::Round($Ctrl.CacheSummary.TotalCacheSizeMiB / 1024, 2) } else { $null }
                                    }
                                }

                                $StorageControllers += [PSCustomObject]@{
                                    Id         = $CtrlData.Id
                                    Name       = $CtrlData.Name
                                    Controller = $ControllerInfo
                                    Drives     = $Drives
                                    Volumes    = $Volumes
                                }
                            }
                        }
                    }
                    $ServerConfig.Storage = $StorageControllers
                }
            }

            # --- Network Adapters ---
            if ('Network' -in $SectionsToCollect) {
                Write-Verbose "[$iDRACTarget] Collecting network adapter information..."
                $NicCollection = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint '/redfish/v1/Systems/System.Embedded.1/NetworkAdapters' @RedfishParams
                if ($NicCollection -and $NicCollection.Members) {
                    $Adapters = @()
                    foreach ($Member in $NicCollection.Members) {
                        $NicUri = $Member.'@odata.id'
                        if ($NicUri) {
                            $NicData = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint $NicUri @RedfishParams
                            if ($NicData) {
                                # Get network ports
                                $Ports = @()
                                if ($NicData.NetworkPorts) {
                                    $PortCollection = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint $NicData.NetworkPorts.'@odata.id' @RedfishParams
                                    if ($PortCollection -and $PortCollection.Members) {
                                        foreach ($PortRef in $PortCollection.Members) {
                                            $PortData = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint $PortRef.'@odata.id' @RedfishParams
                                            if ($PortData) {
                                                $Ports += [PSCustomObject]@{
                                                    Id               = $PortData.Id
                                                    LinkStatus       = $PortData.LinkStatus
                                                    CurrentSpeedGbps = $PortData.CurrentLinkSpeedMbps
                                                    AssociatedMAC    = $PortData.AssociatedNetworkAddresses
                                                }
                                            }
                                        }
                                    }
                                }

                                $Adapters += [PSCustomObject]@{
                                    Id              = $NicData.Id
                                    Name            = $NicData.Name
                                    Manufacturer    = $NicData.Manufacturer
                                    Model           = $NicData.Model
                                    PartNumber      = $NicData.PartNumber
                                    SerialNumber    = $NicData.SerialNumber
                                    Status          = $NicData.Status.Health
                                    Ports           = $Ports
                                }
                            }
                        }
                    }
                    $ServerConfig.Network = $Adapters
                }
            }

            # --- Memory ---
            if ('Memory' -in $SectionsToCollect) {
                Write-Verbose "[$iDRACTarget] Collecting memory information..."
                $MemCollection = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint '/redfish/v1/Systems/System.Embedded.1/Memory' @RedfishParams
                if ($MemCollection -and $MemCollection.Members) {
                    $DIMMs = @()
                    foreach ($Member in $MemCollection.Members) {
                        $MemUri = $Member.'@odata.id'
                        if ($MemUri) {
                            $MemData = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint $MemUri @RedfishParams
                            if ($MemData) {
                                $DIMMs += [PSCustomObject]@{
                                    Id               = $MemData.Id
                                    Name             = $MemData.Name
                                    Manufacturer     = $MemData.Manufacturer
                                    PartNumber       = $MemData.PartNumber
                                    SerialNumber     = $MemData.SerialNumber
                                    CapacityMiB      = $MemData.CapacityMiB
                                    CapacityGB       = if ($MemData.CapacityMiB) { [math]::Round($MemData.CapacityMiB / 1024, 2) } else { $null }
                                    MemoryType       = $MemData.MemoryDeviceType
                                    SpeedMHz         = $MemData.OperatingSpeedMhz
                                    Status           = $MemData.Status.Health
                                    ErrorCorrection  = $MemData.ErrorCorrection
                                    RankCount        = $MemData.RankCount
                                }
                            }
                        }
                    }
                    $ServerConfig.Memory = $DIMMs
                }
            }

            # --- Power ---
            if ('Power' -in $SectionsToCollect) {
                Write-Verbose "[$iDRACTarget] Collecting power supply information..."
                $PowerData = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint '/redfish/v1/Chassis/System.Embedded.1/Power' @RedfishParams
                if ($PowerData) {
                    $PowerSupplies = @()
                    if ($PowerData.PowerSupplies) {
                        foreach ($PSU in $PowerData.PowerSupplies) {
                            $PowerSupplies += [PSCustomObject]@{
                                Name               = $PSU.Name
                                Model              = $PSU.Model
                                Manufacturer       = $PSU.Manufacturer
                                SerialNumber       = $PSU.SerialNumber
                                PartNumber         = $PSU.PartNumber
                                FirmwareVersion    = $PSU.FirmwareVersion
                                PowerCapacityWatts = $PSU.PowerCapacityWatts
                                Status             = $PSU.Status.Health
                                LineInputVoltage   = $PSU.LineInputVoltage
                                PowerInputWatts    = $PSU.PowerInputWatts
                                PowerOutputWatts   = $PSU.PowerOutputWatts
                                EfficiencyRating   = $PSU.EfficiencyPercent
                            }
                        }
                    }

                    $PowerControl = $null
                    if ($PowerData.PowerControl) {
                        $PC = $PowerData.PowerControl[0]
                        $PowerControl = [PSCustomObject]@{
                            ConsumedWatts = $PC.PowerConsumedWatts
                            CapacityWatts = $PC.PowerCapacityWatts
                            MinConsumed   = $PC.PowerMetrics.MinConsumedWatts
                            MaxConsumed   = $PC.PowerMetrics.MaxConsumedWatts
                            AvgConsumed   = $PC.PowerMetrics.AverageConsumedWatts
                        }
                    }

                    $ServerConfig.Power = [PSCustomObject]@{
                        PowerSupplies = $PowerSupplies
                        PowerControl  = $PowerControl
                    }
                }
            }

            # --- Thermal ---
            if ('Thermal' -in $SectionsToCollect) {
                Write-Verbose "[$iDRACTarget] Collecting thermal information..."
                $ThermalData = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint '/redfish/v1/Chassis/System.Embedded.1/Thermal' @RedfishParams
                if ($ThermalData) {
                    $Temperatures = @()
                    if ($ThermalData.Temperatures) {
                        foreach ($Temp in $ThermalData.Temperatures) {
                            $Temperatures += [PSCustomObject]@{
                                Name                    = $Temp.Name
                                ReadingCelsius          = $Temp.ReadingCelsius
                                UpperThresholdCritical  = $Temp.UpperThresholdCritical
                                UpperThresholdFatal     = $Temp.UpperThresholdFatal
                                Status                  = $Temp.Status.Health
                            }
                        }
                    }

                    $Fans = @()
                    if ($ThermalData.Fans) {
                        foreach ($Fan in $ThermalData.Fans) {
                            $Fans += [PSCustomObject]@{
                                Name        = $Fan.Name
                                ReadingRPM  = $Fan.Reading
                                Status      = $Fan.Status.Health
                            }
                        }
                    }

                    $ServerConfig.Thermal = [PSCustomObject]@{
                        Temperatures = $Temperatures
                        Fans         = $Fans
                    }
                }
            }

            # --- iDRAC Configuration ---
            if ('iDRAC' -in $SectionsToCollect) {
                Write-Verbose "[$iDRACTarget] Collecting iDRAC configuration..."
                $iDRACData = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint '/redfish/v1/Managers/iDRAC.Embedded.1' @RedfishParams
                if ($iDRACData) {
                    $EthernetInterfaces = @()
                    if ($iDRACData.EthernetInterfaces) {
                        $EthCollection = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint $iDRACData.EthernetInterfaces.'@odata.id' @RedfishParams
                        if ($EthCollection -and $EthCollection.Members) {
                            foreach ($EthRef in $EthCollection.Members) {
                                $EthData = Invoke-RedfishRequest -Target $iDRACTarget -Endpoint $EthRef.'@odata.id' @RedfishParams
                                if ($EthData) {
                                    $EthernetInterfaces += [PSCustomObject]@{
                                        Id          = $EthData.Id
                                        Name        = $EthData.Name
                                        MACAddress  = $EthData.MACAddress
                                        SpeedMbps   = $EthData.SpeedMbps
                                        IPv4Address = if ($EthData.IPv4Addresses) { $EthData.IPv4Addresses[0].Address } else { $null }
                                        IPv4Subnet  = if ($EthData.IPv4Addresses) { $EthData.IPv4Addresses[0].SubnetMask } else { $null }
                                        IPv4Gateway = if ($EthData.IPv4Addresses) { $EthData.IPv4Addresses[0].Gateway } else { $null }
                                        DHCP        = if ($EthData.DHCPv4) { $EthData.DHCPv4.DHCPEnabled } else { $null }
                                    }
                                }
                            }
                        }
                    }

                    $ServerConfig.iDRAC = [PSCustomObject]@{
                        FirmwareVersion    = $iDRACData.FirmwareVersion
                        Model              = $iDRACData.Model
                        Status             = $iDRACData.Status.Health
                        DateTime           = $iDRACData.DateTime
                        DateTimeOffset     = $iDRACData.DateTimeLocalOffset
                        EthernetInterfaces = $EthernetInterfaces
                    }
                }
            }

            Write-Verbose "[$iDRACTarget] Configuration collection complete."
            $ServerConfig
        }
    }
}
