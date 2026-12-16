#pragma once
#include <winsock2.h>
#include <windows.h>
#include <atomic>
#include <functional>
#include <string>
#include <thread>
#include <vector>
namespace hf {
std::string ExeDir();
struct AdbDevice { std::string serial, state, model; };
// Ejecuta adb y devuelve su salida.
std::string Adb(const std::string& serial, const std::string& args);
// Deja adb corriendo; muere junto con la app.
// Igual, con tuberias para hablar con el proceso.
HANDLE AdbPipe(const std::string& serial, const std::string& args, HANDLE* in_write, HANDLE* out_read);
HANDLE AdbStart(const std::string& serial, const std::string& args);

// Sigue los telefonos conectados con track-devices (sin sondeo).
class AdbTracker {
 public:
  using Fn = std::function<void(std::vector<AdbDevice>)>;
  ~AdbTracker() { Stop(); }
  void Start(Fn fn);
  void Stop();
 private:
  void Run();
  Fn fn_;
  std::thread th_;
  std::atomic<bool> stop_{false};
  std::atomic<SOCKET> s_{INVALID_SOCKET};
};
}  // namespace hf
