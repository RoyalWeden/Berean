#pragma once
#include <stdint.h>
#include <stddef.h>

typedef struct BereanVoiceSession BereanVoiceSession;
BereanVoiceSession *voice_session_open(const char *path, int mapped);
void voice_session_close(BereanVoiceSession *session);
int voice_session_render(BereanVoiceSession *session,
                         const int64_t *ids, size_t count,
                         const float *style, float speed,
                         const char *destination);
