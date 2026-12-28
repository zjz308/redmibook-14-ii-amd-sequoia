#pragma once
#include <math.h>
#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>
#include <stdatomic.h>

// The tap is the sole writer. The UI reads the frame count as a publication barrier.
typedef struct {
    uint64_t goal;
    uint32_t channels;
    _Atomic(uint64_t) frames, valid, nonzero;
    _Atomic(double) peak, squares, recent;
    _Atomic(bool) invalid;
    bool probe;
    double previousInput[64], previousVoice[64];
    _Atomic(double) recentVoice, voicePeak;
    _Atomic(uint64_t) clipped;
    double timeSliceSum[28], timeSliceEnergy[28];
    uint64_t timeSliceCount[28];
    double levels[2][28][7];

} Metrics;

static inline void consume(Metrics *m, float *const *channels, uint32_t n, uint32_t count, size_t stride) {
    uint64_t frames = atomic_load(&m->frames);
    if (frames >= m->goal) return;
    if (!channels || n != m->channels || !stride) {
        atomic_store(&m->invalid, true);
        return;
    }
    if (count > m->goal - frames) count = (uint32_t)(m->goal - frames);
    uint64_t good = 0, nz = 0;
    double squareSum = 0, top = 0, voiceTop = 0;
    uint64_t clipped = 0;
    for (uint32_t c = 0; c < n; ++c) {
        for (uint32_t i = 0; i < count; ++i) {
            double x = (double)channels[c][i * stride];
            if (!isfinite(x)) continue;
            if(m->probe && c<2){
                double t=(double)(frames+i)*7.0/(double)m->goal;
                int bin=(int)(t*4);
                if(bin>=0 && bin<28){
                 double *v=m->levels[c][bin];
                 v[0]+=x*x;
                 v[1]+=x*cos(2*M_PI*920*t);
                 v[2]+=x*sin(2*M_PI*920*t);
                 v[3]+=x*cos(2*M_PI*1460*t);
                 v[4]+=x*sin(2*M_PI*1460*t);
                 if (v[5]<fabs(x)) v[5]=fabs(x);
                 v[6]+=1;
                }
            }
            if (fabs(x) >= 0.995) clipped++;
            if (c < 64) {
                double voice = x - m->previousInput[c] + 0.989 * m->previousVoice[c];
                m->previousInput[c] = x;
                m->previousVoice[c] = voice;
                if (fabs(voice) > voiceTop) voiceTop = fabs(voice);
            }
            if (c == 0) {
                unsigned slice = (unsigned)((frames + i) * 28.0 / m->goal);
                if (slice < 28) {
                    m->timeSliceSum[slice] += x;
                    m->timeSliceEnergy[slice] += x*x;
                    m->timeSliceCount[slice]++;
                }
            }
            good++;
            if (x != 0) nz++;
            squareSum += x*x;
            if (fabs(x) > top) top = fabs(x);
        }
    }
    if (atomic_load(&m->peak) < top) atomic_store(&m->peak, top);
    atomic_store(&m->recent, top);
    atomic_store(&m->recentVoice, voiceTop);
    if (atomic_load(&m->voicePeak) < voiceTop) atomic_store(&m->voicePeak, voiceTop);
    atomic_fetch_add(&m->clipped, clipped);
    atomic_store(&m->squares, atomic_load(&m->squares) + squareSum);
    atomic_fetch_add(&m->valid, good);
    atomic_fetch_add(&m->nonzero, nz);
    atomic_store(&m->frames, frames + count);
}

static inline double rms(Metrics *m) {
    uint64_t n = atomic_load(&m->valid);
    return n ? sqrt(atomic_load(&m->squares) / (double)n) : 0.0;
}
