#import "SGLyricsClipPicture.h"
#import "AnimatedArtwork.h"
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/LockScreenLyrics/SGLyricsClip.h"

static UIImage *standInCover(void) {
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat new];
    format.scale = 1;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(256, 256) format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [[UIColor colorWithRed:0.16 green:0.12 blue:0.4 alpha:1] setFill];
        [context fillRect:CGRectMake(0, 0, 256, 256)];
        [[UIColor colorWithRed:0.95 green:0.42 blue:0.3 alpha:1] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(48, 64, 160, 160)] fill];
        [[UIColor colorWithRed:0.55 green:0.16 blue:0.38 alpha:1] setFill];
        [context fillRect:CGRectMake(0, 176, 256, 80)];
    }];
}

UIImage *SGLyricsClipPicture(NSInteger style, CGSize size) {
    CGSize clip = SGLyricsClipSize(384);
    UIImage *cover = standInCover();
    CGImageRef backdrop = SGLyricsClipHasDesign(style) ? NULL : SGLyricsClipBackdrop(cover.CGImage, clip);
    CGImageRef frame = SGLyricsClipFrameWithFont(backdrop, cover.CGImage, nil,
        SGL(@"settings.lockscreen.lyrics_style.sample.line", @"The city sings at night"), nil,
        SGL(@"settings.lockscreen.lyrics_style.sample.next", @"and we sing along"), clip, style,
        SGLyricsClipLeft, SGLyricsClipTextMedium, (SGLyricsClipFont){0});
    CGImageRelease(backdrop);
    if (!frame) return nil;
    UIImage *whole = [UIImage imageWithCGImage:frame];
    CGImageRelease(frame);
    CGFloat scale = MAX(size.width / clip.width, size.height / clip.height);
    CGSize drawn = CGSizeMake(clip.width * scale, clip.height * scale);
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat new];
    format.scale = 2;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:size format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [whole drawInRect:CGRectMake((size.width - drawn.width) / 2, (size.height - drawn.height) / 2, drawn.width, drawn.height)];
    }];
}

UIViewController *SGLyricsClipStylePage(NSString *title, NSArray<NSString *> *choices) {
    NSMutableArray *rows = [NSMutableArray array];
    __block __weak SGModPage *page;
    for (NSInteger index = 0; index < (NSInteger)choices.count; index++) {
        NSString *name = choices[index];
        SGModRow *row = SGActionRow(name, nil, ^{
            SGSetInt(SGKeyLockScreenLyricsStyle, index);
            [page.navigationController popViewControllerAnimated:YES];
        });
        __block UITableViewCell *cell;
        row.cell = ^UITableViewCell *(UITableView *table) {
            if (!cell) {
                cell = [UITableViewCell new];
                SGFillCell(cell, name, nil, nil, nil);
                cell.selectionStyle = UITableViewCellSelectionStyleDefault;
                CGSize size = CGSizeMake(88, 104);
                UIListContentConfiguration *content = (id)cell.contentConfiguration;
                content.imageProperties.reservedLayoutSize = size;
                content.imageProperties.cornerRadius = 8;
                cell.contentConfiguration = content;
                dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                    UIImage *image = SGLyricsClipPicture(index, size);
                    dispatch_async(dispatch_get_main_queue(), ^{
                        content.image = image;
                        cell.contentConfiguration = content;
                    });
                });
            }
            BOOL selected = SGInt(SGKeyLockScreenLyricsStyle, SGLyricsClipStill) == index;
            cell.accessoryType = selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
            cell.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
            return cell;
        };
        [rows addObject:row];
    }
    SGModPage *picker = [[SGModPage alloc] initWithTitle:title intro:nil sections:@[SGSection(nil, rows)] footer:nil];
    page = picker;
    return picker;
}
