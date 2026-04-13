BeforeAll {
    # Dot-source all module functions for testing
    $ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $PublicFunctions = Get-ChildItem -Path "$ProjectRoot/Src/Public/*.ps1" -ErrorAction SilentlyContinue
    $PrivateFunctions = Get-ChildItem -Path "$ProjectRoot/Src/Private/*.ps1" -ErrorAction SilentlyContinue
    foreach ($Function in @($PublicFunctions + $PrivateFunctions)) {
        . $Function.FullName
    }
}

Describe 'Invoke-AsBuiltReport.Dell.iDRAC' {

    Context 'Parameter Validation' {
        It 'Should have mandatory Target parameter' {
            $Cmd = Get-Command -Name 'Invoke-AsBuiltReport.Dell.iDRAC'
            $Cmd.Parameters['Target'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -BeTrue
        }

        It 'Should have mandatory Credential parameter' {
            $Cmd = Get-Command -Name 'Invoke-AsBuiltReport.Dell.iDRAC'
            $Cmd.Parameters['Credential'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -BeTrue
        }

        It 'Should have UseInteractiveAuth switch parameter' {
            $Cmd = Get-Command -Name 'Invoke-AsBuiltReport.Dell.iDRAC'
            $Cmd.Parameters['UseInteractiveAuth'].SwitchParameter | Should -BeTrue
        }

        It 'Should accept string array for Target' {
            $Cmd = Get-Command -Name 'Invoke-AsBuiltReport.Dell.iDRAC'
            $Cmd.Parameters['Target'].ParameterType.Name | Should -Be 'String[]'
        }
    }

    Context 'Function Availability' {
        It 'Should be available after dot-sourcing' {
            Get-Command -Name 'Invoke-AsBuiltReport.Dell.iDRAC' -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        }

        It 'Should have CmdletBinding attribute' {
            $Cmd = Get-Command -Name 'Invoke-AsBuiltReport.Dell.iDRAC'
            $Cmd.CmdletBinding | Should -BeTrue
        }
    }

    Context 'Report JSON Configuration' {
        BeforeAll {
            $ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
            $ConfigPath = Join-Path -Path $ProjectRoot -ChildPath 'AsBuiltReport.Dell.iDRAC.json'
            $Config = Get-Content -Path $ConfigPath -Raw | ConvertFrom-Json
        }

        It 'Should have a valid report JSON config file' {
            $ConfigPath | Should -Exist
        }

        It 'Should have Report section with Name' {
            $Config.Report.Name | Should -Not -BeNullOrEmpty
        }

        It 'Should have Report section with Version' {
            $Config.Report.Version | Should -Not -BeNullOrEmpty
        }

        It 'Should have InfoLevel section with all data sections' {
            $Config.InfoLevel.System | Should -Not -BeNullOrEmpty
            $Config.InfoLevel.BIOS | Should -Not -BeNullOrEmpty
            $Config.InfoLevel.Firmware | Should -Not -BeNullOrEmpty
            $Config.InfoLevel.Storage | Should -Not -BeNullOrEmpty
            $Config.InfoLevel.Network | Should -Not -BeNullOrEmpty
            $Config.InfoLevel.Memory | Should -Not -BeNullOrEmpty
            $Config.InfoLevel.Power | Should -Not -BeNullOrEmpty
            $Config.InfoLevel.Thermal | Should -Not -BeNullOrEmpty
            $Config.InfoLevel.iDRAC | Should -Not -BeNullOrEmpty
        }

        It 'Should have HealthCheck section' {
            $Config.HealthCheck | Should -Not -BeNullOrEmpty
        }

        It 'Should have ShowTableOfContents enabled' {
            $Config.Report.ShowTableOfContents | Should -BeTrue
        }

        It 'Should have ShowHeaderFooter enabled' {
            $Config.Report.ShowHeaderFooter | Should -BeTrue
        }
    }
}

Describe 'Module Manifest' {
    BeforeAll {
        $ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        $ManifestPath = Join-Path -Path $ProjectRoot -ChildPath 'AsBuiltReport.Dell.iDRAC.psd1'
        $Manifest = Test-ModuleManifest -Path $ManifestPath -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
    }

    It 'Should have a valid module manifest' {
        $Manifest | Should -Not -BeNullOrEmpty
    }

    It 'Should export Invoke-AsBuiltReport.Dell.iDRAC' {
        $Manifest.ExportedFunctions.Keys | Should -Contain 'Invoke-AsBuiltReport.Dell.iDRAC'
    }

    It 'Should export Get-DellServerConfig' {
        $Manifest.ExportedFunctions.Keys | Should -Contain 'Get-DellServerConfig'
    }

    It 'Should export Compare-DellServerConfig' {
        $Manifest.ExportedFunctions.Keys | Should -Contain 'Compare-DellServerConfig'
    }

    It 'Should require AsBuiltReport.Core module' {
        $Manifest.RequiredModules.Name | Should -Contain 'AsBuiltReport.Core'
    }

    It 'Should have version 0.1.0' {
        $Manifest.Version.ToString() | Should -Be '0.1.0'
    }

    It 'Should support Desktop and Core PS editions' {
        $Manifest.CompatiblePSEditions | Should -Contain 'Desktop'
        $Manifest.CompatiblePSEditions | Should -Contain 'Core'
    }
}
