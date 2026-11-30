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
    $files = @($exe) + @('config.example.ini', 'README.md', 'LICENSE' | ForEach-Object { Join-Path $repo $_ })
    Compress-Archive -LiteralPath $files -DestinationPath $zip -Force
    $smoke = Join-Path $stage 'smoke'
    Expand-Archive -LiteralPath $zip -DestinationPath $smoke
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
