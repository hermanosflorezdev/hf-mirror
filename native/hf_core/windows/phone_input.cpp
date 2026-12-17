// Mouse, teclado y portapapeles de la ventana del telefono. Todo corre en el hilo de la ventana.
#include "phone_session.h"
#include <windowsx.h>
#include <cstring>
namespace hf {
static const uint64_t kFinger = (uint64_t)-2, kFinger2 = (uint64_t)-3;
enum { K_HOME = 3, K_BACK = 4, K_VOLUP = 24, K_VOLDOWN = 25, K_APPSWITCH = 187 };
enum { TIMER_RESTORE = 1 };
static std::string Utf8(const std::wstring& w) {
  int n = WideCharToMultiByte(CP_UTF8, 0, w.data(), (int)w.size(), nullptr, 0, nullptr, nullptr);
  std::string s(n, 0); WideCharToMultiByte(CP_UTF8, 0, w.data(), (int)w.size(), s.data(), n, nullptr, nullptr); return s;
}
static std::wstring Wide(const std::string& s) {
  int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0);
  std::wstring w(n, 0); MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), w.data(), n); return w;
}
static bool Down(int vk) { return GetKeyState(vk) < 0; }
// AltGr llega como Ctrl+Alt: eso es escribir (@, #, ...), no un atajo.
static bool CtrlOnly() { return Down(VK_CONTROL) && !Down(VK_MENU); }
static int Meta() { return (Down(VK_SHIFT) ? 0x41 : 0) | (Down(VK_CONTROL) ? 0x3000 : 0); }
static int KeyCode(WPARAM vk) {
  if (vk >= VK_F1 && vk <= VK_F12) return 131 + (int)(vk - VK_F1);
  switch (vk) {
    case VK_RETURN: return 66; case VK_BACK: return 67; case VK_TAB: return 61; case VK_ESCAPE: return 111;
    case VK_DELETE: return 112; case VK_INSERT: return 124; case VK_HOME: return 122; case VK_END: return 123;
    case VK_PRIOR: return 92; case VK_NEXT: return 93; case VK_APPS: return 82;
    case VK_UP: return 19; case VK_DOWN: return 20; case VK_LEFT: return 21; case VK_RIGHT: return 22;
  }
  return 0;
}

// De la ventana del video a pixeles del video (mismo encuadre que Draw).
bool PhoneSession::ToVideo(POINT p, bool clamp, int& x, int& y) const {
  int W = cw_, H = ch_, w = vw_, h = vh_;
  if (W < 1 || H < 1 || w < 1 || h < 1) return false;
  double k = std::min((double)W / w, (double)H / h);
  int dw = std::max(1, (int)(w * k)), dh = std::max(1, (int)(h * k));
  x = (int)((p.x - (W - dw) / 2 + 0.5) * w / dw); y = (int)((p.y - (H - dh) / 2 + 0.5) * h / dh);
  if (!clamp && (p.x < (W - dw) / 2 || p.y < (H - dh) / 2 || x >= w || y >= h)) return false;
  x = std::clamp(x, 0, w - 1); y = std::clamp(y, 0, h - 1);
  return true;
}
void PhoneSession::SendTouch(int action) {
  int w = vw_, h = vh_;
  if (w < 1 || h < 1) return;
  int x = std::min(tx_, w - 1), y = std::min(ty_, h - 1);
  ctl_.Touch(action, kFinger, x, y, w, h);
  if (pinch_) ctl_.Touch(action, kFinger2, w - 1 - x, h - 1 - y, w, h);  // Ctrl + arrastrar = zoom
}
void PhoneSession::EndTouch() {
  if (!touching_) return;
  SendTouch(Control::UP); touching_ = pinch_ = false;
}
LRESULT PhoneSession::OnVideoMessage(HWND h, UINT m, WPARAM w, LPARAM l) {
  POINT p{GET_X_LPARAM(l), GET_Y_LPARAM(l)};
  switch (m) {
    case WM_SIZE: if (LOWORD(l) && HIWORD(l)) { cw_ = LOWORD(l); ch_ = HIWORD(l); } break;
    case WM_ERASEBKGND: return 1;
    case WM_LBUTTONDOWN:
      SetFocus(GetParent(h));
      if (control_ && ToVideo(p, false, tx_, ty_)) { touching_ = true; pinch_ = (w & MK_CONTROL) != 0; SetCapture(h); SendTouch(Control::DOWN); }
      return 0;
    case WM_MOUSEMOVE: if (touching_ && ToVideo(p, true, tx_, ty_)) SendTouch(Control::MOVE); return 0;
    case WM_LBUTTONUP: if (touching_) { ToVideo(p, true, tx_, ty_); EndTouch(); ReleaseCapture(); } return 0;
    case WM_CAPTURECHANGED: EndTouch(); return 0;
    case WM_RBUTTONDOWN: SetFocus(GetParent(h)); if (control_) ctl_.BackOrScreenOn(); return 0;
    case WM_MBUTTONDOWN: SetFocus(GetParent(h)); if (control_) ctl_.Press(K_HOME); return 0;
  }
  return DefWindowProcW(h, m, w, l);
}
void PhoneSession::Wheel(UINT m, WPARAM w, LPARAM l) {
  POINT p{GET_X_LPARAM(l), GET_Y_LPARAM(l)}; int x, y;
  ScreenToClient(video_, &p);
  if (!control_ || !ToVideo(p, false, x, y)) return;
  float d = GET_WHEEL_DELTA_WPARAM(w) / (float)WHEEL_DELTA;
  ctl_.Scroll(x, y, vw_, vh_, m == WM_MOUSEHWHEEL ? d : 0, m == WM_MOUSEWHEEL ? d : 0);
}
void PhoneSession::NavButton(UiId id) {
  switch (id) {
    case UI_BACK: ctl_.BackOrScreenOn(); break;
    case UI_HOME: ctl_.Press(K_HOME); break;
    case UI_RECENTS: ctl_.Press(K_APPSWITCH); break;
    case UI_VOLUP: ctl_.Press(K_VOLUP); break;
    case UI_VOLDOWN: ctl_.Press(K_VOLDOWN); break;
    case UI_ROTATE: RotatePhone(); break;
    default: break;
  }
}
// Con el giro automatico activo, Android deshace enseguida el giro que pide scrcpy. Por eso se
// fija la orientacion y se devuelve a como estaba al terminar.
void PhoneSession::RotatePhone() {
  std::lock_guard<std::mutex> th(th_m_);
  if (rot_busy_.exchange(true)) return;
  if (rot_.joinable()) rot_.join();
  rot_ = std::thread([this] {
    std::lock_guard<std::mutex> l(rot_m_);
    std::string now = Adb(serial_, "shell wm user-rotation");
    while (!now.empty() && isspace((unsigned char)now.back())) now.pop_back();
    bool known = now == "free" || (now.size() == 6 && now.compare(0, 5, "lock ") == 0 && now[5] >= '0' && now[5] <= '3');
    if (!known) ctl_.Rotate();  // Android antiguo
    else {
      if (rot_orig_.empty()) { rot_orig_ = now; SaveRotation(); }
      bool wide = vw_ > vh_;
      Adb(serial_, wide ? "shell wm user-rotation lock 0" : "shell wm user-rotation lock 1");
      for (int i = 0; i < 20 && (vw_ > vh_) == wide && !closing_; i++) Sleep(100);
      bool turned = (vw_ > vh_) != wide, off = rot_orig_ != "free";
      if (!turned || off)
        Notice(std::string(turned ? "" : TA("Esta app no permite girar. ", "This app doesn't allow rotation. ")) +
               (off ? TA("El giro automático está apagado: actívalo en el teléfono para que gire solo.", "Auto-rotate is off: turn it on on the phone so it rotates by itself.") : ""));
    }
    rot_busy_ = false;
  });
}
void PhoneSession::RestoreRotation() {
  std::lock_guard<std::mutex> l(rot_m_);
  if (rot_orig_.empty()) LoadRotation();
  if (rot_orig_.empty()) return;
  Adb(serial_, "shell wm user-rotation " + rot_orig_);
  rot_orig_.clear();
  SaveRotation();
}
bool PhoneSession::KeyDown(HWND h, WPARAM vk, LPARAM l) {
  bool repeat = (l >> 30) & 1;
  if (vk == VK_ESCAPE && full_) { SetFullscreen(h, false); return true; }
  bool ctrl = CtrlOnly();
  int key = Down(VK_MENU) ? -1 : ShortcutFor((int)(vk & 255) | (ctrl ? MOD_CTRL_BIT : 0) | (Down(VK_SHIFT) ? MOD_SHIFT_BIT : 0));
  if (key >= 0) {
    if (!repeat) switch (key) {
      case KEY_REC: ToggleRecording(); break;
      case KEY_SHOT: Screenshot(); break;
      case KEY_HOME: NavButton(UI_HOME); break;
      case KEY_BACK: NavButton(UI_BACK); break;
      case KEY_FULL: SetFullscreen(h, !full_); break;
    }
    return true;
  }
  if (!control_) return false;
  if (ctrl && clip_on_ && (vk == 'C' || vk == 'X')) { if (!repeat) ctl_.CopyFromPhone(vk == 'X'); return true; }
  if (ctrl && clip_on_ && vk == 'V') {
    std::string t;
    if (!repeat) { if (ReadClipboard(h, t, true)) { if (ctl_.SetClipboard(t, true)) last_clip_ = t; } else ctl_.Press(279 /* PASTE */); }
    return true;
  }
  int code = KeyCode(vk);
  if (!code && ctrl) code = vk >= 'A' && vk <= 'Z' ? 29 + (int)(vk - 'A') : vk >= '0' && vk <= '9' ? 7 + (int)(vk - '0') : 0;
  if (!code) return false;  // el texto llega por WM_CHAR, ya con tildes y enie
  auto& n = keys_[vk & 255];
  n = repeat ? n + 1 : 1;
  ctl_.Key(Control::DOWN, code, n - 1, Meta()); sent_[vk & 255] = code;
  return true;
}
void PhoneSession::KeyUp(WPARAM vk) {
  if (int c = sent_[vk & 255]) { ctl_.Key(Control::UP, c, 0, Meta()); sent_[vk & 255] = 0; }
}
void PhoneSession::ReleaseKeys() { for (int i = 0; i < 256; i++) if (sent_[i]) { ctl_.Key(Control::UP, sent_[i]); sent_[i] = 0; } }
void PhoneSession::Char(HWND h, wchar_t c) {
  if (!control_ || c < 0x20 || c == 0x7f || CtrlOnly()) return;
  if (IS_HIGH_SURROGATE(c)) { high_ = c; return; }
  std::wstring t; if (IS_LOW_SURROGATE(c)) { if (!high_) return; t += high_; } high_ = 0; t += c;
  static const wchar_t ok[] = L"áéíóúÁÉÍÓÚñÑüÜ";
  if (t.size() == 1 && (c < 0x7f || wcschr(ok, c))) { ctl_.Text(Utf8(t)); return; }
  // El teclado virtual de Android no tiene este simbolo (¿, ¡, €, emojis): se pega y luego
  // se devuelve el portapapeles del telefono a lo ultimo que se conocia.
  temp_clip_ = Utf8(t); temp_until_ = GetTickCount64() + 3000;
  ctl_.SetClipboard(temp_clip_, true);
  SetTimer(h, TIMER_RESTORE, 500, nullptr);
}
void PhoneSession::OnTimer(HWND h, WPARAM id) {
  if (id != TIMER_RESTORE) return;
  KillTimer(h, TIMER_RESTORE);
  if (!last_clip_.empty()) ctl_.SetClipboard(last_clip_, false);
}

// explicit_paste = Ctrl+V: el usuario lo pidio, se pega aunque sea contenido protegido.
bool PhoneSession::ReadClipboard(HWND h, std::string& out, bool explicit_paste) {
  static const UINT excl = RegisterClipboardFormatW(L"ExcludeClipboardContentFromMonitorProcessing");
  static const UINT hist = RegisterClipboardFormatW(L"CanIncludeInClipboardHistory");
  if (!IsClipboardFormatAvailable(CF_UNICODETEXT)) return false;
  bool open = false;
  for (int i = 0; i < 10 && !(open = OpenClipboard(h)); i++) Sleep(10);
  if (!open) return false;
  bool ok = false;
  // Los gestores de contrasenas marcan asi lo que copian: no se envia solo.
  bool secret = IsClipboardFormatAvailable(excl) != 0;
  if (!secret && IsClipboardFormatAvailable(hist))
    if (HANDLE g = GetClipboardData(hist)) if (auto* p = (DWORD*)GlobalLock(g)) { secret = GlobalSize(g) >= 4 && *p == 0; GlobalUnlock(g); }
  if (!secret || explicit_paste)
    if (HANDLE g = GetClipboardData(CF_UNICODETEXT))
      if (auto* p = (const wchar_t*)GlobalLock(g)) {
        std::wstring w(p, wcsnlen(p, GlobalSize(g) / 2)), n; GlobalUnlock(g);
        for (size_t i = 0; i < w.size(); i++) if (!(w[i] == L'\r' && i + 1 < w.size() && w[i + 1] == L'\n')) n += w[i];
        out = Utf8(n); ok = !out.empty();
      }
  CloseClipboard();
  return ok;
}
void PhoneSession::OnPcClipboard(HWND h) {
  if (!clip_on_) return;
  std::string t;
  if (!ReadClipboard(h, t, false)) { last_clip_.clear(); return; }
  if (t == last_clip_) return;
  bool on; { std::lock_guard<std::mutex> l(m_); on = sock_ != INVALID_SOCKET; }
  if (!on || !ctl_.SetClipboard(t, false)) return;
  last_clip_ = t;
  ev_(serial_, "clip_pc", t, 0);
}
void PhoneSession::OnPhoneClipboard(HWND h) {
  std::deque<std::string> q;
  { std::lock_guard<std::mutex> l(m_); q.swap(clips_); }
  for (auto& t : q) {
    if (!clip_on_ || t.empty() || t == last_clip_) continue;
    if (t == temp_clip_ && GetTickCount64() < temp_until_) continue;
    std::wstring w = Wide(t), n;
    for (wchar_t c : w) { if (c == L'\n' && (n.empty() || n.back() != L'\r')) n += L'\r'; n += c; }
    bool open = false;
    for (int i = 0; i < 10 && !(open = OpenClipboard(h)); i++) Sleep(10);
    if (!open) continue;
    EmptyClipboard();
    bool ok = false;
    if (HGLOBAL g = GlobalAlloc(GMEM_MOVEABLE, (n.size() + 1) * 2)) {
      memcpy(GlobalLock(g), n.c_str(), (n.size() + 1) * 2); GlobalUnlock(g);
      ok = SetClipboardData(CF_UNICODETEXT, g) != nullptr; if (!ok) GlobalFree(g);
    }
    last_clip_ = t;  // antes de que llegue el aviso de Windows: asi no rebota al telefono
    CloseClipboard();
    if (ok) ev_(serial_, "clip_tel", t, 0);
  }
}
}  // namespace hf
