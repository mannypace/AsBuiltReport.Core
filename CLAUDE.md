# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Is

AsBuiltReport.Core is a PowerShell module that provides the core framework for generating as-built infrastructure documentation (Word/HTML/Text). It is a dependency required by all individual report modules (e.g., `AsBuiltReport.VMware.vSphere`). The primary document engine is [PScribo](https://github.com/iainbrighton/PScribo) (minimum v0.11.1).

## Commands

### Running Tests

```powershell
# Run all tests
.\Tests\Invoke-Tests.ps1

# Run a specific test category
.\Tests\Invoke-Tests.ps1 -TestType Unit
.\Tests\Invoke-Tests.ps1 -TestType Integration
.\Tests\Invoke-Tests.ps1 -TestType Quality

# Run a single test file directly
Invoke-Pester -Path ./Tests/Unit/New-AsBuiltReport.Tests.ps1

# Run a single test by name filter
Invoke-Pester -Path ./Tests/Unit/New-AsBuiltReport.Tests.ps1 -FullNameFilter '*Should have Report parameter*'

# Run with code coverage
.\Tests\Invoke-Tests.ps1 -CodeCoverage -ShowCodeCoverage
```

### Code Quality (PSScriptAnalyzer)

```powershell
# Run PSScriptAnalyzer (uses settings in .github/workflows/PSScriptAnalyzerSettings.psd1)
Invoke-ScriptAnalyzer -Path ./AsBuiltReport.Core -Recurse -Settings ./.github/workflows/PSScriptAnalyzerSettings.psd1
```

### Install Required Modules

```powershell
Install-Module -Name Pester -MinimumVersion 5.0.0 -Force
Install-Module -Name PSScriptAnalyzer -Force
Install-Module -Name PScribo -MinimumVersion 0.11.1 -Force
```

## Architecture

### Module Loading (`AsBuiltReport.Core/AsBuiltReport.Core.psm1`)

The psm1 dot-sources all `.ps1` files from `Src/Public/` and `Src/Private/`, then exports only the public ones. Two private functions — `Write-ReportModuleInfo` and `Get-RequiredModule` — are additionally promoted to the global scope so that individual report modules can call them without importing them directly.

### Public Functions (`Src/Public/`)

- **`New-AsBuiltReport`** — Main entry point. Loads the report module, initializes localization, applies styling, and invokes the report via PScribo.
- **`New-AsBuiltConfig`** — Interactive menu-driven wizard to create the global AsBuiltReport JSON config file (author, email, company, output path, SMTP settings).
- **`New-AsBuiltReportConfig`** — Creates a report-specific JSON config file (InfoLevels, Options, etc.) for a given report module.

### Private Functions (`Src/Private/`)

- **`Initialize-LocalizedData`** — Loads the correct `.psd1` language file into `$global:translate` based on culture with a fallback chain. For Core module UI, uses the user's OS culture (`Get-Culture`). For report modules, defaults to `en-US` unless `ReportLanguage` is specified.
- **`Resolve-Culture`** — Returns the ordered fallback chain for a given culture name (e.g., `fr-CA` → `fr-FR` → `en-US`).
- **`Write-ReportModuleInfo`** — Writes report module version/info output at report start.
- **`Get-RequiredModule`** — Validates that required PowerShell modules are installed for a given report.
- **`Draw-AsciiBanner`** — Renders the ASCII banner at startup.

### Localization (`Language/`)

Each locale folder (e.g., `Language/en-US/`, `Language/fr-FR/`) contains `.psd1` files named after the functions they translate:
- `New-AsBuiltReport.psd1`
- `New-AsBuiltConfig.psd1`
- `New-AsBuiltReportConfig.psd1`
- `AsBuiltReportCoreStyle.psd1`

When adding a new language string, add keys to **all** locale `.psd1` files (at minimum `en-US`). The `Initialize-LocalizedData` function loads translations into `$global:translate` for use throughout the module.

### Test Structure (`Tests/`)

- `Unit/` — Tests for individual functions; these are isolated and fast.
- `Integration/` — Tests module import, public/private function availability, and PScribo dependency.
- `Quality/` — PSScriptAnalyzer, syntax validation, UTF-8 encoding, help completeness, approved verbs, and language file consistency across all locales.
- `AsBuiltReport.Core.Tests.ps1` — Module manifest validation (GUID, version, exports, metadata).
- `Invoke-Tests.ps1` — Wrapper script used both locally and in CI.

## Coding Standards

- Follow the [PowerShell Best Practices and Style Guide](https://github.com/PoshCode/PowerShellPracticeAndStyle).
- Use PascalCasing for all public function names and parameters.
- All functions must have `[CmdletBinding()]` and comment-based help.
- New helper functions belong in `Src/Private/`; do not define functions inside report scripts.
- PSScriptAnalyzer excluded rules are defined in `.github/workflows/PSScriptAnalyzerSettings.psd1` — do not suppress rules outside that file.

## AsBuiltReport.Dell.iDRAC Module

A separate PowerShell module in this repo for collecting Dell server configuration via iDRAC Redfish API and detecting settings drift between servers.

### Module Structure (`AsBuiltReport.Dell.iDRAC/`)

```
AsBuiltReport.Dell.iDRAC/
├── AsBuiltReport.Dell.iDRAC.psd1   # Module manifest
├── AsBuiltReport.Dell.iDRAC.psm1   # Auto-loads Public/ + Private/
├── AsBuiltReport.Dell.iDRAC.json   # Report config (InfoLevels, HealthCheck)
├── Src/
│   ├── Public/
│   │   ├── Invoke-AsBuiltReport.Dell.iDRAC.ps1  # PScribo report renderer
│   │   ├── Get-DellServerConfig.ps1       # Collect config via Redfish
│   │   └── Compare-DellServerConfig.ps1   # Drift detection
│   └── Private/
│       ├── Invoke-RedfishRequest.ps1      # Authenticated REST helper
│       └── Format-DriftReport.ps1         # Drift formatting helper
└── Tests/
    └── Unit/
        ├── Invoke-AsBuiltReport.Dell.iDRAC.Tests.ps1
        ├── Get-DellServerConfig.Tests.ps1
        └── Compare-DellServerConfig.Tests.ps1
```

### Public Functions

- **`Invoke-AsBuiltReport.Dell.iDRAC`** — PScribo report renderer called by `New-AsBuiltReport`. Collects config from all targets, renders formatted sections (System, BIOS, Firmware, Storage, Network, Memory, Power, Thermal, iDRAC) using PScribo commands. When multiple targets are provided, automatically adds a Configuration Drift Analysis section comparing all servers against the first as baseline. Supports InfoLevel controls and HealthCheck highlighting.
- **`Get-DellServerConfig`** — Connects to iDRAC via Redfish and collects: System info, BIOS settings, Firmware inventory, Storage (controllers/drives/volumes), Network adapters, Memory DIMMs, Power supplies, Thermal sensors, iDRAC configuration. Accepts pipeline input for multiple targets. Use `-Section` to limit collection.
- **`Compare-DellServerConfig`** — Takes a reference (baseline) config and one or more difference configs. Walks each section property-by-property and emits `DellServerDriftResult` objects for every difference. Use `-Section` to filter, `-IncludeEqual` to see matching properties too.

### Private Functions

- **`Invoke-RedfishRequest`** — Authenticated REST client for iDRAC Redfish API. Handles Basic auth, self-signed cert bypass (PS 5.1 and 7+), pagination via `@odata.nextLink`, and error translation (401/403/404).
- **`Format-DriftReport`** — Creates standardized `DellServerDriftResult` output objects.

### Running Dell iDRAC Tests

```powershell
# Run all Dell iDRAC module tests
Invoke-Pester -Path ./AsBuiltReport.Dell.iDRAC/Tests/

# Run a specific test file
Invoke-Pester -Path ./AsBuiltReport.Dell.iDRAC/Tests/Unit/Compare-DellServerConfig.Tests.ps1
```

### Data Sections Collected

| Section | Redfish Endpoint | Key Properties |
|---------|-----------------|----------------|
| System | `/redfish/v1/Systems/System.Embedded.1` | Model, SerialNumber, Processors, Memory |
| BIOS | `.../Bios` | All BIOS attributes (BootMode, SysProfile, etc.) |
| Firmware | `/redfish/v1/UpdateService/FirmwareInventory` | Component name, version, updateable |
| Storage | `.../Storage` | Controllers, drives, volumes, RAID config |
| Network | `.../NetworkAdapters` | Adapters, ports, link status, MAC |
| Memory | `.../Memory` | DIMMs, capacity, type, speed, manufacturer |
| Power | `/redfish/v1/Chassis/.../Power` | PSUs, wattage, efficiency, consumption |
| Thermal | `/redfish/v1/Chassis/.../Thermal` | Temperatures, fans, health status |
| iDRAC | `/redfish/v1/Managers/iDRAC.Embedded.1` | Firmware, model, network config |

## AsBuiltReport.Dell.PowerStore Module

A separate PowerShell module for collecting Dell PowerStore storage array configuration via REST API and detecting drift between arrays.

### Module Structure (`AsBuiltReport.Dell.PowerStore/`)

```
AsBuiltReport.Dell.PowerStore/
├── AsBuiltReport.Dell.PowerStore.psd1   # Module manifest
├── AsBuiltReport.Dell.PowerStore.psm1   # Auto-loads Public/ + Private/
├── AsBuiltReport.Dell.PowerStore.json   # Report config (InfoLevels, HealthCheck)
├── Src/
│   ├── Public/
│   │   ├── Invoke-AsBuiltReport.Dell.PowerStore.ps1  # PScribo report renderer
│   │   ├── Get-PowerStoreConfig.ps1          # Collect config via REST API
│   │   └── Compare-PowerStoreConfig.ps1      # Drift detection
│   └── Private/
│       ├── Invoke-PowerStoreRequest.ps1      # Authenticated REST helper
│       └── Format-PowerStoreDriftReport.ps1  # Drift formatting helper
└── Tests/
    └── Unit/
        ├── Invoke-AsBuiltReport.Dell.PowerStore.Tests.ps1
        ├── Get-PowerStoreConfig.Tests.ps1
        └── Compare-PowerStoreConfig.Tests.ps1
```

### Public Functions

- **`Invoke-AsBuiltReport.Dell.PowerStore`** — PScribo report renderer. Renders sections for Cluster, Appliances, Volumes, Hosts, Protection, Network, Hardware, File Systems, Replication, Software. Auto-generates drift analysis when multiple targets are provided.
- **`Get-PowerStoreConfig`** — Collects configuration from PowerStore REST API: cluster info, appliances, volumes, hosts/host groups, protection policies, snapshot rules, network (IP/Ethernet/FC ports), hardware (nodes/drives), NAS servers, file systems, replication (remote systems/sessions/rules), software versions.
- **`Compare-PowerStoreConfig`** — Drift detection between arrays. Compares volumes, protection policies, replication RPO rules, hardware drive firmware, software versions, and cluster settings.

### Running Dell PowerStore Tests

```powershell
Invoke-Pester -Path ./AsBuiltReport.Dell.PowerStore/Tests/
Invoke-Pester -Path ./AsBuiltReport.Dell.PowerStore/Tests/Unit/Compare-PowerStoreConfig.Tests.ps1
```

### Data Sections Collected

| Section | REST Endpoint | Key Properties |
|---------|--------------|----------------|
| Cluster | `/api/version/cluster` | Name, capacity, data reduction, NTP/DNS |
| Appliances | `/api/version/appliance` | Model, service tag, node count |
| Volumes | `/api/version/volume` | Name, size, state, type, replication |
| Hosts | `/api/version/host` | Name, OS type, initiators |
| Protection | `/api/version/protection_policy` | Policies, snapshot rules |
| Network | `/api/version/eth_port`, `fc_port` | Ethernet/FC ports, IP addresses |
| Hardware | `/api/version/node`, `drive` | Nodes, drives, firmware |
| File Systems | `/api/version/file_system`, `nas_server` | NAS servers, file systems |
| Replication | `/api/version/replication_session` | Remote systems, sessions, RPO rules |
| Software | `/api/version/software_installed` | Version, build, release date |

## Branch and PR Workflow

- All pull requests target the `dev` branch (not `master`).
- Update `CHANGELOG.md` with added/changed/fixed/removed entries following [Keep a Changelog](https://keepachangelog.com/) conventions.
- CI runs on push/PR via GitHub Actions: Pester tests (`.github/workflows/Pester.yml`) and PSScriptAnalyzer (`.github/workflows/PSScriptAnalyzer.yml`).
