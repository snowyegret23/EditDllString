[한국어](README_ko.md) | **English**

# EditDllString

Export string literals from managed .NET DLLs, translate them in CSV, then write a separate DLL. Supports Unity Mono assemblies such as `Assembly-CSharp.dll`, not native or IL2CPP binaries.

## Usage

Download and extract the [Windows x64 ZIP](https://github.com/snowyegret23/EditDllString/releases/latest).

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
