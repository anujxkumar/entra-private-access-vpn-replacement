# Packaging the drive-map script as an Intune Win32 app

1. Put `Map-NetworkDrives.ps1` alone in a folder, e.g. `C:\Package\DriveMap`.
2. Wrap it with the Microsoft Win32 Content Prep Tool:
   ```cmd
   IntuneWinAppUtil.exe -c C:\Package\DriveMap -s Map-NetworkDrives.ps1 -o C:\Package\Out
   ```
3. Intune admin center → **Apps → Windows → Add → Windows app (Win32)** → upload the `.intunewin`.
4. **Program**
   - Install command:
     ```
     powershell.exe -ExecutionPolicy Bypass -WindowStyle Hidden -File .\Map-NetworkDrives.ps1 -Drive "S=\\fs01.corp.example.com\data\shared","P=\\fs01.corp.example.com\projects" -Version 1.0
     ```
   - Uninstall command: `cmd.exe /c net use S: /delete /y & net use P: /delete /y`
   - **Install behavior: User** (drives are per user)
5. **Requirements:** Windows 10 1809+ x64.
6. **Detection rule:** Manually configure → File → Path `%LOCALAPPDATA%\DriveMap` → File `1.0.tag` → *File or folder exists*.
7. **Assignments:** the Private Access user group, *Required*.
8. When the mapping list changes, bump `-Version` (and the detection file name) so Intune re-runs it.

Where it goes on the device: Intune Management Extension caches content under `C:\Program Files (x86)\Microsoft Intune Management Extension\Content` and logs to `C:\ProgramData\Microsoft\IntuneManagementExtension\Logs\IntuneManagementExtension.log`.

Reference: [Win32 app management](https://learn.microsoft.com/intune/app-management/deployment/win32)
