Unicode true
RequestExecutionLevel user
ManifestDPIAware true
SetCompressor /SOLID lzma
SetCompressorDictSize 32
!include "MUI2.nsh"
!include "x64.nsh"
!include "LogicLib.nsh"
!include "StrFunc.nsh"
${Using:StrFunc} UnStrStr
${Using:StrFunc} StrStr

!define APPKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\SideraYGO"
!define RUNTIME "build\sideraygo-portable"
!define MUI_ICON "${APPICON}"
!define MUI_UNICON "${APPICON}"
Name "Sidera YGO"
OutFile "${OUTPUT}"
InstallDir "$LOCALAPPDATA\Programs\SideraYGO"
BrandingText "Sidera YGO"
VIProductVersion "1.0.0.0"
VIAddVersionKey "ProductName" "Sidera YGO"
VIAddVersionKey "FileDescription" "Sidera YGO 安装程序"
VIAddVersionKey "FileVersion" "${BUILD}"
VIAddVersionKey "LegalCopyright" "Sidera YGO"

!define MUI_DIRECTORYPAGE_TEXT_TOP "选择安装位置。首次启动时会下载游戏资源，请预留足够空间。"
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN "$INSTDIR\SideraYGO.exe"
!define MUI_FINISHPAGE_SHOWREADME ""
!define MUI_FINISHPAGE_SHOWREADME_TEXT "创建桌面快捷方式"
!define MUI_FINISHPAGE_SHOWREADME_FUNCTION DesktopShortcut
!insertmacro MUI_PAGE_FINISH
!define MUI_UNCONFIRMPAGE_TEXT_TOP "将移除 Sidera YGO 程序和快捷方式。卡组、录像和已下载的游戏资源会保留在原目录。"
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

Var Registered
Var VersionPath
Var Runtime
Var Entry
Var Search

Function .onInit
    ${IfNot} ${RunningX64}
        MessageBox MB_ICONSTOP "需要 64 位 Windows。" /SD IDOK
        Abort
    ${EndIf}
    SetRegView 64
    ReadRegStr $Registered HKCU "${APPKEY}" "InstallLocation"
    ${If} $Registered != ""
        StrCpy $INSTDIR $Registered
    ${EndIf}
FunctionEnd

; 只移除安装程序创建后未被改写的快捷方式。
!macro AddShortcut folder name
    ${IfNot} ${FileExists} "${folder}\Sidera YGO.lnk"
        CreateShortcut "${folder}\Sidera YGO.lnk" "$INSTDIR\SideraYGO.exe"
        GetFileTime "${folder}\Sidera YGO.lnk" $0 $1
        WriteRegStr HKCU "${APPKEY}" "${name}" "$0-$1"
    ${EndIf}
!macroend

!macro RemoveShortcut folder name
    ReadRegStr $2 HKCU "${APPKEY}" "${name}"
    GetFileTime "${folder}\Sidera YGO.lnk" $0 $1
    ${If} $2 == "$0-$1"
        Delete "${folder}\Sidera YGO.lnk"
    ${EndIf}
!macroend

Function DesktopShortcut
    SetOutPath "$INSTDIR"
    !insertmacro AddShortcut "$DESKTOP" "DesktopLink"
FunctionEnd

; 不沿目录链接写入或移除程序文件。
!macro EnterDirectory path
    System::Call 'kernel32::GetFileAttributesW(w "${path}") i .r9'
    IntOp $9 $9 & 0x410
    ${If} $9 = 0x10
!macroend

!macro CheckLocation
    StrCpy $Runtime "$INSTDIR\${RUNTIME}"
    ${If} $Registered != ""
    ${AndIf} $Registered != $INSTDIR
        MessageBox MB_ICONSTOP "请先卸载原位置的 Sidera YGO，再更换安装位置。" /SD IDOK
        Abort
    ${EndIf}
    !insertmacro CheckLink "$INSTDIR"
    !insertmacro CheckLink "$INSTDIR\build"
    !insertmacro CheckLink "$Runtime"
    !insertmacro CheckLink "$Runtime\versions"
    !insertmacro CheckLink "$Runtime\current.txt"
    !insertmacro CheckLink "$INSTDIR\SideraYGO.exe"
    !insertmacro CheckLink "$INSTDIR\Uninstall.exe"
    IfFileExists "$Runtime\resources\session.lock" busy
    IfFileExists "$Runtime\.release.lock" 0 ready
    ClearErrors
    FileOpen $0 "$Runtime\.release.lock" a
    IfErrors busy
    FileClose $0
    Goto ready
    busy:
        MessageBox MB_ICONSTOP "请先关闭 Sidera YGO 并等待更新结束。" /SD IDOK
        Abort
    ready:
!macroend

!macro CheckLink path
    System::Call 'kernel32::GetFileAttributesW(w "${path}") i .r9'
    ${If} $9 != -1
        IntOp $9 $9 & 0x400
        ${If} $9 != 0
            MessageBox MB_ICONSTOP "安装目录不能使用链接。" /SD IDOK
            Abort
        ${EndIf}
    ${EndIf}
!macroend

Section
    !insertmacro CheckLocation
    StrLen $0 $INSTDIR
    ${If} $0 > 75
        MessageBox MB_ICONSTOP "安装路径过长，请选择更短的目录。" /SD IDOK
        Abort
    ${EndIf}
    ${If} $Registered == ""
    ${AndIfNot} ${FileExists} "$Runtime\.sidera-data"
        FindFirst $Search $Entry "$INSTDIR\*.*"
        ${DoWhile} $Entry != ""
            ${If} $Entry != "."
            ${AndIf} $Entry != ".."
                FindClose $Search
                MessageBox MB_ICONSTOP "请选择空目录安装。" /SD IDOK
                Abort
            ${EndIf}
            FindNext $Search $Entry
        ${Loop}
        FindClose $Search
    ${EndIf}

    SetOutPath "$INSTDIR"
    File "${INPUT}\SideraYGO.exe"
    ; 已安装的程序可正常启动时，只有明确识别出更旧的构建号才允许升级。
    ${If} ${FileExists} "$Runtime\current.txt"
        ExecWait '"$INSTDIR\SideraYGO.exe" --check' $2
        ${If} $2 == 0
            FileOpen $0 "$Runtime\current.txt" r
            FileRead $0 $1 32
            FileClose $0
            !insertmacro CheckLink "$Runtime\versions\$1"
            !insertmacro CheckLink "$Runtime\versions\$1\release.json"
            ClearErrors
            FileOpen $0 "$Runtime\versions\$1\release.json" r
            IfErrors register
            FileRead $0 $3
            FileClose $0
            ; 发行工具写入单行压缩 JSON，build 为正整数。
            ${StrStr} $3 $3 '"build":'
            StrCpy $3 $3 "" 8
            IntOp $3 $3 + 0
            ${If} $3 < 1
            ${OrIf} $3 >= ${BUILD}
                Goto register
            ${EndIf}
        ${EndIf}
    ${EndIf}
    !insertmacro CheckLink "$Runtime\versions\${VERSION_ID}"
    SetOutPath "$Runtime\versions\${VERSION_ID}"
    File /r "${INPUT}\${RUNTIME}\versions\${VERSION_ID}\*"
    SetOutPath "$Runtime"
    ${If} ${FileExists} "$Runtime\current.txt"
        !insertmacro CheckLink "$Runtime\.next-${VERSION_ID}"
        !insertmacro CheckLink "$Runtime\.previous-${VERSION_ID}"
        File /oname=.next-${VERSION_ID} "${INPUT}\${RUNTIME}\current.txt"
        System::Call 'kernel32::ReplaceFileW(w "$Runtime\current.txt", w "$Runtime\.next-${VERSION_ID}", w "$Runtime\.previous-${VERSION_ID}", i 0, p 0, p 0) i .r0'
        ${If} $0 == 0
            MessageBox MB_ICONSTOP "无法切换版本，请关闭游戏后重试。" /SD IDOK
            Abort
        ${EndIf}
    ${Else}
        File "${INPUT}\${RUNTIME}\current.txt"
    ${EndIf}

    register:
    SetOutPath "$INSTDIR"
    WriteUninstaller "$INSTDIR\Uninstall.exe"
    WriteRegStr HKCU "${APPKEY}" "DisplayName" "Sidera YGO"
    WriteRegStr HKCU "${APPKEY}" "DisplayIcon" "$INSTDIR\SideraYGO.exe"
    WriteRegStr HKCU "${APPKEY}" "InstallLocation" "$INSTDIR"
    WriteRegStr HKCU "${APPKEY}" "UninstallString" '$\"$INSTDIR\Uninstall.exe$\"'
    WriteRegDWORD HKCU "${APPKEY}" "NoModify" 1
    WriteRegDWORD HKCU "${APPKEY}" "NoRepair" 1
    !insertmacro AddShortcut "$SMPROGRAMS" "StartLink"
SectionEnd

Section "Uninstall"
    SetRegView 64
    ReadRegStr $Registered HKCU "${APPKEY}" "InstallLocation"
    ${If} $Registered == ""
        Abort
    ${EndIf}
    !insertmacro CheckLocation
    SetOutPath "$TEMP"
    FindFirst $Search $Entry "$Runtime\versions\????????????????????????????????"
    ${DoWhile} $Entry != ""
        StrLen $0 $Entry
        StrCmp $0 32 0 nextEntry
        ${DoWhile} $0 > 0
            IntOp $0 $0 - 1
            StrCpy $1 $Entry 1 $0
            ${UnStrStr} $2 "0123456789abcdef" "$1"
            StrCmp $2 "" nextEntry
        ${Loop}
        StrCpy $VersionPath "$Runtime\versions\$Entry"
        !insertmacro EnterDirectory "$VersionPath"
            ${If} ${FileExists} "$VersionPath\release.json"
            ${AndIf} ${FileExists} "$VersionPath\SideraYGO.exe"
            ${AndIf} ${FileExists} "$VersionPath\SideraEngine.exe"
            ${AndIf} ${FileExists} "$VersionPath\deployment-smoke.log"
                !include "${REMOVE_LIST}"
                RMDir "$VersionPath"
                Delete "$Runtime\.previous-$Entry"
            ${EndIf}
        ${EndIf}
        nextEntry:
        FindNext $Search $Entry
    ${Loop}
    FindClose $Search
    RMDir "$Runtime\versions"
    Delete "$Runtime\current.txt"
    Delete "$Runtime\.release.lock"
    Delete "$Runtime\.runtime-maintenance.lock"
    Delete "$Runtime\deployment-smoke.log"
    ${If} ${FileExists} "$Runtime\resources\*.*"
        FileOpen $0 "$Runtime\.sidera-data" a
        FileClose $0
    ${EndIf}
    RMDir "$Runtime"
    RMDir "$INSTDIR\build"
    !insertmacro RemoveShortcut "$SMPROGRAMS" "StartLink"
    !insertmacro RemoveShortcut "$DESKTOP" "DesktopLink"
    DeleteRegKey HKCU "${APPKEY}"
    Delete "$INSTDIR\SideraYGO.exe"
    Delete "$INSTDIR\Uninstall.exe"
    RMDir "$INSTDIR"
SectionEnd
