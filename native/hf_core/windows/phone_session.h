#pragma once
#include "adb.h"
#include "control.h"
#include "latency_meter.h"
#include "phone_ui.h"
#include "prefs.h"
#include "recorder.h"
#include <d3d11_1.h>
#include <dxgi1_5.h>
#include <wrl/client.h>
#include <algorithm>
#include <condition_variable>
#include <mutex>
struct AVFrame;
namespace hf {
struct MirrorOptions { int max_size = 2400, fps = 60, bitrate = 8000000; bool control = true, screen_off = false, clipboard = true, touches = true, audio = true, h265 = false, awake = false, pinned = false; };
enum { WM_HF_DESTROY = WM_APP + 1, WM_HF_FIT, WM_HF_STATUS, WM_HF_CLIP, WM_HF_REC, WM_HF_SHOT, WM_HF_NOTICE, WM_HF_PIN };
using SessionEvent = std::function<void(const std::string& serial, const std::string& state, const std::string& detail, double fps)>;

// Un telefono: su ventana nativa (hilo propio) y su hilo de video. Si el cable se
// desconecta, la ventana queda abierta y la sesion vuelve sola.
class PhoneSession {
 public:
  PhoneSession(std::string serial, std::string title, MirrorOptions o, SessionEvent ev);
  ~PhoneSession();
  void SetOnline(bool on);
  void Focus();
  void SetOptions(bool control, bool screen_off, bool clipboard, bool touches, bool audio, bool pinned);
  void Screenshot();
  void RefreshTips() { if (HWND h = hwnd_) PostMessageW(h, WM_HF_REC, 0, 0); }
  void StartRecording();
  void StopRecording();
  void Notice(const std::string& text);  // texto breve en la barra de titulo
  bool DragBegin(const std::vector<std::wstring>& files);
  void DragEnd();
  void SendFiles(const std::vector<std::wstring>& files);
  void Close() { HWND h = hwnd_; if (h) PostMessageW(h, WM_CLOSE, 0, 0); else BeginClose(); }
 private:
  struct Gfx;
  static LRESULT CALLBACK Proc(HWND, UINT, WPARAM, LPARAM);
  static LRESULT CALLBACK VideoProc(HWND, UINT, WPARAM, LPARAM);
  LRESULT OnMessage(HWND, UINT, WPARAM, LPARAM);
  LRESULT OnVideoMessage(HWND, UINT, WPARAM, LPARAM);
  bool ToVideo(POINT p, bool clamp, int& x, int& y) const;
  void SendTouch(int action);
  void EndTouch();
  void Wheel(UINT m, WPARAM w, LPARAM l);
  void NavButton(UiId id);
  void RegisterDrop(HWND h);
  void ShowToast(HWND h);
  void UpdateTips(HWND h);
  void PickFiles(HWND h);
  void RotatePhone();
  void SetRec(int s);
  void ToggleRecording();
  void Pin(HWND h, bool on);
  void EndRecording();
  void PauseRecording();
  void ToggleTouches();
  void RecordThread();
  std::wstring RotationFile() const;
  void SaveRotation();
  void LoadRotation();
  std::string TakeShot();
  void ShotToClipboard(HWND h);
  void RestoreRotation();
  void AwakeBegin();
  void AwakeEnd();
  std::string awake_orig_, awake_file_;  // solo el hilo de video
  bool KeyDown(HWND h, WPARAM vk, LPARAM l);
  void KeyUp(WPARAM vk);
  void ReleaseKeys();
  void Char(HWND h, wchar_t c);
  void OnTimer(HWND h, WPARAM id);
  bool ReadClipboard(HWND h, std::string& out, bool explicit_paste);
  void OnPcClipboard(HWND h);
  void OnPhoneClipboard(HWND h);
  void Relayout(HWND h);
  void Click(HWND h, UiId id);
  void SetFullscreen(HWND h, bool on);
  void PostStatus(bool online, double fps, double ms);
  void WindowThread();
  void Worker();
  std::string Mirror(Gfx& g);
  bool Recv(void* p, int n);
  bool Draw(Gfx& g, ID3D11Texture2D* t, UINT slice, int w, int h);
  void BeginClose();
  std::string serial_, title_;
  MirrorOptions o_;
  SessionEvent ev_;
  std::mutex m_;
  std::condition_variable cv_;
  bool online_ = true;
  std::atomic<bool> closing_{false};
  std::atomic<int> cw_{0}, ch_{0};
  std::atomic<HWND> hwnd_{nullptr}, video_{nullptr};
  // Solo los usa el hilo de la ventana:
  PhoneUi ui_; UiId hover_ = UI_NONE; HWND tip_ = nullptr; bool full_ = false; WINDOWPLACEMENT prev_{sizeof(WINDOWPLACEMENT)}; int fit_w_ = 0, fit_h_ = 0;
  bool touching_ = false, pinch_ = false; int tx_ = 0, ty_ = 0; int keys_[256] = {}, sent_[256] = {}; wchar_t high_ = 0;
  std::string last_clip_, temp_clip_; ULONGLONG temp_until_ = 0;
  std::atomic<bool> control_, screen_off_, clip_on_, touches_, audio_, touches_fixed_{false}, touch_busy_{false}, shot_busy_{false}, rec_stop_{false};
  std::atomic<int> rec_state_{REC_NONE};
  std::mutex rec_m_;
  Recorder rec_;
  SOCKET rec_sock_ = INVALID_SOCKET;  // con m_ tomado
  std::mutex frame_m_;
  AVFrame* last_ = nullptr;           // ultimo cuadro, para la captura; con frame_m_ tomado
  std::vector<uint8_t> shot_px_;      // con m_ tomado
  int shot_w_ = 0, shot_h_ = 0;
  bool picking_ = false;
  HWND overlay_ = nullptr, toast_ = nullptr;
  std::wstring toast_text_;
  int tips_ = 0;
  std::wstring notice_text_;  // con m_ tomado
  Control ctl_;
  std::deque<std::string> clips_;  // del telefono, con m_ tomado
  HANDLE ready_;
  SOCKET sock_ = INVALID_SOCKET;  // solo el hilo de video lo cambia, con m_ tomado
  std::atomic<bool> shown_{false};
  int frames_ = 0; std::atomic<int> vw_{0}, vh_{0};
  std::atomic<bool> rot_busy_{false};
  std::mutex rot_m_; std::string rot_orig_;  // giro del telefono antes de tocarlo ("free" o "lock N")
  // Captura, toques y giro se piden desde la ventana y desde Flutter a la vez: este candado
  // evita reemplazar un hilo que sigue vivo (eso cierra el programa).
  std::mutex th_m_;
  std::thread win_, work_, rot_, rec_th_, touch_th_, shot_th_;
};
}  // namespace hf
