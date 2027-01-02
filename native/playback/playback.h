#pragma once
#include <cstdint>
#include <vector>
struct OpusEncoder;

class PlaybackEncoder {
 public:
  explicit PlaybackEncoder(int rate, bool music_quality = false, int music_bitrate = 56000);
  ~PlaybackEncoder();
  PlaybackEncoder(const PlaybackEncoder&) = delete;
  PlaybackEncoder& operator=(const PlaybackEncoder&) = delete;
  bool ready() const { return encoder_ != nullptr; }
  std::vector<uint8_t> packet(const int16_t* frame, uint16_t seq, uint32_t clock);
 private:
  OpusEncoder* encoder_;
  int samples_;
};
