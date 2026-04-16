BeforeAll {
    $ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $PublicFunctions = Get-ChildItem -Path "$ProjectRoot/Src/Public/*.ps1" -ErrorAction SilentlyContinue
    $PrivateFunctions = Get-ChildItem -Path "$ProjectRoot/Src/Private/*.ps1" -ErrorAction SilentlyContinue
    foreach ($Function in @($PublicFunctions + $PrivateFunctions)) {
        . $Function.FullName
    }
}

Describe 'Get-PowerStoreConfig' {

    BeforeAll {
        $TestCredential = [PSCredential]::new('admin', (ConvertTo-SecureString 'Password123!' -AsPlainText -Force))
    }

    Context 'Parameter Validation' {
        It 'Should have mandatory Target parameter' {
            $Cmd = Get-Command -Name 'Get-PowerStoreConfig'
            $Cmd.Parameters['Target'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -BeTrue
        }

        It 'Should have mandatory Credential parameter' {
            $Cmd = Get-Command -Name 'Get-PowerStoreConfig'
            $Cmd.Parameters['Credential'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -BeTrue
        }

        It 'Should accept pipeline input for Target' {
            $Cmd = Get-Command -Name 'Get-PowerStoreConfig'
            $Cmd.Parameters['Target'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).ValueFromPipeline | Should -BeTrue
        }

        It 'Should have valid Section parameter values' {
            $Cmd = Get-Command -Name 'Get-PowerStoreConfig'
            $ValidateSet = $Cmd.Parameters['Section'].Attributes.Where({ $_ -is [System.Management.Automation.ValidateSetAttribute] })
            $ValidateSet.ValidValues | Should -Contain 'Cluster'
            $ValidateSet.ValidValues | Should -Contain 'Volumes'
            $ValidateSet.ValidValues | Should -Contain 'Hosts'
            $ValidateSet.ValidValues | Should -Contain 'Protection'
            $ValidateSet.ValidValues | Should -Contain 'Network'
            $ValidateSet.ValidValues | Should -Contain 'Hardware'
            $ValidateSet.ValidValues | Should -Contain 'FileSystems'
            $ValidateSet.ValidValues | Should -Contain 'Replication'
            $ValidateSet.ValidValues | Should -Contain 'Software'
        }

        It 'Should have Array, Hostname, and IPAddress aliases for Target' {
            $Cmd = Get-Command -Name 'Get-PowerStoreConfig'
            $Cmd.Parameters['Target'].Aliases | Should -Contain 'Array'
            $Cmd.Parameters['Target'].Aliases | Should -Contain 'Hostname'
            $Cmd.Parameters['Target'].Aliases | Should -Contain 'IPAddress'
        }
    }

    Context 'Output Structure' {
        BeforeAll {
            Mock Invoke-PowerStoreRequest {
                param($Target, $Endpoint)
                switch -Wildcard ($Endpoint) {
                    '/cluster' {
                        @([PSCustomObject]@{
                            name = 'PS-Array01'
                            id = 'cluster-1'
                            global_id = 'GID-001'
                            management_address = '10.0.0.50'
                            state = 'Configured'
                            compatibility_level = 15
                            system_time = '2026-04-13T12:00:00Z'
                            physical_capacity = 107374182400  # 100GB
                            physical_used = 53687091200       # 50GB
                            data_reduction_ratio = 2.5
                            ntp_server_addresses = @('ntp1.corp.local')
                            dns_server_addresses = @('10.0.0.2')
                        })
                    }
                    '/volume' {
                        @(
                            [PSCustomObject]@{ name = 'Vol01'; id = 'v1'; size = 107374182400; state = 'Ready'; type = 'Primary'; wwn = 'naa.001'; logical_used = 53687091200; is_replication_destination = $false },
                            [PSCustomObject]@{ name = 'Vol02'; id = 'v2'; size = 214748364800; state = 'Ready'; type = 'Primary'; wwn = 'naa.002'; logical_used = 0; is_replication_destination = $false }
                        )
                    }
                    '/host' { @() }
                    '/host_group' { @() }
                    '/protection_policy' { @() }
                    '/snapshot_rule' { @() }
                    '/ip_pool_address' { @() }
                    '/eth_port' { @() }
                    '/fc_port' { @() }
                    '/node' { @() }
                    '/drive' { @() }
                    '/nas_server' { @() }
                    '/file_system' { @() }
                    '/remote_system' { @() }
                    '/replication_session' { @() }
                    '/replication_rule' { @() }
                    '/software_installed' { @() }
                    '/appliance' { @() }
                    default { $null }
                }
            }

            $Result = Get-PowerStoreConfig -Target '10.0.0.50' -Credential $TestCredential
        }

        It 'Should return a PowerStoreConfig object' {
            $Result.PSTypeNames | Should -Contain 'PowerStoreConfig'
        }

        It 'Should populate ArrayName from cluster data' {
            $Result.ArrayName | Should -Be 'PS-Array01'
        }

        It 'Should populate Target' {
            $Result.Target | Should -Be '10.0.0.50'
        }

        It 'Should populate CollectedAt timestamp' {
            $Result.CollectedAt | Should -BeOfType [DateTime]
        }

        It 'Should populate cluster information' {
            $Result.Cluster.Name | Should -Be 'PS-Array01'
            $Result.Cluster.State | Should -Be 'Configured'
            $Result.Cluster.PhysicalCapacityGB | Should -Be 100
            $Result.Cluster.PhysicalUsedPercent | Should -Be 50
        }

        It 'Should populate volume information' {
            $Result.Volumes | Should -HaveCount 2
            $Result.Volumes[0].Name | Should -Be 'Vol01'
            $Result.Volumes[0].SizeGB | Should -Be 100
        }
    }

    Context 'Section Filtering' {
        BeforeAll {
            Mock Invoke-PowerStoreRequest {
                param($Target, $Endpoint)
                switch -Wildcard ($Endpoint) {
                    '/cluster' {
                        @([PSCustomObject]@{
                            name = 'PS-Filtered'
                            id = 'c1'
                            management_address = '10.0.0.50'
                            state = 'Configured'
                        })
                    }
                    default { @() }
                }
            }
        }

        It 'Should only collect specified sections' {
            $Result = Get-PowerStoreConfig -Target '10.0.0.50' -Credential $TestCredential -Section 'Cluster'
            $Result.Cluster | Should -Not -BeNullOrEmpty
            $Result.Volumes | Should -BeNullOrEmpty
            $Result.Hardware | Should -BeNullOrEmpty
        }
    }
}
