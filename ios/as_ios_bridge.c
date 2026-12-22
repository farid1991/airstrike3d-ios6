/* SPDX-License-Identifier: GPL-3.0-or-later
 * Air Strike 3D — iOS 6 C Platform Bridge
 * Provides monotonic Mach timer and read/write sandbox path separation.
 */

#include <mach/mach_time.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "aw.h"

static mach_timebase_info_data_t g_tb;
static uint64_t g_t0;
static char g_ios_savedir[512] = ".";

double hb_now(void) {
    uint64_t now;
    if (g_tb.denom == 0) {
        mach_timebase_info(&g_tb);
        g_t0 = mach_absolute_time();
    }
    now = mach_absolute_time() - g_t0;
    return (double)now * ((double)g_tb.numer / (double)g_tb.denom) * 1e-9;
}

void hb_set_savedir(const char *path) {
    if (!path) return;
    strncpy(g_ios_savedir, path, sizeof(g_ios_savedir) - 1);
    g_ios_savedir[sizeof(g_ios_savedir) - 1] = '\0';
}

const char *hb_savedir(void) {
    return g_ios_savedir;
}

void *hb_readfile(const char *path, size_t *size) {
    FILE *f = fopen(path, "rb");
    long n;
    void *d;
    if (!f) return NULL;
    if (fseek(f, 0, SEEK_END) != 0) { fclose(f); return NULL; }
    n = ftell(f);
    if (n <= 0) { fclose(f); return NULL; }
    fseek(f, 0, SEEK_SET);
    d = malloc((size_t)n);
    if (!d || fread(d, 1, (size_t)n, f) != (size_t)n) {
        fclose(f);
        free(d);
        return NULL;
    }
    fclose(f);
    if (size) *size = (size_t)n;
    return d;
}
