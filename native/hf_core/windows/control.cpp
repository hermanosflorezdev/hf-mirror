#include "control.h"
#include <algorithm>
#include <cmath>
namespace hf {
namespace {
struct W {
  std::vector<uint8_t> b;
  explicit W(uint8_t type) { b.push_back(type); }
  W& u8(unsigned v) { b.push_back((uint8_t)v); return *this; }
  W& u16(unsigned v) { return u8(v >> 8).u8(v); }
  W& u32(uint32_t v) { return u16(v >> 16).u16(v & 0xffff); }
  W& u64(uint64_t v) { return u32((uint32_t)(v >> 32)).u32((uint32_t)v); }
  W& str(const std::string& s) { u32((uint32_t)s.size()); b.insert(b.end(), s.begin(), s.end()); return *this; }
};
const size_t kMaxClip = (1 << 18) - 14;
int16_t Fp(float v) { v = std::clamp(v / 16, -1.f, 1.f); return (int16_t)std::min(32767, (int)lround(v * 32768)); }
}  // namespace
void Control::Open(SOCKET s, std::function<void(std::string)> f) {
  Close();
  { std::lock_guard<std::mutex> l(m_); s_ = s; open_ = true; q_.clear(); on_clip_ = std::move(f); }
  tx_ = std::thread([this] { SendLoop(); });
  rx_ = std::thread([this] { RecvLoop(); });
}
void Control::Close() {
  { std::lock_guard<std::mutex> l(m_); open_ = false; if (s_ != INVALID_SOCKET) shutdown(s_, SD_BOTH); cv_.notify_all(); }
  if (tx_.joinable()) tx_.join();
  if (rx_.joinable()) rx_.join();
  std::lock_guard<std::mutex> l(m_);
  if (s_ != INVALID_SOCKET) { closesocket(s_); s_ = INVALID_SOCKET; }
  q_.clear();
}
void Control::Put(std::vector<uint8_t> b) {
  std::lock_guard<std::mutex> l(m_);
  if (!open_) return;
  // Si aun no salio el movimiento anterior del mismo dedo, el nuevo lo reemplaza.
  if (b[0] == 2 && b[1] == MOVE && !q_.empty()) {
    auto& t = q_.back();
    if (t.size() == b.size() && std::equal(b.begin(), b.begin() + 10, t.begin())) { t = std::move(b); return; }
  }
  if (q_.size() > 2000) return;
  q_.push_back(std::move(b)); cv_.notify_all();
}
void Control::SendLoop() {
  std::unique_lock<std::mutex> l(m_);
  for (;;) {
    cv_.wait(l, [&] { return !open_ || !q_.empty(); });
    if (!open_) return;
    auto b = std::move(q_.front()); q_.pop_front(); SOCKET s = s_;
    l.unlock();
    size_t o = 0;
    while (o < b.size()) { int r = send(s, (const char*)b.data() + o, (int)(b.size() - o), 0); if (r <= 0) break; o += r; }
    l.lock();
    if (o < b.size()) { open_ = false; return; }
  }
}
bool Control::Recv(void* p, size_t n) {
  char* c = (char*)p;
  while (n) { int r = recv(s_, c, (int)n, 0); if (r <= 0) return false; c += r; n -= r; }
  return true;
}
void Control::RecvLoop() {
  uint8_t t, h[8];
  while (Recv(&t, 1)) {
    if (t == 0) {
      if (!Recv(h, 4)) return;
      uint32_t n = (uint32_t)h[0] << 24 | h[1] << 16 | h[2] << 8 | h[3];
      if (n > 1u << 18) return;
      std::string s(n, 0); if (n && !Recv(s.data(), n)) return;
      on_clip_(std::move(s));
    } else if (t == 1) { if (!Recv(h, 8)) return; }
    else if (t == 2) { if (!Recv(h, 4)) return; std::vector<char> d((size_t)(h[2] << 8 | h[3])); if (!d.empty() && !Recv(d.data(), d.size())) return; }
    else return;
  }
}
void Control::Key(int a, int c, int rep, int meta) { Put(W(0).u8(a).u32(c).u32(rep).u32(meta).b); }
void Control::Text(const std::string& s) { Put(W(1).str(s).b); }
void Control::Touch(int a, uint64_t id, int x, int y, int w, int h) {
  Put(W(2).u8(a).u64(id).u32(x).u32(y).u16(w).u16(h).u16(a == UP ? 0 : 0xffff).u32(0).u32(0).b);
}
void Control::Scroll(int x, int y, int w, int h, float dx, float dy) {
  Put(W(3).u32(x).u32(y).u16(w).u16(h).u16((uint16_t)Fp(dx)).u16((uint16_t)Fp(dy)).u32(0).b);
}
void Control::BackOrScreenOn() { Put(W(4).u8(DOWN).b); Put(W(4).u8(UP).b); }
void Control::CopyFromPhone(bool cut) { Put(W(8).u8(cut ? 2 : 1).b); }
bool Control::SetClipboard(const std::string& s, bool paste) {
  if (s.size() > kMaxClip) return false;
  Put(W(9).u64(0).u8(paste).str(s).b); return true;
}
void Control::DisplayPower(bool on) { Put(W(10).u8(on).b); }
void Control::ResetVideo() { Put(W(17).b); }
void Control::Rotate() { Put(W(11).b); }
}  // namespace hf
