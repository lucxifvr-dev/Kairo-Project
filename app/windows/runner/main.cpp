#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <fstream>
#include <string>
#include <algorithm>

#include "flutter_window.h"
#include "utils.h"

// Atajo global configurable: %APPDATA%\Kairo\hotkey.txt con p. ej. «ctrl+alt+k», «ctrl+shift+space», «f9»
// u «off». Sin archivo: Ctrl+Alt+K. Kairo avisa con el mensaje WM_APP+7 para volver a leerlo sin reiniciar.
static bool RegisterKairoHotkey() {
  ::UnregisterHotKey(nullptr, 1);
  std::string spec = "ctrl+alt+k";
  wchar_t* appdata = nullptr;
  size_t n = 0;
  if (_wdupenv_s(&appdata, &n, L"APPDATA") == 0 && appdata) {
    std::ifstream f(std::wstring(appdata) + L"\\Kairo\\hotkey.txt");
    std::string line;
    if (f && std::getline(f, line) && !line.empty()) spec = line;
    free(appdata);
  }
  std::transform(spec.begin(), spec.end(), spec.begin(), [](unsigned char c) { return (char)std::tolower(c); });
  spec.erase(std::remove_if(spec.begin(), spec.end(), [](unsigned char c) { return c == ' ' || c == 13 || c == 10; }), spec.end());
  if (spec == "off") return false;
  UINT mods = MOD_NOREPEAT, vk = 0;
  size_t start = 0;
  while (start <= spec.size()) {
    size_t end = spec.find('+', start);
    std::string part = spec.substr(start, end == std::string::npos ? std::string::npos : end - start);
    if (part == "ctrl") mods |= MOD_CONTROL;
    else if (part == "alt") mods |= MOD_ALT;
    else if (part == "shift") mods |= MOD_SHIFT;
    else if (part == "win") mods |= MOD_WIN;
    else if (part == "space") vk = VK_SPACE;
    else if (part.size() == 1 && ((part[0] >= 'a' && part[0] <= 'z') || (part[0] >= '0' && part[0] <= '9'))) vk = (UINT)std::toupper(part[0]);
    else if (part.size() >= 2 && part[0] == 'f') { int fn = std::atoi(part.c_str() + 1); if (fn >= 1 && fn <= 12) vk = VK_F1 + fn - 1; }
    if (end == std::string::npos) break;
    start = end + 1;
  }
  if (vk == 0) return false;
  return ::RegisterHotKey(nullptr, 1, mods, vk) != 0;
}

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Una sola instancia por sesión de usuario: si Kairo ya está abierto (aunque sea oculto en la
  // bandeja), se enseña esa ventana y esta copia se cierra. Así no se duplica en la barra de tareas
  // ni compiten dos anfitriones por el mismo puerto. --ai-selftest sí puede ir en paralelo.
  const bool selftest = command_line && wcsstr(command_line, L"--ai-selftest");
  HANDLE single = nullptr;
  if (!selftest) {
    single = ::CreateMutexW(nullptr, TRUE, L"Local\\KairoSingleInstance");
    if (single && ::GetLastError() == ERROR_ALREADY_EXISTS) {
      const bool quiet = command_line && wcsstr(command_line, L"--minimized");
      HWND other = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Kairo");
      if (other && !quiet) {
        // En pantallas pequeñas (menos de 1240×760 lógicos) se abre maximizada, igual que al arrancar.
        RECT wa{};
        ::SystemParametersInfoW(SPI_GETWORKAREA, 0, &wa, 0);
        const double scale = ::GetDpiForWindow(other) / 96.0;
        const bool compact = (wa.right - wa.left) / scale < 1240 || (wa.bottom - wa.top) / scale < 760;
        ::ShowWindow(other, compact ? SW_SHOWMAXIMIZED : (::IsIconic(other) ? SW_RESTORE : SW_SHOW));
        ::SetForegroundWindow(other);
      }
      ::CloseHandle(single);
      return EXIT_SUCCESS;
    }
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  // Motor de dibujo clásico (Skia): con este diseño usa unas 20 veces menos memoria de gráfica que Impeller
  // y mucho menos procesador en gráficas integradas. Medido el 2026-12-10 con Flutter 3.50.
  project.set_impeller_switch(flutter::ImpellerSwitch::Disabled);

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1200, 700);
  if (!window.Create(L"Kairo", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  // Atajo global (por defecto Ctrl+Alt+K): abre Kairo desde cualquier sitio. Si otra app ya usa esa combinación, no se registra.
  if (!selftest) RegisterKairoHotkey();

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    if (msg.message == WM_APP + 7 && !selftest) {  // Ajustes cambió el atajo
      RegisterKairoHotkey();
      continue;
    }
    if (msg.message == WM_HOTKEY && msg.wParam == 1) {
      HWND h = window.GetHandle();
      // En modo mini (ventana siempre encima) solo se enseña, sin maximizar.
      const bool topmost = (::GetWindowLongW(h, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0;
      RECT wa{};
      ::SystemParametersInfoW(SPI_GETWORKAREA, 0, &wa, 0);
      const double scale = ::GetDpiForWindow(h) / 96.0;
      const bool compact = (wa.right - wa.left) / scale < 1240 || (wa.bottom - wa.top) / scale < 760;
      ::ShowWindow(h, compact && !topmost ? SW_SHOWMAXIMIZED : (::IsIconic(h) ? SW_RESTORE : SW_SHOW));
      // Windows solo deja pasar a primer plano si se simula una pulsación (ALT) antes.
      keybd_event(VK_MENU, 0, 0, 0);
      ::SetForegroundWindow(h);
      keybd_event(VK_MENU, 0, KEYEVENTF_KEYUP, 0);
      continue;
    }
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }
  ::UnregisterHotKey(nullptr, 1);

  ::CoUninitialize();
  if (single) ::CloseHandle(single);
  return EXIT_SUCCESS;
}
