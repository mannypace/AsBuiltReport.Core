@{

    # Script module or binary module file associated with this manifest.
    RootModule = 'AsBuiltReport.Dell.iDRAC.psm1'

    # Version number of this module.
    ModuleVersion = '0.1.0'

    # Supported PSEditions
    CompatiblePSEditions = @('Desktop', 'Core')

    # ID used to uniquely identify this module
    GUID = 'a3e7b4c1-2d9f-4e8a-b6c5-1f0e3d2a4b5c'

    # Author of this module
    Author = 'Manny Pace'

    # Copyright statement for this module
    Copyright = '(c) 2026 Manny Pace. All rights reserved.'

    # Description of the functionality provided by this module
    Description = 'A PowerShell module to collect Dell server configuration via iDRAC Redfish API and detect settings drift between servers.'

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
        'Invoke-AsBuiltReport.Dell.iDRAC',
        'Get-DellServerConfig',
        'Compare-DellServerConfig'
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

            Tags = @('Dell', 'iDRAC', 'Redfish', 'ServerConfig', 'DriftDetection', 'BIOS', 'Firmware', 'AsBuiltReport', 'Windows', 'Linux', 'MacOS', 'PSEdition_Desktop', 'PSEdition_Core')

            ProjectUri = 'https://github.com/mannypace/asbuiltreport.core'

            ReleaseNotes = 'Initial release - Dell iDRAC server configuration collection and drift detection.'

        }

    }

}
