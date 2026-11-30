param(
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Before,
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$After
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

function Read-Version([string]$Commit, [bool]$AllowMissing) {
    $raw = git show "${Commit}:EditDllString.csproj"
    if ($LASTEXITCODE -ne 0) { throw "Cannot read EditDllString.csproj at $Commit." }
    $xml = [xml](($raw -join "`n").TrimStart([char]0xFEFF))
    $nodes = $xml.SelectNodes('/Project/PropertyGroup/Version')
    if ($AllowMissing -and $nodes.Count -eq 0) { return }
    if ($nodes.Count -ne 1 -or $nodes[0].InnerText -cnotmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$') {
        throw "Expected exactly one stable x.y.z Version in EditDllString.csproj at $Commit."
    }
    [version]$nodes[0].InnerText
}

if ($Before -eq ('0' * 40)) { return }
$current = Read-Version $After $false
$previous = Read-Version $Before $true
if ($null -eq $previous -or $current -le $previous) { return }

$tags = git tag --list 'v*'
if ($LASTEXITCODE -ne 0) { throw 'Cannot enumerate release tags.' }
foreach ($tag in $tags) {
    if ($tag -cmatch '^v([0-9]+\.[0-9]+\.[0-9]+)$' -and [version]$Matches[1] -ge $current) { return }
}
$current.ToString()
