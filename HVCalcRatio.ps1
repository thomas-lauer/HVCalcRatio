[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [Alias("Name", "ComputerName", "ClusterName", "HostName")]
    [string]$TargetName,

    [Parameter(Mandatory = $false)]
    [string]$OutputPath = (Join-Path -Path (Get-Location) -ChildPath ("HVCalcRatio_{0:yyyyMMdd_HHmmss}.json" -f (Get-Date)))
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Get-TargetType {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    try {
        $null = Get-Cluster -Name $Name -ErrorAction Stop
        return "Cluster"
    }
    catch {
        return "Host"
    }
}

function Get-ResolvedHosts {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    $targetType = Get-TargetType -Name $Name

    if ($targetType -eq "Cluster") {
        $clusterNodes = Get-ClusterNode -Cluster $Name -ErrorAction Stop |
            Select-Object -ExpandProperty Name

        if (-not $clusterNodes) {
            throw "Im Cluster '$Name' wurden keine Nodes gefunden."
        }

        return [PSCustomObject]@{
            TargetType = "Cluster"
            ClusterName = $Name
            Hosts      = @($clusterNodes)
        }
    }

    return [PSCustomObject]@{
        TargetType = "Host"
        ClusterName = $null
        Hosts      = @($Name)
    }
}

function Get-HyperVHostRatio {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$HyperVHost
    )

    $processorInfo = Get-CimInstance -ClassName Win32_Processor -ComputerName $HyperVHost -Property NumberOfCores, NumberOfLogicalProcessors
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -ComputerName $HyperVHost
    $vms = Get-VM -ComputerName $HyperVHost

    $physicalCores = ($processorInfo.NumberOfCores | Measure-Object -Sum).Sum
    $logicalCores = ($processorInfo.NumberOfLogicalProcessors | Measure-Object -Sum).Sum
    $virtualCores = ($vms.ProcessorCount | Measure-Object -Sum).Sum

    if (-not $virtualCores) {
        $virtualCores = 0
    }

    $memTotalGB = [math]::Round($os.TotalVisibleMemorySize / 1MB, 2)
    $memFreeGB = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
    $memFreePct = if ($os.TotalVisibleMemorySize -gt 0) {
        [math]::Round(($os.FreePhysicalMemory / $os.TotalVisibleMemorySize) * 100, 2)
    }
    else {
        0
    }

    $ratioPhysical = if ($physicalCores -gt 0) {
        [math]::Round($virtualCores / $physicalCores, 2)
    }
    else {
        0
    }

    $ratioLogical = if ($logicalCores -gt 0) {
        [math]::Round($virtualCores / $logicalCores, 2)
    }
    else {
        0
    }

    [PSCustomObject]@{
        HostName                      = $HyperVHost
        PhysicalCores                 = $physicalCores
        LogicalCores                  = $logicalCores
        VirtualCores                  = $virtualCores
        RatioPhysicalToVirtual        = "1:{0}" -f $ratioPhysical
        RatioLogicalToVirtual         = "1:{0}" -f $ratioLogical
        RatioPhysicalToVirtualNumeric = $ratioPhysical
        RatioLogicalToVirtualNumeric  = $ratioLogical
        VMCount                       = @($vms).Count
        MemoryTotalGB                 = $memTotalGB
        MemoryFreeGB                  = $memFreeGB
        MemoryFreePct                 = $memFreePct
        RecommendationLogical         = "Konservativer Richtwert: 1:8"
        CollectedAt                   = (Get-Date).ToString("o")
    }
}

function Write-HostSummary {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$HostData
    )

    Write-Host ""
    Write-Host ("Host: {0}" -f $HostData.HostName) -ForegroundColor Cyan
    Write-Host ("Physische Cores : {0}" -f $HostData.PhysicalCores) -ForegroundColor Yellow
    Write-Host ("Logische Cores  : {0}" -f $HostData.LogicalCores) -ForegroundColor Yellow
    Write-Host ("Virtuelle Cores : {0}" -f $HostData.VirtualCores) -ForegroundColor Yellow
    Write-Host ("VMs             : {0}" -f $HostData.VMCount)
    Write-Host ("Ratio physisch  : {0}" -f $HostData.RatioPhysicalToVirtual)
    Write-Host ("Ratio logisch   : {0}" -f $HostData.RatioLogicalToVirtual)
    Write-Host ("Freier RAM      : {0} GB von {1} GB ({2}%)" -f $HostData.MemoryFreeGB, $HostData.MemoryTotalGB, $HostData.MemoryFreePct)
}

function Get-SummaryObject {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$HostResults,

        [Parameter(Mandatory = $true)]
        [string]$TargetName,

        [Parameter(Mandatory = $true)]
        [string]$TargetType
    )

    $sumPhysical = ($HostResults.PhysicalCores | Measure-Object -Sum).Sum
    $sumLogical = ($HostResults.LogicalCores | Measure-Object -Sum).Sum
    $sumVirtual = ($HostResults.VirtualCores | Measure-Object -Sum).Sum
    $sumVmCount = ($HostResults.VMCount | Measure-Object -Sum).Sum
    $sumMemTotal = [math]::Round(($HostResults.MemoryTotalGB | Measure-Object -Sum).Sum, 2)
    $sumMemFree = [math]::Round(($HostResults.MemoryFreeGB | Measure-Object -Sum).Sum, 2)
    $sumMemFreePct = if ($sumMemTotal -gt 0) {
        [math]::Round(($sumMemFree / $sumMemTotal) * 100, 2)
    }
    else {
        0
    }

    $ratioPhysical = if ($sumPhysical -gt 0) {
        [math]::Round($sumVirtual / $sumPhysical, 2)
    }
    else {
        0
    }

    $ratioLogical = if ($sumLogical -gt 0) {
        [math]::Round($sumVirtual / $sumLogical, 2)
    }
    else {
        0
    }

    [PSCustomObject]@{
        TargetName                    = $TargetName
        TargetType                    = $TargetType
        HostCount                     = @($HostResults).Count
        VMCount                       = $sumVmCount
        PhysicalCores                 = $sumPhysical
        LogicalCores                  = $sumLogical
        VirtualCores                  = $sumVirtual
        RatioPhysicalToVirtual        = "1:{0}" -f $ratioPhysical
        RatioLogicalToVirtual         = "1:{0}" -f $ratioLogical
        RatioPhysicalToVirtualNumeric = $ratioPhysical
        RatioLogicalToVirtualNumeric  = $ratioLogical
        MemoryTotalGB                 = $sumMemTotal
        MemoryFreeGB                  = $sumMemFree
        MemoryFreePct                 = $sumMemFreePct
        RecommendationLogical         = "Konservativer Richtwert: 1:8"
        CollectedAt                   = (Get-Date).ToString("o")
    }
}

try {
    $resolvedTarget = Get-ResolvedHosts -Name $TargetName
    $hostResults = foreach ($hyperVHost in $resolvedTarget.Hosts) {
        Get-HyperVHostRatio -HyperVHost $hyperVHost
    }

    foreach ($hostResult in $hostResults) {
        Write-HostSummary -HostData $hostResult
    }

    $summary = Get-SummaryObject -HostResults $hostResults -TargetName $TargetName -TargetType $resolvedTarget.TargetType

    Write-Host ""
    Write-Host "Gesamtauswertung" -ForegroundColor Green
    Write-Host ("Ziel            : {0} ({1})" -f $summary.TargetName, $summary.TargetType) -ForegroundColor Green
    Write-Host ("Hosts           : {0}" -f $summary.HostCount) -ForegroundColor Green
    Write-Host ("VMs             : {0}" -f $summary.VMCount) -ForegroundColor Green
    Write-Host ("Physische Cores : {0}" -f $summary.PhysicalCores) -ForegroundColor Green
    Write-Host ("Logische Cores  : {0}" -f $summary.LogicalCores) -ForegroundColor Green
    Write-Host ("Virtuelle Cores : {0}" -f $summary.VirtualCores) -ForegroundColor Green
    Write-Host ("Ratio physisch  : {0}" -f $summary.RatioPhysicalToVirtual) -ForegroundColor Green
    Write-Host ("Ratio logisch   : {0}" -f $summary.RatioLogicalToVirtual) -ForegroundColor Green
    Write-Host ("Freier RAM      : {0} GB von {1} GB ({2}%)" -f $summary.MemoryFreeGB, $summary.MemoryTotalGB, $summary.MemoryFreePct) -ForegroundColor Green

    $jsonDocument = [PSCustomObject]@{
        ScriptName   = "HVCalcRatio"
        ScriptVersion = "1.0.0"
        Target       = [PSCustomObject]@{
            Name       = $TargetName
            Type       = $resolvedTarget.TargetType
            ClusterName = $resolvedTarget.ClusterName
            Hosts      = @($resolvedTarget.Hosts)
        }
        Summary      = $summary
        Hosts        = @($hostResults)
        GeneratedAt  = (Get-Date).ToString("o")
        GeneratedBy  = $env:COMPUTERNAME
    }

    $outputDirectory = Split-Path -Path $OutputPath -Parent
    if ($outputDirectory -and -not (Test-Path -Path $outputDirectory)) {
        $null = New-Item -Path $outputDirectory -ItemType Directory -Force
    }

    $jsonDocument | ConvertTo-Json -Depth 6 | Set-Content -Path $OutputPath -Encoding UTF8

    Write-Host ""
    Write-Host ("JSON-Datei erstellt: {0}" -f $OutputPath) -ForegroundColor Magenta
}
catch {
    Write-Error $_.Exception.Message
    exit 1
}
