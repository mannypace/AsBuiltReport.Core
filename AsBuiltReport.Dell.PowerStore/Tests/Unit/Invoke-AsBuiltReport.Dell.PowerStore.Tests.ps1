BeforeAll {
    $ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $PublicFunctions = Get-ChildItem -Path "$ProjectRoot/Src/Public/*.ps1" -ErrorAction SilentlyContinue
    $PrivateFunctions = Get-ChildItem -Path "$ProjectRoot/Src/Private/*.ps1" -ErrorAction SilentlyContinue
    foreach ($Function in @($PublicFunctions + $PrivateFunctions)) {
        . $Function.FullName
    }
}

Describe 'Invoke-AsBuiltReport.Dell.PowerStore' {

    Context 'Parameter Validation' {
        It 'Should have mandatory Target parameter' {
            $Cmd = Get-Command -Name 'Invoke-AsBuiltReport.Dell.PowerStore'
            $Cmd.Parameters['Target'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -BeTrue
        }

        It 'Should have mandatory Credential parameter' {
            $Cmd = Get-Command -Name 'Invoke-AsBuiltReport.Dell.PowerStore'
            $Cmd.Parameters['Credential'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -BeTrue
        }

        It 'Should accept string array for Target' {
            $Cmd = Get-Command -Name 'Invoke-AsBuiltReport.Dell.PowerStore'
            $Cmd.Parameters['Target'].ParameterType.Name | Should -Be 'String[]'
        }
    }

    Context 'Report JSON Configuration' {
        BeforeAll {
            $ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
            $ConfigPath = Join-Path -Path $ProjectRoot -ChildPath 'AsBuiltReport.Dell.PowerStore.json'
            $Config = Get-Content -Path $ConfigPath -Raw | ConvertFrom-Json
        }

        It 'Should have a valid report JSON config file' {
            $ConfigPath | Should -Exist
        }

        It 'Should have Report section with Name' {
            $Config.Report.Name | Should -Be 'Dell PowerStore As Built Report'
        }

        It 'Should have InfoLevel for all sections' {
            $Config.InfoLevel.Cluster | Should -Not -BeNullOrEmpty
            $Config.InfoLevel.Volumes | Should -Not -BeNullOrEmpty
            $Config.InfoLevel.Hosts | Should -Not -BeNullOrEmpty
            $Config.InfoLevel.Protection | Should -Not -BeNullOrEmpty
            $Config.InfoLevel.Network | Should -Not -BeNullOrEmpty
            $Config.InfoLevel.Hardware | Should -Not -BeNullOrEmpty
            $Config.InfoLevel.Replication | Should -Not -BeNullOrEmpty
            $Config.InfoLevel.Software | Should -Not -BeNullOrEmpty
        }

        It 'Should have HealthCheck section' {
            $Config.HealthCheck | Should -Not -BeNullOrEmpty
        }
    }
}

Describe 'Module Manifest' {
    BeforeAll {
        $ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        $ManifestPath = Join-Path -Path $ProjectRoot -ChildPath 'AsBuiltReport.Dell.PowerStore.psd1'
        $Manifest = Test-ModuleManifest -Path $ManifestPath -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
    }

    It 'Should have a valid module manifest' {
        $Manifest | Should -Not -BeNullOrEmpty
    }

    It 'Should export Invoke-AsBuiltReport.Dell.PowerStore' {
        $Manifest.ExportedFunctions.Keys | Should -Contain 'Invoke-AsBuiltReport.Dell.PowerStore'
    }

    It 'Should export Get-PowerStoreConfig' {
        $Manifest.ExportedFunctions.Keys | Should -Contain 'Get-PowerStoreConfig'
    }

    It 'Should export Compare-PowerStoreConfig' {
        $Manifest.ExportedFunctions.Keys | Should -Contain 'Compare-PowerStoreConfig'
    }

    It 'Should require AsBuiltReport.Core module' {
        $Manifest.RequiredModules.Name | Should -Contain 'AsBuiltReport.Core'
    }
}
