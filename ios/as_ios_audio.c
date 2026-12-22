/* SPDX-License-Identifier: GPL-3.0-or-later
 * Air Strike 3D — iOS 6 AudioQueue Driver (22050 Hz Stereo s16, 3x 1024 frames)
 */

#include "as_ios_audio.h"
#include "snd.h"
#include <AudioToolbox/AudioToolbox.h>
#include <string.h>

#define AQ_BUFS   3
#define AQ_FRAMES 1024

static AudioQueueRef g_aq = NULL;
static AudioQueueBufferRef g_bufs[AQ_BUFS];
static int g_active = 0;

static void aq_callback(void *inUserData, AudioQueueRef inAQ, AudioQueueBufferRef inBuffer) {
    s16 *out = (s16 *)inBuffer->mAudioData;
    (void)inUserData;
    if (!g_active) {
        memset(out, 0, AQ_FRAMES * 4);
    } else {
        snd_mix(out, AQ_FRAMES);
    }
    inBuffer->mAudioDataByteSize = AQ_FRAMES * 4;
    AudioQueueEnqueueBuffer(inAQ, inBuffer, 0, NULL);
}

int as_ios_audio_init(void) {
    AudioStreamBasicDescription fmt;
    int i;
    if (g_aq) return 0;

    memset(&fmt, 0, sizeof(fmt));
    fmt.mSampleRate = SND_RATE;
    fmt.mFormatID = kAudioFormatLinearPCM;
    fmt.mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked;
    fmt.mFramesPerPacket = 1;
    fmt.mChannelsPerFrame = 2;
    fmt.mBitsPerChannel = 16;
    fmt.mBytesPerPacket = 4;
    fmt.mBytesPerFrame = 4;

    if (AudioQueueNewOutput(&fmt, aq_callback, NULL, NULL, NULL, 0, &g_aq) != noErr) {
        return -1;
    }

    g_active = 1;
    for (i = 0; i < AQ_BUFS; i++) {
        AudioQueueAllocateBuffer(g_aq, AQ_FRAMES * 4, &g_bufs[i]);
        memset(g_bufs[i]->mAudioData, 0, AQ_FRAMES * 4);
        g_bufs[i]->mAudioDataByteSize = AQ_FRAMES * 4;
        AudioQueueEnqueueBuffer(g_aq, g_bufs[i], 0, NULL);
    }
    AudioQueueStart(g_aq, NULL);
    return 0;
}

void as_ios_audio_set_active(int active) {
    g_active = active;
    if (!g_aq) return;
    if (active) AudioQueueStart(g_aq, NULL);
    else AudioQueuePause(g_aq);
}

void as_ios_audio_shutdown(void) {
    if (!g_aq) return;
    g_active = 0;
    AudioQueueStop(g_aq, true);
    AudioQueueDispose(g_aq, true);
    g_aq = NULL;
}
