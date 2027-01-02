#include "playback.h"
#include <opus.h>
PlaybackEncoder::PlaybackEncoder(int rate, bool music_quality, int music_bitrate) : samples_(rate / 50) {
  int error = OPUS_OK;
  encoder_ = opus_encoder_create(rate, 1, OPUS_APPLICATION_AUDIO, &error);
  if (encoder_) {
    opus_encoder_ctl(encoder_, OPUS_SET_BITRATE(music_quality ? music_bitrate : 40000));
    if (music_quality) {
      opus_encoder_ctl(encoder_, OPUS_SET_SIGNAL(OPUS_SIGNAL_MUSIC));
    }
    opus_encoder_ctl(encoder_, OPUS_SET_VBR(1));
    opus_encoder_ctl(encoder_, OPUS_SET_VBR_CONSTRAINT(1));
    opus_encoder_ctl(encoder_, OPUS_SET_INBAND_FEC(1));
    opus_encoder_ctl(encoder_, OPUS_SET_PACKET_LOSS_PERC(8));
    opus_encoder_ctl(encoder_, OPUS_SET_DTX(0));
    opus_encoder_ctl(encoder_, OPUS_SET_COMPLEXITY(8));
  }
}
PlaybackEncoder::~PlaybackEncoder() { if (encoder_) opus_encoder_destroy(encoder_); }
std::vector<uint8_t> PlaybackEncoder::packet(const int16_t* frame, uint16_t seq, uint32_t clock) {
  unsigned char payload[1275];
  int size = opus_encode(encoder_, frame, samples_, payload, sizeof(payload));
  if (size <= 0) return {};
  // The SFU recognises a 640-byte message as legacy PCM.
  bool pad = size + 16 == 640;
  std::vector<uint8_t> out = {'R','O','P','1',static_cast<uint8_t>(pad ? 0xa0 : 0x80),111,
      static_cast<uint8_t>(seq >> 8),static_cast<uint8_t>(seq),
      static_cast<uint8_t>(clock >> 24),static_cast<uint8_t>(clock >> 16),
      static_cast<uint8_t>(clock >> 8),static_cast<uint8_t>(clock),0,0,0,1};
  out.insert(out.end(), payload, payload + size);
  if (pad) out.push_back(1);
  return out;
}
