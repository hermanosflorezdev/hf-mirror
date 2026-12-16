#pragma once
#include "adb.h"
#include <d3d11_4.h>
#include <wrl/client.h>
#include <atomic>
#include <mutex>
namespace hf {
double QpcMs();
// Latencia real: desde que el telefono captura un cuadro hasta que la GPU del PC lo termina.
// Compara relojes con un programa de 1 KB que se sube al telefono y se borra enseguida.
class LatencyMeter {
 public:
  LatencyMeter(std::string serial, ID3D11Device* dev, ID3D11DeviceContext* ctx);
  ~LatencyMeter();
  void Sample(int64_t pts_us);  // llamar justo despues de Present
  double TakeMs();              // mediana desde la ultima vez; <0 si no hay datos
 private:
  void Clock();
  void Waiter();
  std::string serial_;
  Microsoft::WRL::ComPtr<ID3D11DeviceContext4> ctx_;
  Microsoft::WRL::ComPtr<ID3D11Fence> fence_;
  HANDLE stop_, done_;
  std::mutex pm_;
  HANDLE proc_ = nullptr;
  UINT64 v_ = 0;
  std::atomic<int64_t> pts_{0};
  std::atomic<bool> busy_{false}, synced_{false};
  std::atomic<double> offset_{0};
  std::mutex m_;
  std::vector<double> vals_;
  std::thread a_, b_;
};
}  // namespace hf
