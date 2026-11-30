# EditDllString

Export managed .NET DLL string literals to CSV, translate them, and build a separate patched DLL. This works with Unity Mono assemblies such as `Assembly-CSharp.dll`. Native and IL2CPP binaries are not supported.

1. Copy `config.example.ini` to `config.ini` and set the DLL and output paths. Relative paths are resolved from the INI directory. `ASSEMBLY_DIR` is optional.
2. Export: `EditDllString -e --config config.ini`.
3. Fill in `NewText` and save as UTF-8 CSV. Leave it blank to keep the original. Do not change `Text` or `Location`.
4. Import: `EditDllString -i --config config.ini`. Replace the game DLL with the output only after backing up the original and testing the translation.

Without `--config` the tool looks for `config.ini` next to the executable. From a checkout with the .NET 8 SDK, use `dotnet run -- -e --config config.ini` (or `-i`).

`Location` identifies a specific string instruction, including in overloaded methods and nested types. Older four-column CSVs still work when each translated row matches exactly one instruction. Re-export if a row is ambiguous or if a game update changes the original. No DLL is written when no text changes. Import does not rewrite strong-named, mixed-mode, or multi-module assemblies.

Run the CLI round-trip tests with `dotnet restore` followed by `pwsh -File tests/roundtrip.ps1`.

Use `--han-only` with export to keep only strings containing Han characters, including Japanese kanji. Before replacing a DLL, run `EditDllString -i --config config.ini --check` to validate the CSV without writing an output file.

## Releases

The Windows x64 ZIP includes a self-contained executable and an example INI file. Extract it before running. To publish a new release, increase `<Version>` in `EditDllString.csproj` and merge to `main`. Pushes without a version increase run tests only.
