BeforeAll {
    $ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $PublicFunctions = Get-ChildItem -Path "$ProjectRoot/Src/Public/*.ps1" -ErrorAction SilentlyContinue
    $PrivateFunctions = Get-ChildItem -Path "$ProjectRoot/Src/Private/*.ps1" -ErrorAction SilentlyContinue
    foreach ($Function in @($PublicFunctions + $PrivateFunctions)) {
        . $Function.FullName
    }
}

Describe 'Compare-PowerStoreConfig' {

    BeforeAll {
        $ReferenceConfig = [PSCustomObject]@{
            PSTypeName   = 'PowerStoreConfig'
            ArrayName    = 'PS-Baseline'
            Target       = '10.0.0.50'
            CollectedAt  = (Get-Date).ToUniversalTime()
            Cluster      = [PSCustomObject]@{
                Name = 'PS-Baseline'; State = 'Configured'; CompatibilityLevel = 15; DataReductionRatio = 2.5; PhysicalUsedPercent = 45
            }
            Volumes      = @(
                [PSCustomObject]@{ Name = 'Vol01'; SizeGB = 100; State = 'Ready'; Type = 'Primary' },
                [PSCustomObject]@{ Name = 'Vol02'; SizeGB = 200; State = 'Ready'; Type = 'Primary' }
            )
            Hosts        = @(
                [PSCustomObject]@{ Name = 'ESXi-01'; OsType = 'ESXi' },
                [PSCustomObject]@{ Name = 'ESXi-02'; OsType = 'ESXi' }
            )
            Protection   = [PSCustomObject]@{
                Policies = @(
                    [PSCustomObject]@{ Name = 'Gold'; Type = 'Protection' },
                    [PSCustomObject]@{ Name = 'Silver'; Type = 'Protection' }
                )
            }
            Hardware     = [PSCustomObject]@{
                Nodes = @(
                    [PSCustomObject]@{ Name = 'Node-A'; State = 'Configured' },
                    [PSCustomObject]@{ Name = 'Node-B'; State = 'Configured' }
                )
                Drives = @(
                    [PSCustomObject]@{ Name = 'Drive-0'; FirmwareVersion = '2.1.0'; SizeGB = 3840; State = 'Healthy' },
                    [PSCustomObject]@{ Name = 'Drive-1'; FirmwareVersion = '2.1.0'; SizeGB = 3840; State = 'Healthy' }
                )
            }
            Replication  = [PSCustomObject]@{
                RemoteSystems = @(
                    [PSCustomObject]@{ Name = 'PS-DR'; ManagementAddress = '10.0.1.50'; State = 'OK' }
                )
                Sessions = @(
                    [PSCustomObject]@{ Id = 's1'; State = 'Synchronized'; Role = 'Source' }
                )
                Rules = @(
                    [PSCustomObject]@{ Name = 'RPO-15min'; RPO = 'Fifteen_Minutes' }
                )
            }
            Software     = @(
                [PSCustomObject]@{ Version = '4.0.0.0'; BuildVersion = '2345'; IsClusterVersion = $true }
            )
            Appliances   = $null
            HostGroups   = $null
            Network      = $null
            FileSystems  = $null
        }

        # Difference config with drift
        $DifferenceConfig = [PSCustomObject]@{
            PSTypeName   = 'PowerStoreConfig'
            ArrayName    = 'PS-Target01'
            Target       = '10.0.0.51'
            CollectedAt  = (Get-Date).ToUniversalTime()
            Cluster      = [PSCustomObject]@{
                Name = 'PS-Target01'; State = 'Configured'; CompatibilityLevel = 14; DataReductionRatio = 1.8; PhysicalUsedPercent = 72
            }
            Volumes      = @(
                [PSCustomObject]@{ Name = 'Vol01'; SizeGB = 100; State = 'Ready'; Type = 'Primary' },
                [PSCustomObject]@{ Name = 'Vol03'; SizeGB = 500; State = 'Ready'; Type = 'Primary' }  # Different volume
            )
            Hosts        = @(
                [PSCustomObject]@{ Name = 'ESXi-01'; OsType = 'ESXi' }  # One less host
            )
            Protection   = [PSCustomObject]@{
                Policies = @(
                    [PSCustomObject]@{ Name = 'Gold'; Type = 'Protection' }  # Missing Silver
                )
            }
            Hardware     = [PSCustomObject]@{
                Nodes = @(
                    [PSCustomObject]@{ Name = 'Node-A'; State = 'Configured' },
                    [PSCustomObject]@{ Name = 'Node-B'; State = 'Configured' }
                )
                Drives = @(
                    [PSCustomObject]@{ Name = 'Drive-0'; FirmwareVersion = '2.0.0'; SizeGB = 3840; State = 'Healthy' },  # Older FW
                    [PSCustomObject]@{ Name = 'Drive-1'; FirmwareVersion = '2.0.0'; SizeGB = 3840; State = 'Healthy' }
                )
            }
            Replication  = [PSCustomObject]@{
                RemoteSystems = @(
                    [PSCustomObject]@{ Name = 'PS-DR'; ManagementAddress = '10.0.1.50'; State = 'OK' }
                )
                Sessions = @(
                    [PSCustomObject]@{ Id = 's1'; State = 'Synchronized'; Role = 'Source' }
                )
                Rules = @(
                    [PSCustomObject]@{ Name = 'RPO-15min'; RPO = 'Thirty_Minutes' }  # Different RPO
                )
            }
            Software     = @(
                [PSCustomObject]@{ Version = '3.5.0.0'; BuildVersion = '1234'; IsClusterVersion = $true }  # Older version
            )
            Appliances   = $null
            HostGroups   = $null
            Network      = $null
            FileSystems  = $null
        }
    }

    Context 'Cluster Drift' {
        It 'Should detect compatibility level drift' {
            $Drift = Compare-PowerStoreConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Cluster'
            $CLDrift = $Drift | Where-Object { $_.Property -eq 'CompatibilityLevel' }
            $CLDrift | Should -Not -BeNullOrEmpty
            $CLDrift.ReferenceValue | Should -Be 15
            $CLDrift.DifferenceValue | Should -Be 14
        }

        It 'Should detect data reduction ratio drift' {
            $Drift = Compare-PowerStoreConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Cluster'
            $DRDrift = $Drift | Where-Object { $_.Property -eq 'DataReductionRatio' }
            $DRDrift | Should -Not -BeNullOrEmpty
        }

        It 'Should detect capacity utilization drift over 5%' {
            $Drift = Compare-PowerStoreConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Cluster'
            $CapDrift = $Drift | Where-Object { $_.Property -eq 'PhysicalUsedPercent' }
            $CapDrift | Should -Not -BeNullOrEmpty
        }
    }

    Context 'Volume Drift' {
        It 'Should detect missing and extra volumes' {
            $Drift = Compare-PowerStoreConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Volumes'
            $MissingVol = $Drift | Where-Object { $_.Property -eq 'Vol02' }
            $MissingVol | Should -Not -BeNullOrEmpty
            $MissingVol.DifferenceValue | Should -Be '(not present)'

            $ExtraVol = $Drift | Where-Object { $_.Property -eq 'Vol03' }
            $ExtraVol | Should -Not -BeNullOrEmpty
            $ExtraVol.ReferenceValue | Should -Be '(not present)'
        }
    }

    Context 'Protection Drift' {
        It 'Should detect missing protection policy' {
            $Drift = Compare-PowerStoreConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Protection'
            $MissingPol = $Drift | Where-Object { $_.Property -eq 'Silver' }
            $MissingPol | Should -Not -BeNullOrEmpty
            $MissingPol.DifferenceValue | Should -Be '(not present)'
        }
    }

    Context 'Hardware Drift' {
        It 'Should detect drive firmware version drift' {
            $Drift = Compare-PowerStoreConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Hardware'
            $FwDrift = $Drift | Where-Object { $_.Property -eq 'DriveFirmwareVersions' }
            $FwDrift | Should -Not -BeNullOrEmpty
        }
    }

    Context 'Replication Drift' {
        It 'Should detect RPO rule drift' {
            $Drift = Compare-PowerStoreConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Replication'
            $RPODrift = $Drift | Where-Object { $_.Property -eq 'RPO-15min.RPO' }
            $RPODrift | Should -Not -BeNullOrEmpty
            $RPODrift.ReferenceValue | Should -Be 'Fifteen_Minutes'
            $RPODrift.DifferenceValue | Should -Be 'Thirty_Minutes'
        }
    }

    Context 'Software Drift' {
        It 'Should detect software version drift' {
            $Drift = Compare-PowerStoreConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Software'
            $VerDrift = $Drift | Where-Object { $_.Property -eq 'ClusterVersion' }
            $VerDrift | Should -Not -BeNullOrEmpty
            $VerDrift.ReferenceValue | Should -Be '4.0.0.0'
            $VerDrift.DifferenceValue | Should -Be '3.5.0.0'
        }
    }

    Context 'Output Structure' {
        It 'Should return PowerStoreDriftResult objects' {
            $Drift = Compare-PowerStoreConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Cluster'
            $Drift[0].PSTypeNames | Should -Contain 'PowerStoreDriftResult'
        }

        It 'Should include all expected properties' {
            $Drift = Compare-PowerStoreConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Cluster'
            $Drift[0].PSObject.Properties.Name | Should -Contain 'Section'
            $Drift[0].PSObject.Properties.Name | Should -Contain 'Property'
            $Drift[0].PSObject.Properties.Name | Should -Contain 'ReferenceArray'
            $Drift[0].PSObject.Properties.Name | Should -Contain 'DifferenceArray'
            $Drift[0].PSObject.Properties.Name | Should -Contain 'Drift'
        }
    }

    Context 'Full Comparison' {
        It 'Should compare all sections when none specified' {
            $Drift = Compare-PowerStoreConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig
            $Sections = $Drift | Select-Object -ExpandProperty Section -Unique
            $Sections.Count | Should -BeGreaterThan 2
        }
    }
}
