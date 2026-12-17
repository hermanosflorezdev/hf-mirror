#include "prefs.h"
#include "recorder.h"
#include <objbase.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <wrl/client.h>
#include <atomic>
#include <mutex>
using Microsoft::WRL::ComPtr;
namespace hf {
static std::mutex g_m;
static std::string g_folder;
static bool g_mkv = false;
static int g_keys[KEY_COUNT] = {MOD_CTRL_BIT | 'R', MOD_CTRL_BIT | 'S', MOD_CTRL_BIT | 'H', MOD_CTRL_BIT | 'B', VK_F11};

static std::atomic<bool> g_en{PRIMARYLANGID(GetUserDefaultUILanguage()) != LANG_SPANISH};
void SetEnglish(bool on) { g_en = on; }
bool English() { return g_en; }

void SetPrefs(const std::string& f, bool mkv, const std::vector<int>& keys) {
  std::lock_guard<std::mutex> l(g_m);
  g_folder = f;
  g_mkv = mkv;
  for (size_t i = 0; i < keys.size() && i < KEY_COUNT; i++) g_keys[i] = keys[i];
}
std::string RecordFolder() {
  std::string f;
  { std::lock_guard<std::mutex> l(g_m); f = g_folder; }
  if (!f.empty()) {
    std::wstring w = Utf8ToWide(f);
    SHCreateDirectoryExW(nullptr, w.c_str(), nullptr);
    DWORD a = GetFileAttributesW(w.c_str());
    if (a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_DIRECTORY)) return f;
  }
  return MediaFolder(false);
}
bool RecordMkv() { std::lock_guard<std::mutex> l(g_m); return g_mkv; }
int ShortcutFor(int combo) {
  std::lock_guard<std::mutex> l(g_m);
  for (int i = 0; i < KEY_COUNT; i++) if (g_keys[i] == combo) return i;
  return -1;
}
std::wstring ShortcutText(int key) {
  int c;
  { std::lock_guard<std::mutex> l(g_m); c = g_keys[key]; }
  std::wstring s;
  if (c & MOD_CTRL_BIT) s += L"Ctrl+";
  if (c & MOD_SHIFT_BIT) s += L"Shift+";
  int vk = c & 255;
  if (vk >= VK_F1 && vk <= VK_F12) return s + L"F" + std::to_wstring(vk - VK_F1 + 1);
  return s + (wchar_t)vk;
}

static std::vector<std::string> Pick(HWND owner, const std::wstring& title, bool folder) {
  std::vector<std::string> out;
  ComPtr<IFileOpenDialog> d;
  if (FAILED(CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&d)))) return out;
  static const COMDLG_FILTERSPEC apk[] = {{L"Apps de Android (*.apk)", L"*.apk"}};
  static const COMDLG_FILTERSPEC apk_en[] = {{L"Android apps (*.apk)", L"*.apk"}};
  d->SetOptions(FOS_FORCEFILESYSTEM | (folder ? FOS_PICKFOLDERS : FOS_FILEMUSTEXIST | FOS_ALLOWMULTISELECT));
  if (!folder) d->SetFileTypes(1, English() ? apk_en : apk);
  d->SetTitle(title.c_str());
  ComPtr<IShellItemArray> a;
  DWORD n = 0;
  if (FAILED(d->Show(owner)) || FAILED(d->GetResults(&a))) return out;
  a->GetCount(&n);
  for (DWORD i = 0; i < n; i++) {
    ComPtr<IShellItem> it;
    PWSTR p = nullptr;
    if (SUCCEEDED(a->GetItemAt(i, &it)) && SUCCEEDED(it->GetDisplayName(SIGDN_FILESYSPATH, &p))) {
      out.push_back(WideToUtf8(p));
      CoTaskMemFree(p);
    }
  }
  return out;
}
std::string PickFolder(HWND owner, const std::wstring& title) {
  auto v = Pick(owner, title, true);
  return v.empty() ? "" : v[0];
}
std::vector<std::string> PickApk(HWND owner) { return Pick(owner, T(L"Elegir APK para instalar", L"Choose an APK to install"), false); }

void SetAutostart(bool on) {
  HKEY k;
  if (RegCreateKeyExW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Run", 0, nullptr, 0, KEY_SET_VALUE, nullptr, &k, nullptr)) return;
  if (on) {
    wchar_t b[1024];
    GetModuleFileNameW(nullptr, b, 1024);
    std::wstring v = L"\"" + std::wstring(b) + L"\" --bandeja";
    RegSetValueExW(k, L"HF Mirror", 0, REG_SZ, (const BYTE*)v.c_str(), (DWORD)((v.size() + 1) * 2));
  } else {
    RegDeleteValueW(k, L"HF Mirror");
  }
  RegCloseKey(k);
}
void ShowTray(HWND h, UINT msg, bool on) {
  NOTIFYICONDATAW n{};
  n.cbSize = sizeof n;
  n.hWnd = h;
  n.uID = 1;
  n.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  n.uCallbackMessage = msg;
  n.hIcon = (HICON)LoadImageW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(101), IMAGE_ICON, GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), LR_SHARED);
  wcscpy_s(n.szTip, L"HF Mirror");
  Shell_NotifyIconW(on ? NIM_ADD : NIM_DELETE, &n);
}
int TrayMenu(HWND h) {
  HMENU m = CreatePopupMenu();
  AppendMenuW(m, MF_STRING, 1, T(L"Abrir HF Mirror", L"Open HF Mirror"));
  AppendMenuW(m, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(m, MF_STRING, 2, T(L"Salir", L"Quit"));
  SetMenuDefaultItem(m, 1, FALSE);
  POINT p;
  GetCursorPos(&p);
  SetForegroundWindow(h);  // sin esto el menu no se cierra al hacer clic afuera
  int r = TrackPopupMenu(m, TPM_RETURNCMD | TPM_RIGHTBUTTON, p.x, p.y, 0, h, nullptr);
  DestroyMenu(m);
  return r;
}
}  // namespace hf
