// Runs the app on the simulator at another date (PD-07): the simulator always follows the Mac's
// clock, and this shifts only the app's. Time then passes at its normal speed, so a Tokyo
// midnight can be crossed for real. A test tool: never part of the app.
//
//   xcrun --sdk iphonesimulator clang -arch arm64 -mios-simulator-version-min=26.0 -dynamiclib \
//     -o /tmp/fake-clock.dylib scripts/fake-clock.c
//
// Launch the app with DYLD_INSERT_LIBRARIES=<that file> and KAKEIBO_FAKE_NOW=<Unix seconds>
// (`PaydayVerificationTests` does; with simctl, prefix both names with SIMCTL_CHILD_).
#include <stdlib.h>
#include <sys/time.h>
#include <time.h>

static time_t offset;

__attribute__((constructor)) static void start(void) {
    const char *now = getenv("KAKEIBO_FAKE_NOW");
    if (now) offset = (time_t)atoll(now) - time(NULL);
}

static int fake_gettimeofday(struct timeval *tv, void *tz) {
    int result = gettimeofday(tv, tz);
    if (result == 0 && tv) tv->tv_sec += offset;
    return result;
}

static int fake_clock_gettime(clockid_t clock, struct timespec *ts) {
    int result = clock_gettime(clock, ts);
    if (result == 0 && clock == CLOCK_REALTIME) ts->tv_sec += offset;
    return result;
}

static time_t fake_time(time_t *out) {
    time_t now = time(NULL) + offset;
    if (out) *out = now;
    return now;
}

#define INTERPOSE(new, old) \
    __attribute__((used, section("__DATA,__interpose"))) static const void *old##_pair[] = {(void *)new, (void *)old}
INTERPOSE(fake_gettimeofday, gettimeofday);
INTERPOSE(fake_clock_gettime, clock_gettime);
INTERPOSE(fake_time, time);
