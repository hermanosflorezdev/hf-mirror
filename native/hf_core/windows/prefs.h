#pragma once
#include <winsock2.h>
#include <windows.h>
#include <string>
#include <vector>
namespace hf {
enum { KEY_REC, KEY_SHOT, KEY_HOME, KEY_BACK, KEY_FULL, KEY_COUNT };
enum { MOD_CTRL_BIT = 0x100, MOD_SHIFT_BIT = 0x200 };

// Ajustes comunes a todas las ventanas. Se pueden leer desde cualquier hilo.
void SetPrefs(const std::string& record_folder, bool mkv, const std::vector<int>& keys);
std::string RecordFolder();   // la elegida, o Videos\HF Mirror si no existe
bool RecordMkv();
int ShortcutFor(int combo);   // KEY_* o -1; combo = tecla virtual + bits de Ctrl y Shift
std::wstring ShortcutText(int key);

// Dialogos, bandeja y arranque con Windows.
std::string PickFolder(HWND owner, const std::wstring& title);
std::vector<std::string> PickApk(HWND owner);
void SetAutostart(bool on);
void ShowTray(HWND h, UINT msg, bool on);
int TrayMenu(HWND h);         // 1 abrir, 2 salir, 0 nada
}  // namespace hf
