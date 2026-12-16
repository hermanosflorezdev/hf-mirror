#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <dbghelp.h>

#include <algorithm>
#include <csignal>
#include <cstdlib>
#include <cwchar>
#include <string>
#include <vector>

#include "flutter_window.h"
#include "utils.h"

namespace {
// Si algo falla de forma grave (en la app o en el controlador de la tarjeta grafica), se
// guarda un archivo para estudiar el fallo y la app se abre otra vez sola. Todo se prepara al
// empezar: en el momento del fallo la memoria puede estar dañada.
wchar_t g_exe[MAX_PATH], g_fallos[MAX_PATH];
ULONGLONG g_inicio = 0;
bool g_recuperada = false;
volatile LONG g_fallando = 0;

void Recuperar(EXCEPTION_POINTERS* ep) {
  if (InterlockedExchange(&g_fallando, 1)) Sleep(INFINITE);  // otro hilo ya se encarga
  if (g_fallos[0]) {
    SYSTEMTIME t;
    GetLocalTime(&t);
    wchar_t ruta[MAX_PATH + 64];
    swprintf_s(ruta, L"%s\\fallo-%04d%02d%02d-%02d%02d%02d.dmp", g_fallos, t.wYear, t.wMonth, t.wDay,
               t.wHour, t.wMinute, t.wSecond);
    HANDLE f = CreateFileW(ruta, GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (f != INVALID_HANDLE_VALUE) {
      MINIDUMP_EXCEPTION_INFORMATION mi{GetCurrentThreadId(), ep, FALSE};
      MiniDumpWriteDump(GetCurrentProcess(), GetCurrentProcessId(), f,
                        (MINIDUMP_TYPE)(MiniDumpWithThreadInfo | MiniDumpWithIndirectlyReferencedMemory |
                                        MiniDumpWithUnloadedModules),
                        ep ? &mi : nullptr, nullptr, nullptr);
      CloseHandle(f);
    }
  }
  // Si la copia que se abrio tras un fallo vuelve a fallar enseguida, no se insiste.
  if (!(g_recuperada && GetTickCount64() - g_inicio < 120000)) {
    wchar_t cmd[MAX_PATH + 64];
    swprintf_s(cmd, L"\"%s\" --recuperar %lu", g_exe, GetCurrentProcessId());
    STARTUPINFOW si{};
    si.cb = sizeof si;
    PROCESS_INFORMATION pi{};
    if (CreateProcessW(g_exe, cmd, nullptr, nullptr, FALSE, CREATE_BREAKAWAY_FROM_JOB, nullptr, nullptr, &si, &pi) ||
        CreateProcessW(g_exe, cmd, nullptr, nullptr, FALSE, 0, nullptr, nullptr, &si, &pi)) {
      CloseHandle(pi.hThread);
      CloseHandle(pi.hProcess);
    }
  }
  // Al terminar se cierran solos los adb de la sesion: el telefono deshace sus cambios.
  TerminateProcess(GetCurrentProcess(), ep ? ep->ExceptionRecord->ExceptionCode : 3);
}

void PrepararFallos() {
  g_inicio = GetTickCount64();
  GetModuleFileNameW(nullptr, g_exe, MAX_PATH);
  wchar_t b[MAX_PATH];
  if (GetEnvironmentVariableW(L"APPDATA", b, MAX_PATH)) {
    std::wstring d = std::wstring(b) + L"\\HF Mirror";
    CreateDirectoryW(d.c_str(), nullptr);
    d += L"\\fallos";
    CreateDirectoryW(d.c_str(), nullptr);
    wcsncpy_s(g_fallos, d.c_str(), _TRUNCATE);
    // Se guardan solo los 5 ultimos.
    std::vector<std::wstring> l;
    WIN32_FIND_DATAW fd;
    HANDLE h = FindFirstFileW((d + L"\\fallo-*.dmp").c_str(), &fd);
    if (h != INVALID_HANDLE_VALUE) {
      do l.push_back(fd.cFileName);
      while (FindNextFileW(h, &fd));
      FindClose(h);
    }
    std::sort(l.begin(), l.end());
    for (size_t i = 0; i + 5 < l.size(); i++) DeleteFileW((d + L"\\" + l[i]).c_str());
  }
  SetUnhandledExceptionFilter([](EXCEPTION_POINTERS* ep) -> LONG {
    Recuperar(ep);
    return EXCEPTION_EXECUTE_HANDLER;
  });
  signal(SIGABRT, [](int) { Recuperar(nullptr); });
  _set_abort_behavior(0, _WRITE_ABORT_MSG | _CALL_REPORTFAULT);
  _set_purecall_handler([] { Recuperar(nullptr); });
  _set_invalid_parameter_handler(
      [](const wchar_t*, const wchar_t*, const wchar_t*, unsigned, uintptr_t) { Recuperar(nullptr); });
}
}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Abierta tras un fallo: espera a que la copia anterior termine de cerrarse.
  if (const wchar_t* r = wcsstr(command_line, L"--recuperar")) {
    g_recuperada = true;
    DWORD pid = wcstoul(r + 11, nullptr, 10);
    if (HANDLE p = pid ? ::OpenProcess(SYNCHRONIZE, FALSE, pid) : nullptr) {
      ::WaitForSingleObject(p, 20000);
      ::CloseHandle(p);
    }
  }

  // Una sola copia: la segunda muestra la ventana de la primera.
  ::CreateMutexW(nullptr, FALSE, L"HFMirrorApp");
  if (::GetLastError() == ERROR_ALREADY_EXISTS) {
    if (HWND other = ::FindWindowW(L"HFCoreMsg", nullptr)) {
      ::AllowSetForegroundWindow(ASFW_ANY);
      ::PostMessageW(other, ::RegisterWindowMessageW(L"HFMirrorMostrar"), 0, 0);
    }
    return EXIT_SUCCESS;
  }
  PrepararFallos();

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

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 800);
  if (!window.Create(L"HF Mirror", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
