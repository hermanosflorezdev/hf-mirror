#include "recorder.h"
#include "prefs.h"
#include <objbase.h>
#include <shlobj.h>
#include <algorithm>
#include <cstring>
extern "C" {
#include <libavformat/avformat.h>
}
namespace hf {
static int64_t NowUs() {
  LARGE_INTEGER f, c;
  QueryPerformanceFrequency(&f);
  QueryPerformanceCounter(&c);
  return (int64_t)((double)c.QuadPart * 1e6 / f.QuadPart);
}
std::string WideToUtf8(const std::wstring& w) {
  int n = WideCharToMultiByte(CP_UTF8, 0, w.data(), (int)w.size(), nullptr, 0, nullptr, nullptr);
  std::string s(n, 0);
  WideCharToMultiByte(CP_UTF8, 0, w.data(), (int)w.size(), s.data(), n, nullptr, nullptr);
  return s;
}
std::wstring Utf8ToWide(const std::string& s) {
  int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0);
  std::wstring w(n, 0);
  MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), w.data(), n);
  return w;
}
std::string KnownFolder(const GUID& id) {
  PWSTR p = nullptr;
  std::wstring d;
  if (SUCCEEDED(SHGetKnownFolderPath(id, 0, nullptr, &p))) d = p;
  CoTaskMemFree(p);
  return WideToUtf8(d);
}
std::string MediaFolder(bool pictures) {
  PWSTR p = nullptr;
  std::wstring d;
  if (SUCCEEDED(SHGetKnownFolderPath(pictures ? FOLDERID_Pictures : FOLDERID_Videos, KF_FLAG_CREATE, nullptr, &p))) d = p;
  CoTaskMemFree(p);
  if (d.empty()) return "";
  d += L"\\HF Mirror";
  CreateDirectoryW(d.c_str(), nullptr);
  return WideToUtf8(d);
}
std::string FreeName(const std::string& base, const char* ext) {
  for (int i = 1;; i++) {
    std::string s = base + (i > 1 ? " (" + std::to_string(i) + ")" : "") + ext;
    if (GetFileAttributesW(Utf8ToWide(s).c_str()) == INVALID_FILE_ATTRIBUTES) return s;
  }
}
std::string NowName() {
  SYSTEMTIME t;
  GetLocalTime(&t);
  char b[64];
  snprintf(b, sizeof b, "%04d-%02d-%02d %02d-%02d", t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute);
  return b;
}

void Recorder::Begin(const std::string& base, bool mkv, std::vector<uint8_t> acfg, Done done) {
  Finish();
  std::lock_guard<std::mutex> l(m_);
  base_ = base;
  mkv_ = mkv;
  acfg_ = std::move(acfg);
  done_ = std::move(done);
  q_.clear();
  bytes_ = 0;
  paused_ = failed_ = false;
  want_key_ = on_ = true;
  t0_ = acc_ = 0;
  part_ = 0;
  err_.clear();
  th_ = std::thread([this] { Run(); });
}
void Recorder::Finish() {
  {
    std::lock_guard<std::mutex> l(m_);
    on_ = false;
    cv_.notify_all();
  }
  if (th_.joinable()) th_.join();
}
void Recorder::Config(const uint8_t* d, size_t n, int w, int h, bool h265) {
  std::lock_guard<std::mutex> l(m_);
  cfg_.assign(d, d + n);
  w_ = w;
  h_ = h;
  h265_ = h265;
}
void Recorder::Push(Pkt p) {  // con m_ tomado
  bytes_ += p.d.size();
  if (bytes_ > 200u << 20) {
    failed_ = true;
    on_ = false;
    cv_.notify_all();
    return;
  }
  p.wall = NowUs();
  q_.push_back(std::move(p));
  cv_.notify_all();
}
void Recorder::Video(const uint8_t* d, size_t n, int64_t pts, bool key) {
  std::lock_guard<std::mutex> l(m_);
  if (!on_ || paused_ || (want_key_ && !key) || cfg_.empty()) return;
  if (want_key_) {
    want_key_ = false;
    t0_ = NowUs();
  }
  Pkt p;
  p.d.assign(d, d + n);
  p.pts = pts;
  p.key = key;
  if (key) {
    p.cfg = cfg_;
    p.w = w_;
    p.h = h_;
    p.h265 = h265_;
  }
  Push(std::move(p));
}
void Recorder::Audio(const uint8_t* d, size_t n, int64_t pts) {
  std::lock_guard<std::mutex> l(m_);
  if (!on_ || paused_ || want_key_ || acfg_.empty()) return;
  Pkt p;
  p.d.assign(d, d + n);
  p.pts = pts;
  p.video = false;
  Push(std::move(p));
}
void Recorder::Pause(bool on) {
  std::lock_guard<std::mutex> l(m_);
  if (!on_ || on == paused_) return;
  paused_ = on;
  if (!on) return;
  if (!want_key_) {
    acc_ += NowUs() - t0_;
    Pkt p;
    p.pause = true;
    Push(std::move(p));
  }
  want_key_ = true;
}
int Recorder::Seconds() const {
  std::lock_guard<std::mutex> l(m_);
  return (int)((acc_ + (on_ && !want_key_ ? NowUs() - t0_ : 0)) / 1000000);
}

bool Recorder::OpenFile(const Pkt& p) {
  path_ = FreeName(base_ + (part_ ? std::string(TA(" parte ", " part ")) + std::to_string(part_ + 1) : ""), mkv_ ? ".mkv" : ".mp4");
  part_++;
  if (avformat_alloc_output_context2(&fc_, nullptr, mkv_ ? "matroska" : "mp4", path_.c_str()) < 0) return false;
  auto extra = [](AVStream* s, const std::vector<uint8_t>& d) {
    s->codecpar->extradata = (uint8_t*)av_mallocz(d.size() + AV_INPUT_BUFFER_PADDING_SIZE);
    memcpy(s->codecpar->extradata, d.data(), d.size());
    s->codecpar->extradata_size = (int)d.size();
  };
  AVStream* v = avformat_new_stream(fc_, nullptr);
  v->codecpar->codec_type = AVMEDIA_TYPE_VIDEO;
  v->codecpar->codec_id = p.h265 ? AV_CODEC_ID_HEVC : AV_CODEC_ID_H264;
  if (p.h265 && !mkv_) v->codecpar->codec_tag = MKTAG('h', 'v', 'c', '1');  // el reproductor de Windows no abre «hev1»
  v->codecpar->format = AV_PIX_FMT_YUV420P;
  v->codecpar->width = p.w;
  v->codecpar->height = p.h;
  v->time_base = {1, 1000000};
  extra(v, p.cfg);
  if (!acfg_.empty()) {
    AVStream* a = avformat_new_stream(fc_, nullptr);
    a->codecpar->codec_type = AVMEDIA_TYPE_AUDIO;
    a->codecpar->codec_id = AV_CODEC_ID_AAC;
    a->codecpar->sample_rate = 48000;
    a->codecpar->frame_size = 1024;
    av_channel_layout_default(&a->codecpar->ch_layout, 2);
    a->time_base = {1, 48000};
    extra(a, acfg_);
  }
  // hybrid_fragmented: si el PC se apaga a mitad, lo grabado se puede abrir; al terminar
  // queda un MP4 normal.
  AVDictionary* o = nullptr;
  if (!mkv_) {
    av_dict_set(&o, "movflags", "hybrid_fragmented", 0);
    av_dict_set(&o, "frag_duration", "2000000", 0);
  }
  int rc = avio_open(&fc_->pb, path_.c_str(), AVIO_FLAG_WRITE);
  if (rc >= 0) rc = avformat_write_header(fc_, &o);
  av_dict_free(&o);
  if (rc < 0) {
    if (fc_->pb) avio_closep(&fc_->pb);
    avformat_free_context(fc_);
    fc_ = nullptr;
    return false;
  }
  file_cfg_ = p.cfg;
  origin_ = p.pts;
  shift_ = 0;
  last_v_ = last_a_ = cut_to_ = -1;
  return true;
}
bool Recorder::Write(AVPacket* p, int stream) {
  p->stream_index = stream;
  av_packet_rescale_ts(p, {1, 1000000}, fc_->streams[stream]->time_base);
  return av_write_frame(fc_, p) >= 0 && fc_->pb->error >= 0;
}
void Recorder::CloseFile(int64_t last_dur) {
  if (!fc_) return;
  if (prev_) {  // el ultimo cuadro dura hasta que se detuvo, aunque la pantalla estuviera quieta
    prev_->duration = std::max<int64_t>(last_dur, 16667);
    if (!Write(prev_, 0)) failed_ = true;
    av_packet_free(&prev_);
  }
  if (av_write_trailer(fc_) < 0 || fc_->pb->error < 0) failed_ = true;
  avio_closep(&fc_->pb);
  avformat_free_context(fc_);
  fc_ = nullptr;
  done_(path_, "");
}
void Recorder::Run() {
  SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL);
  int64_t paused_dur = -1;  // >= 0: en pausa, con lo que debe durar el ultimo cuadro
  for (;;) {
    Pkt p;
    {
      std::unique_lock<std::mutex> l(m_);
      cv_.wait(l, [&] { return !on_ || !q_.empty(); });
      if (failed_ || q_.empty()) break;
      p = std::move(q_.front());
      q_.pop_front();
      bytes_ -= p.d.size();
    }
    if (p.pause) {
      paused_dur = std::max<int64_t>(16667, p.wall - last_wall_);
      continue;
    }
    if (!p.video) {
      if (!fc_ || p.pts < origin_ || paused_dur >= 0 || p.pts < cut_to_) continue;
      int64_t t = p.pts - origin_ - shift_;
      if (t <= last_a_) continue;
      last_a_ = t;
      AVPacket* a = av_packet_alloc();
      if (av_new_packet(a, (int)p.d.size()) < 0) { av_packet_free(&a); failed_ = true; break; }
      memcpy(a->data, p.d.data(), p.d.size());
      a->pts = a->dts = t;
      a->duration = 21333;
      a->flags |= AV_PKT_FLAG_KEY;
      bool ok = Write(a, 1);
      av_packet_free(&a);
      if (!ok) { failed_ = true; break; }
      continue;
    }
    if (p.key && fc_ && p.cfg != file_cfg_) {  // giro: archivo nuevo
      CloseFile(paused_dur >= 0 ? paused_dur : p.pts - origin_ - shift_ - last_v_);
      paused_dur = -1;
    }
    if (!fc_) {
      if (!OpenFile(p)) { failed_ = true; break; }
      paused_dur = -1;
    }
    if (paused_dur >= 0) {  // al reanudar, el hueco de la pausa no queda en el video
      shift_ = p.pts - origin_ - (last_v_ + paused_dur);
      cut_to_ = p.pts;
      paused_dur = -1;
    }
    int64_t t = std::max(p.pts - origin_ - shift_, last_v_ + 1);
    if (prev_) {
      prev_->duration = t - last_v_;
      bool ok = Write(prev_, 0);
      av_packet_free(&prev_);
      if (!ok) { failed_ = true; break; }
    }
    prev_ = av_packet_alloc();
    if (av_new_packet(prev_, (int)p.d.size()) < 0) { av_packet_free(&prev_); failed_ = true; break; }
    memcpy(prev_->data, p.d.data(), p.d.size());
    prev_->pts = prev_->dts = t;
    if (p.key) prev_->flags |= AV_PKT_FLAG_KEY;
    last_v_ = t;
    last_wall_ = p.wall;
  }
  CloseFile(paused_dur >= 0 ? paused_dur : NowUs() - last_wall_);
  if (failed_) done_("", TA("No se pudo guardar el video. Revisa el espacio libre del disco.", "Couldn't save the video. Check the free disk space."));
}
}  // namespace hf
