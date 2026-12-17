#include "hf_core_plugin.h"
#include <flutter/event_stream_handler_functions.h>
#include <knownfolders.h>
#include <optional>
using flutter::EncodableList; using flutter::EncodableMap; using flutter::EncodableValue;
namespace hf_core {
void HfCorePlugin::RegisterWithRegistrar(flutter::PluginRegistrarWindows* r) { r->AddPlugin(std::make_unique<HfCorePlugin>(r)); }
LRESULT CALLBACK HfCorePlugin::MsgProc(HWND h, UINT m, WPARAM w, LPARAM l) {
  auto* p = (HfCorePlugin*)GetWindowLongPtrW(h, GWLP_USERDATA);
  if (m == WM_APP && p) {
    std::deque<std::function<void()>> q;
    { std::lock_guard<std::mutex> g(p->qm_); q.swap(p->q_); }
    for (auto& f : q) f();
    return 0;
  }
  auto app = [p](const char* st) { p->Send({{EncodableValue("tipo"), EncodableValue("app")}, {EncodableValue("estado"), EncodableValue(st)}}); };
  if (p && m == p->wm_quit_) { p->quitting_ = true; PostMessageW(GetAncestor(p->view_, GA_ROOT), WM_CLOSE, 0, 0); return 0; }  // lo pide el instalador
  if (p && m == p->wm_show_) { app("mostrar"); return 0; }
  if (p && m == p->wm_taskbar_) { if (p->tray_) hf::ShowTray(h, WM_APP + 1, true); return 0; }  // el explorador se reinicio
  if (p && m == WM_APP + 1) {
    if (l == WM_LBUTTONUP) app("mostrar");
    if (l == WM_RBUTTONUP) { int r = hf::TrayMenu(h); 
      if (r == 1) app("mostrar");
      if (r == 2) { p->quitting_ = true; PostMessageW(GetAncestor(p->view_, GA_ROOT), WM_CLOSE, 0, 0); }
    }
    return 0;
  }
  return DefWindowProcW(h, m, w, l);
}
static EncodableValue V(const std::string& s) { return EncodableValue(s); }
HfCorePlugin::HfCorePlugin(flutter::PluginRegistrarWindows* r) {
  WSADATA wd; WSAStartup(MAKEWORD(2, 2), &wd);
  WNDCLASSW c{}; c.lpfnWndProc = MsgProc; c.hInstance = GetModuleHandleW(nullptr); c.lpszClassName = L"HFCoreMsg"; RegisterClassW(&c);
  msg_ = CreateWindowExW(WS_EX_TOOLWINDOW, L"HFCoreMsg", L"", WS_POPUP, 0, 0, 0, 0, nullptr, nullptr, c.hInstance, nullptr);
  wm_show_ = RegisterWindowMessageW(L"HFMirrorMostrar"); wm_quit_ = RegisterWindowMessageW(L"HFMirrorSalir"); wm_taskbar_ = RegisterWindowMessageW(L"TaskbarCreated");
  reg_ = r;
  // Con la bandeja activa, cerrar la ventana principal solo la oculta.
  close_hook_ = r->RegisterTopLevelWindowProcDelegate([this](HWND h, UINT m, WPARAM, LPARAM) -> std::optional<LRESULT> {
    if (m != WM_CLOSE || !tray_ || quitting_) return std::nullopt;
    ShowWindow(h, SW_HIDE);
    return 0;
  });
  if (auto* vw = r->GetView()) view_ = vw->GetNativeWindow();
  SetWindowLongPtrW(msg_, GWLP_USERDATA, (LONG_PTR)this);
  auto* codec = &flutter::StandardMethodCodec::GetInstance();
  mc_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(r->messenger(), "hf_core/metodos", codec);
  mc_->SetMethodCallHandler([this](const auto& call, auto res) {
    const auto* a = std::get_if<EncodableMap>(call.arguments());
    if (!a) { res->Error("args", "Faltan datos"); return; }
    auto num = [&](const char* k, int d) { auto i = a->find(EncodableValue(k)); return i != a->end() && std::holds_alternative<int32_t>(i->second) ? std::get<int32_t>(i->second) : d; };
    if (call.method_name() == "carpetas") { res->Success(EncodableValue(EncodableMap{{V("videos"), V(hf::MediaFolder(false))}, {V("imagenes"), V(hf::MediaFolder(true))}, {V("descargas"), V(hf::KnownFolder(FOLDERID_Downloads))}})); return; }
    if (call.method_name() == "infoVideo") {
      auto pi = a->find(EncodableValue("ruta"));
      if (pi == a->end() || !std::holds_alternative<std::string>(pi->second)) { res->Error("args", "Falta la ruta"); return; }
      std::shared_ptr<flutter::MethodResult<EncodableValue>> r2 = std::move(res);
      jobs_.Run([this, r2, path = std::get<std::string>(pi->second)] {
        auto v = std::make_shared<hf::VideoInfo>(hf::ReadVideoInfo(path));
        Post([r2, v] {
          r2->Success(EncodableValue(EncodableMap{{V("ms"), EncodableValue(v->ms)}, {V("ancho"), EncodableValue(v->w)}, {V("alto"), EncodableValue(v->h)},
            {V("miniAncho"), EncodableValue(v->tw)}, {V("miniAlto"), EncodableValue(v->th)}, {V("mini"), EncodableValue(v->bgra)}}));
        });
      });
      return;
    }
    auto str = [&](const char* k) { auto i = a->find(EncodableValue(k)); return i != a->end() && std::holds_alternative<std::string>(i->second) ? std::get<std::string>(i->second) : std::string(); };
    auto yes = [&](const char* k) { auto i = a->find(EncodableValue(k)); return i != a->end() && std::holds_alternative<bool>(i->second) && std::get<bool>(i->second); };
    const std::string mn = call.method_name();
    if (mn == "ajustes") {
      std::vector<int> keys;
      auto i = a->find(EncodableValue("atajos"));
      if (i != a->end() && std::holds_alternative<EncodableList>(i->second))
        for (auto& v : std::get<EncodableList>(i->second)) if (std::holds_alternative<int32_t>(v)) keys.push_back(std::get<int32_t>(v));
      hf::SetPrefs(str("carpeta"), yes("mkv"), keys);
      hf::SetEnglish(str("idioma") == "en");
      for (auto& s : sessions_) s.second->RefreshTips();
      res->Success(EncodableValue(hf::RecordFolder()));
      return;
    }
    if (mn == "salir") { PostMessageW(msg_, wm_quit_, 0, 0); res->Success(); return; }
    if (mn == "elegirCarpeta") { res->Success(EncodableValue(hf::PickFolder(GetAncestor(view_, GA_ROOT), hf::T(L"Carpeta para las grabaciones", L"Folder for recordings")))); return; }
    if (mn == "elegirApk") { EncodableList l; for (auto& s : hf::PickApk(GetAncestor(view_, GA_ROOT))) l.push_back(EncodableValue(s)); res->Success(EncodableValue(l)); return; }
    if (mn == "bandeja") {
      bool on = yes("activo");
      if (on != tray_) { tray_ = on; hf::ShowTray(msg_, WM_APP + 1, on); }
      if (yes("registrar")) hf::SetAutostart(on);
      res->Success();
      return;
    }
    auto si = a->find(EncodableValue("serial"));
    if (si == a->end() || !std::holds_alternative<std::string>(si->second)) { res->Error("args", "Falta el teléfono"); return; }
    std::string serial = std::get<std::string>(si->second);
    // El serial llega a la linea de comandos de adb: solo se acepta uno que adb haya listado.
    const hf::AdbDevice* dev = nullptr;
    for (auto& d : devices_) if (d.serial == serial) dev = &d;
    auto flag = [&](const char* k, bool d) { auto i = a->find(EncodableValue(k)); return i != a->end() && std::holds_alternative<bool>(i->second) ? std::get<bool>(i->second) : d; };
    if (call.method_name() == "abrir") {
      if (sessions_.count(serial)) sessions_[serial]->Focus();
      else if (!dev || dev->state != "device") { res->Error("no_listo", hf::TA("El teléfono no está listo", "The phone isn't ready")); return; }
      else {
        hf::MirrorOptions o; o.max_size = num("maxSize", 2400); o.fps = num("fps", 60); o.bitrate = num("bitrate", 8000000);
        o.control = flag("control", true); o.screen_off = flag("apagar", false); o.clipboard = flag("portapapeles", true); o.touches = flag("toques", true); o.audio = flag("audio", true);
        o.h265 = flag("h265", false); o.awake = flag("despierto", false); o.pinned = flag("encima", false);
        std::string title = dev->model; auto ti = a->find(EncodableValue("titulo")); if (ti != a->end() && std::holds_alternative<std::string>(ti->second)) title = std::get<std::string>(ti->second);
        sessions_[serial] = std::make_unique<hf::PhoneSession>(serial, title.empty() ? serial : title, o,
          [this](const std::string& s, const std::string& st, const std::string& d, double f) { Post([=] { OnSession(s, st, d, f); }); });
      }
      res->Success();
    } else if (call.method_name() == "cerrar") { auto i = sessions_.find(serial); if (i != sessions_.end()) i->second->Close(); res->Success(); }
    else if (call.method_name() == "aviso") {
      auto i = sessions_.find(serial); auto ti = a->find(EncodableValue("texto"));
      if (i != sessions_.end() && ti != a->end() && std::holds_alternative<std::string>(ti->second)) i->second->Notice(std::get<std::string>(ti->second));
      res->Success();
    }
    else if (call.method_name() == "capturar") { auto i = sessions_.find(serial); if (i != sessions_.end()) i->second->Screenshot(); res->Success(); }
    else if (call.method_name() == "grabar") {
      auto i = sessions_.find(serial);
      if (i != sessions_.end()) { if (flag("activo", true)) i->second->StartRecording(); else i->second->StopRecording(); }
      res->Success();
    }
    else if (call.method_name() == "opciones") {
      auto i = sessions_.find(serial);
      if (i != sessions_.end()) i->second->SetOptions(flag("control", true), flag("apagar", false), flag("portapapeles", true), flag("toques", true), flag("audio", true), flag("encima", false));
      res->Success();
    }
    else res->NotImplemented();
  });
  ec_ = std::make_unique<flutter::EventChannel<EncodableValue>>(r->messenger(), "hf_core/eventos", codec);
  ec_->SetStreamHandler(std::make_unique<flutter::StreamHandlerFunctions<EncodableValue>>(
      [this](const EncodableValue*, std::unique_ptr<flutter::EventSink<EncodableValue>>&& s) -> std::unique_ptr<flutter::StreamHandlerError<EncodableValue>> {
        sink_ = std::move(s); OnDevices(devices_); return nullptr; },
      [this](const EncodableValue*) -> std::unique_ptr<flutter::StreamHandlerError<EncodableValue>> { sink_.reset(); return nullptr; }));
  tracker_.Start([this](std::vector<hf::AdbDevice> d) { Post([this, d] { OnDevices(d); }); });
}
HfCorePlugin::~HfCorePlugin() {
  reg_->UnregisterTopLevelWindowProcDelegate(close_hook_);
  sink_.reset();
  jobs_.Stop();
  tracker_.Stop();
  sessions_.clear();  // espera a que cada sesion limpie el telefono
  if (tray_) hf::ShowTray(msg_, WM_APP + 1, false);
  DestroyWindow(msg_);
}
void HfCorePlugin::Post(std::function<void()> f) {
  { std::lock_guard<std::mutex> l(qm_); q_.push_back(std::move(f)); }
  PostMessageW(msg_, WM_APP, 0, 0);
}
void HfCorePlugin::Send(EncodableMap m) { if (sink_) sink_->Success(EncodableValue(m)); }
void HfCorePlugin::OnDevices(std::vector<hf::AdbDevice> d) {
  devices_ = d;
  EncodableList l;
  for (auto& x : d) l.push_back(EncodableValue(EncodableMap{{V("serial"), V(x.serial)}, {V("estado"), V(x.state)}, {V("modelo"), V(x.model)}}));
  for (auto& s : sessions_) {
    bool on = false; for (auto& x : d) if (x.serial == s.first && x.state == "device") on = true;
    s.second->SetOnline(on);
  }
  Send({{V("tipo"), V("dispositivos")}, {V("lista"), EncodableValue(l)}});
}
void HfCorePlugin::OnSession(std::string serial, std::string state, std::string detail, double fps) {
  if (state == "fps" || state == "lat") { Send({{V("tipo"), V(state)}, {V("serial"), V(serial)}, {V("valor"), EncodableValue(fps)}}); return; }
  if (state == "clip_pc" || state == "clip_tel") { Send({{V("tipo"), V("portapapeles")}, {V("serial"), V(serial)}, {V("origen"), V(state == "clip_pc" ? "pc" : "telefono")}, {V("texto"), V(detail)}}); return; }
  if (state == "rec") {
    size_t c = detail.find(':');
    Send({{V("tipo"), V("grabacion")}, {V("serial"), V(serial)}, {V("estado"), V(detail.substr(0, c))}, {V("detalle"), V(c == std::string::npos ? "" : detail.substr(c + 1))}});
    return;
  }
  if (state == "captura" || state == "toques" || state == "soltar") { Send({{V("tipo"), V(state)}, {V("serial"), V(serial)}, {V("detalle"), V(detail)}}); return; }
  if (state == "cerrado") sessions_.erase(serial);
  Send({{V("tipo"), V("sesion")}, {V("serial"), V(serial)}, {V("estado"), V(state)}, {V("detalle"), V(detail)}});
}
}  // namespace hf_core
