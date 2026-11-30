param(
    [Parameter(Mandatory)][ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+$')][string]$Version,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [string]$DotNet = 'dotnet'
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$output = (Resolve-Path -LiteralPath $OutputDirectory).Path
$stage = Join-Path $output ('EditDllString-publish-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $stage | Out-Null
try {
    & $DotNet publish (Join-Path $repo 'EditDllString.csproj') -c Release -r win-x64 --self-contained true '-p:PublishSingleFile=true' '-p:IncludeNativeLibrariesForSelfExtract=true' '-p:DebugType=None' -o $stage
    if ($LASTEXITCODE -ne 0) { throw 'Windows publish failed.' }

    $exe = Join-Path $stage 'EditDllString.exe'
    $zip = Join-Path $output "EditDllString-v$Version-win-x64.zip"
    $licenses = Join-Path $stage 'licenses'
    Copy-Item -LiteralPath (Join-Path $repo 'licenses') -Destination $licenses -Recurse
    # Use the license and notices from the actual runtime pack selected by restore.
    $assets = Get-Content -LiteralPath (Join-Path $repo 'obj/project.assets.json') -Raw | ConvertFrom-Json -AsHashtable
    $runtimePack = 'Microsoft.NETCore.App.Runtime.win-x64'
    $runtime = $assets.project.frameworks.Values.downloadDependencies |
        Where-Object { $_.name -eq $runtimePack } | Select-Object -First 1
    if ($runtime.version -notmatch '^\[([^,]+),\s*\1\]$') { throw 'Could not determine the bundled .NET runtime version.' }
    $relativePack = Join-Path $runtimePack.ToLowerInvariant() $Matches[1]
    $packRoot = $assets.packageFolders.Keys | ForEach-Object { Join-Path $_ $relativePack } |
        Where-Object { Test-Path -LiteralPath (Join-Path $_ 'LICENSE.TXT') } | Select-Object -First 1
    if (!$packRoot) { throw 'Could not find the license for the bundled .NET runtime.' }
    Copy-Item -LiteralPath (Join-Path $packRoot 'LICENSE.TXT') -Destination (Join-Path $licenses 'dotnet-LICENSE.txt')
    Copy-Item -LiteralPath (Join-Path $packRoot 'THIRD-PARTY-NOTICES.TXT') -Destination (Join-Path $licenses 'dotnet-THIRD-PARTY-NOTICES.txt')
    $sourceNote = Join-Path $stage 'SOURCE.txt'
    "Corresponding source: https://github.com/snowyegret23/EditDllString/tree/v$Version" |
        Set-Content -LiteralPath $sourceNote -Encoding utf8
    $files = @($exe, $licenses, $sourceNote) + @('README.md', 'README_ko.md', 'LICENSE' | ForEach-Object { Join-Path $repo $_ })
    Compress-Archive -LiteralPath $files -DestinationPath $zip -Force
    $smoke = Join-Path $stage 'smoke'
    Expand-Archive -LiteralPath $zip -DestinationPath $smoke
    foreach ($required in 'LICENSE', 'README_ko.md', 'SOURCE.txt', 'licenses/CsvHelper.txt', 'licenses/Mono.Cecil.txt',
        'licenses/dotnet-LICENSE.txt', 'licenses/dotnet-THIRD-PARTY-NOTICES.txt') {
        if (!(Test-Path -LiteralPath (Join-Path $smoke $required) -PathType Leaf)) { throw "Missing from ZIP: $required" }
    }
    $actual = & (Join-Path $smoke 'EditDllString.exe') --version
    if ($LASTEXITCODE -ne 0 -or $actual -cne $Version) { throw "Expected packaged version $Version, got $actual." }
    $sha = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    "$sha  $([IO.Path]::GetFileName($zip))" | Set-Content -LiteralPath "$zip.sha256" -Encoding ascii
}
finally {
    $resolved = (Resolve-Path -LiteralPath $stage).Path
    if ([IO.Path]::GetDirectoryName($resolved) -eq $output -and
        [IO.Path]::GetFileName($resolved) -match '^EditDllString-publish-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
