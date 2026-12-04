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

// Find a live singleton that can answer `sel` (proven AMAP-reattach pattern).
static id axs_lpl_sharedForSelector(SEL sel) {
    if (sel == NULL) return nil;
    NSArray *singletonNames = @[@"sc_sharedManager", @"sc_sharedDriver",
                                @"sc_sharedController", @"sharedManager",
                                @"sharedInstance"];
    NSArray *knownClasses = @[@"SCFloatingSceneManager", @"SCSystemSceneDriver"];
    for (NSString *cn in knownClasses) {
        Class c = objc_getClass([cn UTF8String]);
        if (c == Nil) continue;
        for (NSString *sn in singletonNames) {
            SEL s = NSSelectorFromString(sn);
            if (![c respondsToSelector:s]) continue;
            id o = ((id (*)(id, SEL))objc_msgSend)((id)c, s);
            if (o != nil && [o respondsToSelector:sel]) return o;
        }
    }
    unsigned int count = 0;
    Class *classes = objc_copyClassList(&count);
    if (classes == NULL) return nil;
    id found = nil;
    for (unsigned int i = 0; i < count && found == nil; i++) {
        Class c = classes[i];
        for (NSString *sn in singletonNames) {
            SEL s = NSSelectorFromString(sn);
            if (![c respondsToSelector:s]) continue;
            id o = ((id (*)(id, SEL))objc_msgSend)((id)c, s);
            if (o != nil && [o respondsToSelector:sel]) { found = o; break; }
        }
    }
    free(classes);
    return found;
}

// --- lpress7: IN-PLACE content rotation (NO close/reopen) --------------------
// User requirement: the window must NOT close+reopen; the switch has to happen
// in place. lpress6 log also showed KVC "session" on the container returned
// nil (bid=(null)) so the old path never engaged. lpress5 log proved
// [mgr sc_sessionForContainerView:] DOES return the live session
// (SCFloatingSceneSession), so discovery now starts from the manager.
//
// The only live content-rotation API is the driver's
// sc_updateInterfaceOrientation:forSession:context: (binary-verified: it sets
// pendingInterfaceOrientation on the CONTEXT and calls
// sc_updateSceneGeometryForSession:...; it returns NO unless [context scene]
// is non-nil). lpress5 failed because [driver contexts] had no entry for our
// session object. This version hunts the context at runtime several ways:
//   1. dict lookup by the session object itself
//   2. dict keys dumped to the log; match by identifier strings
//      (sceneIdentifier / bundleIdentifier / containerIdentifier)
//   3. ivar scan on the session: any object ivar responding to @selector(scene)
//   4. KVC context-ish keys on the session
//   5. single-entry dict
// If no usable context is found we only widen the container and say so in the
// log -- no list writes, no close, no reopen.

static NSString *axs_lpl_stringForKey(id obj, NSString *key) {
    if (obj == nil) return nil;
    @try {
        NSString *val = nil;
        @try { val = [obj valueForKey:key]; } @catch (NSException *ignored) { }
        if ([val isKindOfClass:[NSString class]] && val.length > 0) return val;
    } @catch (NSException *ignored) { }
    return nil;
}

// Find any object-typed ivar on obj (class + up to 2 superclasses) that
// responds to `sel` -- used to find the driver context, which holds `scene`.
static id axs_lpl_ivarObjectRespondingTo(id obj, SEL sel, NSString **foundName) {
    if (obj == nil || sel == NULL) return nil;
    Class cls = object_getClass(obj);
    for (int hop = 0; cls != Nil && hop < 3; hop++) {
        unsigned int n = 0;
        Ivar *ivars = class_copyIvarList(cls, &n);
        for (unsigned int i = 0; i < n; i++) {
            const char *t = ivar_getTypeEncoding(ivars[i]);
            if (t == NULL || t[0] != '@') continue;
            @try {
                id v = object_getIvar(obj, ivars[i]);
                if (v != nil && [v respondsToSelector:sel]) {
                    if (foundName) *foundName = @(ivar_getName(ivars[i]) ?: "?");
                    return v;
                }
            } @catch (NSException *ignored) { }
        }
        free(ivars);
        cls = class_getSuperclass(cls);
    }
    return nil;
}

static BOOL axs_lpl_sig(id obj, SEL sel, NSArray *types) {
    if (obj == nil || sel == 0) return NO;
    Method m = class_getInstanceMethod([obj class], sel);
    if (m == NULL) return NO;
    if (method_getNumberOfArguments(m) != types.count + 2) return NO;
    for (NSUInteger i = 0; i < types.count; i++) {
        char *t = method_copyArgumentType(m, (unsigned)(i + 2));
        const char *want = [types[i] UTF8String];
        BOOL ok = (t != NULL && want != NULL && t[0] == want[0]);
        if (t != NULL) free(t);
        if (!ok) return NO;
    }
    return YES;
}

// Hunt the driver context for `session`. Logs everything it tried so the next
// round can be coded against observed reality instead of guesses.
static id axs_lpl_huntContext(id driver, id session, UIView *container) {
    SEL sCtx = NSSelectorFromString(@"contexts");
    if (driver == nil || ![driver respondsToSelector:sCtx]) {
        axs_lpl_log(@"CTX hunt: driver has no contexts getter");
        return nil;
    }
    id map = ((id (*)(id, SEL))objc_msgSend)(driver, sCtx);
    // lpress7 device log: the driver's contexts container is an
    // NSConcreteMapTable (NSMapTable), NOT an NSDictionary -- an
    // isKindOfClass:NSDictionary gate skipped it entirely. NSMapTable still
    // answers objectForKey:, count and fast enumeration, so use duck typing.
    if (![map respondsToSelector:@selector(objectForKey:)]) {
        axs_lpl_log(@"CTX hunt: contexts unusable (%s)", axs_lpl_className(map));
    } else {
        NSUInteger cnt = 0;
        if ([map respondsToSelector:@selector(count)]) {
            cnt = [(NSMapTable *)map count];
        }
        axs_lpl_log(@"CTX hunt map count=%lu", (unsigned long)cnt);
        id direct = [(NSMapTable *)map objectForKey:session];
        if (direct != nil) {
            axs_lpl_log(@"CTX hunt: direct session key hit (%s)", axs_lpl_className(direct));
            return direct;
        }
        direct = [(NSMapTable *)map objectForKey:container];
        if (direct != nil) {
            axs_lpl_log(@"CTX hunt: direct container key hit (%s)", axs_lpl_className(direct));
            return direct;
        }
        NSMutableSet *cands = [NSMutableSet set];
        for (NSString *k in @[@"sceneIdentifier", @"bundleIdentifier",
                              @"containerIdentifier", @"bundleID", @"bundleId"]) {
            NSString *s1 = axs_lpl_stringForKey(session, k);
            if (s1) [cands addObject:s1];
            NSString *s2 = axs_lpl_stringForKey(container, k);
            if (s2) [cands addObject:s2];
        }
        if (cands.count > 0) {
            axs_lpl_log(@"CTX hunt id candidates: %@", cands);
        }
        unsigned int dumped = 0;
        id firstKey = nil;
        for (id k in map) {   // NSMapTable supports fast enumeration
            if (firstKey == nil) firstKey = k;
            if (dumped++ < 6) {
                NSString *desc = [k isKindOfClass:[NSString class]] ? (NSString *)k
                                  : [NSString stringWithFormat:@"<%s> %@", axs_lpl_className(k), k];
                axs_lpl_log(@"CTX key[%u] %@ -> %s", dumped, desc,
                            axs_lpl_className([(NSMapTable *)map objectForKey:k]));
            }
            if ([k isKindOfClass:[NSString class]] && [cands containsObject:k]) {
                axs_lpl_log(@"CTX hunt: identifier key hit");
                return [(NSMapTable *)map objectForKey:k];
            }
        }
        if (cnt == 1 && firstKey != nil) {
            id v = [(NSMapTable *)map objectForKey:firstKey];
            axs_lpl_log(@"CTX hunt: single-entry map -> %s", axs_lpl_className(v));
            return v;
        }
    }
    // Ivar scan: the context (holds `scene`) may be cached on the session.
    NSString *ivarName = nil;
    id v = axs_lpl_ivarObjectRespondingTo(session, @selector(scene), &ivarName);
    if (v != nil) {
        axs_lpl_log(@"CTX hunt: session ivar '%@' holds a context", ivarName);
        return v;
    }
    for (NSString *k in @[@"context", @"sceneContext", @"driverContext", @"sceneSession"]) {
        @try {
            id o = [session valueForKey:k];
            if (o != nil && [o respondsToSelector:@selector(scene)]) {
                axs_lpl_log(@"CTX hunt: KVC '%@' hit", k);
                return o;
            }
        } @catch (NSException *ignored) { }
    }
    return nil;
}

// --- lpress9/10/11: anti-flash cover -----------------------------------------
// lpress8 device test: in-place content rotation WORKS, but for an instant
// half of the window flashes white (frame reshape and content-host swap land
// in different instants). Mask it with a snapshot laid ON TOP.
//
// lpress9 lesson: layer renderInContext CANNOT capture the hosted FBScene
// content (remote render-server tree) -> blank white sheet + once ~1s stall.
// lpress10 lesson (user: "内容会挤到一坨"): the cover was added INSIDE the
// container with flexible autoresizing, so as the container animated its
// reshape the old-content snapshot was live-stretched into the wide frame --
// the mask itself looked like the content being squished. Also the reshape
// animation stretches the real content the same way.
//
// lpress11: cover goes on the WINDOW at the container's old frame, FIXED (no
// autoresizing), so it never stretches with the reshape; and the reshape +
// content rotation run inside a CATransaction with implicit actions disabled,
// so the frame snaps instantly instead of animating a squeeze.
static char axs_lpl_coverKey;

static void axs_lpl_addSnapshotCover(UIView *container) {
    @try {
        if (container.window == nil || container.bounds.size.width < 1 ||
            container.bounds.size.height < 1) return;
        UIView *snap = [container snapshotViewAfterScreenUpdates:NO];
        if (snap == nil) {
            axs_lpl_log(@"COVER snapshotView unavailable, skipping cover");
            return;
        }
        UIView *host = container.superview ?: container.window;
        snap.frame = [container convertRect:container.bounds toView:host];
        snap.autoresizingMask = UIViewAutoresizingNone;   // lpress11: NEVER stretch
        snap.userInteractionEnabled = NO;                 // touches must pass through
        snap.tag = 918273;
        [host addSubview:snap];
        [host bringSubviewToFront:snap];
        objc_setAssociatedObject(container, &axs_lpl_coverKey, snap,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        axs_lpl_log(@"COVER render-server snapshot on window at %@",
                    NSStringFromCGRect(snap.frame));
    } @catch (NSException *e) {
        axs_lpl_log(@"COVER exception %@: %@", [e name], [e reason]);
    }
}

// lpress16: the user wants the REAL window to transform itself -- no ghost
// image gliding next to it (lpress14's morph still read as two windows).
// Remove the cover instantly; the container's own reshape runs inside a
// UIView animation block, so the real window animates portrait -> landscape
// whenever ScreenCore sets frames within the block (falls back to a clean
// snap if ScreenCore lays out asynchronously).
static void axs_lpl_removeCoverNow(UIView *container) {
    @try {
        UIView *cv = objc_getAssociatedObject(container, &axs_lpl_coverKey);
        if (cv == nil) return;
        objc_setAssociatedObject(container, &axs_lpl_coverKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [cv removeFromSuperview];
        axs_lpl_log(@"COVER removed instantly (real-window morph follows)");
    } @catch (NSException *ignored) { }
}

// lpress16: collect every live SCFloatingContainerView in the hierarchy.
// ScreenCore spawns a BRAND NEW container when the driver rotates the hosted
// scene; the old one lingers (device log: three separate "attached long-press"
// events, video: portrait + landscape calculators on screen at once). To keep
// a single real window we must find that new container by instance identity.
static void axs_lpl_collectContainersIn(UIView *view, NSMutableArray *out, int depth) {
    if (view == nil || depth > 12) return;
    @try {
        const char *cn = axs_lpl_className(view);
        if (cn != NULL && strstr(cn, "SCFloatingContainerView") != NULL) {
            [out addObject:view];
            return;
        }
        for (UIView *sub in view.subviews) {
            axs_lpl_collectContainersIn(sub, out, depth + 1);
        }
    } @catch (NSException *ignored) { }
}

static NSArray *axs_lpl_allContainers(void) {
    NSMutableArray *out = [NSMutableArray array];
    @try {
        UIApplication *app = [UIApplication sharedApplication];
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            UIWindowScene *ws = (UIWindowScene *)scene;
            for (UIWindow *win in ws.windows) {
                axs_lpl_collectContainersIn(win, out, 0);
            }
        }
    } @catch (NSException *ignored) { }
    return out;
}

// Snapshot the container instances that exist BEFORE rotation, so the hunt
// only accepts a container that is genuinely new (not another app's floating
// window that happens to match the target orientation).
static NSArray *axs_lpl_containerPointers(void) {
    NSMutableArray *out = [NSMutableArray array];
    for (UIView *c in axs_lpl_allContainers()) {
        [out addObject:[NSValue valueWithPointer:(__bridge void *)c]];
    }
    return out;
}

static BOOL axs_lpl_isNewContainer(UIView *cand, NSArray *oldPointers) {
    NSValue *v = [NSValue valueWithPointer:(__bridge void *)cand];
    return ![oldPointers containsObject:v];
}

// lpress16: forward declaration (defined below with the gesture plumbing).
static void axs_lpl_attachLongPress(UIView *view);

// lpress16: animate the freshly-created real container from the OLD window
// rect to its own landscape rect. The old container is hidden first so only
// one real window is ever on screen.
static void axs_lpl_revealMorph(UIView *targetView, UIView *sourceView,
                                CGRect oldRectInWindow) {
    @try {
        UIView *host = targetView.superview ?: targetView.window;
        if (host == nil) {
            axs_lpl_removeCoverNow(sourceView);
            return;
        }
        CGRect targetRect = [targetView convertRect:targetView.bounds toView:host];
        CGRect startRect = oldRectInWindow;
        if (targetView.window != nil) {
            startRect = [targetView.window convertRect:oldRectInWindow toView:host];
        }
        if (startRect.size.width < 1 || startRect.size.height < 1) {
            startRect = targetRect;
        }

        // Hide the stale container before uncovering -> single real window.
        if (targetView != sourceView) {
            sourceView.hidden = YES;
            sourceView.alpha = 0.0;
            sourceView.userInteractionEnabled = NO;
        }
        axs_lpl_removeCoverNow(sourceView);
        axs_lpl_attachLongPress(targetView);

        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        targetView.frame = startRect;
        [CATransaction commit];

        axs_lpl_log(@"MORPH new=%d start=%@ target=%@",
                    targetView != sourceView ? 1 : 0,
                    NSStringFromCGRect(startRect), NSStringFromCGRect(targetRect));
        dispatch_async(dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.32 delay:0.0
                options:UIViewAnimationOptionCurveEaseInOut
                animations:^{ targetView.frame = targetRect; }
                completion:^(BOOL finished){
                    targetView.frame = targetRect;   // pin final rect
                    axs_lpl_log(@"MORPH done, only real window remains");
                }];
        });
    } @catch (NSException *e) {
        axs_lpl_log(@"MORPH exception %@: %@", [e name], [e reason]);
        axs_lpl_removeCoverNow(sourceView);
    }
}

// lpress16: poll for the new container ScreenCore swapped in, then morph it.
static void axs_lpl_huntNewContainer(UIView *sourceView, CGRect oldRectInWindow,
                                     NSArray *oldPointers, SEL sApply,
                                     NSInteger orient, BOOL toLandscape, int tries) {
    @try {
        UIView *found = nil;
        for (UIView *cand in axs_lpl_allContainers()) {
            if (!axs_lpl_isNewContainer(cand, oldPointers)) continue;
            if (cand.window == nil) continue;
            if (cand.hidden) continue;
            CGSize cs = cand.bounds.size;
            if (cs.width < 1 || cs.height < 1) continue;
            BOOL wide = (cs.width > cs.height);
            if (wide == toLandscape) { found = cand; break; }
        }
        if (found != nil) {
            axs_lpl_log(@"MORPH found new container %s frame=%@",
                        axs_lpl_className(found), NSStringFromCGRect(found.frame));
            axs_lpl_revealMorph(found, sourceView, oldRectInWindow);
            return;
        }
        if (tries < 10) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                axs_lpl_huntNewContainer(sourceView, oldRectInWindow, oldPointers,
                                         sApply, orient, toLandscape, tries + 1);
            });
            return;
        }
        // No new instance: ScreenCore reused the container -> morph original.
        axs_lpl_log(@"MORPH no new container, morphing original");
        if ([sourceView respondsToSelector:sApply]) {
            ((void (*)(id, SEL, NSInteger))objc_msgSend)(sourceView, sApply, orient);
        }
        axs_lpl_revealMorph(sourceView, sourceView, oldRectInWindow);
    } @catch (NSException *e) {
        axs_lpl_log(@"MORPH hunt exception %@: %@", [e name], [e reason]);
        axs_lpl_removeCoverNow(sourceView);
    }
}

// Toggle the floating window in place: rotate the app CONTENT through the
// driver when the context is findable, then widen the container. Never
// closes/reopens anything.
static void axs_lpl_rotateContainer(id container, BOOL toLandscape) {
    NSInteger orient = toLandscape ? 3 : 1;   // 1=Portrait, 3=LandscapeLeft
    axs_lpl_log(@"ROTATE target=%ld (in-place, no reopen)", (long)orient);

    // 1) Live content rotation through the driver.
    SEL sSession = NSSelectorFromString(@"sc_sessionForContainerView:");
    SEL sUpdate  = NSSelectorFromString(@"sc_updateInterfaceOrientation:forSession:context:");
    id mgr = axs_lpl_sharedForSelector(sSession);
    id session = nil;
    if (mgr != nil && [mgr respondsToSelector:sSession] &&
        axs_lpl_sig(mgr, sSession, @[@"@"])) {
        session = ((id (*)(id, SEL, id))objc_msgSend)(mgr, sSession, container);
    }
    axs_lpl_log(@"ROTATE mgr=%s session=%s",
                axs_lpl_className(mgr), axs_lpl_className(session));

    BOOL canRotate = NO;
    id driver = nil;
    id ctx = nil;
    if (session != nil) {
        driver = axs_lpl_sharedForSelector(sUpdate);
        axs_lpl_log(@"ROTATE driver=%s", axs_lpl_className(driver));
        if (driver != nil && [driver respondsToSelector:sUpdate] &&
            axs_lpl_sig(driver, sUpdate, @[@"q", @"@", @"@"])) {
            ctx = axs_lpl_huntContext(driver, session, container);
            axs_lpl_log(@"CTX resolved=%s", axs_lpl_className(ctx));
            if (ctx != nil) {
                id scene = nil;
                SEL sScene = NSSelectorFromString(@"scene");
                if ([ctx respondsToSelector:sScene]) {
                    scene = ((id (*)(id, SEL))objc_msgSend)(ctx, sScene);
                }
                axs_lpl_log(@"CTX scene=%s", axs_lpl_className(scene));
                canRotate = (scene != nil);
                if (!canRotate) axs_lpl_log(@"ROTATE skip: context has no live scene");
            }
        }
    } else {
        axs_lpl_log(@"ROTATE: no session from manager");
    }

    // 2) lpress9: cover the window with a snapshot BEFORE touching anything.
    //    The white half-flash came from the frame reshape and the content-host
    //    swap not landing in the same instant; the cover hides both.
    UIView *cView = (UIView *)container;
    // lpress16: record the OLD rect in window coords BEFORE driver rotation
    // (the source container's own bounds change once ScreenCore lays out).
    CGRect oldRectInWindow = CGRectZero;
    if (cView.window != nil) {
        oldRectInWindow = [cView convertRect:cView.bounds toView:cView.window];
    }
    NSArray *oldPointers = axs_lpl_containerPointers();
    axs_lpl_log(@"MORPH baseline containers=%lu", (unsigned long)oldPointers.count);
    axs_lpl_addSnapshotCover(cView);

    // 3) lpress12: rotate the CONTENT first while the container KEEPS ITS OLD
    //    FRAME. The fixed cover exactly hides the container, so during the
    //    swap only ONE window is ever on screen. Reshaping immediately (like
    //    lpress11 did) put the new landscape window next to the still-visible
    //    cover -> user saw TWO floating windows.
    SEL sApply = NSSelectorFromString(@"sc_applyContentOrientation:");
    BOOL rotated = NO;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    @try {
        if (canRotate) {
            rotated = ((BOOL (*)(id, SEL, NSInteger, id, id))objc_msgSend)(
                driver, sUpdate, orient, session, ctx);
            axs_lpl_log(@"ROTATE driver update orient=%ld ok=%d",
                        (long)orient, rotated ? 1 : 0);
        }
    } @catch (NSException *e) {
        axs_lpl_log(@"ROTATE exception %@: %@", [e name], [e reason]);
    }
    [CATransaction commit];

    if (!rotated && !canRotate) {
        // No content rotation available: just reshape (old lpress2 behaviour).
        if ([container respondsToSelector:sApply]) {
            ((void (*)(id, SEL, NSInteger))objc_msgSend)(container, sApply, orient);
            axs_lpl_log(@"ROTATE container applied orient=%ld (no content rotation)", (long)orient);
        }
        axs_lpl_removeCoverNow(cView);
        axs_lpl_log(@"ROTATE content rotation unavailable this round -> container widened only");
        return;
    }

    // 4) lpress16 reveal: ScreenCore spawns a NEW container for the rotated
    //    scene while the old one lingers (two real windows). Find that new
    //    container, hide the stale one, and morph the NEW real window from the
    //    old rect to its landscape rect -- single window, real animation.
    axs_lpl_huntNewContainer(cView, oldRectInWindow, oldPointers,
                             sApply, orient, toLandscape, 0);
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

        // lpress7: TOGGLE portrait <-> landscape IN PLACE (no close/reopen).
        // Read the container's REAL current orientation (contentOrientation
        // getter, q24) so state survives view recreation; fall back to a
        // per-container associated object when KVC fails.
        static char axs_lpl_isLandscapeKey;
        NSNumber *curOrient = nil;
        @try { curOrient = [(UIView *)container valueForKey:@"contentOrientation"]; }
        @catch (NSException *ignored) { }
        BOOL wasLandscape;
        if ([curOrient respondsToSelector:@selector(integerValue)]) {
            NSInteger o = [curOrient integerValue];
            wasLandscape = (o == 3 || o == 4);
            axs_lpl_log(@"LONG press current contentOrientation=%ld", (long)o);
        } else {
            NSNumber *stateObj = objc_getAssociatedObject(container, &axs_lpl_isLandscapeKey);
            wasLandscape = [stateObj respondsToSelector:@selector(boolValue)] ? [stateObj boolValue] : NO;
        }
        BOOL toLandscape = !wasLandscape;
        objc_setAssociatedObject(container, &axs_lpl_isLandscapeKey,
                                 @(toLandscape), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        axs_lpl_log(@"LONG press toggle %s -> %s",
                    wasLandscape ? "landscape" : "portrait",
                    toLandscape ? "landscape" : "portrait");
        axs_lpl_rotateContainer(container, toLandscape);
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
        axs_lpl_log(@"LPL module loaded in SpringBoard (lpress16)");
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
