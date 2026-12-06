param(
    [string]$DotNet = 'dotnet',
    [string]$PackagedExe
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$DotNet = (Get-Command $DotNet -CommandType Application).Source
if ($PackagedExe) { $PackagedExe = (Resolve-Path -LiteralPath $PackagedExe).Path }
$repo = Split-Path $PSScriptRoot -Parent
$temp = [IO.Path]::GetTempPath()
$dir = Join-Path $temp ("EditDllString-test-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $dir | Out-Null
function Run-DotNet([int]$Expected, [string[]]$Arguments) {
    & $DotNet @Arguments
    if ($LASTEXITCODE -ne $Expected) { throw "Expected exit $Expected; got $LASTEXITCODE ($Arguments)" }
}
function Run([int]$Expected, [string[]]$Arguments) {
    if ($PackagedExe) {
        $names = 'DOTNET_ROOT', 'DOTNET_ROOT_X64', 'DOTNET_MULTILEVEL_LOOKUP'
        $old = @{}
        foreach ($name in $names) { $old[$name] = [Environment]::GetEnvironmentVariable($name, 'Process') }
        try {
            $env:DOTNET_ROOT = Join-Path $dir 'missing-runtime'
            $env:DOTNET_ROOT_X64 = $env:DOTNET_ROOT
            $env:DOTNET_MULTILEVEL_LOOKUP = '0'
            & $PackagedExe @Arguments
            if ($LASTEXITCODE -ne $Expected) { throw "Expected packaged CLI exit $Expected; got $LASTEXITCODE ($Arguments)" }
        }
        finally {
            foreach ($name in $names) { [Environment]::SetEnvironmentVariable($name, $old[$name], 'Process') }
        }
    } else {
        Run-DotNet $Expected (@($tool) + $Arguments)
    }
}
function Check($Condition, $Message) {
    if (!$Condition) { throw $Message }
}
try {
    $fixture = Join-Path $dir 'Fixture.csproj'
    Set-Content $fixture '<Project Sdk="Microsoft.NET.Sdk"><PropertyGroup><TargetFramework>net10.0</TargetFramework></PropertyGroup></Project>'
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
        public static string Hiragana() => "\u3042";
        public static string Katakana() => "\u30AB";
        public static string HalfwidthKana() => "\uFF76";
        public static string SupplementaryKana() => "\U0001B132";
        public static string Hangul() => "\uD55C\uAE00";
        public static string Jamo() => "\u1112\u1161\u11AB";
        public static string CompatibilityJamo() => "\u3131";
        public static string HalfwidthHangul() => "\uFFA1";
        public static string Marks() => "\u30FC\u30FB";
        public static string Quote() => "first, \"quoted\"\nsecond";
    }
}
'@
    Run-DotNet 0 @('build', $fixture, '-c', 'Release', '-o', (Join-Path $dir 'build'))
    if (!$PackagedExe) {
        $toolDir = Join-Path $dir 'tool'
        Run-DotNet 0 @('build', (Join-Path $repo 'EditDllString.csproj'), '-c', 'Release', '--no-restore', '-o', $toolDir)
        $tool = Join-Path $toolDir 'EditDllString.dll'
        $config = (Get-Content -LiteralPath (Join-Path $toolDir 'EditDllString.runtimeconfig.json') -Raw | ConvertFrom-Json).runtimeOptions
        Check ($config.tfm -ceq 'net10.0' -and $config.framework.name -ceq 'Microsoft.NETCore.App' -and
            $config.framework.version -match '^10\.0\.\d+$') 'Expected a framework-dependent .NET 10.0 build.'
    }
    $csv = Join-Path $dir 'strings with spaces.csv'
    $output = Join-Path $dir 'translated.dll'
    $source = Join-Path $dir 'build/Fixture.dll'
    $original = (Get-FileHash $source).Hash
    $files = @('--input', $source, '--csv', $csv)
    $import = @('-i') + $files + @('--output', $output)
    $check = @('-i', '--check') + $files
    Run 2 @('-e')
    Run 2 @('-e', '--input', '--csv', $csv)
    Run 2 (@('-e') + $files + @('--input', $source))
    Run 2 (@('-i') + $files)
    Run 2 (@('-e') + $files + @('--output', $output))
    Run 2 ($check + @('--output', $output))
    Run 2 @('-e', '--config', 'config.ini')
    Push-Location -LiteralPath $dir
    try {
        Run 0 @('-e', '--input', 'build/Fixture.dll', '--csv', 'strings with spaces.csv', '--assembly-dir', 'build')
    }
    finally { Pop-Location }
    $rows = @(Import-Csv $csv)
    Check ($rows.Count -eq 15) 'Nested string missing.'
    Check (@($rows.Location | Sort-Object -Unique).Count -eq 15) 'Locations not unique.'
    Check ($rows[-1].Text -ceq "first, `"quoted`"`nsecond") 'Quoted multiline string not preserved.'
    Run 0 $import
    Check (!(Test-Path $output)) 'No-op import wrote a DLL.'
    Run 0 @('-e', '--chinese', '--input', $source, '--csv', (Join-Path $dir 'han.csv'))
    $han = @(Import-Csv (Join-Path $dir 'han.csv'))
    Check ($han.Count -eq 1 -and $han[0].MethodName -eq 'Han') 'Han-only export missed a supplementary character or kept Latin text.'
    Check ($han[0].Location -ceq ($rows | Where-Object MethodName -eq 'Han').Location) 'Filtered export changed the instruction location.'
    function Test-Filter($Flag, $ExpectedMethods) {
        $filteredCsv = Join-Path $dir "$Flag.csv"
        Run 0 @('-e', $Flag, '--input', $source, '--csv', $filteredCsv)
        $filtered = @(Import-Csv $filteredCsv)
        $actual = ($filtered.MethodName | Sort-Object) -join ','
        $expected = ($ExpectedMethods | Sort-Object) -join ','
        Check ($actual -ceq $expected) "$Flag matched [$actual] instead of [$expected]."
        foreach ($row in $filtered) {
            Check ($row.Location -ceq ($rows | Where-Object MethodName -ceq $row.MethodName).Location) "$Flag changed an instruction location."
        }
    }
    Test-Filter '--chinese' @('Han')
    Test-Filter '--japanese' @('Han', 'Hiragana', 'Katakana', 'HalfwidthKana', 'SupplementaryKana')
    Test-Filter '--korean' @('Hangul', 'Jamo', 'CompatibilityJamo', 'HalfwidthHangul')
    Run 2 (@('-e', '--han-only') + $files)
    Run 2 (@('-e', '--japanese', '--korean') + $files)
    Run 2 ($check + @('--chinese'))
    $translations = @('하나', '둘', '첫 번째', '두 번째', '한자', "쉼표, `"인용`"`n改行")
    for ($i = 0; $i -lt $rows.Count; $i++) { $rows[$i].NewText = $translations[$i % $translations.Count] + " $i" }
    [array]::Reverse($rows)
    $rows | Export-Csv $csv -NoTypeInformation -Encoding utf8
    Run 0 $check
    Check (!(Test-Path $output)) 'Dry run wrote an output DLL.'
    Run 2 (@('-e', '--check') + $files)
    Run 0 $import
    Check ((Get-FileHash $source).Hash -eq $original) 'Original DLL was modified.'
    $hash = (Get-FileHash $output).Hash
    Run 0 @('--export', '--input', $output, '--csv', (Join-Path $dir 'verified.csv'))
    $actual = @{}
    Import-Csv (Join-Path $dir 'verified.csv') | ForEach-Object { $actual[$_.Location] = $_.Text }
    foreach ($row in $rows) {
        Check ($actual[$row.Location] -ceq $row.NewText) "Wrong translation at $($row.Location)."
    }
    $rows[0].Text = 'stale'
    $rows | Export-Csv $csv -NoTypeInformation -Encoding utf8
    Run 1 $import
    Run 1 $check
    Check ((Get-FileHash $output).Hash -eq $hash) 'Invalid import changed output.'
    Set-Content $csv @('ClassName,MethodName,Text,NewText,Location', 'Strings,One,Repeat,"unterminated')
    Run 1 $import
    Check ((Get-FileHash $output).Hash -eq $hash) 'Malformed CSV changed output.'
    $legacy = [pscustomobject]@{ClassName='Strings'; MethodName='One'; Text='Repeat'; NewText='ambiguous'}
    $legacy | Export-Csv $csv -NoTypeInformation -Encoding utf8
    Run 1 $import
    $legacy.ClassName = 'Nested'
    $legacy.MethodName = 'Quote'
    $legacy.Text = "first, `"quoted`"`nsecond"
    $legacy | Export-Csv $csv -NoTypeInformation -Encoding utf8
    Run 0 $import
    Run 1 (@('-i') + $files + @('--output', $source))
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
