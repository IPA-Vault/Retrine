#import "Core/SGUIMode.h"
#import "SGRHeaderClip.h"
#import "SGRPlayingBarsView.h"

%hook UIViewController
- (void)viewWillDisappear:(BOOL)animated {
    SGRHeaderPageWillDisappear(self);
    %orig;
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    SGRHeaderPageDidAppear(self, NO);
    SGRPlayingBarsVisibilityChanged();
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    SGRHeaderPageDidAppear(self, YES);
    SGRPlayingBarsVisibilityChanged();
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
}
