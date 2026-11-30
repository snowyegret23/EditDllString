# EditDllString

Export string literals from managed .NET DLLs, translate them in CSV, then write a separate DLL. Supports Unity Mono assemblies such as `Assembly-CSharp.dll`, not native or IL2CPP binaries.

Download and extract the [Windows x64 ZIP](https://github.com/snowyegret23/EditDllString/releases/latest), then run these commands in PowerShell:

```powershell
.\EditDllString.exe -e --input Assembly-CSharp.dll --csv strings.csv
.\EditDllString.exe -i --input Assembly-CSharp.dll --csv strings.csv --check
.\EditDllString.exe -i --input Assembly-CSharp.dll --csv strings.csv --output Assembly-CSharp.ko.dll
```

After export, fill in `NewText` and save as UTF-8 CSV. A blank translation keeps the original. Do not edit `Text` or `Location`. The check command validates your CSV without writing a DLL. Back up the game DLL before replacing it with the translated copy.

Choose at most one export filter:
- `--chinese`: strings containing Han ideographs (including kanji).
- `--japanese`: strings containing hiragana, katakana (including halfwidth), or Han ideographs. Han-only Chinese text also matches.
- `--korean`: strings containing Hangul syllables or jamo. Hanja-only strings do not match.

- `--assembly-dir` adds a folder to search for assembly dependencies.
- Relative paths are interpreted from your current directory. Quote paths with spaces.
- Version 2 replaces `config.ini` with command-line paths. Existing CSVs can still be imported if each translated row identifies exactly one string.
- Import does not rewrite strong-named, mixed-mode, or multi-module assemblies.

In v3, use `--chinese` in place of `--han-only` in existing export scripts.

## Development

With the .NET 8 SDK, use `dotnet run --` in place of `.\EditDllString.exe`. Run `dotnet restore` and then `pwsh -File tests/roundtrip.ps1` for the CLI tests. To publish, raise `<Version>` in `EditDllString.csproj` on `main` and let GitHub Actions test and package it. Other pushes do not publish releases.
