# Auditoría de entorno Kairo (solo lectura; no imprime MAC, IP ni claves)
function V($n,$a='--version'){ $c=Get-Command $n -ErrorAction SilentlyContinue
  if($c){ $o=(& $n $a 2>&1 | Select-Object -First 1); "{0,-10} OK   {1}" -f $n,$o } else { "{0,-10} FALTA" -f $n } }
"Windows : " + (Get-CimInstance Win32_OperatingSystem).Caption + " build " + (Get-CimInstance Win32_OperatingSystem).BuildNumber
"Disco C : {0:N1} GB libres" -f ((Get-PSDrive C).Free/1GB)
V git; V flutter; V dart; V dotnet; V java '-version'; V adb 'version'; V tailscale; V winget '--version'
$vs = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property displayName 2>$null
"VS C++    : " + $(if($vs){$vs}else{"FALTA (Flutter Windows requiere Visual Studio con 'Desarrollo para el escritorio con C++')"})
if(Get-Command flutter -ErrorAction SilentlyContinue){ flutter doctor }
