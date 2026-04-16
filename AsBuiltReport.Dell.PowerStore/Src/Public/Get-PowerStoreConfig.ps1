function Get-PowerStoreConfig {
    <#
    .SYNOPSIS
        Collects Dell PowerStore storage array configuration via the REST API.
    .DESCRIPTION
        Connects to one or more Dell PowerStore arrays and collects configuration
        including cluster info, appliances, volumes, hosts, host groups, protection
        policies, replication, network, hardware, file systems, and software versions.

        Returns a structured object per array that can be used for documentation,
        auditing, or drift detection via Compare-PowerStoreConfig.
    .PARAMETER Target
        One or more PowerStore management IP addresses or hostnames.
    .PARAMETER Credential
        PSCredential object for PowerStore authentication.
    .PARAMETER SkipCertificateCheck
        Skip SSL certificate validation.
    .PARAMETER Port
        HTTPS port for PowerStore API. Defaults to 443.
    .PARAMETER Section
        Limit collection to specific sections. Valid values:
        Cluster, Appliances, Volumes, Hosts, Protection, Network, Hardware, FileSystems, Replication, Software.
        If not specified, all sections are collected.
    .EXAMPLE
        $cred = Get-Credential
        $config = Get-PowerStoreConfig -Target '10.0.0.50' -Credential $cred -SkipCertificateCheck

        Collects full configuration from a single PowerStore array.
    .EXAMPLE
        $configs = '10.0.0.50', '10.0.0.51' | Get-PowerStoreConfig -Credential $cred -SkipCertificateCheck

        Collects configuration from multiple PowerStore arrays via pipeline.
    .EXAMPLE
        Get-PowerStoreConfig -Target '10.0.0.50' -Credential $cred -Section Volumes, Protection -SkipCertificateCheck

        Collects only volume and protection policy information.
    .OUTPUTS
        PSCustomObject with properties: ArrayName, Target, CollectedAt, Cluster,
        Appliances, Volumes, Hosts, HostGroups, Protection, Network, Hardware,
        FileSystems, Replication, Software.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Array', 'Hostname', 'IPAddress')]
        [string[]]$Target,

        [Parameter(Mandatory)]
        [PSCredential]$Credential,

        [switch]$SkipCertificateCheck,

        [int]$Port = 443,

        [ValidateSet('Cluster', 'Appliances', 'Volumes', 'Hosts', 'Protection', 'Network', 'Hardware', 'FileSystems', 'Replication', 'Software')]
        [string[]]$Section
    )

    begin {
        $RequestParams = @{
            Credential           = $Credential
            SkipCertificateCheck = $SkipCertificateCheck
            Port                 = $Port
        }

        $AllSections = @('Cluster', 'Appliances', 'Volumes', 'Hosts', 'Protection', 'Network', 'Hardware', 'FileSystems', 'Replication', 'Software')
        if ($Section) {
            $SectionsToCollect = $Section
        } else {
            $SectionsToCollect = $AllSections
        }
    }

    process {
        foreach ($PowerStoreTarget in $Target) {
            Write-Verbose "Connecting to PowerStore at '$PowerStoreTarget'..."

            $ArrayConfig = [PSCustomObject]@{
                PSTypeName   = 'PowerStoreConfig'
                ArrayName    = $null
                Target       = $PowerStoreTarget
                CollectedAt  = (Get-Date).ToUniversalTime()
                Cluster      = $null
                Appliances   = $null
                Volumes      = $null
                Hosts        = $null
                HostGroups   = $null
                Protection   = $null
                Network      = $null
                Hardware     = $null
                FileSystems  = $null
                Replication  = $null
                Software     = $null
            }

            # --- Cluster ---
            if ('Cluster' -in $SectionsToCollect) {
                Write-Verbose "[$PowerStoreTarget] Collecting cluster information..."
                $ClusterData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/cluster' @RequestParams
                if ($ClusterData) {
                    $Cluster = if ($ClusterData -is [array]) { $ClusterData[0] } else { $ClusterData }
                    $ArrayConfig.ArrayName = $Cluster.name
                    $ArrayConfig.Cluster = [PSCustomObject]@{
                        Name                    = $Cluster.name
                        Id                      = $Cluster.id
                        GlobalId                = $Cluster.global_id
                        ManagementAddress       = $Cluster.management_address
                        State                   = $Cluster.state
                        CompatibilityLevel      = $Cluster.compatibility_level
                        SystemTime              = $Cluster.system_time
                        PhysicalCapacityGB      = if ($Cluster.physical_capacity) { [math]::Round($Cluster.physical_capacity / 1GB, 2) } else { $null }
                        PhysicalUsedGB          = if ($Cluster.physical_used) { [math]::Round($Cluster.physical_used / 1GB, 2) } else { $null }
                        PhysicalUsedPercent     = if ($Cluster.physical_capacity -and $Cluster.physical_capacity -gt 0) { [math]::Round(($Cluster.physical_used / $Cluster.physical_capacity) * 100, 1) } else { $null }
                        DataReductionRatio      = $Cluster.data_reduction_ratio
                        NTPServers              = $Cluster.ntp_server_addresses
                        DNSServers              = $Cluster.dns_server_addresses
                    }
                }
            }

            # Set ArrayName fallback
            if (-not $ArrayConfig.ArrayName) {
                $ArrayConfig.ArrayName = $PowerStoreTarget
            }

            # --- Appliances ---
            if ('Appliances' -in $SectionsToCollect) {
                Write-Verbose "[$PowerStoreTarget] Collecting appliance information..."
                $ApplianceData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/appliance' @RequestParams
                if ($ApplianceData) {
                    $ApplianceList = @()
                    $Appliances = if ($ApplianceData -is [array]) { $ApplianceData } else { @($ApplianceData) }
                    foreach ($App in $Appliances) {
                        $ApplianceList += [PSCustomObject]@{
                            Name              = $App.name
                            Id                = $App.id
                            ServiceTag        = $App.service_tag
                            Model             = $App.model
                            NodeCount         = $App.node_count
                            DriveFailureTolerance = $App.drive_failure_tolerance_level
                            ExpressServiceCode = $App.express_service_code
                        }
                    }
                    $ArrayConfig.Appliances = $ApplianceList
                }
            }

            # --- Volumes ---
            if ('Volumes' -in $SectionsToCollect) {
                Write-Verbose "[$PowerStoreTarget] Collecting volume information..."
                $VolumeData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/volume' @RequestParams
                if ($VolumeData) {
                    $VolumeList = @()
                    $Volumes = if ($VolumeData -is [array]) { $VolumeData } else { @($VolumeData) }
                    foreach ($Vol in $Volumes) {
                        $VolumeList += [PSCustomObject]@{
                            Name                = $Vol.name
                            Id                  = $Vol.id
                            Description         = $Vol.description
                            SizeGB              = if ($Vol.size) { [math]::Round($Vol.size / 1GB, 2) } else { $null }
                            State               = $Vol.state
                            Type                = $Vol.type
                            WWN                 = $Vol.wwn
                            ApplianceId         = $Vol.appliance_id
                            StorageContainerId  = $Vol.storage_container_id
                            ProtectionPolicyId  = $Vol.protection_policy_id
                            PerformancePolicyId = $Vol.performance_policy_id
                            IsReplicationDest   = $Vol.is_replication_destination
                            CreatedAt           = $Vol.creation_timestamp
                            DataReductionRatio  = $Vol.data_reduction_ratio
                            LogicalUsedGB       = if ($Vol.logical_used) { [math]::Round($Vol.logical_used / 1GB, 2) } else { $null }
                        }
                    }
                    $ArrayConfig.Volumes = $VolumeList
                }
            }

            # --- Hosts ---
            if ('Hosts' -in $SectionsToCollect) {
                Write-Verbose "[$PowerStoreTarget] Collecting host information..."
                $HostData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/host' @RequestParams
                if ($HostData) {
                    $HostList = @()
                    $HostEntries = if ($HostData -is [array]) { $HostData } else { @($HostData) }
                    foreach ($H in $HostEntries) {
                        $HostList += [PSCustomObject]@{
                            Name        = $H.name
                            Id          = $H.id
                            Description = $H.description
                            OsType      = $H.os_type
                            HostGroupId = $H.host_group_id
                            Initiators  = $H.initiators
                        }
                    }
                    $ArrayConfig.Hosts = $HostList
                }

                # Host Groups
                Write-Verbose "[$PowerStoreTarget] Collecting host group information..."
                $HostGroupData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/host_group' @RequestParams
                if ($HostGroupData) {
                    $HostGroupList = @()
                    $HostGroups = if ($HostGroupData -is [array]) { $HostGroupData } else { @($HostGroupData) }
                    foreach ($HG in $HostGroups) {
                        $HostGroupList += [PSCustomObject]@{
                            Name        = $HG.name
                            Id          = $HG.id
                            Description = $HG.description
                            HostIds     = $HG.hosts
                        }
                    }
                    $ArrayConfig.HostGroups = $HostGroupList
                }
            }

            # --- Protection ---
            if ('Protection' -in $SectionsToCollect) {
                Write-Verbose "[$PowerStoreTarget] Collecting protection policies..."
                $ProtectionData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/protection_policy' @RequestParams
                if ($ProtectionData) {
                    $PolicyList = @()
                    $Policies = if ($ProtectionData -is [array]) { $ProtectionData } else { @($ProtectionData) }
                    foreach ($Pol in $Policies) {
                        $PolicyList += [PSCustomObject]@{
                            Name            = $Pol.name
                            Id              = $Pol.id
                            Description     = $Pol.description
                            Type            = $Pol.type
                            SnapshotRules   = $Pol.snapshot_rules
                            ReplicationRules = $Pol.replication_rules
                        }
                    }
                    $ArrayConfig.Protection = [PSCustomObject]@{
                        Policies = $PolicyList
                    }
                }

                # Snapshot rules
                $SnapRuleData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/snapshot_rule' @RequestParams
                if ($SnapRuleData) {
                    $SnapRuleList = @()
                    $SnapRules = if ($SnapRuleData -is [array]) { $SnapRuleData } else { @($SnapRuleData) }
                    foreach ($SR in $SnapRules) {
                        $SnapRuleList += [PSCustomObject]@{
                            Name           = $SR.name
                            Id             = $SR.id
                            Interval       = $SR.interval
                            TimeOfDay      = $SR.time_of_day
                            DaysOfWeek     = $SR.days_of_week
                            DesiredRetention = $SR.desired_retention
                        }
                    }
                    if ($ArrayConfig.Protection) {
                        $ArrayConfig.Protection | Add-Member -MemberType NoteProperty -Name 'SnapshotRules' -Value $SnapRuleList -Force
                    }
                }
            }

            # --- Network ---
            if ('Network' -in $SectionsToCollect) {
                Write-Verbose "[$PowerStoreTarget] Collecting network configuration..."
                $NetworkData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/ip_pool_address' @RequestParams
                $IPList = @()
                if ($NetworkData) {
                    $IPs = if ($NetworkData -is [array]) { $NetworkData } else { @($NetworkData) }
                    foreach ($IP in $IPs) {
                        $IPList += [PSCustomObject]@{
                            Address     = $IP.address
                            Id          = $IP.id
                            IPPortId    = $IP.ip_port_id
                            Purpose     = $IP.purposes
                            NetworkId   = $IP.network_id
                        }
                    }
                }

                $EthPortData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/eth_port' @RequestParams
                $EthPorts = @()
                if ($EthPortData) {
                    $Ports = if ($EthPortData -is [array]) { $EthPortData } else { @($EthPortData) }
                    foreach ($P in $Ports) {
                        $EthPorts += [PSCustomObject]@{
                            Name         = $P.name
                            Id           = $P.id
                            MacAddress   = $P.mac_address
                            IsLinkUp     = $P.is_link_up
                            CurrentSpeed = $P.current_speed
                            RequestedSpeed = $P.requested_speed
                            NodeId       = $P.node_id
                            PartnerPort  = $P.partner_id
                            MTU          = $P.mtu
                        }
                    }
                }

                $FCPortData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/fc_port' @RequestParams
                $FCPorts = @()
                if ($FCPortData) {
                    $FCs = if ($FCPortData -is [array]) { $FCPortData } else { @($FCPortData) }
                    foreach ($FC in $FCs) {
                        $FCPorts += [PSCustomObject]@{
                            Name         = $FC.name
                            Id           = $FC.id
                            WWN          = $FC.wwn
                            IsLinkUp     = $FC.is_link_up
                            CurrentSpeed = $FC.current_speed
                            NodeId       = $FC.node_id
                            PartnerPort  = $FC.partner_id
                        }
                    }
                }

                $ArrayConfig.Network = [PSCustomObject]@{
                    IPAddresses    = $IPList
                    EthernetPorts  = $EthPorts
                    FibreChannelPorts = $FCPorts
                }
            }

            # --- Hardware ---
            if ('Hardware' -in $SectionsToCollect) {
                Write-Verbose "[$PowerStoreTarget] Collecting hardware inventory..."

                # Nodes
                $NodeData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/node' @RequestParams
                $Nodes = @()
                if ($NodeData) {
                    $NodeEntries = if ($NodeData -is [array]) { $NodeData } else { @($NodeData) }
                    foreach ($N in $NodeEntries) {
                        $Nodes += [PSCustomObject]@{
                            Name         = $N.name
                            Id           = $N.id
                            Slot         = $N.slot
                            State        = $N.state
                            ApplianceId  = $N.appliance_id
                        }
                    }
                }

                # Drives
                $DriveData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/drive' @RequestParams
                $Drives = @()
                if ($DriveData) {
                    $DriveEntries = if ($DriveData -is [array]) { $DriveData } else { @($DriveData) }
                    foreach ($D in $DriveEntries) {
                        $Drives += [PSCustomObject]@{
                            Name         = $D.name
                            Id           = $D.id
                            SizeGB       = if ($D.size) { [math]::Round($D.size / 1GB, 2) } else { $null }
                            Type         = $D.type
                            SlotNumber   = $D.slot_number
                            FirmwareVersion = $D.firmware_version
                            SerialNumber = $D.serial_number
                            Model        = $D.model
                            Manufacturer = $D.manufacturer
                            State        = $D.state
                            ApplianceId  = $D.appliance_id
                        }
                    }
                }

                $ArrayConfig.Hardware = [PSCustomObject]@{
                    Nodes  = $Nodes
                    Drives = $Drives
                }
            }

            # --- File Systems ---
            if ('FileSystems' -in $SectionsToCollect) {
                Write-Verbose "[$PowerStoreTarget] Collecting file system information..."

                # NAS Servers
                $NASData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/nas_server' @RequestParams
                $NASServers = @()
                if ($NASData) {
                    $NASEntries = if ($NASData -is [array]) { $NASData } else { @($NASData) }
                    foreach ($NAS in $NASEntries) {
                        $NASServers += [PSCustomObject]@{
                            Name                = $NAS.name
                            Id                  = $NAS.id
                            Description         = $NAS.description
                            OperationalStatus   = $NAS.operational_status
                            ProductionIPv4      = $NAS.current_node_id
                            IsNFSv3Enabled      = $NAS.is_nfsv3_enabled
                            IsNFSv4Enabled      = $NAS.is_nfsv4_enabled
                            IsSMBEnabled        = $NAS.is_cifs_enabled
                            ProtectionPolicyId  = $NAS.protection_policy_id
                        }
                    }
                }

                # File Systems
                $FSData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/file_system' @RequestParams
                $FileSystemList = @()
                if ($FSData) {
                    $FSEntries = if ($FSData -is [array]) { $FSData } else { @($FSData) }
                    foreach ($FS in $FSEntries) {
                        $FileSystemList += [PSCustomObject]@{
                            Name              = $FS.name
                            Id                = $FS.id
                            Description       = $FS.description
                            SizeGB            = if ($FS.size_total) { [math]::Round($FS.size_total / 1GB, 2) } else { $null }
                            UsedGB            = if ($FS.size_used) { [math]::Round($FS.size_used / 1GB, 2) } else { $null }
                            FilesystemType    = $FS.filesystem_type
                            NASServerId       = $FS.nas_server_id
                            AccessPolicy      = $FS.access_policy
                            IsAsyncMTimeEnabled = $FS.is_async_MTime_enabled
                            ProtectionPolicyId = $FS.protection_policy_id
                        }
                    }
                }

                $ArrayConfig.FileSystems = [PSCustomObject]@{
                    NASServers  = $NASServers
                    FileSystems = $FileSystemList
                }
            }

            # --- Replication ---
            if ('Replication' -in $SectionsToCollect) {
                Write-Verbose "[$PowerStoreTarget] Collecting replication configuration..."

                # Remote Systems
                $RemoteData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/remote_system' @RequestParams
                $RemoteSystems = @()
                if ($RemoteData) {
                    $RemoteEntries = if ($RemoteData -is [array]) { $RemoteData } else { @($RemoteData) }
                    foreach ($RS in $RemoteEntries) {
                        $RemoteSystems += [PSCustomObject]@{
                            Name            = $RS.name
                            Id              = $RS.id
                            Description     = $RS.description
                            ManagementAddress = $RS.management_address
                            Type            = $RS.type
                            State           = $RS.state
                            DataConnectionState = $RS.data_connection_state
                            SerialNumber    = $RS.serial_number
                        }
                    }
                }

                # Replication Sessions
                $ReplSessionData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/replication_session' @RequestParams
                $ReplSessions = @()
                if ($ReplSessionData) {
                    $ReplEntries = if ($ReplSessionData -is [array]) { $ReplSessionData } else { @($ReplSessionData) }
                    foreach ($Repl in $ReplEntries) {
                        $ReplSessions += [PSCustomObject]@{
                            Id                 = $Repl.id
                            State              = $Repl.state
                            Role               = $Repl.role
                            ResourceType       = $Repl.resource_type
                            LocalResourceId    = $Repl.local_resource_id
                            RemoteResourceId   = $Repl.remote_resource_id
                            RemoteSystemId     = $Repl.remote_system_id
                            LastSyncTimestamp   = $Repl.last_sync_timestamp
                            EstimatedCompletion = $Repl.estimated_completion_timestamp
                            DataTransferState  = $Repl.data_transfer_state
                        }
                    }
                }

                # Replication Rules
                $ReplRuleData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/replication_rule' @RequestParams
                $ReplRules = @()
                if ($ReplRuleData) {
                    $RuleEntries = if ($ReplRuleData -is [array]) { $ReplRuleData } else { @($ReplRuleData) }
                    foreach ($Rule in $RuleEntries) {
                        $ReplRules += [PSCustomObject]@{
                            Name             = $Rule.name
                            Id               = $Rule.id
                            RPO              = $Rule.rpo
                            RemoteSystemId   = $Rule.remote_system_id
                            AlertThreshold   = $Rule.alert_threshold
                        }
                    }
                }

                $ArrayConfig.Replication = [PSCustomObject]@{
                    RemoteSystems = $RemoteSystems
                    Sessions      = $ReplSessions
                    Rules         = $ReplRules
                }
            }

            # --- Software ---
            if ('Software' -in $SectionsToCollect) {
                Write-Verbose "[$PowerStoreTarget] Collecting software information..."
                $SoftwareData = Invoke-PowerStoreRequest -Target $PowerStoreTarget -Endpoint '/software_installed' @RequestParams
                if ($SoftwareData) {
                    $SoftwareList = @()
                    $SwEntries = if ($SoftwareData -is [array]) { $SoftwareData } else { @($SoftwareData) }
                    foreach ($Sw in $SwEntries) {
                        $SoftwareList += [PSCustomObject]@{
                            Id                = $Sw.id
                            Version           = $Sw.release_version
                            BuildVersion      = $Sw.build_version
                            BuildId           = $Sw.build_id
                            IsClusterVersion  = $Sw.is_cluster_version
                            ReleaseTimestamp  = $Sw.release_timestamp
                        }
                    }
                    $ArrayConfig.Software = $SoftwareList
                }
            }

            Write-Verbose "[$PowerStoreTarget] Configuration collection complete."
            $ArrayConfig
        }
    }
}
