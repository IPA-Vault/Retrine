#import "../harness-fail.h"
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRGlass.h"
#import "Redesigned/Kit/SGRTokens.h"

BOOL SGRedesignedUI(void) { return YES; }
BOOL SGRedesignAvailable(void) { return ![NSUserDefaults.standardUserDefaults boolForKey:@"legacy"]; }
BOOL SGRReduceTransparency(void) { return [NSUserDefaults.standardUserDefaults boolForKey:@"solid"]; }
BOOL SGRReduceMotion(void) { return NO; }
UIColor *SGRSolidGlassFill(void) { return [UIColor colorWithWhite:1 alpha:0.16]; }
UIColor *SGRAccent(void) { return [UIColor colorWithRed:0.25 green:0.5 blue:0.75 alpha:1]; }

int main(void) {
    @autoreleasepool {
        NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
        NSInteger raw = [store integerForKey:@"spotifyglass.redesign.glass.tint"];
        UIView *button = [UIButton buttonWithType:UIButtonTypeSystem];
        static char key;
        UIView *pane = SGRGlassInside(button, &key, 44);
        if ([store boolForKey:@"legacy"]) {
            HARNESS_CHECK(SGRStoredGlassTint() == SGRGlassTintNone);
            HARNESS_CHECK([pane isKindOfClass:SGLegacyGlassView.class]);
            HARNESS_CHECK(CGColorGetAlpha(((SGLegacyGlassView *)pane).contentView.backgroundColor.CGColor) == 0);
        } else if ([store boolForKey:@"solid"]) {
            HARNESS_CHECK(![pane isKindOfClass:UIVisualEffectView.class]);
            HARNESS_CHECK([pane.backgroundColor isEqual:SGRSolidGlassFill()]);
        } else {
            HARNESS_CHECK([pane isKindOfClass:UIVisualEffectView.class]);
            UIGlassEffect *effect = (id)((UIVisualEffectView *)pane).effect;
            HARNESS_CHECK([effect isKindOfClass:UIGlassEffect.class]);
            UIColor *color = effect.tintColor;
            switch (raw) {
                case 0: HARNESS_CHECK(!color); break;
                case 1: HARNESS_CHECK(([color isEqual:[UIColor colorWithWhite:1 alpha:0.30]])); break;
                case 2: HARNESS_CHECK(([color isEqual:[UIColor colorWithWhite:0 alpha:0.45]])); break;
                case 3: HARNESS_CHECK(([color isEqual:[UIColor colorWithRed:0.25 green:0.5 blue:0.75 alpha:0.20]])); break;
                default: HARNESS_FAIL(@"Unexpected fixture %ld", (long)raw);
            }
        }
    }
    return 0;
}
