#define SG_PLAYER_REPORT_FIXTURE
#import "Shared/Player/PlayerState.x"
#import "artwork.h"

extern void harnessAcceptState(SPTPlayerState *snapshot);
static void publish(SPTPlayerState *snapshot) { harnessAcceptState(snapshot); }

void harnessReportState(id source, SPTPlayerState *snapshot) {
    report(source, snapshot, YES);
}
