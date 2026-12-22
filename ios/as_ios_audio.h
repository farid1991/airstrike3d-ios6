#ifndef AS_IOS_AUDIO_H
#define AS_IOS_AUDIO_H

#ifdef __cplusplus
extern "C" {
#endif

int  as_ios_audio_init(void);
void as_ios_audio_set_active(int active);
void as_ios_audio_shutdown(void);

#ifdef __cplusplus
}
#endif

#endif
