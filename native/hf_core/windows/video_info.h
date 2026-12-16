#pragma once
#include <winsock2.h>
#include <windows.h>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <functional>
#include <mutex>
#include <string>
#include <thread>
#include <vector>
namespace hf {
struct VideoInfo {
  int64_t ms = 0;
  int w = 0, h = 0, tw = 0, th = 0;
  std::vector<uint8_t> bgra;
};
VideoInfo ReadVideoInfo(const std::string& path);  // duracion, tamano y miniatura de Windows
// Un hilo que atiende trabajos lentos en orden.
class JobThread {
 public:
  ~JobThread() { Stop(); }
  void Run(std::function<void()> f);
  void Stop();
 private:
  std::mutex m_;
  std::condition_variable cv_;
  std::deque<std::function<void()>> q_;
  bool stop_ = false;
  std::thread th_;
};
}  // namespace hf
