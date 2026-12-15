; Clash of Clanker — NSIS Per-User Windows Installer (LZMA solid compression)
!include "MUI2.nsh"

!ifndef APP_VERSION
  !define APP_VERSION "0.0.0-dev"
!endif
!ifndef APP_FILE_VERSION
  !define APP_FILE_VERSION "0.0.0.0"
!endif
!ifndef STAGE_DIR
  !define STAGE_DIR "..\dist\ClashOfClanker"
!endif
!ifndef OUT_FILE
  !define OUT_FILE "..\dist\ClashOfClanker-Setup.exe"
!endif

Name "Clash of Clanker ${APP_VERSION}"
OutFile "${OUT_FILE}"
InstallDir "$LOCALAPPDATA\ClashOfClanker"
InstallDirRegKey HKCU "Software\ClashOfClanker" "InstallDir"
RequestExecutionLevel user
SetCompressor /SOLID lzma
Unicode True
VIProductVersion "${APP_FILE_VERSION}"
VIAddVersionKey "ProductName" "Clash of Clanker"
VIAddVersionKey "CompanyName" "parm2006"
VIAddVersionKey "FileDescription" "Clash of Clanker Windows Installer"
VIAddVersionKey "FileVersion" "${APP_FILE_VERSION}"
VIAddVersionKey "ProductVersion" "${APP_VERSION}"
VIAddVersionKey "LegalCopyright" "Copyright (C) parm2006 (GNU GPL v3)"

!ifdef ICON_FILE
  !define MUI_ICON "${ICON_FILE}"
  !define MUI_UNICON "${ICON_FILE}"
!endif

!define MUI_ABORTWARNING
!define MUI_FINISHPAGE_RUN "$INSTDIR\ClashOfClanker.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Launch Clash of Clanker"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_LICENSE "${STAGE_DIR}\LICENSE"
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "English"

Section "Clash of Clanker" SecMain
  SetOutPath "$INSTDIR"
  ; Note: config.ini is not in STAGE_DIR, so upgrades preserve existing user calibration/settings!
  File /r "${STAGE_DIR}\*.*"

  ; Start Menu & Desktop shortcuts
  CreateDirectory "$SMPROGRAMS\Clash of Clanker"
  CreateShortcut "$SMPROGRAMS\Clash of Clanker\Clash of Clanker.lnk" "$INSTDIR\ClashOfClanker.exe"
  CreateShortcut "$SMPROGRAMS\Clash of Clanker\Uninstall Clash of Clanker.lnk" "$INSTDIR\Uninstall.exe"
  CreateShortcut "$DESKTOP\Clash of Clanker.lnk" "$INSTDIR\ClashOfClanker.exe"

  ; Register per-user uninstaller in Windows Installed Apps
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  WriteRegStr HKCU "Software\ClashOfClanker" "InstallDir" "$INSTDIR"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ClashOfClanker" "DisplayName" "Clash of Clanker"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ClashOfClanker" "DisplayVersion" "${APP_VERSION}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ClashOfClanker" "Publisher" "parm2006"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ClashOfClanker" "DisplayIcon" "$INSTDIR\ClashOfClanker.exe"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ClashOfClanker" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ClashOfClanker" "NoModify" 1
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ClashOfClanker" "NoRepair" 1
SectionEnd

Section "Uninstall"
  Delete "$DESKTOP\Clash of Clanker.lnk"
  RMDir /r "$SMPROGRAMS\Clash of Clanker"
  RMDir /r "$INSTDIR\bin"
  RMDir /r "$INSTDIR\OCRimages"
  RMDir /r "$INSTDIR\pinch_test"
  Delete "$INSTDIR\ClashOfClanker.exe"
  Delete "$INSTDIR\ClashOfClankerVisualizer.exe"
  Delete "$INSTDIR\LICENSE"
  Delete "$INSTDIR\Uninstall.exe"
  ; Remove folder if empty (keeps user's config.ini if they want to preserve calibration)
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ClashOfClanker"
  DeleteRegKey HKCU "Software\ClashOfClanker"
SectionEnd
