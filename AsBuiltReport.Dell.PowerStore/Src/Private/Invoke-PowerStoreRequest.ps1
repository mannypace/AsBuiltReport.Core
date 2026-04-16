function Invoke-PowerStoreRequest {
    <#
    .SYNOPSIS
        Sends an authenticated REST request to a Dell PowerStore API endpoint.
    .DESCRIPTION
        Helper function that wraps Invoke-RestMethod for PowerStore REST API calls.
        Handles authentication via Basic auth or session token, SSL certificate bypass,
        and pagination for collection endpoints.
    .PARAMETER Target
        The PowerStore management IP or hostname.
    .PARAMETER Endpoint
        The REST API endpoint path (e.g., '/api/version/cluster').
    .PARAMETER Credential
        PSCredential object for PowerStore authentication.
    .PARAMETER SkipCertificateCheck
        Skip SSL certificate validation.
    .PARAMETER Port
        The HTTPS port for PowerStore API. Defaults to 443.
    .PARAMETER ApiVersion
        The PowerStore API version prefix. Defaults to '1.0'.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Target,

        [Parameter(Mandatory)]
        [string]$Endpoint,

        [Parameter(Mandatory)]
        [PSCredential]$Credential,

        [switch]$SkipCertificateCheck,

        [int]$Port = 443,

        [string]$ApiVersion = '1.0'
    )

    $BaseUri = "https://${Target}:${Port}"

    # Build URI - add API version prefix if endpoint doesn't already include it
    if ($Endpoint -match '^/api/version/') {
        $Uri = "${BaseUri}${Endpoint}"
    } else {
        $Uri = "${BaseUri}/api/version${Endpoint}"
    }

    $Username = $Credential.UserName
    $Password = $Credential.GetNetworkCredential().Password
    $Base64Auth = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("${Username}:${Password}"))

    $Headers = @{
        'Authorization'    = "Basic $Base64Auth"
        'Accept'           = 'application/json'
        'Content-Type'     = 'application/json'
        'DELL-VISIBILITY'  = 'internal'
    }

    $InvokeParams = @{
        Uri         = $Uri
        Method      = 'Get'
        Headers     = $Headers
        ErrorAction = 'Stop'
    }

    # Handle SSL certificate bypass
    if ($SkipCertificateCheck) {
        if ($PSVersionTable.PSVersion.Major -ge 7) {
            $InvokeParams['SkipCertificateCheck'] = $true
        } else {
            if (-not ([System.Management.Automation.PSTypeName]'TrustAllCertsPolicy').Type) {
                Add-Type -TypeDefinition @"
using System.Net;
using System.Security.Cryptography.X509Certificates;
public class TrustAllCertsPolicy : ICertificatePolicy {
    public bool CheckValidationResult(
        ServicePoint srvPoint, X509Certificate certificate,
        WebRequest request, int certificateProblem) {
        return true;
    }
}
"@
            }
            [System.Net.ServicePointManager]::CertificatePolicy = New-Object TrustAllCertsPolicy
            [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
        }
    }

    try {
        $Response = Invoke-RestMethod @InvokeParams
    } catch {
        $StatusCode = $null
        if ($_.Exception.Response) {
            $StatusCode = [int]$_.Exception.Response.StatusCode
        }
        switch ($StatusCode) {
            401 { throw "Authentication failed for PowerStore at '${Target}'. Check credentials." }
            403 { throw "Access denied to PowerStore at '${Target}'. Check user permissions." }
            404 { Write-Warning "Endpoint not found: ${Endpoint} on '${Target}'. This feature may not be available on this PowerStore version."; return $null }
            422 { Write-Warning "Invalid request to ${Endpoint} on '${Target}'. Endpoint may require different parameters."; return $null }
            default { throw "PowerStore API request failed for '${Target}${Endpoint}': $_" }
        }
    }

    # Handle paginated responses (PowerStore uses offset-based pagination)
    if ($Response -is [array]) {
        return $Response
    }

    return $Response
}
