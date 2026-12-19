#include "pcm_output_plugin.h"

#include <utility>

namespace {
constexpr char kChannelName[] = "rooh/pcm_output";
constexpr int kSampleRate = 16000;
constexpr int kChannelCount = 1;
constexpr int kBitsPerSample = 16;
constexpr size_t kMaxQueuedBuffers = 24;
}  // namespace

PcmOutputPlugin::PcmOutputPlugin(flutter::BinaryMessenger* messenger) {
  channel_ = std::make_unique<
      flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, kChannelName,
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        HandleMethodCall(call, std::move(result));
      });
}

PcmOutputPlugin::~PcmOutputPlugin() { Release(); }

void PcmOutputPlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() == "initialize") {
    if (Initialize()) {
      result->Success(flutter::EncodableValue());
    } else {
      result->Error("audio_output", "Could not open Windows audio output");
    }
    return;
  }

  if (call.method_name() == "queuedFrames") {
    CleanCompletedBuffers();
    // At most 24 buffers of 20 ms can be pending. A buffer still owned
    // by the driver after three seconds indicates stalled playback.
    if (!buffers_.empty() &&
        GetTickCount64() - buffers_.front()->submitted_at_ms > 3000) {
      result->Error("audio_output", "Windows audio device stopped consuming PCM");
      return;
    }
    result->Success(flutter::EncodableValue(static_cast<int>(buffers_.size())));
    return;
  }

  if (call.method_name() == "feed") {
    const auto* bytes = std::get_if<std::vector<uint8_t>>(call.arguments());
    if (bytes == nullptr) {
      result->Error("audio_data", "Invalid PCM data");
      return;
    }
    if (!Feed(*bytes)) {
      result->Error("audio_output", "Could not feed PCM to Windows audio output");
      return;
    }
    result->Success(flutter::EncodableValue());
    return;
  }

  if (call.method_name() == "release") {
    Release();
    result->Success(flutter::EncodableValue());
    return;
  }

  result->NotImplemented();
}

bool PcmOutputPlugin::Initialize() {
  if (wave_out_ != nullptr) return true;

  WAVEFORMATEX format{};
  format.wFormatTag = WAVE_FORMAT_PCM;
  format.nChannels = static_cast<WORD>(kChannelCount);
  format.nSamplesPerSec = static_cast<DWORD>(kSampleRate);
  format.wBitsPerSample = static_cast<WORD>(kBitsPerSample);
  format.nBlockAlign = format.nChannels * format.wBitsPerSample / 8;
  format.nAvgBytesPerSec = format.nSamplesPerSec * format.nBlockAlign;
  format.cbSize = static_cast<WORD>(0);

  return waveOutOpen(&wave_out_, WAVE_MAPPER, &format, 0, 0, CALLBACK_NULL) ==
         MMSYSERR_NOERROR;
}

bool PcmOutputPlugin::Feed(const std::vector<uint8_t>& bytes) {
  if (bytes.empty()) return true;
  if (wave_out_ == nullptr && !Initialize()) return false;

  CleanCompletedBuffers();
  if (buffers_.size() >= kMaxQueuedBuffers) {
    // منع تراكم الصوت القديم لثوانٍ عند تعليق الجهاز أو ضغط المعالج.
    waveOutReset(wave_out_);
    CleanCompletedBuffers();
  }

  auto buffer = std::make_unique<AudioBuffer>();
  buffer->bytes.assign(bytes.begin(), bytes.end());
  buffer->header.lpData = buffer->bytes.data();
  buffer->header.dwBufferLength =
      static_cast<DWORD>(buffer->bytes.size());

  if (waveOutPrepareHeader(wave_out_, &buffer->header, sizeof(WAVEHDR)) !=
      MMSYSERR_NOERROR) {
    return false;
  }

  if (waveOutWrite(wave_out_, &buffer->header, sizeof(WAVEHDR)) !=
      MMSYSERR_NOERROR) {
    waveOutUnprepareHeader(wave_out_, &buffer->header, sizeof(WAVEHDR));
    return false;
  }

  buffer->submitted_at_ms = GetTickCount64();
  buffers_.push_back(std::move(buffer));
  return true;
}

void PcmOutputPlugin::CleanCompletedBuffers() {
  if (wave_out_ == nullptr) return;

  auto it = buffers_.begin();
  while (it != buffers_.end()) {
    auto& header = (*it)->header;
    if ((header.dwFlags & WHDR_DONE) == 0) {
      ++it;
      continue;
    }
    waveOutUnprepareHeader(wave_out_, &header, sizeof(WAVEHDR));
    it = buffers_.erase(it);
  }
}

void PcmOutputPlugin::Release() {
  if (wave_out_ == nullptr) return;

  waveOutReset(wave_out_);
  for (auto& buffer : buffers_) {
    waveOutUnprepareHeader(wave_out_, &buffer->header, sizeof(WAVEHDR));
  }
  buffers_.clear();
  waveOutClose(wave_out_);
  wave_out_ = nullptr;
}
