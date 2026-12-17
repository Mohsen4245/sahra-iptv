@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0"
set "LOG=%~dp0build.log"
echo Sahra build started %date% %time% > "%LOG%"

where flutter >> "%LOG%" 2>&1
if errorlevel 1 (
  echo FLUTTER_NOT_FOUND >> "%LOG%"
  echo Flutter was not found in PATH. See build.log
  pause
  exit /b 1
)

if not exist app\pubspec.yaml (
  echo Creating Android project...
  call flutter create --org com.nassar --project-name nassar --platforms=android app >> "%LOG%" 2>&1
)

copy /Y src\pubspec.yaml app\pubspec.yaml >> "%LOG%" 2>&1
if exist app\lib rmdir /S /Q app\lib
xcopy /Y /E /I src\lib app\lib >> "%LOG%" 2>&1
copy /Y src\AndroidManifest.xml app\android\app\src\main\AndroidManifest.xml >> "%LOG%" 2>&1
xcopy /Y /E /I src\res app\android\app\src\main\res >> "%LOG%" 2>&1
copy /Y src\build.gradle.kts app\android\app\build.gradle.kts >> "%LOG%" 2>&1
if exist key.properties copy /Y key.properties app\android\key.properties >> "%LOG%" 2>&1
if exist app\test rmdir /S /Q app\test

pushd app
echo Getting packages...
call flutter pub get >> "%LOG%" 2>&1
echo Building APK + AAB, this takes a few minutes...
call flutter build apk --release >> "%LOG%" 2>&1
call flutter build appbundle --release >> "%LOG%" 2>&1
popd

if exist app\build\app\outputs\flutter-apk\app-release.apk (
  copy /Y app\build\app\outputs\flutter-apk\app-release.apk "%~dp0Sahra-IPTV.apk" >nul
  if exist app\build\app\outputs\bundle\release\app-release.aab copy /Y app\build\app\outputs\bundle\release\app-release.aab "%~dp0Sahra-IPTV.aab" >nul
  echo BUILD_OK >> "%LOG%"
  echo Done. Sahra-IPTV.apk is next to this file.
) else (
  echo BUILD_FAILED >> "%LOG%"
  echo Build failed. See build.log
)
pause
