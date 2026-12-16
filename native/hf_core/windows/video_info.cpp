#include "video_info.h"
#include "recorder.h"
#include <objbase.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <wrl/client.h>
extern "C" {
#include <libavformat/avformat.h>
}
namespace hf {
VideoInfo ReadVideoInfo(const std::string& path) {
  VideoInfo v;
  AVFormatContext* f = nullptr;
  if (avformat_open_input(&f, path.c_str(), nullptr, nullptr) == 0) {
    if (f->duration > 0) v.ms = f->duration / 1000;
    for (unsigned i = 0; i < f->nb_streams; i++) {
      auto* c = f->streams[i]->codecpar;
      if (c->codec_type == AVMEDIA_TYPE_VIDEO) { v.w = c->width; v.h = c->height; }
    }
    avformat_close_input(&f);
  }
  Microsoft::WRL::ComPtr<IShellItemImageFactory> sf;
  HBITMAP bm = nullptr;
  if (SUCCEEDED(SHCreateItemFromParsingName(Utf8ToWide(path).c_str(), nullptr, IID_PPV_ARGS(&sf))) &&
      SUCCEEDED(sf->GetImage({360, 360}, SIIGBF_THUMBNAILONLY | SIIGBF_BIGGERSIZEOK, &bm))) {
    BITMAP b;
    GetObject(bm, sizeof b, &b);
    BITMAPINFO bi{};
    bi.bmiHeader = {sizeof(BITMAPINFOHEADER), b.bmWidth, -b.bmHeight, 1, 32, BI_RGB};
    v.bgra.resize((size_t)b.bmWidth * b.bmHeight * 4);
    HDC dc = GetDC(nullptr);
    if (GetDIBits(dc, bm, 0, b.bmHeight, v.bgra.data(), &bi, DIB_RGB_COLORS)) {
      v.tw = b.bmWidth;
      v.th = b.bmHeight;
      for (size_t i = 3; i < v.bgra.size(); i += 4) v.bgra[i] = 255;
    } else {
      v.bgra.clear();
    }
    ReleaseDC(nullptr, dc);
    DeleteObject(bm);
  }
  return v;
}
void JobThread::Run(std::function<void()> f) {
  std::lock_guard<std::mutex> l(m_);
  if (stop_) return;
  q_.push_back(std::move(f));
  cv_.notify_all();
  if (th_.joinable()) return;
  th_ = std::thread([this] {
    (void)CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    std::unique_lock<std::mutex> l(m_);
    while (!stop_) {
      if (q_.empty()) { cv_.wait(l); continue; }
      auto f = std::move(q_.front());
      q_.pop_front();
      l.unlock();
      f();
      l.lock();
    }
    q_.clear();
    l.unlock();
    CoUninitialize();
  });
}
void JobThread::Stop() {
  { std::lock_guard<std::mutex> l(m_); stop_ = true; cv_.notify_all(); }
  if (th_.joinable()) th_.join();
}
}  // namespace hf
