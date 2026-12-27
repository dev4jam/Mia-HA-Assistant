#ifndef MIA_VOICE_H
#define MIA_VOICE_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct MiaVoice MiaVoice;

typedef struct {
  double first;
  double total;
  double audio;
  uint32_t repeats;
} MiaVoiceStats;

/// Called with 24 kHz mono samples. Return false to stop.
typedef bool (*MiaVoiceAudio)(void *_Nullable context, const float *_Nonnull samples, size_t count);

MiaVoice *_Nullable mia_voice_open(const char *_Nonnull directory, bool graphics);
void mia_voice_close(MiaVoice *_Nullable voice);
bool mia_voice_uses_graphics(const MiaVoice *_Nullable voice);
bool mia_voice_speak(MiaVoice *_Nonnull voice, const char *_Nonnull text, const char *_Nonnull language,
                     const char *_Nonnull preset, uint64_t seed, void *_Nullable context,
                     MiaVoiceAudio _Nonnull audio, MiaVoiceStats *_Nullable stats);

#endif
