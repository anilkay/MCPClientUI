<#
  Packs a published win-x64 folder of the Windows app (WinForms) into an MSIX.

    dotnet publish src/McpClientUI -c Release -r win-x64 --self-contained -o publish/McpClientUI
    ./src/McpClientUI.Msix/build-msix.ps1 -PublishDir publish/McpClientUI -Version 1.2.3 -Output McpClientUI-1.2.3-win-x64.msix

  makeappx.exe comes from the Windows SDK, or from the Microsoft.Windows.SDK.BuildTools NuGet
  package in the local package cache; -MakeAppx gives its path directly.
#>
param(
    [Parameter(Mandatory)] [string] $PublishDir,
    [Parameter(Mandatory)] [string] $Version,
    [Parameter(Mandatory)] [string] $Output,
    [string] $MakeAppx
)
$ErrorActionPreference = 'Stop'

function Find-MakeAppx {
    # The Windows SDK (GitHub's windows runners have it), else the Microsoft.Windows.SDK.BuildTools
    # NuGet package if a restore has put it in the package cache.
    $roots = @((Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'),
               (Join-Path $HOME '.nuget\packages\microsoft.windows.sdk.buildtools'))
    foreach ($root in $roots) {
        $found = Get-ChildItem $root -Recurse -Filter makeappx.exe -ErrorAction SilentlyContinue |
            Where-Object { $_.Directory.Name -eq 'x64' } | Sort-Object FullName -Descending | Select-Object -First 1
        if ($found) { return $found.FullName }
    }
    throw 'makeappx.exe not found: install the Windows SDK, or pass -MakeAppx.'
}

# MSIX versions have four parts; 1.2.3 becomes 1.2.3.0.
$parts = $Version.Split('-')[0].Split('.')
while ($parts.Count -lt 4) { $parts += '0' }
$msixVersion = ($parts[0..3]) -join '.'

$here = $PSScriptRoot
$stage = Join-Path ([IO.Path]::GetTempPath()) ("msix-stage-" + [Guid]::NewGuid().ToString('N'))
try {
    Copy-Item (Resolve-Path $PublishDir).Path $stage -Recurse
    if (-not (Test-Path (Join-Path $stage 'McpClientUI.exe'))) { throw "McpClientUI.exe not found in $PublishDir" }
    Copy-Item (Join-Path $here 'Assets') (Join-Path $stage 'Assets') -Recurse
    (Get-Content (Join-Path $here 'AppxManifest.xml') -Raw).Replace('$VERSION$', $msixVersion) |
        Set-Content (Join-Path $stage 'AppxManifest.xml') -Encoding utf8NoBOM

    $makeappx = if ($MakeAppx) { $MakeAppx } else { Find-MakeAppx }
    $outPath = [IO.Path]::GetFullPath($Output)
    & $makeappx pack /d $stage /p $outPath /o
    if ($LASTEXITCODE -ne 0) { throw "makeappx failed ($LASTEXITCODE)" }
    Write-Host "MSIX $msixVersion -> $outPath"
}
finally {
    Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
}
