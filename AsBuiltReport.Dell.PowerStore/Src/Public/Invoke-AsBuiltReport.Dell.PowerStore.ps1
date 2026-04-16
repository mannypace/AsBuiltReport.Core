function Invoke-AsBuiltReport.Dell.PowerStore {
    <#
    .SYNOPSIS
        Generates a Dell PowerStore As Built Report using PScribo.
    .DESCRIPTION
        Collects Dell PowerStore storage array configuration via the REST API and renders
        a formatted report in Word/HTML/Text using PScribo. Covers cluster, appliances,
        volumes, hosts, protection policies, replication, network, hardware, file systems,
        and software versions.

        When multiple targets are provided, automatically generates a drift analysis section.
    .PARAMETER Target
        One or more PowerStore management IP addresses or hostnames.
    .PARAMETER Credential
        PSCredential object for PowerStore authentication.
    .PARAMETER UseInteractiveAuth
        Not supported for PowerStore. Included for interface compatibility.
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
    foreach ($PSTarget in $Target) {
        Write-PScriboMessage -Plugin "Module" -Message "Collecting configuration from PowerStore '$PSTarget'..."
        try {
            $Config = Get-PowerStoreConfig -Target $PSTarget -Credential $Credential -SkipCertificateCheck
            $AllConfigs += $Config
        } catch {
            Write-PScriboMessage -Plugin "Module" -IsWarning "Failed to connect to PowerStore '$PSTarget': $($_.Exception.Message)"
        }
    }

    if ($AllConfigs.Count -eq 0) {
        Paragraph "No PowerStore arrays could be reached. Please verify connectivity and credentials." -Bold
        return
    }

    $InfoLevel = if ($Global:ReportConfig.InfoLevel) { $Global:ReportConfig.InfoLevel } else { $null }

    foreach ($ArrayConfig in $AllConfigs) {
        $ArrayName = $ArrayConfig.ArrayName
        if (-not $ArrayName) { $ArrayName = $ArrayConfig.Target }

        Section -Style Heading1 "$ArrayName" {
            Paragraph "Configuration report for Dell PowerStore array '$ArrayName' collected from $($ArrayConfig.Target) on $($ArrayConfig.CollectedAt.ToString('yyyy-MM-dd HH:mm:ss')) UTC."
            BlankLine

            #region Cluster
            if ($ArrayConfig.Cluster) {
                $ShowCluster = $true
                if ($InfoLevel -and $null -ne $InfoLevel.Cluster -and $InfoLevel.Cluster -eq 0) { $ShowCluster = $false }

                if ($ShowCluster) {
                    Section -Style Heading2 'Cluster' {
                        $ClusterData = [ordered]@{
                            'Cluster Name'          = $ArrayConfig.Cluster.Name
                            'Management Address'    = $ArrayConfig.Cluster.ManagementAddress
                            'State'                 = $ArrayConfig.Cluster.State
                            'Compatibility Level'   = $ArrayConfig.Cluster.CompatibilityLevel
                            'Physical Capacity (GB)' = $ArrayConfig.Cluster.PhysicalCapacityGB
                            'Physical Used (GB)'    = $ArrayConfig.Cluster.PhysicalUsedGB
                            'Used %'                = if ($ArrayConfig.Cluster.PhysicalUsedPercent) { "$($ArrayConfig.Cluster.PhysicalUsedPercent)%" } else { $null }
                            'Data Reduction Ratio'  = $ArrayConfig.Cluster.DataReductionRatio
                            'NTP Servers'           = ($ArrayConfig.Cluster.NTPServers -join ', ')
                            'DNS Servers'           = ($ArrayConfig.Cluster.DNSServers -join ', ')
                        }
                        $ClusterData | Table -Name "$ArrayName - Cluster" -List -ColumnWidths 40, 60

                        if ($Global:Healthcheck -and $ArrayConfig.Cluster.PhysicalUsedPercent -gt 85) {
                            Paragraph "Cluster capacity utilization is $($ArrayConfig.Cluster.PhysicalUsedPercent)% — above 85% threshold." -Bold -Color 'CC0000'
                        }
                    }
                }
            }
            #endregion Cluster

            #region Appliances
            if ($ArrayConfig.Appliances) {
                $ShowAppliances = $true
                if ($InfoLevel -and $null -ne $InfoLevel.Appliances -and $InfoLevel.Appliances -eq 0) { $ShowAppliances = $false }

                if ($ShowAppliances) {
                    Section -Style Heading2 'Appliances' {
                        $AppTable = foreach ($App in $ArrayConfig.Appliances) {
                            [PSCustomObject]@{
                                'Name'          = $App.Name
                                'Model'         = $App.Model
                                'Service Tag'   = $App.ServiceTag
                                'Node Count'    = $App.NodeCount
                                'Express Service Code' = $App.ExpressServiceCode
                            }
                        }
                        $AppTable | Table -Name "$ArrayName - Appliances" -ColumnWidths 20, 20, 20, 15, 25
                    }
                }
            }
            #endregion Appliances

            #region Volumes
            if ($ArrayConfig.Volumes) {
                $ShowVolumes = $true
                if ($InfoLevel -and $null -ne $InfoLevel.Volumes -and $InfoLevel.Volumes -eq 0) { $ShowVolumes = $false }

                if ($ShowVolumes) {
                    Section -Style Heading2 'Volumes' {
                        Paragraph "Total volumes: $(@($ArrayConfig.Volumes).Count)"
                        BlankLine

                        $VolTable = foreach ($Vol in $ArrayConfig.Volumes) {
                            [PSCustomObject]@{
                                'Name'       = $Vol.Name
                                'Size (GB)'  = $Vol.SizeGB
                                'Used (GB)'  = $Vol.LogicalUsedGB
                                'State'      = $Vol.State
                                'Type'       = $Vol.Type
                                'Repl Dest'  = $Vol.IsReplicationDest
                            }
                        }
                        $VolTable | Sort-Object Name | Table -Name "$ArrayName - Volumes" -ColumnWidths 25, 14, 14, 14, 14, 19
                    }
                }
            }
            #endregion Volumes

            #region Hosts
            if ($ArrayConfig.Hosts) {
                $ShowHosts = $true
                if ($InfoLevel -and $null -ne $InfoLevel.Hosts -and $InfoLevel.Hosts -eq 0) { $ShowHosts = $false }

                if ($ShowHosts) {
                    Section -Style Heading2 'Hosts' {
                        $HostTable = foreach ($H in $ArrayConfig.Hosts) {
                            [PSCustomObject]@{
                                'Name'       = $H.Name
                                'OS Type'    = $H.OsType
                                'Host Group' = $H.HostGroupId
                                'Description' = $H.Description
                            }
                        }
                        $HostTable | Sort-Object Name | Table -Name "$ArrayName - Hosts" -ColumnWidths 30, 20, 25, 25

                        if ($ArrayConfig.HostGroups -and $ArrayConfig.HostGroups.Count -gt 0) {
                            Section -Style Heading3 'Host Groups' {
                                $HGTable = foreach ($HG in $ArrayConfig.HostGroups) {
                                    [PSCustomObject]@{
                                        'Name'        = $HG.Name
                                        'Description' = $HG.Description
                                        'Host Count'  = if ($HG.HostIds) { @($HG.HostIds).Count } else { 0 }
                                    }
                                }
                                $HGTable | Table -Name "$ArrayName - Host Groups" -ColumnWidths 35, 40, 25
                            }
                        }
                    }
                }
            }
            #endregion Hosts

            #region Protection
            if ($ArrayConfig.Protection) {
                $ShowProtection = $true
                if ($InfoLevel -and $null -ne $InfoLevel.Protection -and $InfoLevel.Protection -eq 0) { $ShowProtection = $false }

                if ($ShowProtection) {
                    Section -Style Heading2 'Protection' {
                        if ($ArrayConfig.Protection.Policies -and $ArrayConfig.Protection.Policies.Count -gt 0) {
                            Section -Style Heading3 'Protection Policies' {
                                $PolTable = foreach ($Pol in $ArrayConfig.Protection.Policies) {
                                    [PSCustomObject]@{
                                        'Name'        = $Pol.Name
                                        'Type'        = $Pol.Type
                                        'Description' = $Pol.Description
                                    }
                                }
                                $PolTable | Table -Name "$ArrayName - Protection Policies" -ColumnWidths 35, 25, 40
                            }
                        }

                        if ($ArrayConfig.Protection.SnapshotRules -and $ArrayConfig.Protection.SnapshotRules.Count -gt 0) {
                            Section -Style Heading3 'Snapshot Rules' {
                                $SnapTable = foreach ($SR in $ArrayConfig.Protection.SnapshotRules) {
                                    [PSCustomObject]@{
                                        'Name'       = $SR.Name
                                        'Interval'   = $SR.Interval
                                        'Time of Day' = $SR.TimeOfDay
                                        'Days'       = ($SR.DaysOfWeek -join ', ')
                                        'Retention'  = $SR.DesiredRetention
                                    }
                                }
                                $SnapTable | Table -Name "$ArrayName - Snapshot Rules" -ColumnWidths 25, 15, 15, 25, 20
                            }
                        }
                    }
                }
            }
            #endregion Protection

            #region Network
            if ($ArrayConfig.Network) {
                $ShowNetwork = $true
                if ($InfoLevel -and $null -ne $InfoLevel.Network -and $InfoLevel.Network -eq 0) { $ShowNetwork = $false }

                if ($ShowNetwork) {
                    Section -Style Heading2 'Network' {
                        if ($ArrayConfig.Network.EthernetPorts -and $ArrayConfig.Network.EthernetPorts.Count -gt 0) {
                            Section -Style Heading3 'Ethernet Ports' {
                                $EthTable = foreach ($P in $ArrayConfig.Network.EthernetPorts) {
                                    [PSCustomObject]@{
                                        'Name'      = $P.Name
                                        'MAC'       = $P.MacAddress
                                        'Link Up'   = $P.IsLinkUp
                                        'Speed'     = $P.CurrentSpeed
                                        'MTU'       = $P.MTU
                                    }
                                }
                                $EthTable | Table -Name "$ArrayName - Ethernet Ports" -ColumnWidths 20, 25, 15, 20, 20
                            }
                        }

                        if ($ArrayConfig.Network.FibreChannelPorts -and $ArrayConfig.Network.FibreChannelPorts.Count -gt 0) {
                            Section -Style Heading3 'Fibre Channel Ports' {
                                $FCTable = foreach ($FC in $ArrayConfig.Network.FibreChannelPorts) {
                                    [PSCustomObject]@{
                                        'Name'    = $FC.Name
                                        'WWN'     = $FC.WWN
                                        'Link Up' = $FC.IsLinkUp
                                        'Speed'   = $FC.CurrentSpeed
                                    }
                                }
                                $FCTable | Table -Name "$ArrayName - FC Ports" -ColumnWidths 25, 35, 15, 25
                            }
                        }

                        if ($ArrayConfig.Network.IPAddresses -and $ArrayConfig.Network.IPAddresses.Count -gt 0) {
                            Section -Style Heading3 'IP Addresses' {
                                $IPTable = foreach ($IP in $ArrayConfig.Network.IPAddresses) {
                                    [PSCustomObject]@{
                                        'Address' = $IP.Address
                                        'Purpose' = ($IP.Purpose -join ', ')
                                    }
                                }
                                $IPTable | Table -Name "$ArrayName - IP Addresses" -ColumnWidths 40, 60
                            }
                        }
                    }
                }
            }
            #endregion Network

            #region Hardware
            if ($ArrayConfig.Hardware) {
                $ShowHardware = $true
                if ($InfoLevel -and $null -ne $InfoLevel.Hardware -and $InfoLevel.Hardware -eq 0) { $ShowHardware = $false }

                if ($ShowHardware) {
                    Section -Style Heading2 'Hardware' {
                        if ($ArrayConfig.Hardware.Nodes -and $ArrayConfig.Hardware.Nodes.Count -gt 0) {
                            Section -Style Heading3 'Nodes' {
                                $NodeTable = foreach ($N in $ArrayConfig.Hardware.Nodes) {
                                    [PSCustomObject]@{
                                        'Name'  = $N.Name
                                        'Slot'  = $N.Slot
                                        'State' = $N.State
                                    }
                                }
                                $NodeTable | Table -Name "$ArrayName - Nodes" -ColumnWidths 40, 30, 30

                                if ($Global:Healthcheck) {
                                    foreach ($N in $ArrayConfig.Hardware.Nodes) {
                                        if ($N.State -and $N.State -ne 'Configured') {
                                            Paragraph "Node '$($N.Name)' state is '$($N.State)'." -Bold -Color 'CC0000'
                                        }
                                    }
                                }
                            }
                        }

                        if ($ArrayConfig.Hardware.Drives -and $ArrayConfig.Hardware.Drives.Count -gt 0) {
                            Section -Style Heading3 'Drives' {
                                Paragraph "Total drives: $(@($ArrayConfig.Hardware.Drives).Count)"
                                BlankLine
                                $DriveTable = foreach ($D in $ArrayConfig.Hardware.Drives) {
                                    [PSCustomObject]@{
                                        'Name'      = $D.Name
                                        'Model'     = $D.Model
                                        'Size (GB)' = $D.SizeGB
                                        'Type'      = $D.Type
                                        'Firmware'  = $D.FirmwareVersion
                                        'State'     = $D.State
                                    }
                                }
                                $DriveTable | Table -Name "$ArrayName - Drives" -ColumnWidths 18, 20, 14, 14, 18, 16

                                if ($Global:Healthcheck) {
                                    foreach ($D in $ArrayConfig.Hardware.Drives) {
                                        if ($D.State -and $D.State -ne 'Healthy') {
                                            Paragraph "Drive '$($D.Name)' state is '$($D.State)'." -Bold -Color 'CC0000'
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            #endregion Hardware

            #region File Systems
            if ($ArrayConfig.FileSystems) {
                $ShowFS = $true
                if ($InfoLevel -and $null -ne $InfoLevel.FileSystems -and $InfoLevel.FileSystems -eq 0) { $ShowFS = $false }

                if ($ShowFS) {
                    Section -Style Heading2 'File Systems' {
                        if ($ArrayConfig.FileSystems.NASServers -and $ArrayConfig.FileSystems.NASServers.Count -gt 0) {
                            Section -Style Heading3 'NAS Servers' {
                                $NASTable = foreach ($NAS in $ArrayConfig.FileSystems.NASServers) {
                                    [PSCustomObject]@{
                                        'Name'   = $NAS.Name
                                        'Status' = $NAS.OperationalStatus
                                        'NFSv3'  = $NAS.IsNFSv3Enabled
                                        'NFSv4'  = $NAS.IsNFSv4Enabled
                                        'SMB'    = $NAS.IsSMBEnabled
                                    }
                                }
                                $NASTable | Table -Name "$ArrayName - NAS Servers" -ColumnWidths 25, 20, 15, 15, 25
                            }
                        }

                        if ($ArrayConfig.FileSystems.FileSystems -and $ArrayConfig.FileSystems.FileSystems.Count -gt 0) {
                            Section -Style Heading3 'File Systems' {
                                $FSTable = foreach ($FS in $ArrayConfig.FileSystems.FileSystems) {
                                    [PSCustomObject]@{
                                        'Name'       = $FS.Name
                                        'Size (GB)'  = $FS.SizeGB
                                        'Used (GB)'  = $FS.UsedGB
                                        'Type'       = $FS.FilesystemType
                                        'Access'     = $FS.AccessPolicy
                                    }
                                }
                                $FSTable | Table -Name "$ArrayName - File Systems" -ColumnWidths 25, 15, 15, 20, 25
                            }
                        }
                    }
                }
            }
            #endregion File Systems

            #region Replication
            if ($ArrayConfig.Replication) {
                $ShowReplication = $true
                if ($InfoLevel -and $null -ne $InfoLevel.Replication -and $InfoLevel.Replication -eq 0) { $ShowReplication = $false }

                if ($ShowReplication) {
                    Section -Style Heading2 'Replication' {
                        if ($ArrayConfig.Replication.RemoteSystems -and $ArrayConfig.Replication.RemoteSystems.Count -gt 0) {
                            Section -Style Heading3 'Remote Systems' {
                                $RSTable = foreach ($RS in $ArrayConfig.Replication.RemoteSystems) {
                                    [PSCustomObject]@{
                                        'Name'       = $RS.Name
                                        'Address'    = $RS.ManagementAddress
                                        'Type'       = $RS.Type
                                        'State'      = $RS.State
                                        'Data State' = $RS.DataConnectionState
                                    }
                                }
                                $RSTable | Table -Name "$ArrayName - Remote Systems" -ColumnWidths 20, 25, 15, 20, 20

                                if ($Global:Healthcheck) {
                                    foreach ($RS in $ArrayConfig.Replication.RemoteSystems) {
                                        if ($RS.State -and $RS.State -ne 'OK') {
                                            Paragraph "Remote system '$($RS.Name)' state is '$($RS.State)'." -Bold -Color 'CC0000'
                                        }
                                    }
                                }
                            }
                        }

                        if ($ArrayConfig.Replication.Sessions -and $ArrayConfig.Replication.Sessions.Count -gt 0) {
                            Section -Style Heading3 'Replication Sessions' {
                                $SessTable = foreach ($S in $ArrayConfig.Replication.Sessions) {
                                    [PSCustomObject]@{
                                        'State'           = $S.State
                                        'Role'            = $S.Role
                                        'Resource Type'   = $S.ResourceType
                                        'Data Transfer'   = $S.DataTransferState
                                        'Last Sync'       = $S.LastSyncTimestamp
                                    }
                                }
                                $SessTable | Table -Name "$ArrayName - Replication Sessions" -ColumnWidths 20, 15, 20, 20, 25
                            }
                        }

                        if ($ArrayConfig.Replication.Rules -and $ArrayConfig.Replication.Rules.Count -gt 0) {
                            Section -Style Heading3 'Replication Rules' {
                                $RuleTable = foreach ($R in $ArrayConfig.Replication.Rules) {
                                    [PSCustomObject]@{
                                        'Name'            = $R.Name
                                        'RPO'             = $R.RPO
                                        'Alert Threshold' = $R.AlertThreshold
                                    }
                                }
                                $RuleTable | Table -Name "$ArrayName - Replication Rules" -ColumnWidths 40, 30, 30
                            }
                        }
                    }
                }
            }
            #endregion Replication

            #region Software
            if ($ArrayConfig.Software) {
                $ShowSoftware = $true
                if ($InfoLevel -and $null -ne $InfoLevel.Software -and $InfoLevel.Software -eq 0) { $ShowSoftware = $false }

                if ($ShowSoftware) {
                    Section -Style Heading2 'Software' {
                        $SwTable = foreach ($Sw in $ArrayConfig.Software) {
                            [PSCustomObject]@{
                                'Version'         = $Sw.Version
                                'Build Version'   = $Sw.BuildVersion
                                'Cluster Version' = $Sw.IsClusterVersion
                                'Release Date'    = $Sw.ReleaseTimestamp
                            }
                        }
                        $SwTable | Table -Name "$ArrayName - Software" -ColumnWidths 25, 30, 20, 25
                    }
                }
            }
            #endregion Software
        }
    }

    #region Drift Comparison
    if ($AllConfigs.Count -gt 1) {
        Section -Style Heading1 'Configuration Drift Analysis' {
            Paragraph "Comparison of all arrays against '$($AllConfigs[0].ArrayName)' as the baseline reference."
            BlankLine

            $BaselineConfig = $AllConfigs[0]

            for ($i = 1; $i -lt $AllConfigs.Count; $i++) {
                $CompareConfig = $AllConfigs[$i]
                $CompareName = $CompareConfig.ArrayName
                if (-not $CompareName) { $CompareName = $CompareConfig.Target }

                $DriftResults = Compare-PowerStoreConfig -ReferenceConfig $BaselineConfig -DifferenceConfig $CompareConfig

                Section -Style Heading2 "Drift: $($BaselineConfig.ArrayName) vs $CompareName" {
                    if ($DriftResults -and $DriftResults.Count -gt 0) {
                        Paragraph "$($DriftResults.Count) configuration difference(s) detected." -Bold

                        $GroupedDrift = $DriftResults | Group-Object -Property Section

                        foreach ($Group in $GroupedDrift) {
                            Section -Style Heading3 "$($Group.Name) ($($Group.Count) difference(s))" {
                                $DriftTable = foreach ($Item in $Group.Group) {
                                    [PSCustomObject]@{
                                        'Property'       = $Item.Property
                                        'Baseline Value' = "$($Item.ReferenceValue)"
                                        'Current Value'  = "$($Item.DifferenceValue)"
                                    }
                                }
                                $DriftTable | Table -Name "Drift - $($Group.Name)" -ColumnWidths 40, 30, 30
                            }
                        }
                    } else {
                        Paragraph 'No configuration drift detected. Arrays are identical.' -Bold -Color '009900'
                    }
                }
            }
        }
    }
    #endregion Drift Comparison
}
