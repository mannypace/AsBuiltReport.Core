function Invoke-RedfishRequest {
    <#
    .SYNOPSIS
        Sends an authenticated REST request to a Dell iDRAC Redfish API endpoint.
    .DESCRIPTION
        Helper function that wraps Invoke-RestMethod for Redfish API calls.
        Handles authentication, SSL certificate bypass for self-signed iDRAC certs,
        and pagination for collection endpoints that return @odata.nextLink.
    .PARAMETER Target
        The iDRAC hostname or IP address.
    .PARAMETER Endpoint
        The Redfish API endpoint path (e.g., '/redfish/v1/Systems/System.Embedded.1').
    .PARAMETER Credential
        PSCredential object for iDRAC authentication.
    .PARAMETER SkipCertificateCheck
        Skip SSL certificate validation (common for self-signed iDRAC certs).
    .PARAMETER Port
        The HTTPS port for iDRAC. Defaults to 443.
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

        [int]$Port = 443
    )

    $BaseUri = "https://${Target}:${Port}"
    $Uri = "${BaseUri}${Endpoint}"

    $Username = $Credential.UserName
    $Password = $Credential.GetNetworkCredential().Password
    $Base64Auth = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("${Username}:${Password}"))

    $Headers = @{
        'Authorization' = "Basic $Base64Auth"
        'Accept'        = 'application/json'
        'Content-Type'  = 'application/json'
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
            # PowerShell 5.1 workaround for self-signed certificates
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
            401 { throw "Authentication failed for iDRAC at '${Target}'. Check credentials." }
            403 { throw "Access denied to iDRAC at '${Target}'. Check user permissions." }
            404 { Write-Warning "Endpoint not found: ${Endpoint} on '${Target}'. This feature may not be supported by this iDRAC version."; return $null }
            default { throw "Redfish request failed for '${Target}${Endpoint}': $_" }
        }
    }

    # Handle paginated collection responses
    $AllMembers = @()
    if ($Response.'Members@odata.count' -and $Response.Members) {
        $AllMembers += $Response.Members
        while ($Response.'Members@odata.nextLink' -or $Response.'@odata.nextLink') {
            $NextLink = if ($Response.'Members@odata.nextLink') { $Response.'Members@odata.nextLink' } else { $Response.'@odata.nextLink' }
            $InvokeParams['Uri'] = "${BaseUri}${NextLink}"
            try {
                $Response = Invoke-RestMethod @InvokeParams
                if ($Response.Members) {
                    $AllMembers += $Response.Members
                }
            } catch {
                Write-Warning "Failed to retrieve next page: ${NextLink}"
                break
            }
        }
        # Replace Members with full collection
        $Response | Add-Member -MemberType NoteProperty -Name 'Members' -Value $AllMembers -Force
    }

    return $Response
}
