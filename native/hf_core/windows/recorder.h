#pragma once
#include <winsock2.h>
#include <windows.h>
#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <functional>
#include <mutex>
#include <string>
#include <thread>
#include <vector>
struct AVFormatContext;
struct AVPacket;
namespace hf {
// Guarda en MP4 los mismos paquetes que llegan del telefono, sin recodificar. El hilo de video
// solo encola; escribir en disco ocurre en un hilo aparte. Si el telefono gira, cierra el
// archivo y sigue en otro: un MP4 no admite bien dos tamanos de imagen.
class Recorder {
 public:
  using Done = std::function<void(const std::string& path, const std::string& error)>;
  ~Recorder() { Finish(); }
  // base: ruta UTF-8 sin extension. audio_cfg vacio = sin audio. done se llama por cada archivo.
  void Begin(const std::string& base, bool mkv, std::vector<uint8_t> audio_cfg, Done done);
  void Finish();                       // espera a que el archivo quede cerrado
  void Config(const uint8_t* d, size_t n, int w, int h, bool h265);
  void Video(const uint8_t* d, size_t n, int64_t pts, bool key);
  void Audio(const uint8_t* d, size_t n, int64_t pts);
  void Pause(bool on);                 // al reanudar hay que pedir un cuadro clave
  bool Failed() const { return failed_; }
  int Seconds() const;                 // tiempo grabado
 private:
  struct Pkt {
    std::vector<uint8_t> d, cfg;
    int64_t pts = 0, wall = 0;
    bool key = false, video = true, pause = false, h265 = false;
    int w = 0, h = 0;
  };
  void Push(Pkt p);
  void Run();
  bool OpenFile(const Pkt& p);
  void CloseFile(int64_t last_dur);
  bool Write(AVPacket* p, int stream);
  mutable std::mutex m_;
  std::condition_variable cv_;
  std::deque<Pkt> q_;
  size_t bytes_ = 0;
  bool on_ = false, paused_ = false, want_key_ = true, mkv_ = false;
  bool h265_ = false;
  std::atomic<bool> failed_{false};
  std::vector<uint8_t> cfg_;           // se conservan entre grabaciones
  int w_ = 0, h_ = 0;
  std::vector<uint8_t> acfg_;
  std::string base_;
  Done done_;
  int64_t t0_ = 0, acc_ = 0;           // reloj del PC, para el contador
  std::thread th_;
  // Solo el hilo de escritura:
  AVFormatContext* fc_ = nullptr;
  AVPacket* prev_ = nullptr;
  std::string path_, err_;
  int part_ = 0;
  std::vector<uint8_t> file_cfg_;
  int64_t origin_ = 0, shift_ = 0, last_v_ = -1, last_a_ = -1, cut_to_ = -1, last_wall_ = 0;
};
std::string WideToUtf8(const std::wstring& w);
std::wstring Utf8ToWide(const std::string& s);
std::string KnownFolder(const GUID& id);
std::string MediaFolder(bool pictures);  // Videos\HF Mirror o Imagenes\HF Mirror (la crea)
std::string FreeName(const std::string& base, const char* ext);  // no pisa archivos
std::string NowName();                   // 2026-12-03 13-20
}  // namespace hf
