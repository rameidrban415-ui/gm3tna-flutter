#include <jni.h>
#include <memory>
#include "playback.h"
extern "C" JNIEXPORT jlong JNICALL
Java_com_rooh_rooh_1voice_ShareOpusEncoder_create(JNIEnv*, jobject) {
  std::unique_ptr<PlaybackEncoder> e(new PlaybackEncoder(48000));
  return e->ready() ? reinterpret_cast<jlong>(e.release()) : 0;
}
extern "C" JNIEXPORT jbyteArray JNICALL
Java_com_rooh_rooh_1voice_ShareOpusEncoder_encode(JNIEnv* env, jobject, jlong handle,
                                                  jshortArray input, jint seq, jlong clock) {
  jshort pcm[960];
  env->GetShortArrayRegion(input, 0, 960, pcm);
  if (env->ExceptionCheck()) return nullptr;
  auto packet = reinterpret_cast<PlaybackEncoder*>(handle)->packet(pcm, static_cast<uint16_t>(seq), static_cast<uint32_t>(clock));
  if (packet.empty()) return nullptr;
  jsize n = static_cast<jsize>(packet.size());
  jbyteArray out = env->NewByteArray(n);
  if (out) env->SetByteArrayRegion(out, 0, n, reinterpret_cast<const jbyte*>(packet.data()));
  return out;
}
extern "C" JNIEXPORT void JNICALL
Java_com_rooh_rooh_1voice_ShareOpusEncoder_destroy(JNIEnv*, jobject, jlong handle) {
  delete reinterpret_cast<PlaybackEncoder*>(handle);
}
