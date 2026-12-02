# 성경 앱 APK 빌드 메뉴얼

이 폴의 파일들로 APK를 만드는 방법을 설명합니다.

---

## 1. 폴 구성 (현재 상태)

```
C:\Temp\workspace\Bible_app\
├── bible_app\          ← ★ 앱 소스 (이것만 있으면 빌드 가능)
│   ├── lib\            ← Dart 소스 코드
│   ├── assets\         ← 성경/주석/찬송가/사전 데이터 (빌드에 포함됨)
│   ├── android\        ← Android 빌드 설정 + 서명 키스토어
│   └── pubspec.yaml    ← 프로젝트 설정
├── data\               ← 성경/주석 원본 데이터 (백업용, 빌드에는 불필요)
├── icon\               ← 앱 아이콘 원본 (백업용)
├── .git\               ← 소스 버전 이력 (복구용)
└── APK_BUILD_MANUAL.md ← 이 파일
```

> `bible_app\BUILD_MANUAL.md`는 이전 PC(다른 사용자 환경)에서 작성된 파일이라
> 경로가 다릅니다. 이 메뉴얼을 기준으로 하세요.

---

## 2. 필요한 프로그램

| 프로그램 | 이 PC의 위치 | 확인 방법 |
|---|---|---|
| Flutter SDK | `C:\Utils\flutter` | `C:\Utils\flutter\bin\flutter.bat --version` |
| Java (JDK) | Flutter 연동용으로 설치된 것 사용 | 빌드 시 자동 사용 |
| Android SDK | Flutter에 설정된 것 사용 | `flutter doctor` |

Flutter 설치를 확인하려면 Git Bash(또는 명령 프롬프트)에서:

```bash
C:/Utils/flutter/bin/flutter.bat doctor
```

---

## 3. APK 빌드 절차

### 3-1. Git Bash를 열고 프로젝트 폴로 이동

```bash
cd /c/Temp/workspace/Bible_app/bible_app
```

### 3-2. 일반 빌드 전 버전 라벨 갱신

새 APK를 만들 때는 저장소 루트에서 먼저 버전 라벨을 갱신한 뒤 프로젝트 폴로 돌아옵니다.

```bash
cd /c/Temp/workspace/Bible_app
python bump_version.py
cd bible_app
```

> 버전 라벨은 설정 화면의 `(YYYYMMDD.vN)`에 표시되며, 카운터는 저장소 루트의
> `apk_build_counter.txt`에 저장됩니다. 이미 이번 변경에 맞게 갱신했다면 다시 실행하지 않습니다.

### 3-3. 빌드 실행 (2026-11-15 성공 확인)

다음은 현재 PC의 Git Bash에서 실제로 성공한 명령입니다. 버전 라벨 갱신 후 그대로 실행하세요.

```bash
export PATH="$PATH:/c/Windows/System32/WindowsPowerShell/v1.0"
env 'PROGRAMFILES(X86)=C:\Program Files (x86)' "/c/Utils/flutter/bin/flutter.bat" build apk --release --android-skip-build-dependency-validation
```

> - `env 'PROGRAMFILES(X86)=C:\Program Files (x86)'`는 Git Bash에서 해당 환경 변수가
>   없다는 오류를 방지합니다. 일반 CMD/PowerShell이 아니라 **Git Bash용 명령**입니다.
> - `--android-skip-build-dependency-validation` 플래그는 **꼭 필요**합니다.
>   현재 프로젝트의 Gradle 8.4가 Flutter가 요구하는 최소 8.14보다 낮아 버전 검사에서
>   빌드가 막히므로, Android Gradle Plugin/Kotlin을 바꾸지 않는 범위에서 이 검사만 생략합니다.
> - 첫 빌드는 4~8분, 이후 변경분만 다시 빌드하면 2~4분 걸립니다.

### 3-4. 결과물 확인 및 파일명 규칙

빌드 성공 메시지:
```
√ Built build\app\outputs\flutter-apk\app-release.apk
```

생성된 APK:
```
C:\Temp\workspace\Bible_app\bible_app\build\app\outputs\flutter-apk\app-release.apk
```

이 APK를 폰으로 옮겨 설치하거나, 작업 폴 루트로 복사해 보관합니다.

**★ APK 파일명에는 반드시 빌드 버전을 넣습니다** (2026-11-15 사용자 지정):

```
Bible_app_<날짜>_v<번호>_<아키텍처>.apk
```

예시:
```
Bible_app_20261115_v4_arm64.apk    ← 최신 폰용 (arm64-v8a)
Bible_app_20261115_v4_armv7.apk    ← 구형 32비트 폰용 (armeabi-v7a)
```

버전은 3-2의 `bump_version.py` 출력 `(YYYYMMDD.vN)`에서 괄호와 점을
언더스코어로 바꾼 값을 사용합니다. 어느 APK가 몇 번 빌드인지 헷갈리지 않도록
이 규칙을 지킵니다.

ARM64 + ARMV7 두 종류만 만들 때는 다음 명령을 사용합니다 (x86_64는 제외):

```bash
export PATH="$PATH:/c/Windows/System32/WindowsPowerShell/v1.0"
env 'PROGRAMFILES(X86)=C:\Program Files (x86)' "/c/Utils/flutter/bin/flutter.bat" build apk --release --split-per-abi --target-platform android-arm64,android-arm --android-skip-build-dependency-validation
```

출력: `app-arm64-v8a-release.apk`, `app-armeabi-v7a-release.apk`

---

## 4. 서명(Keystore) 정보

릴리즈 APK는 이미 서명 설정이 되어 있습니다.

| 항목 | 값 |
|---|---|
| 키스토어 파일 | `bible_app\android\app\bible_release.jks` (깃에 포함됨) |
| Key alias | `bible_release` |
| storePassword / keyPassword | `bible2026keystore` |
| 패키지명 (applicationId) | `kr.juchoi.holybible` |

> 같은 키스토어로 빌드해야 앱 업데이트(덮어쓰기 설치)가 가능합니다.
> 이 파일이나 비밀번호를 바꾸면 기존 설치자가 업데이트할 수 없게 되므로 그대로 유지하세요.

---

## 5. 소스를 잘못 지웠을 때 복구 (.git 활용)

소스 폴 `bible_app`이 깨지거나 파일을 잘못 지운 경우, `.git`의 이력에서 복구할 수 있습니다.

```bash
cd /c/Temp/workspace/Bible_app

# 마지막 커밋 상태로 되돌리기 (수정분은 사라짐)
git checkout -- bible_app

# 특정 파일만 복구
git checkout -- bible_app/lib/models/verse.dart

# 저장된 커밋 목록 보기
git log --oneline
```

---

## 6. 코드를 수정한 뒤 다시 빌드할 때

1. 새 빌드면 3-2로 버전 라벨을 갱신하고, 3-3의 빌드 명령을 그대로 실행합니다.
2. `pubspec.yaml`을 건드렸다면(패키지 추가/제거) 먼저:
   ```bash
   /c/Utils/flutter/bin/flutter.bat pub get
   ```
3. 빌드가 이상하게 실패하면 초기화 후 재빌드:
   ```bash
   /c/Utils/flutter/bin/flutter.bat clean
   ```
   (clean 후에는 첫 빌드처럼 시간이 더 걸립니다)

---

## 7. 폰에 설치하는 방법

1. USB로 폰을 연결하고 폰에서 **개발자 옵션 → USB 디버깅**을 켭니다.
2. 또는 APK 파일을 폰으로 복사(카톡/이메일/USB)한 뒤, 폰에서 파일을 열어 설치합니다.
   (설치 시 "출처를 알 수 없는 앱 설치" 허용 필요)
3. 패키지명이 `kr.juchoi.holybible`이므로, 이전 버전(다른 패키지명) 앱과는 별개의 앱으로 설치됩니다.

---

## 8. 문제 해결

| 증상 | 해결 |
|---|---|
| `flutter 명령을 찾을 수 없음` | 경로를 `C:\Utils\flutter\bin\flutter.bat` 전체로 지정 |
| PowerShell 관련 오류 | `export PATH="$PATH:/c/Windows/System32/WindowsPowerShell/v1.0"` 실행 후 재시도 |
| `%PROGRAMFILES(X86)% environment variable not found.` | Git Bash에서 3-3처럼 `env 'PROGRAMFILES(X86)=C:\Program Files (x86)'`를 Flutter 명령 앞에 추가 |
| `Gradle 8.4`가 Flutter 최소 요구 `8.14`보다 낮다는 오류 | `--android-skip-build-dependency-validation` 플래그를 붙인 3-3 명령 사용 |
| Gradle 메모리 오류 | 이미 `android\gradle.properties`에 `-Xmx4g` 설정됨 |
| 빌드는 됐는데 변경 내용이 반영 안 됨 | `flutter clean` 후 재빌드 |
| 로그의 `kotlin metadata 'e:'` 줄 | 무시필도 없는 경고. 빌드 결과에 영향 없음 |

---

## 9. 스트롱 성경(.sdb) 띄어쓰기 교정 파이프라인 (2026-12-02 추가)

`.sdb`는 형태소 단위 저장이라 `그 때 에`처럼 표시되는 문제가 있다. 두 단계로 교정한다.

### 1단계: 일반 성경 기준 복구 (`fix_strong_spacing.py`)
형태소를 공백 없이 이어붙인 문자열이 일반 성경(.bdb)의 부분 문자열이면 올바른 띄어쓰기로 태그를 재배치.
```bash
python fix_strong_spacing.py          # dry-run
python fix_strong_spacing.py --apply  # 적용 (태그 수 불변 검증 내장)
```

### 2단계: 잔여 절 퍼지 교정 (`fix_strong_spacing_fuzzy.py`)
1단계에서 못 고친 절(개역개정S 기준 약 3,850절)을 대상으로, Strong 태그 유지 + 띄어쓰기만 교정.
1) 개역한글과 일치하면 그쪽 띄어쓰기 이전 → 2) 개역개정과 글자 유사도 0.9 이상이면 difflib 정렬로 이전
(기준 문구의 문장부호는 정렬 전 제거 — 쉼표 때문에 공백이 사라지는 것 방지) → 3) 나머지는 조사 규칙 적용.
```bash
python fix_strong_spacing_fuzzy.py --apply   # 개역개정S만 처리. 개역한글S/KJVS는 미적용
```

### 3단계: 형태소 낱부 사전 분할 (`fix_strong_spacing_dict.py`)
형태소가 '아브라함이또이류되'처럼 여러 단어가 붙어 있어 1·2단계에서 못 고른 절을,
개역개정/개역한글 본문에서 뽑은 단어 사전(약 7.4만 개)으로 최장 일치 분할해
공백만 삽입한다. 인접 형태소 병합(태그 재배치)도 수행. 분할이 불확실한 경우
('의사/의자' 오인, '에서부터' 등)는 원문 그대로 둔다.
```bash
python fix_strong_spacing_dict.py --apply
```

### 주의사항
- **원본 백업**: `data/strong_sdb_backup/` — 교정 전 반드시 백업해 둘 것.
- **태그 수 불변**: 두 스크립트 모두 실행 전후 Strong 태그 수가 같아야 정상 (개역개정S: 404,538개).
- **실수 복구법**: 작업 중 DB를 잘못 덮어썼을 때는 기존 APK에서 복원 가능.
  APK 안의 `assets/flutter_assets/assets/bible/` 경로에 URL 인코딩된 파일명으로 들어 있다:
  ```python
  import zipfile, urllib.parse
  z = zipfile.ZipFile("Bible_app_YYYYMMDD_vN_arm64.apk")
  p = "assets/flutter_assets/assets/bible/" + urllib.parse.quote("개역개정_Strong.sdb")
  open("recovered.sdb","wb").write(z.read(p))
  ```

### 교훈 (2026-12-02 실측)
- **사전은 개역개정·개역한글 두 본문만 쓸 것.** 역본(새번역 등)을 사전에 넣으면
  '네아내의' → '네아 내의'처럼 다른 역본의 한자어 조각('내의') 때문에 잘못 끊는다.
- 1글자 분할 허용(ONE_CHAR)은 그/두/세/내/네/나/저/이 뿐. '으로부터' 등
  붙여 쓰는 조합과 '의사/의자' 오인은 분할 금지 처리.
- 잔여 미분할(약 1,600종)은 사전에 없는 조합이라 원문 그대로 두는 게
  '틀리게 끊는 것'보다 낫다.
