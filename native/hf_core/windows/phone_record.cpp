// Grabacion y captura de pantalla de un telefono.
#include "phone_session.h"
#include <objidl.h>
namespace Gdiplus { using std::max; using std::min; }
#include <gdiplus.h>
#include <cstring>
#include <fstream>
#include <random>
extern "C" {
#include <libavutil/frame.h>
#include <libavutil/pixfmt.h>
}
using Microsoft::WRL::ComPtr;
namespace hf {
static uint32_t B32(const uint8_t* p) { return (uint32_t)p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3]; }
static std::string Trim(std::string s) {
  while (!s.empty() && isspace((unsigned char)s.back())) s.pop_back();
  return s;
}
static bool RecvN(SOCKET s, void* p, int n) {
  char* c = (char*)p;
  while (n > 0) { int r = recv(s, c, n, 0); if (r <= 0) return false; c += r; n -= r; }
  return true;
}

void PhoneSession::SetRec(int s) {
  rec_state_ = s;
  if (HWND h = hwnd_) PostMessageW(h, WM_HF_REC, 0, 0);
}
void PhoneSession::ToggleRecording() { if (rec_state_) StopRecording(); else StartRecording(); }
void PhoneSession::StartRecording() {
  std::lock_guard<std::mutex> l(rec_m_);
  if (rec_state_ || closing_ || !vw_) return;
  { std::lock_guard<std::mutex> k(m_); if (!online_ || sock_ == INVALID_SOCKET) return; }
  if (rec_th_.joinable()) rec_th_.join();
  rec_stop_ = false;
  SetRec(REC_PREPARING);
  ev_(serial_, "rec", "preparando", 0);
  rec_th_ = std::thread([this] { RecordThread(); });
}
void PhoneSession::StopRecording() {
  std::lock_guard<std::mutex> l(m_);
  rec_stop_ = true;
  if (rec_sock_ != INVALID_SOCKET) shutdown(rec_sock_, SD_BOTH);
  cv_.notify_all();
}
void PhoneSession::EndRecording() {
  std::lock_guard<std::mutex> l(rec_m_);
  StopRecording();
  if (rec_th_.joinable()) rec_th_.join();
}
void PhoneSession::PauseRecording() {
  if (rec_state_ == REC_ON) { rec_.Pause(true); SetRec(REC_PAUSED); }
  else if (rec_state_ == REC_PAUSED) { rec_.Pause(false); ctl_.ResetVideo(); SetRec(REC_ON); }
}
void PhoneSession::ToggleTouches() {
  std::lock_guard<std::mutex> l(th_m_);
  if (touch_busy_.exchange(true)) return;
  bool on = !touches_;
  touches_ = on;
  SetRec(rec_state_);
  ev_(serial_, "toques", on ? "1" : "0", 0);
  if (touch_th_.joinable()) touch_th_.join();
  touch_th_ = std::thread([this, on] {
    if (!touches_fixed_) Adb(serial_, std::string("shell settings put system show_touches ") + (on ? "1" : "0"));
    touch_busy_ = false;
  });
}

// Una segunda sesion de scrcpy, solo mientras se graba: trae el audio y enciende "mostrar
// toques". Su proceso de limpieza vive en el telefono, asi que los toques vuelven a como
// estaban aunque se suelte el cable o la app se cierre mal.
void PhoneSession::RecordThread() {
  std::random_device rd;
  char scid[16];
  snprintf(scid, sizeof scid, "4846%04x", rd() & 0xffff);
  std::string jar = std::string("/data/local/tmp/hf-mirror-") + scid + ".jar";
  std::string info = Adb(serial_, "shell \"getprop ro.build.version.sdk; settings get system show_touches\"");
  int sdk = atoi(info.c_str());
  size_t nl = info.find('\n');
  touches_fixed_ = nl != std::string::npos && Trim(info.substr(nl + 1)) == "1";  // ya encendidos: no se tocan
  bool audio = audio_ && sdk >= 30, has_audio = false;
  int port = 0;
  HANDLE proc = nullptr;
  SOCKET a = INVALID_SOCKET, c = INVALID_SOCKET;
  std::vector<uint8_t> acfg;
  if (!rec_stop_ && (audio || !touches_fixed_)) {
    Adb(serial_, "push \"" + ExeDir() + "\\scrcpy-server\" " + jar);
    port = atoi(Adb(serial_, std::string("forward tcp:0 localabstract:scrcpy_") + scid).c_str());
    // Android 13+ puede copiar el audio sin silenciar el telefono.
    std::string args = !audio ? std::string(" audio=false") : std::string(" audio_codec=aac audio_bit_rate=160000 ") +
        (sdk >= 33 ? "audio_source=playback audio_dup=true" : "audio_source=output");
    if (port)
      proc = AdbStart(serial_, "shell CLASSPATH=" + jar + " app_process / com.genymobile.scrcpy.Server 5.0.1 scid=" + scid +
          " log_level=warn video=false" + args + " control=true clipboard_autosync=false power_on=false tunnel_forward=true show_touches=" +
          (touches_fixed_ ? "false" : "true"));
    sockaddr_in ad{};
    ad.sin_family = AF_INET;
    ad.sin_port = htons((u_short)port);
    ad.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    auto link = [&](bool probe) {
      SOCKET s = socket(AF_INET, SOCK_STREAM, 0);
      DWORD to = 4000;
      setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, (char*)&to, sizeof to);
      char d;
      if (connect(s, (sockaddr*)&ad, sizeof ad) == 0 && (!probe || recv(s, &d, 1, 0) == 1)) return s;
      closesocket(s);
      return (SOCKET)INVALID_SOCKET;
    };
    for (int i = 0; proc && i < 60 && a == INVALID_SOCKET && !rec_stop_; i++)
      if ((a = link(true)) == INVALID_SOCKET && WaitForSingleObject(proc, 80) == WAIT_OBJECT_0) break;
    if (a != INVALID_SOCKET) {
      { std::lock_guard<std::mutex> l(m_); rec_sock_ = a; }
      char name[64];
      uint8_t h[12];
      if (audio) c = link(false);
      if (RecvN(a, name, 64) && audio && RecvN(a, h, 4) && B32(h) == 0x00616163 && RecvN(a, h, 12) && (h[0] & 0x40)) {
        uint32_t n = B32(h + 8);
        if (n && n < 4096) {
          acfg.resize(n);
          has_audio = RecvN(a, acfg.data(), (int)n);
        }
      }
      if (!has_audio) acfg.clear();
      DWORD no = 0;
      setsockopt(a, SOL_SOCKET, SO_RCVTIMEO, (char*)&no, sizeof no);
    }
    if (!touches_fixed_ && !touches_) Adb(serial_, "shell settings put system show_touches 0");
  }
  std::string dir = RecordFolder();
  if (!rec_stop_ && !closing_ && !dir.empty()) {
    rec_.Begin(dir + "\\" + NowName(), RecordMkv(), acfg, [this](const std::string& p, const std::string& e) {
      ev_(serial_, "rec", e.empty() ? "archivo:" + p : "error:" + e, 0);
    });
    ctl_.ResetVideo();  // pide un cuadro clave para empezar ya
    SetRec(REC_ON);
    ev_(serial_, "rec", audio && !has_audio ? "grabando_sin_audio" : "grabando", 0);
    if (has_audio) {
      uint8_t h[12];
      std::vector<uint8_t> d;
      while (!rec_stop_ && !rec_.Failed() && RecvN(a, h, 12)) {
        uint64_t pf = (uint64_t)B32(h) << 32 | B32(h + 4);
        uint32_t n = B32(h + 8);
        if (!n || n > 1u << 20) break;
        d.resize(n);
        if (!RecvN(a, d.data(), (int)n)) break;
        if (!(pf >> 62 & 1)) rec_.Audio(d.data(), n, (int64_t)(pf & ((1ull << 61) - 1)));
      }
    }
    // Sin audio, o si el audio se corta, el video sigue hasta que se detenga.
    {
      std::unique_lock<std::mutex> l(m_);
      while (!rec_stop_ && !closing_ && !rec_.Failed()) cv_.wait_for(l, std::chrono::milliseconds(300));
    }
    SetRec(REC_SAVING);
    rec_.Finish();
  }
  bool on;
  {
    std::lock_guard<std::mutex> l(m_);
    rec_sock_ = INVALID_SOCKET;
    on = online_;
  }
  if (a != INVALID_SOCKET) closesocket(a);
  if (c != INVALID_SOCKET) closesocket(c);
  if (proc) {
    if (WaitForSingleObject(proc, on ? 3000 : 0) != WAIT_OBJECT_0) TerminateProcess(proc, 1);
    CloseHandle(proc);
  }
  if (port) Adb(serial_, "forward --remove tcp:" + std::to_string(port));
  if (on && port) Adb(serial_, "shell rm -f " + jar);
  SetRec(REC_NONE);
  ev_(serial_, "rec", "fin", 0);
}

// Giro fijado: se anota en disco para devolverlo aunque la app se cierre con el cable suelto.
std::wstring PhoneSession::RotationFile() const {
  wchar_t b[MAX_PATH];
  if (!GetEnvironmentVariableW(L"APPDATA", b, MAX_PATH)) return L"";
  std::wstring d = std::wstring(b) + L"\\HF Mirror";
  CreateDirectoryW(d.c_str(), nullptr);
  std::wstring s;
  for (char ch : serial_) s += isalnum((unsigned char)ch) ? (wchar_t)ch : L'_';
  return d + L"\\giro-" + s + L".txt";
}
void PhoneSession::SaveRotation() {
  std::wstring f = RotationFile();
  if (f.empty()) return;
  if (rot_orig_.empty()) DeleteFileW(f.c_str());
  else std::ofstream(f.c_str()) << rot_orig_;
}
void PhoneSession::LoadRotation() {
  std::ifstream in(RotationFile().c_str());
  std::string s;
  std::getline(in, s);
  if (s == "free" || (s.size() == 6 && s.compare(0, 5, "lock ") == 0 && s[5] >= '0' && s[5] <= '3')) rot_orig_ = s;
}

// "Mantener despierto": el servidor lo devuelve al cerrar, pero si otra sesion empieza antes
// de que termine, tomaria el valor cambiado como original. Por eso se anota aqui el verdadero.
void PhoneSession::AwakeBegin() {
  wchar_t b[MAX_PATH];
  std::string hw;
  for (char ch : Trim(Adb(serial_, "shell getprop ro.serialno"))) if (isalnum((unsigned char)ch)) hw += ch;
  awake_orig_.clear();
  if (hw.empty() || !GetEnvironmentVariableW(L"APPDATA", b, MAX_PATH)) return;
  std::wstring d = std::wstring(b) + L"\\HF Mirror";
  CreateDirectoryW(d.c_str(), nullptr);
  awake_file_ = WideToUtf8(d + L"\\despierto-") + hw + ".txt";
  auto valid = [](const std::string& v) { return !v.empty() && v.size() < 3 && isdigit((unsigned char)v[0]) && isdigit((unsigned char)v.back()); };
  std::string v;
  { std::ifstream in(Utf8ToWide(awake_file_).c_str()); std::getline(in, v); }
  if (valid(v)) {
    Adb(serial_, "shell settings put global stay_on_while_plugged_in " + v);
  } else {
    v = Trim(Adb(serial_, "shell settings get global stay_on_while_plugged_in"));
    if (v == "null") v = "0";
    if (!o_.awake || !valid(v)) return;
    std::ofstream(Utf8ToWide(awake_file_).c_str()) << v;
  }
  awake_orig_ = v;
}
void PhoneSession::AwakeEnd() {
  if (awake_orig_.empty()) return;
  Sleep(500);  // deja terminar la limpieza del servidor
  Adb(serial_, "shell settings put global stay_on_while_plugged_in " + awake_orig_);
  if (Trim(Adb(serial_, "shell settings get global stay_on_while_plugged_in")) == awake_orig_) DeleteFileW(Utf8ToWide(awake_file_).c_str());
  awake_orig_.clear();
}

// Captura: lee de la GPU el ultimo cuadro, lo pasa a BGRA y lo guarda como PNG.
void PhoneSession::Screenshot() {
  std::lock_guard<std::mutex> l(th_m_);
  if (shot_busy_.exchange(true)) return;
  if (shot_th_.joinable()) shot_th_.join();
  shot_th_ = std::thread([this] {
    std::string p = TakeShot();
    if (HWND h = hwnd_) PostMessageW(h, WM_HF_SHOT, !p.empty(), 0);
    if (!p.empty()) ev_(serial_, "captura", p, 0);
    shot_busy_ = false;
  });
}
std::string PhoneSession::TakeShot() {
  int w, h;
  std::vector<uint8_t> px;
  ComPtr<ID3D11Texture2D> st;
  ComPtr<ID3D11DeviceContext> ctx;
  UINT H;
  {
    std::lock_guard<std::mutex> l(frame_m_);
    if (!last_ || !last_->data[0]) return "";
    auto* t = (ID3D11Texture2D*)last_->data[0];
    UINT slice = (UINT)(intptr_t)last_->data[1];
    D3D11_TEXTURE2D_DESC d;
    t->GetDesc(&d);
    w = last_->width;
    h = last_->height;
    H = d.Height;
    if (d.Format != DXGI_FORMAT_NV12) return "";
    ComPtr<ID3D11Device> dev;
    t->GetDevice(&dev);
    dev->GetImmediateContext(&ctx);
    d.ArraySize = d.MipLevels = 1;
    d.Usage = D3D11_USAGE_STAGING;
    d.BindFlags = d.MiscFlags = 0;
    d.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
    if (FAILED(dev->CreateTexture2D(&d, nullptr, &st))) return "";
    ctx->CopySubresourceRegion(st.Get(), 0, 0, 0, 0, t, slice, nullptr);
  }
  D3D11_MAPPED_SUBRESOURCE m{};
  ctx->Flush();
  HRESULT hr = DXGI_ERROR_WAS_STILL_DRAWING;  // sin esperar dentro de Map: bloquearia al hilo de video
  for (int i = 0; i < 200 && hr == DXGI_ERROR_WAS_STILL_DRAWING; i++) {
    hr = ctx->Map(st.Get(), 0, D3D11_MAP_READ, D3D11_MAP_FLAG_DO_NOT_WAIT, &m);
    if (hr == DXGI_ERROR_WAS_STILL_DRAWING) Sleep(5);
  }
  if (FAILED(hr)) return "";
  SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL);
  px.resize((size_t)w * h * 4);
  const size_t pitch = m.RowPitch;
  auto* Y = (const uint8_t*)m.pData;
  auto* UV = Y + pitch * H;
  auto cl = [](int v) { return (uint8_t)(v < 0 ? 0 : v > 255 ? 255 : v); };
  for (int y = 0; y < h; y++)
    for (int x = 0; x < w; x++) {  // BT.709, rango limitado: igual que en Draw
      int c = 298 * (Y[y * pitch + x] - 16), u = UV[(y / 2) * pitch + (x & ~1)] - 128, v = UV[(y / 2) * pitch + (x | 1)] - 128;
      uint8_t* o = &px[((size_t)y * w + x) * 4];
      o[0] = cl((c + 541 * u + 128) >> 8);
      o[1] = cl((c - 55 * u - 136 * v + 128) >> 8);
      o[2] = cl((c + 459 * v + 128) >> 8);
      o[3] = 255;
    }
  ctx->Unmap(st.Get(), 0);
  std::string dir = MediaFolder(true);
  if (dir.empty()) return "";
  std::string path = FreeName(dir + TA("\\Captura ", "\\Screenshot ") + NowName(), ".png");
  ULONG_PTR tok;
  Gdiplus::GdiplusStartupInput in;
  Gdiplus::GdiplusStartup(&tok, &in, nullptr);
  bool ok;
  {
    CLSID png;
    (void)CLSIDFromString(L"{557CF406-1A04-11D3-9A73-0000F81EF32E}", &png);
    Gdiplus::Bitmap b(w, h, w * 4, PixelFormat32bppRGB, px.data());
    ok = b.Save(Utf8ToWide(path).c_str(), &png, nullptr) == Gdiplus::Ok;
  }
  Gdiplus::GdiplusShutdown(tok);
  if (!ok) return "";
  std::lock_guard<std::mutex> l(m_);
  shot_px_ = std::move(px);
  shot_w_ = w;
  shot_h_ = h;
  return path;
}
void PhoneSession::ShotToClipboard(HWND hw) {
  std::vector<uint8_t> px;
  int w, h;
  {
    std::lock_guard<std::mutex> l(m_);
    px.swap(shot_px_);
    w = shot_w_;
    h = shot_h_;
  }
  if (px.empty()) return;
  bool open = false;
  for (int i = 0; i < 10 && !(open = OpenClipboard(hw)); i++) Sleep(10);
  if (!open) return;
  EmptyClipboard();
  if (HGLOBAL g = GlobalAlloc(GMEM_MOVEABLE, sizeof(BITMAPINFOHEADER) + px.size())) {
    auto* b = (BITMAPINFOHEADER*)GlobalLock(g);
    *b = {sizeof *b, w, h, 1, 32, BI_RGB};
    auto* o = (uint8_t*)(b + 1);
    for (int y = 0; y < h; y++) memcpy(o + (size_t)y * w * 4, &px[(size_t)(h - 1 - y) * w * 4], (size_t)w * 4);
    GlobalUnlock(g);
    if (!SetClipboardData(CF_DIB, g)) GlobalFree(g);
  }
  CloseClipboard();
}
}  // namespace hf
