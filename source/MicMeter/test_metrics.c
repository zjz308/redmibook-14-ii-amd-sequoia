#include "Metrics.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    Metrics a = {.goal = 3, .channels = 2};
    float left[] = {0.5f, -0.5f, 0, 1};
    float right[] = {0.25f, -0.25f, 0, 1};
    float *separate[] = {left, right};
    consume(&a,separate,2,4,1);
    assert(a.frames == 3 && a.peak == 0.5 && a.nonzero == 4 && a.valid == 6);
    assert(fabs(rms(&a) - sqrt(0.625/6)) < 1e-12);
    Metrics b = {.goal = 3, .channels = 2};
    float stereo[] = {0.5f, 0.25f, -0.5f, -0.25f, 0.f, 0.f, 1.f, 1.f};
    float *joined[] = {stereo,stereo+1};
    consume(&b, joined, 2, 4, 2);
    assert(a.peak == b.peak && rms(&a) == rms(&b) && a.frames == b.frames && a.nonzero == b.nonzero && a.valid == b.valid);
    Metrics c = {.goal = 44100 * 7, .channels = 2};
    float blank[1024] = {};
    float *silence[] = {blank, blank};
    for(int i=0; i<350; i++) consume(&c, silence, 2, 1024, 1);
    assert(c.frames == 308700 && c.valid == 617400 && c.nonzero == 0 && c.peak == 0.0 && rms(&c) == 0.0);
    Metrics d = {.goal = 48000 * 7, .channels = 1};
    for(int i=0; i<1024; i++) blank[i]=i%2?0.0625f:-0.0625f;
    for(int i=0; i<350; i++) consume(&d,silence,1,1024,1);
    assert(d.frames == 336000 && d.valid == 336000 && d.nonzero == 336000 && d.peak == 0.0625 && rms(&d) == 0.0625);
    Metrics e = {.goal = 4, .channels = 1};
    float x[] = {NAN,0,INFINITY,0.125};
    float *nonfinite[] = {x};
    consume(&e,nonfinite,1,4,1);
    assert(e.frames==4 && e.valid==2 && e.nonzero==1 && e.peak==0.125);
    puts("All synthetic tests passed.");
}
