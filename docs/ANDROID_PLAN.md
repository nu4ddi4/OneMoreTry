# Android APK 프리뷰

Android용 APK는 [GitHub 프리릴리스](https://github.com/nu4ddi4/OneMoreTry/releases?q=android-v)에서 받습니다. APK는 Android 7.0 이상의 64비트 ARM 휴대폰용이며 가로 화면에서 실행됩니다.

## 조작

프리뷰 3에서는 왼쪽 아래의 화살표 사이로 손가락을 밀어 좌우 이동과 오르내리기를 하고, 오른쪽 **점프**를 눌러 도약합니다. 이동이나 등반 버튼과 점프를 동시에 누를 수 있습니다. 오른쪽 위의 **다시하기**와 **일시정지**를 사용합니다. 플레이 중 Android 뒤로가기 또는 앱 전환 시 일시정지합니다.

일시정지 화면에서 **체크포인트부터**를 누르면 마지막 체크포인트에서 다시 시작합니다. 진동, 버튼 크기와 투명도도 여기서 변경합니다. 게임패드는 방향 패드와 왼쪽 스틱으로 이동하며 A로 점프, X로 다시하기, Start로 일시정지합니다.

## 업데이트

프리뷰 1을 설치했다면 처음 한 번 최신 APK를 같은 앱 위에 설치하세요. 프리뷰 2부터는 새 Android APK를 자동으로 확인하고 다운로드합니다. 타이틀 화면에서 Android 설치 확인 화면이 열립니다. 취소했다면 타이틀의 **업데이트 → 설치**에서 다시 열 수 있습니다. 자동 확인과 다운로드는 **업데이트 → 자동 업데이트**에서 끌 수 있습니다.

프리뷰 3에서는 업데이트 창을 닫아도 앱을 실행하는 동안 다운로드가 계속됩니다. 타이틀에서 진행률을 보거나 업데이트 창에서 **다운로드 취소**를 누르세요. 일시적인 연결 실패는 최대 세 번 재시도합니다. Android 설치 화면에서 취소하면 검증된 파일로 다시 설치를 시도할 수 있습니다.

## 빌드

Godot 4.6.3, OpenJDK와 Android SDK의 Platform Tools 및 Build Tools가 필요합니다. Godot 편집기 설정의 Android 경로에 JDK와 SDK 위치를 각각 지정하세요.

```sh
python3 tools/fetch_templates.py --platform android
mkdir -p build/android
godot --headless --editor --import --quit
godot --headless --export-release 'Android Preview' build/android/OneMoreTry-unsigned.apk
```

`zipalign -P 16`과 `apksigner`로 APK를 정렬하고 서명합니다. 프리뷰 패키지 ID는 `io.github.nu4ddi4.onemoretry.preview`입니다. 이 패키지를 이후에도 업데이트하려면 같은 서명키를 사용하고 버전 코드를 높여야 합니다. `export_presets.cfg`의 Android 버전과 `project.godot`의 `config/android_update_version`을 같이 갱신하세요. 키와 암호는 저장소 밖에 보관하세요.

## 프리뷰 배포

Build Tools의 `zipalign`, `apksigner`, `aapt`를 PATH에 추가합니다. 기존 키 파일 `onemoretry-preview.p12`와 암호 파일 `store-password`는 기본적으로 `~/.local/share/onemoretry/android-preview/`에서 읽습니다. 다른 디렉터리는 `--key-dir`로 지정합니다. 새 키로 교체하면 기존 앱을 업데이트할 수 없습니다.

- `python3 tools/android_preview.py`로 APK와 SHA-256 파일을 생성합니다. 패키지 ID, 버전, 권한과 프리뷰 2의 서명 인증서를 검사합니다.
- 배포할 때는 깨끗한 `platform/android-preview` 브랜치의 최신 커밋에서 `python3 tools/android_preview.py --publish`를 사용합니다. GitHub CLI로 초안을 만들고 다운로드 파일 해시와 소스 커밋이 일치할 때만 프리릴리스를 공개합니다. 실패 시 기존 초안과 파일을 먼저 확인합니다.

## 기기 확인

- 프리뷰 2에서 기록을 만든 후 프리뷰 3을 덮어 설치해 기록과 설정, 버전 표시, 업데이트 후 캐시 정리를 확인합니다.
- 16:9, 20:9, 노치가 있는 기기에서 크기 세 단계와 투명도, 진동 설정을 바꾸고 재시작 후에도 유지되는지 확인합니다.
- 좌우 드래그와 점프를 동시에 누르고, 사슬에서 오르내립니다. 이동 중 앱 전환 후 계속을 눌러 입력이 남지 않는지 확인합니다.
- 체크포인트에서 재시작하면 사망이 한 번 집계되는지, 낙사와 함정 발동 시 효과가 정상인지 확인합니다. 게임패드로 메뉴와 게임을 조작합니다.
- 프리뷰 3 이후 새 버전에서 창 닫기, 뒤로가기, 다운로드 취소, 네트워크 단절과 재연결, 설치 취소와 재시도를 확인합니다. 플레이 중에는 설치 화면이 뜨지 않아야 합니다.

[Godot Android 내보내기 가이드](https://docs.godotengine.org/en/4.6/tutorials/export/exporting_for_android.html)
