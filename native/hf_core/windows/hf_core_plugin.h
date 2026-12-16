#pragma once
#include "phone_session.h"
#include "video_info.h"
#include <flutter/event_channel.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>
#include <deque>
#include <map>
#include <memory>
namespace hf_core {
class HfCorePlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows* r);
  explicit HfCorePlugin(flutter::PluginRegistrarWindows* r);
  ~HfCorePlugin() override;
 private:
  void Post(std::function<void()> f);  // ejecuta en el hilo de Flutter
  void Send(flutter::EncodableMap m);
  void OnDevices(std::vector<hf::AdbDevice> d);
  void OnSession(std::string serial, std::string state, std::string detail, double fps);
  static LRESULT CALLBACK MsgProc(HWND, UINT, WPARAM, LPARAM);
  HWND msg_ = nullptr;
  HWND view_ = nullptr;
  bool tray_ = false, quitting_ = false;
  int close_hook_ = -1;
  flutter::PluginRegistrarWindows* reg_ = nullptr;
  UINT wm_show_ = 0, wm_quit_ = 0, wm_taskbar_ = 0;
  std::mutex qm_;
  std::deque<std::function<void()>> q_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> mc_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> ec_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> sink_;
  std::vector<hf::AdbDevice> devices_;
  std::map<std::string, std::unique_ptr<hf::PhoneSession>> sessions_;
  hf::JobThread jobs_;
  hf::AdbTracker tracker_;
};
}  // namespace hf_core
