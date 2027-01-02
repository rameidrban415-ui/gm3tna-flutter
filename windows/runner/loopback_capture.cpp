#include "loopback_capture.h"

#include <string>
#include <algorithm>
#include <cmath>
#include <cstring>
#include <mmreg.h>
#include <propsys.h>
#include <audioclientactivationparams.h>

using flutter::EncodableValue;
using Microsoft::WRL::ComPtr;

#ifndef VIRTUAL_AUDIO_DEVICE_PROCESS_LOOPBACK
#define VIRTUAL_AUDIO_DEVICE_PROCESS_LOOPBACK L"VAD\\Process_Loopback"
#endif

namespace {

// PKEY_Device_FriendlyName
const PROPERTYKEY kFriendlyName = {{0xa45c254e, 0xdf1c, 0x4efd,
    {0x80, 0x20, 0x67, 0xd1, 0x46, 0xa8, 0x50, 0xe0}}, 14};

std::string Utf8(const wchar_t* text) {
  if (!text || !*text) return {};
  const int size = WideCharToMultiByte(CP_UTF8, 0, text, -1, nullptr, 0, nullptr, nullptr);
  if (size <= 1) return {};
  std::vector<char> buffer(static_cast<size_t>(size));
  if (!WideCharToMultiByte(CP_UTF8, 0, text, -1, buffer.data(), size, nullptr, nullptr)) {
    return {};
  }
  return std::string(buffer.data());
}

// v6.59.61: ملف علامة «صوت الحاسبة شغّال» — ينحذف بـStop() (حتى بالطلعة
// العادية). إذا البرنامج طاح وهو موجود، التطبيق بالمرة الجاية يطفي الخيار.
std::wstring SystemAudioMarkerPath() {
  wchar_t base[MAX_PATH];
  const DWORD n = GetEnvironmentVariableW(L"APPDATA", base, MAX_PATH);
  if (n == 0 || n >= MAX_PATH - 48) return {};
  std::wstring dir = std::wstring(base) + L"\\RoohVoice";
  CreateDirectoryW(dir.c_str(), nullptr);
  return dir + L"\\system_audio.running";
}

// اسم الجهاز «الافتراضي» بإعدادات صوت ويندوز (مو جهاز «الاتصالات») — مثل
// كرت الكرتيف إذا هو الافتراضي.
std::string DefaultEndpointName(IMMDeviceEnumerator* enumerator, EDataFlow flow) {
  ComPtr<IMMDevice> device;
  if (FAILED(enumerator->GetDefaultAudioEndpoint(flow, eConsole, &device))) return {};
  ComPtr<IPropertyStore> props;
  if (FAILED(device->OpenPropertyStore(STGM_READ, &props))) return {};
  PROPVARIANT title;
  PropVariantInit(&title);
  std::string name;
  if (SUCCEEDED(props->GetValue(kFriendlyName, &title)) && title.vt == VT_LPWSTR) {
    name = Utf8(title.pwszVal);
  }
  PropVariantClear(&title);
  return name;
}

// يستلم نتيجة ActivateAudioInterfaceAsync (تجي بخيط ثاني). لازم «agile».
class ActivationHandler final : public IActivateAudioInterfaceCompletionHandler,
                          public IAgileObject {
 public:
  ActivationHandler() : done_(CreateEventW(nullptr, TRUE, FALSE, nullptr)) {}
  ActivationHandler(const ActivationHandler&) = delete;
  ActivationHandler& operator=(const ActivationHandler&) = delete;

  IFACEMETHODIMP QueryInterface(REFIID riid, void** object) override {
    if (!object) return E_POINTER;
    if (riid == __uuidof(IUnknown) ||
        riid == __uuidof(IActivateAudioInterfaceCompletionHandler)) {
      *object = static_cast<IActivateAudioInterfaceCompletionHandler*>(this);
    } else if (riid == __uuidof(IAgileObject)) {
      *object = static_cast<IAgileObject*>(this);
    } else {
      *object = nullptr;
      return E_NOINTERFACE;
    }
    AddRef();
    return S_OK;
  }
  IFACEMETHODIMP_(ULONG) AddRef() override {
    return static_cast<ULONG>(InterlockedIncrement(&refs_));
  }
  IFACEMETHODIMP_(ULONG) Release() override {
    const LONG left = InterlockedDecrement(&refs_);
    if (left == 0) delete this;
    return static_cast<ULONG>(left);
  }
  IFACEMETHODIMP ActivateCompleted(IActivateAudioInterfaceAsyncOperation* operation) override {
    HRESULT activated = E_UNEXPECTED;
    ComPtr<IUnknown> unknown;
    HRESULT hr = operation->GetActivateResult(&activated, &unknown);
    if (SUCCEEDED(hr)) hr = activated;
    if (SUCCEEDED(hr)) hr = unknown ? unknown.As(&client_) : E_NOINTERFACE;
    result_ = hr;
    if (done_) SetEvent(done_);
    return S_OK;
  }

  HANDLE done() const { return done_; }
  HRESULT result() const { return result_; }
  ComPtr<IAudioClient> client() const { return client_; }

 private:
  ~ActivationHandler() {
    if (done_) CloseHandle(done_);
  }
  LONG refs_ = 1;
  HANDLE done_;
  HRESULT result_ = E_PENDING;
  ComPtr<IAudioClient> client_;
};

using ActivateFn = HRESULT(WINAPI*)(LPCWSTR, REFIID, PROPVARIANT*,
                                     IActivateAudioInterfaceCompletionHandler*,
                                     IActivateAudioInterfaceAsyncOperation**);

// صوت كل البرامج ما عدا برنامجنا (وأي برنامج يشغّله) — بلا صوت الغرفة.
HRESULT ActivateProcessLoopback(ComPtr<IAudioClient>& out) {
  // من mmdevapi.dll وقت التشغيل: إذا ويندوز ما بيه، يرجع خطأ بدل ما البرنامج
  // ما يشتغل أصلاً.
  static const ActivateFn activate = []() -> ActivateFn {
    HMODULE library = LoadLibraryExW(L"mmdevapi.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!library) return nullptr;
    return reinterpret_cast<ActivateFn>(GetProcAddress(library, "ActivateAudioInterfaceAsync"));
  }();
  if (!activate) return E_NOTIMPL;

  AUDIOCLIENT_ACTIVATION_PARAMS params{};
  params.ActivationType = AUDIOCLIENT_ACTIVATION_TYPE_PROCESS_LOOPBACK;
  params.ProcessLoopbackParams.TargetProcessId = GetCurrentProcessId();
  params.ProcessLoopbackParams.ProcessLoopbackMode =
      PROCESS_LOOPBACK_MODE_EXCLUDE_TARGET_PROCESS_TREE;
  PROPVARIANT activation;
  PropVariantInit(&activation);
  activation.vt = VT_BLOB;
  activation.blob.cbSize = static_cast<ULONG>(sizeof(params));
  activation.blob.pBlobData = reinterpret_cast<BYTE*>(&params);

  auto* handler = new ActivationHandler();
  if (!handler->done()) {
    handler->Release();
    return E_OUTOFMEMORY;
  }
  ComPtr<IActivateAudioInterfaceAsyncOperation> operation;
  HRESULT hr = activate(VIRTUAL_AUDIO_DEVICE_PROCESS_LOOPBACK, __uuidof(IAudioClient),
                        &activation, handler, &operation);
  if (SUCCEEDED(hr)) {
    hr = WaitForSingleObject(handler->done(), 3000) == WAIT_OBJECT_0
        ? handler->result()
        : HRESULT_FROM_WIN32(ERROR_TIMEOUT);
  }
  if (SUCCEEDED(hr)) {
    out = handler->client();
    if (!out) hr = E_NOINTERFACE;
  }
  handler->Release();
  return hr;
}

}  // namespace

// Ask for the render endpoint actually used by the music player.
static HRESULT ChooseOutput(IMMDeviceEnumerator* enumerator, std::wstring& selected) {
  ComPtr<IMMDeviceCollection> devices;
  HRESULT hr = enumerator->EnumAudioEndpoints(eRender, DEVICE_STATE_ACTIVE, &devices);
  if (FAILED(hr)) return hr;
  UINT count = 0;
  hr = devices->GetCount(&count);
  if (FAILED(hr)) return hr;
  selected.clear();
  if (count <= 1) return S_OK;

  HMENU menu = CreatePopupMenu();
  if (!menu) return E_FAIL;
  AppendMenuW(menu, MF_STRING, 1, L"جهاز إخراج الموسيقى الافتراضي");
  std::vector<std::wstring> ids;
  for (UINT i = 0; i < count; ++i) {
    ComPtr<IMMDevice> device;
    ComPtr<IPropertyStore> props;
    if (FAILED(devices->Item(i, &device)) ||
        FAILED(device->OpenPropertyStore(STGM_READ, &props))) continue;
    LPWSTR id = nullptr;
    if (FAILED(device->GetId(&id))) continue;
    PROPVARIANT title{};
    if (SUCCEEDED(props->GetValue(kFriendlyName, &title)) && title.vt == VT_LPWSTR &&
        title.pwszVal && AppendMenuW(menu, MF_STRING, ids.size() + 2, title.pwszVal)) {
      ids.emplace_back(id);
    }
    PropVariantClear(&title);
    CoTaskMemFree(id);
  }
  POINT cursor{};
  GetCursorPos(&cursor);
  UINT command = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON,
                                cursor.x, cursor.y, 0, GetActiveWindow(), nullptr);
  DestroyMenu(menu);
  if (!command) return HRESULT_FROM_WIN32(ERROR_CANCELLED);
  if (command > 1) selected = ids.at(command - 2);
  return S_OK;
}

LoopbackCapture::LoopbackCapture(flutter::BinaryMessenger* messenger) {
  channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "rooh/windows_playback_capture", &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "stop") { Stop(); result->Success(); return; }
    if (call.method_name() == "level") {
      result->Success(EncodableValue(system_level_.load()));
      return;
    }
    if (call.method_name() == "gain") {
      const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
      if (args) {
        auto it = args->find(EncodableValue("gain"));
        if (it != args->end()) {
          if (const auto* d = std::get_if<double>(&it->second)) {
            gain_ = std::clamp(*d, 0.0, 1.0);
            system_gain_ = gain_;
          }
        }
      }
      result->Success();
      return;
    }
    if (call.method_name() == "defaultDevices") {
      // أسماء المايك والسماعة «الافتراضية» بويندوز — Dart يختارهم إذا
      // المستخدم ما اختار جهاز («الافتراضي»).
      flutter::EncodableMap names;
      ComPtr<IMMDeviceEnumerator> enumerator;
      if (SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                                     IID_PPV_ARGS(enumerator.GetAddressOf())))) {
        names[EncodableValue("input")] =
            EncodableValue(DefaultEndpointName(enumerator.Get(), eCapture));
        names[EncodableValue("output")] =
            EncodableValue(DefaultEndpointName(enumerator.Get(), eRender));
      }
      result->Success(EncodableValue(names));
      return;
    }
    if (call.method_name() == "start") {
      bool whole = false;
      if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
        auto mode = args->find(EncodableValue("mode"));
        if (mode != args->end()) {
          if (const auto* text = std::get_if<std::string>(&mode->second)) {
            whole = *text == "system";
          }
        }
      }
      if (whole) {
        const HRESULT started = StartSystem();
        if (FAILED(started)) {
          Stop();
          result->Error("system",
                        "تعذّر التقاط صوت الجهاز مع استثناء صوت الروم. استمر بالمايك فقط؛ قد تحتاج إصدار ويندوز أحدث.");
        } else {
          result->Success(EncodableValue(true));
        }
        return;
      }
      HRESULT hr = Start(true);
      if (hr == HRESULT_FROM_WIN32(ERROR_CANCELLED)) {
        Stop(); result->Error("cancelled", "تم إلغاء اختيار جهاز الصوت"); return;
      }
      if (FAILED(hr)) { Stop(); result->Error("output", "تعذّر فتح جهاز إخراج الصوت في ويندوز"); }
      else result->Success(EncodableValue(true));
      return;
    }
    if (call.method_name() == "read") {
      flutter::EncodableList data;
      HRESULT hr = Read(data);
      if (hr == AUDCLNT_E_DEVICE_INVALIDATED && !system_thread_.joinable()) { data.clear(); hr = Start(false); }
      if (FAILED(hr)) { Stop(); result->Error("capture", "انقطع جهاز إخراج الصوت في ويندوز"); }
      else result->Success(EncodableValue(std::move(data)));
      return;
    }
    result->NotImplemented();
  });
}
LoopbackCapture::~LoopbackCapture() { channel_->SetMethodCallHandler(nullptr); Stop(); }
void LoopbackCapture::Stop() {
  // صوت الحاسبة: يوكف الخيط وينتظره (يطلع خلال 20ms).
  system_stop_ = true;
  system_level_ = 0.0;
  if (system_thread_.joinable()) {
    system_thread_.join();
    const std::wstring marker = SystemAudioMarkerPath();
    if (!marker.empty()) DeleteFileW(marker.c_str());
  }
  if (system_ready_) {
    CloseHandle(system_ready_);
    system_ready_ = nullptr;
  }
  {
    std::lock_guard<std::mutex> lock(system_mutex_);
    system_packets_.clear();
    system_failed_ = false;
  }
  system_level_ = 0.0;
  if (client_) client_->Stop();
  capture_.Reset(); client_.Reset();
  CoTaskMemFree(format_); format_ = nullptr;
  phase_ = count_ = 0; sum_ = 0; used_ = 0; encoder_.reset();
}
HRESULT LoopbackCapture::Start(bool choose_output) {
  Stop();
  encoder_ = std::make_unique<PlaybackEncoder>(48000, true);
  if (!encoder_->ready()) return E_FAIL;
  ComPtr<IMMDeviceEnumerator> enumerator;
  ComPtr<IMMDevice> device;
  HRESULT hr = CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                                IID_PPV_ARGS(enumerator.GetAddressOf()));
  if (FAILED(hr)) return hr;
  if (choose_output) {
    hr = ChooseOutput(enumerator.Get(), selected_output_);
    if (FAILED(hr)) return hr;
  }
  hr = selected_output_.empty()
      ? enumerator->GetDefaultAudioEndpoint(eRender, eMultimedia, &device)
      : enumerator->GetDevice(selected_output_.c_str(), &device);
  if (FAILED(hr)) return hr;
  hr = device->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr,
                        reinterpret_cast<void**>(client_.GetAddressOf()));
  if (FAILED(hr)) return hr;
  hr = client_->GetMixFormat(&format_);
  if (FAILED(hr)) return hr;
  DWORD kind = format_->wFormatTag;
  if (kind == WAVE_FORMAT_EXTENSIBLE && format_->cbSize >= 22)
    kind = reinterpret_cast<WAVEFORMATEXTENSIBLE*>(format_)->SubFormat.Data1;
  floating_ = kind == WAVE_FORMAT_IEEE_FLOAT;
  const auto bits = format_->wBitsPerSample;
  if (!(floating_ && bits == 32) && !(kind == WAVE_FORMAT_PCM && (bits == 16 || bits == 24 || bits == 32)))
    return AUDCLNT_E_UNSUPPORTED_FORMAT;
  if (!format_->nChannels || !format_->nSamplesPerSec) return AUDCLNT_E_UNSUPPORTED_FORMAT;
  hr = client_->Initialize(AUDCLNT_SHAREMODE_SHARED, AUDCLNT_STREAMFLAGS_LOOPBACK,
                           2000000, 0, format_, nullptr);
  if (FAILED(hr)) return hr;
  hr = client_->GetService(IID_PPV_ARGS(capture_.GetAddressOf()));
  return FAILED(hr) ? hr : client_->Start();
}
HRESULT LoopbackCapture::Read(flutter::EncodableList& packets) {
  if (system_thread_.joinable()) {
    // صوت الحاسبة: الحزم جاهزة من الخيط.
    std::lock_guard<std::mutex> lock(system_mutex_);
    for (auto& packet : system_packets_) packets.emplace_back(std::move(packet));
    system_packets_.clear();
    return system_failed_ ? E_FAIL : S_OK;
  }
  if (!capture_) return E_UNEXPECTED;
  UINT32 available = 0;
  HRESULT hr;
  while (SUCCEEDED(hr = capture_->GetNextPacketSize(&available)) && available) {
    BYTE* data = nullptr; UINT32 frames = 0; DWORD flags = 0;
    hr = capture_->GetBuffer(&data, &frames, &flags, nullptr, nullptr);
    if (FAILED(hr)) break;
    const unsigned width = format_->wBitsPerSample / 8;
    for (UINT32 i = 0; i < frames; ++i) {
      double mono = 0;
      if (!(flags & AUDCLNT_BUFFERFLAGS_SILENT)) {
        for (unsigned c = 0; c < format_->nChannels; ++c) {
          const BYTE* p = data + i * format_->nBlockAlign + c * width;
          if (floating_) { float f; std::memcpy(&f, p, 4); if (std::isfinite(f)) mono += f; }
          else {
            int32_t n = 0; std::memcpy(reinterpret_cast<BYTE*>(&n) + 4 - width, p, width);
            mono += n / 2147483648.0;
          }
        }
      }
      sum_ += mono / format_->nChannels;
      ++count_; phase_ += 48000;
      gain_now_ += (gain_ - gain_now_) * 0.002;
      const double sample = std::clamp(sum_ / count_ * gain_now_, -1.0, 1.0) * 32767;
      if (phase_ >= format_->nSamplesPerSec) {
        do {
          frame_[used_++] = static_cast<int16_t>(sample);
          if (used_ == frame_.size()) {
            auto packet = encoder_->packet(frame_.data(), sequence_++, timestamp_);
            if (packet.empty()) {
              capture_->ReleaseBuffer(frames);
              return E_FAIL;
            }
            packets.emplace_back(std::move(packet));
            timestamp_ += 960;
            used_ = 0;
          }
          phase_ -= format_->nSamplesPerSec;
        } while (phase_ >= format_->nSamplesPerSec);
        count_ = 0; sum_ = 0;
      }
    }
    hr = capture_->ReleaseBuffer(frames);
    if (FAILED(hr)) break;
  }
  return hr;
}

HRESULT LoopbackCapture::StartSystem() {
  Stop();
  system_stop_ = false;
  system_start_hr_ = E_PENDING;
  system_ready_ = CreateEventW(nullptr, TRUE, FALSE, nullptr);
  if (!system_ready_) return HRESULT_FROM_WIN32(GetLastError());
  {
    const std::wstring marker = SystemAudioMarkerPath();
    if (!marker.empty()) {
      HANDLE file = CreateFileW(marker.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS,
                                FILE_ATTRIBUTE_NORMAL, nullptr);
      if (file != INVALID_HANDLE_VALUE) CloseHandle(file);
    }
  }
  system_thread_ = std::thread(&LoopbackCapture::SystemLoop, this);
  // التفعيل يخلص بأجزاء من الثانية؛ أقصى شي 4 ثواني.
  if (WaitForSingleObject(system_ready_, 4000) != WAIT_OBJECT_0) {
    return HRESULT_FROM_WIN32(ERROR_TIMEOUT);
  }
  return system_start_hr_.load();
}

void LoopbackCapture::SystemLoop() {
  const HRESULT com = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  HRESULT hr = FAILED(com) ? com : S_OK;
  HANDLE samples = CreateEventW(nullptr, FALSE, FALSE, nullptr);
  if (SUCCEEDED(hr) && !samples) hr = HRESULT_FROM_WIN32(GetLastError());
  ComPtr<IAudioClient> client;
  ComPtr<IAudioCaptureClient> capture;
  WAVEFORMATEX format{};
  if (SUCCEEDED(hr)) {
    // 48000 أول (بلا تحويل)، وإذا ما قبلها 44100 (مثل مثال مايكروسوفت).
    for (const DWORD rate : {48000UL, 44100UL}) {
      client.Reset();
      hr = ActivateProcessLoopback(client);
      if (FAILED(hr)) break;  // ويندوز ما يدعمها — لا تعيد.
      format.wFormatTag = WAVE_FORMAT_PCM;
      format.nChannels = 2;
      format.nSamplesPerSec = rate;
      format.wBitsPerSample = 16;
      format.nBlockAlign = static_cast<WORD>(format.nChannels * format.wBitsPerSample / 8);
      format.nAvgBytesPerSec = format.nSamplesPerSec * format.nBlockAlign;
      format.cbSize = 0;
      hr = client->Initialize(AUDCLNT_SHAREMODE_SHARED,
                              AUDCLNT_STREAMFLAGS_LOOPBACK | AUDCLNT_STREAMFLAGS_EVENTCALLBACK,
                              200000, 0, &format, nullptr);
      if (SUCCEEDED(hr)) break;
    }
  }
  if (SUCCEEDED(hr)) hr = client->SetEventHandle(samples);
  if (SUCCEEDED(hr)) hr = client->GetService(IID_PPV_ARGS(capture.GetAddressOf()));
  std::unique_ptr<PlaybackEncoder> encoder;
  if (SUCCEEDED(hr)) {
    // Keep the existing mono Opus/RTP format on every listener; increase
    // the Windows music bitrate only. No microphone DSP on this stream.
    encoder = std::make_unique<PlaybackEncoder>(48000, true, 80000);
    if (!encoder->ready()) hr = E_FAIL;
  }
  if (SUCCEEDED(hr)) hr = client->Start();
  system_start_hr_ = hr;
  SetEvent(system_ready_);

  if (SUCCEEDED(hr)) {
    SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_HIGHEST);
    std::array<int16_t, 960> frame{};
    size_t used = 0;
    uint16_t sequence = 0;
    uint32_t stamp = 0;
    bool ok = true;
    uint64_t produced = 0;  // عينات 48000 انرسلت
    // كل عينة 48000 تنحسب من معدل العينات اللي قبلها (نفس طريقة وضع الجهاز).
    const unsigned rate = static_cast<unsigned>(format.nSamplesPerSec);
    unsigned phase = 0, taken = 0;
    double sum = 0;
    double gain = system_gain_.load();
    double frame_energy = 0.0;
    auto emit = [&](double value) {
      value = std::clamp(value, -1.0, 1.0);
      frame_energy += value * value;
      frame[used++] = static_cast<int16_t>(value * 32767);
      ++produced;
      if (used < frame.size()) return;
      system_level_ = std::max(std::sqrt(frame_energy / frame.size()), system_level_.load() * 0.88);
      frame_energy = 0.0;
      used = 0;
      auto packet = encoder->packet(frame.data(), sequence++, stamp);
      stamp += 960;
      if (packet.empty()) {
        ok = false;
        return;
      }
      std::lock_guard<std::mutex> guard(system_mutex_);
      // Bound stale music to 240ms rather than injecting delayed audio bursts.
      if (system_packets_.size() >= 12) system_packets_.pop_front();
      system_packets_.push_back(std::move(packet));
    };
    LARGE_INTEGER frequency{}, base{};
    QueryPerformanceFrequency(&frequency);
    QueryPerformanceCounter(&base);
    uint64_t base_produced = 0;
    while (ok && !system_stop_.load()) {
      WaitForSingleObject(samples, 20);
      bool got = false;
      UINT32 available = 0;
      while (ok && SUCCEEDED(hr = capture->GetNextPacketSize(&available)) && available) {
        BYTE* data = nullptr;
        UINT32 frames = 0;
        DWORD flags = 0;
        hr = capture->GetBuffer(&data, &frames, &flags, nullptr, nullptr);
        if (FAILED(hr)) break;
        const auto* pcm = reinterpret_cast<const int16_t*>(data);
        const bool silent = (flags & AUDCLNT_BUFFERFLAGS_SILENT) != 0;
        const double target = system_gain_.load();
        for (UINT32 i = 0; i < frames && ok; ++i) {
          const double mono = silent
              ? 0.0
              : (static_cast<double>(pcm[2 * i]) + static_cast<double>(pcm[2 * i + 1])) / 65536.0;
          sum += mono;
          ++taken;
          phase += 48000;
          gain += (target - gain) * 0.002;
          if (phase >= rate) {
            const double value = sum / taken * gain;
            do {
              emit(value);
              phase -= rate;
            } while (ok && phase >= rate);
            taken = 0;
            sum = 0;
          }
        }
        hr = capture->ReleaseBuffer(frames);
        got = true;
        if (FAILED(hr)) break;
      }
      if (FAILED(hr)) break;
      LARGE_INTEGER now{};
      QueryPerformanceCounter(&now);
      if (got) {
        base = now;
        base_produced = produced;
        continue;
      }
      // ماكو شي ديشتغل: نكمّل سكوت بسرعة الوقت حتى يبقى الصوت متصل (مثل
      // المايك) — ونبقى 20ms ورا حتى ما نسبق الصوت الحقيقي لمن يرجع.
      const uint64_t elapsed = static_cast<uint64_t>(now.QuadPart - base.QuadPart);
      const uint64_t expected =
          base_produced + elapsed * 48000 / static_cast<uint64_t>(frequency.QuadPart);
      if (expected > produced + 1920) {
        const uint64_t missing = expected - produced - 960;
        for (uint64_t k = 0; k < missing && ok; ++k) emit(0.0);
      }
    }
    client->Stop();
    if ((FAILED(hr) || !ok) && !system_stop_.load()) {
      std::lock_guard<std::mutex> guard(system_mutex_);
      system_failed_ = true;
    }
  }
  capture.Reset();
  client.Reset();
  encoder.reset();
  if (samples) CloseHandle(samples);
  if (SUCCEEDED(com)) CoUninitialize();
}
