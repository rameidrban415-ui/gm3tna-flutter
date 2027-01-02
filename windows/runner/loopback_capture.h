#pragma once
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <audioclient.h>
#include <mmdeviceapi.h>
#include <wrl/client.h>
#include <array>
#include <atomic>
#include <cstdint>
#include <deque>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>
#include "playback.h"

class LoopbackCapture {
 public:
  explicit LoopbackCapture(flutter::BinaryMessenger* messenger);
  ~LoopbackCapture();
 private:
  HRESULT Start(bool choose_output);
  std::wstring selected_output_;
  HRESULT Read(flutter::EncodableList& packets);
  void Stop();
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  Microsoft::WRL::ComPtr<IAudioClient> client_;
  Microsoft::WRL::ComPtr<IAudioCaptureClient> capture_;
  WAVEFORMATEX* format_ = nullptr;
  bool floating_ = false;
  unsigned phase_ = 0, count_ = 0;
  double sum_ = 0;
  // مستوى صوت المشاركة (0–2) من الشريط فوك «اكتب رسالة».
  double gain_ = 1.0;
  double gain_now_ = 1.0;  // ينتقل بنعومة نحو gain_ (بلا طقطقة)
  std::unique_ptr<PlaybackEncoder> encoder_;
  std::array<int16_t, 960> frame_{};
  size_t used_ = 0;
  uint16_t sequence_ = 0;
  uint32_t timestamp_ = 0;

  /* ═══ «صوت الحاسبة كامل» (v6.59.60) ═══
   * «بلا مشاركة، فوراً ياخذ الصوت من الحاسبة كامل (الاغاني واليوتيوب)»:
   * التقاط صوت كل البرامج بالحاسبة ما عدا برنامجنا نفسه (process loopback
   * بوضع EXCLUDE) — فصوت الغرفة ما يرجع للناس (بلا صدى)، وبلا ما يسأل عن
   * جهاز. يشتغل بخيط لحاله (MTA) والحزم تنتظر بطابور لحد ما Dart يقراها.
   * يحتاج ويندوز 10 نسخة 2004 أو أحدث. */
  HRESULT StartSystem();
  void SystemLoop();
  std::thread system_thread_;
  std::atomic<bool> system_stop_{false};
  std::atomic<long> system_start_hr_{E_PENDING};
  HANDLE system_ready_ = nullptr;
  std::mutex system_mutex_;
  std::deque<std::vector<uint8_t>> system_packets_;  // محمي بـ system_mutex_
  bool system_failed_ = false;                       // محمي بـ system_mutex_
  std::atomic<double> system_gain_{1.0};
  std::atomic<double> system_level_{0.0};
};
