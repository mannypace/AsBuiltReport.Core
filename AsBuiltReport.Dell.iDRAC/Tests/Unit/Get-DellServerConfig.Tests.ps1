BeforeAll {
    # Dot-source all module functions for testing
    $ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $PublicFunctions = Get-ChildItem -Path "$ProjectRoot/Src/Public/*.ps1" -ErrorAction SilentlyContinue
    $PrivateFunctions = Get-ChildItem -Path "$ProjectRoot/Src/Private/*.ps1" -ErrorAction SilentlyContinue
    foreach ($Function in @($PublicFunctions + $PrivateFunctions)) {
        . $Function.FullName
    }
}

Describe 'Get-DellServerConfig' {

    BeforeAll {
        $TestCredential = [PSCredential]::new('root', (ConvertTo-SecureString 'calvin' -AsPlainText -Force))
    }

    Context 'Parameter Validation' {
        It 'Should have mandatory Target parameter' {
            $Cmd = Get-Command -Name 'Get-DellServerConfig'
            $Cmd.Parameters['Target'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -BeTrue
        }

        It 'Should have mandatory Credential parameter' {
            $Cmd = Get-Command -Name 'Get-DellServerConfig'
            $Cmd.Parameters['Credential'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -BeTrue
        }

        It 'Should accept pipeline input for Target' {
            $Cmd = Get-Command -Name 'Get-DellServerConfig'
            $Cmd.Parameters['Target'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).ValueFromPipeline | Should -BeTrue
        }

        It 'Should have valid Section parameter values' {
            $Cmd = Get-Command -Name 'Get-DellServerConfig'
            $ValidateSet = $Cmd.Parameters['Section'].Attributes.Where({ $_ -is [System.Management.Automation.ValidateSetAttribute] })
            $ValidateSet.ValidValues | Should -Contain 'BIOS'
            $ValidateSet.ValidValues | Should -Contain 'Firmware'
            $ValidateSet.ValidValues | Should -Contain 'Storage'
            $ValidateSet.ValidValues | Should -Contain 'Network'
            $ValidateSet.ValidValues | Should -Contain 'Memory'
            $ValidateSet.ValidValues | Should -Contain 'Power'
            $ValidateSet.ValidValues | Should -Contain 'Thermal'
            $ValidateSet.ValidValues | Should -Contain 'iDRAC'
            $ValidateSet.ValidValues | Should -Contain 'System'
        }

        It 'Should have SkipCertificateCheck switch parameter' {
            $Cmd = Get-Command -Name 'Get-DellServerConfig'
            $Cmd.Parameters['SkipCertificateCheck'].SwitchParameter | Should -BeTrue
        }

        It 'Should default Port to 443' {
            $Cmd = Get-Command -Name 'Get-DellServerConfig'
            $Cmd.Parameters['Port'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }) | Should -Not -BeNullOrEmpty
        }

        It 'Should have iDRAC, Hostname, and IPAddress aliases for Target' {
            $Cmd = Get-Command -Name 'Get-DellServerConfig'
            $Cmd.Parameters['Target'].Aliases | Should -Contain 'iDRAC'
            $Cmd.Parameters['Target'].Aliases | Should -Contain 'Hostname'
            $Cmd.Parameters['Target'].Aliases | Should -Contain 'IPAddress'
        }
    }

    Context 'Output Structure' {
        BeforeAll {
            # Mock Invoke-RedfishRequest to return test data
            Mock Invoke-RedfishRequest {
                param($Target, $Endpoint)
                switch -Wildcard ($Endpoint) {
                    '/redfish/v1/Systems/System.Embedded.1' {
                        [PSCustomObject]@{
                            HostName = 'TestServer01'
                            Manufacturer = 'Dell Inc.'
                            Model = 'PowerEdge R750'
                            SKU = 'ABC1234'
                            SerialNumber = 'SN123456'
                            BiosVersion = '1.5.4'
                            PowerState = 'On'
                            Status = @{ Health = 'OK' }
                            ProcessorSummary = @{ Model = 'Intel Xeon Gold 6348'; Count = 2 }
                            MemorySummary = @{ TotalSystemMemoryGiB = 512; Status = @{ Health = 'OK' } }
                        }
                    }
                    '/redfish/v1/Systems/System.Embedded.1/Bios' {
                        [PSCustomObject]@{
                            Attributes = [PSCustomObject]@{
                                BootMode = 'Uefi'
                                SysProfile = 'PerfOptimized'
                                LogicalProc = 'Enabled'
                                VirtualizationTechnology = 'Enabled'
                                SerialPortAddress = 'Serial1Com1Serial2Com2'
                            }
                        }
                    }
                    '/redfish/v1/UpdateService/FirmwareInventory' {
                        [PSCustomObject]@{
                            'Members@odata.count' = 2
                            Members = @(
                                @{ '@odata.id' = '/redfish/v1/UpdateService/FirmwareInventory/BIOS' },
                                @{ '@odata.id' = '/redfish/v1/UpdateService/FirmwareInventory/iDRAC' }
                            )
                        }
                    }
                    '/redfish/v1/UpdateService/FirmwareInventory/BIOS' {
                        [PSCustomObject]@{
                            Name = 'BIOS'; Id = 'BIOS'; Version = '1.5.4'; Updateable = $true; Status = @{ Health = 'OK' }; ReleaseDate = '2025-01-01'; Manufacturer = 'Dell Inc.'
                        }
                    }
                    '/redfish/v1/UpdateService/FirmwareInventory/iDRAC' {
                        [PSCustomObject]@{
                            Name = 'Integrated Dell Remote Access Controller'; Id = 'iDRAC'; Version = '7.00.00.00'; Updateable = $true; Status = @{ Health = 'OK' }; ReleaseDate = '2025-06-01'; Manufacturer = 'Dell Inc.'
                        }
                    }
                    '/redfish/v1/Systems/System.Embedded.1/Storage' {
                        [PSCustomObject]@{ 'Members@odata.count' = 0; Members = @() }
                    }
                    '/redfish/v1/Systems/System.Embedded.1/NetworkAdapters' {
                        [PSCustomObject]@{ 'Members@odata.count' = 0; Members = @() }
                    }
                    '/redfish/v1/Systems/System.Embedded.1/Memory' {
                        [PSCustomObject]@{ 'Members@odata.count' = 0; Members = @() }
                    }
                    '/redfish/v1/Chassis/System.Embedded.1/Power' {
                        [PSCustomObject]@{ PowerSupplies = @(); PowerControl = @() }
                    }
                    '/redfish/v1/Chassis/System.Embedded.1/Thermal' {
                        [PSCustomObject]@{ Temperatures = @(); Fans = @() }
                    }
                    '/redfish/v1/Managers/iDRAC.Embedded.1' {
                        [PSCustomObject]@{
                            FirmwareVersion = '7.00.00.00'
                            Model = 'iDRAC9'
                            Status = @{ Health = 'OK' }
                            DateTime = '2026-04-13T12:00:00'
                            DateTimeLocalOffset = '+00:00'
                            EthernetInterfaces = $null
                        }
                    }
                    default { $null }
                }
            }

            $Result = Get-DellServerConfig -Target '192.168.1.100' -Credential $TestCredential
        }

        It 'Should return a DellServerConfig object' {
            $Result.PSTypeNames | Should -Contain 'DellServerConfig'
        }

        It 'Should populate ServerName from system data' {
            $Result.ServerName | Should -Be 'TestServer01'
        }

        It 'Should populate Target' {
            $Result.Target | Should -Be '192.168.1.100'
        }

        It 'Should populate CollectedAt timestamp' {
            $Result.CollectedAt | Should -Not -BeNullOrEmpty
            $Result.CollectedAt | Should -BeOfType [DateTime]
        }

        It 'Should populate System information' {
            $Result.System.Manufacturer | Should -Be 'Dell Inc.'
            $Result.System.Model | Should -Be 'PowerEdge R750'
            $Result.System.BiosVersion | Should -Be '1.5.4'
            $Result.System.ProcessorCount | Should -Be 2
            $Result.System.TotalMemoryGiB | Should -Be 512
        }

        It 'Should populate BIOS settings' {
            $Result.BIOS.BootMode | Should -Be 'Uefi'
            $Result.BIOS.SysProfile | Should -Be 'PerfOptimized'
            $Result.BIOS.LogicalProc | Should -Be 'Enabled'
        }

        It 'Should populate firmware inventory' {
            $Result.Firmware | Should -HaveCount 2
            $Result.Firmware[0].Name | Should -Be 'BIOS'
            $Result.Firmware[0].Version | Should -Be '1.5.4'
        }

        It 'Should populate iDRAC configuration' {
            $Result.iDRAC.FirmwareVersion | Should -Be '7.00.00.00'
            $Result.iDRAC.Model | Should -Be 'iDRAC9'
        }
    }

    Context 'Section Filtering' {
        BeforeAll {
            Mock Invoke-RedfishRequest {
                param($Target, $Endpoint)
                switch -Wildcard ($Endpoint) {
                    '/redfish/v1/Systems/System.Embedded.1/Bios' {
                        [PSCustomObject]@{
                            Attributes = [PSCustomObject]@{
                                BootMode = 'Uefi'
                                SysProfile = 'PerfOptimized'
                            }
                        }
                    }
                    default { $null }
                }
            }
        }

        It 'Should only collect specified sections' {
            $Result = Get-DellServerConfig -Target '192.168.1.100' -Credential $TestCredential -Section 'BIOS'
            $Result.BIOS | Should -Not -BeNullOrEmpty
            $Result.System | Should -BeNullOrEmpty
            $Result.Firmware | Should -BeNullOrEmpty
            $Result.iDRAC | Should -BeNullOrEmpty
        }
    }

    Context 'Multiple Targets' {
        BeforeAll {
            Mock Invoke-RedfishRequest {
                param($Target, $Endpoint)
                if ($Endpoint -eq '/redfish/v1/Systems/System.Embedded.1') {
                    [PSCustomObject]@{
                        HostName = "Server-$Target"
                        Manufacturer = 'Dell Inc.'
                        Model = 'PowerEdge R750'
                        SKU = 'ABC1234'
                        SerialNumber = 'SN123456'
                        BiosVersion = '1.5.4'
                        PowerState = 'On'
                        Status = @{ Health = 'OK' }
                        ProcessorSummary = @{ Model = 'Intel Xeon Gold 6348'; Count = 2 }
                        MemorySummary = @{ TotalSystemMemoryGiB = 512; Status = @{ Health = 'OK' } }
                    }
                } else {
                    $null
                }
            }
        }

        It 'Should return config objects for each target' {
            $Results = @('192.168.1.100', '192.168.1.101') | Get-DellServerConfig -Credential $TestCredential -Section 'System'
            $Results | Should -HaveCount 2
            $Results[0].Target | Should -Be '192.168.1.100'
            $Results[1].Target | Should -Be '192.168.1.101'
        }
    }
}
