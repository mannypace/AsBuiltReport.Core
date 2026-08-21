# Design Decisions & Context

This document captures the architectural decisions, design rationale, and project context for the Dell modules in this repository. It serves as a living reference for future development.

## Project Context

### Why These Modules Exist

The AsBuiltReport ecosystem has 36+ report modules but had no coverage for Dell PowerEdge server hardware (iDRAC) or Dell PowerStore storage arrays. The only Dell module was `AsBuiltReport.DellEMC.VxRail` (HCI-specific). A community `AsBuiltReport.DellEMC.PowerStore` repo existed but was an empty skeleton with zero code since 2022.

These modules were built to fill that gap for internal use — they are **not being backported** to the upstream AsBuiltReport organisation.

### Repository: `mannypace/AsBuiltReport.Core`

Branch: `claude/extend-repo-capabilities-pu8r7` (targets `dev`)

## Architecture Decisions

### ADR-001: Separate Modules, Same Repo

**Decision:** Create standalone PowerShell modules (`AsBuiltReport.Dell.iDRAC`, `AsBuiltReport.Dell.PowerStore`) as separate directories within the AsBuiltReport.Core repo, rather than adding Dell-specific code to Core itself.

**Rationale:**
- Core is the generic framework — adding vendor-specific functions violates its purpose
- Separate modules can be independently versioned, imported, and tested
- Each module has its own `.psd1` manifest, test suite, and README
- Follows the same pattern as every other AsBuiltReport module (just co-located in one repo for convenience)

**Trade-off:** Modules live in the Core repo instead of their own repos. This simplifies development but means they can't be published independently to PSGallery without extracting them first.

### ADR-002: Dual-Mode Operation

**Decision:** Every module provides both PScribo report rendering (`Invoke-AsBuiltReport.*`) AND standalone data collection/comparison functions (`Get-*Config`, `Compare-*Config`).

**Rationale:**
- Report generation via `New-AsBuiltReport` is useful for formal documentation deliverables
- Standalone functions are useful for ad-hoc queries, scripting, CI/CD checks, and piping to `Export-Csv` or `Format-Table`
- The `Invoke-AsBuiltReport.*` function calls `Get-*Config` and `Compare-*Config` internally — no code duplication

**Usage patterns:**
```powershell
# Formal report
New-AsBuiltReport -Report Dell.iDRAC -Target '10.0.0.1' -Credential $cred -Format HTML

# Ad-hoc query
Get-DellServerConfig -Target '10.0.0.1' -Credential $cred -Section BIOS | Select BIOS

# Drift check in a script
Compare-DellServerConfig -ReferenceConfig $gold -DifferenceConfig $target |
    Where-Object Section -eq 'BIOS' | Export-Csv drift.csv
```

### ADR-003: Direct REST API, Not Dell PowerShell Modules

**Decision:** Both modules use direct REST API calls (`Invoke-RestMethod`) via private helper functions, rather than depending on Dell's official PowerShell modules (e.g., `Dell.PowerStore` from PSGallery).

**Rationale:**
- **iDRAC:** No official Dell PowerShell module exists for Redfish — RACADM requires local installation and produces text output that needs parsing. Redfish returns structured JSON natively.
- **PowerStore:** The official `Dell.PowerStore` module (v1.2.0.107) exists but is a compiled DLL with naming conflicts (`Get-Volume`, `Get-Host` clash with Windows built-ins). Direct REST calls avoid the dependency and conflict issues.
- Direct REST gives full control over error handling, SSL bypass, and response parsing
- No external module dependencies beyond `AsBuiltReport.Core` and `PScribo`

**Trade-off:** We must maintain endpoint knowledge ourselves rather than relying on Dell's SDK. If Dell changes their API significantly, we update `Invoke-RedfishRequest` / `Invoke-PowerStoreRequest` rather than just bumping a module version.

### ADR-004: Pin Dependencies via Manifest, Don't Fork

**Decision:** Declare module dependencies with minimum version requirements in the `.psd1` manifest rather than forking vendor modules into the repo.

**Rationale:**
- Forking creates maintenance burden — must track and merge every upstream update
- `RequiredModules` with `ModuleVersion` pins to a minimum version while allowing newer compatible releases
- Standard pattern used across the AsBuiltReport ecosystem (Core pins PScribo to `0.11.1`)
- Users install dependencies normally via `Install-Module`

```powershell
# Example from manifest
RequiredModules = @(
    @{ ModuleName = 'AsBuiltReport.Core'; ModuleVersion = '1.5.0' }
)
```

### ADR-005: SSL Certificate Bypass as Default Workflow

**Decision:** Both modules include `-SkipCertificateCheck` with handling for both PowerShell 5.1 and 7+.

**Rationale:**
- iDRAC management interfaces almost universally use self-signed certificates
- PowerStore arrays in lab/non-production environments often do too
- PowerShell 5.1 requires a `TrustAllCertsPolicy` type workaround; PS 7+ has native `SkipCertificateCheck`
- The parameter is opt-in (switch), not default — production environments with proper certs don't need it

### ADR-006: Drift Detection Design

**Decision:** Drift detection compares a single reference (baseline) config against one or more difference configs, outputting typed result objects (`DellServerDriftResult` / `PowerStoreDriftResult`).

**Rationale:**
- Single-baseline pattern is the most natural for "golden config" compliance checking
- Typed output objects enable pipeline filtering: `$drift | Where-Object Section -eq 'BIOS'`
- `-IncludeEqual` switch lets users see what's matching too (useful for audit evidence)
- `-Section` parameter allows focused comparison without collecting/comparing everything

**Comparison strategies by data type:**
- **Flat settings** (BIOS, cluster config): Property-by-property string comparison
- **Named collections** (firmware, volumes, policies): Index by name, compare matching items, flag missing/extra
- **Ordered collections** (PSUs, DIMMs): Compare by position index
- **Versions** (firmware, software): String comparison of version numbers
- **Capacity** (PowerStore cluster): Percentage threshold (>5% difference triggers drift)

### ADR-007: InfoLevel Controls

**Decision:** Report sections respect `InfoLevel` settings from the report JSON config: `0` = disabled, `1` = summary, `2` = detailed.

**Rationale:**
- Consistent with the AsBuiltReport ecosystem convention
- BIOS section in particular benefits from this — `InfoLevel 1` shows ~8 key settings, `InfoLevel 2` dumps every BIOS attribute (can be 200+ settings)
- Users can disable sections they don't care about to keep reports focused

### ADR-008: Auto Drift Analysis in Reports

**Decision:** When `Invoke-AsBuiltReport.Dell.*` receives multiple targets, it automatically appends a "Configuration Drift Analysis" section comparing all targets against the first as baseline.

**Rationale:**
- Multi-target reports are the natural place for drift analysis
- First target as baseline is a simple, predictable convention
- Drift results are grouped by section for readability in the rendered document
- Zero configuration required — just pass multiple targets

## Data Section Reference

### iDRAC Redfish Endpoints

| Section | Endpoint | Notes |
|---------|----------|-------|
| System | `/redfish/v1/Systems/System.Embedded.1` | Singleton |
| BIOS | `.../Bios` | Attributes sub-object contains all settings |
| Firmware | `/redfish/v1/UpdateService/FirmwareInventory` | Collection, each member fetched individually |
| Storage | `.../Storage` | Nested: controllers → drives + volumes |
| Network | `.../NetworkAdapters` | Nested: adapters → ports |
| Memory | `.../Memory` | Collection of DIMMs |
| Power | `/redfish/v1/Chassis/.../Power` | PowerSupplies + PowerControl arrays |
| Thermal | `/redfish/v1/Chassis/.../Thermal` | Temperatures + Fans arrays |
| iDRAC | `/redfish/v1/Managers/iDRAC.Embedded.1` | Nested: EthernetInterfaces |

### PowerStore REST Endpoints

| Section | Endpoint | Notes |
|---------|----------|-------|
| Cluster | `/api/version/cluster` | Returns array, take first |
| Appliances | `/api/version/appliance` | One per chassis |
| Volumes | `/api/version/volume` | Can be large collection |
| Hosts | `/api/version/host` | Plus `/host_group` |
| Protection | `/api/version/protection_policy` | Plus `/snapshot_rule` |
| Network | `/api/version/eth_port` | Plus `/fc_port`, `/ip_pool_address` |
| Hardware | `/api/version/node` | Plus `/drive` |
| File Systems | `/api/version/nas_server` | Plus `/file_system` |
| Replication | `/api/version/replication_session` | Plus `/remote_system`, `/replication_rule` |
| Software | `/api/version/software_installed` | Version and build info |

## Future Modules (Discussed, Not Built)

Prioritised by current workload relevance:

1. **F5 BIG-IP** — HA pair config collection via iControl REST API, drift detection between nodes (would catch ConfigSync gaps like `user_alert.conf` not syncing)
2. **BIOS Compliance Profiles** — Extension to Dell iDRAC module: define golden config JSON and validate servers against it (useful for safety-critical AHS servers where hyper-threading must be disabled)
3. **Commvault Environment Report** — Storage policies, DDB utilization, MediaAgent config, incomplete copy detection via Commvault REST API
4. **Dell PowerVault Storage** — ME4/ME5 controller/disk/volume config (relevant for vSphere 9 SRA compatibility checks)
5. **VMware vSphere Pre-Upgrade Baseline** — Focused diff tool for vSphere 8→9 migrations

## Keeping This Document Updated

This document should be updated when:

- A new module is added to the repo
- A significant design decision is made or changed
- An ADR is superseded (mark the old one as superseded, add the new one)
- Future module ideas are built or deprioritised

**Convention:** New ADRs get the next sequential number (ADR-009, ADR-010, etc.) and are appended to the Architecture Decisions section. Never delete or renumber existing ADRs — if a decision is reversed, add a new ADR that references and supersedes the old one.
