# AsBuiltReport.Dell.iDRAC

A PowerShell module to collect Dell server configuration via the iDRAC Redfish API and detect settings drift between servers.

## Overview

This module provides two modes of operation:

1. **AsBuiltReport Integration** - Generates formatted Word/HTML/Text reports via PScribo using `New-AsBuiltReport`
2. **Standalone CLI** - Collects configuration data and compares servers directly from the PowerShell command line

### Data Collected

| Section | Redfish Endpoint | Properties |
|---------|-----------------|------------|
| System | `/redfish/v1/Systems/System.Embedded.1` | Model, serial number, processors, memory, power state |
| BIOS | `.../Bios` | All BIOS attributes (BootMode, SysProfile, VT, SR-IOV, etc.) |
| Firmware | `/redfish/v1/UpdateService/FirmwareInventory` | Component name, version, updateable status |
| Storage | `.../Storage` | RAID controllers, physical drives, virtual disks |
| Network | `.../NetworkAdapters` | Adapters, ports, link status, MAC addresses |
| Memory | `.../Memory` | DIMMs, capacity, type, speed, manufacturer |
| Power | `/redfish/v1/Chassis/.../Power` | PSUs, wattage, efficiency, consumption metrics |
| Thermal | `/redfish/v1/Chassis/.../Thermal` | Temperature sensors, fans, health status |
| iDRAC | `/redfish/v1/Managers/iDRAC.Embedded.1` | Firmware version, network config, model |

## Requirements

- PowerShell 5.1 or PowerShell 7+
- Network access to iDRAC management interface (HTTPS port 443)
- iDRAC credentials with read access
- [AsBuiltReport.Core](https://www.powershellgallery.com/packages/AsBuiltReport.Core) module (for report generation)

## Installation

```powershell
# Clone this repository
git clone https://github.com/mannypace/asbuiltreport.core.git

# Import the module
Import-Module ./AsBuiltReport.Dell.iDRAC/AsBuiltReport.Dell.iDRAC.psd1
```

## Usage

### Generate a Formatted Report

```powershell
# Generate a Word and HTML report for multiple servers
$cred = Get-Credential   # iDRAC credentials (e.g., root/calvin)
New-AsBuiltReport -Report Dell.iDRAC -Target '10.0.0.1','10.0.0.2' `
    -Credential $cred -Format HTML,Word `
    -OutputFolderPath 'C:\Reports' -EnableHealthCheck
```

When multiple targets are provided, the report automatically includes a **Configuration Drift Analysis** section comparing all servers against the first as baseline.

### Standalone Data Collection

```powershell
$cred = Get-Credential

# Collect full configuration from a single server
$config = Get-DellServerConfig -Target '10.0.0.1' -Credential $cred -SkipCertificateCheck

# View system info
$config.System

# View all BIOS settings
$config.BIOS | Format-List

# Collect only specific sections
$config = Get-DellServerConfig -Target '10.0.0.1' -Credential $cred `
    -Section BIOS, Firmware -SkipCertificateCheck

# Collect from multiple servers via pipeline
$configs = '10.0.0.1', '10.0.0.2', '10.0.0.3' |
    Get-DellServerConfig -Credential $cred -SkipCertificateCheck
```

### Drift Detection

```powershell
# Compare two servers
$baseline = Get-DellServerConfig -Target '10.0.0.1' -Credential $cred -SkipCertificateCheck
$target   = Get-DellServerConfig -Target '10.0.0.2' -Credential $cred -SkipCertificateCheck

$drift = Compare-DellServerConfig -ReferenceConfig $baseline -DifferenceConfig $target
$drift | Format-Table -AutoSize

# Filter to BIOS drift only
$drift | Where-Object Section -eq 'BIOS' | Format-Table

# Compare multiple targets against baseline
$targets = '10.0.0.2', '10.0.0.3' |
    Get-DellServerConfig -Credential $cred -SkipCertificateCheck

$drift = Compare-DellServerConfig -ReferenceConfig $baseline -DifferenceConfig $targets
$drift | Export-Csv -Path 'drift-report.csv' -NoTypeInformation

# Include matching settings too
$all = Compare-DellServerConfig -ReferenceConfig $baseline -DifferenceConfig $target -IncludeEqual
$all | Where-Object { $_.Drift -eq $false } | Measure-Object  # count of matching settings
```

## Report Configuration

The report JSON config (`AsBuiltReport.Dell.iDRAC.json`) controls which sections appear and at what detail level:

```json
{
    "InfoLevel": {
        "System": 1,
        "BIOS": 1,
        "Firmware": 1,
        "Storage": 1,
        "Network": 1,
        "Memory": 1,
        "Power": 1,
        "Thermal": 1,
        "iDRAC": 1
    }
}
```

- `0` = Section disabled
- `1` = Summary (key BIOS settings only)
- `2` = Detailed (full BIOS attribute dump)

## Health Checks

When `-EnableHealthCheck` is used, the report highlights:

- System health status not OK
- Drives with predictive failure alerts
- DIMM health issues
- Temperature sensor warnings
- PSU status problems

## Functions

| Function | Type | Description |
|----------|------|-------------|
| `Invoke-AsBuiltReport.Dell.iDRAC` | Public | PScribo report renderer (called by `New-AsBuiltReport`) |
| `Get-DellServerConfig` | Public | Collect server config from iDRAC via Redfish |
| `Compare-DellServerConfig` | Public | Detect settings drift between servers |
| `Invoke-RedfishRequest` | Private | Authenticated REST client for Redfish API |
| `Format-DriftReport` | Private | Standardized drift result object builder |

## Testing

```powershell
# Run all tests
Invoke-Pester -Path ./AsBuiltReport.Dell.iDRAC/Tests/

# Run a specific test file
Invoke-Pester -Path ./AsBuiltReport.Dell.iDRAC/Tests/Unit/Compare-DellServerConfig.Tests.ps1
```

## License

MIT License - see [LICENSE](../LICENSE) for details.
