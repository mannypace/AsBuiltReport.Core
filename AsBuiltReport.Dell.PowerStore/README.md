# AsBuiltReport.Dell.PowerStore

A PowerShell module to collect Dell PowerStore storage array configuration via the REST API and detect configuration drift between arrays.

## Overview

This module provides two modes of operation:

1. **AsBuiltReport Integration** - Generates formatted Word/HTML/Text reports via PScribo using `New-AsBuiltReport`
2. **Standalone CLI** - Collects configuration data and compares arrays directly from the PowerShell command line

### Data Collected

| Section | REST Endpoint | Properties |
|---------|--------------|------------|
| Cluster | `/api/version/cluster` | Name, capacity, data reduction ratio, NTP/DNS |
| Appliances | `/api/version/appliance` | Model, service tag, node count |
| Volumes | `/api/version/volume` | Name, size, state, type, logical used, replication status |
| Hosts | `/api/version/host`, `/host_group` | Host name, OS type, initiators, host groups |
| Protection | `/api/version/protection_policy` | Policies, snapshot rules, retention schedules |
| Network | `/api/version/eth_port`, `/fc_port` | Ethernet/FC ports, link status, speed, IPs |
| Hardware | `/api/version/node`, `/drive` | Controller nodes, drives, firmware, health |
| File Systems | `/api/version/nas_server`, `/file_system` | NAS servers, NFS/SMB config, file systems |
| Replication | `/api/version/replication_session` | Remote systems, sync state, RPO rules |
| Software | `/api/version/software_installed` | Version, build, release date |

## Requirements

- PowerShell 5.1 or PowerShell 7+
- Network access to PowerStore management interface (HTTPS port 443)
- PowerStore credentials with read access
- [AsBuiltReport.Core](https://www.powershellgallery.com/packages/AsBuiltReport.Core) module (for report generation)

## Installation

```powershell
# Clone this repository
git clone https://github.com/mannypace/asbuiltreport.core.git

# Import the module
Import-Module ./AsBuiltReport.Dell.PowerStore/AsBuiltReport.Dell.PowerStore.psd1
```

## Usage

### Generate a Formatted Report

```powershell
# Generate a Word and HTML report for multiple arrays
$cred = Get-Credential   # PowerStore admin credentials
New-AsBuiltReport -Report Dell.PowerStore -Target '10.0.0.50','10.0.0.51' `
    -Credential $cred -Format HTML,Word `
    -OutputFolderPath 'C:\Reports' -EnableHealthCheck
```

When multiple targets are provided, the report automatically includes a **Configuration Drift Analysis** section comparing all arrays against the first as baseline.

### Standalone Data Collection

```powershell
$cred = Get-Credential

# Collect full configuration from a single array
$config = Get-PowerStoreConfig -Target '10.0.0.50' -Credential $cred -SkipCertificateCheck

# View cluster info
$config.Cluster

# View all volumes
$config.Volumes | Format-Table Name, SizeGB, State, Type

# Collect only specific sections
$config = Get-PowerStoreConfig -Target '10.0.0.50' -Credential $cred `
    -Section Volumes, Replication -SkipCertificateCheck

# Collect from multiple arrays via pipeline
$configs = '10.0.0.50', '10.0.0.51' |
    Get-PowerStoreConfig -Credential $cred -SkipCertificateCheck
```

### Drift Detection

```powershell
# Compare two arrays
$baseline = Get-PowerStoreConfig -Target '10.0.0.50' -Credential $cred -SkipCertificateCheck
$target   = Get-PowerStoreConfig -Target '10.0.0.51' -Credential $cred -SkipCertificateCheck

$drift = Compare-PowerStoreConfig -ReferenceConfig $baseline -DifferenceConfig $target
$drift | Format-Table -AutoSize

# Filter to replication drift only
$drift | Where-Object Section -eq 'Replication' | Format-Table

# Export full drift report
$drift | Export-Csv -Path 'powerstore-drift.csv' -NoTypeInformation

# Check for volume differences
$drift | Where-Object Section -eq 'Volumes' | Format-Table Property, ReferenceValue, DifferenceValue

# Include matching settings
Compare-PowerStoreConfig -ReferenceConfig $baseline -DifferenceConfig $target -IncludeEqual
```

## Report Configuration

The report JSON config (`AsBuiltReport.Dell.PowerStore.json`) controls which sections appear and at what detail level:

```json
{
    "InfoLevel": {
        "Cluster": 1,
        "Appliances": 1,
        "Volumes": 1,
        "Hosts": 1,
        "Protection": 1,
        "Network": 1,
        "Hardware": 1,
        "FileSystems": 1,
        "Replication": 1,
        "Software": 1
    }
}
```

- `0` = Section disabled
- `1` = Summary
- `2` = Detailed

## Health Checks

When `-EnableHealthCheck` is used, the report highlights:

- Cluster capacity utilization above 85%
- Controller node state issues
- Drive health problems
- Replication remote system connectivity issues

## Drift Detection Capabilities

The drift comparison detects differences across:

| Section | What's Compared |
|---------|----------------|
| Cluster | Compatibility level, data reduction ratio, capacity utilization (>5% threshold) |
| Volumes | Volume count, per-volume size/state/type, missing/extra volumes |
| Hosts | Host count differences |
| Protection | Policy count, missing/extra policies by name |
| Hardware | Node count, drive count, drive firmware versions |
| Replication | Remote system count, session count, RPO rule differences |
| Software | Cluster software version, build version |

## Functions

| Function | Type | Description |
|----------|------|-------------|
| `Invoke-AsBuiltReport.Dell.PowerStore` | Public | PScribo report renderer (called by `New-AsBuiltReport`) |
| `Get-PowerStoreConfig` | Public | Collect array config from PowerStore REST API |
| `Compare-PowerStoreConfig` | Public | Detect configuration drift between arrays |
| `Invoke-PowerStoreRequest` | Private | Authenticated REST client for PowerStore API |
| `Format-PowerStoreDriftReport` | Private | Standardized drift result object builder |

## Testing

```powershell
# Run all tests
Invoke-Pester -Path ./AsBuiltReport.Dell.PowerStore/Tests/

# Run a specific test file
Invoke-Pester -Path ./AsBuiltReport.Dell.PowerStore/Tests/Unit/Compare-PowerStoreConfig.Tests.ps1
```

## License

MIT License - see [LICENSE](../LICENSE) for details.
