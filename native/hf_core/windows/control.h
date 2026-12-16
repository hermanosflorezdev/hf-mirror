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
// Canal de control de scrcpy 5.0.1 (control_msg.c / device_msg.c). Enviar nunca bloquea a la
// ventana: los mensajes salen por un hilo aparte. Sin conexion, se descartan.
class Control {
 public:
  ~Control() { Close(); }
  void Open(SOCKET s, std::function<void(std::string)> on_clipboard);  // toma posesion del socket
  void Close();
  enum { DOWN = 0, UP = 1, MOVE = 2 };
  void Key(int action, int code, int repeat = 0, int meta = 0);
  void Press(int code, int meta = 0) { Key(DOWN, code, 0, meta); Key(UP, code, 0, meta); }
  void Text(const std::string& utf8);  // hasta 300 bytes
  void Touch(int action, uint64_t pointer, int x, int y, int w, int h);
  void Scroll(int x, int y, int w, int h, float dx, float dy);
  void BackOrScreenOn();
  void CopyFromPhone(bool cut);
  bool SetClipboard(const std::string& utf8, bool paste);  // false si no cabe
  void DisplayPower(bool on);
  void Rotate();
  void ResetVideo();
 private:
  void Put(std::vector<uint8_t> b);
  void SendLoop();
  void RecvLoop();
  bool Recv(void* p, size_t n);
  std::mutex m_; std::condition_variable cv_;
  std::deque<std::vector<uint8_t>> q_;
  SOCKET s_ = INVALID_SOCKET; bool open_ = false;
  std::function<void(std::string)> on_clip_;
  std::thread tx_, rx_;
};
}  // namespace hf
