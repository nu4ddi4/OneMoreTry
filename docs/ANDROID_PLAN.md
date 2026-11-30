# Android APK 프리뷰

Android용 APK는 [GitHub 프리릴리스](https://github.com/nu4ddi4/OneMoreTry/releases/tag/android-v0.8.1-preview.2)에서 받습니다. APK는 Android 7.0 이상의 64비트 ARM 휴대폰용이며 가로 화면에서 실행됩니다.

## 조작

화면 왼쪽 화살표로 좌우 이동과 오르내리기를 하고, 오른쪽 **점프**를 눌러 도약합니다. 이동이나 등반 버튼과 점프를 동시에 누를 수 있습니다. 오른쪽 위의 **다시하기**와 **일시정지**를 사용합니다. 플레이 중 Android 뒤로가기 또는 앱 전환 시 일시정지합니다.

## 업데이트

프리뷰 1을 설치했다면 처음 한 번 프리뷰 2 APK를 같은 앱 위에 설치하세요. 프리뷰 2부터는 새 Android APK를 자동으로 확인하고 다운로드합니다. 타이틀 화면에서 Android 설치 확인 화면이 열립니다. 취소했다면 타이틀의 **업데이트 → 설치**에서 다시 열 수 있습니다. 자동 확인과 다운로드는 **업데이트 → 자동 업데이트**에서 끌 수 있습니다.

## 빌드

Godot 4.6.3, OpenJDK와 Android SDK의 Platform Tools 및 Build Tools가 필요합니다. Godot 편집기 설정의 Android 경로에 JDK와 SDK 위치를 각각 지정하세요.

```sh
python3 tools/fetch_templates.py --platform android
mkdir -p build/android
godot --headless --editor --import --quit
godot --headless --export-release 'Android Preview' build/android/OneMoreTry-unsigned.apk
```

`zipalign -P 16`과 `apksigner`로 APK를 정렬하고 서명합니다. 프리뷰 패키지 ID는 `io.github.nu4ddi4.onemoretry.preview`입니다. 이 패키지를 이후에도 업데이트하려면 같은 서명키를 사용하고 버전 코드를 높여야 합니다. `export_presets.cfg`의 Android 버전과 `project.godot`의 `config/android_update_version`을 같이 갱신하세요. 키와 암호는 저장소 밖에 보관하세요.

## 기기 확인

휴대폰에서 시작, 이동하며 점프하기, 사슬 오르내리기, 뒤로가기·앱 전환 후 복귀를 확인합니다. 버튼이나 HUD가 가려지면 기기와 화면 방향을 함께 기록합니다.

[Godot Android 내보내기 가이드](https://docs.godotengine.org/en/4.6/tutorials/export/exporting_for_android.html)
