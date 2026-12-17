#include "phone_session.h"
#include <ws2tcpip.h>
#include <commctrl.h>
#include <dwmapi.h>
#include <ole2.h>
#include <windowsx.h>
#include <random>
extern "C" {
#include <libavcodec/avcodec.h>
#include <libavutil/hwcontext.h>
#include <libavutil/hwcontext_d3d11va.h>
}
using Microsoft::WRL::ComPtr;
namespace hf {
static const wchar_t* kClass = L"HFMirrorPhone";
static volatile LONG g_windows = 0;  // abiertas: cada ventana nueva aparece al lado

struct PhoneSession::Gfx {
  ComPtr<ID3D11Device> dev; ComPtr<ID3D11DeviceContext> ctx;
  ComPtr<ID3D11VideoDevice> vd; ComPtr<ID3D11VideoContext> vc;
  ComPtr<IDXGISwapChain1> sc; bool tear = false, lost = false; int w = 0, h = 0;
  ComPtr<ID3D11VideoProcessorEnumerator> en; ComPtr<ID3D11VideoProcessor> vp; int sw = 0, sh = 0, dw = 0, dh = 0;
  std::string Init(HWND hwnd, int W, int H) {
    if (FAILED(D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr,
                                 D3D11_CREATE_DEVICE_VIDEO_SUPPORT | D3D11_CREATE_DEVICE_BGRA_SUPPORT, nullptr, 0, D3D11_SDK_VERSION, &dev, nullptr, &ctx)))
      return TA("La tarjeta gráfica no permite mostrar el video", "The graphics card can't display the video");
    ComPtr<ID3D10Multithread> mt; if (SUCCEEDED(dev.As(&mt))) mt->SetMultithreadProtected(TRUE);
    if (FAILED(dev.As(&vd)) || FAILED(ctx.As(&vc))) return TA("La tarjeta gráfica no procesa video", "The graphics card can't process video");
    ComPtr<IDXGIDevice> xd; dev.As(&xd); ComPtr<IDXGIAdapter> ad; xd->GetAdapter(&ad);
    ComPtr<IDXGIFactory2> f; ad->GetParent(IID_PPV_ARGS(&f));
    ComPtr<IDXGIFactory5> f5; BOOL t = FALSE;
    if (SUCCEEDED(f.As(&f5)) && SUCCEEDED(f5->CheckFeatureSupport(DXGI_FEATURE_PRESENT_ALLOW_TEARING, &t, sizeof t))) tear = t;
    DXGI_SWAP_CHAIN_DESC1 d{}; d.Width = w = W; d.Height = h = H; d.Format = DXGI_FORMAT_B8G8R8A8_UNORM; d.SampleDesc.Count = 1;
    d.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT; d.BufferCount = 3; d.SwapEffect = DXGI_SWAP_EFFECT_FLIP_DISCARD;
    d.Flags = tear ? DXGI_SWAP_CHAIN_FLAG_ALLOW_TEARING : 0;
    if (FAILED(f->CreateSwapChainForHwnd(dev.Get(), hwnd, &d, nullptr, nullptr, &sc))) return TA("No se pudo crear la imagen de la ventana", "Couldn't create the window image");
    f->MakeWindowAssociation(hwnd, DXGI_MWA_NO_ALT_ENTER);
    return "";
  }
};

PhoneSession::PhoneSession(std::string s, std::string t, MirrorOptions o, SessionEvent ev)
    : serial_(s), title_(t), o_(o), ev_(ev), control_(o.control), screen_off_(o.screen_off), clip_on_(o.clipboard), touches_(o.touches), audio_(o.audio), ready_(CreateEventW(nullptr, TRUE, FALSE, nullptr)) {
  win_ = std::thread([this] { WindowThread(); });
  WaitForSingleObject(ready_, 5000);
  work_ = std::thread([this] { Worker(); });
}
PhoneSession::~PhoneSession() {
  BeginClose();
  if (work_.joinable()) work_.join();
  if (win_.joinable()) win_.join();
  { std::lock_guard<std::mutex> l(th_m_); for (auto* t : {&rot_, &touch_th_, &shot_th_}) if (t->joinable()) t->join(); }
  if (rec_th_.joinable()) rec_th_.join();
  CloseHandle(ready_);
}
void PhoneSession::BeginClose() {
  closing_ = true;
  std::lock_guard<std::mutex> l(m_);
  if (sock_ != INVALID_SOCKET) shutdown(sock_, SD_BOTH);
  cv_.notify_all();
}
void PhoneSession::SetOnline(bool on) {
  std::lock_guard<std::mutex> l(m_);
  online_ = on;
  if (!on && sock_ != INVALID_SOCKET) shutdown(sock_, SD_BOTH);
  cv_.notify_all();
}
void PhoneSession::SetOptions(bool control, bool screen_off, bool clipboard, bool touches, bool audio, bool pinned) {
  audio_ = audio;
  if (pinned != o_.pinned) { o_.pinned = pinned; if (HWND h = hwnd_) PostMessageW(h, WM_HF_PIN, pinned, 0); }
  if (touches != touches_) { if (rec_state_ == REC_ON || rec_state_ == REC_PAUSED) ToggleTouches(); else touches_ = touches; }
  control_ = control; clip_on_ = clipboard;
  if (screen_off_.exchange(screen_off) != screen_off) ctl_.DisplayPower(!screen_off);
}
void PhoneSession::Focus() { HWND h = hwnd_; if (h) { ShowWindowAsync(h, SW_RESTORE); SetForegroundWindow(h); } }

LRESULT CALLBACK PhoneSession::Proc(HWND h, UINT m, WPARAM w, LPARAM l) {
  if (m == WM_NCCREATE) SetWindowLongPtrW(h, GWLP_USERDATA, (LONG_PTR)((CREATESTRUCTW*)l)->lpCreateParams);
  auto* s = (PhoneSession*)GetWindowLongPtrW(h, GWLP_USERDATA);
  return s ? s->OnMessage(h, m, w, l) : DefWindowProcW(h, m, w, l);
}
LRESULT CALLBACK PhoneSession::VideoProc(HWND h, UINT m, WPARAM w, LPARAM l) {
  auto* s = (PhoneSession*)GetWindowLongPtrW(h, GWLP_USERDATA);
  return s ? s->OnVideoMessage(h, m, w, l) : DefWindowProcW(h, m, w, l);
}
void PhoneSession::Relayout(HWND h) {
  RECT c; GetClientRect(h, &c);
  if (!c.right || !c.bottom) return;
  ui_.Layout(c.right, c.bottom, GetDpiForWindow(h));
  RECT v = full_ ? c : ui_.VideoRect();
  if (HWND vh = video_) SetWindowPos(vh, nullptr, v.left, v.top, std::max(1L, v.right - v.left), std::max(1L, v.bottom - v.top), SWP_NOZORDER | SWP_NOACTIVATE);
  UpdateTips(h);
  if (toast_ && IsWindowVisible(toast_)) ShowToast(h);
  InvalidateRect(h, nullptr, FALSE);
}
// TTTOOLINFOW_V2_SIZE: el tamano completo solo sirve con los controles v6 y aqui fallaba en silencio.
void PhoneSession::UpdateTips(HWND h) {
  if (!tip_) return;
  TTTOOLINFOW ti{}; ti.cbSize = TTTOOLINFOW_V2_SIZE; ti.hwnd = h;
  for (int i = 0; i < tips_; i++) { ti.uId = i + 1; SendMessageW(tip_, TTM_DELTOOLW, 0, (LPARAM)&ti); }
  tips_ = 0;
  if (full_) return;
  ti.uFlags = TTF_SUBCLASS;
  for (auto& i : ui_.Items()) { ti.uId = ++tips_; ti.rect = i.rc;
    int k = i.id == UI_REC || i.id == UI_STOP ? KEY_REC : i.id == UI_SHOT ? KEY_SHOT : i.id == UI_HOME ? KEY_HOME : i.id == UI_BACK ? KEY_BACK : i.id == UI_FULL ? KEY_FULL : -1;
    std::wstring t = i.label; if (k >= 0) t += L" (" + ShortcutText(k) + L")";
    ti.lpszText = t.data(); SendMessageW(tip_, TTM_ADDTOOLW, 0, (LPARAM)&ti); }
}
void PhoneSession::SetFullscreen(HWND h, bool on) {
  if (on == full_) return;
  if (on) {
    GetWindowPlacement(h, &prev_);
    MONITORINFO mi{sizeof mi}; GetMonitorInfoW(MonitorFromWindow(h, MONITOR_DEFAULTTONEAREST), &mi);
    full_ = true;
    SetWindowPos(h, nullptr, mi.rcMonitor.left, mi.rcMonitor.top, mi.rcMonitor.right - mi.rcMonitor.left, mi.rcMonitor.bottom - mi.rcMonitor.top, SWP_NOZORDER | SWP_FRAMECHANGED);
  } else {
    full_ = false;
    SetWindowPlacement(h, &prev_);
    SetWindowPos(h, nullptr, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED);
    if (fit_w_) PostMessageW(h, WM_HF_FIT, fit_w_, fit_h_);
  }
  Relayout(h);
}
void PhoneSession::Pin(HWND h, bool on) {
  ui_.pinned = on;
  SetWindowPos(h, on ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
  InvalidateRect(h, nullptr, FALSE);
}
void PhoneSession::Click(HWND h, UiId id) {
  switch (id) {
    case UI_PIN:
      Pin(h, !ui_.pinned); break;
    case UI_MIN: ShowWindow(h, SW_MINIMIZE); break;
    case UI_CLOSE: PostMessageW(h, WM_CLOSE, 0, 0); break;
    case UI_FULL: SetFullscreen(h, true); break;
    case UI_SETTINGS: ev_(serial_, "ajustes", "", 0); break;
    case UI_REC: case UI_STOP: ToggleRecording(); break;
    case UI_PAUSE: PauseRecording(); break;
    case UI_TOUCH: ToggleTouches(); break;
    case UI_SHOT: Screenshot(); break;
    case UI_SEND: PickFiles(h); break;
    default: NavButton(id); break;
  }
}
LRESULT PhoneSession::OnMessage(HWND h, UINT m, WPARAM w, LPARAM l) {
  switch (m) {
    case WM_NCCALCSIZE:  // sin marco de Windows: todo es area propia
      if (w) {
        if (IsZoomed(h) && !full_) { MONITORINFO mi{sizeof mi}; GetMonitorInfoW(MonitorFromWindow(h, MONITOR_DEFAULTTONEAREST), &mi); ((NCCALCSIZE_PARAMS*)l)->rgrc[0] = mi.rcWork; }
        return 0;
      }
      break;
    case WM_NCHITTEST: {
      if (full_) return HTCLIENT;
      POINT p{GET_X_LPARAM(l), GET_Y_LPARAM(l)}; ScreenToClient(h, &p);
      RECT c; GetClientRect(h, &c); int e = MulDiv(6, GetDpiForWindow(h), 96);
      if (!IsZoomed(h)) {
        bool L = p.x < e, R = p.x >= c.right - e, T = p.y < e, B = p.y >= c.bottom - e;
        if (T) return L ? HTTOPLEFT : R ? HTTOPRIGHT : HTTOP;
        if (B) return L ? HTBOTTOMLEFT : R ? HTBOTTOMRIGHT : HTBOTTOM;
        if (L) return HTLEFT; if (R) return HTRIGHT;
      }
      return p.y < ui_.TitleHeight() && !ui_.Hit(p) ? HTCAPTION : HTCLIENT;
    }
    case WM_NCACTIVATE: return DefWindowProcW(h, m, w, -1);  // evita que Windows dibuje su marco
    case WM_SIZE: if (w != SIZE_MINIMIZED) Relayout(h); return 0;
    case WM_DPICHANGED: { auto* r = (RECT*)l; SetWindowPos(h, nullptr, r->left, r->top, r->right - r->left, r->bottom - r->top, SWP_NOZORDER | SWP_NOACTIVATE); return 0; }
    case WM_GETMINMAXINFO: { UINT d = GetDpiForWindow(h); ((MINMAXINFO*)l)->ptMinTrackSize = {MulDiv(300, d, 96), MulDiv(420, d, 96)}; return 0; }
    case WM_ERASEBKGND: return 1;
    case WM_PAINT: {
      PAINTSTRUCT ps; HDC dc = BeginPaint(h, &ps); RECT c; GetClientRect(h, &c);
      if (!full_ && c.right && c.bottom) {
        HDC mem = CreateCompatibleDC(dc); HBITMAP bm = CreateCompatibleBitmap(dc, c.right, c.bottom); auto old = SelectObject(mem, bm);
        ui_.Paint(mem, c.right, c.bottom, hover_);
        BitBlt(dc, 0, 0, c.right, c.bottom, mem, 0, 0, SRCCOPY);
        SelectObject(mem, old); DeleteObject(bm); DeleteDC(mem);
      }
      EndPaint(h, &ps); return 0;
    }
    case WM_MOUSEMOVE: {
      const UiItem* i = full_ ? nullptr : ui_.Hit({GET_X_LPARAM(l), GET_Y_LPARAM(l)});
      UiId id = i ? i->id : UI_NONE;
      if (id != hover_) {
        hover_ = id; InvalidateRect(h, nullptr, FALSE);
      }
      TRACKMOUSEEVENT t{sizeof t, TME_LEAVE, h, 0}; TrackMouseEvent(&t);
      return 0;
    }
    case WM_MOUSELEAVE: hover_ = UI_NONE; InvalidateRect(h, nullptr, FALSE); return 0;
    case WM_LBUTTONUP: { const UiItem* i = full_ ? nullptr : ui_.Hit({GET_X_LPARAM(l), GET_Y_LPARAM(l)}); if (i && i->enabled) Click(h, i->id); return 0; }
    case WM_KEYDOWN: KeyDown(h, w, l); return 0;
    case WM_KEYUP: KeyUp(w); return 0;
    case WM_CHAR: Char(h, (wchar_t)w); return 0;
    case WM_KILLFOCUS: ReleaseKeys(); return 0;
    case WM_MOUSEWHEEL: case WM_MOUSEHWHEEL: Wheel(m, w, l); return m == WM_MOUSEHWHEEL;
    case WM_TIMER:
      if (w == 2) { int s = rec_.Seconds(); if (s != ui_.seconds) { ui_.seconds = s; InvalidateRect(h, nullptr, FALSE); } }
      else if (w == 3) { KillTimer(h, 3); ShowWindow(toast_, SW_HIDE); }
      else OnTimer(h, w);
      return 0;
    case WM_CLIPBOARDUPDATE: OnPcClipboard(h); return 0;
    case WM_HF_REC: {
      bool was = ui_.rec != REC_NONE, now;
      ui_.rec = rec_state_; ui_.touches = touches_; ui_.seconds = rec_.Seconds();
      ui_.rec_detail = std::to_wstring(std::min(vw_.load(), vh_.load())) + L"p · " + std::to_wstring(o_.fps) + L" fps" + (touches_ ? T(L" · toques visibles", L" · taps shown") : L"");
      now = ui_.rec != REC_NONE;
      if (now) SetTimer(h, 2, 250, nullptr); else KillTimer(h, 2);
      Relayout(h);
      if (was != now && fit_w_) PostMessageW(h, WM_HF_FIT, fit_w_, fit_h_);
      return 0;
    }
    case WM_HF_PIN: Pin(h, w != 0); return 0;
    case WM_HF_NOTICE:
      { std::lock_guard<std::mutex> k(m_); toast_text_ = notice_text_; }
      ShowToast(h); SetTimer(h, 3, toast_text_.size() > 40 ? 8000 : 4500, nullptr); return 0;
    case WM_MOVE: if (toast_ && IsWindowVisible(toast_)) ShowToast(h); break;
    case WM_HF_SHOT:
      if (w) ShotToClipboard(h);
      Notice(w ? TA("Captura guardada en Imágenes y copiada", "Screenshot saved to Pictures and copied") : TA("Error: no se pudo capturar", "Error: couldn't take the screenshot")); return 0;
    case WM_HF_CLIP: OnPhoneClipboard(h); return 0;
    case WM_HF_STATUS: {
      ui_.online = LOWORD(w) != 0; int fps = HIWORD(w), ms = (int)l; wchar_t b[64] = L"";
      if (!ui_.online) wcscpy_s(b, T(L"Reconectando…", L"Reconnecting…"));
      else if (ms > 0) swprintf_s(b, L"%d fps · %d ms", fps, ms);
      else swprintf_s(b, L"%d fps", fps);
      ui_.badge = b;
      RECT c; GetClientRect(h, &c); c.bottom = ui_.TitleHeight(); InvalidateRect(h, &c, FALSE); return 0;
    }
    // El hilo de video debe soltar la GPU antes de destruir la ventana.
    case WM_CLOSE: ShowWindow(h, SW_HIDE); BeginClose(); return 0;
    case WM_HF_DESTROY: RemoveClipboardFormatListener(h); RevokeDragDrop(h); DestroyWindow(h); return 0;
    case WM_HF_FIT: {  // ajusta la ventana a la forma del video, sin salirse de la pantalla
      EndTouch();  // el giro cambia las coordenadas: no dejar un dedo apoyado
      fit_w_ = (int)w; fit_h_ = (int)l;
      if (full_ || IsZoomed(h) || IsIconic(h)) return 0;
      MONITORINFO mi{sizeof mi}; GetMonitorInfoW(MonitorFromWindow(h, MONITOR_DEFAULTTONEAREST), &mi);
      UINT dpi = GetDpiForWindow(h); SIZE ch = ui_.Chrome(dpi);
      double aw = (mi.rcWork.right - mi.rcWork.left) * 0.9 - ch.cx, ah = (mi.rcWork.bottom - mi.rcWork.top) * 0.97 - ch.cy;
      // El video no pasa del tamano del diseno: 392 x 850.
      double k = std::min({aw / fit_w_, ah / fit_h_, 850.0 * dpi / 96 / std::max(fit_w_, fit_h_)});
      int W = (int)lround(fit_w_ * k) + ch.cx, H = (int)lround(fit_h_ * k) + ch.cy;
      RECT c; GetWindowRect(h, &c);
      int x = std::max((int)mi.rcWork.left, std::min((int)c.left, (int)mi.rcWork.right - W));
      int y = std::max((int)mi.rcWork.top, std::min((int)c.top, (int)mi.rcWork.bottom - H));
      SetWindowPos(h, nullptr, x, y, W, H, SWP_NOZORDER | SWP_NOACTIVATE);
      return 0;
    }
    case WM_DESTROY: PostQuitMessage(0); return 0;
  }
  return DefWindowProcW(h, m, w, l);
}
void PhoneSession::PostStatus(bool on, double fps, double ms) {
  if (HWND h = hwnd_) PostMessageW(h, WM_HF_STATUS, MAKEWPARAM(on, (WORD)lround(fps)), ms > 0 ? lround(ms) : 0);
}
void PhoneSession::WindowThread() {
  bool ole = SUCCEEDED(OleInitialize(nullptr));
  SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
  HINSTANCE inst = GetModuleHandleW(nullptr);
  static std::once_flag once;
  std::call_once(once, [&] {
    WNDCLASSW c{}; c.lpfnWndProc = Proc; c.hInstance = inst; c.lpszClassName = kClass; c.style = CS_HREDRAW | CS_VREDRAW;
    c.hCursor = LoadCursorW(nullptr, MAKEINTRESOURCEW(32512)); c.hbrBackground = CreateSolidBrush(RGB(0x0E, 0x10, 0x14));
    c.hIcon = LoadIconW(inst, MAKEINTRESOURCEW(101)); RegisterClassW(&c);
    c.lpfnWndProc = VideoProc; c.lpszClassName = L"HFMirrorVideo"; c.hIcon = nullptr; c.hbrBackground = nullptr; RegisterClassW(&c);
  });
  int n = MultiByteToWideChar(CP_UTF8, 0, title_.c_str(), -1, nullptr, 0);
  std::wstring t(n, 0); MultiByteToWideChar(CP_UTF8, 0, title_.c_str(), -1, t.data(), n); t.resize(n - 1);
  ui_.model = t; ui_.badge = T(L"Conectando…", L"Connecting…");
  HWND h = CreateWindowExW(WS_EX_APPWINDOW, kClass, t.c_str(), WS_POPUP | WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX | WS_SYSMENU | WS_CLIPCHILDREN, 60 + (int)(InterlockedIncrement(&g_windows) - 1) % 3 * 380, 10, 400, 700, nullptr, nullptr, inst, this);
  HWND v = CreateWindowExW(0, L"HFMirrorVideo", L"", WS_CHILD | WS_VISIBLE, 0, 0, 10, 10, h, nullptr, inst, nullptr);
  SetWindowLongPtrW(v, GWLP_USERDATA, (LONG_PTR)this);
  video_ = v;
  DWORD corner = 2 /* redondeadas */; DwmSetWindowAttribute(h, 33, &corner, sizeof corner);
  tip_ = CreateWindowExW(WS_EX_TOPMOST, TOOLTIPS_CLASSW, nullptr, WS_POPUP | TTS_NOPREFIX | TTS_ALWAYSTIP, 0, 0, 0, 0, h, nullptr, inst, nullptr);
  SendMessageW(tip_, TTM_SETDELAYTIME, TTDT_INITIAL, 250); SendMessageW(tip_, TTM_SETDELAYTIME, TTDT_RESHOW, 60);
  SetWindowPos(h, nullptr, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED | SWP_SHOWWINDOW);
  Relayout(h);
  if (o_.pinned) Pin(h, true);
  AddClipboardFormatListener(h);
  RegisterDrop(h);
  hwnd_ = h;
  SetEvent(ready_);
  MSG m;
  while (GetMessageW(&m, nullptr, 0, 0) > 0) { TranslateMessage(&m); DispatchMessageW(&m); }
  InterlockedDecrement(&g_windows);
  hwnd_ = nullptr;
  if (ole) OleUninitialize();
}

void PhoneSession::Worker() {
  std::string err;
  std::unique_ptr<Gfx> g;
  bool first = true;
  while (!closing_) {
    {
      std::unique_lock<std::mutex> l(m_);
      cv_.wait(l, [&] { return closing_ || online_; });
    }
    if (closing_) break;
    if (!g || g->lost) {
      g.reset();  // la ventana solo admite una cadena a la vez
      g = std::make_unique<Gfx>();
      std::string e = g->Init(video_, std::max(1, cw_.load()), std::max(1, ch_.load()));
      if (!e.empty()) { ev_(serial_, "error", e, 0); g->lost = true; }
    }
    if (!g->lost) {
      ev_(serial_, first ? "conectando" : "reconectando", err, 0);
      first = false;
      bool h265 = o_.h265;
      shown_ = false;
      err = Mirror(*g);
      bool on; { std::lock_guard<std::mutex> l(m_); on = online_; }
      if (h265 && !shown_ && on && !closing_ && !g->lost) { o_.h265 = false; Notice(TA("Este equipo no admite H.265: se usa H.264.", "This PC doesn't support H.265: using H.264.")); }
      if (!closing_) { PostStatus(false, 0, 0); ev_(serial_, "reconectando", err, 0); }
    }
    std::unique_lock<std::mutex> l(m_);
    cv_.wait_for(l, std::chrono::milliseconds(800), [&] { return closing_.load(); });
  }
  g.reset();
  if (HWND h = hwnd_) PostMessageW(h, WM_HF_DESTROY, 0, 0);
  ev_(serial_, "cerrado", "", 0);
}

bool PhoneSession::Recv(void* p, int n) {
  char* c = (char*)p;
  while (n > 0) { int r = recv(sock_, c, n, 0); if (r <= 0) return false; c += r; n -= r; }
  return true;
}
static uint32_t BE32(const uint8_t* p) { return (uint32_t)p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3]; }
static AVPixelFormat PickFormat(AVCodecContext*, const AVPixelFormat* f) {
  for (; *f != AV_PIX_FMT_NONE; f++) if (*f == AV_PIX_FMT_D3D11) return *f;
  return AV_PIX_FMT_NONE;
}

// Devuelve el motivo por el que termino.
std::string PhoneSession::Mirror(Gfx& g) {
  std::random_device rd;
  char scid[16]; snprintf(scid, sizeof scid, "4846%04x", rd() & 0xffff);
  struct Guard {
    PhoneSession* s; std::string jar; int port = 0; HANDLE proc = nullptr;
    AVBufferRef* hw = nullptr; AVCodecContext* ctx = nullptr; AVPacket* pkt = nullptr; AVFrame* fr = nullptr;
    ~Guard() {
      s->EndRecording();
      s->ctl_.Close();
      { std::lock_guard<std::mutex> l(s->frame_m_); av_frame_free(&s->last_); }
      av_frame_free(&fr); av_packet_free(&pkt); avcodec_free_context(&ctx); av_buffer_unref(&hw);
      bool on;
      { std::lock_guard<std::mutex> l(s->m_); on = s->online_; if (s->sock_ != INVALID_SOCKET) { closesocket(s->sock_); s->sock_ = INVALID_SOCKET; } }
      if (proc) { if (WaitForSingleObject(proc, on ? 2000 : 0) != WAIT_OBJECT_0) TerminateProcess(proc, 1); CloseHandle(proc); }
      if (port) Adb(s->serial_, "forward --remove tcp:" + std::to_string(port));
      if (on) s->AwakeEnd();
      if (on) s->RestoreRotation();
      if (on) Adb(s->serial_, "shell rm -f " + jar);  // por si el servidor no alcanzo a borrarse
    }
  } gd{this, std::string("/data/local/tmp/hf-mirror-") + scid + ".jar"};
  AwakeBegin();
  RestoreRotation();  // si el cable se solto con el giro fijado
  // Restos de una desconexion anterior; cada arranque usa un nombre nuevo.
  Adb(serial_, "shell rm -f /data/local/tmp/hf-mirror-4846*.jar");
  Adb(serial_, "push \"" + ExeDir() + "\\scrcpy-server\" " + gd.jar);
  gd.port = atoi(Adb(serial_, std::string("forward tcp:0 localabstract:scrcpy_") + scid).c_str());
  if (!gd.port) return TA("No se pudo abrir el canal USB", "Couldn't open the USB channel");
  // Margen del 8 %: con el limite exacto (60) el telefono descarta cuadros que llegan
  // apenas antes de tiempo. Medido en Fase 1: 59 fps con 60, 60,6 fps con 65.
  const int limite = o_.fps + o_.fps / 12;
  gd.proc = AdbStart(serial_, "shell CLASSPATH=" + gd.jar + " app_process / com.genymobile.scrcpy.Server 5.0.1 scid=" + scid +
      " log_level=info audio=false control=true tunnel_forward=true max_size=" + std::to_string(o_.max_size) +
      (o_.h265 ? " video_codec=h265" : "") + (o_.awake ? " stay_awake=true" : "") + " max_fps=" + std::to_string(limite) + " video_bit_rate=" + std::to_string(o_.bitrate));
  if (!gd.proc) return TA("No se pudo ejecutar adb", "Couldn't run adb");
  bool ok = false;
  for (int i = 0; i < 100 && !ok; i++) {
    SOCKET s = socket(AF_INET, SOCK_STREAM, 0);
    { std::lock_guard<std::mutex> l(m_); if (closing_ || !online_) { closesocket(s); return TA("Teléfono desconectado", "Phone disconnected"); } sock_ = s; }
    DWORD to = 5000; setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, (char*)&to, sizeof to);
    sockaddr_in a{}; a.sin_family = AF_INET; a.sin_port = htons((u_short)gd.port); a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    char d;
    ok = connect(s, (sockaddr*)&a, sizeof a) == 0 && recv(s, &d, 1, 0) == 1;
    if (!ok) {
      { std::lock_guard<std::mutex> l(m_); closesocket(s); sock_ = INVALID_SOCKET; }
      if (WaitForSingleObject(gd.proc, 100) == WAIT_OBJECT_0) return TA("El teléfono cerró el servidor de video", "The phone closed the video server");
    }
  }
  if (!ok) return TA("El teléfono no respondió", "The phone didn't respond");
  int one = 1; setsockopt(sock_, IPPROTO_TCP, TCP_NODELAY, (char*)&one, sizeof one);
  {  // segundo socket: control (sin byte de prueba)
    SOCKET c = socket(AF_INET, SOCK_STREAM, 0); sockaddr_in a{}; a.sin_family = AF_INET; a.sin_port = htons((u_short)gd.port); a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (connect(c, (sockaddr*)&a, sizeof a)) { closesocket(c); return TA("No se abrió el canal de control", "The control channel didn't open"); }
    setsockopt(c, IPPROTO_TCP, TCP_NODELAY, (char*)&one, sizeof one);
    ctl_.Open(c, [this](std::string t) {
      { std::lock_guard<std::mutex> l(m_); clips_.push_back(std::move(t)); }
      if (HWND w = hwnd_) PostMessageW(w, WM_HF_CLIP, 0, 0);
    });
  }
  char name[65] = {}; uint8_t h[12];
  if (!Recv(name, 64) || !Recv(h, 4)) return TA("Conexión incompleta", "Incomplete connection");
  if (BE32(h) != (o_.h265 ? 0x68323635u : 0x68323634u)) return TA("Códec de video inesperado", "Unexpected video codec");
  DWORD no = 0; setsockopt(sock_, SOL_SOCKET, SO_RCVTIMEO, (char*)&no, sizeof no);  // pantalla quieta = sin datos

  gd.hw = av_hwdevice_ctx_alloc(AV_HWDEVICE_TYPE_D3D11VA);
  if (!gd.hw) return TA("Sin memoria", "Out of memory");
  auto* d11 = (AVD3D11VADeviceContext*)((AVHWDeviceContext*)gd.hw->data)->hwctx;
  d11->device = g.dev.Get(); d11->device->AddRef();
  if (av_hwdevice_ctx_init(gd.hw) < 0) return TA("La tarjeta gráfica no decodifica video", "The graphics card can't decode video");
  const AVCodec* codec = avcodec_find_decoder(o_.h265 ? AV_CODEC_ID_HEVC : AV_CODEC_ID_H264);
  gd.ctx = avcodec_alloc_context3(codec);
  gd.ctx->hw_device_ctx = av_buffer_ref(gd.hw); gd.ctx->get_format = PickFormat;
  gd.ctx->flags |= AV_CODEC_FLAG_LOW_DELAY; gd.ctx->thread_count = 1; gd.ctx->extra_hw_frames = 2;
  if (avcodec_open2(gd.ctx, codec, nullptr) < 0) return TA("No se abrió el decodificador", "The decoder didn't open");
  gd.pkt = av_packet_alloc(); gd.fr = av_frame_alloc();
  LatencyMeter lat(serial_, g.dev.Get(), g.ctx.Get());
  std::vector<uint8_t> config, data;
  int session_w = 0, session_h = 0;
  bool shown = false; frames_ = 0; vw_ = vh_ = 0;
  ULONGLONG t0 = GetTickCount64();
  while (!closing_ && Recv(h, 12)) {
    if (h[0] & 0x80) { session_w = BE32(h + 4); session_h = BE32(h + 8); continue; }  // sesion nueva (giro): el tamano llega en el propio video
    uint64_t pf = (uint64_t)BE32(h) << 32 | BE32(h + 4); uint32_t len = BE32(h + 8);
    if (!len || len > 64u * 1024 * 1024) return TA("Datos de video inválidos", "Invalid video data");
    bool is_cfg = (pf >> 62) & 1;
    data.clear();
    if (!is_cfg) data.swap(config);  // SPS/PPS van delante del cuadro siguiente
    size_t off = data.size();
    data.resize(off + len);
    if (!Recv(data.data() + off, (int)len)) break;
    if (is_cfg) { rec_.Config(data.data(), data.size(), session_w, session_h, o_.h265); config.swap(data); continue; }
    rec_.Video(data.data() + off, len, (int64_t)(pf & ((1ull << 61) - 1)), (pf >> 61) & 1);
    if (av_new_packet(gd.pkt, (int)data.size()) < 0) return TA("Sin memoria", "Out of memory");
    memcpy(gd.pkt->data, data.data(), data.size());
    gd.pkt->pts = gd.pkt->dts = (int64_t)(pf & ((1ull << 61) - 1));
    int rc = avcodec_send_packet(gd.ctx, gd.pkt); av_packet_unref(gd.pkt);
    if (rc < 0) { if (o_.h265 && !shown) return TA("La tarjeta gráfica no decodifica H.265", "The graphics card can't decode H.265"); continue; }
    while (avcodec_receive_frame(gd.ctx, gd.fr) == 0) {
      if (gd.fr->format == AV_PIX_FMT_D3D11) {
        if (gd.fr->width != vw_ || gd.fr->height != vh_) {  // primer cuadro o giro
          vw_ = gd.fr->width; vh_ = gd.fr->height;
          if (HWND w = hwnd_) PostMessageW(w, WM_HF_FIT, vw_, vh_);
        }
        bool drawn = Draw(g, (ID3D11Texture2D*)gd.fr->data[0], (UINT)(intptr_t)gd.fr->data[1], vw_, vh_);
        { std::lock_guard<std::mutex> l(frame_m_); if (!last_) last_ = av_frame_alloc(); av_frame_unref(last_); av_frame_ref(last_, gd.fr); }
        if (drawn) { frames_++; lat.Sample(gd.fr->pts); }
        if (drawn && !shown) { shown = shown_ = true; if (screen_off_) ctl_.DisplayPower(false); ev_(serial_, "conectado", name, 0); }
      }
      av_frame_unref(gd.fr);
      if (g.lost) return TA("Se reinició la tarjeta gráfica", "The graphics card was reset");
    }
    ULONGLONG t = GetTickCount64();
    if (t - t0 >= 1000) { 
      double f = frames_ * 1000.0 / (t - t0), ms = lat.TakeMs();
      PostStatus(true, f, ms);
      ev_(serial_, "fps", "", f); if (ms > 0) ev_(serial_, "lat", "", ms);
      frames_ = 0; t0 = t;
    }
  }
  return TA("Teléfono desconectado", "Phone disconnected");
}

bool PhoneSession::Draw(Gfx& g, ID3D11Texture2D* t, UINT slice, int sw, int sh) {
  int W = cw_, H = ch_;
  if (W < 1 || H < 1) return true;
  if (W != g.w || H != g.h) {
    if (FAILED(g.sc->ResizeBuffers(0, W, H, DXGI_FORMAT_UNKNOWN, g.tear ? DXGI_SWAP_CHAIN_FLAG_ALLOW_TEARING : 0))) { g.lost = true; return false; }
    g.w = W; g.h = H;
  }
  if (sw != g.sw || sh != g.sh || W != g.dw || H != g.dh) {
    g.vp.Reset(); g.en.Reset();
    D3D11_VIDEO_PROCESSOR_CONTENT_DESC cd{}; cd.InputFrameFormat = D3D11_VIDEO_FRAME_FORMAT_PROGRESSIVE;
    cd.InputFrameRate = {60, 1}; cd.OutputFrameRate = {60, 1};
    cd.InputWidth = sw; cd.InputHeight = sh; cd.OutputWidth = W; cd.OutputHeight = H; cd.Usage = D3D11_VIDEO_USAGE_OPTIMAL_SPEED;
    if (FAILED(g.vd->CreateVideoProcessorEnumerator(&cd, &g.en)) || FAILED(g.vd->CreateVideoProcessor(g.en.Get(), 0, &g.vp))) { g.lost = true; return false; }
    g.vc->VideoProcessorSetStreamAutoProcessingMode(g.vp.Get(), 0, FALSE);
    D3D11_VIDEO_PROCESSOR_COLOR_SPACE in{}; in.YCbCr_Matrix = 1; in.Nominal_Range = 1; g.vc->VideoProcessorSetStreamColorSpace(g.vp.Get(), 0, &in);
    D3D11_VIDEO_PROCESSOR_COLOR_SPACE out{}; out.Nominal_Range = 2; g.vc->VideoProcessorSetOutputColorSpace(g.vp.Get(), &out);
    double k = std::min((double)W / sw, (double)H / sh);
    int dw = std::max(1, (int)(sw * k)), dh = std::max(1, (int)(sh * k)), x = (W - dw) / 2, y = (H - dh) / 2;
    RECT src{0, 0, sw, sh}, dst{x, y, x + dw, y + dh};
    g.vc->VideoProcessorSetStreamSourceRect(g.vp.Get(), 0, TRUE, &src);
    g.vc->VideoProcessorSetStreamDestRect(g.vp.Get(), 0, TRUE, &dst);
    g.sw = sw; g.sh = sh; g.dw = W; g.dh = H;
  }
  ComPtr<ID3D11Texture2D> bb; if (FAILED(g.sc->GetBuffer(0, IID_PPV_ARGS(&bb)))) return false;
  D3D11_VIDEO_PROCESSOR_INPUT_VIEW_DESC id{}; id.ViewDimension = D3D11_VPIV_DIMENSION_TEXTURE2D; id.Texture2D.ArraySlice = slice;
  D3D11_VIDEO_PROCESSOR_OUTPUT_VIEW_DESC od{}; od.ViewDimension = D3D11_VPOV_DIMENSION_TEXTURE2D;
  ComPtr<ID3D11VideoProcessorInputView> iv; ComPtr<ID3D11VideoProcessorOutputView> ov;
  if (FAILED(g.vd->CreateVideoProcessorInputView(t, g.en.Get(), &id, &iv)) || FAILED(g.vd->CreateVideoProcessorOutputView(bb.Get(), g.en.Get(), &od, &ov))) return false;
  D3D11_VIDEO_PROCESSOR_STREAM st{}; st.Enable = TRUE; st.pInputSurface = iv.Get();
  if (FAILED(g.vc->VideoProcessorBlt(g.vp.Get(), ov.Get(), 0, 1, &st))) return false;
  HRESULT hr = g.sc->Present(0, g.tear ? DXGI_PRESENT_ALLOW_TEARING : 0);
  if (hr == DXGI_ERROR_DEVICE_REMOVED || hr == DXGI_ERROR_DEVICE_RESET) { g.lost = true; return false; }
  return SUCCEEDED(hr);
}
}  // namespace hf
