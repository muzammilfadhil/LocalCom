#ifndef MUDAUDIO_H
#define MUDAUDIO_H
#include <stdint.h>
#include <stdbool.h>
typedef struct MudAudio MudAudio;
MudAudio *mud_create(uint32_t max_backlog);
void mud_destroy(MudAudio *s);
void mud_configure(MudAudio *s, float mic_l, float mic_r, float out_l, float out_r, bool mute_l, bool mute_r, bool split);
void mud_push(MudAudio *s, const float *left, const float *right, uint32_t count);
void mud_render(MudAudio *s, float *left, float *right, uint32_t count);
float mud_peak(MudAudio *s, int channel);
uint32_t mud_dropped(MudAudio *s);
#endif
