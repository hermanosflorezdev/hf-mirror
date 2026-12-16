#include "adb.h"
#include <ws2tcpip.h>
#include <sstream>
namespace hf {
static std::wstring Wide(const std::string& s) {
  int n = MultiByteToWideChar(CP_UTF8, 0, s.c_str(), -1, nullptr, 0);
  std::wstring w(n, 0);
  MultiByteToWideChar(CP_UTF8, 0, s.c_str(), -1, w.data(), n);
  w.resize(n - 1);
  return w;
}
std::string ExeDir() {
  wchar_t b[1024]; GetModuleFileNameW(nullptr, b, 1024);
  std::wstring w(b); w = w.substr(0, w.rfind(L'\\'));
  int n = WideCharToMultiByte(CP_UTF8, 0, w.c_str(), -1, nullptr, 0, nullptr, nullptr);
  std::string s(n, 0); WideCharToMultiByte(CP_UTF8, 0, w.c_str(), -1, s.data(), n, nullptr, nullptr);
  s.resize(n - 1);
  return s;
}
static HANDLE Job() {
  static HANDLE j = [] {
    HANDLE h = CreateJobObjectW(nullptr, nullptr);
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION i{};
    i.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    SetInformationJobObject(h, JobObjectExtendedLimitInformation, &i, sizeof i);
    return h;
  }();
  return j;
}
static HANDLE Launch(const std::string& serial, const std::string& args, HANDLE* out_read, bool job, HANDLE* in_write = nullptr) {
  std::wstring cmd = Wide("\"" + ExeDir() + "\\adb.exe\" " + (serial.empty() ? "" : "-s \"" + serial + "\" ") + args);
  SECURITY_ATTRIBUTES sa{sizeof sa, nullptr, TRUE};
  HANDLE nul = CreateFileW(L"NUL", GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, &sa, OPEN_EXISTING, 0, nullptr);
  HANDLE w = nullptr, r = nullptr;
  if (in_write) { CreatePipe(&r, in_write, &sa, 0); SetHandleInformation(*in_write, HANDLE_FLAG_INHERIT, 0); }
  if (out_read) { CreatePipe(out_read, &w, &sa, 0); SetHandleInformation(*out_read, HANDLE_FLAG_INHERIT, 0); }
  STARTUPINFOEXW si{}; si.StartupInfo.cb = sizeof si;
  si.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
  si.StartupInfo.hStdInput = r ? r : nul; si.StartupInfo.hStdError = nul; si.StartupInfo.hStdOutput = w ? w : nul;
  // Solo se heredan estos handles: asi el servidor de adb no retiene tuberias de otro proceso.
  HANDLE inherit[3]; int ni = 0; inherit[ni++] = nul; if (w) inherit[ni++] = w; if (r) inherit[ni++] = r;
  SIZE_T sz = 0;
  InitializeProcThreadAttributeList(nullptr, 1, 0, &sz);
  std::vector<char> attr(sz);
  si.lpAttributeList = (LPPROC_THREAD_ATTRIBUTE_LIST)attr.data();
  InitializeProcThreadAttributeList(si.lpAttributeList, 1, 0, &sz);
  UpdateProcThreadAttribute(si.lpAttributeList, 0, PROC_THREAD_ATTRIBUTE_HANDLE_LIST, inherit, ni * sizeof(HANDLE), nullptr, nullptr);
  PROCESS_INFORMATION pi{};
  BOOL ok = CreateProcessW(nullptr, cmd.data(), nullptr, nullptr, TRUE,
                           CREATE_NO_WINDOW | CREATE_SUSPENDED | EXTENDED_STARTUPINFO_PRESENT, nullptr, nullptr, &si.StartupInfo, &pi);
  DeleteProcThreadAttributeList(si.lpAttributeList);
  CloseHandle(nul);
  if (w) CloseHandle(w);
  if (r) CloseHandle(r);
  if (!ok) { if (in_write) { CloseHandle(*in_write); *in_write = nullptr; } if (out_read) { CloseHandle(*out_read); *out_read = nullptr; } return nullptr; }
  if (job) AssignProcessToJobObject(Job(), pi.hProcess);
  ResumeThread(pi.hThread); CloseHandle(pi.hThread);
  return pi.hProcess;
}
std::string Adb(const std::string& serial, const std::string& args) {
  HANDLE r = nullptr, p = Launch(serial, args, &r, false);
  if (!p) return "";
  std::string out; char b[1024]; DWORD n;
  while (ReadFile(r, b, sizeof b, &n, nullptr) && n) out.append(b, n);
  CloseHandle(r); WaitForSingleObject(p, 10000); CloseHandle(p);
  return out;
}
HANDLE AdbStart(const std::string& serial, const std::string& args) { return Launch(serial, args, nullptr, true); }

HANDLE AdbPipe(const std::string& serial, const std::string& args, HANDLE* in, HANDLE* out) { return Launch(serial, args, out, true, in); }

// Quita redirecciones de una ejecucion que se cerro mal. Solo las nuestras: scid 4846xxxx.
static void CleanStaleForwards() {
  std::istringstream in(Adb("", "forward --list")); std::string ser, loc, rem;
  while (in >> ser >> loc >> rem)
    if (rem.find("scrcpy_4846") != std::string::npos) Adb(ser, "forward --remove " + loc);
}

void AdbTracker::Start(Fn fn) { fn_ = fn; th_ = std::thread([this] { Run(); }); }
void AdbTracker::Stop() {
  stop_ = true;
  SOCKET s = s_.load();
  if (s != INVALID_SOCKET) shutdown(s, SD_BOTH);
  if (th_.joinable()) th_.join();
}
static bool RecvAll(SOCKET s, char* p, int n) {
  while (n > 0) { int r = recv(s, p, n, 0); if (r <= 0) return false; p += r; n -= r; }
  return true;
}
void AdbTracker::Run() {
  bool first = true;
  while (!stop_) {
    Adb("", "start-server");
    if (first) { CleanStaleForwards(); first = false; }
    SOCKET s = socket(AF_INET, SOCK_STREAM, 0);
    sockaddr_in a{}; a.sin_family = AF_INET; a.sin_port = htons(5037); a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    const std::string q = "host:track-devices-l";
    char len[8]; snprintf(len, sizeof len, "%04x", (int)q.size());
    std::string msg = len + q; char st[4];
    if (connect(s, (sockaddr*)&a, sizeof a) == 0) {
      s_ = s;
      if (!stop_ && send(s, msg.data(), (int)msg.size(), 0) > 0 && RecvAll(s, st, 4) && memcmp(st, "OKAY", 4) == 0) {
        char h[5] = {};
        while (!stop_ && RecvAll(s, h, 4)) {
          int n = (int)strtol(h, nullptr, 16);
          if (n < 0 || n > (1 << 20)) break;  // respuesta rara de adb: se reconecta
          std::string body(n, 0);
          if (n && !RecvAll(s, body.data(), n)) break;
          std::vector<AdbDevice> list; std::istringstream in(body); std::string line;
          while (std::getline(in, line)) {
            std::istringstream ls(line); AdbDevice d; std::string t;
            if (!(ls >> d.serial >> d.state)) continue;
            while (ls >> t) if (t.rfind("model:", 0) == 0) d.model = t.substr(6);
            list.push_back(d);
          }
          fn_(list);
        }
      }
    }
    s_ = INVALID_SOCKET; closesocket(s);
    if (stop_) break;
    fn_({});
    for (int i = 0; i < 10 && !stop_; i++) Sleep(100);
  }
}
}  // namespace hf
