[English](README.md) | **한국어**

# EditDllString

관리형 .NET DLL의 문자열 리터럴을 CSV로 내보내 번역한 뒤, 별도 DLL로 저장합니다. `Assembly-CSharp.dll` 같은 Unity Mono 어셈블리를 지원합니다. 네이티브 DLL과 IL2CPP 바이너리는 지원하지 않습니다.

## 사용법

[Windows x64 ZIP](https://github.com/snowyegret23/EditDllString/releases/latest)을 내려받아 압축을 풉니다. ZIP에는 실행에 필요한 런타임이 포함되어 있습니다.

소스에서 빌드하려면 .NET 10 SDK가 필요합니다. `dotnet EditDllString.dll`로 실행하려면 .NET 10 런타임이 필요합니다.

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

## 면책 및 상표 고지

이 프로젝트는 Unity Technologies 또는 그 계열사의 후원을 받지 않으며, 이들과 제휴 관계가 없습니다. Unity는 미국 및 기타 지역에서 Unity Technologies 또는 그 계열사의 상표 또는 등록상표입니다.

이 소프트웨어는 보증 없이 있는 그대로 제공됩니다. 관계 법령이 허용하는 범위에서 사용자는 소프트웨어를 본인의 책임으로 사용하며, 사용 방법과 그 결과에 대한 책임을 집니다.
