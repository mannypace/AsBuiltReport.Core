@{

    # Script module or binary module file associated with this manifest.
    RootModule = 'AsBuiltReport.Dell.PowerStore.psm1'

    # Version number of this module.
    ModuleVersion = '0.1.0'

    # Supported PSEditions
    CompatiblePSEditions = @('Desktop', 'Core')

    # ID used to uniquely identify this module
    GUID = 'b4f8e5d2-3a1c-4f9b-a7d6-2e1f4c3b5a6d'

    # Author of this module
    Author = 'Manny Pace'

    # Copyright statement for this module
    Copyright = '(c) 2026 Manny Pace. All rights reserved.'

    # Description of the functionality provided by this module
    Description = 'A PowerShell module to collect Dell PowerStore storage array configuration via REST API and detect configuration drift between arrays.'

    # Minimum version of the PowerShell engine required by this module
    PowerShellVersion = '5.1'

    # Modules that must be imported into the global environment prior to importing this module
    RequiredModules = @(
        @{
            ModuleName = 'AsBuiltReport.Core';
            ModuleVersion = '1.5.0'
        }
    )

    # Functions to export from this module
    FunctionsToExport = @(
        'Invoke-AsBuiltReport.Dell.PowerStore',
        'Get-PowerStoreConfig',
        'Compare-PowerStoreConfig'
    )

    # Cmdlets to export from this module
    CmdletsToExport = @()

    # Variables to export from this module
    VariablesToExport = @()

    # Aliases to export from this module
    AliasesToExport = @()

    # Private data to pass to the module specified in RootModule/ModuleToProcess.
    PrivateData = @{

        PSData = @{

            Tags = @('Dell', 'PowerStore', 'Storage', 'DriftDetection', 'AsBuiltReport', 'SAN', 'Volumes', 'Replication', 'Windows', 'Linux', 'MacOS', 'PSEdition_Desktop', 'PSEdition_Core')

            ProjectUri = 'https://github.com/mannypace/asbuiltreport.core'

            ReleaseNotes = 'Initial release - Dell PowerStore configuration collection and drift detection.'

        }

    }

}
