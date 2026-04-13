BeforeAll {
    # Dot-source all module functions for testing
    $ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $PublicFunctions = Get-ChildItem -Path "$ProjectRoot/Src/Public/*.ps1" -ErrorAction SilentlyContinue
    $PrivateFunctions = Get-ChildItem -Path "$ProjectRoot/Src/Private/*.ps1" -ErrorAction SilentlyContinue
    foreach ($Function in @($PublicFunctions + $PrivateFunctions)) {
        . $Function.FullName
    }
}

Describe 'Compare-DellServerConfig' {

    BeforeAll {
        # Build reference server config
        $ReferenceConfig = [PSCustomObject]@{
            PSTypeName  = 'DellServerConfig'
            ServerName  = 'Server-Baseline'
            Target      = '192.168.1.100'
            CollectedAt = (Get-Date).ToUniversalTime()
            System      = [PSCustomObject]@{
                HostName       = 'Server-Baseline'
                Manufacturer   = 'Dell Inc.'
                Model          = 'PowerEdge R750'
                SKU            = 'ABC1234'
                SerialNumber   = 'SN100'
                BiosVersion    = '1.5.4'
                PowerState     = 'On'
                Status         = 'OK'
                ProcessorModel = 'Intel Xeon Gold 6348'
                ProcessorCount = 2
                TotalMemoryGiB = 512
                MemoryStatus   = 'OK'
            }
            BIOS        = [PSCustomObject]@{
                BootMode                 = 'Uefi'
                SysProfile               = 'PerfOptimized'
                LogicalProc              = 'Enabled'
                VirtualizationTechnology = 'Enabled'
                SerialPortAddress        = 'Serial1Com1Serial2Com2'
                PxeDev1EnDis             = 'Enabled'
                SriovGlobalEnable        = 'Enabled'
            }
            Firmware    = @(
                [PSCustomObject]@{ Name = 'BIOS'; Id = 'BIOS'; Version = '1.5.4' },
                [PSCustomObject]@{ Name = 'iDRAC'; Id = 'iDRAC'; Version = '7.00.00.00' },
                [PSCustomObject]@{ Name = 'NIC Firmware'; Id = 'NIC'; Version = '22.00.6' }
            )
            Storage     = @(
                [PSCustomObject]@{
                    Id = 'RAID.Integrated.1-1'
                    Name = 'Dell PERC H755'
                    Controller = [PSCustomObject]@{ Name = 'Dell PERC H755'; Model = 'PERC H755'; FirmwareVersion = '52.16.1' }
                    Drives = @(
                        [PSCustomObject]@{ Name = 'Drive 0'; Model = 'ST2400'; CapacityGB = 2400; MediaType = 'HDD' },
                        [PSCustomObject]@{ Name = 'Drive 1'; Model = 'ST2400'; CapacityGB = 2400; MediaType = 'HDD' }
                    )
                    Volumes = @(
                        [PSCustomObject]@{ Name = 'VD0'; RAIDType = 'RAID1'; CapacityGB = 2400 }
                    )
                }
            )
            Network     = @(
                [PSCustomObject]@{ Id = 'NIC.Integrated.1'; Name = 'Broadcom BCM5720'; Model = 'BCM5720'; Manufacturer = 'Broadcom' }
            )
            Memory      = @(
                [PSCustomObject]@{ Id = 'DIMM.Socket.A1'; CapacityGB = 64; MemoryType = 'DDR5'; SpeedMHz = 4800; Manufacturer = 'Samsung' },
                [PSCustomObject]@{ Id = 'DIMM.Socket.A2'; CapacityGB = 64; MemoryType = 'DDR5'; SpeedMHz = 4800; Manufacturer = 'Samsung' }
            )
            Power       = [PSCustomObject]@{
                PowerSupplies = @(
                    [PSCustomObject]@{ Name = 'PSU1'; Model = 'PWR-1400W'; PowerCapacityWatts = 1400; FirmwareVersion = '00.24.9A' },
                    [PSCustomObject]@{ Name = 'PSU2'; Model = 'PWR-1400W'; PowerCapacityWatts = 1400; FirmwareVersion = '00.24.9A' }
                )
                PowerControl = $null
            }
            Thermal     = [PSCustomObject]@{
                Temperatures = @(
                    [PSCustomObject]@{ Name = 'CPU1 Temp'; ReadingCelsius = 42; Status = 'OK' },
                    [PSCustomObject]@{ Name = 'CPU2 Temp'; ReadingCelsius = 40; Status = 'OK' }
                )
                Fans = @(
                    [PSCustomObject]@{ Name = 'Fan1'; ReadingRPM = 6000; Status = 'OK' }
                )
            }
            iDRAC       = [PSCustomObject]@{
                FirmwareVersion = '7.00.00.00'
                Model = 'iDRAC9'
            }
        }

        # Build difference server config with some drift
        $DifferenceConfig = [PSCustomObject]@{
            PSTypeName  = 'DellServerConfig'
            ServerName  = 'Server-Target01'
            Target      = '192.168.1.101'
            CollectedAt = (Get-Date).ToUniversalTime()
            System      = [PSCustomObject]@{
                HostName       = 'Server-Target01'
                Manufacturer   = 'Dell Inc.'
                Model          = 'PowerEdge R750'
                SKU            = 'DEF5678'
                SerialNumber   = 'SN101'
                BiosVersion    = '1.4.2'  # DRIFT: older BIOS
                PowerState     = 'On'
                Status         = 'OK'
                ProcessorModel = 'Intel Xeon Gold 6348'
                ProcessorCount = 2
                TotalMemoryGiB = 256  # DRIFT: less memory
                MemoryStatus   = 'OK'
            }
            BIOS        = [PSCustomObject]@{
                BootMode                 = 'Uefi'
                SysProfile               = 'PerfPerWattOptimizedDapc'  # DRIFT: different profile
                LogicalProc              = 'Enabled'
                VirtualizationTechnology = 'Disabled'  # DRIFT: VT disabled
                SerialPortAddress        = 'Serial1Com1Serial2Com2'
                PxeDev1EnDis             = 'Enabled'
                SriovGlobalEnable        = 'Disabled'  # DRIFT: SR-IOV disabled
            }
            Firmware    = @(
                [PSCustomObject]@{ Name = 'BIOS'; Id = 'BIOS'; Version = '1.4.2' },  # DRIFT: older
                [PSCustomObject]@{ Name = 'iDRAC'; Id = 'iDRAC'; Version = '6.10.80.00' },  # DRIFT: older
                [PSCustomObject]@{ Name = 'NIC Firmware'; Id = 'NIC'; Version = '22.00.6' }  # Same
            )
            Storage     = @(
                [PSCustomObject]@{
                    Id = 'RAID.Integrated.1-1'
                    Name = 'Dell PERC H755'
                    Controller = [PSCustomObject]@{ Name = 'Dell PERC H755'; Model = 'PERC H755'; FirmwareVersion = '52.14.0' }  # DRIFT: older FW
                    Drives = @(
                        [PSCustomObject]@{ Name = 'Drive 0'; Model = 'ST2400'; CapacityGB = 2400; MediaType = 'HDD' },
                        [PSCustomObject]@{ Name = 'Drive 1'; Model = 'ST2400'; CapacityGB = 2400; MediaType = 'HDD' }
                    )
                    Volumes = @(
                        [PSCustomObject]@{ Name = 'VD0'; RAIDType = 'RAID1'; CapacityGB = 2400 }
                    )
                }
            )
            Network     = @(
                [PSCustomObject]@{ Id = 'NIC.Integrated.1'; Name = 'Broadcom BCM5720'; Model = 'BCM5720'; Manufacturer = 'Broadcom' }
            )
            Memory      = @(
                [PSCustomObject]@{ Id = 'DIMM.Socket.A1'; CapacityGB = 32; MemoryType = 'DDR5'; SpeedMHz = 4800; Manufacturer = 'Samsung' }  # DRIFT: 32GB instead of 64GB, missing A2
            )
            Power       = [PSCustomObject]@{
                PowerSupplies = @(
                    [PSCustomObject]@{ Name = 'PSU1'; Model = 'PWR-1400W'; PowerCapacityWatts = 1400; FirmwareVersion = '00.24.9A' },
                    [PSCustomObject]@{ Name = 'PSU2'; Model = 'PWR-1100W'; PowerCapacityWatts = 1100; FirmwareVersion = '00.22.3B' }  # DRIFT: different PSU
                )
                PowerControl = $null
            }
            Thermal     = [PSCustomObject]@{
                Temperatures = @(
                    [PSCustomObject]@{ Name = 'CPU1 Temp'; ReadingCelsius = 65; Status = 'Warning' },  # DRIFT: warning status
                    [PSCustomObject]@{ Name = 'CPU2 Temp'; ReadingCelsius = 40; Status = 'OK' }
                )
                Fans = @(
                    [PSCustomObject]@{ Name = 'Fan1'; ReadingRPM = 6000; Status = 'OK' }
                )
            }
            iDRAC       = [PSCustomObject]@{
                FirmwareVersion = '6.10.80.00'  # DRIFT: older
                Model = 'iDRAC9'
            }
        }
    }

    Context 'Parameter Validation' {
        It 'Should have mandatory ReferenceConfig parameter' {
            $Cmd = Get-Command -Name 'Compare-DellServerConfig'
            $Cmd.Parameters['ReferenceConfig'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -BeTrue
        }

        It 'Should have mandatory DifferenceConfig parameter' {
            $Cmd = Get-Command -Name 'Compare-DellServerConfig'
            $Cmd.Parameters['DifferenceConfig'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -BeTrue
        }

        It 'Should have valid Section parameter values' {
            $Cmd = Get-Command -Name 'Compare-DellServerConfig'
            $ValidateSet = $Cmd.Parameters['Section'].Attributes.Where({ $_ -is [System.Management.Automation.ValidateSetAttribute] })
            $ValidateSet.ValidValues | Should -Contain 'BIOS'
            $ValidateSet.ValidValues | Should -Contain 'Firmware'
            $ValidateSet.ValidValues | Should -Contain 'System'
        }

        It 'Should have IncludeEqual switch parameter' {
            $Cmd = Get-Command -Name 'Compare-DellServerConfig'
            $Cmd.Parameters['IncludeEqual'].SwitchParameter | Should -BeTrue
        }
    }

    Context 'BIOS Drift Detection' {
        It 'Should detect BIOS setting differences' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'BIOS'
            $Drift | Should -Not -BeNullOrEmpty
        }

        It 'Should detect SysProfile drift' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'BIOS'
            $SysProfileDrift = $Drift | Where-Object { $_.Property -eq 'SysProfile' }
            $SysProfileDrift | Should -Not -BeNullOrEmpty
            $SysProfileDrift.ReferenceValue | Should -Be 'PerfOptimized'
            $SysProfileDrift.DifferenceValue | Should -Be 'PerfPerWattOptimizedDapc'
        }

        It 'Should detect VirtualizationTechnology drift' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'BIOS'
            $VTDrift = $Drift | Where-Object { $_.Property -eq 'VirtualizationTechnology' }
            $VTDrift | Should -Not -BeNullOrEmpty
            $VTDrift.ReferenceValue | Should -Be 'Enabled'
            $VTDrift.DifferenceValue | Should -Be 'Disabled'
        }

        It 'Should NOT report drift for matching BIOS settings' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'BIOS'
            $BootModeDrift = $Drift | Where-Object { $_.Property -eq 'BootMode' }
            $BootModeDrift | Should -BeNullOrEmpty
        }

        It 'Should have 3 BIOS drift items' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'BIOS'
            $Drift | Should -HaveCount 3
        }
    }

    Context 'Firmware Drift Detection' {
        It 'Should detect firmware version differences' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Firmware'
            $Drift | Should -Not -BeNullOrEmpty
        }

        It 'Should detect BIOS firmware version drift' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Firmware'
            $BiosFwDrift = $Drift | Where-Object { $_.Property -eq 'BIOS' }
            $BiosFwDrift | Should -Not -BeNullOrEmpty
            $BiosFwDrift.ReferenceValue | Should -Be '1.5.4'
            $BiosFwDrift.DifferenceValue | Should -Be '1.4.2'
        }

        It 'Should NOT report drift for matching firmware versions' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Firmware'
            $NicFwDrift = $Drift | Where-Object { $_.Property -eq 'NIC Firmware' }
            $NicFwDrift | Should -BeNullOrEmpty
        }
    }

    Context 'System Drift Detection' {
        It 'Should detect BiosVersion drift in System section' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'System'
            $BiosDrift = $Drift | Where-Object { $_.Property -eq 'BiosVersion' }
            $BiosDrift | Should -Not -BeNullOrEmpty
        }

        It 'Should detect TotalMemoryGiB drift' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'System'
            $MemDrift = $Drift | Where-Object { $_.Property -eq 'TotalMemoryGiB' }
            $MemDrift | Should -Not -BeNullOrEmpty
            $MemDrift.ReferenceValue | Should -Be 512
            $MemDrift.DifferenceValue | Should -Be 256
        }
    }

    Context 'Memory Drift Detection' {
        It 'Should detect DIMM count difference' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Memory'
            $CountDrift = $Drift | Where-Object { $_.Property -eq 'DIMMCount' }
            $CountDrift | Should -Not -BeNullOrEmpty
            $CountDrift.ReferenceValue | Should -Be 2
            $CountDrift.DifferenceValue | Should -Be 1
        }

        It 'Should detect DIMM capacity drift' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Memory'
            $CapDrift = $Drift | Where-Object { $_.Property -eq 'DIMM.Socket.A1.CapacityGB' }
            $CapDrift | Should -Not -BeNullOrEmpty
            $CapDrift.ReferenceValue | Should -Be 64
            $CapDrift.DifferenceValue | Should -Be 32
        }

        It 'Should detect missing DIMM slot' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Memory'
            $MissingDimm = $Drift | Where-Object { $_.Property -eq 'DIMM.Socket.A2' }
            $MissingDimm | Should -Not -BeNullOrEmpty
            $MissingDimm.DifferenceValue | Should -Be '(not present)'
        }
    }

    Context 'Storage Drift Detection' {
        It 'Should detect storage controller firmware drift' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Storage'
            $CtrlFwDrift = $Drift | Where-Object { $_.Property -like '*Controller.FirmwareVersion' }
            $CtrlFwDrift | Should -Not -BeNullOrEmpty
            $CtrlFwDrift.ReferenceValue | Should -Be '52.16.1'
            $CtrlFwDrift.DifferenceValue | Should -Be '52.14.0'
        }
    }

    Context 'Power Drift Detection' {
        It 'Should detect PSU model drift' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Power'
            $PsuDrift = $Drift | Where-Object { $_.Property -eq 'PSU1.Model' }
            $PsuDrift | Should -Not -BeNullOrEmpty
            $PsuDrift.ReferenceValue | Should -Be 'PWR-1400W'
            $PsuDrift.DifferenceValue | Should -Be 'PWR-1100W'
        }
    }

    Context 'Thermal Drift Detection' {
        It 'Should detect temperature sensor status drift' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'Thermal'
            $TempDrift = $Drift | Where-Object { $_.Property -eq 'CPU1 Temp.Status' }
            $TempDrift | Should -Not -BeNullOrEmpty
            $TempDrift.ReferenceValue | Should -Be 'OK'
            $TempDrift.DifferenceValue | Should -Be 'Warning'
        }
    }

    Context 'iDRAC Drift Detection' {
        It 'Should detect iDRAC firmware version drift' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'iDRAC'
            $iDRACDrift = $Drift | Where-Object { $_.Property -eq 'FirmwareVersion' }
            $iDRACDrift | Should -Not -BeNullOrEmpty
            $iDRACDrift.ReferenceValue | Should -Be '7.00.00.00'
            $iDRACDrift.DifferenceValue | Should -Be '6.10.80.00'
        }
    }

    Context 'IncludeEqual Switch' {
        It 'Should include equal properties when IncludeEqual is set' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'BIOS' -IncludeEqual
            $EqualItems = $Drift | Where-Object { $_.Drift -eq $false }
            $EqualItems | Should -Not -BeNullOrEmpty
        }

        It 'Should mark equal properties with Drift = $false' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'BIOS' -IncludeEqual
            $BootMode = $Drift | Where-Object { $_.Property -eq 'BootMode' }
            $BootMode.Drift | Should -BeFalse
        }
    }

    Context 'Section Filtering' {
        It 'Should only compare specified sections' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'BIOS'
            $NonBiosDrift = $Drift | Where-Object { $_.Section -ne 'BIOS' }
            $NonBiosDrift | Should -BeNullOrEmpty
        }

        It 'Should compare multiple specified sections' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'BIOS', 'Firmware'
            $Sections = $Drift | Select-Object -ExpandProperty Section -Unique
            $Sections | Should -Contain 'BIOS'
            $Sections | Should -Contain 'Firmware'
        }
    }

    Context 'Output Object Structure' {
        It 'Should return DellServerDriftResult objects' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'BIOS'
            $Drift[0].PSTypeNames | Should -Contain 'DellServerDriftResult'
        }

        It 'Should include all expected properties' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'BIOS'
            $Drift[0].PSObject.Properties.Name | Should -Contain 'Section'
            $Drift[0].PSObject.Properties.Name | Should -Contain 'Property'
            $Drift[0].PSObject.Properties.Name | Should -Contain 'ReferenceServer'
            $Drift[0].PSObject.Properties.Name | Should -Contain 'ReferenceValue'
            $Drift[0].PSObject.Properties.Name | Should -Contain 'DifferenceServer'
            $Drift[0].PSObject.Properties.Name | Should -Contain 'DifferenceValue'
            $Drift[0].PSObject.Properties.Name | Should -Contain 'Drift'
        }

        It 'Should populate server names correctly' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig -Section 'BIOS'
            $Drift[0].ReferenceServer | Should -Be 'Server-Baseline'
            $Drift[0].DifferenceServer | Should -Be 'Server-Target01'
        }
    }

    Context 'Full Comparison' {
        It 'Should compare all sections when none specified' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig
            $Sections = $Drift | Select-Object -ExpandProperty Section -Unique
            $Sections.Count | Should -BeGreaterThan 1
        }

        It 'Should find drift across multiple sections' {
            $Drift = Compare-DellServerConfig -ReferenceConfig $ReferenceConfig -DifferenceConfig $DifferenceConfig
            $Drift.Count | Should -BeGreaterThan 5
        }
    }
}
