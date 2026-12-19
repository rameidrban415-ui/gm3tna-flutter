#ifndef RUNNER_PCM_OUTPUT_PLUGIN_H_
#define RUNNER_PCM_OUTPUT_PLUGIN_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <windows.h>
#include <mmsystem.h>

#include <memory>
#include <vector>

class PcmOutputPlugin {
 public:
  explicit PcmOutputPlugin(flutter::BinaryMessenger* messenger);
  ~PcmOutputPlugin();

  PcmOutputPlugin(const PcmOutputPlugin&) = delete;
  PcmOutputPlugin& operator=(const PcmOutputPlugin&) = delete;

 private:
  struct AudioBuffer {
    WAVEHDR header{};
    ULONGLONG submitted_at_ms = 0;
    std::vector<char> bytes;
  };

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  bool Initialize();
  bool Feed(const std::vector<uint8_t>& bytes);
  void CleanCompletedBuffers();
  void Release();

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  HWAVEOUT wave_out_ = nullptr;
  std::vector<std::unique_ptr<AudioBuffer>> buffers_;
};

#endif  // RUNNER_PCM_OUTPUT_PLUGIN_H_
