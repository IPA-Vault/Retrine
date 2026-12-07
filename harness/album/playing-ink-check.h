#import "pixel-check.h"
#import "Redesigned/Kit/SGRField.h"

static void verifyPageInk(UICollectionViewCell *cell, UIView *row, UILabel *title) {
    SGRArtworkField *(^field)(void) = ^SGRArtworkField *{
        for (UIView *v = cell; v; v = v.superview)
            for (UIView *s in v.subviews) if ([s isKindOfClass:SGRArtworkField.class]) return (id)s;
        return nil;
    };
    HarnessWhen(@"playing row on field", ^BOOL { return cell.window && field() != nil; }, ^{
        title.text = @"█";
        title.textAlignment = NSTextAlignmentCenter;
        extern UIColor *harnessPageAccent;
        harnessPageAccent = [UIColor colorWithRed:1 green:1 blue:1 alpha:1];
        field().overrideColor = UIColor.redColor;
        [cell setNeedsLayout]; [cell layoutIfNeeded];
        CGPoint text = [title convertPoint:CGPointMake(CGRectGetMidX(title.bounds), CGRectGetMidY(title.bounds)) toView:row];
        CheckPixel idle = checkPixel(checkRender(row), text);
        HARNESS_CHECK(idle.r > .8 && idle.g > .8 && idle.b > .8);
        harnessPageAccent = nil;
        UIView *indicator = [[UIView alloc] initWithFrame:CGRectMake(2,2,10,10)];
        indicator.accessibilityIdentifier = @"Components.UI.PlayIndicator";
        indicator.backgroundColor = UIColor.whiteColor;
        [row addSubview:indicator];
        [cell setNeedsLayout]; [cell layoutIfNeeded];
        text = [title convertPoint:CGPointMake(CGRectGetMidX(title.bounds), CGRectGetMidY(title.bounds)) toView:row];
        UIImage *image = checkRender(row);
        CheckPixel a = checkPixel(image, text), b = checkPixel(image, indicator.center);
        HARNESS_CHECK(a.r > .8 && a.b < .5 && b.r > .8 && b.b < .5);
        SGRArtworkField *art = field();
        UIColor *mutedBlue = [UIColor colorWithRed:.36 green:.38 blue:.40 alpha:1];
        UIImage *cover = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(32,32)] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            [mutedBlue setFill];
            UIRectFill(CGRectMake(0,0,32,32));
        }];
        [art setArtwork:cover identity:@"muted-blue" animated:NO];
        HARNESS_AWAIT(art.paletteColor != nil);
        art.overrideColor = nil;
        image = checkRender(row);
        a = checkPixel(image, text); b = checkPixel(image, indicator.center);
        HARNESS_CHECK(a.b > .8 && a.b > a.r + .15 && b.b > .8 && b.b > b.r + .15);
        indicator.hidden = YES;
        [cell layoutIfNeeded];
        a = checkPixel(checkRender(row), text);
        HARNESS_CHECK(a.r > .8 && a.g > .8 && a.b > .8);
        indicator.hidden = NO;
        [cell layoutIfNeeded];
        [cell prepareForReuse];
        // Rendering the original album cell would lay out its still-playing fixture again.
        UIView *next = [[UIView alloc] initWithFrame:row.bounds];
        [cell.window addSubview:next];
        [next addSubview:indicator];
        b = checkPixel(checkRender(next), indicator.center);
        HARNESS_CHECK(b.r > .8 && b.g > .8 && b.b > .8);
        NSLog(@"[harness] PASS playing ink");
        exit(0);
    });
}
