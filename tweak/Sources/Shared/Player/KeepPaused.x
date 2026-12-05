// Next and previous keep a paused song paused, as the Music app does, while SGKeyKeepPausedOnSkip is on. Spotify's
// core starts the song it skips to, and a pause sent while that song still loads leaves the core playing and loading
// at once, with the play button dead. So the mod's gain drops to silence at once before the skip, the pause waits
// for the player to report the new place playing and loaded, a seek takes it back to 0, and the gain comes back
// once the player reports it paused (or after 5 s, if it never does). A skip to a chosen song (a queue or History
// pick, track set) still plays it, and ends a hold already running. While it holds, every reader of the state but this file sees it paused and not
// loading, so the play button does not turn to pause and back.
#import "Core/SGCore.h"
#import "Headers/SPTPlayer.h"
#import "PlayerSettings.h"
#import "PlayerState.h"
#import "SpeedPitch.h"
#import <os/lock.h>
#import <stdatomic.h>

// Main thread. 0 none, 1 waiting for the new place to play, 2 paused, waiting for the report.
static int sg_phase;
static id sg_fromPlayback;
static double sg_fromPosition;
static __weak id<SPTPlayer> sg_player;
static atomic_bool sg_holding;      // any thread
static atomic_uint sg_request;      // any thread: the latest such skip, counted before its gain drops
// A skip starting and a hold ending change sg_request, sg_holding and the gain together, under this lock.
static os_unfair_lock sg_lock = OS_UNFAIR_LOCK_INIT;
static _Thread_local BOOL sg_raw;   // this file reads the state as it is

BOOL SGKeepPausedHolding(void) {
    return sg_phase != 0;
}

// Spotify gives every entry of the queue its own playbackId, so the same song twice in a row still counts as a move.
static id playbackOf(SPTPlayerState *state) {
    SEL playback = NSSelectorFromString(@"playbackId");
    id entry = [state respondsToSelector:playback] ? [state valueForKey:@"playbackId"] : nil;
    return entry ?: SGURIString(state.track.URI);
}

static void finish(unsigned skip, BOOL reported) {
    if (!sg_phase) return;
    os_unfair_lock_lock(&sg_lock);
    BOOL current = atomic_load(&sg_request) == skip;
    if (current) {
        atomic_store(&sg_holding, false);
        SGPlayerSetGain(1);
    }
    os_unfair_lock_unlock(&sg_lock);
    if (!current) return;
    if (!reported) SGLog(@"keep paused: no paused report in 5 s (phase %d), the sound is back", sg_phase);
    sg_phase = 0;
}

@interface SGKeepPausedObserver : NSObject <SGPlayerStateObserver>
@end
@implementation SGKeepPausedObserver
- (void)playerStateDidChange:(SPTPlayerState *)state {}
- (void)playerStateDidReport:(SPTPlayerState *)state {
    sg_raw = YES;
    BOOL paused = state.isPaused, loading = state.isLoading;
    sg_raw = NO;
    if (sg_phase == 2 && paused) {
        finish(atomic_load(&sg_request), YES);
    } else if (sg_phase == 1 && !paused && !loading) {
        // The new song, or Previous's jump back to the start of this one.
        id playback = playbackOf(state);
        BOOL moved = (playback != sg_fromPlayback && ![playback isEqual:sg_fromPlayback])
            || (sg_fromPosition > 1 && state.position < 1);
        if (!moved) return;
        sg_phase = 2;
        id<SPTPlayer> player = sg_player;
        [player pause:nil];
        [player seekTo:0];
    }
}
@end

static id keepPaused(id<SPTPlayer> player, id track, id (^skip)(void)) {
    if (track) {
        // A chosen song plays: the hold before it lets go, at full sound before that song starts.
        os_unfair_lock_lock(&sg_lock);
        BOOL held = atomic_exchange(&sg_holding, false);
        if (held) {
            atomic_fetch_add(&sg_request, 1);
            SGPlayerSetGainNow(1);
        }
        os_unfair_lock_unlock(&sg_lock);
        if (held) dispatch_async(dispatch_get_main_queue(), ^{ sg_phase = 0; });
    }
    SPTPlayerState *state = player.state;
    if (track || !state.isPaused || !SGFlag(SGKeyKeepPausedOnSkip, NO)) return skip();
    NSString *from = SGURIString(state.track.URI);
    id fromPlayback = playbackOf(state);
    double position = state.position;
    os_unfair_lock_lock(&sg_lock);
    unsigned mine = atomic_fetch_add(&sg_request, 1) + 1;
    SGPlayerSetGainNow(0);
    atomic_store(&sg_holding, true);
    os_unfair_lock_unlock(&sg_lock);
    SGLog(@"keep paused: skip from %@ held paused", from);
    dispatch_async(dispatch_get_main_queue(), ^{
        if (atomic_load(&sg_request) != mine) return;   // a later skip or a chosen song came first
        sg_phase = 1;
        sg_fromPlayback = fromPlayback;
        sg_fromPosition = position;
        sg_player = player;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ finish(mine, NO); });
    });
    return skip();
}

%hook SPTPlayerState
- (BOOL)isPaused {
    return %orig || (atomic_load(&sg_holding) && !sg_raw);
}
- (BOOL)isLoading {
    return %orig && !(atomic_load(&sg_holding) && !sg_raw);
}
%end

%hook SPTEsperantoPlayer
- (id)skipToNextTrackWithOptions:(id)options track:(id)track loggingParams:(id)params {
    return keepPaused((id<SPTPlayer>)self, track, ^id { return %orig; });
}
- (id)skipToPreviousTrackWithOptions:(id)options track:(id)track loggingParams:(id)params {
    return keepPaused((id<SPTPlayer>)self, track, ^id { return %orig; });
}
%end

%ctor {
    %init;
    dispatch_async(dispatch_get_main_queue(), ^{
        static SGKeepPausedObserver *observer;
        observer = [SGKeepPausedObserver new];
        SGAddPlayerStateObserver(observer);
    });
}
