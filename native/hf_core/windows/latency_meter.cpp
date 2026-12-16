#include "latency_meter.h"
#include <algorithm>
using Microsoft::WRL::ComPtr;
namespace hf {
double QpcMs() { LARGE_INTEGER c, f; QueryPerformanceCounter(&c); QueryPerformanceFrequency(&f); return c.QuadPart * 1000.0 / f.QuadPart; }
LatencyMeter::LatencyMeter(std::string s, ID3D11Device* dev, ID3D11DeviceContext* ctx)
    : serial_(s), stop_(CreateEventW(nullptr, TRUE, FALSE, nullptr)), done_(CreateEventW(nullptr, FALSE, FALSE, nullptr)) {
  ComPtr<ID3D11Device> d(dev); ComPtr<ID3D11Device5> d5; ComPtr<ID3D11DeviceContext> c(ctx);
  if (FAILED(d.As(&d5)) || FAILED(c.As(&ctx_)) || FAILED(d5->CreateFence(0, D3D11_FENCE_FLAG_NONE, IID_PPV_ARGS(&fence_)))) return;  // sin medidor, el video sigue igual
  a_ = std::thread([this] { Clock(); });
  b_ = std::thread([this] { Waiter(); });
}
LatencyMeter::~LatencyMeter() {
  SetEvent(stop_);
  { std::lock_guard<std::mutex> l(pm_); if (proc_) TerminateProcess(proc_, 0); }
  if (a_.joinable()) a_.join();
  if (b_.joinable()) b_.join();
  CloseHandle(stop_); CloseHandle(done_);
}
void LatencyMeter::Sample(int64_t pts) {
  if (!fence_ || !synced_ || busy_.exchange(true)) return;
  pts_ = pts;
  ctx_->Signal(fence_.Get(), ++v_);
  ctx_->Flush();
  fence_->SetEventOnCompletion(v_, done_);
}
void LatencyMeter::Waiter() {
  HANDLE h[2] = {stop_, done_};
  while (WaitForMultipleObjects(2, h, FALSE, INFINITE) == WAIT_OBJECT_0 + 1) {
    double ms = QpcMs() - (pts_ / 1000.0 + offset_);
    if (ms > 0 && ms < 2000) { std::lock_guard<std::mutex> l(m_); if (vals_.size() < 500) vals_.push_back(ms); }
    busy_ = false;
  }
}
double LatencyMeter::TakeMs() {
  std::lock_guard<std::mutex> l(m_);
  if (vals_.empty()) return -1;
  std::nth_element(vals_.begin(), vals_.begin() + vals_.size() / 2, vals_.end());
  double v = vals_[vals_.size() / 2]; vals_.clear();
  return v;
}
void LatencyMeter::Clock() {
  const std::string remote = "/data/local/tmp/hf-mirror-reloj.dex";
  Adb(serial_, "push \"" + ExeDir() + "\\hf-reloj.dex\" " + remote);
  if (WaitForSingleObject(stop_, 0) == WAIT_OBJECT_0) return;
  HANDLE in = nullptr, out = nullptr, p = AdbPipe(serial_, "shell -T CLASSPATH=" + remote + " app_process / Reloj", &in, &out);
  if (!p) return;
  { std::lock_guard<std::mutex> l(pm_); proc_ = p; }
  bool first = true, alive = true;
  while (alive) {
    double best = 1e9, off = 0;
    for (int i = 0; i < 25 && alive; i++) {
      if (WaitForSingleObject(stop_, 0) == WAIT_OBJECT_0) { alive = false; break; }
      double t0 = QpcMs(); DWORD n; std::string line; char c;
      if (!WriteFile(in, "x\n", 2, &n, nullptr)) { alive = false; break; }
      while ((alive = ReadFile(out, &c, 1, &n, nullptr) && n) && c != '\n') line += c;
      double t1 = QpcMs();
      if (first && alive) { first = false; Adb(serial_, "shell rm -f " + remote); continue; }
      if (alive && t1 - t0 < best) { best = t1 - t0; off = (t0 + t1) / 2 - atof(line.c_str()) / 1e6; }
    }
    if (alive && best < 1e8) { offset_ = off; synced_ = true; }
    if (WaitForSingleObject(stop_, 10000) == WAIT_OBJECT_0) break;  // los relojes se separan poco a poco
  }
  CloseHandle(in); CloseHandle(out);
  std::lock_guard<std::mutex> l(pm_);
  TerminateProcess(p, 0); CloseHandle(p); proc_ = nullptr;
}
}  // namespace hf
