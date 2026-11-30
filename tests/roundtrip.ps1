param([string]$DotNet = 'dotnet')
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$DotNet = (Get-Command $DotNet).Source
$repo = Split-Path $PSScriptRoot -Parent
$temp = [IO.Path]::GetTempPath()
$dir = Join-Path $temp ("EditDllString-test-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $dir | Out-Null
function Run([int]$Expected, [string[]]$Arguments) {
    & $DotNet @Arguments
    if ($LASTEXITCODE -ne $Expected) { throw "Expected exit $Expected; got $LASTEXITCODE ($Arguments)" }
}
function Check($Condition, $Message) {
    if (!$Condition) { throw $Message }
}
try {
    $fixture = Join-Path $dir 'Fixture.csproj'
    Set-Content $fixture '<Project Sdk="Microsoft.NET.Sdk"><PropertyGroup><TargetFramework>net8.0</TargetFramework></PropertyGroup></Project>'
    Set-Content (Join-Path $dir 'Fixture.cs') @'
namespace Sample;
public static class Strings
{
    public static string One() => "Repeat";
    public static string One(int n) => "Repeat";
    public static string[] Two() => new[] { "Repeat", "Repeat" };
    public static class Nested
    {
        public static string Han() => "A\U00020000";
        public static string Quote() => "first, \"quoted\"\nsecond";
    }
}
'@
    Run 0 @('build', $fixture, '-c', 'Release', '-o', (Join-Path $dir 'build'))
    Run 0 @('build', (Join-Path $repo 'EditDllString.csproj'), '-c', 'Release', '--no-restore')
    $tool = Join-Path $repo 'bin/Release/net8.0/EditDllString.dll'
    $config = Join-Path $dir 'config.ini'
    $csv = Join-Path $dir 'strings.csv'
    $output = Join-Path $dir 'translated.dll'
    $source = Join-Path $dir 'build/Fixture.dll'
    $original = (Get-FileHash $source).Hash
    function Config($Target, $Csv, $Output) {
        Set-Content $config @('[Paths]', "TARGET_DLL = $Target", "CSV_FILE = $Csv", "EDITED_DLL = $Output")
    }
    Config 'build/Fixture.dll' 'strings.csv' 'translated.dll'
    Run 0 @($tool, '-e', '--config', $config)
    $rows = @(Import-Csv $csv)
    Check ($rows.Count -eq 6) 'Nested string missing.'
    Check (@($rows.Location | Sort-Object -Unique).Count -eq 6) 'Locations not unique.'
    Check ($rows[-1].Text -ceq "first, `"quoted`"`nsecond") 'Quoted multiline string not preserved.'
    Run 0 @($tool, '-i', '--config', $config)
    Check (!(Test-Path $output)) 'No-op import wrote a DLL.'
    Config 'build/Fixture.dll' 'han.csv' 'unused.dll'
    Run 0 @($tool, '-e', '--han-only', '--config', $config)
    $han = @(Import-Csv (Join-Path $dir 'han.csv'))
    Check ($han.Count -eq 1 -and $han[0].MethodName -eq 'Han') 'Han-only export missed a supplementary character or kept Latin text.'
    Check ($han[0].Location -ceq ($rows | Where-Object MethodName -eq 'Han').Location) 'Filtered export changed the instruction location.'
    Config 'build/Fixture.dll' 'strings.csv' 'translated.dll'
    $translations = @('하나', '둘', '첫 번째', '두 번째', '한자', "쉼표, `"인용`"`n改行")
    for ($i = 0; $i -lt $rows.Count; $i++) { $rows[$i].NewText = $translations[$i] }
    [array]::Reverse($rows)
    $rows | Export-Csv $csv -NoTypeInformation -Encoding utf8
    Set-Content $config @('[Paths]', 'TARGET_DLL = build/Fixture.dll', 'CSV_FILE = strings.csv')
    Run 0 @($tool, '-i', '--check', '--config', $config)
    Check (!(Test-Path $output)) 'Dry run wrote an output DLL.'
    Run 2 @($tool, '-e', '--check', '--config', $config)
    Config 'build/Fixture.dll' 'strings.csv' 'translated.dll'
    Run 0 @($tool, '-i', '--config', $config)
    Check ((Get-FileHash $source).Hash -eq $original) 'Original DLL was modified.'
    $hash = (Get-FileHash $output).Hash
    Config 'translated.dll' 'verified.csv' 'unused.dll'
    Run 0 @($tool, '--export', '--config', $config)
    $actual = @{}
    Import-Csv (Join-Path $dir 'verified.csv') | ForEach-Object { $actual[$_.Location] = $_.Text }
    foreach ($row in $rows) {
        Check ($actual[$row.Location] -ceq $row.NewText) "Wrong translation at $($row.Location)."
    }
    Config 'build/Fixture.dll' 'strings.csv' 'translated.dll'
    $rows[0].Text = 'stale'
    $rows | Export-Csv $csv -NoTypeInformation -Encoding utf8
    Run 1 @($tool, '-i', '--config', $config)
    Run 1 @($tool, '-i', '--check', '--config', $config)
    Check ((Get-FileHash $output).Hash -eq $hash) 'Invalid import changed output.'
    Set-Content $csv @('ClassName,MethodName,Text,NewText,Location', 'Strings,One,Repeat,"unterminated')
    Run 1 @($tool, '-i', '--config', $config)
    Check ((Get-FileHash $output).Hash -eq $hash) 'Malformed CSV changed output.'
    $legacy = [pscustomobject]@{ClassName='Strings'; MethodName='One'; Text='Repeat'; NewText='ambiguous'}
    $legacy | Export-Csv $csv -NoTypeInformation -Encoding utf8
    Run 1 @($tool, '-i', '--config', $config)
    $legacy.ClassName = 'Nested'
    $legacy.MethodName = 'Quote'
    $legacy.Text = "first, `"quoted`"`nsecond"
    $legacy | Export-Csv $csv -NoTypeInformation -Encoding utf8
    Run 0 @($tool, '-i', '--config', $config)
    Config 'build/Fixture.dll' 'strings.csv' 'build/Fixture.dll'
    Run 1 @($tool, '-i', '--config', $config)
    Check ((Get-FileHash $source).Hash -eq $original) 'Unsafe path changed the original DLL.'
    Write-Output 'EditDllString round-trip checks passed.'
}
finally {
    $resolved = (Resolve-Path -LiteralPath $dir).Path
    if ([IO.Path]::GetDirectoryName($resolved).TrimEnd('\','/') -eq $temp.TrimEnd('\','/') -and
        [IO.Path]::GetFileName($resolved) -match '^EditDllString-test-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}

# Expected CLI failures are consumed above; report a successful test run to the caller.
exit 0
