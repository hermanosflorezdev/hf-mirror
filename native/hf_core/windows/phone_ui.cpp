#include "phone_ui.h"
#include "prefs.h"
#include <objidl.h>
#include <algorithm>
#include <cmath>
#include <iterator>
#include <mutex>
namespace Gdiplus { using std::max; using std::min; }
#include <gdiplus.h>
using namespace Gdiplus;
namespace hf {
static void Start() { static std::once_flag f; std::call_once(f, [] { ULONG_PTR t; GdiplusStartupInput in; GdiplusStartup(&t, &in, nullptr); }); }

// Lector de trazos SVG: M L H V Z A (absolutos y relativos), suficiente para los iconos del diseno.
static void AddPath(GraphicsPath& g, const char* p) {
  double x = 0, y = 0, sx = 0, sy = 0; char cmd = 0;
  auto num = [&] { while (*p == ' ' || *p == ',') p++; char* e; double v = strtod(p, &e); p = e; return v; };
  while (*p) {
    while (*p == ' ' || *p == ',') p++;
    if (!*p) break;
    if (isalpha((unsigned char)*p)) cmd = *p++;
    bool r = islower((unsigned char)cmd) != 0; double ox = r ? x : 0, oy = r ? y : 0, nx = x, ny = y;
    const char* before = p;
    switch (toupper(cmd)) {
      case 'M': x = ox + num(); y = oy + num(); sx = x; sy = y; g.StartFigure(); cmd = r ? 'l' : 'L'; continue;
      case 'L': nx = ox + num(); ny = oy + num(); break;
      case 'H': nx = ox + num(); break;
      case 'V': ny = oy + num(); break;
      case 'Z': g.CloseFigure(); x = sx; y = sy; continue;
      case 'A': {
        double rx = num(), ry = num(); num(); int large = (int)num(), sweep = (int)num(); nx = ox + num(); ny = oy + num();
        double dx = (x - nx) / 2, dy = (y - ny) / 2, q = dx * dx / (rx * rx) + dy * dy / (ry * ry);
        if (q > 1) { rx *= sqrt(q); ry *= sqrt(q); q = 1; }
        double k = (large == sweep ? -1 : 1) * sqrt(std::max(0.0, (1 - q) / std::max(q, 1e-9)));
        double cx = k * rx * dy / ry + (x + nx) / 2, cy = -k * ry * dx / rx + (y + ny) / 2;
        double a0 = atan2((y - cy) / ry, (x - cx) / rx), a1 = atan2((ny - cy) / ry, (nx - cx) / rx), d = a1 - a0, pi = 3.14159265358979;
        if (sweep && d < 0) d += 2 * pi; if (!sweep && d > 0) d -= 2 * pi;
        g.AddArc((REAL)(cx - rx), (REAL)(cy - ry), (REAL)(2 * rx), (REAL)(2 * ry), (REAL)(a0 * 180 / pi), (REAL)(d * 180 / pi));
        x = nx; y = ny; continue;
      }
      default: return;
    }
    if (p == before) return;
    g.AddLine((REAL)x, (REAL)y, (REAL)nx, (REAL)ny); x = nx; y = ny;
  }
}
static void Round(GraphicsPath& g, REAL x, REAL y, REAL w, REAL h, REAL r) {
  g.AddArc(x, y, 2 * r, 2 * r, 180, 90); g.AddArc(x + w - 2 * r, y, 2 * r, 2 * r, 270, 90);
  g.AddArc(x + w - 2 * r, y + h - 2 * r, 2 * r, 2 * r, 0, 90); g.AddArc(x, y + h - 2 * r, 2 * r, 2 * r, 90, 90); g.CloseFigure();
}
static void Fill(Graphics& g, Color c, RECT r, double rad) {
  SolidBrush b(c); GraphicsPath p; Round(p, (REAL)r.left, (REAL)r.top, (REAL)(r.right - r.left), (REAL)(r.bottom - r.top), (REAL)rad); g.FillPath(&b, &p);
}
static Color C(unsigned rgb) { return Color(255, rgb >> 16 & 255, rgb >> 8 & 255, rgb & 255); }

SIZE PhoneUi::Chrome(UINT dpi) const {
  double s = dpi / 96.0; return {(LONG)lround((12 * 3 + 52) * s), (LONG)lround((40 + 24 + (rec ? 40 : 0)) * s)};
}
void PhoneUi::Layout(int w, int h, UINT dpi) {
  double s = s_ = dpi / 96.0; auto P = [&](double v) { return (int)lround(v * s); };
  title_ = P(40); top_ = title_ + (rec ? P(40) : 0); items_.clear(); seps_.clear();
  auto add = [&](UiId id, const wchar_t* l, const char* p, RECT r, bool en) { items_.push_back({id, l, p, r, en}); };
  int b = P(40);
  add(UI_PIN, T(L"Siempre encima", L"Always on top"), "M9 4h6l-1 6 4 4H6l4-4zM12 14v7", {w - 3 * b, 0, w - 2 * b, title_}, true);
  add(UI_MIN, T(L"Minimizar", L"Minimize"), "M2 12h20", {w - 2 * b, 0, w - b, title_}, true);
  add(UI_CLOSE, T(L"Cerrar ventana del teléfono", L"Close phone window"), "M4 4l16 16M20 4l-16 16", {w - b, 0, w, title_}, true);
  bar_ = {w - P(12 + 52), top_ + P(12), w - P(12), h - P(12)};
  video_ = {P(12), top_ + P(12), bar_.left - P(12), h - P(12)};
  struct D { UiId id; const wchar_t* l; const wchar_t* le; const char* p; bool en; };
  static const D side[] = {
    {UI_BACK, L"Atrás", L"Back", "M15 5l-7 7 7 7", true},
    {UI_HOME, L"Inicio", L"Home", "M5 12a7 7 0 0 1 14 0a7 7 0 0 1 -14 0z", true},
    {UI_RECENTS, L"Apps recientes", L"Recent apps", "M8 6h8a2 2 0 0 1 2 2v8a2 2 0 0 1 -2 2h-8a2 2 0 0 1 -2 -2v-8a2 2 0 0 1 2 -2z", true},
    {UI_NONE, nullptr, nullptr, nullptr, false},
    {UI_VOLUP, L"Subir volumen", L"Volume up", "M4 9v6h4l5 4V5L8 9zM16 9a4 4 0 0 1 0 6M19 6a8 8 0 0 1 0 12", true},
    {UI_VOLDOWN, L"Bajar volumen", L"Volume down", "M4 9v6h4l5 4V5L8 9zM16 9a4 4 0 0 1 0 6", true},
    {UI_ROTATE, L"Girar teléfono", L"Rotate phone", "M4 12a8 8 0 0 1 14-5.3M20 4v4h-4M20 12a8 8 0 0 1-14 5.3M4 20v-4h4", true},
    {UI_SHOT, L"Captura de pantalla", L"Screenshot", "M4 8V5a1 1 0 0 1 1-1h3M16 4h3a1 1 0 0 1 1 1v3M20 16v3a1 1 0 0 1-1 1h-3M8 20H5a1 1 0 0 1-1-1v-3M9 12a3 3 0 0 1 6 0a3 3 0 0 1 -6 0z", true},
    {UI_SEND, L"Enviar archivo al teléfono", L"Send file to phone", "M12 15V4M7 9l5-5 5 5M4 15v4a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1v-4", true},
    {UI_FULL, L"Pantalla completa", L"Full screen", "M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5", true},
    {UI_NONE, nullptr, nullptr, nullptr, false},
    {UI_REC, L"Grabar pantalla", L"Record screen", nullptr, true}};
  static const D side_rec[] = {
    side[0], side[1], side[2], side[3],
    {UI_TOUCH, L"Mostrar toques", L"Show taps", "M9 10a3 3 0 0 1 6 0a3 3 0 0 1 -6 0zM5 10a7 7 0 0 1 14 0a7 7 0 0 1 -14 0zM12 17v4", true},
    {UI_PAUSE, L"Pausar o seguir grabando", L"Pause or resume recording", "M9 5v14M15 5v14", true},
    side[7], side[3],
    {UI_STOP, L"Detener grabación", L"Stop recording", nullptr, true}};
  if (rec) {
    strip_stop_ = {w - P(8 + 92), title_ + P(6), w - P(8), title_ + P(34)};
    add(UI_STOP, T(L"Detener grabación", L"Stop recording"), nullptr, strip_stop_, rec != REC_SAVING);
  }
  // 11 botones de 44 + separadores; en pantallas bajas todo se encoge por igual.
  double need = 11 * 44 + 12 * 6 + 2 * 13 + 16 + 16 + 44 + 6, avail = (bar_.bottom - bar_.top) / s, k = std::min(1.0, avail / need);
  auto K = [&](double v) { return (int)lround(v * k * s); };
  int cx = (bar_.left + bar_.right) / 2, y = bar_.top + K(8), sz = K(44);
  const D* list = rec ? side_rec : side;
  size_t count = rec ? std::size(side_rec) : std::size(side);
  for (size_t n = 0; n < count; n++) {
    const D& d = list[n];
    if (d.id == UI_NONE) { seps_.push_back(y + K(6)); y += K(13 + 6); continue; }
    add(d.id, T(d.l, d.le), d.p, {cx - sz / 2, y, cx - sz / 2 + sz, y + sz}, d.en); y += sz + K(6);
  }
  int by = bar_.bottom - K(8) - sz;
  add(UI_SETTINGS, T(L"Ajustes", L"Settings"), "M9 12a3 3 0 0 1 6 0a3 3 0 0 1 -6 0zM10.2 5.0L10.2 1.7L13.8 1.7L13.8 5.0L15.7 5.8L18.0 3.5L20.5 6.0L18.2 8.3L19.0 10.2L22.3 10.2L22.3 13.8L19.0 13.8L18.2 15.7L20.5 18.0L18.0 20.5L15.7 18.2L13.8 19.0L13.8 22.3L10.2 22.3L10.2 19.0L8.3 18.2L6.0 20.5L3.5 18.0L5.8 15.7L5.0 13.8L1.7 13.8L1.7 10.2L5.0 10.2L5.8 8.3L3.5 6.0L6.0 3.5L8.3 5.8Z", {cx - sz / 2, by, cx - sz / 2 + sz, by + sz}, true);
}
SIZE PhoneUi::ToastSize(const std::wstring& t, int max_w) {
  Start();
  Bitmap bm(1, 1, PixelFormat32bppPARGB); Graphics g(&bm);
  Font f(L"Segoe UI Semibold", (REAL)(13 * s_), FontStyleRegular, UnitPixel);
  REAL pad = (REAL)(28 * s_); RectF r, box(0, 0, std::max((REAL)40, max_w - pad), 1000);
  g.MeasureString(t.c_str(), -1, &f, box, &r);
  return {(LONG)ceil(r.Width + pad) + 2, (LONG)ceil(r.Height + 20 * s_)};
}
void PhoneUi::PaintToast(void* bits, int w, int h, const std::wstring& t, bool error) {
  Bitmap bm(w, h, w * 4, PixelFormat32bppPARGB, (BYTE*)bits);
  Graphics g(&bm); g.SetSmoothingMode(SmoothingModeAntiAlias); g.SetTextRenderingHint(TextRenderingHintAntiAliasGridFit);
  g.Clear(Color(0, 0, 0, 0));
  GraphicsPath p; Round(p, 1, 1, (REAL)w - 3, (REAL)h - 3, (REAL)(12 * s_));
  SolidBrush bg(Color(242, 0x14, 0x17, 0x1D)); g.FillPath(&bg, &p);
  Pen line(C(error ? 0xFF8A8E : 0x4ADE9F), (REAL)(1.5 * s_)); g.DrawPath(&line, &p);
  Font f(L"Segoe UI Semibold", (REAL)(13 * s_), FontStyleRegular, UnitPixel); SolidBrush br(C(0xE8EAED));
  StringFormat c; c.SetAlignment(StringAlignmentCenter); c.SetLineAlignment(StringAlignmentCenter);
  g.DrawString(t.c_str(), -1, &f, RectF((REAL)(12 * s_), 0, (REAL)(w - 24 * s_), (REAL)h), &c, &br);
}
void PhoneUi::PaintDrop(void* bits, int w, int h, const std::wstring& info) {
  Start();
  Bitmap bm(w, h, w * 4, PixelFormat32bppPARGB, (BYTE*)bits);
  Graphics g(&bm); g.SetSmoothingMode(SmoothingModeAntiAlias); g.SetTextRenderingHint(TextRenderingHintAntiAliasGridFit);
  g.Clear(Color(219, 10, 20, 16));
  auto P = [&](double v) { return (REAL)(v * s_); };
  GraphicsPath b; Round(b, P(14), P(14), w - P(28), h - P(28), P(16));
  Pen dash(C(0x4ADE9F), P(2)); dash.SetDashStyle(DashStyleDash); g.DrawPath(&dash, &b);
  REAL cy = h / 2.0f, cx = w / 2.0f;
  GraphicsPath box; Round(box, cx - P(36), cy - P(150), P(72), P(72), P(20)); SolidBrush bg(C(0x13261E)); g.FillPath(&bg, &box);
  GraphicsPath ic; AddPath(ic, "M12 15V4M7 9l5-5 5 5M4 15v4a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1v-4");
  Matrix m; m.Translate(cx - P(16), cy - P(130)); m.Scale(P(32) / 24, P(32) / 24); ic.Transform(&m);
  Pen mint(C(0x4ADE9F), P(2.6)); g.DrawPath(&mint, &ic);
  StringFormat c; c.SetAlignment(StringAlignmentCenter); c.SetLineAlignment(StringAlignmentCenter);
  auto text = [&](const wchar_t* t, double y, double alto, double px, int st, unsigned col) {
    Font f(L"Segoe UI", P(px), st, UnitPixel); SolidBrush br(C(col));
    g.DrawString(t, -1, &f, RectF(P(24), cy + P(y), w - P(48), P(alto)), &c, &br);
  };
  text(T(L"Suelta para enviar al teléfono", L"Drop to send to the phone"), -68, 56, 19, FontStyleBold, 0xF2F6FA);
  Font f(L"Segoe UI", P(13), FontStyleRegular, UnitPixel); RectF mb, big(0, 0, 1000, 100); g.MeasureString(info.c_str(), -1, &f, big, &mb);
  GraphicsPath pill; REAL pw = mb.Width + P(28); Round(pill, cx - pw / 2, cy, pw, P(34), P(17)); SolidBrush pb(C(0x1A1E26)); g.FillPath(&pb, &pill);
  text(info.c_str(), 0, 34, 13, FontStyleRegular, 0xE8EAED);
  text(T(L"Fotos y videos → Galería", L"Photos and videos → Gallery"), 50, 22, 13, FontStyleRegular, 0xB9C7D6);
  text(T(L".apk → se instala", L".apk → installed"), 74, 22, 13, FontStyleRegular, 0xB9C7D6);
  text(T(L"Otros archivos → Descargas", L"Other files → Downloads"), 98, 22, 13, FontStyleRegular, 0xB9C7D6);
}
std::wstring PhoneUi::Clock() const {
  wchar_t b[32];
  if (seconds >= 3600) swprintf_s(b, L"%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60);
  else swprintf_s(b, L"%02d:%02d", seconds / 60, seconds % 60);
  return b;
}
const UiItem* PhoneUi::Hit(POINT p) const {
  for (auto& i : items_) if (PtInRect(&i.rc, p)) return &i;
  return nullptr;
}
void PhoneUi::Paint(HDC dc, int w, int h, UiId hover) {
  Start();
  Graphics g(dc); g.SetSmoothingMode(SmoothingModeAntiAlias); g.SetTextRenderingHint(TextRenderingHintClearTypeGridFit);
  g.Clear(C(0x0E1014));
  SolidBrush tb(C(0x0A0C10)); g.FillRectangle(&tb, 0, 0, w, title_);
  Pen line(C(0x1F242D)); g.DrawLine(&line, 0, title_ - 1, w, title_ - 1);
  Fill(g, C(0x14171D), bar_, 14 * s_);
  auto P = [&](double v) { return (REAL)(v * s_); };
  SolidBrush dot(C(online ? 0x4ADE9F : 0xF5B44A)); g.FillEllipse(&dot, P(14), title_ / 2 - P(4), P(8), P(8));
  Font f1(L"Segoe UI Semibold", P(13), FontStyleRegular, UnitPixel), f2(L"Segoe UI", P(11), FontStyleRegular, UnitPixel);
  StringFormat sf; sf.SetLineAlignment(StringAlignmentCenter); sf.SetTrimming(StringTrimmingEllipsisCharacter); sf.SetFormatFlags(StringFormatFlagsNoWrap);
  RectF bb(0, 0, 0, 0), big(0, 0, 1000, 100);
  if (!badge.empty()) g.MeasureString(badge.c_str(), -1, &f2, big, &sf, &bb);
  REAL bw = badge.empty() ? 0 : bb.Width + P(16), right = w - P(120) - P(6);
  RectF mb; g.MeasureString(model.c_str(), -1, &f1, big, &sf, &mb);
  REAL mw = std::max((REAL)0, std::min(mb.Width + 2, right - P(32) - bw - P(10)));
  SolidBrush txt(C(0xE8EAED)), sec(C(0x9AA3B2));
  g.DrawString(model.c_str(), -1, &f1, RectF(P(30), 0, mw, (REAL)title_), &sf, &txt);
  if (bw > 0) {
    REAL bx = P(30) + mw + P(8);
    RECT r{(LONG)bx, (LONG)(title_ / 2 - P(10)), (LONG)(bx + bw), (LONG)(title_ / 2 + P(10))}; Fill(g, C(0x1A1E26), r, 6 * s_);
    g.DrawString(badge.c_str(), -1, &f2, RectF(bx + P(8), 0, bw, (REAL)title_), &sf, &sec);
  }
  if (rec) {
    SolidBrush rb(C(0x24171A)); g.FillRectangle(&rb, 0, title_, w, top_ - title_);
    Pen rl(C(0x3A2023)); g.DrawLine(&rl, 0, top_ - 1, w, top_ - 1);
    SolidBrush red(C(rec == REC_PAUSED ? 0x7A3538 : 0xFF5A5F)), rt(C(0xFF8A8E)), rd(C(0xC9A7A9));
    g.FillEllipse(&red, P(14), (REAL)(title_ + top_) / 2 - P(5), P(10), P(10));
    std::wstring t = rec == REC_PREPARING ? std::wstring(T(L"Preparando…", L"Preparing…")) : rec == REC_SAVING ? std::wstring(T(L"Guardando…", L"Saving…")) : (rec == REC_PAUSED ? T(L"PAUSA ", L"PAUSED ") : L"REC ") + Clock();
    Font f4(L"Segoe UI", P(13), FontStyleBold, UnitPixel); RectF tb2; g.MeasureString(t.c_str(), -1, &f4, big, &sf, &tb2);
    g.DrawString(t.c_str(), -1, &f4, RectF(P(32), (REAL)title_, tb2.Width + 2, P(40)), &sf, &rt);
    REAL dx = P(32) + tb2.Width + P(8);
    g.DrawString(rec_detail.c_str(), -1, &f2, RectF(dx, (REAL)title_, std::max((REAL)0, strip_stop_.left - P(6) - dx), P(40)), &sf, &rd);
  }
  for (int y : seps_) { int cx = (bar_.left + bar_.right) / 2; Pen p(C(0x262B35)); g.DrawLine(&p, cx - (int)P(14), y, cx + (int)P(14), y); }
  for (auto& i : items_) {
    bool side = i.rc.top >= title_, hot = i.id == hover && i.enabled; double sz = i.rc.bottom - i.rc.top;
    if (i.id == UI_STOP) {
      bool strip = i.rc.top < top_; SolidBrush ink(C(0x1A0E0F)); REAL q = strip ? P(9) : (REAL)(sz * 14 / 44);
      Fill(g, hot ? C(0xFF7A7E) : C(0xFF5A5F), i.rc, (strip ? 8 : 12) * s_);
      REAL qx = strip ? i.rc.left + P(12) : (i.rc.left + i.rc.right) / 2 - q / 2, qy = (i.rc.top + i.rc.bottom) / 2 - q / 2;
      g.FillRectangle(&ink, qx, qy, q, q);
      if (strip) {
        Font fs(L"Segoe UI", P(12), FontStyleBold, UnitPixel);
        g.DrawString(T(L"Detener", L"Stop"), -1, &fs, RectF(qx + q + P(5), (REAL)i.rc.top, i.rc.right - qx - q, (REAL)(i.rc.bottom - i.rc.top)), &sf, &ink);
      } else {
        StringFormat c; c.SetAlignment(StringAlignmentCenter);
        Font fs(L"Segoe UI", (REAL)(sz * 10 / 44), FontStyleRegular, UnitPixel); SolidBrush rt(C(0xFF8A8E));
        g.DrawString(Clock().c_str(), -1, &fs, RectF((REAL)bar_.left, (REAL)i.rc.bottom + 2, (REAL)(bar_.right - bar_.left), P(16)), &c, &rt);
      }
      continue;
    }
    if (i.id == UI_TOUCH && touches) Fill(g, C(0x13261E), i.rc, 10 * s_);
    if (i.id == UI_PAUSE && rec == REC_PAUSED) Fill(g, C(0x24171A), i.rc, 10 * s_);
    if (i.id == UI_REC) {
      Fill(g, C(0x24171A), i.rc, 12 * s_); SolidBrush r(i.enabled ? C(0xFF5A5F) : C(0x7A3538)); REAL d = (REAL)(sz * 16 / 44);
      g.FillEllipse(&r, (i.rc.left + i.rc.right) / 2 - d / 2, (i.rc.top + i.rc.bottom) / 2 - d / 2, d, d);
      StringFormat c; c.SetAlignment(StringAlignmentCenter); Font f3(L"Segoe UI", (REAL)(sz * 10 / 44), FontStyleRegular, UnitPixel);
      g.DrawString(T(L"Grabar", L"Record"), -1, &f3, RectF((REAL)bar_.left, (REAL)i.rc.bottom + 2, (REAL)(bar_.right - bar_.left), P(16)), &c, &sec);
      continue;
    }
    if (hot) Fill(g, i.id == UI_CLOSE ? C(0xC42B1C) : C(0x1F2530), i.rc, side ? 10 * s_ : 0.5);
    Color c = !i.enabled ? C(0x4A5160) : ((i.id == UI_PIN && pinned) || (i.id == UI_TOUCH && touches)) ? C(0x4ADE9F) : (i.id == UI_PAUSE && rec == REC_PAUSED) ? C(0xFF8A8E) : (side && i.id != UI_SETTINGS) ? C(0xC9CED6) : C(0x9AA3B2);
    if (hot && i.id == UI_CLOSE) c = C(0xFFFFFF);
    REAL is = side ? (REAL)(sz * 18 / 44) : P(i.id == UI_PIN ? 14 : 12);
    GraphicsPath p; AddPath(p, i.path);
    Matrix m; m.Translate((i.rc.left + i.rc.right) / 2 - is / 2, (i.rc.top + i.rc.bottom) / 2 - is / 2); m.Scale(is / 24, is / 24); p.Transform(&m);
    Pen pen(c, std::max((REAL)1, is * 2 / 24)); pen.SetLineJoin(LineJoinMiter); g.DrawPath(&pen, &p);
  }
  Pen border(C(rec ? 0x5A2A2D : 0x262B35)); g.DrawRectangle(&border, 0, 0, w - 1, h - 1);
}
}  // namespace hf
