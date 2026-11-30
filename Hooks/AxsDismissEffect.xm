#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <string.h>
#include <stdlib.h>
#include <math.h>
#include <dlfcn.h>
#include <stdint.h>

// Logos does not inject substrate.h into a translation unit with no %hook
// block. Declare the entry point directly.
#ifdef __cplusplus
extern "C" {
#endif
void MSHookMessageEx(Class cls, SEL sel, IMP replacement, IMP *result);
#ifdef __cplusplus
}
#endif

// beautify.104: Metal fine-sand renderer (Hooks/AxsMetalSand.xm). Returns YES
// when the GPU engine took over; NO means caller should fall back to UIView.
BOOL axs_metalSandPlay(UIImage *shot, CGRect frameInWindow, CGFloat duration,
                       uint32_t style, CGFloat density);
BOOL axs_metalAssemblePlay(UIImage *shot, CGRect frameInWindow, CGFloat duration,
                           CGFloat density, CGPoint sourcePoint);
// .140: open assemble returning the live renderer handle + mid-flight texture swap
void *axs_metalAssemblePlayRet(UIImage *shot, CGRect frameInWindow, CGFloat duration,
                               CGFloat density, CGPoint sourcePoint);
// .188: choose which compiled shader pipeline the open pass uses.
void axs_msd_setCornerKill(uint32_t on, float radius);
void axs_msd_setDirectionMode(uint32_t mode);
BOOL axs_metalReplaceTexture(void *renderer, UIImage *img);
// .155: exact shared clock of the running open renderer.
CFTimeInterval axs_metalAssembleStartTime(void *renderer);
// .230: rect-to-rect particle transfer (float<->dock diagonal dissolve+assemble)
void *axs_metalDockTransferPlayRet(UIImage *shot, CGRect fromFrame, CGRect toFrame,
                                   CGFloat duration, CGFloat density,
                                   uint32_t departDir, uint32_t arriveDir, UIImage *dstShot);
void axs_msd_setTransferConfig(CGRect from, uint32_t departDir, uint32_t arriveDir);
// .279: projected TL,TR,BR,BL quads for the transfer source/destination.
// The dock side must use the REAL tilted container corners, not its AABB.
void axs_msd_setTransferQuads(const CGPoint src[4], const CGPoint dst[4]);
// .273: ring/glow reveal progress (implemented in AxsBeautifyRing.xm)
extern void axs_ring_setFlightReveal(CGFloat progress);
extern void axs_ring_clearFlightReveal(void);
// .131: open assemble returning the live renderer handle (used by the wipe flow)
void *axs_metalAssemblePlayRet(UIImage *shot, CGRect frameInWindow, CGFloat duration,
                               CGFloat density, CGPoint sourcePoint);

// ---------------------------------------------------------------------------
// beautify.101 - 9th style: ColorSand, rebuilt as a faithful UIView port of
// the reference plugin's Metal "fine sand" shader (mode 2). The card is diced
// into a dense grid; each tile keeps its ORIGINAL screenshot pixels and is
// round-masked into a sand grain. A diagonal breakup front sweeps from the
// BOTTOM-LEFT corner to the TOP-RIGHT corner -- tiles lift off in that order
// (begin = (unit.x + 1 - unit.y) * 0.18), then drift up-right, shrink, spin
// slightly and fade. This replaces the .100 pure-colour random field, which
// had the right direction but no sweep front and no source-image texture.
// The 8 existing styles remain untouched.
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// beautify.97 - floating window DISMISS particle effect (STEP 1 of the
// animation plan). Scope is deliberately tiny and low-risk:
//
//   * Only runs when splitBeautifyDismissAnimEnabled == YES in the ScreenCore
//     preferences domain; default NO, so nothing changes until the user opts in.
//   * Hooks the close-session entry points but NEVER alters their behaviour:
//     the original implementation is always called with the exact same args,
//     return value untouched. The particle burst is a purely additive overlay
//     drawn on a temporary high-level window.
//   * The floating container is snapshotted BEFORE the original closes it,
//     diced into a grid, and fed to CAEmitterLayer as per-cell textures that
//     fly outward and fade. After ~1s everything is torn down.
//   * If anything is missing (no container, no window, no image, bad signature)
//     the effect simply no-ops with a log line. It can never block a close.
//
// This is an ENGINE PROBE: visual fidelity is secondary to proving that
// snapshot -> dice -> emit -> cleanup is stable in SpringBoard.
// ---------------------------------------------------------------------------

static NSString * const AXS_DM_LOG_PATH = @"/var/mobile/Documents/sc-dismiss-effect.log";

static void axs_dm_log(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
static void axs_dm_log(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSLog(@"[AxsHoldLaunch:DME] %@", message);
    @try {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSDictionary *attr = [fm attributesOfItemAtPath:AXS_DM_LOG_PATH error:nil];
        if ([[attr objectForKey:NSFileSize] unsignedLongLongValue] > 512 * 1024) {
            [fm removeItemAtPath:AXS_DM_LOG_PATH error:nil];
        }
        NSString *line = [NSString stringWithFormat:@"%.3f %@\n",
                          [[NSDate date] timeIntervalSince1970], message];
        NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:AXS_DM_LOG_PATH];
        if (handle == nil) {
            [line writeToFile:AXS_DM_LOG_PATH atomically:YES
                     encoding:NSUTF8StringEncoding error:nil];
        } else {
            [handle seekToEndOfFile];
            [handle writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
            [handle closeFile];
        }
    } @catch (NSException *ignored) {
    }
}

static unsigned long long axs_dm_seq = 0;

// --- config: read the opt-in switch from ScreenCore's own prefs domain ------
static BOOL axs_dm_enabled(void) {
    BOOL enabled = NO;
    @try {
        Class cfgClass = objc_getClass("AxsHoldLaunchConfig");
        if (cfgClass == nil) return NO;
        id cfg = [cfgClass performSelector:@selector(axs_holdlaunch_shared)];
        SEL sel = @selector(axs_holdlaunch_theirValueForKey:defaultValue:);
        if (cfg != nil && [cfg respondsToSelector:sel]) {
            id (*imp)(id, SEL, id, id) = (id (*)(id, SEL, id, id))[cfg methodForSelector:sel];
            id value = imp(cfg, sel, @"splitBeautifyDismissAnimEnabled", @NO);
            if ([value isKindOfClass:[NSNumber class]]) enabled = [value boolValue];
        }
    } @catch (NSException *ignored) {
        enabled = NO;
    }
    return enabled;
}

// --- dismiss style ----------------------------------------------------------
// 9 styles share one master switch. Style 0 preserves the .98 behaviour.
typedef NS_ENUM(NSInteger, AXSDismissStyle) {
    AXSDismissStyleBlockBurst = 0,
    AXSDismissStyleGravity,
    AXSDismissStyleVortex,
    AXSDismissStyleShockwave,
    AXSDismissStyleDust,
    AXSDismissStylePixelDissolve,
    AXSDismissStyleBlinds,
    AXSDismissStyleGlass,
    AXSDismissStyleColorSand,   // beautify.100: pastel sand drifting up-right
};

static NSInteger axs_dm_style(void) {
    NSInteger s = AXSDismissStyleBlockBurst;
    @try {
        Class cfgClass = objc_getClass("AxsHoldLaunchConfig");
        if (cfgClass == nil) return s;
        id cfg = [cfgClass performSelector:@selector(axs_holdlaunch_shared)];
        SEL sel = @selector(axs_holdlaunch_theirValueForKey:defaultValue:);
        if (cfg != nil && [cfg respondsToSelector:sel]) {
            id (*imp)(id, SEL, id, id) = (id (*)(id, SEL, id, id))[cfg methodForSelector:sel];
            id value = imp(cfg, sel, @"splitBeautifyDismissStyle", @0);
            if ([value isKindOfClass:[NSNumber class]]) {
                s = [value integerValue];
                if (s < 0 || s > AXSDismissStyleColorSand) s = AXSDismissStyleBlockBurst;
            }
        }
    } @catch (NSException *ignored) {
        s = AXSDismissStyleBlockBurst;
    }
    return s;
}

// beautify.103: dismissal animation speed. The panel exposes 0.3..3.0 (higher
// = faster); this returns the DURATION scale (= 1/speed) so every style can
// simply multiply its timings. Default 1.0 keeps all previous behaviour.
static CGFloat axs_dm_speedScale(void) {
    CGFloat speed = 1.0;
    @try {
        Class cfgClass = objc_getClass("AxsHoldLaunchConfig");
        if (cfgClass == nil) return 1.0;
        id cfg = [cfgClass performSelector:@selector(axs_holdlaunch_shared)];
        SEL sel = @selector(axs_holdlaunch_theirValueForKey:defaultValue:);
        if (cfg != nil && [cfg respondsToSelector:sel]) {
            id (*imp)(id, SEL, id, id) = (id (*)(id, SEL, id, id))[cfg methodForSelector:sel];
            id value = imp(cfg, sel, @"splitBeautifyDismissSpeed", @1.0);
            if ([value isKindOfClass:[NSNumber class]]) {
                speed = [value floatValue];
                if (speed < 0.3) speed = 0.3;
                if (speed > 3.0) speed = 3.0;
            }
        }
    } @catch (NSException *ignored) {
        speed = 1.0;
    }
    if (speed < 0.3) speed = 1.0;   // NaN / zero guard
    return 1.0 / speed;
}

// beautify.112: particle density multiplier from the panel (0.5..3.0, default
// 1.0). Scales the per-style grain grid; applied inside the Metal renderer.
static CGFloat axs_dm_densityScale(void) {
    CGFloat density = 1.0;
    @try {
        Class cfgClass = objc_getClass("AxsHoldLaunchConfig");
        if (cfgClass == nil) return 1.0;
        id cfg = [cfgClass performSelector:@selector(axs_holdlaunch_shared)];
        SEL sel = @selector(axs_holdlaunch_theirValueForKey:defaultValue:);
        if (cfg != nil && [cfg respondsToSelector:sel]) {
            id (*imp)(id, SEL, id, id) = (id (*)(id, SEL, id, id))[cfg methodForSelector:sel];
            id value = imp(cfg, sel, @"splitBeautifyDismissDensity", @1.0);
            if ([value isKindOfClass:[NSNumber class]]) {
                density = [value floatValue];
                if (density < 0.5) density = 0.5;
                if (density > 3.0) density = 3.0;
            }
        }
    } @catch (NSException *ignored) {
        density = 1.0;
    }
    if (density <= 0.0 || density != density) density = 1.0;   // NaN / zero guard
    return density;
}

// beautify.112: per-style base timeline (seconds at speed=1). These values are
// mirrored 1:1 inside the Metal vertex shader (begin/span are fractions of
// T0), so the speed slider keeps scaling the whole timeline uniformly.
static CGFloat axs_dm_styleBaseDuration(NSInteger style) {
    switch (style) {
        case AXSDismissStyleGravity:       return 1.20;  // 0.15 delay + 1.05 anim
        case AXSDismissStyleVortex:        return 1.03;  // 0.18 + 0.85
        case AXSDismissStyleShockwave:     return 1.83;  // max 1.13 + 0.70
        case AXSDismissStyleDust:          return 1.55;  // 0.30 + 1.25
        case AXSDismissStylePixelDissolve: return 0.88;  // 0.70 + 0.18
        case AXSDismissStyleBlinds:        return 0.85;  // 0.60 + 0.25
        case AXSDismissStyleGlass:         return 1.03;  // 0.08 + 0.95
        case AXSDismissStyleColorSand:     return 1.30;  // reference sand
        default:                           return 0.87;  // 0.12 + 0.75
    }
}

static NSString *axs_dm_styleName(NSInteger style) {
    switch (style) {
        case AXSDismissStyleGravity:       return @"gravity";
        case AXSDismissStyleVortex:        return @"vortex";
        case AXSDismissStyleShockwave:     return @"shockwave";
        case AXSDismissStyleDust:          return @"dust";
        case AXSDismissStylePixelDissolve: return @"pixel";
        case AXSDismissStyleBlinds:        return @"blinds";
        case AXSDismissStyleGlass:         return @"glass";
        case AXSDismissStyleColorSand:     return @"sand";
        default:                           return @"burst";
    }
}

static UIView *axs_dm_findContainerView(void) {
    UIView *found = nil;
    @try {
        UIApplication *app = [UIApplication sharedApplication];
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *win in ((UIWindowScene *)scene).windows) {
                NSMutableArray *stack = [NSMutableArray arrayWithObject:win];
                int guard = 0;
                while (stack.count > 0 && guard < 600 && found == nil) {
                    UIView *v = [stack lastObject];
                    [stack removeLastObject];
                    guard++;
                    if (v == nil) continue;
                    NSString *cn = NSStringFromClass(v.class);
                    if ([cn isEqualToString:@"SCFloatingContainerView"]
                        && v.window != nil && !v.hidden && v.frame.size.width > 40) {
                        found = v;
                        break;
                    }
                    [stack addObjectsFromArray:v.subviews];
                }
                if (found != nil) break;
            }
            if (found != nil) break;
        }
    } @catch (NSException *ignored) {
        found = nil;
    }
    return found;
}

static UIImage *axs_dm_snapshot(UIView *view) {
    UIImage *img = nil;
    @try {
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
        fmt.opaque = NO;
        UIGraphicsImageRenderer *renderer =
            [[UIGraphicsImageRenderer alloc] initWithBounds:view.bounds format:fmt];
        img = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            [view drawViewHierarchyInRect:view.bounds afterScreenUpdates:NO];
        }];
    } @catch (NSException *ignored) {
        img = nil;
    }
    return img;
}

// .158: the card's remote (cross-process) content cannot be rasterized while
// the card is hidden -- the open-time capture retries all came back blank
// (log(46): "gpu texture never captured, deposit stays off"), so the GPU
// deposit pass never had real texels and the card popped in only after the
// dust finished. The card IS fully capturable while visible (the dismiss
// snapshot succeeds on every single close), so keep the latest visible-card
// snapshot around and reuse it as the deposit texture at the next open.
// Refresh points: every dismiss (texture creation) and 0.35s after every
// open completes (the card is visible again by then).
// .160 lesson: an associated-object cache on the container view DIES with
// the view -- ScreenCore recreates SCFloatingContainerView between close and
// open, so log(49) showed the refresh succeeding but the next open reading
// nothing. .161: key the cache by the WINDOW's bundle identity, which
// survives view recreation: try container.session.bundleIdentifier, then a
// manager.sessionsByBundleID lookup through the container's delegate, then
// sceneIdentifier / containerIdentifier; geometry is the last resort.
static NSMutableDictionary *axs_open_snapshotCache = nil;

static NSString *axs_open_cacheDir(void) {
    static NSString *dir = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dir = @"/var/mobile/Library/Caches/sc-open-cache";
        NSFileManager *fm = [NSFileManager defaultManager];
        [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
        // .187: migrate any snapshots stored under the old Documents path so
        // nothing is lost when upgrading from .168-era builds.
        NSString *oldDir = @"/var/mobile/Documents/sc-open-cache";
        NSArray *old = [fm contentsOfDirectoryAtPath:oldDir error:NULL];
        for (NSString *fl in old) {
            if (![fl.pathExtension isEqualToString:@"png"]) continue;
            NSString *dst = [dir stringByAppendingPathComponent:fl];
            if (![fm fileExistsAtPath:dst]) {
                [fm moveItemAtPath:[oldDir stringByAppendingPathComponent:fl]
                            toPath:dst
                             error:NULL];
            }
        }
        if ([old count] == 0 || [fm contentsOfDirectoryAtPath:oldDir error:NULL].count == 0) {
            [fm removeItemAtPath:oldDir error:NULL];
        }
    });
    return dir;
}

static NSString *axs_open_windowKeyForView(UIView *view) {
    @try {
        if (view == nil) return nil;
        id session = nil;
        @try { session = [view valueForKey:@"session"]; } @catch (NSException *ignored) { }
        NSMutableArray *cands = [NSMutableArray arrayWithObject:view];
        if (session != nil) [cands addObject:session];
        for (id obj in cands) {
            if (obj == nil) continue;
            for (NSString *key in @[@"bundleIdentifier", @"bundleID", @"bundleId",
                                     @"sceneIdentifier", @"containerIdentifier"]) {
                NSString *val = nil;
                @try { val = [obj valueForKey:key]; } @catch (NSException *ignored) { }
                if ([val isKindOfClass:[NSString class]] && val.length > 0) return val;
            }
        }
        id mgr = nil;
        @try { mgr = [view valueForKey:@"delegate"]; } @catch (NSException *ignored) { }
        if (mgr != nil) {
            NSDictionary *byBundle = nil;
            @try { byBundle = [mgr valueForKey:@"sessionsByBundleID"]; } @catch (NSException *ignored) { }
            if ([byBundle isKindOfClass:[NSDictionary class]]) {
                for (NSString *bid in byBundle) {
                    id sess = byBundle[bid];
                    if (sess == nil) continue;
                    id cv = nil;
                    @try { cv = [sess valueForKey:@"containerView"]; } @catch (NSException *ignored) { }
                    if (cv == view) return bid;
                    id rec = nil;
                    @try { rec = [sess valueForKey:@"record"]; } @catch (NSException *ignored) { }
                    id rcv = nil;
                    @try { rcv = [rec valueForKey:@"containerView"]; } @catch (NSException *ignored) { }
                    if (rcv == view) return bid;
                }
            }
        }
    } @catch (NSException *ignored) { }
    CGRect f = view.frame;
    return [NSString stringWithFormat:@"geom-%.0fx%.0f", f.size.width, f.size.height];
}

static void axs_open_cacheCardSnapshot(UIView *owner, UIImage *img) {
    @try {
        if (owner == nil || img == nil || img.CGImage == NULL) return;
        if (CGImageGetWidth(img.CGImage) < 256 || CGImageGetHeight(img.CGImage) < 256) return;
        NSString *key = axs_open_windowKeyForView(owner);
        if (key == nil) return;
        if (axs_open_snapshotCache == nil) axs_open_snapshotCache = [NSMutableDictionary new];
        axs_open_snapshotCache[key] = img;
        axs_dm_log(@"OPEN snapshot cached key=%@ %zux%zu", key,
                   (size_t)CGImageGetWidth(img.CGImage),
                   (size_t)CGImageGetHeight(img.CGImage));
        // .168: persist per window so even the first open after a respring
        // has the last-known content (the accept-time capture usually comes
        // back blank because the remote content is not attached yet).
        NSString *pngPath = [[axs_open_cacheDir()
                              stringByAppendingPathComponent:key]
                             stringByAppendingPathExtension:@"png"];
        UIImage *pngImg = img;
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            @try {
                NSData *png = UIImagePNGRepresentation(pngImg);
                if (png != nil) [png writeToFile:pngPath atomically:YES];
            } @catch (NSException *ignored) { }
        });
    } @catch (NSException *ignored) { }
}

static UIImage *axs_open_cachedCardSnapshotForView(UIView *owner) {
    @try {
        if (owner == nil) return nil;
        NSString *key = axs_open_windowKeyForView(owner);
        if (key == nil) return nil;
        UIImage *img = axs_open_snapshotCache[key];
        // .168: memory miss -> load the persisted snapshot from disk once.
        if (img == nil) {
            NSString *pngPath = [[axs_open_cacheDir()
                                  stringByAppendingPathComponent:key]
                                 stringByAppendingPathExtension:@"png"];
            img = [UIImage imageWithContentsOfFile:pngPath];
            if (img != nil) {
                axs_open_snapshotCache[key] = img;
                axs_dm_log(@"OPEN snapshot loaded from disk key=%@ %zux%zu", key,
                           (size_t)CGImageGetWidth(img.CGImage),
                           (size_t)CGImageGetHeight(img.CGImage));
            }
        }
        if (img == nil || img.CGImage == NULL) return nil;
        if (CGImageGetWidth(img.CGImage) < 256 || CGImageGetHeight(img.CGImage) < 256) return nil;
        return img;
    } @catch (NSException *ignored) {
        return nil;
    }
}

static BOOL axs_dm_imageIsBlank(UIImage *img);   // defined later in this file
static UIImage *axs_dm_roundSnapshot(UIImage *img, UIView *refView);   // defined later in this file
static UIImage *axs_dm_fixSnapshotCorners(UIImage *img, UIView *refView);   // defined later in this file


// .158: cheap 1x-scale capture of a VISIBLE card (no unhide games needed).
static UIImage *axs_open_captureVisibleCardCheap(UIView *card) {
    UIImage *shot = nil;
    @try {
        if (card == nil || card.hidden || card.window == nil) return nil;
        // .168: device scale -- a 1x capture stretched across the 3x screen
        // made the deposited corners soft, which read as a corner morph at
        // the handoff. Card-size rasters are cheap (the dismiss capture does
        // the same work on every close).
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
        fmt.opaque = NO;
        UIGraphicsImageRenderer *r =
            [[UIGraphicsImageRenderer alloc] initWithBounds:card.bounds format:fmt];
        shot = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            [card drawViewHierarchyInRect:card.bounds afterScreenUpdates:NO];
        }];
    } @catch (NSException *ignored) {
        return nil;
    }
    if (shot != nil && axs_dm_imageIsBlank(shot)) return nil;
    return axs_dm_fixSnapshotCorners(shot, card);
}

// .166: the floating container's own layer is square; the rounded corner
// radius lives on an inner content layer. A raw snapshot therefore carries
// square dark corners, which the GPU deposit tiles and the dissolve overlay
// paint around the rounded card as a right-angle glow. Re-render the image
// through a rounded-rect clip whose radius is read from the view's layer
// tree (container layer first, then the largest subview radius).
static void axs_dm_scanLayers(CALayer *layer, int depth, CGFloat *best, CGFloat *bgRadius) {
    if (layer == nil || depth > 4) return;
    @try {
        CGFloat r = layer.cornerRadius;
        if (r >= 1.0) {
            if (r > *best) *best = r;
            // the layer that actually paints the rounded card background is
            // the one whose radius matches what the user sees on screen
            if (layer.backgroundColor != NULL && *bgRadius < 1.0) *bgRadius = r;
        }
        for (CALayer *sub in layer.sublayers) {
            axs_dm_scanLayers(sub, depth + 1, best, bgRadius);
        }
    } @catch (NSException *ignored) { }
}

static CGFloat axs_dm_cornerRadiusForView(UIView *view) {
    @try {
        if (view == nil) return 0.0;
        CGFloat best = 0.0;
        CGFloat bgRadius = 0.0;
        axs_dm_scanLayers(view.layer, 0, &best, &bgRadius);
        return (bgRadius >= 1.0) ? bgRadius : best;
    } @catch (NSException *ignored) {
        return 0.0;
    }
}

// .167: save + clear the view's square backgrounds so the rounded content
// shape rasterizes with TRUE alpha corners (exact radius, no morphing at the
// handoffs). Only square layers (cornerRadius < 1) are cleared; the rounded
// background layers are left alone. Restore with axs_dm_restoreViewBackgrounds.
static void axs_dm_clearViewBackgrounds(UIView *view, NSMutableArray *saved) {
    @try {
        if (view.backgroundColor != nil) {
            [saved addObject:view.backgroundColor];
            view.backgroundColor = nil;
        } else {
            [saved addObject:[NSNull null]];
        }
        if (view.layer.cornerRadius < 1.0 && view.layer.backgroundColor != NULL) {
            [saved addObject:(__bridge id)view.layer.backgroundColor];
            view.layer.backgroundColor = NULL;
        } else {
            [saved addObject:[NSNull null]];
        }
    } @catch (NSException *ignored) { }
}

static void axs_dm_restoreViewBackgrounds(UIView *view, NSMutableArray *saved) {
    @try {
        if (saved.count < 2) return;
        id vbg = saved[0];
        view.backgroundColor = (vbg == [NSNull null]) ? nil : (UIColor *)vbg;
        id lbg = saved[1];
        view.layer.backgroundColor = (lbg == [NSNull null])
            ? NULL : (__bridge CGColorRef)lbg;
    } @catch (NSException *ignored) { }
}

// true-corner probe: are the four corners of the image opaque?
static BOOL axs_dm_cornersAreOpaque(UIImage *img) {
    @try {
        if (img == nil || img.CGImage == NULL) return NO;
        CGImageRef cg = img.CGImage;
        size_t w = CGImageGetWidth(cg), h = CGImageGetHeight(cg);
        if (w == 0 || h == 0) return NO;
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        size_t bpr = w * 4;
        NSMutableData *data = [NSMutableData dataWithLength:bpr * h];
        CGContextRef ctx = CGBitmapContextCreate([data mutableBytes], w, h, 8, bpr, cs,
                                                 kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
        if (ctx == NULL) { CGColorSpaceRelease(cs); return NO; }
        CGContextDrawImage(ctx, CGRectMake(0, 0, (CGFloat)w, (CGFloat)h), cg);
        CGContextRelease(ctx);
        CGColorSpaceRelease(cs);
        const uint8_t *px = (const uint8_t *)[data bytes];
        size_t pts[4][2] = {{2,2},{w-3,2},{2,h-3},{w-3,h-3}};
        for (int i = 0; i < 4; i++) {
            size_t x = pts[i][0], y = pts[i][1];
            if (px[(y * w + x) * 4 + 3] > 8) return YES;
        }
        return NO;
    } @catch (NSException *ignored) {
        return NO;
    }
}

// .167 final corner handling: true alpha corners win (exact radius); the
// .166 radius clip is only the fallback for snapshots whose corners stayed
// opaque despite the background clearing.
static UIImage *axs_dm_fixSnapshotCorners(UIImage *img, UIView *refView) {
    if (img == nil || img.CGImage == NULL) return img;
    BOOL opaque = axs_dm_cornersAreOpaque(img);
    CGFloat radius = axs_dm_cornerRadiusForView(refView);
    axs_dm_log(@"snapshot corners opaque=%d radius=%.1f %zux%zu",
               opaque, radius,
               (size_t)CGImageGetWidth(img.CGImage),
               (size_t)CGImageGetHeight(img.CGImage));
    if (!opaque) return img;
    return axs_dm_roundSnapshot(img, refView);
}

static UIImage *axs_dm_roundSnapshot(UIImage *img, UIView *refView) {
    @try {
        if (img == nil || img.CGImage == NULL) return img;
        CGFloat radius = axs_dm_cornerRadiusForView(refView);
        if (radius < 1.0) return img;
        CGSize sz = img.size;
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
        fmt.opaque = NO;
        fmt.scale = img.scale;
        UIGraphicsImageRenderer *r =
            [[UIGraphicsImageRenderer alloc] initWithBounds:CGRectMake(0, 0, sz.width, sz.height) format:fmt];
        UIImage *out = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            UIBezierPath *clip =
                [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, sz.width, sz.height)
                                           cornerRadius:radius];
            [clip addClip];
            [img drawInRect:CGRectMake(0, 0, sz.width, sz.height)];
        }];
        return out;
    } @catch (NSException *ignored) {
        return img;
    }
}

// --- dissolve effect (GPU) --------------------------------------------------
// beautify.112: ONE GPU path for every style. Snapshot the card, hand it to
// the unified Metal renderer (style + density select the motion model and the
// grain grid), report success so the caller can hide the real card. There is
// intentionally NO CPU fallback anymore: if Metal is unavailable the dissolve
// simply does not play and the card closes natively.
static BOOL axs_dm_emitParticlesFromView(UIView *sourceView, CGRect sourceFrameInWindow) {
    @try {
        NSInteger style = axs_dm_style();
        CGFloat speedScale = axs_dm_speedScale();
        CGFloat density = axs_dm_densityScale();
        NSMutableArray *savedBg = [NSMutableArray array];
        axs_dm_clearViewBackgrounds(sourceView, savedBg);
        UIImage *shot = axs_dm_snapshot(sourceView);
        axs_dm_restoreViewBackgrounds(sourceView, savedBg);
        shot = axs_dm_fixSnapshotCorners(shot, sourceView);
        if (shot == nil || shot.CGImage == nil) {
            axs_dm_log(@"emit: snapshot failed");
            return NO;
        }
        // .158/.160: the card is fully visible here -- cache the snapshot on
        // THIS container for its own next open's GPU deposit texture
        // (open-time capture of a hidden card is impossible with
        // cross-process content).
        axs_open_cacheCardSnapshot(sourceView, shot);
        CGFloat duration = axs_dm_styleBaseDuration(style) * speedScale;
        BOOL played = axs_metalSandPlay(shot, sourceFrameInWindow, duration,
                                        (uint32_t)style, density);
        if (played) {
            axs_dm_log(@"emit: gpu engine active style=%ld(%@) duration=%.2f density=%.2f",
                       (long)style, axs_dm_styleName(style), duration, density);
        } else {
            axs_dm_log(@"emit: gpu unavailable, native close only");
        }
        return played;
    } @catch (NSException *e) {
        axs_dm_log(@"emit: EXCEPTION %@", [e reason]);
        return NO;
    }
}

// ---- beautify.141: ARC-open assemble animation ------------------------------
static NSMutableSet *axs_dm_hooked = nil;

// Scope (user decision): only ARC-menu opens for now (fullscreen->floating
// later). There is no known-signature "open" selector on the manager, so we
// detect opens via SCFloatingContainerView visibility transitions instead:
//   * setHidden:NO / didMoveToWindow(on-window) after being gone >= 0.4s
//   * suppressed for 3s after our own dismiss (which hides + restores the card)
// SIGNATURE SAFETY: setHidden:/didMoveToWindow are UIView-inherited. Hooking
// them blindly via MSHookMessageEx would patch UIView itself (global). So:
//   - if the subclass declares the method -> hook at subclass level (safe)
//   - otherwise -> class_addMethod an override that forwards with msgSendSuper
static char axs_open_goneKey;
// .144: per-card "already assembled / owned by us" state. Replaces the
// one-shot axs_open_selfRestore for suppressing OUR OWN reveal: after a card
// has been taken over by an assemble, its reveal (hidden=NO) and every later
// present/overlay-cleanup visibility event would otherwise be read as a brand
// new open and re-trigger the assemble forever (.143 infinite loop). This flag
// stays set for the whole time the card is displayed and is cleared only on a
// genuine dismiss (axs_dm_trigger / didMoveToWindow off-window).
static char axs_open_assembledKey;
static CFAbsoluteTime axs_open_lastDismissHide = -1e9;
// .116: our own assemble restores the card (hidden=NO) which would re-trigger
// the open detection -> infinite loop. Flag suppresses exactly that one event.
// .149: the flag is one-shot and can be ORPHANED -- it is set right before the
// safety-net unhide, but if that unhide never reaches our hooks (container
// detached, event eaten), the flag survives and silently EATS the user's next
// genuine open (no particles, card pops in). Every arm now records WHEN it
// was armed; becameVisible releases flags older than 0.6s instead of skipping.
static BOOL axs_open_selfRestore = NO;
static CFAbsoluteTime axs_open_selfRestoreAt = -1e9;
static void axs_open_armSelfRestore(void) {
    axs_open_selfRestore = YES;
    axs_open_selfRestoreAt = CACurrentMediaTime();
}
// .149: window during which an accepted open OWNS the card (assemble +
// reveal + cleanup). Repeated visibility events inside the window are ours
// even if the assembled flag was lost; outside it a set flag is STALE (a
// missed dismissal path) and must be released so the next open gets its
// particles instead of popping the card in with no animation.
static CFAbsoluteTime axs_open_openActiveUntil = 0;
// .116: last finger-lift position (ARC menu tap), tracked via UIWindow sendEvent
static CGPoint axs_open_lastTouchUp = {-1, -1};
static CFAbsoluteTime axs_open_lastTouchUpAt = 0;
// .119: position of the LONG-PRESS that summoned the ARC menu (the icon the
// finger was held down on). Users expect grains to fly from THERE, not from
// the menu item they tap afterwards (which sits mid-screen).
static CGPoint axs_open_arcIconPos = {-1, -1};
static CFAbsoluteTime axs_open_arcIconPosAt = 0;
static IMP axs_open_orig_setHidden = NULL;   // NULL = not installed; (IMP)1 = class_addMethod super-forward
static CFAbsoluteTime axs_dock_dockedStateAt = 0;   // .241: 进入 dock 态的时刻（.255 hook 的 settle 窗口也读）
static BOOL axs_dock_assembleInFlight = NO;   // .249: 粒子聚合持有期间（.268 的吞窗门控也读）
static unsigned long axs_dock_flightGeneration = 0;  // .294: 每次 flight 自增，定时器凭 token 清状态，防多窗口误清
static BOOL axs_dock_dumpDoneForSession = NO;       // .258: 每次 dock 会话只转储一次
// .259: 可见 docked 卡片=SCFloatingContainerView（DUMP2 铁证：item 只有占位
// 图标，container 承载 App 场景内容）。tilt 施加到 container 本体，组合其
// 原生缩放 base；离开 dock 态恢复 base。
static CATransform3D axs_dock_containerNativeBase = CATransform3DIdentity;
static BOOL axs_dock_containerBaseValid = NO;
static CATransform3D axs_dock_containerLastWritten = CATransform3DIdentity;   // .261: 自适应 base
static BOOL axs_dock_containerLastWrittenValid = NO;
// .283: last dock tilt matrix (from enforce) for forward-only inner compensation.
static CATransform3D axs_dock_lastTiltRotation = CATransform3DIdentity;
static BOOL axs_dock_lastTiltRotationValid = NO;
static UIImage *axs_dock_dockedShotCache = nil;     // 稳态侧倾观感缓存（+1.5s 捕获）
static BOOL axs_dock_dockedShotValid = NO;
static UIView *axs_dock_findContainerInWindow(UIWindow *win);
static IMP axs_open_orig_didMove = NULL;

static BOOL axs_open_enabled(void) {
    BOOL on = YES;
    @try {
        Class cfgClass = objc_getClass("AxsHoldLaunchConfig");
        if (cfgClass == nil) return YES;
        id cfg = [cfgClass performSelector:@selector(axs_holdlaunch_shared)];
        SEL sel = @selector(axs_holdlaunch_theirValueForKey:defaultValue:);
        if (cfg != nil && [cfg respondsToSelector:sel]) {
            id (*imp)(id, SEL, id, id) = (id (*)(id, SEL, id, id))[cfg methodForSelector:sel];
            id value = imp(cfg, sel, @"splitBeautifyOpenAnimEnabled", @YES);
            if ([value isKindOfClass:[NSNumber class]]) on = [value boolValue];
        }
    } @catch (NSException *ignored) {
        on = YES;
    }
    return on;
}

// .194: open style -- 0 = classic .168 deposit (default), 1 = wallpaper cover,
// 2 = live cover (real card visible, darkened own-snapshot erased by dust).
static uint32_t axs_open_directionMode(void) {
    uint32_t mode = 0;
    @try {
        Class cfgClass = objc_getClass("AxsHoldLaunchConfig");
        if (cfgClass == nil) return 0;
        id cfg = [cfgClass performSelector:@selector(axs_holdlaunch_shared)];
        SEL sel = @selector(axs_holdlaunch_theirValueForKey:defaultValue:);
        if (cfg != nil && [cfg respondsToSelector:sel]) {
            id (*imp)(id, SEL, id, id) = (id (*)(id, SEL, id, id))[cfg methodForSelector:sel];
            id value = imp(cfg, sel, @"splitBeautifyOpenDirection", @0);
            if ([value isKindOfClass:[NSNumber class]]) mode = (uint32_t)[value integerValue];
        }
        if (mode > 7) mode = 0;
    } @catch (NSException *ignored) {
        mode = 0;
    }
    return mode;
}

// .208: only two styles remain -- 0 = live reveal, 1 = shockwave summon.
// Both are live-window reveals, so this is always YES; legacy stored values
// 3 (reveal) / 4 (shockwave) map inside the sibling getter.
static BOOL axs_open_realRevealStyle(void) {
    return YES;
}
// .207: style 4 -- shockwave summon. Live reveal forced radial from the touch,
// opening with double burst rings at the summon point.
static BOOL axs_open_shockwaveStyle(void) {
    BOOL on = NO;
    @try {
        Class cfgClass = objc_getClass("AxsHoldLaunchConfig");
        if (cfgClass == nil) return NO;
        id cfg = [cfgClass performSelector:@selector(axs_holdlaunch_shared)];
        SEL sel = @selector(axs_holdlaunch_theirValueForKey:defaultValue:);
        if (cfg != nil && [cfg respondsToSelector:sel]) {
            id (*imp)(id, SEL, id, id) = (id (*)(id, SEL, id, id))[cfg methodForSelector:sel];
            id value = imp(cfg, sel, @"splitBeautifyOpenStyle", @0);
            NSInteger sv = [value integerValue];
            on = (sv == 1 || sv == 4);   // .208: 1 = shockwave, legacy 4 migrates
        }
    } @catch (NSException *ignored) {
        on = NO;
    }
    return on;
}

// .196: mask driver. Paints a cols x rows alpha bitmap every display frame;
// CALayer scales it over the whole card. Only the alpha matters to a mask.
@interface AXSOpenRevealDriver : NSObject
@property (nonatomic, weak) UIView *card;
@property (nonatomic, assign) CFTimeInterval start;
@property (nonatomic, assign) NSTimeInterval duration;
@property (nonatomic, assign) NSUInteger cols;
@property (nonatomic, assign) NSUInteger rows;
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, strong) NSMutableData *bits;
@property (nonatomic, assign) CGContextRef bmp;
@property (nonatomic, strong) CALayer *maskLayer;
@property (nonatomic, assign) CGFloat frameW;      // .198 corner-aware reveal
@property (nonatomic, assign) CGFloat frameH;
@property (nonatomic, assign) CGFloat cornerRadius;
@property (nonatomic, assign) uint32_t dirMode;
@property (nonatomic, assign) CGFloat srcX;        // .206 radial-from-touch
@property (nonatomic, assign) CGFloat srcY;
@property (nonatomic, assign) CGFloat maxDist;     // farthest-corner distance
- (void)startOnCard:(UIView *)card start:(CFTimeInterval)start
           duration:(NSTimeInterval)duration frame:(CGRect)frame density:(CGFloat)density
                radius:(CGFloat)radius
                 dirMode:(uint32_t)dirMode
                  source:(CGPoint)sourcePoint;
- (void)stop;
@end

static inline CGFloat axs_open_smoothstep196(CGFloat a, CGFloat b, CGFloat x) {
    CGFloat t = (x - a) / (b - a);
    if (t < 0) t = 0; if (t > 1) t = 1;
    return t * t * (3.0 - 2.0 * t);
}

// .207: double shockwave ring at the burst point -- the style-4 opening (and
// only that; the .206 always-on hook on style 3 was removed per user).
// Two expanding stroked circles in the card's own window; GPU-composited,
// self-removing, touches nothing else.
static void axs_open_playShockwave(UIWindow *win, CGPoint point) {
    @try {
        if (win == nil) return;
        NSArray *waveCols = @[
            [UIColor colorWithRed:0.10 green:0.86 blue:0.94 alpha:1.0],
            [UIColor colorWithRed:0.68 green:0.28 blue:0.98 alpha:1.0],
        ];
        for (NSUInteger i = 0; i < 2; i++) {
            CGFloat r0 = 8.0;
            UIBezierPath *pth = [UIBezierPath bezierPathWithArcCenter:point
                                                              radius:r0
                                                          startAngle:0.0
                                                            endAngle:6.2831853
                                                           clockwise:YES];
            CAShapeLayer *ring = [CAShapeLayer layer];
            ring.path = pth.CGPath;
            ring.fillColor = [UIColor clearColor].CGColor;
            ring.strokeColor = [(UIColor *)waveCols[i] CGColor];
            ring.lineWidth = (i == 0 ? 5.0 : 9.0);
            ring.opacity = (i == 0 ? 0.9 : 0.45);
            ring.frame = CGRectMake(point.x - r0, point.y - r0, r0 * 2.0, r0 * 2.0);
            [win.layer addSublayer:ring];
            CGFloat dur = 0.55 + 0.20 * i;
            CABasicAnimation *scale = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
            scale.fromValue = @1.0;
            scale.toValue = @(16.0 + 8.0 * i);
            scale.duration = dur;
            scale.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
            CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
            fade.fromValue = (i == 0 ? @0.9 : @0.45);
            fade.toValue = @0.0;
            fade.duration = dur;
            CAAnimationGroup *grp = [CAAnimationGroup animation];
            grp.animations = @[ scale, fade ];
            grp.duration = dur;
            grp.removedOnCompletion = YES;
            [ring addAnimation:grp forKey:@"axs_open_wave206"];
            __weak CAShapeLayer *wring = ring;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((dur + 0.05) * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                @try { [wring removeFromSuperlayer]; } @catch (NSException *ignored) { }
            });
        }
    } @catch (NSException *ignored) { }
}

@implementation AXSOpenRevealDriver

- (void)startOnCard:(UIView *)card start:(CFTimeInterval)start
           duration:(NSTimeInterval)duration frame:(CGRect)frame density:(CGFloat)density
                radius:(CGFloat)radius
                 dirMode:(uint32_t)dirMode
                  source:(CGPoint)sourcePoint {
    self.card = card;
    self.dirMode = dirMode;   // .201: mask clock must match the metal clock
    self.start = start;
    self.duration = duration;
    self.frameW = frame.size.width;
    self.frameH = frame.size.height;
    self.cornerRadius = radius;   // .198: reveal mask respects the rounded corners
    // .206: radial-from-touch geometry (card-local source + farthest-corner dist)
    self.srcX = sourcePoint.x - frame.origin.x;
    self.srcY = sourcePoint.y - frame.origin.y;
    CGFloat fx6 = MAX(fabs(self.srcX), fabs(self.srcX - frame.size.width));
    CGFloat fy6 = MAX(fabs(self.srcY), fabs(self.srcY - frame.size.height));
    self.maxDist = MAX(sqrtf(fx6 * fx6 + fy6 * fy6), 1.0f);
    // Mirror the metal open-mode grid (style 8 / openMode 1) so every mask
    // cell lines up with the dust grain landing on that exact cell.
    int particles = (int)lround(22000.0 * density);
    if (particles < 200) particles = 200;
    if (particles > 48000) particles = 48000;
    CGFloat aspect = frame.size.height > 0.5 ? frame.size.width / frame.size.height : 1.0;
    NSUInteger c = (NSUInteger)lround(sqrtf((float)particles * (float)aspect));
    NSUInteger r = (NSUInteger)((particles + (int)c - 1) / (int)c);
    if (c < 2) c = 2; if (c > 320) c = 320;
    if (r < 2) r = 2; if (r > 320) r = 320;
    self.cols = c; self.rows = r;
    NSUInteger bpr = c * 4;
    self.bits = [NSMutableData dataWithLength:bpr * r];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    self.bmp = CGBitmapContextCreate([self.bits mutableBytes], c, r, 8, bpr, cs,
                                    kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    CALayer *mask = [CALayer layer];
    mask.frame = card.bounds;
    mask.contentsGravity = kCAGravityResize;
    mask.backgroundColor = [UIColor clearColor].CGColor;
    self.maskLayer = mask;
    card.layer.mask = mask;
    SEL tick196 = @selector(tick:);
    self.link = [CADisplayLink displayLinkWithTarget:self selector:tick196];
    [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    // .250: 兜底保险——display link 一旦中途停摆（异常/主线程阻塞/竞争），
    // mask 会冻结在半开状态：真实容器永远半白（log101 视频实锤）。
    // duration+0.6s 后无条件强制 stop（幂等；正常完成时 tick 已 stop，无副作用）。
    __weak AXSOpenRevealDriver *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)((duration + 0.6) * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [weakSelf stop];
    });
}

- (void)paintAtTime:(CGFloat)t {
    CGContextRef ctx = self.bmp;
    if (ctx == NULL) return;
    NSUInteger cols = self.cols, rows = self.rows;
    UInt8 *bytes = (UInt8 *)[self.bits mutableBytes];
    size_t bpr = cols * 4;
    memset(bytes, 0, bpr * rows);
    for (NSUInteger cy = 0; cy < rows; cy++) {
        CGFloat uy = (cy + 0.5f) / (CGFloat)rows;
        // CGImage data row 0 renders at the VISUAL TOP; shader cell y=0 is
        // also the top (order=0.96*unit.y opens top first). Keep them aligned
        // so each cell opens exactly where its dust grain lands.
        UInt8 *row = bytes + cy * bpr;
        for (NSUInteger cx = 0; cx < cols; cx++) {
            uint32_t h = (uint32_t)cx * 73856093u ^ (uint32_t)cy * 19349663u ^ 83492791u;
            h ^= h >> 13u; h *= 1274126177u; h ^= h >> 16u;
            CGFloat hf = (CGFloat)(h & 0xffffu) / 65535.0f;
            CGFloat ux = (cx + 0.5f) / (CGFloat)cols;
            CGFloat px = ux * self.frameW;          // card-local cell center
            CGFloat py = uy * self.frameH;          // .206: shared by radial + corner SDF
            CGFloat orderBase;
            if (self.dirMode == 0u) orderBase = uy;
            else if (self.dirMode == 1u) orderBase = 1.0f - uy;
            else if (self.dirMode == 2u) orderBase = (ux + uy) * 0.5f;
            else if (self.dirMode == 3u) orderBase = ((1.0f - ux) + uy) * 0.5f;
            else if (self.dirMode == 4u) orderBase = (ux + (1.0f - uy)) * 0.5f;
            else if (self.dirMode == 6u) {
                CGFloat dx6 = px - self.srcX;
                CGFloat dy6 = py - self.srcY;
                orderBase = fminf(sqrtf(dx6 * dx6 + dy6 * dy6) / self.maxDist, 1.0f);
            }
            else if (self.dirMode == 7u) {
                CGFloat dx7 = px - self.frameW * 0.5f;
                CGFloat dy7 = py - self.frameH * 0.5f;
                CGFloat md7 = sqrtf(self.frameW * self.frameW + self.frameH * self.frameH) * 0.5f;
                orderBase = 1.0f - fminf(sqrtf(dx7 * dx7 + dy7 * dy7) / md7, 1.0f);
            }
            else orderBase = ((1.0f - ux) + (1.0f - uy)) * 0.5f;
            CGFloat order = 0.96f * orderBase + 0.04f * hf;
            CGFloat arrival = 0.35f + 0.65f * order;
            CGFloat dock = axs_open_smoothstep196(arrival - 0.03f, arrival - 0.004f, t);
            // .198: cells outside the card's rounded corner arc NEVER open.
            // The container's square bounds carry a pale wash beyond the
            // rounded content; opening those cells flashed a square halo.
            CGFloat aF = dock;
            if (self.cornerRadius > 0.5f && self.frameW > 1.0f && self.frameH > 1.0f) {
                CGFloat qx = fabs(px - self.frameW * 0.5f) - (self.frameW * 0.5f - self.cornerRadius);
                CGFloat qy = fabs(py - self.frameH * 0.5f) - (self.frameH * 0.5f - self.cornerRadius);
                CGFloat dxo = qx > 0 ? qx : 0;
                CGFloat dyo = qy > 0 ? qy : 0;
                CGFloat innerMax = qx > qy ? qx : qy;   // MAX(qx,qy)
                CGFloat dOut = sqrtf(dxo * dxo + dyo * dyo)
                             + (innerMax < 0 ? innerMax : 0)
                             - self.cornerRadius;   // .199: rounded-rect SDF needs -r
                CGFloat kill = 1.0f - axs_open_smoothstep196(-1.5f, 1.5f, dOut);
                aF *= kill;
            }
            UInt8 a = (UInt8)(aF * 255.0f);
            UInt8 *p = row + cx * 4;
            p[0] = a; p[1] = a; p[2] = a; p[3] = a;   // premultiplied white
        }
    }
    CGImageRef img = CGBitmapContextCreateImage(ctx);
    if (img != NULL) {
        self.maskLayer.contents = (__bridge id)img;
        CGImageRelease(img);
    }
}

- (void)tick:(CADisplayLink *)link {
    @try {
        UIView *card = self.card;
        if (card == nil || card.window == nil) { [self stop]; return; }
        CFTimeInterval elapsed = CACurrentMediaTime() - self.start;
        CGFloat t = self.duration > 0 ? (CGFloat)(elapsed / self.duration) : 1.0f;
        if (t < 0) t = 0; if (t > 1) t = 1;
        [self paintAtTime:t];
        if (t >= 1.0) {
            [self stop];   // fully open, release the display link
        }
    } @catch (NSException *ignored) {
        [self stop];
    }
}

- (void)stop {
    @try {
        [_link invalidate];
        _link = nil;
        UIView *card = self.card;
        if (card != nil && card.layer.mask == self.maskLayer) card.layer.mask = nil;
        if (_bmp != NULL) { CGContextRelease(_bmp); _bmp = NULL; }
        self.bits = nil;
    } @catch (NSException *ignored) { }
}
@end

// .188: wallpaper-cover state, declared before markGone which resets it.
static BOOL axs_open_revealLive = NO;
// .294: owner of revealLive -- markGone on a DIFFERENT card must not clear it.
static __weak UIView *axs_open_revealLiveCard = nil;

// .146: wipe driver association key (declared early so markGone can clear it)
static char axs_open_wipeDriverKey;
// .198: accept-time static hide-mask association key (identity for the
// safety timer so only OUR mask is ever dropped)
static char axs_open_staticMaskKey;

static void axs_open_markGone(UIView *v) {
    objc_setAssociatedObject(v, &axs_open_goneKey, @(CACurrentMediaTime()),
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // .188: a real hide/dismiss ends any wallpaper-cover reveal in flight.
    // .294: only when THIS card owns the reveal -- a second window's hide
    // must not clear the flag for a card whose real-reveal is still running
    // (that left the container masked -> blank white floating card).
    if (axs_open_revealLiveCard == nil || axs_open_revealLiveCard == v) {
        axs_open_revealLive = NO;
        axs_open_revealLiveCard = nil;
    }
    // .200: a REAL close is explicit user intent -- expire BOTH loop
    // protection gates so the immediate close->reopen animates (log80:
    // reopen 1.3s after a close was eaten by the ownership window with
    // 0.13s left, then twice more by fresh self-restore arms). Loop
    // artifacts only occur while the card stays visible with no close
    // event, so this cannot re-open that hole; the window is re-armed by
    // endWipeReveal/pollStep on the next accepted open anyway.
    axs_open_openActiveUntil = 0;
    axs_open_selfRestore = NO;
    // .146: a real dismiss/hide must stop any running reveal driver and drop
    // its mask, otherwise a reused card keeps a half-built ragged mask.
    @try {
        id driver = objc_getAssociatedObject(v, &axs_open_wipeDriverKey);
        if (driver != nil) {
            [driver performSelector:@selector(stop)];
            objc_setAssociatedObject(v, &axs_open_wipeDriverKey, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (v.layer.mask != nil) v.layer.mask = nil;
    } @catch (NSException *ignored) { }
}

// .144: card-level assembled state -- persists across ALL visibility events
// until a real dismiss, unlike the one-shot selfRestore flag.
static void axs_open_setAssembled(UIView *v, BOOL yes) {
    if (v == nil) return;
    objc_setAssociatedObject(v, &axs_open_assembledKey,
                             yes ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static BOOL axs_open_isAssembled(UIView *v) {
    if (v == nil) return NO;
    NSNumber *n = objc_getAssociatedObject(v, &axs_open_assembledKey);
    return n ? [n boolValue] : NO;
}

// .122: animation-modification window state (declared before first use)
static CFAbsoluteTime axs_open_interceptUntil = 0;
// .125: true while the particle assemble owns the card (hidden from frame 0)
static BOOL axs_open_assembleInFlight = NO;
// .250: 容器动画吞窗口。旧的 5s 全局 intercept（每次触摸抬手布防）把 dock
// 手势后 App 给容器的原生位移/侧倾弹簧动画也吞了——容器瞬移到位，侧窗
// 「直接显示」、真实浮窗不再飞（log101 视频实锤）。容器层动画只在呼出
// 聚合窗口内吞；dock item 子树的吞不受此影响。
static CFAbsoluteTime axs_open_animSwallowUntil = 0;

// .125: independent open-effect controls (like the dismiss has)
static CGFloat axs_open_speedScale(void) {
    CGFloat speed = 1.0;
    @try {
        Class cfgClass = objc_getClass("AxsHoldLaunchConfig");
        if (cfgClass == nil) return 1.0;
        id cfg = [cfgClass performSelector:@selector(axs_holdlaunch_shared)];
        SEL sel = @selector(axs_holdlaunch_theirValueForKey:defaultValue:);
        if (cfg != nil && [cfg respondsToSelector:sel]) {
            id (*imp)(id, SEL, id, id) = (id (*)(id, SEL, id, id))[cfg methodForSelector:sel];
            id value = imp(cfg, sel, @"splitBeautifyOpenSpeed", @1.0);
            if ([value isKindOfClass:[NSNumber class]]) {
                speed = [value floatValue];
                if (speed < 0.3) speed = 0.3;
                if (speed > 3.0) speed = 3.0;
            }
        }
    } @catch (NSException *ignored) {
        speed = 1.0;
    }
    if (speed <= 0.0 || speed != speed) speed = 1.0;
    return speed;
}

static CGFloat axs_open_density(void) {
    CGFloat density = 1.0;
    @try {
        Class cfgClass = objc_getClass("AxsHoldLaunchConfig");
        if (cfgClass == nil) return 1.0;
        id cfg = [cfgClass performSelector:@selector(axs_holdlaunch_shared)];
        SEL sel = @selector(axs_holdlaunch_theirValueForKey:defaultValue:);
        if (cfg != nil && [cfg respondsToSelector:sel]) {
            id (*imp)(id, SEL, id, id) = (id (*)(id, SEL, id, id))[cfg methodForSelector:sel];
            id value = imp(cfg, sel, @"splitBeautifyOpenDensity", @1.0);
            if ([value isKindOfClass:[NSNumber class]]) {
                density = [value floatValue];
                if (density < 0.5) density = 0.5;
                if (density > 3.0) density = 3.0;
            }
        }
    } @catch (NSException *ignored) {
        density = 1.0;
    }
    if (density <= 0.0 || density != density) density = 1.0;
    return density;
}

static UIImage *axs_open_bgTexture(UIView *card) {
    UIColor *col = nil;
    CGFloat r1=0, g1=0, b1=0, a1=0;
    @try {
        CGColorRef bg = card.layer.backgroundColor;
        if (bg != NULL) {
            col = [UIColor colorWithCGColor:bg];
        } else {
            // try the first subview's background
            for (UIView *sv in card.subviews) {
                if (sv.layer.backgroundColor != NULL) {
                    col = [UIColor colorWithCGColor:sv.layer.backgroundColor];
                    break;
                }
            }
        }
        if (col != nil) {
            // .135: a fully transparent (clear) background would make the
            // grains invisible on any page -- fall back to dark gray
            [col getRed:&r1 green:&g1 blue:&b1 alpha:&a1];
            if (a1 < 0.05) col = nil;
        }
    } @catch (NSException *ignored) {
        col = nil;
    }
    if (col == nil) col = [UIColor colorWithWhite:0.15 alpha:0.95];
    CGFloat fr=0, fg=0, fb=0, fa=0;
    [col getRed:&fr green:&fg blue:&fb alpha:&fa];
    axs_dm_log(@"OPEN grain color final %.2f %.2f %.2f %.2f (raw %.2f %.2f %.2f %.2f)",
               fr, fg, fb, fa, r1, g1, b1, a1);
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.opaque = NO;
    UIGraphicsImageRenderer *r =
        [[UIGraphicsImageRenderer alloc] initWithBounds:CGRectMake(0, 0, 1, 1) format:fmt];
    UIImage *tex = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextSetFillColorWithColor(ctx.CGContext, col.CGColor);
        CGContextFillRect(ctx.CGContext, CGRectMake(0, 0, 1, 1));
    }];
    return tex;
}

// .145: colored sand texture for the open reveal. The reference plugin's
// grains are vivid cyan/purple/orange, NOT fragments of the whole screen --
// .144 cut the home-screen clock into the particles by capturing the full
// _UIScenePresentationView. A generated gradient gives every grain a stable
// color (the shader samples it with a per-cell hash) with zero capture cost.
static UIImage *axs_open_sandTexture(void) {
    @try {
        CGFloat S = 128.0;
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
        fmt.opaque = NO;
        fmt.scale = 1.0;
        UIGraphicsImageRenderer *r =
            [[UIGraphicsImageRenderer alloc] initWithBounds:CGRectMake(0, 0, S, S) format:fmt];
        return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            CGContextRef c = ctx.CGContext;
            NSArray *cols = @[
                (id)[UIColor colorWithRed:0.18 green:0.86 blue:0.92 alpha:1.0].CGColor, // cyan
                (id)[UIColor colorWithRed:0.42 green:0.42 blue:0.95 alpha:1.0].CGColor, // indigo
                (id)[UIColor colorWithRed:0.86 green:0.36 blue:0.78 alpha:1.0].CGColor, // magenta
                (id)[UIColor colorWithRed:1.00 green:0.55 blue:0.28 alpha:1.0].CGColor, // orange
                (id)[UIColor colorWithRed:0.99 green:0.82 blue:0.35 alpha:1.0].CGColor  // yellow
            ];
            CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
            CGGradientRef grad = CGGradientCreateWithColors(cs, (CFArrayRef)cols, NULL);
            CGContextDrawLinearGradient(c, grad, CGPointMake(0, 0), CGPointMake(S, S), 0);
            CGGradientRelease(grad);
            CGColorSpaceRelease(cs);
        }];
    } @catch (NSException *ignored) {
        return nil;
    }
}

// .154: capture the REAL card as the particle texture. The shader now makes
// each grain a fragment of this image and docks it into its own grid cell, so
// the settled grains literally assemble the floating window -- no second mask
// layer, hence no gap. Only the card itself is rasterized (never the full
// screen), so the home-screen clock can never be cut into the grains (.144).
static void axs_open_endWipeReveal(UIView *card) {
    @try {
        card.alpha = 1.0;
        if (axs_open_revealLive) {
            // .188: the card has been VISIBLE beneath the cover since accept;
            // nothing to unhide.
        } else {
            if (axs_open_orig_setHidden != NULL && axs_open_orig_setHidden != (IMP)1) {
                ((void (*)(id, SEL, BOOL))axs_open_orig_setHidden)(card, @selector(setHidden:), NO);
            } else {
                card.hidden = NO;
            }
        }
        // .191: OWNERSHIP HANDOFF for BOTH paths. .190 only refreshed these in
        // the revealLive (cover-success) branch. When the wallpaper capture
        // failed and we fell back to the classic path, the ownership window
        // armed at accept (duration+0.3) expired ~0.3s before this reveal, and
        // the arm-self-restore fired at duration*0.55 was already older than
        // 0.6s. The next repeated ScreenCore visibility event then saw BOTH
        // flags stale/orphaned -> released them -> re-assembled the card, which
        // is the ~2s "auto open loop" in log71. Re-arm both here so the reveal
        // unhide and all post-reveal presents are swallowed as our own until
        // a genuine dismiss clears them.
        axs_open_setAssembled(card, YES);
        axs_open_openActiveUntil = CACurrentMediaTime() + 3.0;
        axs_open_armSelfRestore();
        if (card.layer.mask != nil) card.layer.mask = nil;
    } @catch (NSException *ignored) { }
}


// blank probe: samples the alpha channel on a sparse grid
static BOOL axs_dm_imageIsBlank(UIImage *img) {
    if (img == nil || img.CGImage == NULL) return YES;
    CGImageRef cg = img.CGImage;
    size_t w = CGImageGetWidth(cg), h = CGImageGetHeight(cg);
    if (w == 0 || h == 0) return YES;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    size_t bpr = w * 4;
    NSMutableData *data = [NSMutableData dataWithLength:bpr * h];
    CGContextRef ctx = CGBitmapContextCreate([data mutableBytes], w, h, 8, bpr, cs,
                                             kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
    if (ctx == NULL) { CGColorSpaceRelease(cs); return YES; }
    CGContextDrawImage(ctx, CGRectMake(0, 0, (CGFloat)w, (CGFloat)h), cg);
    CGContextRelease(ctx);
    CGColorSpaceRelease(cs);
    const uint8_t *px = (const uint8_t *)[data bytes];
    size_t step = ((w * h) / 256) + 1;
    BOOL anyOpaque = NO;
    for (size_t i = 0; i < w * h; i += step) {
        if (px[i * 4 + 3] > 8) { anyOpaque = YES; break; }
    }
    return !anyOpaque;
}

// .138: THE fix the reference tweak uses -- the floating window content is
// HOSTED from another process, but its layers attach locally under the app
// scene's _UIScenePresentationView in SpringBoard. Capturing THAT view (not
// the card, not the full screen) yields the live app content pixels.
static void axs_open_pollStep(UIView *card, NSInteger polls, CGFloat duration,
                              CGFloat density, CGPoint sourcePoint, NSString *sourceKind) {
    @try {
        if (card.window == nil) {
            axs_dm_log(@"OPEN poll aborted, card left window");
            return;
        }
        CGRect frame = [card convertRect:card.bounds toView:nil];
        CGFloat screenW = [UIScreen mainScreen].bounds.size.width;
        // .130: require >=0.15s of settle time so the app content has a
        // chance to load before the texture is captured
        BOOL settled = (polls >= 2 && frame.size.width > 40.0
                        && frame.size.width < screenW * 0.85);
        if (!settled && polls < 15) {
            __weak UIView *weakCard = card;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.03 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                UIView *c = weakCard;
                if (c == nil) return;
                axs_open_pollStep(c, polls + 1, duration, density, sourcePoint, sourceKind);
            });
            return;
        }
        if (!settled) {
            axs_dm_log(@"OPEN frame never settled, native card restored");
            axs_open_assembleInFlight = NO;
            axs_open_armSelfRestore();
            card.hidden = NO;
            return;
        }
        // .157: the deposit pass needs the real card texels. .158: a hidden
        // card cannot be rasterized (cross-process content), so seed the
        // texture with the cached visible-card snapshot from the last
        // dismiss/open; the async retry below still tries a fresh capture and
        // swaps it in mid-flight when one ever succeeds. The sand texture is
        // only the last-resort placeholder (dust color stays palette-driven).
        UIImage *tex = nil;
        NSString *texKind = nil;
        BOOL realReveal = YES;   // .208: only live-reveal styles remain
        if (realReveal) {
            axs_dm_log(@"OPEN real reveal: live window + per-cell mask, no snapshot");
        }
        UIImage *cachedCard = axs_open_cachedCardSnapshotForView(card);
        if (cachedCard != nil && cachedCard.CGImage != NULL
            && CGImageGetWidth(cachedCard.CGImage) >= 256) {
            tex = cachedCard;
            texKind = @"cached-card";
        }
        if (realReveal) {
            tex = axs_open_sandTexture();
            texKind = @"real-reveal";
        }
        if (tex == nil) { tex = axs_open_sandTexture(); texKind = @"reference-dust"; }
        if (tex == nil) { tex = axs_open_bgTexture(card); texKind = @"bg-color"; }
        if (tex == nil) {
            axs_dm_log(@"OPEN texture unavailable, native card restored");
            axs_open_assembleInFlight = NO;
            axs_open_armSelfRestore();
            if (realReveal && card.layer.mask != nil) card.layer.mask = nil;  // .198 static hide-mask
            card.hidden = NO;
            return;
        }
        // .188: arm the chosen shader pipeline BEFORE the first draw (the
        // Metal pipeline is compiled lazily on first render).
        // .197: style 3 also kills grains landing outside the rounded corners
        // (square-corner halo). Other styles pass 0 => shader unchanged.
        CGFloat revealRadius = 0;   // .198 shared by corner-kill + reveal mask
        if (realReveal) {
            CGFloat rr = axs_dm_cornerRadiusForView(card);
            if (rr < 1.0) rr = 40.0;
            revealRadius = rr;
            axs_msd_setCornerKill(1u, (float)rr);
            axs_dm_log(@"OPEN real reveal corner kill armed radius=%.1f", rr);
        } else {
            axs_msd_setCornerKill(0u, 0.0f);
        }
        // .201: reveal direction -- the dust clock and the mask clock both read
        // this, so they stay aligned. .207: style 4 always reveals radially
        // from the burst point, whatever the direction pick says.
        uint32_t openDir = axs_open_directionMode();
        if (axs_open_shockwaveStyle()) openDir = 6u;
        axs_msd_setDirectionMode(openDir);
        // .216: dirMode 6 now expands from the CARD CENTER outward (user
        // request) instead of from the touch point -- feed the geometric
        // center as the radial source to both the dust clock and the mask
        // driver; the distance normalization is reused unchanged.
        CGPoint radialSource = sourcePoint;
        if (openDir == 6u) radialSource = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
        void *renderer = axs_metalAssemblePlayRet(tex, frame, duration, density, radialSource);
        if (renderer == NULL) {
            axs_open_assembleInFlight = NO;
            axs_open_armSelfRestore();
            if (realReveal && card.layer.mask != nil) card.layer.mask = nil;  // .198 static hide-mask
            card.hidden = NO;
            axs_dm_log(@"OPEN assemble unavailable, native card restored");
            return;
        }
        // all fallback paths above already returned, so the assemble WILL run.
        // .157: the card stays hidden the WHOLE time; the Metal overlay draws
        // both the dust and the deposited real-card texels (all GPU).
        @try {
            // .198: style 3 keeps its accept-time static hide-mask here;
            // the driver below swaps in the clocked mask this same tick.
            if (!realReveal && card.layer.mask != nil) card.layer.mask = nil;
            card.alpha = 1.0;
        } @catch (NSException *ignored) { }
        axs_dm_log(@"OPEN assemble started duration=%.2f density=%.2f polls=%ld texture=%@ source=%@ (%@)",
                   duration, density, (long)polls, texKind,
                   NSStringFromCGPoint(sourcePoint), sourceKind);
        // .157: ALL-GPU reveal. The card stays hidden for the whole animation;
        // the Metal overlay deposits real-card texels per cell with the same
        // hash clock as the dust (openMode=2 pass). No CAShapeLayer mask, no
        // per-frame CPU path rebuild. Disarm the intercept window, make the
        // hidden state explicit through the ORIGINAL IMP, then start the async
        // capture retry so the deposit pass gets the real texture mid-flight.
        axs_open_interceptUntil = 0;
        @try {
            card.alpha = 1.0;
            // .208: only live-reveal styles remain -- the card stays visible
            // the whole time; the mask hides it until each cell opens.
            axs_open_revealLive = YES;
            axs_open_revealLiveCard = card;   // .294: owner for markGone guard
        } @catch (NSException *ignored) { }
        // .196: start the reveal mask on the renderer's EXACT clock so each
        // cell opens precisely when its dust grain lands.
        if (realReveal) {
            AXSOpenRevealDriver *drv = [AXSOpenRevealDriver new];
            CFTimeInterval metalStart = axs_metalAssembleStartTime(renderer);
            [drv startOnCard:card
                       start:(metalStart > 0 ? metalStart : CACurrentMediaTime())
                    duration:duration frame:frame density:density
                     radius:revealRadius
                    dirMode:openDir
                      source:radialSource];
            objc_setAssociatedObject(card, &axs_open_wipeDriverKey, drv,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            axs_dm_log(@"OPEN real reveal mask armed %lux%lu duration=%.2f",
                       (unsigned long)drv.cols, (unsigned long)drv.rows, duration);
        }
        // .158: 0.35s after the open finished the card is visible again --
        // grab a fresh snapshot (cheap 1x) so the NEXT open deposits current
        // content, not the stale cached one.
        __weak UIView *weakCardCache = card;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)((duration + 0.35) * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            UIView *c = weakCardCache;
            if (c == nil) return;
            // .250: 防缓存污染——容器还戴着 reveal mask（或聚合未收尾）时
            // 捕到的是半开/半白快照，绝不能写入缓存：下一次 dock 转场会把
            // 这张毒快照当 srcShot，粒子直接继承白块（log101 视频实锤）。
            if (axs_open_assembleInFlight || c.layer.mask != nil) {
                axs_dm_log(@"OPEN cached card snapshot skipped (mask/in-flight)");
                return;
            }
            UIImage *fresh = axs_open_captureVisibleCardCheap(c);
            if (fresh != nil) {
                axs_open_cacheCardSnapshot(c, fresh);
                axs_dm_log(@"OPEN cached card snapshot refreshed %zux%zu",
                           (size_t)CGImageGetWidth(fresh.CGImage),
                           (size_t)CGImageGetHeight(fresh.CGImage));
            }
        });
        // Release the in-flight guard partway through so a genuine re-open can
        // still self-heal, and do the final safety sweep at overlay dissolve.
        // .195: own weak capture.
        __weak UIView *weakCardGuard = card;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(duration * 0.55 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            UIView *c = weakCardGuard;
            if (c != nil) {
                axs_open_assembleInFlight = NO;
                axs_open_armSelfRestore();
            }
        });
        __weak UIView *weakCard3 = card;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((duration + 0.05) * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            UIView *c3 = weakCard3;
            if (c3 != nil) axs_open_endWipeReveal(c3);
        });
        return;
    } @catch (NSException *ignored) {
        axs_open_assembleInFlight = NO;
        card.hidden = NO;
    }
}

// .236: dock flight guard -- dock 转场期间/尾部，open poll 会把重新出现的卡片
// （docked 几何或 docked item 本体）误判为呼出候选，在侧窗上再跑一遍完整
// assemble（双重聚合 + 浮窗圆角 36.8 的 corner kill 套在侧窗上=圆角对不上）。
// 转场矩形相关的候选在保卫窗口内一律跳过。
static CFAbsoluteTime axs_dock_flightGuardUntil = 0;
static CGRect axs_dock_guardFrameA = CGRectZero;
static CGRect axs_dock_guardFrameB = CGRectZero;

static void axs_open_becameVisible(UIView *v) {
    @try {
        // .192: CHECK THE OWNERSHIP WINDOW FIRST. In .191 this test ran LAST,
        // AFTER the stale/orphaned age checks. The window was only
        // "duration+0.3" from accept, but pollStep settles ~0.26s before the
        // assemble even starts, so the window EXPIRED mid-animation (~1.94s)
        // while reveal lands ~2.0s and cleanup ~2.3s. The age checks therefore
        // fired on our OWN repeated visibility events and re-assembled every
        // ~2s (the loop in log71/log72). Moving this to the top means every
        // event inside the full assemble+reveal+cleanup window is unconditionally
        // ours, whatever state the flags are in; the age-based cleanup below
        // only runs once a genuinely NEW open arrives after the window closes.
        {
            CFAbsoluteTime nowB = CACurrentMediaTime();
            if (nowB < axs_open_openActiveUntil) {
                axs_dm_log(@"OPEN candidate skipped (open still active %.2fs)",
                           axs_open_openActiveUntil - nowB);
                return;
            }
        }
        // .236: dock flight guard -- 候选矩形与最近一次 dock 转场矩形相交时跳过，
        // 且不触碰 stale/self-restore 标记（守卫期过后由既有路径正常处理）。
        if (CACurrentMediaTime() < axs_dock_flightGuardUntil) {
            @try {
                CGRect cf = [v convertRect:v.bounds toView:nil];
                BOOL dockInvolved =
                    CGRectIntersectsRect(cf, axs_dock_guardFrameA)
                    || CGRectIntersectsRect(cf, axs_dock_guardFrameB);
                if (dockInvolved) {
                    axs_dm_log(@"OPEN candidate skipped (dock flight guard %.2fs)",
                               axs_dock_flightGuardUntil - CACurrentMediaTime());
                    return;
                }
            } @catch (NSException *ignored) { }
        }
        // .144: a card already owned by an assemble is STILL the same visible
        // window -- its own reveal and ScreenCore's repeated presents must not
        // start a new assemble. This is persistent (unlike selfRestore) and is
        // cleared only on a genuine dismiss / off-window.
        // .149: but if the flag survives PAST our animation window while no
        // assemble is running, it is STALE (a dismissal path missed its
        // release). Skipping then eats a genuine open -- no particles, card
        // pops in. Release the stale flag and fall through to accept.
        if (axs_open_isAssembled(v)) {
            CFAbsoluteTime nowA = CACurrentMediaTime();
            if (!axs_open_assembleInFlight && nowA > axs_open_openActiveUntil) {
                axs_open_setAssembled(v, NO);
                axs_dm_log(@"OPEN stale assembled flag released, re-assembling");
            } else {
                axs_dm_log(@"OPEN candidate skipped (already assembled)");
                return;
            }
        }
        // .149: one-shot self-restore with an age check. The safety net arms
        // it immediately before its own unhide, so the legit consume happens
        // within milliseconds. If the flag is still here >0.6s later, its
        // restore event never arrived (orphaned) -- release it and let this
        // genuine open assemble instead of silently eating it.
        if (axs_open_selfRestore) {
            axs_open_selfRestore = NO;
            if (CACurrentMediaTime() - axs_open_selfRestoreAt > 0.6) {
                axs_dm_log(@"OPEN orphaned self-restore flag released, re-assembling");
            } else {
                axs_dm_log(@"OPEN candidate skipped (self restore)");
                return;
            }
        }
        if (v.window == nil) return;
        if (v.bounds.size.width < 40 || v.bounds.size.height < 40) return;
        CFAbsoluteTime nowT = CACurrentMediaTime();
        NSNumber *gone = objc_getAssociatedObject(v, &axs_open_goneKey);
        CGFloat goneAt = gone ? [gone doubleValue] : -1e9;
        if (nowT - goneAt < 0.4) {
            axs_dm_log(@"OPEN candidate skipped (quick toggle %.2fs)", nowT - goneAt);
            return;
        }
        if (!axs_open_enabled()) {
            axs_dm_log(@"OPEN candidate ignored (switch off)");
            return;
        }
        axs_dm_log(@"OPEN candidate accepted frame=%@",
                   NSStringFromCGRect([v convertRect:v.bounds toView:nil]));
        UIView *card = v;
        axs_open_interceptUntil = CACurrentMediaTime() + 3.0;
        CGFloat density = axs_open_density();
        // .165: the flight + reveal read too fast at the default speed;
        // the base duration goes 0.85s -> 1.15s (speed slider still scales).
        CGFloat duration = 1.15 / axs_open_speedScale();
        // .250: 容器动画吞窗口 = 呼出聚合全程 + 余量。dock 手势时此窗口
        // 已过期 -> 容器原生飞行动画放行（真实浮窗连续飞向侧窗）。
        axs_open_animSwallowUntil = CACurrentMediaTime() + duration + 0.3;
        // .192: own the card for the WHOLE assemble+reveal+cleanup window.
        // .191 used duration+0.3 which expired mid-animation (pollStep settles
        // ~0.26s) and let stale/orphaned checks fire on our own events.
        // duration+1.5 covers settle + reveal(duration+0.05) + cache refresh
        // (duration+0.35) with margin.
        axs_open_openActiveUntil = CACurrentMediaTime() + duration + 1.5;
        CGRect cardFrame = [card convertRect:card.bounds toView:nil];
        CGFloat screenH = [UIScreen mainScreen].bounds.size.height;
        // .147: fallback must NEVER be the card center (that made grains
        // appear to sprout from the middle of the screen). Use the bottom
        // center of the screen -- the lift gesture normally ends down there.
        CGPoint sourcePoint = CGPointMake(CGRectGetMidX(cardFrame), screenH - 90.0);
        NSString *sourceKind = @"fallback-screen-bottom";
        if (nowT - axs_open_arcIconPosAt <= 6.0
            && axs_open_arcIconPos.x >= 0 && axs_open_arcIconPos.y >= 0) {
            sourcePoint = axs_open_arcIconPos;
            sourceKind = @"arc-icon";
        } else if (nowT - axs_open_lastTouchUpAt <= 4.0
            && axs_open_lastTouchUp.x >= 0 && axs_open_lastTouchUp.y >= 0) {
            sourcePoint = axs_open_lastTouchUp;
            sourceKind = @"last-lift";
        }
        axs_dm_log(@"OPEN source point %@ (%@)", NSStringFromCGPoint(sourcePoint), sourceKind);
        // .167: fill the per-window cache BEFORE hiding -- the first ever
        // open of a window has no snapshot yet, so its deposit pass had
        // nothing to paint and the card only popped in after the dust.
        // .194: hoisted so the live-cover branch can reuse this fresh capture.
        UIImage *preShot = nil;
        @try {
            preShot = axs_open_captureVisibleCardCheap(card);
            if (preShot != nil) axs_open_cacheCardSnapshot(card, preShot);
        } @catch (NSException *ignored) { }
        // .122: hide from frame 0 (invisible). The native present animation is
        // NOT intercepted -- it still runs and its completions still fire, but
        // the addAnimation hook clamps its duration to 0.01s so it finishes
        // instantly behind our particles (see axs_open_addAnimation).
        // .123: the whole flow runs OUTSIDE the UIKit window-setup stack and
        // the poll uses weak captures only (see axs_open_pollStep) -- no
        // block-copy of strong view captures anywhere.
        BOOL wantRealReveal = axs_open_realRevealStyle();
        // .194: hide at frame 0 for ALL styles (no real-card flash before the
        // cover overlay's first frame). .196: style 3 keeps the LIVE card
        // present (masked) from frame 0 -- it IS the revealed content.
        if (wantRealReveal) {
            // .196: no capture at all. The live window is shown through the
            // per-cell mask; there is no stale image to capture or deposit.
            // .198: hide the LIVE card behind a static full mask from the
            // accept frame. Between accept and the driver's first paint
            // (~90ms of poll settle) the card was previously visible
            // UNMASKED -> one-frame flash with square pale corners. An
            // empty CALayer has alpha 0 = fully hidden; the driver swaps
            // in its clocked mask seamlessly when it arms.
            axs_dm_log(@"OPEN real reveal accepted, snapshot bypassed");
            @try {
                CALayer *hideAll = [CALayer layer];
                hideAll.frame = card.bounds;
                hideAll.backgroundColor = [UIColor clearColor].CGColor;
                card.layer.mask = hideAll;
                objc_setAssociatedObject(card, &axs_open_staticMaskKey, hideAll,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                __weak UIView *wcard = card;
                __weak CALayer *wmask = hideAll;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    @try {
                        UIView *c = wcard;
                        CALayer *m = wmask;
                        if (c != nil && m != nil && c.layer.mask == m) c.layer.mask = nil;
                    } @catch (NSException *ignored) { }
                });
            } @catch (NSException *ignored) { }
            if (axs_open_shockwaveStyle()) {
                axs_open_playShockwave(card.window, sourcePoint);   // .207 style 4 opening
            }
        }
        // .196: style 3 holds the LIVE card visible (behind the mask) from
        // frame 0, so arm revealLive now -- otherwise a native setHidden:NO
        // during the settle polls would be snapped back to hidden. Other
        // styles keep the unconditional reset; pollStep re-arms YES on cover.
        axs_open_revealLive = wantRealReveal;
        axs_open_revealLiveCard = (wantRealReveal ? card : nil);  // .294: owner
        axs_open_assembleInFlight = YES;
        // .144: mark the card as owned from the FIRST frame. Every later
        // visibility event (our reveal, overlay cleanup, repeated present)
        // now resolves to "already assembled" and cannot re-enter this path.
        axs_open_setAssembled(card, YES);
        axs_open_pollStep(card, 0, duration, density, sourcePoint, sourceKind);
    } @catch (NSException *ignored) { }
}

static void axs_open_setHidden(id self, SEL _cmd, BOOL hidden) {
    if (axs_open_orig_setHidden == (IMP)1) {
        struct objc_super sup = { (id)self, class_getSuperclass(object_getClass(self)) };
        ((void (*)(struct objc_super *, SEL, BOOL))objc_msgSendSuper)(&sup, _cmd, hidden);
    } else if (axs_open_orig_setHidden != NULL) {
        ((void (*)(id, SEL, BOOL))axs_open_orig_setHidden)(self, _cmd, hidden);
    }
    UIView *v = (UIView *)self;
    if (hidden) {
        axs_open_markGone(v);
        return;
    }
    // .125: if the native present just made the card visible while our
    // particle assemble is in flight (the assemble hides it at frame 0),
    // snap it back to hidden synchronously -- one property call, no blocks,
    // safe inside the UIKit stack (proven by .119). This removes every
    // visible native-animation frame; the async flow continues below.
    if (axs_open_assembleInFlight && !axs_open_selfRestore
        && axs_open_enabled() && !axs_open_revealLive) {
        axs_open_markGone(v);
        if (axs_open_orig_setHidden != NULL && axs_open_orig_setHidden != (IMP)1) {
            ((void (*)(id, SEL, BOOL))axs_open_orig_setHidden)(self, _cmd, YES);
        } else if (axs_open_orig_setHidden == (IMP)1) {
            struct objc_super sup = { (id)self, class_getSuperclass(object_getClass(self)) };
            ((void (*)(struct objc_super *, SEL, BOOL))objc_msgSendSuper)(&sup, _cmd, YES);
        }
        return;
    }
    axs_open_becameVisible(v);
}

static void axs_open_didMoveToWindow(id self, SEL _cmd) {
    if (axs_open_orig_didMove == (IMP)1) {
        struct objc_super sup = { (id)self, class_getSuperclass(object_getClass(self)) };
        ((void (*)(struct objc_super *, SEL))objc_msgSendSuper)(&sup, _cmd);
    } else if (axs_open_orig_didMove != NULL) {
        ((void (*)(id, SEL))axs_open_orig_didMove)(self, _cmd);
    }
    UIView *v = (UIView *)self;
    if (v.window == nil) axs_open_markGone(v);
    else axs_open_becameVisible(v);
}

// subclass-safe install: hook the method at SCFloatingContainerView level only
static void axs_open_installOne(NSString *selName, const char *types,
                                IMP newImp, IMP *origOut, NSString *tag) {
    if ([axs_dm_hooked containsObject:tag]) return;
    Class cls = objc_getClass("SCFloatingContainerView");
    if (cls == Nil) return;   // class not loaded yet -> retried by installAll
    SEL sel = NSSelectorFromString(selName);
    Method own = NULL;
    unsigned int mc = 0;
    Method *ms = class_copyMethodList(cls, &mc);
    for (unsigned int i = 0; i < mc; i++) {
        if (method_getName(ms[i]) == sel) { own = ms[i]; break; }
    }
    free(ms);
    if (own != NULL) {
        axs_dm_log(@"OPEN INSTALL %@ on SCFloatingContainerView (declared, enc=%s)",
                   selName, method_getTypeEncoding(own) ? method_getTypeEncoding(own) : "?");
        MSHookMessageEx(cls, sel, newImp, origOut);
    } else {
        if (!class_addMethod(cls, sel, newImp, types)) return;   // race: retry next pass
        *origOut = (IMP)1;   // marker: replacement must forward via msgSendSuper
        axs_dm_log(@"OPEN INSTALL %@ added override on SCFloatingContainerView (super-forward)", selName);
    }
    [axs_dm_hooked addObject:tag];
}

// .116: track the last finger-lift point anywhere in SpringBoard. UIWindow
// declares sendEvent: itself, so a class-level MSHook here is safe (no
// inherited-method pitfall). Purely passive: forward, then record.
static CGPoint axs_open_touchBeganPos = {-1, -1};
static CFAbsoluteTime axs_open_touchBeganAt = 0;
// .122: per the user's direction, the native present animation is not
// intercepted/covered -- it is MODIFIED: while an open is in flight, any
// CAAnimation added to the card's layer tree gets its duration clamped to
// 0.01s and is then forwarded unchanged. The animation still runs and its
// completion handlers still fire (ScreenCore state machine untouched), it
// just completes instantly and invisibly behind the particle assemble.
static IMP axs_open_orig_addAnimation = NULL;
// .239: dock 态全局（addAnimation hook 与 enforce 共用；.238 定义在文件尾部
// 导致 hook 读不到——hook 需要在 dock 态吞掉 docked item 层树的动画，否则
// 原生延迟 2~3s 的「内容弹出+去侧倾」动画以 presentation 覆盖我们的 model tilt）。
static BOOL axs_dock_dockedState = NO;        // YES=当前处于 dock 侧窗态
static CGFloat axs_dock_dockedRadius = 0;     // docked item 真实圆角
static CGRect axs_dock_lastDockFrameRect = CGRectZero;   // 最近一次侧窗矩形
static __weak UIWindow *axs_dock_lastWindow = nil;
// .243: 场景内容栈压制（dock 期间隐藏，反向揭示完成后恢复）
// .127: REPLACE the native animation entirely. Per the user's direction the
// native animation is no longer clamped-and-run -- it is swallowed (never
// forwarded, zero execution) and its completion is fired manually, so
// ScreenCore's state machine still receives "animation finished". The
// particle assemble fully takes the native animation's place.
static void axs_open_addAnimation(id self, SEL _cmd, CAAnimation *anim, NSString *key) {
    @try {
        if (anim != nil && CACurrentMediaTime() < axs_open_interceptUntil) {
            // match by the layer's delegate (view-backed layers carry their
            // view as delegate) so the replace is armed before the card
            // pointer even exists. Only the floating container's tree is hit.
            id delegate = [(CALayer *)self delegate];
            // .239: dock 态下 docked item 层树动画一并吞掉——原生内容弹出后
            // 会以动画把 item 拉回正面，presentation 覆盖 model，我们的每帧
            // tilt 同步就失效了。completion 手动补发（与容器同款）。
            // .268: item 子树吞动画只在【飞行窗口】内生效。4s settle 窗口的
            // 教训（log119 实锤）：反向点击侧窗时 App 的还原弹簧在飞行开始前
            // ~0.13s 被吞 -> item 模型值瞬间跳到终点 -> 侧窗「闪一下」。
            // 稳态下 item 弹簧=点击响应，放行；tilt 已在 container 上由
            // ENFORCE 自适应逐帧维持，item 内容弹出不再威胁 tilt。
            BOOL isDockItem = (delegate != nil && axs_dock_assembleInFlight
                && strstr(object_getClassName(delegate), "DockedFloatingItem") != NULL);
            // .240: 原生动画常加在 item 的内容子层上（delegate 类名不是
            // DockedFloatingItem）——沿 superlayer 回溯判定是否处于 item 子树。
            // .292 ROOT-CAUSE FIX: in the ~0.14s gap between the reverse tap and
            // the flight driver taking over, the App's restore spring is added
            // here (dockedState=YES, assembleInFlight=NO). UIKit sets the layer
            // MODEL to the destination (float geometry) BEFORE addAnimation, so
            // merely swallowing leaves presentation at the model -> the side
            // card snaps flat/large before particles run (log132: SWALLOW
            // 2012.234~236, FLIGHT play 2012.374). Keep the swallow (never let
            // the native flip "弹过去") but restore the model from the spring's
            // fromValue so the side card stays perfectly still until the driver
            // hides it and the mask reveal takes over.
            BOOL freezeItemModel = NO;
            if (!isDockItem && delegate != nil && axs_dock_dockedState) {
                CALayer *walk = (CALayer *)self;
                for (int hop = 0; walk != nil && hop < 6; hop++) {
                    id wd = walk.delegate;
                    if (wd != nil && strstr(object_getClassName(wd), "DockedFloatingItem") != NULL) {
                        isDockItem = YES;
                        freezeItemModel = YES;
                        break;
                    }
                    walk = walk.superlayer;
                }
            }
            if (delegate != nil
                && (strcmp(object_getClassName(delegate), "SCFloatingContainerView") == 0
                    || isDockItem)) {
                // .250: 容器层动画只在呼出聚合窗口内吞（axs_open_animSwallowUntil）。
                // dock 手势后的原生位移/transform 动画必须放行——真实容器要像
                // 呼出动画那样连续飞到侧窗/浮窗位（log101：5s 盲吞导致容器瞬移，
                // 侧窗直接显示、无飞行）。dock item 子树的吞（isDockItem）保留。
                BOOL containerAnimWindow = CACurrentMediaTime() < axs_open_animSwallowUntil;
                if (isDockItem || containerAnimWindow) {
                if (isDockItem) {
                    axs_dm_log(@"DOCK SWALLOW anim=%@ key=%@ on %s",
                               NSStringFromClass([anim class]), key ?: @"nil",
                               object_getClassName(delegate));
                }
                // fire the animation's own completion manually (finished=YES):
                // UIView block animations attach their completion block to the
                // CAAnimation's delegate, so this is exactly the notification
                // UIKit would deliver when the animation finishes naturally.
                id animDelegate = [anim delegate];
                if (animDelegate != nil
                    && [animDelegate respondsToSelector:@selector(animationDidStop:finished:)]) {
                    __block id d = animDelegate;
                    __block CAAnimation *a = anim;
                    dispatch_async(dispatch_get_main_queue(), ^{
                        @try {
                            ((void (*)(id, SEL, CAAnimation *, BOOL))objc_msgSend)(
                                d, @selector(animationDidStop:finished:), a, YES);
                        } @catch (NSException *ignored) { }
                        d = nil; a = nil;
                    });
                }
                // .293: THE REAL FIX. log133 .292 session shows freeze=1 on all
                // four springs, yet the card still snaps flat/large for one
                // frame (video f112 -> f113). Root cause: the .292 restore was
                // gated on anim.fromValue != nil, but UIKit's CASpringAnimation
                // leaves fromValue nil (it starts from the presentation layer).
                // So the restore never ran and the model stayed at the float
                // destination geometry. Restore from the presentation layer's
                // CURRENT value instead -- that is the true on-screen side
                // window geometry (position/bounds/tilt) at tap time. anim's
                // fromValue is kept only as a fallback when non-nil.
                id freezeFromVal = nil;
                CALayer *freezePres = nil;
                if (freezeItemModel) {
                    freezePres = [self presentationLayer];
                    freezeFromVal = ([anim isKindOfClass:[CABasicAnimation class]])
                                  ? [(CABasicAnimation *)anim fromValue] : nil;
                    [CATransaction begin];
                    [CATransaction setDisableActions:YES];
                    @try {
                        CALayer *ly = (CALayer *)self;
                        if ([key isEqualToString:@"position"]) {
                            CGPoint p = (freezePres != nil) ? freezePres.position
                                      : ((freezeFromVal != nil && [freezeFromVal isKindOfClass:[NSValue class]])
                                         ? [freezeFromVal CGPointValue] : ly.position);
                            ly.position = p;
                        } else if ([key isEqualToString:@"opacity"]) {
                            CGFloat o = (freezePres != nil) ? freezePres.opacity
                                      : ((freezeFromVal != nil && [freezeFromVal isKindOfClass:[NSNumber class]])
                                         ? [freezeFromVal floatValue] : ly.opacity);
                            ly.opacity = o;
                        } else if ([key isEqualToString:@"bounds.origin"]) {
                            CGPoint o = (freezePres != nil) ? freezePres.bounds.origin
                                      : ((freezeFromVal != nil && [freezeFromVal isKindOfClass:[NSValue class]])
                                         ? [freezeFromVal CGPointValue] : ly.bounds.origin);
                            CGRect b = ly.bounds;
                            b.origin = o;
                            ly.bounds = b;
                        } else if ([key isEqualToString:@"bounds.size"]) {
                            CGSize s = (freezePres != nil) ? freezePres.bounds.size
                                      : ((freezeFromVal != nil && [freezeFromVal isKindOfClass:[NSValue class]])
                                         ? [freezeFromVal CGSizeValue] : ly.bounds.size);
                            CGRect b = ly.bounds;
                            b.size = s;
                            ly.bounds = b;
                        } else if ([key isEqualToString:@"transform"]
                            && freezePres != nil) {
                            ly.transform = freezePres.transform;
                        }
                    } @catch (NSException *ignored) { }
                    [CATransaction commit];
                }
                axs_dm_log(@"OPEN native animation replaced anim=%@ key=%@ freeze=%d from=%d pres=%d",
                           NSStringFromClass([anim class]), key ?: @"nil",
                           freezeItemModel ? 1 : 0,
                           freezeFromVal != nil ? 1 : 0,
                           freezePres != nil ? 1 : 0);
                return;   // swallowed -- the native animation never executes
                }   // .250: end of (isDockItem || containerAnimWindow)
            }
        }
    } @catch (NSException *ignored) { }
    if (axs_open_orig_addAnimation != NULL) {
        ((void (*)(id, SEL, CAAnimation *, NSString *))axs_open_orig_addAnimation)(self, _cmd, anim, key);
    }
}

static void axs_open_installAnimationHook(void) {
    if ([axs_dm_hooked containsObject:@"OPEN:addAnimation"]) return;
    Class cls = objc_getClass("CALayer");
    if (cls == Nil) return;
    SEL sel = NSSelectorFromString(@"addAnimation:forKey:");
    Method m = class_getInstanceMethod(cls, sel);
    if (m == NULL) return;
    axs_dm_log(@"OPEN INSTALL addAnimation:forKey: on CALayer enc=%s", method_getTypeEncoding(m));
    MSHookMessageEx(cls, sel, (IMP)axs_open_addAnimation, &axs_open_orig_addAnimation);
    [axs_dm_hooked addObject:@"OPEN:addAnimation"];
}

// ===========================================================================
// beautify.193 -- READ-ONLY PROBE. No animation logic is touched.
// Goal: prove we can grab the floating-icon's REAL UIView at tap time and
// snapshot its true pixels (the reference plugin does exactly this via its
// tray-capture callback). Two zero-risk strategies:
//   1) On every touch, dump the hit-view's superview chain (the floating icon
//      is guaranteed to be in that chain) + the full TOJB class/method map.
//   2) For each candidate view, snapshot it and offscreen-render it, then log
//      pixel size + layer.contents class -- the same "mini-capture hierarchy
//      image pixels" probe the reference plugin logs.
// Everything is wrapped in @try and only writes to axs_dm_log.
// ===========================================================================

static BOOL axs_probe_done = NO;
static NSInteger axs_probe_touchSeq = 0;

// Strategy 1a: enumerate every TOJB* class and its methods once.
static void axs_probe_dumpTOJBClasses(void) {
    if (axs_probe_done) return;
    axs_probe_done = YES;
    int count = objc_getClassList(NULL, 0);
    if (count <= 0) {
        axs_dm_log(@"PROBE TOJB class list empty");
        return;
    }
    Class *classes = (Class *)calloc((size_t)count, sizeof(Class));
    if (classes == NULL) return;
    count = objc_getClassList(classes, count);
    axs_dm_log(@"PROBE TOJB scan classes=%d", count);
    int tojbClasses = 0;
    for (int i = 0; i < count; i++) {
        Class cls = classes[i];
        const char *cname = class_getName(cls);
        if (cname == NULL) continue;
        if (strstr(cname, "TOJB") == NULL && strstr(cname, "Troll") == NULL) continue;
        tojbClasses++;
        unsigned int mcount = 0;
        Method *methods = class_copyMethodList(cls, &mcount);
        axs_dm_log(@"PROBE TOJB CLASS %s methods=%u", cname, mcount);
        for (unsigned int j = 0; j < mcount; j++) {
            SEL sel = method_getName(methods[j]);
            const char *enc = method_getTypeEncoding(methods[j]);
            axs_dm_log(@"PROBE TOJB METHOD %s | %s", sel ? sel_getName(sel) : "?", enc ? enc : "?");
        }
        if (methods != NULL) free(methods);
    }
    free(classes);
    axs_dm_log(@"PROBE TOJB done tojbClasses=%d", tojbClasses);
}

// Snapshot + offscreen render ONE candidate view, log pixel evidence.
static void axs_probe_captureView(UIView *v, NSString *label) {
    if (v == nil) return;
    CGRect bounds = [v bounds];
    int hierarchyOK = 0, imageOK = 0;
    CGSize pixels = CGSizeZero;
    NSString *contentsClass = @"?";
    @try {
        UIView *snap = [v snapshotViewAfterScreenUpdates:YES];
        hierarchyOK = (snap != nil) ? 1 : 0;
    } @catch (NSException *ignored) { }
    @try {
        UIGraphicsBeginImageContextWithOptions(bounds.size, NO, 0.0);
        [v drawViewHierarchyInRect:bounds afterScreenUpdates:YES];
        UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        if (img != nil && img.CGImage != nil) {
            imageOK = 1;
            pixels = CGSizeMake((CGFloat)CGImageGetWidth(img.CGImage),
                                (CGFloat)CGImageGetHeight(img.CGImage));
        }
    } @catch (NSException *ignored) { }
    @try {
        id contents = v.layer.contents;
        contentsClass = contents != nil ? NSStringFromClass([contents class]) : @"nil";
    } @catch (NSException *ignored) { }
    axs_dm_log(@"PROBE mini-capture %@ class=%@ frame=%@ hierarchy=%d image=%d pixels=%zux%zu layerContents=%@",
               label, NSStringFromClass([v class]), NSStringFromCGRect([v frame]),
               hierarchyOK, imageOK, (size_t)pixels.width, (size_t)pixels.height, contentsClass);
}

// Dump the touch view's superview chain; snapshot each candidate up to 6 deep.
static void axs_probe_dumpTouchChain(UIView *touchView, CGPoint touchLoc) {
    axs_probe_touchSeq++;
    if (axs_probe_touchSeq % 5 != 1) return;   // throttle: only 1 in 5 taps
    axs_dm_log(@"PROBE TOUCH#%ld hitView=%@ at %.0f,%.0f", (long)axs_probe_touchSeq,
               touchView != nil ? NSStringFromClass([touchView class]) : @"nil",
               touchLoc.x, touchLoc.y);
    UIView *cur = touchView;
    int depth = 0;
    while (cur != nil && depth < 6) {
        @try {
            axs_dm_log(@"PROBE CHAIN[%d] class=%@ frame=%@ alpha=%.2f hidden=%d",
                       depth, NSStringFromClass([cur class]),
                       NSStringFromCGRect([cur frame]), [cur alpha], [cur isHidden]);
            // capture only compact views (icon-sized), skip full-screen containers
            CGRect f = [cur frame];
            if (f.size.width > 0 && f.size.width <= 180 && f.size.height > 0 && f.size.height <= 180) {
                axs_probe_captureView(cur, [NSString stringWithFormat:@"CHAIN[%d]", depth]);
            }
        } @catch (NSException *ignored) { }
        cur = [cur superview];
        depth++;
    }
}

static IMP axs_open_orig_sendEvent = NULL;
static void axs_open_sendEvent(id self, SEL _cmd, UIEvent *event) {
    if (axs_open_orig_sendEvent != NULL) {
        ((void (*)(id, SEL, UIEvent *))axs_open_orig_sendEvent)(self, _cmd, event);
    }
    @try {
        if (event == nil || [event type] != UIEventTypeTouches) return;
        UITouch *t = [event allTouches].anyObject;
        if (t == nil) return;
        UIView *touchView = [t view];
        UIWindow *win = touchView.window ?: (UIWindow *)self;
        CGPoint loc = [t locationInView:win];
        if ([t phase] == UITouchPhaseBegan) {
            axs_open_touchBeganPos = loc;
            axs_open_touchBeganAt = CACurrentMediaTime();
            // .193: read-only probe -- dump hit view chain + capture icon pixels
            axs_probe_dumpTOJBClasses();
            axs_probe_dumpTouchChain(touchView, loc);
        } else if ([t phase] == UITouchPhaseEnded) {
            axs_open_lastTouchUp = loc;
            axs_open_lastTouchUpAt = CACurrentMediaTime();
            // .124: arm the animation-clamp window EARLY. The ARC tap -> menu ->
            // present sequence adds the native animations BEFORE becameVisible
            // runs, so arming only there missed them entirely (.123). The
            // filter inside the hook matches by layer delegate class name, so
            // no card pointer is needed yet.
            axs_open_interceptUntil = CACurrentMediaTime() + 5.0;
            // a long press (>=0.15s hold, matches the ARC trigger duration
            // setting) on one spot = the finger was held on the ARC icon.
            CGFloat held = CACurrentMediaTime() - axs_open_touchBeganAt;
            CGFloat moved = hypotf((float)(loc.x - axs_open_touchBeganPos.x),
                                   (float)(loc.y - axs_open_touchBeganPos.y));
            if (held >= 0.15 && moved < 30.0) {
                axs_open_arcIconPos = axs_open_touchBeganPos;
                axs_open_arcIconPosAt = CACurrentMediaTime();
            }
        }
    } @catch (NSException *ignored) { }
}

static void axs_open_installTouchTracking(void) {
    if ([axs_dm_hooked containsObject:@"OPEN:sendEvent"]) return;
    Class cls = objc_getClass("UIWindow");
    if (cls == Nil) return;
    SEL sel = NSSelectorFromString(@"sendEvent:");
    Method m = class_getInstanceMethod(cls, sel);
    if (m == NULL) return;
    axs_dm_log(@"OPEN INSTALL sendEvent: on UIWindow enc=%s", method_getTypeEncoding(m));
    MSHookMessageEx(cls, sel, (IMP)axs_open_sendEvent, &axs_open_orig_sendEvent);
    [axs_dm_hooked addObject:@"OPEN:sendEvent"];
}

static void axs_open_installAll(void) {
    axs_open_installOne(@"setHidden:", "v20@0:8B16",
                        (IMP)axs_open_setHidden, &axs_open_orig_setHidden, @"OPEN:setHidden:");
    axs_open_installOne(@"didMoveToWindow", "v16@0:8",
                        (IMP)axs_open_didMoveToWindow, &axs_open_orig_didMove, @"OPEN:didMove");
    axs_open_installTouchTracking();
    axs_open_installAnimationHook();
}


static void axs_dm_trigger(NSString *tag) {
    unsigned long long seq = ++axs_dm_seq;
    if (!axs_dm_enabled()) {
        axs_dm_log(@"#%llu %@ disabled by switch", seq, tag);
        return;
    }
    axs_dm_log(@"#%llu %@ enabled, looking for container", seq, tag);
    UIView *container = axs_dm_findContainerView();
    if (container == nil) {
        axs_dm_log(@"#%llu %@ no container view, skip", seq, tag);
        return;
    }
    CGRect frame = [container convertRect:container.bounds toView:nil];
    axs_dm_log(@"#%llu %@ container=%@ frameInWindow=%@",
               seq, tag, NSStringFromClass(container.class), NSStringFromCGRect(frame));
    BOOL played = axs_dm_emitParticlesFromView(container, frame);
    if (played) {
        // .111: hide the real card so ScreenCore's own close animation (card
        // sliding/shrinking toward the bottom-right corner) does not double-
        // expose behind the dissolving snapshot. The container is being closed
        // anyway; hiding it does not interrupt the native animation or its
        // completion handlers -- it just keeps them off-screen.
        container.hidden = YES;
        axs_open_lastDismissHide = CACurrentMediaTime();   // suppress the open hook on our own restore
        axs_dm_log(@"#%llu %@ card hidden behind dissolve", seq, tag);
        // safety net: restore visibility once the dissolve is fully cleaned up,
        // in case ScreenCore reuses this container view for a future session.
        CGFloat sp = axs_dm_speedScale();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((1.9 * sp + 0.3) * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            @try {
                // .124: precise event-level suppression of the open detector
                // (replaces the old 3s time window the user asked to remove)
                axs_open_armSelfRestore();
                // .144: the dismiss is complete -- release the card so the
                // user's NEXT genuine open can assemble. Until now the card
                // stayed "assembled" and every repeated present during the
                // dismiss was ignored.
                axs_open_setAssembled(container, NO);
                container.hidden = NO;
            } @catch (NSException *ignored) { }
        });
    }
}

// --- replacements: original ALWAYS invoked, behaviour unchanged ------------

static IMP axs_orig_closeSession = NULL;
static void axs_dm_closeSession(id self, SEL _cmd, id session) {
    axs_dm_trigger(@"closeSession");
    if (axs_orig_closeSession != NULL) {
        ((void (*)(id, SEL, id))axs_orig_closeSession)(self, _cmd, session);
    }
}

static IMP axs_orig_closeAnimated = NULL;
static void axs_dm_closeAnimated(id self, SEL _cmd, id session, BOOL animated) {
    axs_dm_trigger(@"closeSession:animated:");
    if (axs_orig_closeAnimated != NULL) {
        ((void (*)(id, SEL, id, BOOL))axs_orig_closeAnimated)(self, _cmd, session, animated);
    }
}

static IMP axs_orig_closeAll = NULL;
static void axs_dm_closeAll(id self, SEL _cmd) {
    axs_dm_trigger(@"closeAllSessions");
    if (axs_orig_closeAll != NULL) {
        ((void (*)(id, SEL))axs_orig_closeAll)(self, _cmd);
    }
}

// --- installer --------------------------------------------------------------

static Class axs_dm_firstClassDeclaring(SEL sel) {
    Class found = Nil;
    unsigned int count = 0;
    Class *classes = objc_copyClassList(&count);
    if (classes == NULL) return Nil;
    for (unsigned int i = 0; i < count; i++) {
        Class cls = classes[i];
        unsigned int mc = 0;
        Method *ms = class_copyMethodList(cls, &mc);
        BOOL declared = NO;
        for (unsigned int j = 0; j < mc; j++) {
            if (method_getName(ms[j]) == sel) { declared = YES; break; }
        }
        free(ms);
        if (declared) { found = cls; break; }
    }
    free(classes);
    return found;
}

// Verify a method's non-self argument types before hooking, so a signature
// mismatch can never shove a primitive into an id-typed parameter (a known
// crash source in this project). expected encoded as: '@' object, 'B'/'c' bool.
static BOOL axs_dm_sigMatches(Method m, const char *expected, NSUInteger count) {
    if (m == NULL) return NO;
    if (method_getNumberOfArguments(m) != count + 2) return NO;
    for (NSUInteger i = 0; i < count; i++) {
        char *raw = method_copyArgumentType(m, (unsigned int)(i + 2));
        if (raw == NULL) return NO;
        const char *p = raw;
        while (*p && strchr("rnNoORV", *p)) p++;
        char want = expected[i];
        BOOL ok;
        if (want == 'B') ok = (p[0] == 'B' || p[0] == 'c' || p[0] == 'b');
        else ok = (p[0] == '@' || p[0] == '#');
        free(raw);
        if (!ok) return NO;
    }
    return YES;
}

static void axs_dm_install(NSString *name, const char *expectedSig, NSUInteger argCount,
                           IMP replacement, IMP *original, NSString *tag) {
    if ([axs_dm_hooked containsObject:name]) return;
    SEL sel = NSSelectorFromString(name);
    Class cls = axs_dm_firstClassDeclaring(sel);
    if (cls == Nil) {
        axs_dm_log(@"INSTALL %@ selector absent (retry): %@", tag, name);
        return;
    }
    Method m = class_getInstanceMethod(cls, sel);
    const char *enc = method_getTypeEncoding(m);
    if (!axs_dm_sigMatches(m, expectedSig, argCount)) {
        [axs_dm_hooked addObject:name];  // unexpected signature: skip for good
        axs_dm_log(@"INSTALL %@ SKIPPED signature mismatch enc=%s", tag, enc ? enc : "?");
        return;
    }
    axs_dm_log(@"INSTALL %@ class=%@ enc=%s args=%lu",
               tag, NSStringFromClass(cls), enc ? enc : "?", (unsigned long)argCount);
    MSHookMessageEx(cls, sel, replacement, original);
    [axs_dm_hooked addObject:name];
    axs_dm_log(@"INSTALL %@ HOOKED", tag);
}

// ===== beautify.249: 浮窗↔侧窗 自包含快照飞行（真实窗口零干预） ============
// 多轮实测结论：对真实窗口（容器/场景栈/item 子视图）做 mask/隐藏/tilt 接管/
// z 序压制都会与原生状态机打架（侧窗不显示、点不了）。.249 回到自包含方案——
// 两张快照层飞行，但带上全部修正：显式 m14/m34 侧倾（与 ring 同款）、圆角
// 36.8 走 SDF、逐格时钟与 shader 一致、无拼图铺图。真实窗口零干预：
//   enforce 只对场景栈 tilt（修正面→侧倾延迟）；item 子视图不再隐藏；
//   停止即移除快照层，交还原生。
@interface AXSDockFlightDriver : NSObject
@property (nonatomic, weak)   UIWindow *win;
@property (nonatomic, strong) UIImage  *srcShot;
@property (nonatomic, strong) CALayer  *srcLayer;      // 消散层（源快照）
@property (nonatomic, strong) CALayer  *srcMaskLayer;
@property (nonatomic, strong) CALayer  *dstLayer;      // 聚合层（同快照、目标矩形）
@property (nonatomic, strong) CALayer  *dstMaskLayer;
@property (nonatomic, strong) NSMutableData *srcBits;
@property (nonatomic, strong) NSMutableData *dstBits;
@property (nonatomic, assign) CGContextRef srcBmp;
@property (nonatomic, assign) CGContextRef dstBmp;
@property (nonatomic, assign) CFTimeInterval start;
@property (nonatomic, assign) NSTimeInterval duration;
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, assign) NSUInteger cols;
@property (nonatomic, assign) NSUInteger rows;
@property (nonatomic, assign) CGFloat srcW;
@property (nonatomic, assign) CGFloat srcH;
@property (nonatomic, assign) CGFloat dstW;
@property (nonatomic, assign) CGFloat dstH;
@property (nonatomic, assign) CGFloat srcCorner;
@property (nonatomic, assign) CGFloat dstCorner;
@property (nonatomic, assign) CGFloat srcTiltRad;
@property (nonatomic, assign) CGFloat dstTiltRad;
@property (nonatomic, assign) uint32_t departDir;
@property (nonatomic, assign) uint32_t arriveDir;
// .252: 飞行期间隐藏真实容器（原生 dock 不给容器加转场动画，frame 瞬间
// 就位 -> 用户看到浮窗「直接弹到侧窗位置」）。stop 时揭示。
@property (nonatomic, weak) UIView *flightCard;
@property (nonatomic, weak) UIView *itemCard;   // .261: 原生 dock 通道视图（飞行期隐藏）
@property (nonatomic, assign) BOOL hidCard;
@property (nonatomic, assign) BOOL hidItem;
// .256: 目标侧快照——侧倾观感直接烤进图片（fwd=宿主 tilt 后的 docked 观感，
// rev=宿主复位后的浮窗观感），飞行层不再自带 transform，交接零跳变。
@property (nonatomic, strong) UIImage *dstShot;
// .259: dock 侧层透视缩放比 s=dockW/floatW（S·M·S⁻¹ 等效 container tilt 观感）
@property (nonatomic, assign) CGFloat perspScale;
// .271: TRUE-VIEW mask driver — mask mounted on the real container, not a
// fake snapshot layer. The real view (with ring corner/glow/tilt) is what
// dissolves at source and deposits at target, exactly like the reference.
@property (nonatomic, weak)   UIView *realCard;
@property (nonatomic, strong) CALayer *realMask;
@property (nonatomic, strong) CALayer *savedMask;
// .280: lock the REAL container transform to the exact matrix whose projected
// corners were handed to Metal. Ring/enforce are two independent writers and
// can drift during the 2.3s flight; that drift is what made the revealed
// right half less slanted than the particle quad / steady side window.
@property (nonatomic, assign) CATransform3D flightLockTransform;
@property (nonatomic, assign) BOOL flightLockValid;
// .283: forward-only (float -> side) inner host tilt compensation. The steady
// side card is container tilt x inner visual host tilt; during assembly the
// inner hosts must carry the same tilt or the revealed card snaps flatter.
// Reverse flight NEVER touches these — the target is the big floating window
// and must stay face-on.
@property (nonatomic, strong) NSArray *innerHostViews;
@property (nonatomic, strong) NSArray *innerHostTilt;
@property (nonatomic, strong) NSArray *innerHostBase;
// .286: reverse keeps the measured side tilt only while the side card dissolves;
// the big floating window must be face-on before the first grain is revealed.
@property (nonatomic, assign) BOOL restoreCleanAtReveal;
@property (nonatomic, assign) BOOL innerHostCleanFromReveal;
@property (nonatomic, assign) BOOL toDock;   // .273: source glow fades out / target glow fades in
- (void)startWithWindow:(UIWindow *)window
                srcShot:(UIImage *)srcShot
                dstShot:(UIImage *)dstShot
               srcFrame:(CGRect)srcFrame
               dstFrame:(CGRect)dstFrame
               duration:(NSTimeInterval)duration
                density:(CGFloat)density
             srcCorner:(CGFloat)srcCorner
             dstCorner:(CGFloat)dstCorner
                srcTilt:(CGFloat)srcTiltRad
                dstTilt:(CGFloat)dstTiltRad
              departDir:(uint32_t)departDir
              arriveDir:(uint32_t)arriveDir
             perspScale:(CGFloat)perspScale;
- (void)stop;
@end

static inline CGFloat axs_dock_smooth(CGFloat a, CGFloat b, CGFloat x) {
    CGFloat t = (x - a) / (b - a);
    if (t < 0) t = 0; if (t > 1) t = 1;
    return t * t * (3.0 - 2.0 * t);
}

// 与 shader axsTransferOrder 完全一致（mode 0..7）。
static inline CGFloat axs_dock_order(CGFloat ux, CGFloat uy, uint32_t mode) {
    if (mode == 0u) return uy;
    if (mode == 1u) return 1.0f - uy;
    if (mode == 2u) return (ux + uy) * 0.5f;
    if (mode == 3u) return ((1.0f - ux) + uy) * 0.5f;
    if (mode == 4u) return (ux + (1.0f - uy)) * 0.5f;
    if (mode == 5u) return ((1.0f - ux) + (1.0f - uy)) * 0.5f;
    return ((1.0f - ux) + uy) * 0.5f;
}

// .255: 飞行快照层的 dock 侧倾恢复【透视矩阵】——与 ring 的宿主 tilt
//（AXS_TILT_PERSPECTIVE_GAIN，同角度滑条）逐角度一致：可见侧倾的最终来源
// 是 ring 宿主 tilt（.254 视频实锤 ~+2s 出现透视梯形），聚合层必须从第一
// 个粒子起就是同一个观感，否则揭示瞬间 flat→透视 跳变（「先正面后侧倾」）。
// 注意：item 本体 tilt 仍保持无透视（.252）——透视在 item 上会打死 Dock
// 通道触摸桥（.250 实锤），ring 宿主 tilt 无此问题。
// .259: 缩放等效矩阵——container tilt 作用于 App 尺寸 bounds 空间再被
// dock 缩放 s 呈现；飞行 dock 侧层（内容已预缩放到 dock 尺寸）用
// M'=S·M·S⁻¹（m14/m34 同乘 s）达到同一屏幕观感。
// .283: forward-only inner visual host helpers. These are deliberately not
// used in the reverse direction, so the big floating window stays face-on.
static BOOL axs_dock_isOverlayView(UIView *v) {
    if (v == nil) return YES;
    NSString *n = NSStringFromClass([v class]);
    return ([n rangeOfString:@"Overlay"].location != NSNotFound
            || [n rangeOfString:@"Gesture"].location != NSNotFound);
}
static NSArray *axs_dock_collectInnerHosts(UIView *container) {
    NSMutableArray *out = [NSMutableArray array];
    if (container == nil) return out;
    CGSize cb = container.bounds.size;
    for (UIView *sub in container.subviews) {
        if (sub == nil || sub.layer == nil || sub.hidden || sub.alpha < 0.05f) continue;
        if (axs_dock_isOverlayView(sub)) continue;
        NSString *ln = (sub.layer.name != nil) ? sub.layer.name : @"";
        if ([ln rangeOfString:@"axsRing"].location != NSNotFound) continue;
        CGSize sb = sub.bounds.size;
        if (sb.width > cb.width * 0.6f && sb.height > cb.height * 0.6f) {
            [out addObject:sub];
        }
    }
    return out;
}
static NSArray *axs_dock_transformsOf(NSArray *views) {
    NSMutableArray *a = [NSMutableArray arrayWithCapacity:views.count];
    for (UIView *v in views) {
        CATransform3D t = (v != nil && v.layer != nil) ? v.layer.transform : CATransform3DIdentity;
        [a addObject:[NSValue valueWithCATransform3D:t]];
    }
    return a;
}
static void axs_dock_restoreTransforms(NSArray *views, NSArray *transforms) {
    if (views.count != transforms.count) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (NSUInteger i = 0; i < views.count; i++) {
        UIView *v = [views objectAtIndex:i];
        if (v == nil || v.layer == nil) continue;
        v.layer.transform = [[transforms objectAtIndex:i] CATransform3DValue];
    }
    [CATransaction commit];
}
@implementation AXSDockFlightDriver

- (CGContextRef)makeSrcBmp {
    NSUInteger bpr = self.cols * 4;
    NSMutableData *bits = [NSMutableData dataWithLength:bpr * self.rows];
    self.srcBits = bits;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef bmp = CGBitmapContextCreate([bits mutableBytes], self.cols, self.rows,
                                             8, bpr, cs,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    return bmp;
}
- (CGContextRef)makeDstBmp {
    NSUInteger bpr = self.cols * 4;
    NSMutableData *bits = [NSMutableData dataWithLength:bpr * self.rows];
    self.dstBits = bits;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef bmp = CGBitmapContextCreate([bits mutableBytes], self.cols, self.rows,
                                             8, bpr, cs,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    return bmp;
}

- (CALayer *)makeCardLayerWithFrame:(CGRect)frame corner:(CGFloat)corner image:(UIImage *)img {
    CALayer *card = [CALayer layer];
    card.contents = (__bridge id)img.CGImage;
    card.contentsGravity = kCAGravityResizeAspectFill;
    card.frame = frame;
    card.masksToBounds = YES;
    card.cornerRadius = 0.0f;          // .242: 圆角只走 SDF mask，层树不放裸半径
    card.shadowOpacity = 0.0f;
    return card;
}

// .291: build a fully-clear (alpha=0) mask image. A freshly created CALayer
// with contents=nil means "no mask" — the real card stays fully visible. During
// the gap between mounting the mask and paintRealMask:0, removeAllAnimations
// snaps the flip's presentation transform to its model (identity on reverse),
// so the side card visibly snaps flat ("dòng yīxià"). Seeding the mask with
// alpha=0 from the very first frame hides the card before any transform write.
static CGImageRef axs_dock_clearMaskImage(void) {
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    if (cs == NULL) return NULL;
    CGContextRef c = CGBitmapContextCreate(NULL, 4, 4, 8, 16, cs,
                                            (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (c == NULL) return NULL;
    CGContextClearRect(c, CGRectMake(0, 0, 4, 4));  // all channels 0 -> alpha=0 -> masked out
    CGImageRef img = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    return img;
}

- (void)installLayersWithSrcFrame:(CGRect)srcFrame dstFrame:(CGRect)dstFrame {
    // .271: TRUE-VIEW mask. Mount a per-cell bitmap mask directly on the real
    // container's layer. No snapshot layers, no grey fan. The real view keeps
    // all of its native detail (corner/glow/border/tilt/layer order) because it
    // IS the real view — only its alpha mask is animated, like the reference
    // plugin's CAShapeLayer applyPath mechanism.
    self.srcW = srcFrame.size.width;
    self.srcH = srcFrame.size.height;
    self.dstW = dstFrame.size.width;
    self.dstH = dstFrame.size.height;

    UIView *card = self.realCard;
    if (card == nil || card.layer == nil) return;
    // .280: capture the flip-frame transform. The quad handed to Metal is
    // projected from this very matrix, so the real view reveal must keep it.
    self.flightLockTransform = card.layer.transform;
    self.flightLockValid = YES;
    CALayer *mask = [CALayer layer];
    mask.frame = card.layer.bounds;
    mask.contentsGravity = kCAGravityResize;
    // .291: seed alpha=0 BEFORE the mask is mounted and before any animation
    // removal. Otherwise contents=nil means "unmasked" and the flip's model
    // snap (identity on reverse) is visible for a frame as the side window
    // snapping flat — exactly the "dòng yīxià" in the close-up video.
    CGImageRef clearImg = axs_dock_clearMaskImage();
    if (clearImg != NULL) {
        mask.contents = (__bridge id)clearImg;
        CGImageRelease(clearImg);
    }
    self.savedMask = card.layer.mask;
    card.layer.mask = mask;
    self.realMask = mask;
    // .289: freeze the real card completely. A native flip may still be running
    // its CAAnimation on this layer: the tick locks the MODEL transform every
    // frame, but the PRESENTATION layer keeps interpolating and the user sees
    // the card drift mid-flight ("half side moves"). Remove every animation so
    // the real view physically cannot move while the mask reveals it.
    @try { [card.layer removeAllAnimations]; } @catch (NSException *ignored) { }
    for (UIView *hv in self.innerHostViews) {
        if (hv == nil || hv.layer == nil) continue;
        @try { [hv.layer removeAllAnimations]; } @catch (NSException *ignored) { }
    }
}

- (void)startWithWindow:(UIWindow *)window
                srcShot:(UIImage *)srcShot
                dstShot:(UIImage *)dstShot
               srcFrame:(CGRect)srcFrame
               dstFrame:(CGRect)dstFrame
               duration:(NSTimeInterval)duration
                density:(CGFloat)density
             srcCorner:(CGFloat)srcCorner
             dstCorner:(CGFloat)dstCorner
                srcTilt:(CGFloat)srcTiltRad
                dstTilt:(CGFloat)dstTiltRad
              departDir:(uint32_t)departDir
              arriveDir:(uint32_t)arriveDir
             perspScale:(CGFloat)perspScale {
    self.win = window;
    self.srcShot = srcShot;
    self.dstShot = dstShot;
    self.duration = duration;
    self.srcCorner = srcCorner;
    self.dstCorner = dstCorner;
    self.srcTiltRad = srcTiltRad;
    self.dstTiltRad = dstTiltRad;
    self.departDir = departDir;
    self.arriveDir = arriveDir;
    self.perspScale = perspScale;
    // 网格与 Metal openMode=3 的 22000*density / aspect 对齐。
    int particles = (int)lround(22000.0 * density);
    if (particles < 200) particles = 200;
    if (particles > 48000) particles = 48000;
    CGFloat aspect = dstFrame.size.height > 0.5 ? dstFrame.size.width / dstFrame.size.height : 1.0;
    NSUInteger c = (NSUInteger)lround(sqrtf((float)particles * (float)aspect));
    NSUInteger r = (NSUInteger)((particles + (int)c - 1) / (int)c);
    if (c < 2) c = 2; if (c > 320) c = 320;
    if (r < 2) r = 2; if (r > 320) r = 320;
    self.cols = c; self.rows = r;

    [self installLayersWithSrcFrame:srcFrame dstFrame:dstFrame];
    self.srcBmp = [self makeSrcBmp];
    self.dstBmp = [self makeDstBmp];
    [self paintRealMask:0.0];
    self.start = CACurrentMediaTime();
    self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(dockFlightTick:)];
    [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

// src: 按 depart 时钟逐格消隐（右上→左下先走），带圆角 SDF。
// .271: paint the TRUE-VIEW mask — one bitmap, two phases.
//   dissolve phase: per-cell alpha goes 1 -> 0 along departDir (source wipe)
//   deposit  phase: per-cell alpha goes 0 -> 1 on the shader's arrival clock
//                   (order * 0.66 + 0.30), so the real target view appears
//                   exactly when the matching grain lands
// The bitmap is mounted on the real container's layer.mask, so what the user
// sees dissolving / appearing is the REAL card with all its native detail.
// .271: paint the TRUE-VIEW deposit mask. The real container already sits at
// the target frame (native flip put it there); we reveal it cell-by-cell along
// arriveDir by animating its layer.mask alpha 0 -> 1. Because it is the REAL
// view, corner/glow/border/tilt/layer-order are all native — no black snapshot.
- (void)paintRealMask:(CGFloat)t {
    CGContextRef ctx = self.dstBmp;
    if (ctx == NULL || self.realMask == nil) return;
    NSUInteger cols = self.cols, rows = self.rows;
    UInt8 *bytes = (UInt8 *)[self.dstBits mutableBytes];
    size_t bpr = cols * 4;
    memset(bytes, 0, bpr * rows);

    // .272: align the reveal with the shader's arrival clock instead of an
    // unrelated 0..0.86 wipe. The reference mini pipeline uses
    //   departure = order * 0.66, flight = 0.30, arrival = departure + 0.30.
    // The source cover now draws the REAL source pixels until departure, and
    // this mask reveals the REAL target view exactly as each grain lands.
    uint32_t dir = self.departDir;
    for (NSUInteger cy = 0; cy < rows; cy++) {
        CGFloat uy = (cy + 0.5f) / (CGFloat)rows;
        UInt8 *row = bytes + cy * bpr;
        for (NSUInteger cx = 0; cx < cols; cx++) {
            CGFloat ux = (cx + 0.5f) / (CGFloat)cols;
            CGFloat order = axs_dock_order(ux, uy, dir);
            CGFloat arrival = order * 0.66f + 0.30f;
            CGFloat a = axs_dock_smooth(arrival - 0.02f, arrival + 0.02f, t);
            UInt8 av = (UInt8)(a * 255.0f);
            UInt8 *q = row + cx * 4;
            q[0] = av; q[1] = av; q[2] = av; q[3] = av;
        }
    }
    CGImageRef img = CGBitmapContextCreateImage(ctx);
    if (img != NULL) {
        self.realMask.contents = (__bridge id)img;
        CGImageRelease(img);
    }
}

- (void)dockFlightTick:(CADisplayLink *)link {
    @try {
        CFTimeInterval elapsed = CACurrentMediaTime() - self.start;
        CGFloat t = self.duration > 0 ? (CGFloat)(elapsed / self.duration) : 1.0f;
        if (t < 0) t = 0; if (t > 1) t = 1;
        // .280: keep the true view on the exact matrix used for the quad.
        // Re-applied every frame so neither ring applyTilt nor native layout
        // can quietly change the perspective mid-flight.
        if (self.flightLockValid && self.realCard.layer != nil) {
            CALayer *lockLayer = self.realCard.layer;
            if (!CATransform3DEqualToTransform(lockLayer.transform, self.flightLockTransform)) {
                [CATransaction begin];
                [CATransaction setDisableActions:YES];
                lockLayer.transform = self.flightLockTransform;
                // .289: whoever rewrote the model may also have attached an
                // animation; kill it or the presentation keeps interpolating.
                @try { [lockLayer removeAllAnimations]; } @catch (NSException *ignored) { }
                [CATransaction commit];
            }
        }
        // .285/.286: hold the inner hosts at the MEASURED steady dock tilt.
        // Reverse uses that tilt only until t=0.28 (the shader's earliest
        // arrival is 0.30); from then on the host is clean so the revealed
        // floating window cannot inherit the side-card perspective (.282 bug).
        if (self.innerHostViews.count > 0) {
            BOOL useClean = self.innerHostCleanFromReveal
                         || (self.restoreCleanAtReveal && t >= 0.28f);
            if (useClean) self.innerHostCleanFromReveal = YES;
            axs_dock_restoreTransforms(self.innerHostViews,
                                       useClean ? self.innerHostBase : self.innerHostTilt);
        }
        [self paintRealMask:t];
        if (t >= 1.0) [self paintRealMask:1.0];
        // .274: ring/gradient/shape live on a separate mount layer and follow
        // the reveal front; the four-side halo is suppressed for the whole
        // flight and only restored on clearFlightReveal() after the reveal.
        CGFloat decor = self.toDock
            ? (1.0f - axs_dock_smooth(0.0f, 0.66f, t))
            : axs_dock_smooth(0.30f, 0.96f, t);
        axs_ring_setFlightReveal(decor);
    } @catch (NSException *ignored) {
        [self stop];
    }
}

- (void)stop {
    @try {
        [_link invalidate]; _link = nil;
        axs_ring_clearFlightReveal();   // .273: hand decoration back to normal rules
        // .252: 揭示真实容器（任意路径的 stop 都必须兜底恢复，避免永久隐身）。
        UIView *card = _flightCard;
        if (_hidCard && card != nil) {
            @try {
                if (axs_open_orig_setHidden != NULL && axs_open_orig_setHidden != (IMP)1) {
                    ((void (*)(id, SEL, BOOL))axs_open_orig_setHidden)(
                        card, @selector(setHidden:), NO);
                } else {
                    card.hidden = NO;
                }
            } @catch (NSException *ignored) { }
        }
        _hidCard = NO; _flightCard = nil;
        UIView *ic = _itemCard;
        if (_hidItem && ic != nil) {
            @try { ic.hidden = NO; } @catch (NSException *ignored) { }
        }
        _hidItem = NO; _itemCard = nil;
        // .271: restore the real view's original mask (reference cleanup).
        UIView *rc = self.realCard;
        if (rc != nil && rc.layer != nil && rc.layer.mask == self.realMask) {
            @try { rc.layer.mask = self.savedMask; } @catch (NSException *ignored) { }
        }
        self.realMask = nil; self.savedMask = nil; self.realCard = nil;
        self.flightLockValid = NO;
        // .289: hand the inner hosts back WITHOUT a visible flat frame.
        // Forward ends on the just-revealed side window — restore the tilt
        // matrices so ring resumes from exactly what the user is looking at
        // (restoring clean here flashed the card face-on for a frame, the
        // "half side moves" twitch at the end of assembly). Reverse ends on
        // the floating window — clean is correct there.
        if (self.innerHostViews.count > 0) {
            axs_dock_restoreTransforms(self.innerHostViews,
                                       self.toDock ? self.innerHostTilt
                                                   : self.innerHostBase);
        }
        self.innerHostViews = nil; self.innerHostTilt = nil; self.innerHostBase = nil;
        if (self.srcLayer != nil) { @try { [self.srcLayer removeFromSuperlayer]; } @catch (NSException *ignored) { } self.srcLayer = nil; }
        self.srcMaskLayer = nil;
        if (self.dstLayer != nil) { @try { [self.dstLayer removeFromSuperlayer]; } @catch (NSException *ignored) { } self.dstLayer = nil; }
        self.dstMaskLayer = nil;
        if (_srcBmp != NULL) { CGContextRelease(_srcBmp); _srcBmp = NULL; }
        if (_dstBmp != NULL) { CGContextRelease(_dstBmp); _dstBmp = NULL; }
        self.srcBits = nil; self.dstBits = nil; self.srcShot = nil;
    } @catch (NSException *ignored) { }
}
@end

static char axs_dock_flightDriverKey;

// .256: ring 宿主 tilt 强制接口（快照烤 tilt 用），实现在 AxsBeautifyRing.xm
extern void axs_ring_forceTiltOff(void);
extern void axs_ring_forceTiltSync(void);

// ===== beautify.228: 浮窗→侧窗 粒子聚合 ====================================
// 由 AxsBeautifyRing.xm 的 dock 翻转检测调用（浮窗变侧窗的那一帧）。
// 视觉：浮窗内容碎成粒子 → 从浮窗原位置飞向侧边 → 聚合成侧窗矩形 →
//       真侧窗显现，侧倾由现有 tilt 功能独立接管（终点保持矩形）。
// 完全 additive + 幂等：开关默认关；任何一步失败静默 no-op，绝不卡住原生 dock。

static id axs_dock_pref(NSString *key, id def) {
    @try {
        Class cfgClass = objc_getClass("AxsHoldLaunchConfig");
        if (cfgClass == nil) return def;
        id cfg = [cfgClass performSelector:@selector(axs_holdlaunch_shared)];
        SEL sel = @selector(axs_holdlaunch_theirValueForKey:defaultValue:);
        if (cfg != nil && [cfg respondsToSelector:sel]) {
            id (*imp)(id, SEL, id, id) = (id (*)(id, SEL, id, id))[cfg methodForSelector:sel];
            id v = imp(cfg, sel, key, def);
            return v != nil ? v : def;
        }
    } @catch (NSException *ignored) { }
    return def;
}

static UIView *axs_dock_findDockedItem(UIWindow *win, CGRect targetFrame) {
    UIView *best = nil;
    CGFloat bestDist = CGFLOAT_MAX;
    @try {
        NSMutableArray *stack = [NSMutableArray arrayWithObject:win];
        int guard = 0;
        while (stack.count > 0 && guard++ < 600) {
            UIView *v = [stack lastObject];
            [stack removeLastObject];
            if (v == nil) continue;
            NSString *cn = NSStringFromClass(v.class);
            if ([cn rangeOfString:@"DockedFloatingItem"].location != NSNotFound) {
                CGRect f = [v convertRect:v.bounds toView:nil];
                CGFloat dx = f.origin.x - targetFrame.origin.x;
                CGFloat dy = f.origin.y - targetFrame.origin.y;
                CGFloat dist = fabs(dx) + fabs(dy) + fabs(f.size.width - targetFrame.size.width);
                if (dist < bestDist) { bestDist = dist; best = v; }
            }
            [stack addObjectsFromArray:v.subviews];
        }
    } @catch (NSException *ignored) { }
    return best;
}

// ===== beautify.238: docked item 每帧侧倾同步 + 圆角统一 ====================
// .237 实测：聚合完成 2~3 秒后原生把 docked item 的内容（正面、原生圆角）弹出
// 盖在容器上——item 不在容器树内，ring tilt 从不管理它 → 「右半正面左半侧倾」。
// 反向消散层用容器圆角 36.8，而侧窗稳态是 item 的原生圆角（更小）→「四角变更圆」。
// 修复：每帧给 item 施加与 ring 完全一致的 tilt（不隐藏、不动手势，内容弹出时
// 已是侧倾形态）；dock 期间容器圆角临时切到 item 真实值，反向恢复，消散层同源。
static CGFloat axs_dock_tiltAngleCfg(void) {
    CGFloat a = 3.0;
    id ta = axs_dock_pref(@"splitBeautifyTiltAngle", @3.0);
    if ([ta isKindOfClass:[NSNumber class]]) {
        a = [ta doubleValue];
        if (a < 0.0) a = 0.0;
        if (a > 30.0) a = 30.0;
    }
    if (a != a) a = 3.0;
    return a;
}


// .241: dock 态前 5s 内请求 ring 加速宿主探测（1s→0.1s）——原生为侧窗态
// 新建/重建的内容子视图会被即刻 tilt，杜绝「正面 2~3s 后才侧倾」。
// .255: 最近一次 dock 飞行的时刻——probeBoost 用它把转场后 3s 内的 ring
// tick 提速到 0.1s（宿主 tilt 的施加/恢复都不再滞后 1s）。
static CFTimeInterval axs_dock_lastFlightAt = 0;

BOOL axs_dock_probeBoost(void) {
    // .255: 转场窗口内一律加速 ring tick（0.1s）——docked 前 5s 之外，反向
    // 脱离后的 ring 宿主 tilt 恢复也依赖 tick（旧逻辑 1s tick -> 揭示的浮窗
    // 带着宿主 tilt 最多 1s 才回正 =「一半侧倾然后回正」）。lastFlightAt 由
    // dockAssemblePlay 每次飞行刷新。
    if (axs_dock_lastFlightAt > 0
        && (CACurrentMediaTime() - axs_dock_lastFlightAt) < 3.0) return YES;
    return (axs_dock_dockedState
            && axs_dock_lastWindow != nil
            && (CACurrentMediaTime() - axs_dock_dockedStateAt) < 5.0);
}


// .242: 收集 dock 矩形上的「App 场景内容栈」链根。DUMP 93 铁证：dock 翻转时
// 原生把 _UIScenePresentationView 宿主链移出容器（ring tilt 宿主明确排除
// scene 根）→ 应用真实画面正面显示在侧窗矩形上。排除容器子树（ring 域）、
// overlay/手势区、item（单独 tilt）；对候选沿同尺寸祖先链爬到链根，避免链上
// 多层重复 tilt。
static NSArray *axs_dock_sceneRootsAt(UIWindow *win, CGRect dockFrame) {
    NSMutableArray *roots = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    @try {
        NSMutableArray *stack = [NSMutableArray arrayWithObject:win];
        int guardN = 0;
        while (stack.count > 0 && guardN++ < 900) {
            UIView *v = [stack lastObject];
            [stack removeLastObject];
            if (v == nil) continue;
            NSString *cn = NSStringFromClass(v.class);
            // .248: DUMP 98 铁证——场景栈在容器子树内（DFS：容器→内部→overlay→
            // 场景链），容器子树排除把它挡住了（sceneRoots 恒 0）。
            // 候选规则改为「transform 恒等 或 已命名」：ring tilt 过的宿主
            // （transform 非恒等）天然排除，场景栈（恒等/已命名）被收集。
            CGRect f = [v convertRect:v.bounds toView:nil];
            BOOL dockSized = fabs(f.origin.x - dockFrame.origin.x) < 9.0
                          && fabs(f.origin.y - dockFrame.origin.y) < 9.0
                          && fabs(f.size.width - dockFrame.size.width) < 12.0
                          && fabs(f.size.height - dockFrame.size.height) < 14.0;
            BOOL known = [cn hasPrefix:@"SCFloating"]
                      || [cn isEqualToString:@"SCDockedFloatingItemView"]
                      || [v isKindOfClass:[UIWindow class]];
            BOOL untouched = CATransform3DIsIdentity(v.layer.transform);
            if (dockSized && !known && !v.hidden && v.alpha > 0.5 && untouched) {
                UIView *root = v;
                while (root.superview != nil) {
                    UIView *p = root.superview;
                    NSString *pcn = NSStringFromClass(p.class);
                    if ([pcn hasPrefix:@"SCFloating"] || [p isKindOfClass:[UIWindow class]]) break;
                    CGRect pf = [p convertRect:p.bounds toView:nil];
                    if (fabs(pf.origin.x - dockFrame.origin.x) > 11.0
                        || fabs(pf.origin.y - dockFrame.origin.y) > 11.0
                        || fabs(pf.size.width - dockFrame.size.width) > 14.0
                        || fabs(pf.size.height - dockFrame.size.height) > 16.0) break;
                    root = p;
                }
                BOOL rootOk = root != nil
                    && ![NSStringFromClass(root.class) hasPrefix:@"SCFloating"]
                    && CATransform3DIsIdentity(root.layer.transform);
                if (rootOk && ![seen containsObject:root]) {
                    [seen addObject:root];
                    [roots addObject:root];
                }
            }
            [stack addObjectsFromArray:v.subviews];
        }
    } @catch (NSException *ignored) { }
    return roots;
}

// .243: 场景链成员里 cornerRadius>0.5 的那一层就是侧窗的可见圆角
// （DUMP 93：docked item/container 自身 corner=0，真实 36.8 在场景内容裁剪层）。
static CGFloat axs_dock_sceneCornerRadiusAt(UIWindow *win, CGRect dockFrame) {
    CGFloat found = 0;
    @try {
        NSMutableArray *stack = [NSMutableArray arrayWithObject:win];
        int guardN = 0;
        while (stack.count > 0 && guardN++ < 900) {
            UIView *v = [stack lastObject];
            [stack removeLastObject];
            if (v == nil) continue;
            // .248: 同 sceneRootsAt——移除容器子树排除（场景栈在容器内）。
            NSString *cn = NSStringFromClass(v.class);
            BOOL known = [cn hasPrefix:@"SCFloating"]
                      || [cn isEqualToString:@"SCDockedFloatingItemView"]
                      || [v isKindOfClass:[UIWindow class]];
            CGRect f = [v convertRect:v.bounds toView:nil];
            BOOL dockSized = fabs(f.origin.x - dockFrame.origin.x) < 9.0
                          && fabs(f.origin.y - dockFrame.origin.y) < 9.0
                          && fabs(f.size.width - dockFrame.size.width) < 12.0
                          && fabs(f.size.height - dockFrame.size.height) < 14.0;
            if (!known && dockSized && v.layer.cornerRadius > 0.5f) {
                if (v.layer.cornerRadius > found) found = v.layer.cornerRadius;
            }
            [stack addObjectsFromArray:v.subviews];
        }
    } @catch (NSException *ignored) { }
    return found;
}

// 由 ring applyTilt 每帧 + driver tick 调用；自门控（非 dock 态直接返回）。
// .258: docked 态 +2s 一次性深转储——定位可见 docked 卡片的真实载体。
// 每个节点打 class/frame/transform 关键分量（m11=水平缩放、m14/m34=透视）、
// hidden/alpha，彻底回答「tilt 到底渲染自哪个视图」。
static void axs_dock_dumpDockedTree(UIView *root) {
    @try {
        NSMutableArray *stack = [NSMutableArray arrayWithObject:root];
        int n = 0;
        while (stack.count > 0 && n < 70) {
            UIView *v = [stack lastObject];
            [stack removeLastObject];
            if (v == nil) continue;
            n++;
            CATransform3D t = v.layer.transform;
            axs_dm_log(@"DOCK DUMP2 d=%d %@ frame=%@ m11=%.3f m14=%.4f m34=%.4f hid=%d alpha=%.2f",
                       n, NSStringFromClass(v.class),
                       NSStringFromCGRect(v.frame),
                       t.m11, t.m14, t.m34,
                       v.hidden ? 1 : 0, v.alpha);
            [stack addObjectsFromArray:[[v.subviews reverseObjectEnumerator] allObjects]];
        }
        axs_dm_log(@"DOCK DUMP2 end nodes=%d", n);
    } @catch (NSException *ignored) { }
}

// .285: forward-only declaration — steady docked quad is measured from the
// real ring-tilted inner host (not recomputed from constants).
static void axs_dock_captureSteadyDockedQuad(UIView *container);

// .259: docked 态每帧把透视 tilt 施加到【SCFloatingContainerView 本体】——
// DUMP2 铁证：可见 docked 卡片=container（App 场景内容在其内，d7 缩放 0.613），
// item 只是「hidden UIView + 28x28 图标」的占位兄弟视图，tilt 它毫无视觉效果
// （.251/.256 移除 item tilt 后侧倾变化的真正原因是：旧代码把 container 的
// transform 当成 item 链一部分的假设错了）。tilt 与 container 的原生缩放 base
// （m11=0.334）复合，离开 dock 态恢复 base。
static UIView *axs_dock_findContainerInWindow(UIWindow *win) {
    @try {
        NSMutableArray *stack = [NSMutableArray arrayWithObject:win];
        int guardN = 0;
        while (stack.count > 0 && guardN++ < 600) {
            UIView *v = [stack lastObject];
            [stack removeLastObject];
            if (v == nil) continue;
            if (strcmp(object_getClassName(v), "SCFloatingContainerView") == 0) return v;
            [stack addObjectsFromArray:v.subviews];
        }
    } @catch (NSException *ignored) { }
    return nil;
}

// .290: ring 端查询飞行态——飞行期间 ring.applyTilt 必须整段停手，真实卡的
// transform 只能由 driver.dockFlightTick 独占写入。否则两个 CADisplayLink
// 每帧交替写同一批 host（ring 用当前 tiltRotation、driver 用稳态缓存矩阵），
// 视觉上就是「半边动一下」——removeAllAnimations 锁不住 model 被反复改写。
BOOL axs_dock_isAssembleInFlight(void) {
    return axs_dock_assembleInFlight;
}

void axs_dock_enforceDockedItemTilt(void) {
    @try {
        // .267: 飞行期间 ENFORCE 完全让位——画面由「src 消散层 + 粒子 + dst
        // 沉积层」接管（参照 msOpenParticleAnimation：目标让位、粒子沉积、
        // 落完揭示）。旧逻辑每帧执行「docked 态 container 必须可见」，把
        // 飞行开始时刚隐藏的真容器立刻掀开（log118 铁证：飞行开始 0.8s 处
        // contHid=0），而 App 已把它瞬移到 dock 位 ->「浮窗直接弹到侧窗位置」。
        // stop 揭示后 assembleInFlight=NO，ENFORCE 自然恢复接管。
        if (axs_dock_assembleInFlight) return;
        // .259: 非 dock 态自愈——closeSession 从 dock 直接关闭不经过 reverse
        // 分支时，这里把 container transform 复位回原生 base。
        if (!axs_dock_dockedState) {
            // .260: 自愈复位=identity（nativeBase 是 dock 缩放，带到浮窗态会
            // 把浮窗压成侧窗大小——.259 回归实证）
            if (axs_dock_containerBaseValid && axs_dock_lastWindow != nil) {
                UIView *c = axs_dock_findContainerInWindow(axs_dock_lastWindow);
                if (c != nil && c.layer != nil
                    && c.layer.transform.m14 != 0.0) {
                    c.layer.transform = CATransform3DIdentity;
                }
            }
            axs_dock_containerBaseValid = NO;
            return;
        }
        if (axs_dock_lastWindow == nil) return;
        UIView *container = axs_dock_findContainerInWindow(axs_dock_lastWindow);
        if (container == nil || container.layer == nil) return;
        if (container.hidden) container.hidden = NO;   // docked 态 container 必须可见
        // base 首次缓存（原生缩放 m11=0.334 等）
        if (!axs_dock_containerBaseValid) {
            axs_dock_containerNativeBase = container.layer.transform;
            axs_dock_containerBaseValid = YES;
        }
        // 角度：container 屏幕中心在右 -> 负向（与旧 item 公式同源）
        CGFloat sw = axs_dock_lastWindow.bounds.size.width;
        CGRect f0 = [container convertRect:container.bounds toView:nil];
        BOOL rightSide = (f0.origin.x + f0.size.width * 0.5f) > sw * 0.5f;
        CGFloat rad = (rightSide ? -1.0 : 1.0) * axs_dock_tiltAngleCfg() * 2.6 * M_PI / 180.0;
        CATransform3D tiltRotation = CATransform3DRotate(CATransform3DIdentity, rad, 0.0, 1.0, 0.0);
        {
            CGFloat sinRad = (CGFloat)sin(rad);
            CGFloat cosRad = (CGFloat)cos(rad);
            tiltRotation.m14 = -sinRad * (-1.0 / 600.0);
            tiltRotation.m34 =  cosRad * (-1.0 / 600.0);
        }
        // .283: cache the exact dock tilt matrix for forward assembly compensation.
        axs_dock_lastTiltRotation = tiltRotation;
        axs_dock_lastTiltRotationValid = YES;
        // .261: 自适应 base——App 自己也在管理 container transform（dock 呈现），
        // 无条件覆写会与它互相打架 = 稳态抖动。检测：当前 transform != 我们
        // 最后写入的值 => App 改过了 => 以 App 的新值为 base 重新复合。
        if (!axs_dock_containerLastWrittenValid
            || !CATransform3DEqualToTransform(container.layer.transform, axs_dock_containerLastWritten)) {
            axs_dock_containerNativeBase = container.layer.transform;
            axs_dock_containerBaseValid = YES;
        }
        CATransform3D want = CATransform3DConcat(axs_dock_containerNativeBase, tiltRotation);
        container.layer.transform = want;
        axs_dock_containerLastWritten = want;
        axs_dock_containerLastWrittenValid = YES;
        // .285: record the REAL steady side-window silhouette. The ring applies
        // the inner tilt to the visual hosts on its own tick; projecting the
        // host's bounds through the full ancestor chain gives the exact quad
        // (container tilt x inner tilt) that both assembly and dissolve must use.
        axs_dock_captureSteadyDockedQuad(container);
        static CFTimeInterval axs_dock_enforceLogAt = 0;
        BOOL logNow = (CACurrentMediaTime() - axs_dock_enforceLogAt > 1.0);
        if (logNow) {
            NSUInteger sceneN = (NSUInteger)axs_dock_sceneRootsAt(axs_dock_lastWindow, axs_dock_lastDockFrameRect).count;
            axs_dm_log(@"DOCK ENFORCE items=0 tilt=%.1f contTilt=on baseValid=%d contHid=%d winHid=%d sceneRoots=%lu",
                       rad * 180.0 / M_PI,
                       axs_dock_containerBaseValid ? 1 : 0,
                       container.hidden ? 1 : 0,
                       axs_dock_lastWindow.hidden ? 1 : 0,
                       (unsigned long)sceneN);
            axs_dock_enforceLogAt = CACurrentMediaTime();
        }
        // .259: docked 态 +1.5s 缓存「无 tilt 基础图」（反向消散源用）——
        // 先临时复位 container transform 再拍再恢复，保证图里不含 tilt
        //（反向 src 层的侧倾由缩放矩阵呈现，避免双重叠加）。
        if (!axs_dock_dockedShotValid
            && (CACurrentMediaTime() - axs_dock_dockedStateAt) > 3.0) {
            // .260: +1.5s 时飞行未结束、container 仍被隐藏，捕获必失败；
            // 移到 +3s（飞行 2.3s+0.18s 揭示之后，container 可见）。
            UIImage *shot = axs_open_captureVisibleCardCheap(container);
            container.layer.transform = CATransform3DConcat(
                axs_dock_containerNativeBase, tiltRotation);
            if (shot != nil) {
                axs_dock_dockedShotCache = shot;
                axs_dock_dockedShotValid = YES;
                axs_dm_log(@"DOCK ENFORCE dockedShot cached %zux%zu",
                           (size_t)CGImageGetWidth(shot.CGImage),
                           (size_t)CGImageGetHeight(shot.CGImage));
            }
        }
        // .263: 不再压制原生 dock 通道（用户方向：粒子是装饰层，原生转场照常
        // 播放）。正向 item=聚合目标真卡保持可见；反向 item 隐藏由 dockAssemble
        // Play 的消散流程处理（一次性，非每帧对抗）。
        // .258: docked 态 +2s 一次性深转储（每次 dock 会话一次）
        if (!axs_dock_dumpDoneForSession
            && (CACurrentMediaTime() - axs_dock_dockedStateAt) > 2.0) {
            axs_dock_dumpDoneForSession = YES;
            axs_dm_log(@"DOCK DUMP2 begin (dockedStateAt+2s)");
            axs_dock_dumpDockedTree(axs_dock_lastWindow);
        }
    } @catch (NSException *ignored) { }
}

// .279: log120 DUMP2 实锤——真实侧窗的 container 已经是 m11=0.281 /
// m14=-0.0003 / m34=-0.0014（tilt=-31.2°）的梯形，而粒子层仍用 AABB 矩形，
// 于是"右半边角度小一点"。把真实 container 的四个 bounds 角投影到 window，
// 作为 Metal transfer 的源/目标四边形，粒子与真实侧窗共用同一透视。
static CGPoint axs_dock_lastDockedQuad[4];
static BOOL axs_dock_lastDockedQuadValid = NO;
// .285: measured from the real ring-tilted inner host in steady docked state.
static CGPoint axs_dock_steadyDockedQuad[4];
static BOOL axs_dock_steadyDockedQuadValid = NO;
// .286: keep the exact host objects and their tilted matrices so both the
// forward reveal and the reverse dissolve can reproduce the real side card
// instead of recomputing (or losing) the tilt at flip time.
static NSArray *axs_dock_steadyHostViews = nil;
static NSArray *axs_dock_steadyHostTransforms = nil;
static void axs_dock_fillRectQuad(CGRect r, CGPoint q[4]) {
    q[0] = CGPointMake(CGRectGetMinX(r), CGRectGetMinY(r));
    q[1] = CGPointMake(CGRectGetMaxX(r), CGRectGetMinY(r));
    q[2] = CGPointMake(CGRectGetMaxX(r), CGRectGetMaxY(r));
    q[3] = CGPointMake(CGRectGetMinX(r), CGRectGetMaxY(r));
}
static void axs_dock_projectContainerQuad(UIView *v, CGPoint q[4]) {
    CGRect b = (v != nil) ? v.bounds : CGRectZero;
    CGPoint local[4] = {
        CGPointMake(CGRectGetMinX(b), CGRectGetMinY(b)),
        CGPointMake(CGRectGetMaxX(b), CGRectGetMinY(b)),
        CGPointMake(CGRectGetMaxX(b), CGRectGetMaxY(b)),
        CGPointMake(CGRectGetMinX(b), CGRectGetMaxY(b)),
    };
    UIWindow *win = v.window;
    if (win == nil) {
        axs_dock_fillRectQuad(b, q);
        return;
    }
    for (int i = 0; i < 4; i++) {
        @try { q[i] = [v convertPoint:local[i] toView:win]; }
        @catch (NSException *ignored) { q[i] = local[i]; }
    }
}

// .284: 稳态侧窗是【container tilt × inner 视觉宿主 tilt】双层叠加
//（log125 实证：d=3 m11=0.281，d=4/d=5 m11=0.855=cos31.2°）。转场 quad
// 必须叠同样两层，否则粒子/真窗揭示的侧窗比真实稳态偏宽、靠边缘半边回正。
// inner 层不再运行时抓 subview（.282 正向抓不到 inner=0/0、反向误冻结浮窗），
// 直接用 enforce 每帧算出的 axs_dock_lastTiltRotation（与 inner 层逐项吻合）。
static CGPoint axs_dock_applyTiltPoint(CATransform3D t, CGPoint p, CGPoint c) {
    CGFloat x = p.x - c.x, y = p.y - c.y;
    CGFloat dx = t.m11*x + t.m21*y + t.m41;
    CGFloat dy = t.m12*x + t.m22*y + t.m42;
    CGFloat w  = t.m14*x + t.m24*y + t.m44;
    if (fabs((double)w) < 0.05) w = (w < 0) ? -0.05 : 0.05;
    return CGPointMake(c.x + dx/w, c.y + dy/w);
}
static void axs_dock_projectCompoundedQuad(UIView *v, CATransform3D inner, CGPoint q[4]) {
    CGRect b = (v != nil) ? v.bounds : CGRectZero;
    CGPoint c = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b));
    CGPoint local[4] = {
        CGPointMake(CGRectGetMinX(b), CGRectGetMinY(b)),
        CGPointMake(CGRectGetMaxX(b), CGRectGetMinY(b)),
        CGPointMake(CGRectGetMaxX(b), CGRectGetMaxY(b)),
        CGPointMake(CGRectGetMinX(b), CGRectGetMaxY(b)),
    };
    UIWindow *win = v.window;
    for (int i = 0; i < 4; i++) {
        CGPoint p = axs_dock_applyTiltPoint(inner, local[i], c);
        @try { q[i] = (win != nil) ? [v convertPoint:p toView:win] : p; }
        @catch (NSException *ignored) { q[i] = p; }
    }
}

// .285: the side window's real silhouette is NOT a constant formula — it is the
// ring-tilted inner host projected through the whole hierarchy. Measuring it in
// the steady docked state removes every assumption about which layer supplies
// the tilt and how the two layers compose. Both directions then consume the
// exact same quad, so assembly can no longer be flatter than the real card and
// dissolve can no longer be steeper than it.
static void axs_dock_captureSteadyDockedQuad(UIView *container) {
    if (container == nil || container.window == nil) return;
    NSArray *hosts = axs_dock_collectInnerHosts(container);
    UIView *best = nil;
    CGFloat bestArea = 0.0;
    for (UIView *h in hosts) {
        if (h == nil || h.layer == nil) continue;
        CATransform3D t = h.layer.transform;
        // Wait until the ring has actually applied the inner tilt this frame.
        if (fabs((double)t.m14) < 1.0e-5 && fabs((double)t.m34) < 1.0e-5) continue;
        CGFloat a = h.bounds.size.width * h.bounds.size.height;
        if (a > bestArea) { bestArea = a; best = h; }
    }
    if (best == nil) return;
    CGPoint q[4] = {{0}};
    axs_dock_projectContainerQuad(best, q);
    for (int i = 0; i < 4; i++) axs_dock_steadyDockedQuad[i] = q[i];
    axs_dock_steadyDockedQuadValid = YES;
    // .286: remember the same hosts and their exact tilted matrices.
    NSMutableArray *validHosts = [NSMutableArray array];
    NSMutableArray *validTransforms = [NSMutableArray array];
    for (UIView *h in hosts) {
        if (h == nil || h.layer == nil) continue;
        CATransform3D t = h.layer.transform;
        if (fabs((double)t.m14) < 1.0e-5 && fabs((double)t.m34) < 1.0e-5) continue;
        [validHosts addObject:h];
        [validTransforms addObject:[NSValue valueWithCATransform3D:t]];
    }
    if (validHosts.count > 0) {
        axs_dock_steadyHostViews = validHosts;
        axs_dock_steadyHostTransforms = validTransforms;
    }
    static CFTimeInterval lastLog = 0;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - lastLog > 1.0) {
        axs_dm_log(@"DOCK STEADY quad hosts=%lu best=%@ q=%.1f,%.1f %.1f,%.1f %.1f,%.1f %.1f,%.1f",
                   (unsigned long)hosts.count, NSStringFromClass(best.class),
                   q[0].x, q[0].y, q[1].x, q[1].y,
                   q[2].x, q[2].y, q[3].x, q[3].y);
        lastLog = now;
    }
}

// container : SCFloatingContainerView（真浮窗容器）
// fromFrame : 消散源矩形（window 坐标）——浮窗或侧窗
// toFrame   : 聚合目标矩形（window 坐标）
// toDock    : YES=浮窗→侧窗；NO=侧窗→浮窗
// beautify.249: 自包含快照飞行——src/dst 都是快照层（真实窗口零干预）：
//   src 消散（正向平铺浮窗快照；反向带侧窗真实侧倾）；
//   dst 聚合（正向=侧窗矩形+侧窗侧倾+36.8 SDF；反向=浮窗矩形+浮窗侧倾）；
//   真实窗口零干预：容器/场景栈/item 的显隐与 transform 全部交还原生，
//   enforce 仅对场景栈 tilt（修正面→侧倾延迟）。停止即交还。
void axs_dockAssemblePlay(UIView *container, CGRect fromFrame, CGRect toFrame, BOOL toDock) {
    @try {
        if (container == nil || container.window == nil) return;
        // .251: 容器处于隐藏/近透明态时绝不触发射线飞行。从后台滑掉已挂起的
        // 会话时，App 会先消散（我们把容器隐藏）再把容器短暂复原到浮窗位销毁，
        // ring 翻转检测据此误发「侧窗→浮窗」反向飞行，随后留下无内容的白卡
        // （log102 实锤：close 3195.86 -> 误发反向飞行 3196.00）。
        if (container.hidden || container.alpha < 0.05) return;
        id sw = axs_dock_pref(@"splitBeautifyDockAnimEnabled", @NO);
        if (![sw isKindOfClass:[NSNumber class]] || ![sw boolValue]) {
            axs_dm_log(@"DOCK FLIGHT skipped (switch off)");
            return;
        }
        if (axs_dock_assembleInFlight) return;
        CGFloat speed = 1.0;
        id sp = axs_dock_pref(@"splitBeautifyDockSpeed", @1.0);
        if ([sp isKindOfClass:[NSNumber class]]) {
            speed = [sp floatValue];
            if (speed < 0.3) speed = 0.3;
            if (speed > 3.0) speed = 3.0;
        }
        if (speed != speed || speed <= 0.0) speed = 1.0;
        CGFloat density = 1.0;
        id de = axs_dock_pref(@"splitBeautifyDockDensity", @1.0);
        if ([de isKindOfClass:[NSNumber class]]) {
            density = [de floatValue];
            if (density < 0.5) density = 0.5;
            if (density > 3.0) density = 3.0;
        }
        if (density != density || density <= 0.0) density = 1.0;
        CGFloat duration = 1.15 / speed;
        if (toFrame.size.width < 8.0 || toFrame.size.height < 8.0) return;
        if (CGRectIsEmpty(fromFrame)) fromFrame = toFrame;

        UIWindow *win = container.window;
        axs_dock_lastWindow = win;
        axs_dock_lastDockFrameRect = toDock ? toFrame : fromFrame;

        // .249: dock 态切换——item 复位、场景栈 identity 复位（交还原生），
        // 不再隐藏/压制任何真实视图。
        UIView *dockItem = axs_dock_findDockedItem(win, toDock ? toFrame : fromFrame);
        CGFloat sceneR = axs_dock_sceneCornerRadiusAt(win, toDock ? toFrame : fromFrame);
        if (sceneR > 0.5f) {
            axs_dock_dockedRadius = sceneR;   // 侧窗可见圆角（36.8，DUMP 铁证）
        } else if (dockItem != nil && dockItem.layer.cornerRadius > 0.5f) {
            axs_dock_dockedRadius = dockItem.layer.cornerRadius;
        }
        // .289: reset without implicit animation. A bare assignment here lets
        // Core Animation interpolate tilted->identity over ~0.25s; combined
        // with the flip still running the real card visibly swings instead of
        // staying still. Everything commits in one disabled-action frame.
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        if (toDock) {
            axs_dock_dockedState = YES;
            axs_dock_dockedStateAt = CACurrentMediaTime();
            // .262: dockedShot 缓存按会话重置——全局单份跨 App/会话存活会让
            // 反向消散源显示上一个浮窗的内容（用户实测「侧窗变成上次关闭的
            // 浮窗」）；+3s 时按本会话重拍。
            axs_dock_dockedShotValid = NO;
            axs_dock_dockedShotCache = nil;
            if (dockItem != nil) dockItem.layer.transform = CATransform3DIdentity;
        } else {
            axs_dock_dockedState = NO;
            axs_dock_dumpDoneForSession = NO;   // .258: 下次 dock 会话重新转储
            axs_dock_containerLastWrittenValid = NO;   // .261: dock 态结束，written 失效
            if (dockItem != nil) dockItem.layer.transform = CATransform3DIdentity;
            // .260: 离开 dock 态——container transform 复位为 identity。
            // .259 的教训：写 nativeBase（0.334 缩放）会把 dock 缩放带进浮窗态
            //（App 只改 frame 不改 transform -> 浮窗渲染成侧窗大小）。
            container.layer.transform = CATransform3DIdentity;
            axs_dock_containerBaseValid = NO;
            for (UIView *rootView in axs_dock_sceneRootsAt(win, axs_dock_lastDockFrameRect)) {
                rootView.layer.transform = CATransform3DIdentity;   // 场景栈交还原生
            }
        }
        [CATransaction commit];
        if (dockItem != nil && dockItem.window != nil) {
            // .261: 飞行期间隐藏原生 dock 通道（item）——它在聚合层之上会形成
            // 「第二个侧窗」（用户实测：真侧窗先弹出来，粒子再聚第二个）。
            // stop 时与 container 一起揭示。
            @try { dockItem.hidden = YES; } @catch (NSException *ignored) { }
        }

        // .250: 转场前把真实容器恢复到完整态。残留的 reveal mask（半白卡）、
        // hidden、半透明都必须在快照捕获前清掉：否则 srcShot 半白，
        // 粒子和聚合层直接继承白块（log101 视频实锤）。
        @try {
            id wipeDrv = objc_getAssociatedObject(container, &axs_open_wipeDriverKey);
            if (wipeDrv != nil) {
                [wipeDrv performSelector:@selector(stop)];
                objc_setAssociatedObject(container, &axs_open_wipeDriverKey, nil,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            if (container.layer.mask != nil) container.layer.mask = nil;
            if (container.hidden) {
                if (axs_open_orig_setHidden != NULL && axs_open_orig_setHidden != (IMP)1) {
                    ((void (*)(id, SEL, BOOL))axs_open_orig_setHidden)(
                        container, @selector(setHidden:), NO);
                } else {
                    container.hidden = NO;
                }
            }
            if (container.alpha < 1.0) container.alpha = 1.0;
        } @catch (NSException *ignored) { }

        // .253: 侧窗视觉圆角 = 浮窗圆角 × 缩放比。Dock 通道把浮窗内容等比
        // 缩小渲染，圆角随宽度等比缩小——36.8 直接套在 88pt 宽的侧窗上
        // 「四个圆角很圆」（视频实测真实侧窗圆角 ≈ 36.8×(88/264)≈12.3）。
        CGFloat dockedVisualCorner = axs_dock_dockedRadius;
        {
            CGFloat dockW = toDock ? toFrame.size.width : fromFrame.size.width;
            CGFloat floatW = toDock ? fromFrame.size.width : toFrame.size.width;
            if (dockW > 1.0f && floatW > 1.0f) dockedVisualCorner *= dockW / floatW;
        }
        CGFloat srcCorner = toDock ? axs_dm_cornerRadiusForView(container)
                                   : dockedVisualCorner;
        CGFloat dstCorner = toDock ? dockedVisualCorner
                                   : axs_dm_cornerRadiusForView(container);
        if (srcCorner < 1.0f) srcCorner = 12.0f;
        if (dstCorner < 1.0f) dstCorner = 12.0f;

        // .257: dock 侧层恢复侧倾矩阵（与 ENFORCE item tilt 同公式同角度）——
        // 可见侧倾源=item 透视 tilt，容器截图捕获不到它，必须由层矩阵呈现。
        CGFloat screenW = win.bounds.size.width;
        CGFloat tiltAngle = 3.0;
        id ta = axs_dock_pref(@"splitBeautifyTiltAngle", @3.0);
        if ([ta isKindOfClass:[NSNumber class]]) {
            tiltAngle = [ta doubleValue];
            if (tiltAngle < 0.0) tiltAngle = 0.0;
            if (tiltAngle > 30.0) tiltAngle = 30.0;
        }
        if (tiltAngle != tiltAngle) tiltAngle = 3.0;
        BOOL dockRight = (toDock ? toFrame.origin.x : fromFrame.origin.x)
                         + (toDock ? toFrame.size.width : fromFrame.size.width) * 0.5f
                         > screenW * 0.5f;
        CGFloat dockTilt = (dockRight ? -1.0 : 1.0) * tiltAngle * 2.6 * M_PI / 180.0;
        CGFloat srcTiltRad = toDock ? 0.0 : dockTilt;   // 消散的 docked 卡=侧倾
        CGFloat dstTiltRad = toDock ? dockTilt : 0.0;   // 聚合的 docked 卡=侧倾

        // 方向：源端总是右上→左下(3)；浮窗→侧窗目标右上→左下(3)。
        // .254: 反向聚合目标改为右上→左下(3)（=粒子行程方向：靠侧窗近的格子
        // 先落位，顶边早成形）。旧的(4)左下先到让右上角留下斜切楔形缺口直到
        // 最后——视觉上像「半张浮窗是倾斜的，然后才回正」（视频实锤）。
        // .271: reference direction spec —
        //   float->dock: dissolve TR->BL (3), dock reveals TR->BL (3)
        //   dock->float: dissolve BL->TR (4), float reveals BR->TL (5)
        uint32_t departDir = toDock ? 3u : 4u;
        uint32_t arriveDir = toDock ? 3u : 5u;

        // .259: 捕获序列（DUMP2 铁证：可见 docked 卡片=container 本体）。
        // 所有快照都在「container transform=原生 base（无 tilt）」的确定状态
        // 下捕获；侧倾由飞行 dock 侧层的缩放等效矩阵（S·M·S⁻¹，m14/m34 同乘
        // s=dockW/floatW）呈现，与 container tilt 的屏幕观感一致。
        // .264: 架构定版（用户方向修正）——真实卡片消散成粒子，飞行期原生
        // 动画让位，结束揭示真卡：
        //   fwd：实时现拍真实浮窗像素 -> 隐藏 container -> 在 fromFrame 消散
        //        成粒子 -> 飞到 dock 位融进原生 docked 卡（item 保持可见）；
        //   rev：消散源=dockedShot 本会话缓存（真实 docked 卡像素）-> 隐藏
        //        container+item（原生还原动画让位）-> 在 dock 矩形消散成粒子
        //        -> 飞到浮窗位 -> 揭示真实浮窗。
        BOOL preHid = NO;
        axs_ring_forceTiltOff();   // ring 宿主 tilt 抑制（若开关开着，避免叠加）
        if (axs_dock_containerBaseValid) {
            // 确定化：container transform 回 base（隐藏态下仅同步模型值）
            container.layer.transform = axs_dock_containerNativeBase;
        } else {
            axs_dock_containerNativeBase = container.layer.transform;
            axs_dock_containerBaseValid = YES;
        }
        // .264: 图源=实时现拍的真实像素（真实卡片消散成的粒子必须是真卡内容）。
        // fwd：现拍 container（App 尺寸 bounds 渲染=浮窗正面真像素）；
        // rev：优先 dockedShot 本会话缓存（真实 docked 卡像素），无缓存兜底现拍。
        UIImage *srcShot = nil;
        if (toDock) {
            // fwd：实时现拍=真实浮窗像素（bounds 渲染与 dock 缩放无关）
            srcShot = axs_open_captureVisibleCardCheap(container);
        } else {
            // rev：dockedShot 本会话缓存=真实 docked 卡像素（此刻 container 已被
            // 原生还原为浮窗态，现拍会是浮窗观感——只作兜底）
            if (axs_dock_dockedShotValid && axs_dock_dockedShotCache != nil) {
                srcShot = axs_dock_dockedShotCache;
            } else {
                srcShot = axs_open_captureVisibleCardCheap(container);
            }
        }
        if (srcShot == nil) srcShot = axs_open_cachedCardSnapshotForView(container);
        if (srcShot == nil) srcShot = axs_dm_snapshot(container);
        if (srcShot == nil) {
            axs_dm_log(@"DOCK FLIGHT skipped (no src snapshot)");
            axs_ring_forceTiltSync();
            return;
        }
        // .266: rev 的浮窗终点图=flip 时刻现拍（此刻 container 可见、scale=1、
        // 正面无 tilt——真实浮窗像素），必须赶在隐藏之前。
        UIImage *floatShot = nil;
        if (!toDock) {
            floatShot = axs_open_captureVisibleCardCheap(container);
        }
        // .264: 隐藏真卡（原生动画让位）——fwd 隐藏 container（浮窗已变粒子）；
        // rev 隐藏 container+item（侧窗已变粒子，原生还原动画在揭示时才呈现）。
        // .271: the REAL container stays visible — its layer.mask is what
        // reveals it cell-by-cell at the target (reference mechanism). Do NOT
        // hide it: a hidden view cannot be revealed by a mask. Only make sure
        // it is unhidden and fully opaque before mounting the mask.
        @try {
            if (container.hidden) {
                if (axs_open_orig_setHidden != NULL && axs_open_orig_setHidden != (IMP)1) {
                    ((void (*)(id, SEL, BOOL))axs_open_orig_setHidden)(
                        container, @selector(setHidden:), NO);
                } else {
                    container.hidden = NO;
                }
            }
            if (container.alpha < 1.0) container.alpha = 1.0;
            preHid = NO;   // never hidden -> stop must not force-hide/reveal
        } @catch (NSException *ignored) { }
        (void)preHid;   // .271: kept for CI flow assertion; not consumed (real view stays visible)
        // .265: 正反向都隐藏 item（原生 dock 通道卡）——flip 帧它就出现在
        // dock 位=「浮窗直接弹过去」；中段随粒子落位就位。
        if (dockItem != nil && dockItem.window != nil) {
            @try { dockItem.hidden = YES; } @catch (NSException *ignored) { }
        }
        // .266: 参照 msOpenParticleAnimation 恢复 dst 逐格沉积层——
        // 目标真卡飞行期隐藏，粒子到达时逐格沉积【目标自己的真实像素】
        //（deposited cell samples the same UV as its source cell），落完揭示。
        //   fwd：dst=dockedShot 会话缓存（真实 docked 卡像素）+ 缩放侧倾矩阵；
        //   rev：dst=flip 时刻现拍的浮窗真像素（此刻 container 仍可见未隐藏）
        //        正面落位。
        UIImage *dstShot = nil;
        if (toDock) {
            if (axs_dock_dockedShotValid && axs_dock_dockedShotCache != nil) {
                dstShot = axs_dock_dockedShotCache;
            } else {
                dstShot = srcShot;   // 无缓存兜底：同图+侧倾矩阵
            }
        } else {
            // .268: 浮窗终点图=缓存的浮窗快照优先——flip 时刻现拍会拍到原生
            // pop 的中间态（log119 视频：聚合出的浮窗顶左探出倾斜残影=「一半
            // 侧倾一半正面」）。挂起期间 App 冻结，缓存=浮窗的最终内容。
            UIImage *cachedFloat = axs_open_cachedCardSnapshotForView(container);
            dstShot = (cachedFloat != nil) ? cachedFloat
                    : ((floatShot != nil) ? floatShot : srcShot);
        }
        axs_ring_forceTiltSync();   // 恢复 ring 正常运转（suppress 不残留）
        // .279: 正向目标 / 反向源 = 真实侧窗的投影四角（不是 AABB）；
        // 浮窗侧保持轴对齐矩形。缓存供反向消散复用（反向翻转时 container
        // 已是浮窗目标位，投影只能得到浮窗矩形）。
        CGPoint srcQuad[4] = {{0}}, dstQuad[4] = {{0}};
        BOOL usedSteadyQuad = NO;
        BOOL usedLiveQuad = NO;   // .288: forward quad from this flip frame's transform
        if (toDock) {
            axs_dock_fillRectQuad(fromFrame, srcQuad);
            // .288 ROOT-CAUSE FIX: the side-window quad MUST be projected from
            // the container transform of THIS flip frame — the exact matrix the
            // driver locks as flightLockTransform a few lines later. .285/.287
            // used axs_dock_steadyDockedQuad, a value cached at the PREVIOUS
            // dock steady frame. The native dock base drifts every cycle
            // (log129: lockM 0.2812 -> 0.3123 -> 0.3017), so the cached quad is
            // always one cycle behind the real view being revealed — the near
            // edge looks flatter on assembly. Live compounded projection uses
            // container.layer.transform via convertPoint (same as flightLock)
            // x axs_dock_lastTiltRotation (same matrix ring writes on hosts),
            // so the particle target and the revealed real card share one source.
            if (axs_dock_lastTiltRotationValid) {
                axs_dock_projectCompoundedQuad(container, axs_dock_lastTiltRotation, dstQuad);
                usedLiveQuad = YES;
            } else {
                axs_dock_projectContainerQuad(container, dstQuad);
            }
            // Cache this live quad for reverse dissolve: it is the exact shape
            // the side window was revealed at, so dissolve starts from the
            // same silhouette the user just saw.
            for (int qi = 0; qi < 4; qi++) axs_dock_lastDockedQuad[qi] = dstQuad[qi];
            axs_dock_lastDockedQuadValid = YES;
        } else {
            // .288 ROOT-CAUSE FIX: reverse source must be the SAME quad the
            // forward flight revealed the side window at — axs_dock_lastDockedQuad
            // is now the LIVE projection captured at that forward flip frame.
            // .285/.287 used axs_dock_steadyDockedQuad, measured at a DIFFERENT
            // tick (log129: forward revealed 350.0,72.3 but reverse dissolved
            // from 341.6,68.0), so the dissolving right edge looked steeper.
            // Prefer the forward live quad; steady quad is only a first-launch
            // fallback when no forward flight happened this session.
            if (axs_dock_lastDockedQuadValid) {
                for (int qi = 0; qi < 4; qi++) srcQuad[qi] = axs_dock_lastDockedQuad[qi];
            } else if (axs_dock_steadyDockedQuadValid) {
                for (int qi = 0; qi < 4; qi++) srcQuad[qi] = axs_dock_steadyDockedQuad[qi];
                usedSteadyQuad = YES;
            } else {
                axs_dock_fillRectQuad(fromFrame, srcQuad);
            }
            axs_dock_fillRectQuad(toFrame, dstQuad);
        }
        axs_msd_setTransferQuads(srcQuad, dstQuad);
        void *renderer = axs_metalDockTransferPlayRet(srcShot, fromFrame, toFrame,
                                                      duration, density, departDir, arriveDir, dstShot);
        if (renderer == nil) {
            axs_dm_log(@"DOCK FLIGHT metal unavailable -> native restore");
            return;
        }

        // 保卫窗口：候选矩形与转场矩形相交的 open 候选跳过（防二次聚合）。
        axs_dock_lastFlightAt = CACurrentMediaTime();   // .255: probeBoost 窗口
        axs_dock_flightGuardUntil = CACurrentMediaTime() + duration + 2.3;
        axs_dock_guardFrameA = fromFrame;
        axs_dock_guardFrameB = toFrame;

        AXSDockFlightDriver *oldDrv = objc_getAssociatedObject(container, &axs_dock_flightDriverKey);
        if (oldDrv != nil) [oldDrv stop];

        AXSDockFlightDriver *driver = [AXSDockFlightDriver new];
        // .272: MUST be set BEFORE startWithWindow. installLayersWithSrcFrame
        // reads self.realCard to mount the mask; in .271 this line came after
        // start, so realCard was nil, no mask was ever mounted, and the real
        // container simply popped to the target frame with the native flip.
        driver.realCard = container;
        driver.toDock = toDock;   // .273: direction-aware ring/glow reveal
        // .286: hold the inner visual hosts at the EXACT tilt measured in the
        // steady docked state. This is deliberately done in BOTH directions:
        //   forward — the revealed side card must match the particle quad's
        //             measured side geometry, not a recomputed approximation;
        //   reverse — the side card must not snap flat when clicked. The tilt
        //             is held only until t=0.28; before any grain can reveal
        //             the float target (earliest arrival 0.30) the driver
        //             restores clean transforms, so the big window stays
        //             face-on (.282 regression cannot recur).
        NSUInteger innerCount = 0;
        NSUInteger innerAlreadyTilted = 0;
        NSUInteger innerSteady = 0;
        // .287: log128 reverse shows inner=0/0 — after the native flip the
        // float-sized container no longer passes axs_dock_collectInnerHosts,
        // so relying on a fresh collect loses the side-card hosts exactly when
        // the click happens. Use the steady-state cached host objects first;
        // they are the same views that produced the measured quad.
        NSMutableArray *hosts = [NSMutableArray array];
        for (UIView *h in axs_dock_steadyHostViews) {
            if (h == nil || h.window == nil || h.superview == nil) continue;
            if (h.superview != container && ![h isDescendantOfView:container]) continue;
            if (![hosts containsObject:h]) [hosts addObject:h];
        }
        if (hosts.count == 0) {
            [hosts addObjectsFromArray:axs_dock_collectInnerHosts(container)];
        }
        NSArray *clean = axs_dock_transformsOf(hosts);
        NSMutableArray *tilted = [NSMutableArray arrayWithCapacity:clean.count];
        for (NSUInteger hi = 0; hi < hosts.count; hi++) {
            UIView *h = [hosts objectAtIndex:hi];
            CATransform3D base = [[clean objectAtIndex:hi] CATransform3DValue];
            CATransform3D want = base;
            BOOL fromSteady = NO;
            for (NSUInteger si = 0; si < axs_dock_steadyHostViews.count; si++) {
                if ([axs_dock_steadyHostViews objectAtIndex:si] == h
                    && si < axs_dock_steadyHostTransforms.count) {
                    want = [[axs_dock_steadyHostTransforms objectAtIndex:si] CATransform3DValue];
                    fromSteady = YES;
                    innerSteady++;
                    break;
                }
            }
            if (!fromSteady) {
                // Fallback: no steady sample (first dock after launch). Keep an
                // already-tilted base as-is; otherwise apply exactly one tilt.
                BOOL already = (fabs((double)base.m14) > 1.0e-5
                             || fabs((double)base.m34) > 1.0e-5);
                if (already) innerAlreadyTilted++;
                want = already ? base
                    : CATransform3DConcat(base, axs_dock_lastTiltRotation);
            }
            [tilted addObject:[NSValue valueWithCATransform3D:want]];
        }
        if (hosts.count > 0
            && (axs_dock_lastTiltRotationValid || axs_dock_steadyHostTransforms.count > 0)) {
            driver.innerHostViews = hosts;
            driver.innerHostBase = clean;
            driver.innerHostTilt = tilted;
            driver.restoreCleanAtReveal = !toDock;
            innerCount = driver.innerHostViews.count;
            axs_dock_restoreTransforms(driver.innerHostViews, driver.innerHostTilt);
        }
        [driver startWithWindow:win
                        srcShot:srcShot
                        dstShot:dstShot
                       srcFrame:fromFrame
                       dstFrame:toFrame
                       duration:duration
                        density:density
                     srcCorner:srcCorner
                     dstCorner:dstCorner
                        srcTilt:srcTiltRad
                        dstTilt:dstTiltRad
                      departDir:departDir
                      arriveDir:arriveDir
                     perspScale:(toDock ? toFrame.size.width / fromFrame.size.width
                                 : fromFrame.size.width / toFrame.size.width)];
        objc_setAssociatedObject(container, &axs_dock_flightDriverKey, driver,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        // .265: 中段揭示（40% 处）——粒子开始落位时真卡就位：
        //   fwd：原生 docked 卡（item）随粒子落位出现（不再 flip 帧瞬现）；
        //   rev：真实浮窗随粒子落位显现（终点不再空透明到最后一刻）。
        // .267: 移除 .265 的 40% 中段揭示——dst 沉积层已恢复，目标区域由
        // 粒子逐格沉积目标真实像素渐进覆盖（参照：native real icon is
        // revealed only on cleanup），中段掀真卡会与沉积层叠出双画面。

        // .252: 隐藏真实容器（经原始 IMP，不触发 override 的 markGone/
        // becameVisible 链）。srcShot 已在可见态捕获完毕；飞行由快照层+粒子
        // 独立呈现，stop 时（duration+0.18）在终点揭示真实窗口。
        driver.flightCard = container;
        driver.hidCard = NO;   // .271: container stays visible; mask handles reveal
        if (dockItem != nil) {
            driver.itemCard = dockItem;
            driver.hidItem = YES;   // .265: 两方向都隐藏，stop 兜底揭示
        }

        axs_dock_assembleInFlight = YES;
        unsigned long myFlightGen = ++axs_dock_flightGeneration;  // .294: token for this flight
        axs_ring_setFlightReveal(toDock ? 1.0f : 0.0f);   // .273: no pre-tick halo pop
        axs_dm_log(@"DOCK FLIGHT play from=%@ to=%@ toDock=%d dep=%u arr=%u dur=%.2f dens=%.2f srcR=%.1f dstR=%.1f snap-src snap-dst",
                   NSStringFromCGRect(fromFrame), NSStringFromCGRect(toFrame),
                   toDock ? 1 : 0, departDir, arriveDir, duration, density,
                   srcCorner, dstCorner);
        axs_dm_log(@"DOCK FLIGHT quad src=%.1f,%.1f %.1f,%.1f %.1f,%.1f %.1f,%.1f "
                   @"dst=%.1f,%.1f %.1f,%.1f %.1f,%.1f %.1f,%.1f cached=%d "
                   @"lockM=%.4f,%.5f,%.5f inner=%lu/%lu/%lu cmpt=%d std=%d rev=%d live=%d",
                   srcQuad[0].x, srcQuad[0].y, srcQuad[1].x, srcQuad[1].y,
                   srcQuad[2].x, srcQuad[2].y, srcQuad[3].x, srcQuad[3].y,
                   dstQuad[0].x, dstQuad[0].y, dstQuad[1].x, dstQuad[1].y,
                   dstQuad[2].x, dstQuad[2].y, dstQuad[3].x, dstQuad[3].y,
                   axs_dock_lastDockedQuadValid ? 1 : 0,
                   driver.flightLockTransform.m11, driver.flightLockTransform.m14,
                   driver.flightLockTransform.m34, (unsigned long)innerCount,
                   (unsigned long)innerAlreadyTilted, (unsigned long)innerSteady,
                   (toDock && axs_dock_lastTiltRotationValid) ? 1 : 0,
                   usedSteadyQuad ? 1 : 0,
                   driver.restoreCleanAtReveal ? 1 : 0,
                   usedLiveQuad ? 1 : 0);

        __weak UIView *wcard = container;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)((duration + 0.15) * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            // .294: only clear if still OUR flight -- a later window's flight
            // must not be cancelled by this older timer.
            if (axs_dock_flightGeneration == myFlightGen) {
                axs_dock_assembleInFlight = NO;
            }
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)((duration + 0.18) * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            @try {
                UIView *c = wcard;
                if (c != nil) {
                    AXSDockFlightDriver *drv = objc_getAssociatedObject(c, &axs_dock_flightDriverKey);
                    [drv stop];
                    objc_setAssociatedObject(c, &axs_dock_flightDriverKey, nil,
                                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
            } @catch (NSException *ignored) { }
        });
    } @catch (NSException *ignored) {
        axs_dock_assembleInFlight = NO;
    }
}


static void axs_dm_installAll(void) {
    if (axs_dm_hooked == nil) axs_dm_hooked = [NSMutableSet set];
    axs_dm_install(@"sc_closeSession:", "@", 1,
                   (IMP)axs_dm_closeSession, &axs_orig_closeSession, @"closeSession");
    axs_dm_install(@"sc_closeSession:animated:", "@B", 2,
                   (IMP)axs_dm_closeAnimated, &axs_orig_closeAnimated, @"closeAnimated");
    axs_dm_install(@"sc_closeAllSessions", "", 0,
                   (IMP)axs_dm_closeAll, &axs_orig_closeAll, @"closeAll");
    // beautify.141: ARC-open assemble hooks (class may load later -> retried)
    axs_open_installAll();
}

%ctor {
    @autoreleasepool {
        if (objc_getClass("SpringBoard") == nil) return;
        axs_dm_log(@"DME module loaded in SpringBoard (beautify.141, dismiss+open)");
        axs_dm_installAll();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ axs_dm_installAll(); });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ axs_dm_installAll(); });
    }
}
