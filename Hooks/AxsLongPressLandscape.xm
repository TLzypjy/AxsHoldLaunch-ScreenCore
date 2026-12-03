#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dispatch/dispatch.h>
#include <string.h>
#include <stdlib.h>

// Declare substrate explicitly: like the FSP probe, this translation unit has
// no %hook block, so Logos does not inject substrate.h for us.
#ifdef __cplusplus
extern "C" {
#endif
void MSHookMessageEx(Class cls, SEL sel, IMP replacement, IMP *result);
#ifdef __cplusplus
}
#endif

// ---------------------------------------------------------------------------
// lpress2: long-press the floating window's TOP gesture region to rotate the
// floating content to landscape (wider window, landscape app content).
// Switch: "长按顶部横屏" = HoldPressLandscapeEnabled in com.axs.holdlaunch,
// placed right below "反转长按动作" in the settings panel.
//
// Design goals (this is a NEW, self-contained module):
//   1. Do not modify any existing hook (particles / spring / Amap handoff /
//      Control-Center dismiss / ring perf). Deleting this file removes it.
//   2. Discover every ScreenCore class/selector at RUNTIME; never reference a
//      private class by name so a missing class can never abort the process.
//   3. Everything runs inside @try/@catch and only ever ADDS a gesture
//      recognizer. If discovery fails, we log and do nothing.
//   4. A preference switch (HoldPressLandscapeEnabled in the holdlaunch
//      domain, default ON) can disable the whole feature without reinstalling.
//
// How it works:
//   * Find the class that DECLARES sc_handleFullscreenTap: (the top tap-to-
//     fullscreen handler). That view is the "top gesture region" the user taps.
//   * Hook that method. On each call, attach ONE UILongPressGestureRecognizer
//     to the tapped view (idempotent, via associated object). This guarantees
//     we hook the exact view that owns the top gesture, without guessing.
//   * On long-press begin, walk up the superview chain to find the owning
//     SCFloatingContainerView, then reflectively call ScreenCore's own
//     sc_applyContentOrientation: with the landscape orientation value (3).
//   * The tap handler forwards normally unless a long press just fired, in
//     which case the tap is swallowed for a short window so a long press does
//     not ALSO trigger fullscreen.
// ---------------------------------------------------------------------------

static NSString * const AXS_LPL_LOG_PATH = @"/var/mobile/Documents/sc-longpress-landscape.log";

static void axs_lpl_log(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
static void axs_lpl_log(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSLog(@"[AxsHoldLaunch:LPL] %@", message);
    @try {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSDictionary *attr = [fm attributesOfItemAtPath:AXS_LPL_LOG_PATH error:nil];
        if ([[attr objectForKey:NSFileSize] unsignedLongLongValue] > 256 * 1024) {
            [fm removeItemAtPath:AXS_LPL_LOG_PATH error:nil];
        }
        NSString *line = [NSString stringWithFormat:@"%.3f %@\n",
                          [[NSDate date] timeIntervalSince1970], message];
        NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:AXS_LPL_LOG_PATH];
        if (h == nil) {
            [line writeToFile:AXS_LPL_LOG_PATH atomically:YES
                     encoding:NSUTF8StringEncoding error:nil];
        } else {
            [h seekToEndOfFile];
            [h writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
            [h closeFile];
        }
    } @catch (NSException *ignored) { }
}

// lpress2: the switch lives in OUR preference domain, right below the
// "反转长按动作" row in ScreenCore's settings panel. Read that first; keep
// the old ScreenCore-domain key as a compatibility fallback.
static BOOL axs_lpl_enabled(void) {
    @try {
        NSArray *paths = @[
            @"/var/mobile/Library/Preferences/com.axs.holdlaunch.plist",
            @"/var/jb/var/mobile/Library/Preferences/com.axs.holdlaunch.plist",
        ];
        for (NSString *path in paths) {
            NSDictionary *pref = [NSDictionary dictionaryWithContentsOfFile:path];
            id v = [pref objectForKey:@"HoldPressLandscapeEnabled"];
            if ([v isKindOfClass:[NSNumber class]]) return [v boolValue];
        }
        NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.axs.holdlaunch"];
        id d = [defaults objectForKey:@"HoldPressLandscapeEnabled"];
        if ([d isKindOfClass:[NSNumber class]]) return [d boolValue];
        // legacy key from the first lpress build (ScreenCore domain)
        NSDictionary *their = [NSDictionary dictionaryWithContentsOfFile:
            @"/var/mobile/Library/Preferences/com.susudear.screencoreprefs.plist"];
        id old = [their objectForKey:@"splitLongPressLandscapeEnabled"];
        if ([old isKindOfClass:[NSNumber class]]) return [old boolValue];
        return YES;                                  // default ON
    } @catch (NSException *ignored) {
        return YES;
    }
}

// Find the first class that DECLARES a selector (proven pattern from FSP probe).
static Class axs_lpl_firstClassDeclaring(SEL sel) {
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

// Non-self arguments all object pointers? (qualifiers stripped) — safety gate
// for hooking arbitrary selectors, reused from the FSP probe.
static BOOL axs_lpl_argsAreObjects(Method m, NSUInteger expected) {
    if (m == NULL) return NO;
    unsigned int n = method_getNumberOfArguments(m);
    if (n != expected + 2) return NO;
    for (unsigned int i = 2; i < n; i++) {
        char *raw = method_copyArgumentType(m, i);
        if (raw == NULL) return NO;
        const char *p = raw;
        while (*p && strchr("rnNoORV", *p)) p++;
        BOOL ok = (p[0] == '@' || p[0] == '#');
        free(raw);
        if (!ok) return NO;
    }
    return YES;
}

static const char *axs_lpl_className(id obj) {
    if (obj == nil) return "(nil)";
    @try { return object_getClassName(obj) ?: "(?)"; }
    @catch (NSException *ignored) { return "(?)"; }
}

// --- gesture target ---------------------------------------------------------
@interface AXSLPLongPressTarget : NSObject <UIGestureRecognizerDelegate>
- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture;
@end

// lpress3: a long press is only "done" when the finger lifts (Ended) or is
// cancelled. ScreenCore's tap-to-fullscreen fires on that same lift, so the
// suppression window must be stamped at END, not at BEGAN. 0.35s from began
// had already expired by the time the finger lifted -> the tap went through
// and the window went fullscreen right after rotating.
static CFAbsoluteTime axs_lpl_lastFireAt = 0;   // stamp at gesture END
static BOOL axs_lpl_didRotate = NO;             // this touch was consumed by us

@implementation AXSLPLongPressTarget

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture
shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    // Let ScreenCore's own tap/pan recognizers keep working alongside ours.
    return YES;
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    @try {
        // lpress3: stamp suppression the moment the finger lifts / cancels,
        // covering the tap that ScreenCore derives from the same touch.
        if (gesture.state == UIGestureRecognizerStateEnded ||
            gesture.state == UIGestureRecognizerStateCancelled) {
            if (axs_lpl_didRotate) {
                axs_lpl_lastFireAt = CACurrentMediaTime();
                axs_lpl_log(@"LONG press ended -> suppress following tap (0.8s)");
                axs_lpl_didRotate = NO;
            }
            return;
        }
        if (gesture.state != UIGestureRecognizerStateBegan) return;
        if (!axs_lpl_enabled()) {
            axs_lpl_log(@"LONG press ignored (switch off)");
            return;
        }
        UIView *view = gesture.view;
        axs_lpl_log(@"LONG press began on %s", axs_lpl_className(view));

        // Only react when the press starts in the TOP gesture strip of the
        // floating window. The strip is roughly the top 22pt (same area that
        // owns tap-to-fullscreen); allow a little slack so a slightly low
        // press still works, but ignore long-presses in the app content area
        // (scrolling a webpage / dragging a video must not rotate the window).
        CGPoint loc = [gesture locationInView:view];
        CGFloat topSlack = MAX(60.0, view.bounds.size.height * 0.30);
        if (loc.y > topSlack) {
            axs_lpl_log(@"LONG press ignored: y=%.1f > %.1f (not top strip)",
                        loc.y, topSlack);
            return;
        }
        axs_lpl_log(@"LONG press in top strip y=%.1f", loc.y);

        // Mark that THIS touch was consumed; suppression is stamped at Ended.
        axs_lpl_didRotate = YES;
        axs_lpl_lastFireAt = 0;

        // Walk up to the floating container view.
        UIView *container = nil;
        UIView *cur = view;
        for (int depth = 0; cur != nil && depth < 12; depth++) {
            const char *cn = axs_lpl_className(cur);
            if (cn != NULL && strstr(cn, "SCFloatingContainerView") != NULL) {
                container = cur;
                break;
            }
            cur = cur.superview;
        }
        if (container == nil) {
            axs_lpl_log(@"LONG press: no SCFloatingContainerView ancestor -> skip rotate");
            return;
        }
        axs_lpl_log(@"LONG press: container=%s frame=%@",
                    axs_lpl_className(container), NSStringFromCGRect(container.frame));

        // lpress3: call BOTH orientation paths. sc_applyContentOrientation:
        // resizes the container (proven) but does not rotate the app content;
        // setContentOrientation: is the scene's own content-direction setter.
        // Probe the container, its responder chain, and its subviews (the
        // scene content host), and log every candidate for diagnosis.
        NSMutableArray *targets = [NSMutableArray array];
        if (container != nil) [targets addObject:container];
        id resp = container.nextResponder;
        if (resp != nil) [targets addObject:resp];
        for (UIView *sub in container.subviews) {
            if (sub != nil) [targets addObject:sub];
            id sr = sub.nextResponder;
            if (sr != nil) [targets addObject:sr];
        }
        NSArray *selectors = @[
            @"setContentOrientation:",            // scene content direction (try first)
            @"sc_applyContentOrientation:",       // container resize (confirmed v24@0:8q16)
        ];
        NSInteger landscapeValue = 3;              // UIInterfaceOrientationLandscapeLeft
        NSInteger portraitValue = 1;               // UIInterfaceOrientationPortrait
        BOOL applied = NO;
        for (NSString *name in selectors) {
            SEL sel = NSSelectorFromString(name);
            if (sel == 0) continue;
            for (id target in targets) {
                if (target == nil || ![target respondsToSelector:sel]) continue;
                Method m = class_getInstanceMethod([target class], sel);
                const char *enc = m ? method_getTypeEncoding(m) : "";
                // Single integer argument? enc like "v24@0:8q16".
                BOOL integerArg = NO;
                if (enc != NULL) {
                    const char *colon = strchr(enc, ':');
                    if (colon != NULL) {
                        const char *a = colon + 1;
                        while (*a && ((*a >= '0' && *a <= '9'))) a++;
                        while (*a && strchr("rnNoORV", *a)) a++;
                        integerArg = (*a == 'q' || *a == 'i' || *a == 'l');
                    }
                }
                axs_lpl_log(@"LONG press candidate %@ on %s enc=%s intArg=%d",
                            name, axs_lpl_className(target), enc ? enc : "?", integerArg ? 1 : 0);
                if (!integerArg) continue;
                @try {
                    ((void (*)(id, SEL, NSInteger))objc_msgSend)(
                        target, sel, landscapeValue);
                    applied = YES;
                    axs_lpl_log(@"LONG press APPLIED %@ value=%ld on %s",
                                name, (long)landscapeValue, axs_lpl_className(target));
                } @catch (NSException *e) {
                    axs_lpl_log(@"LONG press call raised %@: %@",
                                [e name], [e reason]);
                }
            }
        }
        if (!applied) {
            axs_lpl_log(@"LONG press: no callable orientation setter found (inspection only)");
        }
    } @catch (NSException *e) {
        axs_lpl_log(@"LONG press exception %@: %@", [e name], [e reason]);
    }
}
@end

// --- attach the recognizer to the top-gesture view --------------------------
static AXSLPLongPressTarget *axs_lpl_target = nil;
static char axs_lpl_attachedKey;

static void axs_lpl_attachLongPress(UIView *view) {
    if (view == nil) return;
    if (objc_getAssociatedObject(view, &axs_lpl_attachedKey) != nil) return;
    @try {
        if (axs_lpl_target == nil) axs_lpl_target = [[AXSLPLongPressTarget alloc] init];
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc]
            initWithTarget:axs_lpl_target action:@selector(handleLongPress:)];
        lp.minimumPressDuration = 0.6;               // conservative: avoid eating taps
        lp.allowableMovement = 12.0;
        lp.delegate = axs_lpl_target;
        [view addGestureRecognizer:lp];
        objc_setAssociatedObject(view, &axs_lpl_attachedKey, lp,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        axs_lpl_log(@"attached long-press to %s", axs_lpl_className(view));
    } @catch (NSException *e) {
        axs_lpl_log(@"attach exception %@: %@", [e name], [e reason]);
    }
}

// --- lpress2: proactively attach as soon as a floating window appears -------
// lpress1 only attached inside sc_handleFullscreenTap:, i.e. after the user had
// already tapped the top strip (and that tap went fullscreen). The recognizer
// was attached too late to ever see a long press. Poll the window hierarchy so
// every SCFloatingContainerView gets the recognizer the moment it appears.
static void axs_lpl_scanAndAttach(void);

static void axs_lpl_attachIntoView(UIView *view, int depth) {
    if (view == nil || depth > 12) return;
    @try {
        const char *cn = axs_lpl_className(view);
        if (cn != NULL && strstr(cn, "SCFloatingContainerView") != NULL) {
            axs_lpl_attachLongPress(view);
            return;
        }
        for (UIView *sub in view.subviews) {
            axs_lpl_attachIntoView(sub, depth + 1);
        }
    } @catch (NSException *ignored) { }
}

static void axs_lpl_scanAndAttach(void) {
    @try {
        if (!axs_lpl_enabled()) return;              // switch off -> do nothing
        UIApplication *app = [UIApplication sharedApplication];
        // UIApplication.windows is deprecated since iOS 15 and the build uses
        // -Werror; iterate foreground UIWindowScenes instead (same pattern as
        // the Control-Center dismiss module, proven on-device).
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            UIWindowScene *ws = (UIWindowScene *)scene;
            if (ws.activationState != UISceneActivationStateForegroundActive &&
                ws.activationState != UISceneActivationStateForegroundInactive) continue;
            for (UIWindow *win in ws.windows) {
                axs_lpl_attachIntoView(win, 0);
            }
        }
    } @catch (NSException *e) {
        axs_lpl_log(@"scan exception %@: %@", [e name], [e reason]);
    }
}

// --- hook the top tap-to-fullscreen handler ---------------------------------
static IMP axs_lpl_orig_fullscreenTap = NULL;

static void axs_lpl_handleFullscreenTap(id self, SEL _cmd, id arg) {
    @try {
        if (axs_lpl_enabled() && [self isKindOfClass:[UIView class]]) {
            axs_lpl_attachLongPress((UIView *)self);
        }
        // lpress3: suppression is stamped at long-press END (same instant this
        // tap fires). Use a wider window so a slightly late tap is still eaten.
        if (axs_lpl_lastFireAt > 0 &&
            CACurrentMediaTime() - axs_lpl_lastFireAt < 0.8) {
            axs_lpl_log(@"fullscreen tap swallowed (after long press)");
            axs_lpl_lastFireAt = 0;
            return;
        }
    } @catch (NSException *e) {
        axs_lpl_log(@"tap hook exception %@: %@", [e name], [e reason]);
    }
    if (axs_lpl_orig_fullscreenTap != NULL) {
        ((void (*)(id, SEL, id))axs_lpl_orig_fullscreenTap)(self, _cmd, arg);
    }
}

// --- installer (runtime discovery + delayed retries) -----------------------
static BOOL axs_lpl_hooked = NO;

static void axs_lpl_install(void) {
    if (axs_lpl_hooked) return;
    SEL sel = NSSelectorFromString(@"sc_handleFullscreenTap:");
    Class cls = axs_lpl_firstClassDeclaring(sel);
    if (cls == Nil) {
        axs_lpl_log(@"tap handler class not registered yet (retry)");
        return;
    }
    Method m = class_getInstanceMethod(cls, sel);
    if (!axs_lpl_argsAreObjects(m, 1)) {
        axs_lpl_log(@"tap handler signature unsafe, skip (enc=%s)",
                    m ? (method_getTypeEncoding(m) ?: "?") : "?");
        axs_lpl_hooked = YES;
        return;
    }
    MSHookMessageEx(cls, sel, (IMP)axs_lpl_handleFullscreenTap,
                    &axs_lpl_orig_fullscreenTap);
    axs_lpl_hooked = YES;
    axs_lpl_log(@"HOOKED sc_handleFullscreenTap: on %s", NSStringFromClass(cls).UTF8String);
}

%ctor {
    @autoreleasepool {
        if (objc_getClass("SpringBoard") == nil) return;
        axs_lpl_log(@"LPL module loaded in SpringBoard (lpress2)");
        axs_lpl_install();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ axs_lpl_install(); });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ axs_lpl_install(); });
        // Poll the hierarchy so a newly created floating window gets the long
        // press recognizer immediately - not after a top tap has fired.
        static dispatch_source_t scanTimer;
        scanTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                           dispatch_get_main_queue());
        dispatch_source_set_timer(scanTimer,
            dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
            (uint64_t)(0.5 * NSEC_PER_SEC), (uint64_t)(0.1 * NSEC_PER_SEC));
        dispatch_source_set_event_handler(scanTimer, ^{
            axs_lpl_scanAndAttach();
        });
        dispatch_resume(scanTimer);
    }
}
