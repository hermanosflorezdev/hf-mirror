// Soltar archivos sobre la ventana del telefono y elegirlos con el boton Enviar.
#include "phone_session.h"
#include <ole2.h>
#include <shlobj.h>
#include <shellapi.h>
#include <shobjidl.h>
namespace hf {
using Microsoft::WRL::ComPtr;

static std::vector<std::wstring> FilesOf(IDataObject* d) {
  std::vector<std::wstring> out;
  FORMATETC f{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
  STGMEDIUM m{};
  if (!d || FAILED(d->GetData(&f, &m))) return out;
  if (HDROP h = (HDROP)GlobalLock(m.hGlobal)) {
    UINT n = DragQueryFileW(h, 0xFFFFFFFF, nullptr, 0);
    for (UINT i = 0; i < n; i++) {
      std::wstring p(DragQueryFileW(h, i, nullptr, 0) + 1, 0);
      DragQueryFileW(h, i, p.data(), (UINT)p.size());
      p.pop_back();
      out.push_back(p);
    }
    GlobalUnlock(m.hGlobal);
  }
  ReleaseStgMedium(&m);
  return out;
}

// Vive lo mismo que la ventana: Windows la suelta con RevokeDragDrop.
class DropTarget : public IDropTarget {
 public:
  explicit DropTarget(PhoneSession* s) : s_(s) {}
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID id, void** o) override {
    if (id != IID_IUnknown && id != IID_IDropTarget) { *o = nullptr; return E_NOINTERFACE; }
    *o = static_cast<IDropTarget*>(this);
    AddRef();
    return S_OK;
  }
  ULONG STDMETHODCALLTYPE AddRef() override { return ++n_; }
  ULONG STDMETHODCALLTYPE Release() override { ULONG n = --n_; if (!n) delete this; return n; }
  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject* d, DWORD, POINTL, DWORD* e) override {
    auto f = FilesOf(d);
    ok_ = !f.empty() && s_->DragBegin(f);
    *e = ok_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    return S_OK;
  }
  HRESULT STDMETHODCALLTYPE DragOver(DWORD, POINTL, DWORD* e) override { *e = ok_ ? DROPEFFECT_COPY : DROPEFFECT_NONE; return S_OK; }
  HRESULT STDMETHODCALLTYPE DragLeave() override { s_->DragEnd(); return S_OK; }
  HRESULT STDMETHODCALLTYPE Drop(IDataObject* d, DWORD, POINTL, DWORD* e) override {
    s_->DragEnd();
    *e = ok_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    if (ok_) s_->SendFiles(FilesOf(d));
    return S_OK;
  }
 private:
  PhoneSession* s_;
  ULONG n_ = 1;
  bool ok_ = false;
};

void PhoneSession::RegisterDrop(HWND h) {
  auto* t = new DropTarget(this);
  RegisterDragDrop(h, t);
  t->Release();
}
bool PhoneSession::DragBegin(const std::vector<std::wstring>& f) {
  { std::lock_guard<std::mutex> l(m_); if (!online_ || sock_ == INVALID_SOCKET) return false; }
  ULONGLONG total = 0;
  bool dirs = false;
  for (auto& p : f) {
    WIN32_FILE_ATTRIBUTE_DATA a{};
    if (!GetFileAttributesExW(p.c_str(), GetFileExInfoStandard, &a)) continue;
    if (a.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) dirs = true;
    else total += (ULONGLONG)a.nFileSizeHigh << 32 | a.nFileSizeLow;
  }
  std::wstring info = std::to_wstring(f.size()) + (f.size() == 1 ? T(L" archivo", L" file") : T(L" archivos", L" files"));
  if (!dirs) {
    wchar_t b[32];
    if (total >= 1048576) swprintf_s(b, L" · %llu MB", total / 1048576);
    else swprintf_s(b, L" · %llu KB", total / 1024);
    info += b;
  }
  HWND v = video_;
  RECT r;
  GetWindowRect(v, &r);
  int w = r.right - r.left, hh = r.bottom - r.top;
  if (w < 1 || hh < 1) return true;
  if (!overlay_)
    overlay_ = CreateWindowExW(WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE, L"Static", L"", WS_POPUP,
                               0, 0, 1, 1, hwnd_, nullptr, GetModuleHandleW(nullptr), nullptr);
  BITMAPINFO bi{};
  bi.bmiHeader = {sizeof(BITMAPINFOHEADER), w, -hh, 1, 32, BI_RGB};
  void* bits = nullptr;
  HDC scr = GetDC(nullptr), dc = CreateCompatibleDC(scr);
  if (HBITMAP bm = CreateDIBSection(dc, &bi, DIB_RGB_COLORS, &bits, nullptr, 0)) {
    auto old = SelectObject(dc, bm);
    ui_.PaintDrop(bits, w, hh, info);
    POINT src{0, 0}, dst{r.left, r.top};
    SIZE sz{w, hh};
    BLENDFUNCTION bf{AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
    UpdateLayeredWindow(overlay_, scr, &dst, &sz, dc, &src, 0, &bf, ULW_ALPHA);
    ShowWindow(overlay_, SW_SHOWNOACTIVATE);
    SelectObject(dc, old);
    DeleteObject(bm);
  }
  DeleteDC(dc);
  ReleaseDC(nullptr, scr);
  return true;
}
// Aviso breve sobre la parte baja del video.
void PhoneSession::ShowToast(HWND h) {
  RECT r;
  GetWindowRect(video_, &r);
  int vw = r.right - r.left, m = MulDiv(12, GetDpiForWindow(h), 96);
  if (toast_text_.empty() || IsIconic(h) || vw < 80) return;
  SIZE z = ui_.ToastSize(toast_text_, std::min(vw - 2 * m, MulDiv(380, GetDpiForWindow(h), 96)));
  if (!toast_)
    toast_ = CreateWindowExW(WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE, L"Static", L"", WS_POPUP,
                             0, 0, 1, 1, h, nullptr, GetModuleHandleW(nullptr), nullptr);
  BITMAPINFO bi{};
  bi.bmiHeader = {sizeof(BITMAPINFOHEADER), z.cx, -z.cy, 1, 32, BI_RGB};
  void* bits = nullptr;
  HDC scr = GetDC(nullptr), dc = CreateCompatibleDC(scr);
  if (HBITMAP bm = CreateDIBSection(dc, &bi, DIB_RGB_COLORS, &bits, nullptr, 0)) {
    auto old = SelectObject(dc, bm);
    ui_.PaintToast(bits, z.cx, z.cy, toast_text_, toast_text_.compare(0, 5, L"Error") == 0);
    POINT src{0, 0}, dst{r.left + (vw - z.cx) / 2, r.bottom - z.cy - 4 * m};
    BLENDFUNCTION bf{AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
    UpdateLayeredWindow(toast_, scr, &dst, &z, dc, &src, 0, &bf, ULW_ALPHA);
    ShowWindow(toast_, SW_SHOWNOACTIVATE);
    SelectObject(dc, old);
    DeleteObject(bm);
  }
  DeleteDC(dc);
  ReleaseDC(nullptr, scr);
}
void PhoneSession::DragEnd() { if (overlay_) ShowWindow(overlay_, SW_HIDE); }
void PhoneSession::SendFiles(const std::vector<std::wstring>& f) {
  std::string s;
  for (auto& p : f) s += (s.empty() ? "" : "\n") + WideToUtf8(p);
  if (!s.empty()) ev_(serial_, "soltar", s, 0);
}
void PhoneSession::PickFiles(HWND h) {
  ComPtr<IFileOpenDialog> d;
  if (picking_ || FAILED(CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&d)))) return;
  picking_ = true;
  d->SetOptions(FOS_ALLOWMULTISELECT | FOS_FORCEFILESYSTEM | FOS_FILEMUSTEXIST);
  d->SetTitle(T(L"Enviar archivos al teléfono", L"Send files to the phone"));
  ComPtr<IShellItemArray> a;
  std::vector<std::wstring> f;
  if (SUCCEEDED(d->Show(h)) && SUCCEEDED(d->GetResults(&a))) {
    DWORD n = 0;
    a->GetCount(&n);
    for (DWORD i = 0; i < n; i++) {
      ComPtr<IShellItem> it;
      PWSTR p = nullptr;
      if (SUCCEEDED(a->GetItemAt(i, &it)) && SUCCEEDED(it->GetDisplayName(SIGDN_FILESYSPATH, &p))) { f.push_back(p); CoTaskMemFree(p); }
    }
  }
  picking_ = false;
  SendFiles(f);
}
void PhoneSession::Notice(const std::string& t) {
  { std::lock_guard<std::mutex> l(m_); notice_text_ = Utf8ToWide(t); }
  if (HWND h = hwnd_) PostMessageW(h, WM_HF_NOTICE, 0, 0);
}
}  // namespace hf
