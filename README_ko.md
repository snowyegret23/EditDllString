**한국어** | [English](README.md)

# EditDllString

관리형 .NET DLL의 문자열 리터럴을 CSV로 내보내 번역한 뒤, 별도 DLL로 저장합니다. `Assembly-CSharp.dll` 같은 Unity Mono 어셈블리를 지원합니다. 네이티브 DLL과 IL2CPP 바이너리는 지원하지 않습니다.

## 사용법

[Windows x64 ZIP](https://github.com/snowyegret23/EditDllString/releases/latest)을 내려받아 압축을 풉니다.

```powershell
.\EditDllString.exe -e --input Assembly-CSharp.dll --csv strings.csv
```

내보낸 CSV의 `NewText` 열에 번역문을 입력하고 UTF-8로 저장합니다. `Text`와 `Location`은 수정하지 마세요. 번역문을 비워 두면 원문을 유지합니다.

```powershell
.\EditDllString.exe -i --input Assembly-CSharp.dll --csv strings.csv --output Assembly-CSharp.ko.dll
```

## 옵션

- `--check`: DLL을 저장하지 않고 CSV를 검증합니다. `--output` 대신 사용합니다.
- `--assembly-dir <폴더>`: 참조 어셈블리를 찾을 폴더를 추가합니다.

내보내기 필터는 하나만 지정할 수 있습니다.

- `--chinese`: 한자가 포함된 문자열.
- `--japanese`: 히라가나, 가타카나 또는 한자가 포함된 문자열.
- `--korean`: 한글 음절 또는 자모가 포함된 문자열.

강력한 이름으로 서명된 어셈블리, 혼합 모드 어셈블리, 다중 모듈 어셈블리는 가져올 수 없습니다.
