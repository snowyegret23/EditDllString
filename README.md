**English** | [한국어](README_ko.md)

# EditDllString

Export string literals from managed .NET DLLs, translate them in CSV, then write a separate DLL. Supports Unity Mono assemblies such as `Assembly-CSharp.dll`, not native or IL2CPP binaries.

## Usage

Download and extract the [Windows x64 ZIP](https://github.com/snowyegret23/EditDllString/releases/latest). It includes the runtime.

Building from source requires the .NET 10 SDK. Running `dotnet EditDllString.dll` requires the .NET 10 runtime.

```powershell
.\EditDllString.exe -e --input Assembly-CSharp.dll --csv strings.csv
```

Fill in `NewText` and save as UTF-8 CSV. Leave `Text` and `Location` unchanged. Blank translations keep the original text.

```powershell
.\EditDllString.exe -i --input Assembly-CSharp.dll --csv strings.csv --output Assembly-CSharp.ko.dll
```

## Options

- `--check`: validate the CSV without writing a DLL. Use instead of `--output`.
- `--assembly-dir <folder>`: add a search path for assembly dependencies.

Choose at most one export filter:

- `--chinese`: Han ideographs, including kanji.
- `--japanese`: hiragana, katakana, or Han ideographs.
- `--korean`: Hangul syllables or jamo.

Import does not support strong-named, mixed-mode, or multi-module assemblies.

## Disclaimer

This project is not sponsored by or affiliated with Unity Technologies or its affiliates. Unity is a trademark or registered trademark of Unity Technologies or its affiliates in the U.S. and elsewhere.

The software is provided as is, without warranty. To the extent permitted by applicable law, you use it at your own risk and are responsible for how you use it and the resulting outcomes.
