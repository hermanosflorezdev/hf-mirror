#pragma once
#include <winsock2.h>
#include <windows.h>
#include <string>
#include <vector>
namespace hf {
enum UiId { UI_NONE, UI_PIN, UI_MIN, UI_CLOSE, UI_BACK, UI_HOME, UI_RECENTS, UI_VOLUP, UI_VOLDOWN, UI_ROTATE, UI_SHOT, UI_SEND, UI_FULL, UI_REC, UI_SETTINGS, UI_STOP, UI_PAUSE, UI_TOUCH };
enum { REC_NONE, REC_PREPARING, REC_ON, REC_PAUSED, REC_SAVING };
struct UiItem { UiId id; const wchar_t* label; const char* path; RECT rc; bool enabled; };
// Dibuja y mide la barra de titulo y la barra lateral (colores y medidas del diseno).
class PhoneUi {
 public:
  void Layout(int w, int h, UINT dpi);       // recalcula posiciones
  RECT VideoRect() const { return video_; }
  SIZE Chrome(UINT dpi) const;               // lo que ocupa todo menos el video
  int TitleHeight() const { return title_; }
  const UiItem* Hit(POINT p) const;
  void Paint(HDC dc, int w, int h, UiId hover);
  const std::vector<UiItem>& Items() const { return items_; }
  SIZE ToastSize(const std::wstring& text, int max_w);
  void PaintToast(void* bgra, int w, int h, const std::wstring& text, bool error);
  void PaintDrop(void* bgra, int w, int h, const std::wstring& info);  // capa «Suelta para enviar»
  std::wstring model, badge;
  bool pinned = false, online = false, touches = false;
  int rec = REC_NONE, seconds = 0;
  std::wstring rec_detail;
 private:
  std::wstring Clock() const;
  int top_ = 40;
  RECT strip_stop_{};
  int title_ = 40; double s_ = 1;
  RECT video_{}, bar_{};
  std::vector<UiItem> items_;
  std::vector<int> seps_;
};
}  // namespace hf
