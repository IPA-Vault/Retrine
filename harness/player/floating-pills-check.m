// Scenario 5 regression: real PlayerTitle.x + PlayerLyricLine.x + VideoSwitch.x + FireControl.m through Logos.
// Covers:
// - Video switch enabled (!SGVideoSwitchHidden()): repeated layout leaves exactly 1 title-row button beside Add
//   (and beside ... when Star is off) carrying Spotify's localized accessibilityLabel.
// - Icon is speaker.wave.2 ONLY for a visible, attached SPTVideoSurfaceImpl with
//   identifier == @"SPTNowPlayingContentCellVideoSurface", else play.rectangle.
// - One tap fires current switch control once via SGRFireControl.
// - Reuse (identifier changes to Full Episode), detachment, losing title slot, landscape, or iPad two-column:
//   old action fires NOTHING and still-available native pill regains prior visibility/interaction/accessibility.
// - SGVideoSwitchHidden() == YES: switch pill suppressed in Redesigned portrait, NO title icon mounts;
//   in Native look VideoSwitch.x detaches it only when SGVideoSwitchHidden() == YES.
// - Non-target pills (Full Episode, Lyrics switch, Speaker chip, Audiobook, PiP, Skip Ad) are NEVER suppressed.
// - With lyric line OFF or ON (no synced lyrics), cover fills strip (SGRPlayerEmptyStripIn(host)) ONLY while
//   nothing else paints in FloatingElementsUnit.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Shared/Fonts/Fonts.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Player/PlayerSettings.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/LyricsTranslation/LyricsTranslation.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/Player/Player.h"
#import "Redesigned/Player/PlayerLyricLine.h"
#import "Redesigned/Lyrics/AutoTranslation.h"
#import "Redesigned/Lyrics/LyricsText.h"
#import "Settings/SGModPage.h"
#import "../harness-fail.h"

@implementation SPTPlayerTrack @end
@implementation SPTPlayerState @end

static BOOL sg_redesigned = YES;
static BOOL sg_starAdd = YES;
static BOOL sg_pageOpen = NO;
static __weak UIView *sg_overlayFadedView;
static BOOL sg_twoColumns = NO;
static BOOL sg_hideVideoSwitch = NO;
static BOOL sg_menuAvailable = YES;
static __weak UIView *sg_emptyStripHost;
static __weak UIView *sg_showingCover;
static __weak UIView *sg_reservedTilt;
static CGFloat sg_reservedSide;
static UIControl *(^sg_chaptersLiveBlock)(void);
static BOOL (^sg_chaptersFireBlock)(void);
static int checked, failed;

static BOOL harnessLyricLineEnv(void) {
    const char *v = getenv("HARNESS_LYRIC_LINE");
    return v && strcmp(v, "1") == 0;
}

BOOL SGRedesignedUI(void) { return sg_redesigned; }
BOOL SGNativeUI(void) { return !sg_redesigned; }
BOOL SGRStarAddOn(void) { return sg_starAdd; }
SGAppFont SGAppFontDrawn(void) { return SGAppFontSystem; }
BOOL SGEnabled(NSString *key) { return NO; }
BOOL SGFlag(NSString *key, BOOL fallback) {
    if ([key isEqualToString:SGKeyHideVideoSwitch]) return sg_hideVideoSwitch;
    return fallback;
}
NSInteger SGInt(NSString *key, NSInteger fallback) { return fallback; }
BOOL SGHidden(NSString *key) {
    if ([key isEqualToString:SGRKeyPlayerLyricLine]) return harnessLyricLineEnv();
    return NO;
}
void SGAddPlayerStateObserver(id observer) {}
NSString *SGLyricsGeminiLanguage(void) { return @"en"; }
NSNotificationName const SGLyricsOffsetsDidChangeNotification = @"fp.offsets";
NSNotificationName const SGLyricsTranslationSavedNotification = @"fp.trSaved";
NSNotificationName const SGLyricsTranslationsDidChangeNotification = @"fp.trsChanged";
NSNotificationName const SGRLyricsTextDidChangeNotification = @"fp.textChanged";
NSNotificationName const SGRQueueSheetPlacedNotification = @"fp.queuePlaced";
NSNotificationName const SGRTranslationNotification = @"fp.translation";
UIFontWeight SGRLyricsTextFontWeight(NSInteger weight) { return UIFontWeightSemibold; }
SGRLyricsTextLook SGRLyricsTextLookOf(SGRLyricsText text) { return (SGRLyricsTextLook){100, 1, 100}; }
void SGRPlayerMotionLineMoved(void) {}
void SGRPlayerOpenPreviewLyrics(UIView *preview) {}
SGModRow *SGHideRow(NSString *title, NSString *subtitle, NSString *key) { return nil; }
void SGPresentDark(UIViewController *controller) {}
UIColor *SGRAccentColor(void) { return nil; }
SPTPlayerState *SGPlayerState(void) { return nil; }
NSString *SGURIString(id uri) { return [uri isKindOfClass:NSString.class] ? uri : nil; }
BOOL SGRPlayerPageOpen(void) { return sg_pageOpen; }
BOOL SGRPlayerOverlayFaded(UIView *view) { return sg_overlayFadedView && view == sg_overlayFadedView; }
BOOL SGRPlayerTwoColumns(void) { return sg_twoColumns; }
BOOL SGRPlayerMotionShowing(void) { return NO; }
void SGRBackdropInkObserve(UIView *view, void (^changed)(void)) {}
UIColor *SGRInkFor(UIView *view, CGFloat alpha, CGFloat lightAlpha, BOOL *plusL) {
    if (plusL) *plusL = NO;
    return [UIColor colorWithWhite:1 alpha:alpha];
}
UIColor *SGRInkPlainColor(UIView *view, CGFloat floorAlpha, CGFloat add) { return [UIColor colorWithWhite:1 alpha:floorAlpha]; }
NSString *SGLyricsTranslatedTitle(NSString *trackID, NSString *title, NSString *artist, NSString **artistOut) { return nil; }
NSString *SGLyricsSimplifiedTitle(NSString *title) { return title; }
NSNotificationName const SGTranslatedTitleDidChangeNotification = @"fp.translated";
NSNotificationName const SGTitleTranslationSettingsDidChangeNotification = @"fp.settings";
NSNotificationName const SGSimplifyTitlesDidChangeNotification = @"fp.simplify";
NSNotificationName const SGKaraokeLinesKeptNotification = @"fp.karaokeKept";
NSNotificationName const SGLyricsTranslationSettingsDidChangeNotification = @"fp.trSettings";
NSNotificationName const SGLyricsTranslationDidChangeNotification = @"fp.trChanged";
NSNotificationName const SGPlayerSpeedDidChangeNotification = @"fp.speed";

UIView *SGRFindByIdentifier(UIView *root, NSString *identifier, const void *cacheKey) {
    if ([root.accessibilityIdentifier isEqualToString:identifier]) return root;
    for (UIView *child in root.subviews) {
        UIView *found = SGRFindByIdentifier(child, identifier, cacheKey);
        if (found) return found;
    }
    return nil;
}
void SGRPlayerHoldMargin(UIView *view, CGFloat inset) {}
void SGRPlayerEmptyStripIn(UIView *host) { sg_emptyStripHost = host; }
UIView *SGRPlayerShowingCover(void) { return sg_showingCover; }
UIView *SGRPlayerCoverList(void) { return nil; }
CGRect SGRPlayerNormalCover(UIView *host, UIView *tilt, CGFloat maxSide) {
    return host && tilt && [tilt isDescendantOfView:host] ? CGRectMake(24, 95, maxSide, maxSide) : CGRectNull;
}
void SGRPlayerReserveCover(UIView *tilt, CGFloat reserve) {
    sg_reservedTilt = tilt;
    sg_reservedSide = reserve;
}
void SGRPlayerToggleLyrics(void) {}
void SGRPlayerLyricsChanged(void) {}
BOOL SGRPlayerMenuAvailableIn(UIWindow *window) { return sg_menuAvailable && window != nil; }
void SGRPlayerMenuSetChaptersProvider(UIControl *(^live)(void), BOOL (^fire)(void)) {
    sg_chaptersLiveBlock = [live copy];
    sg_chaptersFireBlock = [fire copy];
}
NSString *SGKaraokePlayingTrack(void) { return @"spotify:track:fp"; }
NSArray<SGKaraokeLine *> *SGKaraokeLinesForTrack(NSString *trackID) { return nil; }
NSInteger SGKaraokePositionMs(void) { return 0; }
NSInteger SGKaraokeDelayMs(void) { return 0; }
double SGPlayerSpeed(void) { return 1.0; }
void SGLyricsLoadTranslation(NSString *track, NSString *language, NSArray<SGKaraokeLine *> *lines,
                             BOOL (^current)(void), void (^done)(void)) {}
BOOL SGRAutoTranslationShowsLine(NSString *trackID, NSArray<SGKaraokeLine *> *lines) { return NO; }
NSString *SGRLyricsDisplayText(SGKaraokeLine *line) { return @""; }
CGFloat SGRLyricsTranslationSizeFactor(void) { return 0.7; }
UIFontWeight SGRLyricsTranslationWeight(void) { return UIFontWeightMedium; }
CGFloat SGRLyricsTranslationBrightness(void) { return 0.8; }
void SGRequireClasses(NSArray<NSString *> *names) {}

@interface _TtC35CreativeWorkCommons_CoverArtTiltKit16CoverArtTiltView : UIView @end
@implementation _TtC35CreativeWorkCommons_CoverArtTiltKit16CoverArtTiltView @end

@interface _TtC22Lyrics_NPVContainerKit19LyricsContainerView : UIView @end
@implementation _TtC22Lyrics_NPVContainerKit19LyricsContainerView @end

@interface _TtC19NowPlaying_ViewImpl24NowPlayingViewController : UIViewController @end
@implementation _TtC19NowPlaying_ViewImpl24NowPlayingViewController @end

@interface _TtC20NowPlaying_ModesImpl20FloatingElementsUnit : UIViewController @end
@implementation _TtC20NowPlaying_ModesImpl20FloatingElementsUnit @end

@interface _TtC20NowPlaying_ModesImpl23InformationElementsUnit : UIViewController @end
@implementation _TtC20NowPlaying_ModesImpl23InformationElementsUnit @end

@interface SPTVideoSurfaceImpl : UIView
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, getter=isAttached) BOOL attached;
@end
@implementation SPTVideoSurfaceImpl @end

@interface FPControl : UIControl
@property (nonatomic) NSUInteger fires;
@end
@implementation FPControl
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = [UIColor colorWithWhite:0.2 alpha:0.9];
    [self addTarget:self action:@selector(onFire) forControlEvents:UIControlEventTouchUpInside];
    return self;
}
- (void)onFire { self.fires++; }
@end

static void check(BOOL ok, NSString *what) {
    checked++;
    if (!ok) failed++;
    printf("%s %s\n", ok ? "PASS" : "FAIL", what.UTF8String);
    fflush(stdout);
}

static NSArray<UIButton *> *titleVideoButtonsIn(UIView *row) {
    NSMutableArray<UIButton *> *found = [NSMutableArray array];
    for (UIView *v in row.subviews) {
        if ([v isKindOfClass:UIButton.class] && [v.accessibilityIdentifier isEqualToString:SGRTitleVideoSwitchIdentifier]) {
            [found addObject:(UIButton *)v];
        }
    }
    return found;
}

static BOOL isSuppressedByMask(UIView *v) {
    return v.layer.mask != nil && CGRectIsEmpty(v.layer.mask.bounds) && !v.userInteractionEnabled && v.accessibilityElementsHidden;
}

static BOOL isRestoredFromMask(UIView *v) {
    return v.layer.mask == nil && v.userInteractionEnabled && !v.accessibilityElementsHidden;
}

static void runChecks(void) {
    BOOL wantLyricLine = harnessLyricLineEnv();
    check(SGRPlayerLyricLineOn() == wantLyricLine,
          [NSString stringWithFormat:@"runtime SGRPlayerLyricLineOn()=%d matches HARNESS_LYRIC_LINE=%d", SGRPlayerLyricLineOn(), wantLyricLine]);

    UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 393, 852)];
    window.rootViewController = [UIViewController new];
    window.traitOverrides.userInterfaceIdiom = UIUserInterfaceIdiomPhone;
    window.hidden = NO;

    _TtC19NowPlaying_ViewImpl24NowPlayingViewController *npv = [_TtC19NowPlaying_ViewImpl24NowPlayingViewController new];
    npv.view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 393, 852)];
    npv.view.traitOverrides.userInterfaceIdiom = UIUserInterfaceIdiomPhone;
    [window addSubview:npv.view];

    UIView *stack = [[UIView alloc] initWithFrame:CGRectMake(0, 480, 393, 300)];
    stack.accessibilityIdentifier = @"npv.bottomStackView";
    [npv.view addSubview:stack];

    _TtC20NowPlaying_ModesImpl20FloatingElementsUnit *floating = [_TtC20NowPlaying_ModesImpl20FloatingElementsUnit new];
    floating.view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 393, 36)];
    [stack addSubview:floating.view];

    // Enclosing ancestor above InformationElementsUnit to test full-chain ancestor visibility (HR B-03).
    UIView *infoWrapper = [[UIView alloc] initWithFrame:CGRectMake(0, 40, 393, 64)];
    [stack addSubview:infoWrapper];

    _TtC20NowPlaying_ModesImpl23InformationElementsUnit *info = [_TtC20NowPlaying_ModesImpl23InformationElementsUnit new];
    info.view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 393, 64)];
    [infoWrapper addSubview:info.view];

    UIStackView *row = [[UIStackView alloc] initWithFrame:CGRectMake(32, 8, 329, 48)];
    row.spacing = 12;
    UIView *element = [UIView new];
    [element setContentHuggingPriority:UILayoutPriorityDefaultLow - 1 forAxis:UILayoutConstraintAxisHorizontal];
    [element setContentCompressionResistancePriority:UILayoutPriorityDefaultLow - 1 forAxis:UILayoutConstraintAxisHorizontal];
    UIView *addSlot = [UIView new];
    [addSlot.widthAnchor constraintEqualToConstant:48].active = YES;
    UIView *addBtn = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 48, 48)];
    addBtn.accessibilityIdentifier = @"Components.UI.AddToButton";
    [addSlot addSubview:addBtn];
    [row addArrangedSubview:element];
    [row addArrangedSubview:addSlot];

    UIView *container = [UIView new];
    container.translatesAutoresizingMaskIntoConstraints = NO;
    [element addSubview:container];
    UILabel *title = [UILabel new];
    title.accessibilityIdentifier = @"now-playing-title-label";
    title.text = @"Video Track Title";
    title.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *artist = [UILabel new];
    artist.accessibilityIdentifier = @"now-playing-subtitle-label";
    artist.text = @"Artist";
    artist.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:title];
    [container addSubview:artist];
    [NSLayoutConstraint activateConstraints:@[
        [container.leadingAnchor constraintEqualToAnchor:element.leadingAnchor],
        [container.trailingAnchor constraintEqualToAnchor:element.trailingAnchor],
        [container.topAnchor constraintEqualToAnchor:element.topAnchor],
        [container.bottomAnchor constraintEqualToAnchor:element.bottomAnchor],
        [title.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        [title.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],
        [title.topAnchor constraintEqualToAnchor:container.topAnchor],
        [title.heightAnchor constraintEqualToConstant:28],
        [artist.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        [artist.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],
        [artist.topAnchor constraintEqualToAnchor:title.bottomAnchor],
        [artist.heightAnchor constraintEqualToConstant:20],
    ]];
    [info.view addSubview:row];
    [row layoutIfNeeded];

    UIButton *more = [UIButton buttonWithType:UIButtonTypeSystem];
    more.frame = CGRectMake(CGRectGetMaxX(row.bounds) - 48, 0, 48, 48);
    [row addSubview:more];

    SGRShownTitleWatch(info.view);

    // 1. Video switch enabled (!SGVideoSwitchHidden()): suppressed in FloatingElementsUnit, 1 title button beside Add.
    FPControl *switchCtrl = [[FPControl alloc] initWithFrame:CGRectMake(24, 2, 132, 32)];
    switchCtrl.accessibilityIdentifier = SGVideoSwitchIdentifier;
    switchCtrl.accessibilityLabel = @"비디오로 전환";
    [floating.view addSubview:switchCtrl];

    [npv viewDidLayoutSubviews];
    [floating viewDidLayoutSubviews];
    // Repeated layout passes must keep exactly 1 title button.
    [floating viewDidLayoutSubviews];
    [npv viewDidLayoutSubviews];

    NSArray<UIButton *> *buttons = titleVideoButtonsIn(row);
    check(buttons.count == 1, [NSString stringWithFormat:@"repeated layout leaves exactly 1 title video button (got %lu)", (unsigned long)buttons.count]);
    UIButton *videoBtn = buttons.firstObject;
    check(switchCtrl.superview == floating.view && switchCtrl.alpha == 1 && isSuppressedByMask(switchCtrl),
          @"native switch pill stays attached, keeps authentic alpha=1, and is suppressed via empty 0x0 mask");
    check([videoBtn.accessibilityLabel isEqualToString:@"비디오로 전환"],
          [NSString stringWithFormat:@"title button carries Spotify localized label (got %@)", videoBtn.accessibilityLabel]);
    check(fabs(CGRectGetMaxX(videoBtn.frame) - CGRectGetMinX(addSlot.frame)) <= 0.5,
          [NSString stringWithFormat:@"Star ON: video button (%.1f-%.1f) sits directly left of Add (%.1f)", CGRectGetMinX(videoBtn.frame), CGRectGetMaxX(videoBtn.frame), CGRectGetMinX(addSlot.frame)]);
    check([[videoBtn valueForKey:@"symbolName"] isEqualToString:@"play.rectangle"],
          [NSString stringWithFormat:@"no video surface -> play.rectangle (got %@)", [videoBtn valueForKey:@"symbolName"]]);
    check(sg_emptyStripHost == npv.view, @"nothing else paints in FloatingElementsUnit -> cover fills strip");

    // Star OFF: addSlot alpha=0 holds more at trailing edge (PlayerMenu.m puts more at addSlot.frame after title layout).
    sg_starAdd = NO;
    addSlot.alpha = 0;
    SGRShownTitleRestyle();
    more.frame = addSlot.frame;
    SGRShownTitleRestyle();
    [floating viewDidLayoutSubviews];
    videoBtn = titleVideoButtonsIn(row).firstObject;
    check(videoBtn && fabs(CGRectGetMaxX(videoBtn.frame) - CGRectGetMinX(more.frame)) <= 0.5,
          [NSString stringWithFormat:@"Star OFF: video button (%.1f-%.1f) sits directly left of ... (%.1f)", CGRectGetMinX(videoBtn.frame), CGRectGetMaxX(videoBtn.frame), CGRectGetMinX(more.frame)]);
    sg_starAdd = YES;
    addSlot.alpha = 1;
    more.frame = CGRectMake(CGRectGetMaxX(row.bounds) - 48, 0, 48, 48);
    SGRShownTitleRestyle();

    // 2. Video surface identity + clipsToBounds ancestor check (HR B-04).
    SPTVideoSurfaceImpl *wrongSurface = [[SPTVideoSurfaceImpl alloc] initWithFrame:CGRectMake(0, 100, 393, 220)];
    wrongSurface.identifier = @"SomeOtherSurface";
    wrongSurface.attached = YES;
    [npv.view addSubview:wrongSurface];
    [floating viewDidLayoutSubviews];
    check([[videoBtn valueForKey:@"symbolName"] isEqualToString:@"play.rectangle"],
          @"non-content video surface identifier stays play.rectangle");
    [wrongSurface removeFromSuperview];

    UIView *clipContainer = [[UIView alloc] initWithFrame:CGRectMake(0, 100, 393, 220)];
    clipContainer.clipsToBounds = YES;
    [npv.view addSubview:clipContainer];

    SPTVideoSurfaceImpl *contentSurface = [[SPTVideoSurfaceImpl alloc] initWithFrame:CGRectMake(0, 0, 393, 220)];
    contentSurface.identifier = @"SPTNowPlayingContentCellVideoSurface";
    contentSurface.attached = NO;
    [clipContainer addSubview:contentSurface];
    [floating viewDidLayoutSubviews];
    check([[videoBtn valueForKey:@"symbolName"] isEqualToString:@"play.rectangle"],
          @"detached content video surface stays play.rectangle");

    contentSurface.attached = YES;
    check([[videoBtn valueForKey:@"symbolName"] isEqualToString:@"speaker.wave.2"],
          [NSString stringWithFormat:@"attached visible content video surface -> speaker.wave.2 (got %@)", [videoBtn valueForKey:@"symbolName"]]);

    // Scrolled outside its clipsToBounds=YES container while still inside npv.view.bounds -> NOT visible -> play.rectangle.
    contentSurface.frame = CGRectMake(0, 300, 393, 220);
    [floating viewDidLayoutSubviews];
    check([[videoBtn valueForKey:@"symbolName"] isEqualToString:@"play.rectangle"],
          [NSString stringWithFormat:@"attached video surface clipped outside clipsToBounds ancestor -> play.rectangle (got %@)", [videoBtn valueForKey:@"symbolName"]]);

    contentSurface.frame = CGRectMake(0, 0, 393, 220);
    [floating viewDidLayoutSubviews];
    check([[videoBtn valueForKey:@"symbolName"] isEqualToString:@"speaker.wave.2"],
          @"surface scrolled back inside clipsToBounds ancestor -> speaker.wave.2");

    contentSurface.hidden = YES;
    check([[videoBtn valueForKey:@"symbolName"] isEqualToString:@"play.rectangle"],
          @"hidden content video surface reverts to play.rectangle");
    contentSurface.hidden = NO;
    check([[videoBtn valueForKey:@"symbolName"] isEqualToString:@"speaker.wave.2"],
          @"unhidden content video surface returns to speaker.wave.2");
    [contentSurface removeFromSuperview];
    [clipContainer removeFromSuperview];
    check([[videoBtn valueForKey:@"symbolName"] isEqualToString:@"play.rectangle"],
          @"removed content video surface reverts to play.rectangle");

    // 3. One tap fires current switch control once via SGRFireControl.
    [videoBtn sendActionsForControlEvents:UIControlEventTouchUpInside];
    check(switchCtrl.fires == 1, [NSString stringWithFormat:@"one tap fires switch control once (got %lu)", (unsigned long)switchCtrl.fires]);

    // 4. Non-target pills (Full Episode, Lyrics switch) are NEVER suppressed and prevent empty-strip fill.
    UIView *coverColumn = [[UIView alloc] initWithFrame:CGRectMake(24, 110, 345, 345)];
    _TtC35CreativeWorkCommons_CoverArtTiltKit16CoverArtTiltView *coverTilt =
        [[_TtC35CreativeWorkCommons_CoverArtTiltKit16CoverArtTiltView alloc] initWithFrame:CGRectMake(13, 0, 319, 319)];
    UIView *coverArt = [[UIView alloc] initWithFrame:coverTilt.bounds];
    [coverTilt addSubview:coverArt];
    [coverColumn addSubview:coverTilt];
    [npv.view addSubview:coverColumn];
    sg_showingCover = coverArt;

    FPControl *fullEpisode = [[FPControl alloc] initWithFrame:CGRectMake(170, 2, 120, 32)];
    fullEpisode.accessibilityIdentifier = @"nowplaying-npv-entity-segments-full-episode-button";
    [floating.view addSubview:fullEpisode];
    [floating viewDidLayoutSubviews];
    check(fullEpisode.alpha == 1 && isRestoredFromMask(fullEpisode),
          @"Full Episode pill is never suppressed");
    check(sg_emptyStripHost == nil, @"Full Episode painting in strip prevents cover strip fill");
    if (!wantLyricLine) {
        check(sg_reservedSide == 0,
              @"lyric-line OFF with visible non-lyric control and no preview must not reserve full column");
    }
    [fullEpisode removeFromSuperview];

    FPControl *lyricsSwitch = [[FPControl alloc] initWithFrame:CGRectMake(170, 2, 110, 32)];
    lyricsSwitch.accessibilityIdentifier = @"lyrics-npv-switch-button";
    [floating.view addSubview:lyricsSwitch];
    [floating viewDidLayoutSubviews];
    check(lyricsSwitch.alpha == 1 && isRestoredFromMask(lyricsSwitch) && sg_emptyStripHost == nil,
          @"Lyrics switch pill is never suppressed and prevents strip fill");
    if (!wantLyricLine) {
        check(sg_reservedSide == 0,
              @"lyric-line OFF with visible Lyrics switch pill and no preview must not reserve full column");
    }
    [lyricsSwitch removeFromSuperview];

    [floating viewDidLayoutSubviews];
    check(sg_emptyStripHost == npv.view, @"once non-target pills leave, empty strip fills again");
    if (!wantLyricLine) {
        _TtC22Lyrics_NPVContainerKit19LyricsContainerView *preview =
            [[_TtC22Lyrics_NPVContainerKit19LyricsContainerView alloc] initWithFrame:CGRectMake(0, 281, 345, 64)];
        [coverColumn addSubview:preview];
        [floating viewDidLayoutSubviews];
        check(sg_reservedTilt == coverTilt && fabs(sg_reservedSide - 345) < 0.5 &&
              preview.layer.mask != nil && CGRectIsEmpty(preview.layer.mask.bounds) && preview.accessibilityElementsHidden,
              @"lyric-line OFF reclaims hidden lyric-preview room when floating strip is empty");
        [floating.view addSubview:fullEpisode];
        [floating viewDidLayoutSubviews];
        check(sg_reservedSide == 0,
              @"lyric-line OFF does not expand cover over a visible non-lyric floating control even with a preview");
        // R2: overlay fading the floating unit to alpha=0 while lyrics are open must still respect
        // a visible non-lyric control, and removing it must keep full-size cover even while page-open
        // temporarily restores the suppressed switch pill.
        sg_pageOpen = YES;
        sg_overlayFadedView = floating.view;
        floating.view.alpha = 0;
        [floating viewDidLayoutSubviews];
        check(sg_reservedSide == 0,
              @"overlay-faded floating unit still respects visible non-lyric control while lyrics are open");
        [fullEpisode removeFromSuperview];
        [floating viewDidLayoutSubviews];
        check(sg_reservedTilt == coverTilt && fabs(sg_reservedSide - 345) < 0.5,
              @"overlay-faded floating unit keeps 345 pt cover when only page-restored switch pill remains");
        sg_pageOpen = NO;
        sg_overlayFadedView = nil;
        floating.view.alpha = 1;
        [floating viewDidLayoutSubviews];
        check(isSuppressedByMask(switchCtrl) && sg_reservedTilt == coverTilt && fabs(sg_reservedSide - 345) < 0.5,
              @"closing lyrics restores switch suppression and keeps 345 pt cover");
        [preview removeFromSuperview];
        [floating viewDidLayoutSubviews];
        check(sg_reservedSide == 0 && sg_emptyStripHost == npv.view,
              @"removing preview releases reservation and hands empty strip back to SGRPlayerEmptyStripIn");
    }
    sg_showingCover = nil;
    [coverColumn removeFromSuperview];

    // 5. HR B-02: Spotify fading a suppressed pill to alpha=0 alone makes it non-live and preserves alpha=0 on restore.
    videoBtn = titleVideoButtonsIn(row).firstObject;
    switchCtrl.alpha = 0;
    [videoBtn sendActionsForControlEvents:UIControlEventTouchUpInside];
    check(switchCtrl.fires == 1,
          [NSString stringWithFormat:@"Spotify alpha=0 fade on suppressed pill blocks tap (fires=%lu)", (unsigned long)switchCtrl.fires]);
    check(titleVideoButtonsIn(row).count == 0 && switchCtrl.layer.mask == nil && switchCtrl.alpha == 0 && switchCtrl.userInteractionEnabled,
          @"alpha=0 fade unmounts title button, removes mask, and preserves Spotify alpha=0");
    switchCtrl.alpha = 1;
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 1 && isSuppressedByMask(switchCtrl), @"alpha=1 restores switch mounting");

    // HR B-02: Native userInteractionEnabled=NO pill is NOT treated as live / NOT exposed as clickable button.
    FPControl *nonInteractiveSwitch = [[FPControl alloc] initWithFrame:CGRectMake(24, 2, 132, 32)];
    nonInteractiveSwitch.accessibilityIdentifier = SGVideoSwitchIdentifier;
    nonInteractiveSwitch.userInteractionEnabled = NO;
    [switchCtrl removeFromSuperview];
    [floating.view addSubview:nonInteractiveSwitch];
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 0 && nonInteractiveSwitch.layer.mask == nil && !nonInteractiveSwitch.userInteractionEnabled,
          @"natively non-interactive switch pill is not suppressed or mounted in title row");
    [nonInteractiveSwitch removeFromSuperview];
    [floating.view addSubview:switchCtrl];
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 1 && isSuppressedByMask(switchCtrl), @"interactive switch pill mounts cleanly again");

    // 6. HR B-03: Hiding enclosing ancestor above info unit blocks tap and restores live native pill.
    videoBtn = titleVideoButtonsIn(row).firstObject;
    infoWrapper.hidden = YES;
    [videoBtn sendActionsForControlEvents:UIControlEventTouchUpInside];
    check(switchCtrl.fires == 1,
          [NSString stringWithFormat:@"activating video button while enclosing title ancestor is hidden fires NOTHING (fires=%lu)", (unsigned long)switchCtrl.fires]);
    check(titleVideoButtonsIn(row).count == 0 && isRestoredFromMask(switchCtrl),
          @"hidden enclosing title ancestor unmounts title button and restores native switch pill");
    infoWrapper.hidden = NO;
    SGRShownTitleRestyle();
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 1 && isSuppressedByMask(switchCtrl), @"unhiding title ancestor re-mounts video button");

    // Detaching title row restores live native pill immediately via didMoveToWindow.
    [row removeFromSuperview];
    check(isRestoredFromMask(switchCtrl), @"detaching title row immediately restores native switch pill");
    [info.view addSubview:row];
    [row layoutIfNeeded];
    SGRShownTitleRestyle();
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 1 && isSuppressedByMask(switchCtrl), @"re-attaching title row re-mounts video button");

    // 7. Reuse / re-identification safety: control reused as Full Episode BEFORE relayout.
    videoBtn = titleVideoButtonsIn(row).firstObject;
    switchCtrl.accessibilityIdentifier = @"nowplaying-npv-entity-segments-full-episode-button";
    [videoBtn sendActionsForControlEvents:UIControlEventTouchUpInside];
    check(switchCtrl.fires == 1, [NSString stringWithFormat:@"reused pill is NOT fired by stale title button (fires=%lu)", (unsigned long)switchCtrl.fires]);
    check(switchCtrl.alpha == 1 && isRestoredFromMask(switchCtrl),
          @"reused pill immediately regains prior visibility, interaction, and accessibility");
    check(titleVideoButtonsIn(row).count == 0, @"stale title video button unmounts after reuse");

    // Restore switch ID and mount again.
    switchCtrl.accessibilityIdentifier = SGVideoSwitchIdentifier;
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 1 && isSuppressedByMask(switchCtrl), @"switch re-mounts when ID is switch again");

    // 8. Detachment / leaving FloatingElementsUnit: stale action fires NOTHING and unmounts.
    videoBtn = titleVideoButtonsIn(row).firstObject;
    [switchCtrl removeFromSuperview];
    [videoBtn sendActionsForControlEvents:UIControlEventTouchUpInside];
    check(switchCtrl.fires == 1 && titleVideoButtonsIn(row).count == 0,
          @"detached switch is NOT fired and unmounts title button");
    check(switchCtrl.alpha == 1 && isRestoredFromMask(switchCtrl),
          @"detached switch regains prior visibility/interaction");

    [floating.view addSubview:switchCtrl];
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 1 && isSuppressedByMask(switchCtrl), @"re-attached switch suppresses cleanly");

    // 9. Losing title slot (page open) AND ineligible modes (landscape, iPad two-column) restore native pill when Hide=NO.
    sg_pageOpen = YES;
    SGRShownTitleSlide(88);
    check(titleVideoButtonsIn(row).count == 0 && isRestoredFromMask(switchCtrl),
          @"page open restores native switch pill and removes title button");
    sg_pageOpen = NO;
    SGRShownTitleSlide(0);
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 1 && isSuppressedByMask(switchCtrl), @"page close re-mounts title video button");

    // Landscape phone with Hide=NO: restores native pill.
    npv.view.frame = CGRectMake(0, 0, 852, 393);
    [npv viewDidLayoutSubviews];
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 0 && isRestoredFromMask(switchCtrl),
          @"landscape phone (Hide=NO) restores native switch pill and unmounts title button");
    npv.view.frame = CGRectMake(0, 0, 393, 852);
    [npv viewDidLayoutSubviews];
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 1 && isSuppressedByMask(switchCtrl), @"portrait phone restores suppression");

    // iPad two-column with Hide=NO: restores native pill.
    sg_twoColumns = YES;
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 0 && isRestoredFromMask(switchCtrl),
          @"iPad two-column (Hide=NO) restores native switch pill");
    sg_twoColumns = NO;
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 1 && isSuppressedByMask(switchCtrl), @"single column restores suppression");

    // 10. Opus B1: Authoritative Hide setting (SGVideoSwitchHidden() == YES) suppresses switch pill in ALL Redesigned modes
    // (portrait phone, landscape phone, AND iPad two-column), never mounts title button, and only expands strip in eligible portrait.
    sg_hideVideoSwitch = YES;
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 0 && switchCtrl.superview == floating.view && isSuppressedByMask(switchCtrl),
          @"SGVideoSwitchHidden()=YES suppresses switch pill reversibly without mounting title icon");
    check(sg_emptyStripHost == npv.view, @"SGVideoSwitchHidden()=YES in eligible portrait restores full cover strip");

    // Landscape phone with Hide=YES: pill STAYS suppressed (even through alpha=0 -> alpha=1 without relayout).
    npv.view.frame = CGRectMake(0, 0, 852, 393);
    [npv viewDidLayoutSubviews];
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 0 && isSuppressedByMask(switchCtrl) && sg_emptyStripHost == nil,
          @"SGVideoSwitchHidden()=YES under phone landscape keeps switch pill suppressed with no title icon or strip fill");
    switchCtrl.alpha = 0;
    [floating viewDidLayoutSubviews];
    check(isSuppressedByMask(switchCtrl), @"Hide=YES landscape: alpha=0 during layout keeps switch pill masked & non-interactive");
    switchCtrl.alpha = 1; // Fade back to 1 WITHOUT another layout pass.
    check(isSuppressedByMask(switchCtrl), @"Hide=YES landscape: fading alpha=1 without relayout stays masked & non-interactive");
    npv.view.frame = CGRectMake(0, 0, 393, 852);

    // iPad / two-column with Hide=YES: pill STAYS suppressed (even through alpha=0 / hidden=YES -> restored without relayout).
    window.traitOverrides.userInterfaceIdiom = UIUserInterfaceIdiomPad;
    npv.view.traitOverrides.userInterfaceIdiom = UIUserInterfaceIdiomPad;
    [window updateTraitsIfNeeded];
    [npv.view updateTraitsIfNeeded];
    [row updateTraitsIfNeeded];
    sg_twoColumns = YES;
    [npv viewDidLayoutSubviews];
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 0 && isSuppressedByMask(switchCtrl) && sg_emptyStripHost == nil,
          @"SGVideoSwitchHidden()=YES under iPad two-column keeps switch pill suppressed with no title icon or strip fill");
    switchCtrl.alpha = 0;
    switchCtrl.hidden = YES;
    [floating viewDidLayoutSubviews];
    check(isSuppressedByMask(switchCtrl), @"Hide=YES iPad two-column: alpha=0 & hidden=YES during layout keeps switch pill masked");
    switchCtrl.hidden = NO;
    switchCtrl.alpha = 1; // Unhide & fade back to 1 WITHOUT another layout pass.
    check(isSuppressedByMask(switchCtrl), @"Hide=YES iPad two-column: unhiding & fading alpha=1 without relayout stays masked & non-interactive");

    window.traitOverrides.userInterfaceIdiom = UIUserInterfaceIdiomPhone;
    npv.view.traitOverrides.userInterfaceIdiom = UIUserInterfaceIdiomPhone;
    [window updateTraitsIfNeeded];
    [npv.view updateTraitsIfNeeded];
    [row updateTraitsIfNeeded];
    sg_twoColumns = NO;
    sg_hideVideoSwitch = NO;
    [npv viewDidLayoutSubviews];
    [floating viewDidLayoutSubviews];
    check(titleVideoButtonsIn(row).count == 1, @"SGVideoSwitchHidden()=NO back in portrait mounts title icon again");

    printf("floating-pills checks (lyricLine=%d): %d of %d right -- %s\n", wantLyricLine, checked - failed, checked, failed ? "FAIL" : "PASS");
    fflush(stdout);
    exit(failed ? 1 : 0);
}

@interface FloatingCheckApp : UIResponder <UIApplicationDelegate>
@end
@implementation FloatingCheckApp
- (void)startChecks { runChecks(); }
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    [self performSelector:@selector(startChecks) withObject:nil afterDelay:0];
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(FloatingCheckApp.class)); }
}
