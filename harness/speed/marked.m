#import <AudioToolbox/AudioToolbox.h>
#import "../harness-wait.h"

static AudioUnit fixture;
static unsigned nextFrame, audibleFrames, pulls, silentFrom;
static enum { Mixed, Silent, Audible } mode;
enum { slice = 256, block = 2 * slice };

static float marker(unsigned frame) { return (1 + frame % 4096) / 8192.f; }
static OSStatus mixerRender(AudioUnit unit, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *time,
                            UInt32 bus, UInt32 count, AudioBufferList *data) {
    if (unit != fixture) return AudioUnitRender(unit, flags, time, bus, count, data);
    HARNESS_CHECK(count <= slice && time->mSampleTime == nextFrame);
    BOOL silent = mode == Silent || (mode == Mixed && nextFrame >= silentFrom);
    for (unsigned b = 0; b < data->mNumberBuffers; ++b)
        for (unsigned i = 0; i < count; ++i) ((float *)data->mBuffers[b].mData)[i] = silent ? -1 : marker(nextFrame + i);
    ++pulls;
    nextFrame += count;
    if (silent) *flags |= kAudioUnitRenderAction_OutputIsSilence;
    else audibleFrames += count;
    return noErr;
}
#define AudioUnitRender mixerRender
#import "PlayerSpeedPitch.m"
#undef AudioUnitRender

static OSStatus straight(UInt32 frames, AudioBufferList *data, SGPlayerPull pull, void *context) {
    return pull(context, frames, data, NULL);
}
static OSStatus drained(UInt32 frames, AudioBufferList *data, SGPlayerPull pull, void *context) {
    HARNESS_CHECK(data->mNumberBuffers == 2);
    struct { AudioBufferList list; AudioBuffer second; } lanes = {{2, {data->mBuffers[0]}}, data->mBuffers[1]};
    return pull(context, frames, &lanes.list, NULL);
}
static BOOL effectTail(float *left, float *right, UInt32 frames, double rate) {
    for (unsigned i = 0; i < frames; ++i) left[i] = right[i] = 0.25f;
    return YES;
}
static float left[block], right[block];
static BOOL deliver(void) {
    struct { AudioBufferList list; AudioBuffer second; } data =
        {{2, {{1, sizeof left, left}}}, {1, sizeof right, right}};
    AudioTimeStamp stamp = {0};
    AudioUnitRenderActionFlags flags = kAudioUnitRenderAction_PreRender;
    Output *output = music();
    rendered(output, &flags, &stamp, 0, block, &data.list);
    flags = kAudioUnitRenderAction_OutputIsSilence;
    HARNESS_CHECK(feed(output, &flags, &stamp, 0, block, &data.list) == noErr);
    flags |= kAudioUnitRenderAction_PostRender;
    rendered(output, &flags, &stamp, 0, block, &data.list);
    return (flags & kAudioUnitRenderAction_OutputIsSilence) != 0;
}
static void checkStraight(void) {
    unsigned from = nextFrame;
    silentFrom = from + slice;
    mode = Mixed;
    HARNESS_CHECK(!deliver());
    for (unsigned i = 0; i < block; ++i) {
        float expected = i < slice ? marker(from + i) : 0;
        HARNESS_CHECK(left[i] == expected && right[i] == expected);
    }
    mode = Silent;
    HARNESS_CHECK(deliver());
    for (unsigned i = 0; i < block; ++i) HARNESS_CHECK(!left[i] && !right[i]);
}

void HarnessMarked(void) {
    if (!SGPlayerSpeedAllowed()) {
        Output *o = music();
        HARNESS_FAIL(@"unavailable marked source: %@, taken %d, verified %d", describe(o), o && atomic_load(&o->taken), o && verifiedFormat(o));
    }
    fixture = atomic_load(&music()->source);
    SGPlayerSetStage(straight);
    checkStraight();
    mode = Audible;
    SPTPlayerState *state = SGPlayerState();
    [state setValue:@(audibleFrames / 44100.) forKey:@"positionAsOfTimestamp"];
    for (NSNumber *speed in @[@1.5, @1]) {
        HARNESS_CHECK(SGTrySetPlayerSpeed(speed.floatValue));
        unsigned before = nextFrame;
        for (int i = 0; i < 48; ++i) HARNESS_CHECK(!deliver());
        HARNESS_CHECK(nextFrame > before);
        // The played clock truncates each slice to whole microseconds.
        double content = audibleFrames / 44100.;
        HARNESS_CHECK(fabs(playedSeconds() - content) <= pulls * 1e-6);
        HARNESS_CHECK(fabs(state.position - content) <= pulls * 1e-6);
    }
    HarnessWhen(@"neutral pitch grace ended", ^BOOL { return !sg_dspUnit; }, ^{
        SGPlayerSetStage(drained);
        checkStraight();
        SGPlayerSetOutputProcessing(effectTail, NULL);
        HARNESS_CHECK(!deliver() && left[0] == 0.25f && right[block-1] == 0.25f);
        mode = Audible;
        for (int timed = 0; timed <= 1; ++timed) {
            uint64_t token = 0;
            if (timed) token = SGPlayerArmDJMute(5);
            else SGPlayerSetHoldMuted(YES);
            HARNESS_CHECK(deliver());
            for (unsigned i = 0; i < block; ++i) HARNESS_CHECK(!left[i] && !right[i]);
            if (timed) SGPlayerEndDJMute(token);
            else SGPlayerSetHoldMuted(NO);
        }
        SGPlayerSetGain(0);
        deliver();
        HARNESS_CHECK(left[0] > left[block-1] && left[block-1] > 0);
        for (int i = 0; i <= ceil(rateOf(&music()->hardware) / block); ++i) deliver();
        for (unsigned i = 0; i < block; ++i) HARNESS_CHECK(!left[i] && !right[i]);
        puts("PASS marked slices, content clock across speed changes, effects tail and final mutes");
        exit(0);
    });
}
