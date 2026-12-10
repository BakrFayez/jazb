Unicode true
!include "MUI2.nsh"
!include "FileFunc.nsh"
Name "جَذب Jazb"
OutFile "../release/Jazb-1.0.0-x64.exe"
InstallDir "$LOCALAPPDATA\Programs\Jazb"
InstallDirRegKey HKCU "Software\Jazb" "InstallDir"
RequestExecutionLevel user
SetCompressor /SOLID zlib
Icon "icon.ico"
UninstallIcon "icon.ico"
VIProductVersion "1.0.0.0"
VIAddVersionKey /LANG=1025 "ProductName" "جَذب Jazb"
VIAddVersionKey /LANG=1025 "CompanyName" "بكر فايز"
VIAddVersionKey /LANG=1025 "LegalCopyright" "© 2026 بكر فايز — github.com/BakrFayez"
VIAddVersionKey /LANG=1025 "FileDescription" "مثبّت جَذب Jazb"
VIAddVersionKey /LANG=1025 "FileVersion" "1.0.0"
!define MUI_ICON "icon.ico"
!define MUI_UNICON "icon.ico"
!define MUI_ABORTWARNING
!define MUI_FINISHPAGE_RUN "$INSTDIR\Jazb.exe"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "Arabic"
Section "Jazb"
SetOutPath "$INSTDIR"
File /r "../release/win-unpacked/*"
WriteUninstaller "$INSTDIR\Uninstall.exe"
CreateDirectory "$SMPROGRAMS\Jazb"
CreateShortcut "$SMPROGRAMS\Jazb\جذب.lnk" "$INSTDIR\Jazb.exe" "" "$INSTDIR\Jazb.exe" 0
CreateShortcut "$SMPROGRAMS\Jazb\إلغاء التثبيت.lnk" "$INSTDIR\Uninstall.exe"
CreateShortcut "$DESKTOP\جذب.lnk" "$INSTDIR\Jazb.exe" "" "$INSTDIR\Jazb.exe" 0
WriteRegStr HKCU "Software\Jazb" "InstallDir" "$INSTDIR"
WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Jazb" "DisplayName" "جَذب Jazb"
WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Jazb" "UninstallString" '"$INSTDIR\Uninstall.exe"'
WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Jazb" "DisplayIcon" "$INSTDIR\Jazb.exe"
WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Jazb" "Publisher" "بكر فايز — Bakr Fayez"
WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Jazb" "URLInfoAbout" "https://github.com/BakrFayez"
WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Jazb" "DisplayVersion" "1.0.0"
SectionEnd
Section "Uninstall"
Delete "$DESKTOP\جذب.lnk"
RMDir /r "$SMPROGRAMS\Jazb"
DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Jazb"
DeleteRegKey HKCU "Software\Jazb"
; Preserve settings and download queue when uninstalling/upgrading.
RMDir /r "$INSTDIR"
SectionEnd
