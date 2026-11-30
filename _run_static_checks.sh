set -e
cd "$(dirname "$0")"
grep -Fq "constraintEqualToConstant:78" Hooks/AxsHoldLaunchMain.xm || { echo "title width 78 missing"; exit 1; }
grep -Fq "constraintEqualToConstant:38" Hooks/AxsHoldLaunchMain.xm || { echo "value width 38 missing"; exit 1; }
grep -Fq "constraintEqualToConstant:18" Hooks/AxsHoldLaunchMain.xm || { echo "glyph 18 missing"; exit 1; }
grep -Fq "constraintEqualToConstant:28" Hooks/AxsHoldLaunchMain.xm || { echo "hot zone 28 missing"; exit 1; }
grep -Eq "constraintEqualToConstant:(92|44|30|22)" Hooks/AxsHoldLaunchMain.xm && { echo "old .36 slider geometry still present"; exit 1; }
! grep -nE "systemFontOfSize:(11|13|15|17|20)[^0-9]" Hooks/AxsHoldLaunchMain.xm || { echo "stray non-12pt title font"; exit 1; }
grep -Fq "axs_ring_page_applyUnifiedFontDeep" Hooks/AxsHoldLaunchMain.xm || { echo "deep font sweep missing"; exit 1; }
grep -Fq "axs_ring_page_sliderThumbImage" Hooks/AxsHoldLaunchMain.xm || { echo "compact thumb missing"; exit 1; }
grep -Fq 'isEqualToString:@"splitBeautifyTiltAngle"' Hooks/AxsHoldLaunchMain.xm || { echo "tilt angle precision key check missing"; exit 1; }
grep -Fq 'stringWithFormat:@"%.1f"' Hooks/AxsHoldLaunchMain.xm || { echo "one-decimal format missing"; exit 1; }
grep -Fq 'axs_ring_clamp([v isKindOfClass:[NSNumber class]] ? [v doubleValue] : 3.0, 0.0, AXS_TILT_ANGLE_MAX)' Hooks/AxsBeautifyRing.xm || { echo "tilt angle clamp to AXS_TILT_ANGLE_MAX missing"; exit 1; }
grep -Fq 'axs_ring_clamp(axs_ring_tiltAngle(), 0.0, AXS_TILT_ANGLE_MAX)' Hooks/AxsBeautifyRing.xm || { echo "applyTilt angle clamp to AXS_TILT_ANGLE_MAX missing"; exit 1; }
grep -Fq '#define AXS_TILT_ANGLE_MAX    (30.0)' Hooks/AxsBeautifyRing.xm || { echo "AXS_TILT_ANGLE_MAX 12 missing"; exit 1; }
! grep -Fq "if (!axs_ring_decorEnabled()) return NO;" Hooks/AxsBeautifyRing.xm || { echo ".39 gate pattern still in sub-switch readers"; exit 1; }
grep -Fq "static BOOL axs_ring_containerIsDocked(UIView *container)" Hooks/AxsBeautifyRing.xm || { echo "docked classifier missing"; exit 1; }
grep -Fq "respondsToSelector:@selector(isDocked)" Hooks/AxsBeautifyRing.xm || { echo "internal isDocked probe missing"; exit 1; }
grep -Fq "renderScale > 0.92" Hooks/AxsBeautifyRing.xm || { echo "geometry 45% centerLarge rule missing"; exit 1; }
grep -Fq "leftGap <= 24.0" Hooks/AxsBeautifyRing.xm || { echo "geometry 80pt edge rule missing"; exit 1; }
grep -Fq "static BOOL axs_ring_ringAllowedFor(BOOL docked, UIView *container)" Hooks/AxsBeautifyRing.xm || { echo "ringAllowedFor missing"; exit 1; }
grep -Fq "static BOOL axs_ring_glowAllowedFor(BOOL docked, UIView *container)" Hooks/AxsBeautifyRing.xm || { echo "glowAllowedFor missing"; exit 1; }
grep -Fq "BOOL docked = axs_ring_containerIsDocked(container);" Hooks/AxsBeautifyRing.xm || { echo "attach docked classify missing"; exit 1; }
grep -Fq "driver.ring.hidden = !ringAllowed;" Hooks/AxsBeautifyRing.xm || { echo "sync per-frame visibility missing"; exit 1; }
grep -Fq "BOOL glowOn = axs_ring_glowAllowedFor(docked, container);" Hooks/AxsBeautifyRing.xm || { echo "sync glow per-type gate missing"; exit 1; }
grep -Fq "BOOL docked = axs_ring_containerIsDocked(d.container);" Hooks/AxsBeautifyRing.xm || { echo "refresh per-driver classify missing"; exit 1; }
grep -Fq "!axs_ring_glowAllowedFor(axs_ring_containerIsDocked(driver.container), driver.container)" Hooks/AxsBeautifyRing.xm || { echo "applyGlow per-container gate missing"; exit 1; }
! grep -Fq "self.link.paused = YES;" Hooks/AxsBeautifyRing.xm || { echo ".42 idle pause still present"; exit 1; }
! grep -Fq "BOOL needsSync" Hooks/AxsBeautifyRing.xm || { echo "needsSync flag still present"; exit 1; }
! grep -Fq "BOOL wasAnimating" Hooks/AxsBeautifyRing.xm || { echo "wasAnimating flag still present"; exit 1; }
! grep -Fq "lastContFrame" Hooks/AxsBeautifyRing.xm || { echo "lastContFrame gate still present"; exit 1; }
! grep -Fq "axs_ring_resumeAllLinks" Hooks/AxsBeautifyRing.xm || { echo "resumeAllLinks still present"; exit 1; }
! grep -Fq ".link.paused" Hooks/AxsBeautifyRing.xm || { echo "link paused still present"; exit 1; }
grep -Fq "axs_ring_syncDriver(self);" Hooks/AxsBeautifyRing.xm || { echo "tick->syncDriver missing"; exit 1; }
grep -Fq "BOOL lastIsDocked" Hooks/AxsBeautifyRing.xm || { echo "lastIsDocked missing"; exit 1; }
grep -Fq "BOOL lastRingAllowed" Hooks/AxsBeautifyRing.xm || { echo "lastRingAllowed missing"; exit 1; }
grep -Fq "BOOL lastGlowAllowed" Hooks/AxsBeautifyRing.xm || { echo "lastGlowAllowed missing"; exit 1; }
grep -Fq "BOOL visChanged" Hooks/AxsBeautifyRing.xm || { echo "visChanged missing"; exit 1; }
grep -Fq "BOOL changed = visChanged" Hooks/AxsBeautifyRing.xm || { echo "state-change not treated as changed"; exit 1; }
grep -Fq "[CATransaction setDisableActions:YES];" Hooks/AxsBeautifyRing.xm || { echo "disableActions missing"; exit 1; }
grep -Fq "driver.ring.hidden = !ringAllowed;" Hooks/AxsBeautifyRing.xm || { echo "ring hidden commit missing"; exit 1; }
grep -Fq "driver.ring.opacity = ringAllowed ? 1.0 : 0.0;" Hooks/AxsBeautifyRing.xm || { echo "ring alpha commit missing"; exit 1; }
grep -Fq "driver.glowInner.hidden = !haloAllowed;" Hooks/AxsBeautifyRing.xm || { echo "glow hidden commit missing"; exit 1; }
grep -Fq "static void axs_ring_syncAllDriversNow(void)" Hooks/AxsBeautifyRing.xm || { echo "event sync helper missing"; exit 1; }
grep -Fq "axs_ring_syncAllDriversNow();" Hooks/AxsBeautifyRing.xm || { echo "event sync call missing"; exit 1; }
! grep -Fq "shouldRasterize" Hooks/AxsBeautifyRing.xm || { echo "shouldRasterize still present"; exit 1; }
grep -Fq "static void axs_ring_queueScan(void)" Hooks/AxsBeautifyRing.xm || { echo "scan dedupe missing"; exit 1; }
grep -Fq "axs_ring_queueScan();" Hooks/AxsBeautifyRing.xm || { echo "queueScan call missing"; exit 1; }
grep -Fq "CALayer *mount = driver.mountLayer;" Hooks/AxsBeautifyRing.xm || { echo "mount cache-first missing"; exit 1; }
grep -Fq "driver.realLayer.superlayer == nil" Hooks/AxsBeautifyRing.xm || { echo "realLayer cache validity missing"; exit 1; }
grep -Fq "driver.radiusMask.superlayer == nil" Hooks/AxsBeautifyRing.xm || { echo "radiusMask cache validity missing"; exit 1; }
grep -Fq "driver.lastPathBounds" Hooks/AxsBeautifyRing.xm || { echo "path cache missing"; exit 1; }
grep -Fq "driver.lastGradientDiag" Hooks/AxsBeautifyRing.xm || { echo "gradient cache missing"; exit 1; }
grep -Fq "driver.lastGlowGeomBounds" Hooks/AxsBeautifyRing.xm || { echo "glow geom cache missing"; exit 1; }
grep -Fq "BOOL geomChanged, BOOL colorChanged" Hooks/AxsBeautifyRing.xm || { echo "glow split rebuild missing"; exit 1; }
grep -Fq "static void axs_ring_refreshConfigSnapshot(void)" Hooks/AxsBeautifyRing.xm || { echo "config snapshot missing"; exit 1; }
grep -Fq "axs_ring_refreshConfigSnapshot();" Hooks/AxsBeautifyRing.xm || { echo "snapshot refresh call missing"; exit 1; }
grep -Fq "static BOOL axs_ring_tiltEnabled(void)" Hooks/AxsBeautifyRing.xm || { echo "tiltEnabled getter missing"; exit 1; }
grep -Fq "static double axs_ring_tiltAngle(void)" Hooks/AxsBeautifyRing.xm || { echo "tiltAngle getter missing"; exit 1; }
grep -Fq "static int axs_ring_containerDockSide(UIView *container)" Hooks/AxsBeautifyRing.xm || { echo "dock side probe missing"; exit 1; }
grep -Fq "isLeftDocked" Hooks/AxsBeautifyRing.xm || { echo "left side internal probe missing"; exit 1; }
grep -Fq "isRightDocked" Hooks/AxsBeautifyRing.xm || { echo "right side internal probe missing"; exit 1; }
grep -Fq "CATransform3DRotate(CATransform3DIdentity, (CGFloat)rad, 0.0, 1.0, 0.0)" Hooks/AxsBeautifyRing.xm || { echo "rotationY transform missing"; exit 1; }
! grep -Fq "CATransform3DMakeRotation((CGFloat)rad, 0.0, 0.0, 1.0)" Hooks/AxsBeautifyRing.xm || { echo "old 2D rotation.z tilt still present"; exit 1; }
grep -Fq "tiltRotation.m14 = -sinRad * AXS_TILT_M34;" Hooks/AxsBeautifyRing.xm || { echo "m14 perspective term missing (.65 root fix)"; exit 1; }
grep -Fq "tiltRotation.m34 =  cosRad * AXS_TILT_M34;" Hooks/AxsBeautifyRing.xm || { echo "m34*cos perspective term missing (.65 root fix)"; exit 1; }
! grep -Fq "tiltRotation.m34 = AXS_TILT_M34;" Hooks/AxsBeautifyRing.xm || { echo "old broken m34-only write still present"; exit 1; }
grep -Fq "#define AXS_TILT_PERSPECTIVE_GAIN  (2.6)" Hooks/AxsBeautifyRing.xm || { echo "perspective gain missing"; exit 1; }
grep -Fq "rad = rad * AXS_TILT_PERSPECTIVE_GAIN;" Hooks/AxsBeautifyRing.xm || { echo "perspective gain application missing"; exit 1; }
grep -Fq "side * angle * M_PI / 180.0" Hooks/AxsBeautifyRing.xm || { echo "tilt angle conversion missing"; exit 1; }
grep -Fq "fabs(t.m13) < 1e-4 && fabs(t.m23) < 1e-4" Hooks/AxsBeautifyRing.xm || { echo "3D perspective cleanBase guard missing"; exit 1; }
grep -Fq "t.m13 = 0; t.m23 = 0; t.m31 = 0; t.m32 = 0; t.m34 = 0;" Hooks/AxsBeautifyRing.xm || { echo "3D perspective strip on reset missing"; exit 1; }
grep -Fq "static void axs_ring_resetTilt(AXSRingLinkDriver *driver)" Hooks/AxsBeautifyRing.xm || { echo "tilt reset missing"; exit 1; }
grep -Fq "axs_ring_resetTilt(driver);" Hooks/AxsBeautifyRing.xm || { echo "tilt reset call missing"; exit 1; }
grep -Fq "axs_ring_applyTilt(driver);" Hooks/AxsBeautifyRing.xm || { echo "per-frame tilt apply missing"; exit 1; }
grep -Fq "side = axs_ring_containerDockSide(container);" Hooks/AxsBeautifyRing.xm || { echo "tilt side gate missing"; exit 1; }
grep -Fq 'objc_getClass("SCFloatingInteractionOverlayView")' Hooks/AxsBeautifyRing.xm || { echo "overlay class probe missing"; exit 1; }
grep -Fq "static UIView *axs_ring_findTiltOverlay(UIView *container)" Hooks/AxsBeautifyRing.xm || { echo "overlay finder missing"; exit 1; }
! grep -Fq "ov.layer.transform = owant;" Hooks/AxsBeautifyRing.xm || { echo "overlay inverse 3D still written (must stay planar)"; exit 1; }
grep -Fq "overlayAncestorTilted" Hooks/AxsBeautifyRing.xm || { echo "overlay ancestor tilt check missing"; exit 1; }
grep -Fq "ov.frame = inSuper;" Hooks/AxsBeautifyRing.xm || { echo "overlay projected hit-frame sync missing"; exit 1; }
! grep -Fq "ov.userInteractionEnabled = NO" Hooks/AxsBeautifyRing.xm || { echo "overlay interaction disabled"; exit 1; }
grep -Fq "axs_ring_tiltCollectHitRegions" Hooks/AxsBeautifyRing.xm || { echo "hit-region probe missing"; exit 1; }
grep -Fq "static NSArray *axs_ring_collectVisualHosts" Hooks/AxsBeautifyRing.xm || { echo "visual host collector missing"; exit 1; }
grep -Fq "static BOOL axs_ring_isOverlayNode(UIView *v)" Hooks/AxsBeautifyRing.xm || { echo "overlay node classifier missing"; exit 1; }
grep -Fq "static BOOL axs_ring_subtreeHasSceneContent(UIView *v)" Hooks/AxsBeautifyRing.xm || { echo "scene content classifier missing"; exit 1; }
grep -Fq "_UIScenePresentationView" Hooks/AxsBeautifyRing.xm || { echo "scene presentation content root missing"; exit 1; }
grep -Fq "axs_ring_subtreeHasOverlay(wp)" Hooks/AxsBeautifyRing.xm || { echo "overlay intersection guard missing"; exit 1; }
grep -Fq "tiltVisualBase" Hooks/AxsBeautifyRing.xm || { echo "per-host nativeBase dict missing"; exit 1; }
grep -Fq "valueWithCATransform3D:nativeBase" Hooks/AxsBeautifyRing.xm || { echo "nativeBase cache write missing"; exit 1; }
! grep -Fq "driver.tiltBaseTransform = cur;" Hooks/AxsBeautifyRing.xm || { echo "old single-host base sampling still present"; exit 1; }
grep -Fq "renderScale > 0.92" Hooks/AxsBeautifyRing.xm || { echo "centerLarge ratio gate missing"; exit 1; }
grep -Fq "leftGap <= 24.0" Hooks/AxsBeautifyRing.xm || { echo "screen left-gap gate missing"; exit 1; }
grep -Fq "ring tilt VISUAL HOSTS (beautify.95)" Hooks/AxsBeautifyRing.xm || { echo "visual hosts log missing"; exit 1; }
grep -Fq "ring tilt 3D apply (beautify.95)" Hooks/AxsBeautifyRing.xm || { echo "3D apply log missing"; exit 1; }
grep -Fq "ring tilt 3D reset (beautify.95)" Hooks/AxsBeautifyRing.xm || { echo "3D reset log missing"; exit 1; }
grep -Fq "residual(m13=" Hooks/AxsBeautifyRing.xm || { echo "reset residual log missing"; exit 1; }
grep -Fq "corners=%@" Hooks/AxsBeautifyRing.xm || { echo "projection corners log missing"; exit 1; }
grep -Fq "userInt=%d ges=%@" Hooks/AxsBeautifyRing.xm || { echo "hit region interaction log missing"; exit 1; }
grep -Fq "static NSString *axs_ring_nsTransform3D" Hooks/AxsBeautifyRing.xm || { echo "3D transform describe helper missing"; exit 1; }
! grep -Eq "void \(\\^(walk|recurse|traverse)\)" Hooks/AxsBeautifyRing.xm || { echo "recursive block self-capture pattern present"; exit 1; }
grep -Fq "static void axs_ring_tiltLogPreferenceSources" Hooks/AxsBeautifyRing.xm || { echo "pref dual-source logger missing"; exit 1; }
grep -Fq "ring tilt PREFS plistPath=" Hooks/AxsBeautifyRing.xm || { echo "pref dual-source log line missing"; exit 1; }
grep -Fq "snapshotMismatch" Hooks/AxsBeautifyRing.xm || { echo "pref snapshot mismatch detection missing"; exit 1; }
grep -Fq "wrongDomain" Hooks/AxsBeautifyRing.xm || { echo "pref wrong-domain detection missing"; exit 1; }
grep -Fq "static void axs_ring_tiltLogDockState" Hooks/AxsBeautifyRing.xm || { echo "dock multi-state logger missing"; exit 1; }
grep -Fq "ring tilt DOCK container=" Hooks/AxsBeautifyRing.xm || { echo "dock log line missing"; exit 1; }
grep -Fq "leftGap" Hooks/AxsBeautifyRing.xm || { echo "dock geometry edge-gap probe missing"; exit 1; }
grep -Fq "static void axs_ring_tiltDumpHierarchy" Hooks/AxsBeautifyRing.xm || { echo "hierarchy dump missing"; exit 1; }
grep -Fq "subT=%@ presT=%@" Hooks/AxsBeautifyRing.xm || { echo "hierarchy sublayer/presentation transform fields missing"; exit 1; }
grep -Fq "hasBG=%d" Hooks/AxsBeautifyRing.xm || { echo "hierarchy background/content/overlay flags missing"; exit 1; }
grep -Fq "static NSString *axs_ring_tiltNativeBaseDesc" Hooks/AxsBeautifyRing.xm || { echo "native base transform reader missing"; exit 1; }
grep -Fq "ring native chain probe (beautify.95)" Hooks/AxsBeautifyRing.xm || { echo "native chain probe log missing"; exit 1; }
grep -Fq "REMOTE_SCENE_ROOT" Hooks/AxsBeautifyRing.xm || { echo "remote scene root marker missing"; exit 1; }
grep -Fq "CONTENT_WRAPPER" Hooks/AxsBeautifyRing.xm || { echo "content wrapper host missing"; exit 1; }
grep -Fq "BACKGROUND_WRAPPER" Hooks/AxsBeautifyRing.xm || { echo "background wrapper host missing"; exit 1; }
grep -Fq "wp.superview == container" Hooks/AxsBeautifyRing.xm || { echo "wrapper climb-to-container-direct-child missing"; exit 1; }
grep -Fq "tiltVisualClips" Hooks/AxsBeautifyRing.xm || { echo "clips original-value cache missing"; exit 1; }
grep -Fq "h.clipsToBounds = NO;" Hooks/AxsBeautifyRing.xm || { echo "tilt-time clip release missing"; exit 1; }
grep -Fq "ring tilt HOST_EVICTED" Hooks/AxsBeautifyRing.xm || { echo "host-evicted restore missing"; exit 1; }
! grep -Fq "[sceneRoots containsObject:v]) \[hosts addObject" Hooks/AxsBeautifyRing.xm || { echo "remote root still chosen as host"; exit 1; }
grep -Fq "static BOOL axs_ring_tiltMatrixClean" Hooks/AxsBeautifyRing.xm || { echo "matrix clean check missing"; exit 1; }
grep -Fq "static BOOL axs_ring_tiltMatrixFinite" Hooks/AxsBeautifyRing.xm || { echo "matrix finite check missing"; exit 1; }
grep -Fq "ring tilt BASE_CLEAN" Hooks/AxsBeautifyRing.xm || { echo "BASE_CLEAN log missing"; exit 1; }
grep -Fq "BASE_PENDING" Hooks/AxsBeautifyRing.xm || { echo "BASE_PENDING log missing"; exit 1; }
grep -Fq "ring tilt BASE_STALE" Hooks/AxsBeautifyRing.xm || { echo "BASE_STALE log missing"; exit 1; }
grep -Fq "ring tilt HOST_EVICTED" Hooks/AxsBeautifyRing.xm || { echo "HOST_EVICTED log missing"; exit 1; }
grep -Fq "ring tilt SAFE_ABORT" Hooks/AxsBeautifyRing.xm || { echo "SAFE_ABORT log missing"; exit 1; }
grep -Fq "ring tilt CORNER_CLIP" Hooks/AxsBeautifyRing.xm || { echo "CORNER_CLIP log missing"; exit 1; }
grep -Fq "ring tilt ZORDER" Hooks/AxsBeautifyRing.xm || { echo "ZORDER log missing"; exit 1; }
grep -Fq "AxsTiltCornerMask" Hooks/AxsBeautifyRing.xm || { echo "plugin corner mask missing"; exit 1; }
grep -Fq "static CGFloat axs_ring_tiltProbeCornerRadius" Hooks/AxsBeautifyRing.xm || { echo "corner radius probe missing"; exit 1; }
grep -Fq "#define AXS_TILT_SIDE_SIGN    (-1.0)" Hooks/AxsBeautifyRing.xm || { echo "sideSign direction flip missing"; exit 1; }
grep -Fq "want.m11 < 0.02" Hooks/AxsBeautifyRing.xm || { echo "scale-degradation guard missing"; exit 1; }
grep -Fq "cornersFinite" Hooks/AxsBeautifyRing.xm || { echo "projection finite guard missing"; exit 1; }
grep -Fq "bringSubviewToFront:ov" Hooks/AxsBeautifyRing.xm || { echo "overlay z-order fix missing"; exit 1; }
! grep -Fq "#define AXS_TILT_SIDE_SIGN    (1.0)" Hooks/AxsBeautifyRing.xm || { echo "old unflipped sideSign still present"; exit 1; }
grep -Fq "METADATA_TYPE_SKIP" Hooks/AxsBeautifyRing.xm || { echo "metadata type skip log missing"; exit 1; }
grep -Fq "COLLECT_NODE_EXCEPTION" Hooks/AxsBeautifyRing.xm || { echo "per-node exception log missing"; exit 1; }
grep -Fq "HOST_CLASSIFY" Hooks/AxsBeautifyRing.xm || { echo "host classify marker missing"; exit 1; }
grep -Fq "DOCKED_ITEM_PROBE" Hooks/AxsBeautifyRing.xm || { echo "docked item probe missing"; exit 1; }
grep -Fq "hasCALayerHost" Hooks/AxsBeautifyRing.xm || { echo "CALayerHost detection missing"; exit 1; }
grep -Fq '@{@"axsNode": container}' Hooks/AxsBeautifyRing.xm || { echo "dict-tuple initial push missing"; exit 1; }
! grep -Fq 'UIView \*v = item\[@"v"\];' Hooks/AxsBeautifyRing.xm || { echo "crash pattern: bare node read as dict still present"; exit 1; }
grep -Fq "ALL_WINDOWS_PROBE" Hooks/AxsBeautifyRing.xm || { echo "all-windows probe missing"; exit 1; }
grep -Fq "DOCK_MANAGER_PROBE" Hooks/AxsBeautifyRing.xm || { echo "dock manager probe missing"; exit 1; }
grep -Fq "DOCK_RECORD_PROBE" Hooks/AxsBeautifyRing.xm || { echo "dock record probe missing"; exit 1; }
grep -Fq "LAYER_TREE_PROBE" Hooks/AxsBeautifyRing.xm || { echo "layer tree probe missing"; exit 1; }
grep -Fq "LAYER_TREE_MISSING_CONTENT" Hooks/AxsBeautifyRing.xm || { echo "layer-tree content gate missing"; exit 1; }
grep -Fq "STALE_HOST_EVICT" Hooks/AxsBeautifyRing.xm || { echo "stale host eviction missing"; exit 1; }
grep -Fq "connectedScenes" Hooks/AxsBeautifyRing.xm || { echo "multi-window scan missing"; exit 1; }
grep -Fq "DOCK_TRANSITION_SNAP" Hooks/AxsBeautifyRing.xm || { echo "dock transition snap missing"; exit 1; }
grep -Fq "SNAP WINDOW TREE" Hooks/AxsBeautifyRing.xm || { echo "snapshot window tree missing"; exit 1; }
grep -Fq "DockedFloatingItem" Hooks/AxsBeautifyRing.xm || { echo "prefix docked-item match missing"; exit 1; }
grep -Fq "lastDockSnap" Hooks/AxsBeautifyRing.xm || { echo "dock flip state missing"; exit 1; }
grep -Fq "CONTAINER_SUB_HOST" Hooks/AxsBeautifyRing.xm || { echo "local wrapper host selection missing"; exit 1; }
grep -Fq "CONTAINER_SUB_HOST" Hooks/AxsBeautifyRing.xm || { echo "container sub host classifier missing"; exit 1; }
grep -Fq "role=probe-only" Hooks/AxsBeautifyRing.xm || { echo "wrapper demotion missing"; exit 1; }
grep -Fq "h != container && (h.clipsToBounds" Hooks/AxsBeautifyRing.xm || { echo "container native-corner preservation missing"; exit 1; }
grep -Fq "want.m11 < 0.02" Hooks/AxsBeautifyRing.xm || { echo "safe scale threshold missing"; exit 1; }
! grep -Fq "want.m11 < 0.35" Hooks/AxsBeautifyRing.xm || { echo "old 0.35 threshold still present"; exit 1; }
grep -Fq "static CATransform3D axs_ring_tiltStripPerspective" Hooks/AxsBeautifyRing.xm || { echo "strip perspective helper missing"; exit 1; }
grep -Fq "h.layer.sublayerTransform = want;" Hooks/AxsBeautifyRing.xm || { echo "sublayer transform write missing"; exit 1; }
grep -Fq "BOOL hIsScene" Hooks/AxsBeautifyRing.xm || { echo "scene-root branch missing"; exit 1; }
grep -Fq "SCENE_HOST" Hooks/AxsBeautifyRing.xm || { echo "scene host selection missing"; exit 1; }
grep -Fq "HOST_CLASSIFY LOCAL_WRAPPER role=host" Hooks/AxsBeautifyRing.xm || { echo "local wrapper host classify missing"; exit 1; }
grep -Fq "hasDockedVisualHost" Hooks/AxsBeautifyRing.xm || { echo "docked visual host priority missing"; exit 1; }
grep -Fq "DOCKED_ITEM_NEVER_HOST" Hooks/AxsBeautifyRing.xm || { echo "docked never-host marker missing"; exit 1; }
grep -Fq "DOCKED_ITEM_SUB_SKIPPED" Hooks/AxsBeautifyRing.xm || { echo "docked sub skip marker missing"; exit 1; }
grep -Fq "axs_ring_insideDockedItemSubtree" Hooks/AxsBeautifyRing.xm || { echo "docked subtree exclusion missing"; exit 1; }
grep -Fq "DOCKED_ITEM_SUB_HOST" Hooks/AxsBeautifyRing.xm && { echo "docked sub host must be removed (.83)"; exit 1; }
grep -Fq "DOCKED_ITEM_TAP_ROOT_VISUAL_HOST" Hooks/AxsBeautifyRing.xm && { echo "docked tap-root host must be removed (.83)"; exit 1; }
grep -Fq "LOCAL_WRAPPER_SKIPPED" Hooks/AxsBeautifyRing.xm || { echo "hidden wrapper host skip missing"; exit 1; }
grep -Fq "CATransform3D restore = (baseVal != nil) ? nativeBase" Hooks/AxsBeautifyRing.xm || { echo "full nativeBase restore on undock missing"; exit 1; }
grep -Fq "CATransform3D staleRestore = (sbaseVal != nil)" Hooks/AxsBeautifyRing.xm || { echo "full nativeBase restore on stale evict missing"; exit 1; }
grep -Fq "CATransform3D oldRestore = (obaseVal != nil)" Hooks/AxsBeautifyRing.xm || { echo "full nativeBase restore on host evict missing"; exit 1; }
grep -Fq "CATransform3D safeRestore = (baseVal != nil)" Hooks/AxsBeautifyRing.xm || { echo "full nativeBase restore on SAFE_ABORT missing"; exit 1; }
grep -Fq "CATransform3D restore = (baseVal != nil) ? [baseVal CATransform3DValue]" Hooks/AxsBeautifyRing.xm || { echo "full nativeBase restore on detach missing"; exit 1; }
grep -Fq "SHADOW_SIB_ADDED" Hooks/AxsBeautifyRing.xm || { echo "shadow sibling completion missing"; exit 1; }
grep -Fq "NSMutableArray *hosts = [NSMutableArray arrayWithArray:axs_ring_collectVisualHosts" Hooks/AxsBeautifyRing.xm || { echo "mutable hosts for shadow completion missing"; exit 1; }
grep -Fq "(accepted: window-hidden docked steady, .95)" Hooks/AxsBeautifyRing.xm || { echo "window-hidden sibling acceptance missing"; exit 1; }
grep -Fq "ring tilt SHADOW_PROBE" Hooks/AxsBeautifyRing.xm || { echo "shadow probe diagnostics missing"; exit 1; }
grep -Fq "ring tilt SHADOW_NEUTRALIZED" Hooks/AxsBeautifyRing.xm || { echo "shadow neutralization missing"; exit 1; }
grep -Fq "ring tilt SHADOW_RESTORED" Hooks/AxsBeautifyRing.xm || { echo "shadow restore missing"; exit 1; }
grep -Fq "光圈(ring)/光晕" Hooks/AxsBeautifyRing.xm || { echo "decor layers follow tilt missing"; exit 1; }
grep -Fq "CATransform3D want = shouldTilt ? tiltRotation : CATransform3DIdentity;" Hooks/AxsBeautifyRing.xm || { echo "decor tilt matrix missing"; exit 1; }
grep -Fq "CGRect refBounds = container.bounds;" Hooks/AxsBeautifyRing.xm || { echo "stable sibling size ref missing"; exit 1; }
grep -Fq "sc_handleFullscreenTap:" Hooks/AxsFullscreenProbe.xm || { echo "probe tap hook missing"; exit 1; }
grep -Fq "sc_floatingContainerViewDidRequestFullscreen:" Hooks/AxsFullscreenProbe.xm || { echo "probe request hook missing"; exit 1; }
grep -Fq "promoteSceneToFullscreenForSession:completion:" Hooks/AxsFullscreenProbe.xm || { echo "probe promoteSession hook missing"; exit 1; }
grep -Fq "sc_promoteFrontmostFloatingSceneToFullscreen" Hooks/AxsFullscreenProbe.xm || { echo "probe promoteFrontmost hook missing"; exit 1; }
grep -Fq "axs_fs_argsAreObjects" Hooks/AxsFullscreenProbe.xm || { echo "probe args-safety guard missing"; exit 1; }
grep -Fq "splitBeautifyDismissAnimEnabled" Hooks/AxsDismissEffect.xm || { echo "dismiss switch key missing"; exit 1; }
grep -Fq "DME module loaded in SpringBoard" Hooks/AxsDismissEffect.xm || { echo "dismiss load log missing"; exit 1; }
grep -Fq "card hidden behind dissolve" Hooks/AxsDismissEffect.xm || { echo "card hide-on-dissolve missing"; exit 1; }
grep -Fq "static BOOL axs_dm_emitParticlesFromView" Hooks/AxsDismissEffect.xm || { echo "emit result status missing"; exit 1; }
grep -Fq "sc_closeSession:" Hooks/AxsDismissEffect.xm || { echo "dismiss closeSession hook missing"; exit 1; }
grep -Fq "overlay.windowScene = host.windowScene" Hooks/AxsMetalSand.xm || { echo "dismiss windowScene fix missing"; exit 1; }
grep -Fq "axs_dm_sigMatches" Hooks/AxsDismissEffect.xm || { echo "dismiss sig guard missing"; exit 1; }
grep -Fq "splitBeautifyDismissStyle" Hooks/AxsDismissEffect.xm || { echo "dismiss style key missing"; exit 1; }
grep -Fq "AXSDismissStyleGlass" Hooks/AxsDismissEffect.xm || { echo "dismiss style enum missing"; exit 1; }
grep -Fq "style=%ld(%@)" Hooks/AxsDismissEffect.xm || { echo "dismiss style log missing"; exit 1; }
grep -Fq "AXSDismissStyleColorSand" Hooks/AxsDismissEffect.xm || { echo "ColorSand enum missing"; exit 1; }
! grep -Fq "axs_dm_emitColorSand" Hooks/AxsDismissEffect.xm || { echo "stale UIView ColorSand emitter still present"; exit 1; }
grep -Fq "axs_open_endWipeReveal" Hooks/AxsDismissEffect.xm || { echo "final handoff missing"; exit 1; }
grep -Fq "axs_open_bgTexture" Hooks/AxsDismissEffect.xm || { echo "bg-color texture missing"; exit 1; }
! grep -Fq "UIViewAnimationOptionCurve" Hooks/AxsDismissEffect.xm || { echo "stale UIView animation path still present"; exit 1; }
! grep -Fq "emit: sand cleaned grains=" Hooks/AxsDismissEffect.xm || { echo "stale CPU sand log still present"; exit 1; }
grep -Fq "emit: gpu engine active" Hooks/AxsDismissEffect.xm || { echo "gpu engine log missing"; exit 1; }
grep -Fq "axs_dm_styleBaseDuration" Hooks/AxsDismissEffect.xm || { echo "per-style base duration table missing"; exit 1; }
grep -Fq "axs_metalSandPlay(shot, sourceFrameInWindow, duration," Hooks/AxsDismissEffect.xm || { echo "Metal call with style+density missing"; exit 1; }
grep -Fq "static CGFloat axs_dm_speedScale" Hooks/AxsDismissEffect.xm || { echo "speed scale fn missing"; exit 1; }
grep -Fq "splitBeautifyDismissSpeed" Hooks/AxsDismissEffect.xm || { echo "speed key missing in source"; exit 1; }
grep -Fq "axs_dm_styleBaseDuration(style) * speedScale" Hooks/AxsDismissEffect.xm || { echo "style speed scaling missing"; exit 1; }
grep -Fq "static CGFloat axs_dm_densityScale" Hooks/AxsDismissEffect.xm || { echo "density scale fn missing"; exit 1; }
grep -Fq "splitBeautifyDismissDensity" Hooks/AxsDismissEffect.xm || { echo "density key missing in source"; exit 1; }
grep -Fq "openMode" Hooks/AxsMetalSand.xm || { echo "shader openMode branch missing"; exit 1; }
grep -Fq "axs_metalAssemblePlay" Hooks/AxsMetalSand.xm || { echo "assemble entry missing in Metal"; exit 1; }
grep -Fq "axs_metalAssemblePlay" Hooks/AxsDismissEffect.xm || { echo "assemble call missing in dismiss"; exit 1; }
grep -Fq "SCFloatingContainerView" Hooks/AxsDismissEffect.xm || { echo "open visibility hook missing"; exit 1; }
grep -Fq "msgSendSuper" Hooks/AxsDismissEffect.xm || { echo "super-forward safety missing"; exit 1; }
grep -Fq "axs_open_lastDismissHide" Hooks/AxsDismissEffect.xm || { echo "dismiss-restore suppression missing"; exit 1; }
grep -Fq "splitBeautifyOpenAnimEnabled" Hooks/AxsDismissEffect.xm || { echo "open switch key missing in source"; exit 1; }
grep -Fq "splitBeautifyOpenStyle" Hooks/AxsDismissEffect.xm || { echo "open style reader missing in source"; exit 1; }
grep -Fq "AXS_MSD_SHADER_CLASSIC" Hooks/AxsMetalSand.xm || { echo "classic shader missing"; exit 1; }
grep -Fq "snapshotViewAfterScreenUpdates:YES" Hooks/AxsDismissEffect.xm || { echo "system snapshot capture missing"; exit 1; }
grep -Fq "bezierPathWithRoundedRect:" Hooks/AxsDismissEffect.xm || { echo "cover corner clip missing"; exit 1; }
grep -Fq "axs_dm_imageIsBlank(UIImage *img);" Hooks/AxsDismissEffect.xm || { echo "blank probe forward decl missing"; exit 1; }
grep -Fq "OWNERSHIP HANDOFF for BOTH paths" Hooks/AxsDismissEffect.xm || { echo "dual-branch ownership handoff missing"; exit 1; }
grep -Fq "CHECK THE OWNERSHIP WINDOW FIRST" Hooks/AxsDismissEffect.xm || { echo "ownership-first check order missing"; exit 1; }
grep -Fq "axs_open_openActiveUntil = CACurrentMediaTime() + duration + 1.5;" Hooks/AxsDismissEffect.xm || { echo "extended ownership window missing"; exit 1; }
grep -Fq "static void axs_probe_dumpTOJBClasses(void)" Hooks/AxsDismissEffect.xm || { echo "TOJB class probe missing"; exit 1; }
grep -Fq "objc_getClassList(classes, count)" Hooks/AxsDismissEffect.xm || { echo "TOJB class enumeration missing"; exit 1; }
grep -Fq "class_copyMethodList(cls, &mcount)" Hooks/AxsDismissEffect.xm || { echo "TOJB method enumeration missing"; exit 1; }
grep -Fq "static void axs_probe_dumpTouchChain(UIView *touchView, CGPoint touchLoc)" Hooks/AxsDismissEffect.xm || { echo "touch chain probe missing"; exit 1; }
grep -Fq "static void axs_probe_captureView(UIView *v, NSString *label)" Hooks/AxsDismissEffect.xm || { echo "icon capture probe missing"; exit 1; }
grep -Fq "[v snapshotViewAfterScreenUpdates:YES]" Hooks/AxsDismissEffect.xm || { echo "probe hierarchy snapshot missing"; exit 1; }
grep -Fq "[v drawViewHierarchyInRect:bounds afterScreenUpdates:YES]" Hooks/AxsDismissEffect.xm || { echo "probe offscreen render missing"; exit 1; }
grep -Fq "axs_probe_dumpTOJBClasses();" Hooks/AxsDismissEffect.xm || { echo "TOJB probe not invoked"; exit 1; }
grep -Fq "axs_probe_dumpTouchChain(touchView, loc);" Hooks/AxsDismissEffect.xm || { echo "touch chain probe not invoked"; exit 1; }
grep -Fq "static BOOL axs_open_realRevealStyle(void)" Hooks/AxsDismissEffect.xm || { echo "real reveal style getter missing"; exit 1; }
grep -Fq "@interface AXSOpenRevealDriver" Hooks/AxsDismissEffect.xm || { echo "reveal mask driver missing"; exit 1; }
grep -Fq "[self paintAtTime:t]" Hooks/AxsDismissEffect.xm || { echo "reveal mask clock missing"; exit 1; }
grep -Fq 'texKind = @"real-reveal";' Hooks/AxsDismissEffect.xm || { echo "real reveal texture marker missing"; exit 1; }
grep -Fq "axs_open_revealLive = wantRealReveal;" Hooks/AxsDismissEffect.xm || { echo "real reveal keep-live missing"; exit 1; }
grep -Fq "axs_metalAssembleStartTime(renderer)" Hooks/AxsDismissEffect.xm || { echo "reveal shared clock missing"; exit 1; }
grep -Fq "void axs_msd_setCornerKill(uint32_t on, float radius)" Hooks/AxsMetalSand.xm || { echo "corner kill setter missing"; exit 1; }
grep -Fq "uint cornerKill;" Hooks/AxsMetalSand.xm || { echo "corner kill MSL uniform fields missing"; exit 1; }
grep -Fq "u.cornerKill = sMsdCornerKill;" Hooks/AxsMetalSand.xm || { echo "corner kill uniform fill missing"; exit 1; }
grep -Fq "outO.fade=born*gone*kill;" Hooks/AxsMetalSand.xm || { echo "classic corner kill fade missing"; exit 1; }
grep -Fq "axs_msd_setCornerKill(1u, (float)rr)" Hooks/AxsDismissEffect.xm || { echo "real reveal corner kill arm missing"; exit 1; }
grep -Fq "OPEN real reveal corner kill armed radius" Hooks/AxsDismissEffect.xm || { echo "corner kill log missing"; exit 1; }
grep -Fq "radius:(CGFloat)radius" Hooks/AxsDismissEffect.xm || { echo "reveal radius param missing"; exit 1; }
grep -Fq "CGFloat kill = 1.0f - axs_open_smoothstep196(-1.5f, 1.5f, dOut);" Hooks/AxsDismissEffect.xm || { echo "corner-aware mask SDF missing"; exit 1; }
grep -Fq "axs_open_staticMaskKey" Hooks/AxsDismissEffect.xm || { echo "static hide-mask key missing"; exit 1; }
grep -Fq "if (!realReveal && card.layer.mask != nil) card.layer.mask = nil;" Hooks/AxsDismissEffect.xm || { echo "pre-driver mask keep missing"; exit 1; }
grep -Fq "radius:revealRadius" Hooks/AxsDismissEffect.xm || { echo "reveal radius passthrough missing"; exit 1; }
grep -Fq "self.cornerRadius;   // .199: rounded-rect SDF needs -r" Hooks/AxsDismissEffect.xm || { echo "mask SDF minus-r missing"; exit 1; }
grep -Fq "min(max(q.x,q.y),0.0)-u.cornerRadius;" Hooks/AxsMetalSand.xm || { echo "metal cornerKill SDF minus-r missing"; exit 1; }
grep -Fq "bezierPathWithRoundedRect:glow.bounds" Hooks/AxsBeautifyRing.xm || { echo "glow mask rounded outer frame missing"; exit 1; }
grep -Fq "cornerRadius:(pathRadius + pad)" Hooks/AxsBeautifyRing.xm || { echo "glow mask concentric corner radius missing"; exit 1; }
! grep -Fq "bezierPathWithRect:glow.bounds" Hooks/AxsBeautifyRing.xm || { echo "old square glow mask frame still present"; exit 1; }
grep -Fq "CGFloat pad = MAX(innerBlur, outerBlur) * 2.0 + lineWidth + 8.0;" Hooks/AxsBeautifyRing.xm || { echo "glow pad 2x blur fallback missing"; exit 1; }
grep -Fq "fabs(driver.lastGlowGeomPad - pad) > 0.5" Hooks/AxsBeautifyRing.xm || { echo "glow pad geom-change gate missing"; exit 1; }
grep -Fq "CGFloat innerOp = 0.50 * scale * bright;" Hooks/AxsBeautifyRing.xm || { echo "glow inner opacity boost missing"; exit 1; }
grep -Fq "CGFloat outerOp = 0.24 * scale * bright;" Hooks/AxsBeautifyRing.xm || { echo "glow outer opacity boost missing"; exit 1; }
grep -Fq "1.0 - (range - 116.0) / 84.0 * 0.18, 0.8, 1.0" Hooks/AxsBeautifyRing.xm || { echo "glow wide-range decay relax missing"; exit 1; }
grep -Fq "axs_ring_glowBrightness() / 100.0 * 2.0" Hooks/AxsBeautifyRing.xm || { echo "glow 200pct brightness factor missing"; exit 1; }
grep -Fq "float axsTransferDepart(float2 unit, uint mode, float hf)" Hooks/AxsMetalSand.xm || { echo "staged depart clock missing"; exit 1; }
grep -Fq "float axsTransferArrive(float2 unit, uint mode, float hf)" Hooks/AxsMetalSand.xm || { echo "staged arrive clock missing"; exit 1; }
grep -Fq "if (u.openMode == 4u)" Hooks/AxsMetalSand.xm || { echo "source cover pass missing"; exit 1; }
grep -Fq "if (u.openMode == 5u)" Hooks/AxsMetalSand.xm || { echo "target deposit pass missing"; exit 1; }
grep -Fq "AXSDockFlightDriver" Hooks/AxsDismissEffect.xm || { echo "real-window flight driver missing"; exit 1; }
grep -Fq "static UIView *axs_dock_findDockedItem" Hooks/AxsDismissEffect.xm || { echo "real docked-item finder missing"; exit 1; }
grep -Fq "DockedFloatingItem" Hooks/AxsDismissEffect.xm || { echo "real side-window class lookup missing"; exit 1; }
grep -Fq "AXSDockFlightDriver" Hooks/AxsDismissEffect.xm || { echo "flight driver missing"; exit 1; }
grep -Fq "unsigned axsMiniHash(unsigned x)" Hooks/AxsMetalSand.xm || { echo "reference MiniPipeline hash missing"; exit 1; }
grep -Fq "axsMiniOrder(mx,my,dir)*0.66f" Hooks/AxsMetalSand.xm || { echo "reference departure 0.66 missing"; exit 1; }
grep -Fq "cols = 96; rows = 144;" Hooks/AxsMetalSand.xm || { echo "reference 96x144 grid missing"; exit 1; }
! grep -Fq "self.dstView.hidden = YES;" Hooks/AxsDismissEffect.xm || { echo "dst hidden restore still present (window vanishes)"; exit 1; }
grep -Fq "srcShot = axs_open_cachedCardSnapshotForView(container);" Hooks/AxsDismissEffect.xm || { echo "dock cached float snapshot missing"; exit 1; }
grep -Fq "void)paintRealMask:(CGFloat)t" Hooks/AxsDismissEffect.xm || { echo "real-view per-cell mask missing"; exit 1; }
grep -Fq "self.realMask.contents = (__bridge id)img;" Hooks/AxsDismissEffect.xm || { echo "real-view mask attach missing"; exit 1; }
! grep -Fq "CATransform3DConcat(persp, rot)" Hooks/AxsDismissEffect.xm || { echo "stale R-concat tilt still present"; exit 1; }
! grep -Fq "[win.layer addSublayer:self.dstLayer]" Hooks/AxsDismissEffect.xm || { echo "fake snapshot layer still present"; exit 1; }
! grep -Fq "for (uint32_t pass = 4u; pass <= 5u; pass++)" Hooks/AxsMetalSand.xm || { echo "old puzzle tile pass still present"; exit 1; }
grep -Fq "if (openMode == 1u || openMode == 3u) sMsdActiveOpenRenderer = renderer;" Hooks/AxsMetalSand.xm || { echo "transfer renderer handle missing"; exit 1; }
! grep -Fq "axs_open_interceptUntil = CACurrentMediaTime() + duration + 1.5" Hooks/AxsDismissEffect.xm || { echo "dock still swallows native animation"; exit 1; }
grep -Fq "DOCK FLIGHT play" Hooks/AxsDismissEffect.xm || { echo "dock flight log missing"; exit 1; }
grep -Fq "self.realMask = mask;" Hooks/AxsDismissEffect.xm || { echo "true-view mask missing"; exit 1; }
grep -Fq "srcTilt:srcTiltRad" Hooks/AxsDismissEffect.xm || { echo "src tilt wiring missing"; exit 1; }
grep -Fq "dstTilt:dstTiltRad" Hooks/AxsDismissEffect.xm || { echo "dst tilt wiring missing"; exit 1; }
! grep -Fq "axs_dock_sceneSuppressed" Hooks/AxsDismissEffect.xm || { echo "scene suppress machinery still present"; exit 1; }
! grep -Fq "sub.hidden = YES;" Hooks/AxsDismissEffect.xm || { echo "item children hide still present (tap regression)"; exit 1; }
! grep -Fq "axs_dock_inContainerSubtree" Hooks/AxsDismissEffect.xm || { echo "container subtree guard still present (blocks scene stack)"; exit 1; }
grep -Fq "sceneRoots=%lu" Hooks/AxsDismissEffect.xm || { echo "scene diag missing"; exit 1; }
! grep -Fq "if (excluded) continue;" Hooks/AxsDismissEffect.xm || { echo "stale traversal-level exclusion still present"; exit 1; }
grep -Fq "static CGFloat axs_dock_sceneCornerRadiusAt" Hooks/AxsDismissEffect.xm || { echo "scene corner radius reader missing"; exit 1; }
grep -Fq "static NSArray *axs_dock_sceneRootsAt" Hooks/AxsDismissEffect.xm || { echo "scene stack collector missing"; exit 1; }
grep -Fq "CGFloat dockedVisualCorner = axs_dock_dockedRadius;" Hooks/AxsDismissEffect.xm || { echo "docked visual corner scale missing"; exit 1; }
grep -Fq "dockedVisualCorner *= dockW / floatW;" Hooks/AxsDismissEffect.xm || { echo "corner width-ratio scaling missing"; exit 1; }
grep -Fq "CGFloat srcCorner = toDock ? axs_dm_cornerRadiusForView(container)" Hooks/AxsDismissEffect.xm || { echo "src corner routing missing"; exit 1; }
grep -Fq "card.cornerRadius = 0.0f;" Hooks/AxsDismissEffect.xm || { echo "src radius via SDF missing"; exit 1; }
! grep -Fq "dstView.layer.cornerRadius;" Hooks/AxsDismissEffect.xm || { echo "container radius readback still present (corner=0 -> 12 square)"; exit 1; }
grep -Fq "BOOL axs_dock_probeBoost(void)" Hooks/AxsDismissEffect.xm || { echo "probe boost helper missing"; exit 1; }
grep -Fq "extern BOOL axs_dock_probeBoost(void);" Hooks/AxsBeautifyRing.xm || { echo "ring extern probe boost missing"; exit 1; }
grep -Fq "probeInterval = axs_dock_probeBoost() ? 0.1 : 1.0;" Hooks/AxsBeautifyRing.xm || { echo "dynamic probe interval missing"; exit 1; }
grep -Fq "DOCK SWALLOW anim=" Hooks/AxsDismissEffect.xm || { echo "subtree swallow diag missing"; exit 1; }
grep -Fq "walk = walk.superlayer;" Hooks/AxsDismissEffect.xm || { echo "subtree superlayer walk missing"; exit 1; }
grep -Fq "DOCK ENFORCE items=" Hooks/AxsDismissEffect.xm || { echo "enforce diag missing"; exit 1; }
grep -Fq "(duration + 0.18)" Hooks/AxsDismissEffect.xm || { echo "tail shortened missing"; exit 1; }
! grep -Fq "(duration + 2.0)" Hooks/AxsDismissEffect.xm || { echo "stale long tail still present"; exit 1; }
grep -Fq "void axs_dock_enforceDockedItemTilt(void)" Hooks/AxsDismissEffect.xm || { echo "item tilt enforcement missing"; exit 1; }
grep -Fq "extern void axs_dock_enforceDockedItemTilt(void);" Hooks/AxsBeautifyRing.xm || { echo "ring extern for item tilt missing"; exit 1; }
grep -Fq "axs_dock_enforceDockedItemTilt();" Hooks/AxsBeautifyRing.xm || { echo "ring per-frame item tilt call missing"; exit 1; }
grep -Fq "tiltRotation.m14 = -sinRad * (-1.0 / 600.0);" Hooks/AxsDismissEffect.xm || { echo "flight perspective matrix missing (handoff flat->persp switch)"; exit 1; }
grep -Fq "card.layer.mask = mask;" Hooks/AxsDismissEffect.xm || { echo "true-view mask attach missing"; exit 1; }
grep -Fq "static UIView *axs_dock_findContainerInWindow(UIWindow *win)" Hooks/AxsDismissEffect.xm || { echo "container finder missing"; exit 1; }
grep -Fq "CATransform3D want = CATransform3DConcat(axs_dock_containerNativeBase, tiltRotation);" Hooks/AxsDismissEffect.xm || { echo "adaptive container tilt write missing"; exit 1; }
grep -Fq "CATransform3DEqualToTransform(container.layer.transform, axs_dock_containerLastWritten)" Hooks/AxsDismissEffect.xm || { echo "adaptive base check missing"; exit 1; }
grep -Fq "contTilt=on baseValid=%d" Hooks/AxsDismissEffect.xm || { echo "enforce diag fields missing"; exit 1; }
grep -Fq "@property (nonatomic, weak) UIView *itemCard;" Hooks/AxsDismissEffect.xm || { echo "itemCard property missing"; exit 1; }
grep -Fq "driver.hidItem = YES;" Hooks/AxsDismissEffect.xm || { echo "item hide wiring missing"; exit 1; }          # .262: per-frame dock-channel suppression during flights + per-session dockedShot reset
grep -Fq "axs_dock_dockedShotValid = NO;" Hooks/AxsDismissEffect.xm || { echo "per-session dockedShot reset missing"; exit 1; }
grep -Fq "axs_dock_dockedShotCache = nil;" Hooks/AxsDismissEffect.xm || { echo "dockedShot cache clear missing"; exit 1; }
! grep -Fq "if (!v.hidden) v.hidden = YES;" Hooks/AxsDismissEffect.xm || { echo "stale per-frame suppression still present"; exit 1; }
grep -Fq "driver.realCard = container;" Hooks/AxsDismissEffect.xm || { echo "real-view card wiring missing"; exit 1; }
grep -Fq ".264: 图源=实时现拍的真实像素" Hooks/AxsDismissEffect.xm || { echo "real-pixel capture comment missing"; exit 1; }
grep -Fq "UIImage *srcShot = nil;" Hooks/AxsDismissEffect.xm || { echo "directional srcShot missing"; exit 1; }
grep -Fq "if (axs_dock_assembleInFlight) return;" Hooks/AxsDismissEffect.xm || { echo "enforce flight yield missing"; exit 1; }
grep -Fq "飞行期间 ENFORCE 完全让位" Hooks/AxsDismissEffect.xm || { echo "enforce yield comment missing"; exit 1; }
! grep -Fq "duration \* 0.4" Hooks/AxsDismissEffect.xm || { echo "stale mid-flight reveal still present"; exit 1; }          # .266: dst deposit layer restored (msOpenParticleAnimation architecture)
grep -Fq "deposited cell samples the same UV as its source cell" Hooks/AxsDismissEffect.xm || { echo "deposit comment missing"; exit 1; }
grep -Fq "UIImage *floatShot = nil;" Hooks/AxsDismissEffect.xm || { echo "rev floatShot capture missing"; exit 1; }
grep -Fq "self.savedMask = card.layer.mask;" Hooks/AxsDismissEffect.xm || { echo "mask save/restore missing"; exit 1; }
grep -Fq "perspScale:(CGFloat)perspScale" Hooks/AxsDismissEffect.xm || { echo "perspScale param missing"; exit 1; }
grep -Fq "axs_dock_dockedShotCache" Hooks/AxsDismissEffect.xm || { echo "docked shot cache missing"; exit 1; }
grep -Fq "extern void axs_ring_forceTiltOff(void);" Hooks/AxsDismissEffect.xm || { echo "ring force extern missing"; exit 1; }
grep -Fq "extern void axs_ring_forceTiltSync(void);" Hooks/AxsDismissEffect.xm || { echo "ring sync extern missing"; exit 1; }
grep -Fq "axs_ring_forceTiltOff();" Hooks/AxsDismissEffect.xm || { echo "forceTiltOff call missing"; exit 1; }
grep -cFq "axs_ring_forceTiltSync();" Hooks/AxsDismissEffect.xm || { echo "forceTiltSync calls missing"; exit 1; }
grep -Fq "UIImage *dstShot = nil;" Hooks/AxsDismissEffect.xm || { echo "dstShot local missing"; exit 1; }
grep -Fq "dstShot:(UIImage *)dstShot" Hooks/AxsDismissEffect.xm || { echo "dstShot param missing"; exit 1; }
grep -Fq "static CFTimeInterval axs_dock_lastFlightAt = 0;" Hooks/AxsDismissEffect.xm || { echo "lastFlightAt state missing"; exit 1; }
grep -Fq "(CACurrentMediaTime() - axs_dock_lastFlightAt) < 3.0" Hooks/AxsDismissEffect.xm || { echo "post-flight probe boost missing"; exit 1; }
grep -Fq "BOOL isDockItem = (delegate != nil && axs_dock_assembleInFlight" Hooks/AxsDismissEffect.xm || { echo "flight-window item swallow missing"; exit 1; }
! grep -Fq "dockSettleWindow" Hooks/AxsDismissEffect.xm || { echo "stale settle window still present"; exit 1; }
grep -Fq "UIImage *cachedFloat = axs_open_cachedCardSnapshotForView(container);" Hooks/AxsDismissEffect.xm || { echo "reverse cached float dst missing"; exit 1; }
grep -Fq "uint32_t arriveDir = toDock ? 3u : 5u;" Hooks/AxsDismissEffect.xm || { echo "direction spec missing"; exit 1; }
grep -Fq "BOOL isDockItem" Hooks/AxsDismissEffect.xm || { echo "dock-item animation swallow missing"; exit 1; }
! grep -Fq "container.layer.cornerRadius = axs_dock_dockedRadius;" Hooks/AxsDismissEffect.xm || { echo "container radius mutation still present (poisons glow)"; exit 1; }
! grep -Fq "container.layer.cornerRadius = axs_dock_floatRadius;" Hooks/AxsDismissEffect.xm || { echo "container radius restore still present (poisons glow)"; exit 1; }
grep -Fq "CGFloat dockTilt = (dockRight ? -1.0 : 1.0) * tiltAngle * 2.6 * M_PI / 180.0;" Hooks/AxsDismissEffect.xm || { echo "flight dockTilt missing"; exit 1; }
grep -Fq "CGFloat srcTiltRad = toDock ? 0.0 : dockTilt;" Hooks/AxsDismissEffect.xm || { echo "src tilt wiring missing"; exit 1; }
grep -Fq "CGFloat dstTiltRad = toDock ? dockTilt : 0.0;" Hooks/AxsDismissEffect.xm || { echo "dst tilt wiring missing"; exit 1; }
grep -Fq "BOOL preHid = NO;" Hooks/AxsDismissEffect.xm || { echo "preHid flow missing"; exit 1; }
grep -Fq "driver.hidCard = NO;" Hooks/AxsDismissEffect.xm || { echo "real-view visible wiring missing"; exit 1; }
grep -Fq "(CACurrentMediaTime() - axs_dock_dockedStateAt) > 3.0" Hooks/AxsDismissEffect.xm || { echo "dockedShot +3s timing missing"; exit 1; }          # .258: docked-state deep dump (locate the real visible tilt carrier)
grep -Fq "static void axs_dock_dumpDockedTree(UIView *root)" Hooks/AxsDismissEffect.xm || { echo "docked tree dump missing"; exit 1; }
grep -Fq "DOCK DUMP2 begin (dockedStateAt+2s)" Hooks/AxsDismissEffect.xm || { echo "dump trigger log missing"; exit 1; }
grep -Fq "m11=%.3f m14=%.4f m34=%.4f" Hooks/AxsDismissEffect.xm || { echo "dump transform fields missing"; exit 1; }
grep -Fq "dockItem.layer.transform = CATransform3DIdentity;" Hooks/AxsDismissEffect.xm || { echo "item transform reset missing"; exit 1; }
grep -Fq "axs_dock_flightGuardUntil" Hooks/AxsDismissEffect.xm || { echo "dock flight guard missing"; exit 1; }
grep -Fq "OPEN candidate skipped (dock flight guard" Hooks/AxsDismissEffect.xm || { echo "open dock-guard skip missing (double aggregation)"; exit 1; }
grep -Fq "CGRectIntersectsRect(cf, axs_dock_guardFrameA)" Hooks/AxsDismissEffect.xm || { echo "guard frame intersect missing"; exit 1; }
grep -Fq "[oldDrv stop]" Hooks/AxsDismissEffect.xm || { echo "old driver stop on retrigger missing"; exit 1; }
grep -Fq "void axs_dockAssemblePlay(UIView *container, CGRect fromFrame, CGRect toFrame, BOOL toDock)" Hooks/AxsDismissEffect.xm || { echo "dock transfer impl missing"; exit 1; }
grep -Fq "extern void axs_dockAssemblePlay(UIView *container, CGRect fromFrame, CGRect toFrame, BOOL toDock);" Hooks/AxsBeautifyRing.xm || { echo "dock transfer extern missing"; exit 1; }
grep -Fq "axs_dockAssemblePlay(container, driver.lastUndockedFrame, toF, YES);" Hooks/AxsBeautifyRing.xm || { echo "float->dock trigger missing"; exit 1; }
grep -Fq "axs_dockAssemblePlay(container, driver.lastDockedFrame, toF, NO);" Hooks/AxsBeautifyRing.xm || { echo "dock->float trigger missing"; exit 1; }
grep -Fq "void *axs_metalDockTransferPlayRet(UIImage *shot, CGRect fromFrame, CGRect toFrame," Hooks/AxsMetalSand.xm || { echo "metal transfer entry missing"; exit 1; }
grep -Fq "axs_metalDockTransferPlayRet(srcShot, fromFrame, toFrame," Hooks/AxsDismissEffect.xm || { echo "dock transfer metal play missing"; exit 1; }
grep -Fq "texture2d<float> windowImage [[texture(1)]]" Hooks/AxsMetalSand.xm || { echo "target window texture missing"; exit 1; }
grep -Fq "if (in.fade < 0.5f) return texel;" Hooks/AxsMetalSand.xm || { echo "reference source-cover pass missing"; exit 1; }
grep -Fq "else if (u.time >= arr) pp = float2(-10000.0f);" Hooks/AxsMetalSand.xm || { echo "grain discard on arrival missing"; exit 1; }
grep -Fq "case 4u: return 3u;" Hooks/AxsMetalSand.xm || { echo "reverse direction mapping missing"; exit 1; }
! grep -Fq "axs_msd_setTransferConfig(fromFrame, 1u, 1u);" Hooks/AxsMetalSand.xm || { echo "hardcoded transfer direction still present"; exit 1; }
grep -Fq "CGFloat arrival = order * 0.66f + 0.30f;" Hooks/AxsDismissEffect.xm || { echo "mask arrival clock missing"; exit 1; }
grep -Fq "uint32_t departDir, uint32_t arriveDir, UIImage *dstShot) {" Hooks/AxsMetalSand.xm || { echo "transfer dstShot param missing"; exit 1; }
grep -Fq "duration, density, departDir, arriveDir, dstShot);" Hooks/AxsDismissEffect.xm || { echo "dstShot not passed from driver"; exit 1; }
grep -Fq "void axs_ring_setFlightReveal(CGFloat progress)" Hooks/AxsBeautifyRing.xm || { echo "ring flight reveal entry missing"; exit 1; }
grep -Fq "void axs_ring_clearFlightReveal(void)" Hooks/AxsBeautifyRing.xm || { echo "ring flight reveal cleanup missing"; exit 1; }
grep -Fq "axs_ring_setFlightReveal(decor);" Hooks/AxsDismissEffect.xm || { echo "flight reveal not driven"; exit 1; }
grep -Fq "axs_ring_clearFlightReveal();" Hooks/AxsDismissEffect.xm || { echo "flight reveal not cleared"; exit 1; }
grep -Fq "driver.toDock = toDock;" Hooks/AxsDismissEffect.xm || { echo "flight direction not wired"; exit 1; }
grep -Fq "if (axs_ring_flightReveal >= 0.0) {" Hooks/AxsBeautifyRing.xm || { echo "flight halo guard missing"; exit 1; }
grep -Fq "driver.glowInner.hidden = YES;" Hooks/AxsBeautifyRing.xm || { echo "inner glow force-hide missing"; exit 1; }
grep -Fq "driver.glowOuter.hidden = YES;" Hooks/AxsBeautifyRing.xm || { echo "outer glow force-hide missing"; exit 1; }
grep -Fq "driver.glowInner.opacity = 0.0;" Hooks/AxsBeautifyRing.xm || { echo "inner glow opacity-zero missing"; exit 1; }
grep -Fq "driver.glowOuter.opacity = 0.0;" Hooks/AxsBeautifyRing.xm || { echo "outer glow opacity-zero missing"; exit 1; }
! grep -Fq "driver.glowInner.opacity = showGlow ? rp : 0.0;" Hooks/AxsBeautifyRing.xm || { echo "old glow-follows-progress still present"; exit 1; }
! grep -Fq "driver.glowOuter.opacity = showGlow ? rp : 0.0;" Hooks/AxsBeautifyRing.xm || { echo "old outer glow-follows-progress still present"; exit 1; }
grep -Fq "BOOL dockFlipFrame = (docked != driver.lastIsDocked);" Hooks/AxsBeautifyRing.xm || { echo "docked-flip frame flag missing"; exit 1; }
grep -Fq "BOOL haloAllowed = glowAllowed && !dockFlipFrame && !axs_ring_haloSuppressedNow();" Hooks/AxsBeautifyRing.xm || { echo "halo not gated on flip frame + suppress window"; exit 1; }
grep -Fq "driver.glowInner.hidden = !haloAllowed;" Hooks/AxsBeautifyRing.xm || { echo "inner glow not driven by haloAllowed"; exit 1; }
grep -Fq "driver.glowOuter.opacity = haloAllowed ? 1.0 : 0.0;" Hooks/AxsBeautifyRing.xm || { echo "outer glow not driven by haloAllowed"; exit 1; }
grep -Fq "static CFAbsoluteTime axs_ring_flipHaloSuppressUntil = 0;" Hooks/AxsBeautifyRing.xm || { echo "flip halo suppress window missing"; exit 1; }
grep -Fq "static BOOL axs_ring_haloSuppressedNow(void)" Hooks/AxsBeautifyRing.xm || { echo "halo suppress predicate missing"; exit 1; }
grep -Fq "void axs_ring_armFlipHaloSuppress(CFTimeInterval duration)" Hooks/AxsBeautifyRing.xm || { echo "flip halo arm entry missing"; exit 1; }
grep -Fq "axs_ring_armFlipHaloSuppress(1.6);" Hooks/AxsBeautifyRing.xm || { echo "flip halo window not armed on dock flip"; exit 1; }
grep -Fq "glowInner.hidden = !showGlow || axs_ring_haloSuppressedNow();" Hooks/AxsBeautifyRing.xm || { echo "fresh driver glow not suppressed on attach"; exit 1; }
grep -Fq "if (axs_ring_haloSuppressedNow()) {" Hooks/AxsBeautifyRing.xm || { echo "applyGlow tail not using suppress window"; exit 1; }
! grep -Fq "&& !axs_ring_tiltSuppress && !axs_ring_haloSuppressedNow();" Hooks/AxsBeautifyRing.xm || { echo "old force-front tilt gate still present"; exit 1; }
! grep -Fq "@property (nonatomic, assign) BOOL flightTiltHold;" Hooks/AxsBeautifyRing.xm || { echo "flight tilt hold field not removed"; exit 1; }
! grep -Fq "driver.flightTiltHold = YES;" Hooks/AxsBeautifyRing.xm || { echo "flight tilt hold still armed on flip"; exit 1; }
! grep -Fq "BOOL holdSideTilt = driver.flightTiltHold" Hooks/AxsBeautifyRing.xm || { echo "hold-side-tilt predicate still present"; exit 1; }
! grep -Fq "BOOL tiltDocked = docked || holdSideTilt;" Hooks/AxsBeautifyRing.xm || { echo "tilt docked still unioned with hold"; exit 1; }
grep -Fq "BOOL shouldTilt = tiltOn && docked && angle > 0.0 && container.window != nil" Hooks/AxsBeautifyRing.xm || { echo "shouldTilt not purely docked-driven"; exit 1; }
grep -Fq "side = axs_ring_containerDockSide(container);" Hooks/AxsBeautifyRing.xm || { echo "side not from live container docked side"; exit 1; }
grep -Fq "CGFloat srcTiltRad = toDock ? 0.0 : dockTilt;" Hooks/AxsDismissEffect.xm || { echo "source side-window tilt matrix missing"; exit 1; }
grep -Fq "CGFloat dstTiltRad = toDock ? dockTilt : 0.0;" Hooks/AxsDismissEffect.xm || { echo "target side-window tilt matrix missing"; exit 1; }
grep -Fq "static CFAbsoluteTime axs_open_animSwallowUntil = 0;" Hooks/AxsDismissEffect.xm || { echo "container anim swallow window state missing"; exit 1; }
grep -Fq "axs_open_animSwallowUntil = CACurrentMediaTime() + duration + 0.3;" Hooks/AxsDismissEffect.xm || { echo "swallow window arm missing"; exit 1; }
grep -Fq "BOOL containerAnimWindow = CACurrentMediaTime() < axs_open_animSwallowUntil;" Hooks/AxsDismissEffect.xm || { echo "container swallow gating missing"; exit 1; }
grep -Fq "if (isDockItem || containerAnimWindow)" Hooks/AxsDismissEffect.xm || { echo "dock-item swallow preserved missing"; exit 1; }
grep -Fq ".250: 转场前把真实容器恢复到完整态" Hooks/AxsDismissEffect.xm || { echo "pre-flight container cleanup missing"; exit 1; }
grep -Fq "if (container.layer.mask != nil) container.layer.mask = nil;" Hooks/AxsDismissEffect.xm || { echo "pre-flight mask clear missing"; exit 1; }
grep -Fq "OPEN cached card snapshot skipped (mask/in-flight)" Hooks/AxsDismissEffect.xm || { echo "cache poison guard missing"; exit 1; }
grep -Fq "[weakSelf stop];" Hooks/AxsDismissEffect.xm || { echo "reveal driver failsafe stop missing"; exit 1; }
grep -Fq "duration + 0.6" Hooks/AxsDismissEffect.xm || { echo "reveal failsafe delay missing"; exit 1; }
grep -Fq "if (container.hidden || container.alpha < 0.05) return;" Hooks/AxsDismissEffect.xm || { echo "hidden container flight guard missing"; exit 1; }
! grep -Fq "rootView.layer.transform = tiltRotation;" Hooks/AxsDismissEffect.xm || { echo "stale scene-stack tilt still present (gesture mapping)"; exit 1; }
grep -Fq "PROBE TOUCH#%ld hitView=%@ at %.0f,%.0f" Hooks/AxsDismissEffect.xm || { echo "probe touch location missing"; exit 1; }
grep -Fq "@property (nonatomic, weak) UIView *flightCard;" Hooks/AxsDismissEffect.xm || { echo "flight card property missing"; exit 1; }
grep -Fq "driver.flightCard = container;" Hooks/AxsDismissEffect.xm || { echo "flight card wiring missing"; exit 1; }
grep -Fq "_hidCard && card != nil" Hooks/AxsDismissEffect.xm || { echo "flight card reveal on stop missing"; exit 1; }
grep -Fq ".252: 隐藏真实容器（经原始 IMP，不触发 override 的 markGone/" Hooks/AxsDismissEffect.xm || { echo "flight hide comment missing"; exit 1; }
grep -Fq "if (u.openMode == 3u) {" Hooks/AxsMetalSand.xm || { echo "shader transfer branch missing"; exit 1; }
grep -Fq "float axsTransferOrder(float2 unit, uint mode)" Hooks/AxsMetalSand.xm || { echo "shader transfer order fn missing"; exit 1; }
echo "=== beautify.280 real container transform locked to particle quad ==="
grep -Fq "@property (nonatomic, assign) CATransform3D flightLockTransform;" Hooks/AxsDismissEffect.xm || { echo "flight transform lock property missing"; exit 1; }
grep -Fq "self.flightLockTransform = card.layer.transform;" Hooks/AxsDismissEffect.xm || { echo "flight transform capture missing"; exit 1; }
grep -Fq "lockLayer.transform = self.flightLockTransform;" Hooks/AxsDismissEffect.xm || { echo "flight transform re-apply missing"; exit 1; }
grep -Fq "self.flightLockValid = NO;" Hooks/AxsDismissEffect.xm || { echo "flight transform unlock missing"; exit 1; }
grep -Fq "lockM=%.4f,%.5f,%.5f" Hooks/AxsDismissEffect.xm || { echo "flight transform log missing"; exit 1; }
echo "=== beautify.283 forward-only inner tilt, float + particle clock restored ==="
grep -Fq "axs_dock_collectInnerHosts" Hooks/AxsDismissEffect.xm || { echo "inner host collector missing"; exit 1; }
grep -Fq "driver.restoreCleanAtReveal = !toDock;" Hooks/AxsDismissEffect.xm || { echo "forward-only inner tilt gate missing"; exit 1; }
grep -Fq "useClean ? self.innerHostBase : self.innerHostTilt" Hooks/AxsDismissEffect.xm || { echo "inner tilt freeze missing"; exit 1; }
grep -Fq "self.toDock ? self.innerHostTilt" Hooks/AxsDismissEffect.xm || { echo "inner tilt handback missing"; exit 1; }
grep -Fq "axs_dock_order(ux, uy, dir)" Hooks/AxsDismissEffect.xm || { echo "original mask clock missing"; exit 1; }
if grep -Fq "axs_dock_miniOrder" Hooks/AxsDismissEffect.xm; then echo "regressed mask clock present"; exit 1; fi
grep -Fq "axs_dock_projectCompoundedQuad" Hooks/AxsDismissEffect.xm || { echo "compound quad missing"; exit 1; }
grep -Fq "lockM=%.4f,%.5f,%.5f inner=%lu" Hooks/AxsDismissEffect.xm || { echo "inner host log missing"; exit 1; }
echo "=== beautify.291 side quad uses compounded container+inner tilt ==="
grep -Fq "static CGPoint axs_dock_applyTiltPoint" Hooks/AxsDismissEffect.xm || { echo "tilt point projector missing"; exit 1; }
grep -Fq "axs_dock_projectCompoundedQuad(container, axs_dock_lastTiltRotation, dstQuad);" Hooks/AxsDismissEffect.xm || { echo "compound side quad projection missing"; exit 1; }
grep -Fq "axs_dock_projectContainerQuad(container, dstQuad);" Hooks/AxsDismissEffect.xm || { echo "face-on float quad fallback missing"; exit 1; }
grep -Fq "cmpt=%d" Hooks/AxsDismissEffect.xm || { echo "compound marker log missing"; exit 1; }
echo "=== beautify.291 steady side quad measured from the real ring-tilted host ==="
grep -Fq "static CGPoint axs_dock_steadyDockedQuad[4];" Hooks/AxsDismissEffect.xm || { echo "steady quad cache missing"; exit 1; }
grep -Fq "static void axs_dock_captureSteadyDockedQuad(UIView *container)" Hooks/AxsDismissEffect.xm || { echo "steady quad capture missing"; exit 1; }
grep -Fq "axs_dock_captureSteadyDockedQuad(container);" Hooks/AxsDismissEffect.xm || { echo "steady quad capture not wired to enforce"; exit 1; }
if grep -Fq "dstQuad[qi] = axs_dock_steadyDockedQuad[qi];" Hooks/AxsDismissEffect.xm; then echo "forward uses stale steady quad (regression)"; exit 1; fi
grep -Fq "for (int qi = 0; qi < 4; qi++) srcQuad[qi] = axs_dock_steadyDockedQuad[qi];" Hooks/AxsDismissEffect.xm || { echo "reverse source ignores steady quad"; exit 1; }
grep -Fq "BOOL already = (fabs((double)base.m14) > 1.0e-5" Hooks/AxsDismissEffect.xm || { echo "already-tilted host detection missing"; exit 1; }
grep -Fq "want = already ? base" Hooks/AxsDismissEffect.xm || { echo "double inner tilt guard missing"; exit 1; }
grep -Fq "cmpt=%d std=%d" Hooks/AxsDismissEffect.xm || { echo "steady quad marker log missing"; exit 1; }
echo "=== beautify.291 exact steady host matrices drive both directions ==="
grep -Fq "static NSArray *axs_dock_steadyHostViews = nil;" Hooks/AxsDismissEffect.xm || { echo "steady host cache missing"; exit 1; }
grep -Fq "static NSArray *axs_dock_steadyHostTransforms = nil;" Hooks/AxsDismissEffect.xm || { echo "steady host transform cache missing"; exit 1; }
grep -Fq "[validTransforms addObject:[NSValue valueWithCATransform3D:t]];" Hooks/AxsDismissEffect.xm || { echo "steady host transforms not recorded"; exit 1; }
grep -Fq "driver.restoreCleanAtReveal = !toDock;" Hooks/AxsDismissEffect.xm || { echo "reverse clean-before-reveal gate missing"; exit 1; }
grep -Fq "self.restoreCleanAtReveal && t >= 0.28f" Hooks/AxsDismissEffect.xm || { echo "reverse clean switch missing"; exit 1; }
grep -Fq "useClean ? self.innerHostBase : self.innerHostTilt" Hooks/AxsDismissEffect.xm || { echo "reverse host restore path missing"; exit 1; }
grep -Fq "inner=%lu/%lu/%lu cmpt=%d std=%d rev=%d" Hooks/AxsDismissEffect.xm || { echo "host source marker log missing"; exit 1; }
echo "=== beautify.291 cached hosts survive reverse collectInnerHosts=0 ==="
grep -Fq "for (UIView *h in axs_dock_steadyHostViews)" Hooks/AxsDismissEffect.xm || { echo "cached hosts not used before collect"; exit 1; }
grep -Fq "[hosts addObjectsFromArray:axs_dock_collectInnerHosts(container)];" Hooks/AxsDismissEffect.xm || { echo "collect fallback missing"; exit 1; }
echo "=== beautify.291 quad shares this flip frame transform with the real card ==="
grep -Fq "axs_dock_projectCompoundedQuad(container, axs_dock_lastTiltRotation, dstQuad);" Hooks/AxsDismissEffect.xm || { echo "forward live compounded quad missing"; exit 1; }
grep -Fq "usedLiveQuad = YES;" Hooks/AxsDismissEffect.xm || { echo "forward live marker missing"; exit 1; }
grep -q "srcQuad\[qi\] = axs_dock_lastDockedQuad\[qi\]" Hooks/AxsDismissEffect.xm || { echo "reverse does not reuse forward live quad"; exit 1; }
grep -Fq "cmpt=%d std=%d rev=%d live=%d" Hooks/AxsDismissEffect.xm || { echo "live marker log missing"; exit 1; }
grep -Fq "usedLiveQuad ? 1 : 0);" Hooks/AxsDismissEffect.xm || { echo "live marker log arg missing"; exit 1; }
echo "=== beautify.291 the real card cannot move: animations killed, no-anim resets, direction-aware stop ==="
grep -Fq "@try { [card.layer removeAllAnimations]; } @catch (NSException *ignored) { }" Hooks/AxsDismissEffect.xm || { echo "card animation kill missing"; exit 1; }
grep -Fq "@try { [lockLayer removeAllAnimations]; } @catch (NSException *ignored) { }" Hooks/AxsDismissEffect.xm || { echo "tick animation kill missing"; exit 1; }
grep -Fq ".289: reset without implicit animation" Hooks/AxsDismissEffect.xm || { echo "no-anim reset block missing"; exit 1; }
grep -Fq "self.toDock ? self.innerHostTilt" Hooks/AxsDismissEffect.xm || { echo "direction-aware stop restore missing"; exit 1; }
echo "=== beautify.291 ring stops writing during flight (single writer = driver) ==="
grep -Fq "BOOL axs_dock_isAssembleInFlight(void)" Hooks/AxsDismissEffect.xm || { echo "flight-state export missing"; exit 1; }
grep -Fq "extern BOOL axs_dock_isAssembleInFlight(void);" Hooks/AxsBeautifyRing.xm || { echo "ring flight-state decl missing"; exit 1; }
grep -Fq "if (axs_dock_isAssembleInFlight()) return;" Hooks/AxsBeautifyRing.xm || { echo "ring flight gate missing"; exit 1; }
echo "=== beautify.294 multi-window: defer flip during other flight + generation token + revealLive owner ==="
grep -Fq "if (dockFlipped && axs_dock_isAssembleInFlight()) {" Hooks/AxsBeautifyRing.xm || { echo "ring flip defer missing"; exit 1; }
grep -Fq "static unsigned long axs_dock_flightGeneration = 0;" Hooks/AxsDismissEffect.xm || { echo "flight generation decl missing"; exit 1; }
grep -Fq "unsigned long myFlightGen = ++axs_dock_flightGeneration;" Hooks/AxsDismissEffect.xm || { echo "flight generation capture missing"; exit 1; }
grep -Fq "if (axs_dock_flightGeneration == myFlightGen) {" Hooks/AxsDismissEffect.xm || { echo "flight generation timer guard missing"; exit 1; }
grep -Fq "static __weak UIView *axs_open_revealLiveCard = nil;" Hooks/AxsDismissEffect.xm || { echo "revealLive owner decl missing"; exit 1; }
grep -Fq "if (axs_open_revealLiveCard == nil || axs_open_revealLiveCard == v) {" Hooks/AxsDismissEffect.xm || { echo "revealLive owner guard missing"; exit 1; }
echo "=== beautify.291 mask is alpha=0 before mount (no unmasked flip-snap frame) ==="
echo "=== beautify.293 pre-flight docked-item model restored from presentation layer (spring fromValue is nil) ==="
grep -Fq "BOOL freezeItemModel = NO;" Hooks/AxsDismissEffect.xm || { echo "freeze item model flag missing"; exit 1; }
grep -Fq "freezeItemModel = YES;" Hooks/AxsDismissEffect.xm || { echo "freeze item model arming missing"; exit 1; }
grep -Fq "if (freezeItemModel) {" Hooks/AxsDismissEffect.xm || { echo "freeze item model gate missing"; exit 1; }
grep -Fq "freezePres = [self presentationLayer];" Hooks/AxsDismissEffect.xm || { echo "presentation-layer restore source missing"; exit 1; }
grep -Fq "freezeFromVal = ([anim isKindOfClass:[CABasicAnimation class]])" Hooks/AxsDismissEffect.xm || { echo "fromValue fallback missing"; exit 1; }
grep -Fq "CGSize s = (freezePres != nil) ? freezePres.bounds.size" Hooks/AxsDismissEffect.xm || { echo "bounds.size presentation restore missing"; exit 1; }
grep -Fq "static CGImageRef axs_dock_clearMaskImage(void)" Hooks/AxsDismissEffect.xm || { echo "clear mask image helper missing"; exit 1; }
grep -Fq "kCGImageAlphaPremultipliedLast" Hooks/AxsDismissEffect.xm || { echo "clear mask alpha channel missing"; exit 1; }
grep -Fq "CGImageRef clearImg = axs_dock_clearMaskImage();" Hooks/AxsDismissEffect.xm || { echo "clear mask not created at mount"; exit 1; }
grep -Fq "mask.contents = (__bridge id)clearImg;" Hooks/AxsDismissEffect.xm || { echo "mask contents not seeded clear"; exit 1; }
if grep -Fq "dstQuad[qi] = axs_dock_steadyDockedQuad[qi];" Hooks/AxsDismissEffect.xm; then echo "forward still uses stale steady quad"; exit 1; fi
echo "=== beautify.279 projected transfer quads match real tilted container ==="
grep -Fq "constant float* projBuf [[buffer(1)]]" Hooks/AxsMetalSand.xm || { echo "quad vertex buffer missing"; exit 1; }
grep -Fq "float2 axsQuadProject(constant float* c, float2 v)" Hooks/AxsMetalSand.xm || { echo "quad bilinear helper missing"; exit 1; }
grep -Fq "axs_msd_solveProjective(const CGPoint q[4], float c[8])" Hooks/AxsMetalSand.xm || { echo "projective solver missing"; exit 1; }
grep -Fq "axsQuadProject(projBuf, mid)" Hooks/AxsMetalSand.xm || { echo "transfer source quad unwired"; exit 1; }
grep -Fq "axsQuadProject(projBuf + 8, mid)" Hooks/AxsMetalSand.xm || { echo "transfer dest quad unwired"; exit 1; }
grep -Fq "axs_dock_projectContainerQuad(container, dstQuad);" Hooks/AxsDismissEffect.xm || { echo "real container quad projection missing"; exit 1; }
grep -Fq "axs_msd_setTransferQuads(srcQuad, dstQuad);" Hooks/AxsDismissEffect.xm || { echo "quad handoff to Metal missing"; exit 1; }
grep -Fq "[enc setVertexBytes:_projBuf length:sizeof(_projBuf) atIndex:1];" Hooks/AxsMetalSand.xm || { echo "quad buffer binding missing"; exit 1; }
grep -Fq "axs_open_openActiveUntil = 0;" Hooks/AxsDismissEffect.xm || { echo "close-time ownership expiry missing"; exit 1; }
grep -Fq "axs_open_selfRestore = NO;" Hooks/AxsDismissEffect.xm || { echo "close-time self-restore disarm missing"; exit 1; }
grep -Fq "axs_open_directionMode" Hooks/AxsDismissEffect.xm || { echo "direction getter missing"; exit 1; }
grep -Fq "uint dirMode;" Hooks/AxsMetalSand.xm || { echo "direction MSL uniform missing"; exit 1; }
grep -Fq "else if (u.dirMode == 1u) orderBase = (1.0-unit.y);" Hooks/AxsMetalSand.xm || { echo "direction shader bottom-up branch missing"; exit 1; }
grep -Fq "else orderBase = ((1.0-unit.x) + (1.0-unit.y))*0.5;" Hooks/AxsMetalSand.xm || { echo "direction shader BR-TL branch missing"; exit 1; }
grep -Fq "else if (self.dirMode == 1u) orderBase = 1.0f - uy;" Hooks/AxsDismissEffect.xm || { echo "direction mask branch missing"; exit 1; }
grep -Fq "if (mode > 7) mode = 0;" Hooks/AxsDismissEffect.xm || { echo "direction clamp missing"; exit 1; }
grep -Fq "else if (u.dirMode == 7u) {" Hooks/AxsMetalSand.xm || { echo "inward shader branch missing"; exit 1; }
grep -Fq "else if (self.dirMode == 7u) {" Hooks/AxsDismissEffect.xm || { echo "inward mask branch missing"; exit 1; }
grep -Fq "else if (u.dirMode == 6u) {" Hooks/AxsMetalSand.xm || { echo "radial shader branch missing"; exit 1; }
grep -Fq "orderBase = min(distance(cp, sp) / max(length(float2(fx6, fy6)), 1.0), 1.0);\n" Hooks/AxsMetalSand.xm || { echo "radial shader normalization missing"; exit 1; }
grep -Fq "else if (self.dirMode == 6u) {" Hooks/AxsDismissEffect.xm || { echo "radial mask branch missing"; exit 1; }
grep -Fq "source:radialSource];" Hooks/AxsDismissEffect.xm || { echo "radial source passthrough missing"; exit 1; }
grep -Fq 'if ([key isEqualToString:@"splitBeautifyOpenDirection"] && cell != nil) {' Hooks/AxsHoldLaunchMain.xm || { echo "direction row match missing"; exit 1; }
grep -Fq "static void axs_showDirectionInfo_imp(id self, SEL _cmd, id sender)" Hooks/AxsHoldLaunchMain.xm || { echo "direction info action missing"; exit 1; }
grep -Fq "axs_showDirectionInfo:" Hooks/AxsHoldLaunchMain.xm || { echo "direction info action reg missing"; exit 1; }
grep -Fq "DIRECTION i: rowW" Hooks/AxsHoldLaunchMain.xm || { echo "direction deterministic placement log missing"; exit 1; }
grep -Fq "rowW - 31.0 - tw - 34.0;" Hooks/AxsHoldLaunchMain.xm || { echo "direction calibrated offset missing"; exit 1; }
grep -Fq "infoBtn.tag = 0x213;" Hooks/AxsHoldLaunchMain.xm || { echo "direction info button missing"; exit 1; }
grep -Fq "static void axs_open_playShockwave(UIWindow *win, CGPoint point)" Hooks/AxsDismissEffect.xm || { echo "shockwave helper missing"; exit 1; }
grep -Fq "axs_open_playShockwave(card.window, sourcePoint);" Hooks/AxsDismissEffect.xm || { echo "shockwave call missing"; exit 1; }
grep -Fq "static BOOL axs_open_shockwaveStyle(void)" Hooks/AxsDismissEffect.xm || { echo "shockwave style getter missing"; exit 1; }
grep -Fq "static BOOL axs_open_realRevealStyle(void)" Hooks/AxsDismissEffect.xm || { echo "realReveal family missing"; exit 1; }
grep -Fq "on = (sv == 1 || sv == 4);   // .208: 1 = shockwave, legacy 4 migrates" Hooks/AxsDismissEffect.xm || { echo "shockwave migration missing"; exit 1; }
grep -Fq "if (axs_open_shockwaveStyle()) openDir = 6u;" Hooks/AxsDismissEffect.xm || { echo "style4 radial force missing"; exit 1; }
grep -Fq "else if (u.dirMode == 4u) orderBase = (unit.x + (1.0-unit.y))*0.5;" Hooks/AxsMetalSand.xm || { echo "direction shader BL-TR branch missing"; exit 1; }
grep -Fq "else if (self.dirMode == 4u) orderBase = (ux + (1.0f - uy)) * 0.5f;" Hooks/AxsDismissEffect.xm || { echo "direction mask BL-TR branch missing"; exit 1; }
grep -Fq "uint32_t openDir = axs_open_directionMode();" Hooks/AxsDismissEffect.xm || { echo "direction arm missing"; exit 1; }
grep -Fq "dirMode:openDir" Hooks/AxsDismissEffect.xm || { echo "direction driver passthrough missing"; exit 1; }
grep -Fq "sourcePoint" Hooks/AxsMetalSand.xm || { echo "shader sourcePoint missing"; exit 1; }
grep -Fq "axs_open_sendEvent" Hooks/AxsDismissEffect.xm || { echo "finger-lift tracking missing"; exit 1; }
grep -Fq "UITouchPhaseEnded" Hooks/AxsDismissEffect.xm || { echo "touch-ended filter missing"; exit 1; }
grep -Fq "axs_open_selfRestore" Hooks/AxsDismissEffect.xm || { echo "self-restore loop guard missing"; exit 1; }
grep -Fq "sendEvent:" Hooks/AxsDismissEffect.xm || { echo "sendEvent hook missing"; exit 1; }
grep -Fq "OPEN native animation replaced" Hooks/AxsDismissEffect.xm || { echo "animation swallow missing"; exit 1; }
grep -Fq "animationDidStop:finished:" Hooks/AxsDismissEffect.xm || { echo "manual completion fire missing"; exit 1; }
grep -Fq "static char axs_open_assembledKey;" Hooks/AxsDismissEffect.xm || { echo "assembled key missing"; exit 1; }
grep -Fq "static void axs_open_setAssembled(UIView *v, BOOL yes)" Hooks/AxsDismissEffect.xm || { echo "assembled setter missing"; exit 1; }
grep -Fq "if (axs_open_isAssembled(v))" Hooks/AxsDismissEffect.xm || { echo "assembled guard in becameVisible missing"; exit 1; }
grep -Fq "candidate skipped (already assembled)" Hooks/AxsDismissEffect.xm || { echo "assembled skip log missing"; exit 1; }
grep -Fq "axs_open_setAssembled(card, YES)" Hooks/AxsDismissEffect.xm || { echo "assembled mark-on-accept missing"; exit 1; }
grep -Fq "axs_open_setAssembled(container, NO)" Hooks/AxsDismissEffect.xm || { echo "assembled release-on-dismiss missing"; exit 1; }
grep -Fq "static CFAbsoluteTime axs_open_selfRestoreAt = -1e9;" Hooks/AxsDismissEffect.xm || { echo "selfRestore timestamp missing"; exit 1; }
grep -Fq "static void axs_open_armSelfRestore(void)" Hooks/AxsDismissEffect.xm || { echo "armSelfRestore helper missing"; exit 1; }
grep -Fq "axs_open_armSelfRestore();" Hooks/AxsDismissEffect.xm || { echo "arm sites not converted"; exit 1; }
grep -Fq "static CFAbsoluteTime axs_open_openActiveUntil = 0;" Hooks/AxsDismissEffect.xm || { echo "open ownership window missing"; exit 1; }
grep -Fq "axs_open_openActiveUntil = CACurrentMediaTime() + duration + 1.5;" Hooks/AxsDismissEffect.xm || { echo "ownership window not armed on accept missing"; exit 1; }
grep -Fq "OPEN stale assembled flag released, re-assembling" Hooks/AxsDismissEffect.xm || { echo "stale assembled self-heal missing"; exit 1; }
grep -Fq "OPEN orphaned self-restore flag released, re-assembling" Hooks/AxsDismissEffect.xm || { echo "orphaned selfRestore self-heal missing"; exit 1; }
grep -Fq "axs_open_selfRestoreAt > 0.6" Hooks/AxsDismissEffect.xm || { echo "selfRestore age check missing"; exit 1; }
grep -Fq "candidate skipped (open still active" Hooks/AxsDismissEffect.xm || { echo "open-active event guard missing"; exit 1; }
grep -Fq "float3 axsPalette(float p)" Hooks/AxsMetalSand.xm || { echo "rainbow palette function missing"; exit 1; }
grep -Fq "float4 position [[position]];" Hooks/AxsMetalSand.xm || { echo "vertex position missing"; exit 1; }
grep -Fq "    float dock;" Hooks/AxsMetalSand.xm || { echo "dock varying missing"; exit 1; }
grep -Fq "    float3 tint;" Hooks/AxsMetalSand.xm || { echo "tint varying missing"; exit 1; }
grep -Fq "    float isOpen;" Hooks/AxsMetalSand.xm || { echo "isOpen varying missing"; exit 1; }
grep -Fq "    float noiseX;" Hooks/AxsMetalSand.xm || { echo "dust noise varying missing"; exit 1; }
grep -Fq "if (u.openMode == 1u) {" Hooks/AxsMetalSand.xm || { echo "open mode branch missing"; exit 1; }
grep -Fq "uint h = uint(cell.x)*73856093u ^ uint(cell.y)*19349663u ^ 83492791u;" Hooks/AxsMetalSand.xm || { echo "per-cell integer hash missing"; exit 1; }
grep -Fq "float hf = (float)(h & 0xffffu)/65535.0;" Hooks/AxsMetalSand.xm || { echo "hash normalization missing"; exit 1; }
grep -Fq "if (u.dirMode == 0u) orderBase = unit.y;" Hooks/AxsMetalSand.xm || { echo "top-down arrival order missing"; exit 1; }
grep -Fq "if (u.dirMode == 0u) orderBase2 = unit.y;" Hooks/AxsMetalSand.xm || { echo "tile top-down arrival order missing"; exit 1; }
grep -Fq "float arrival = 0.35 + 0.65*order;" Hooks/AxsMetalSand.xm || { echo "staggered arrival missing"; exit 1; }
grep -Fq "float departure = arrival - 0.35;" Hooks/AxsMetalSand.xm || { echo "staggered departure missing"; exit 1; }
grep -Fq "float2 landing = (cell + 0.5 + jitter)/grid;" Hooks/AxsMetalSand.xm || { echo "jittered landing cell missing"; exit 1; }
grep -Fq "float2 jitter = (float2(float((h>>16)&255u), float((h>>24)&255u))/255.0 - 0.5)*0.36;" Hooks/AxsMetalSand.xm || { echo "landing jitter declaration missing (shader would not compile)"; exit 1; }
grep -Fq "float2 finger = float2(u.sourceX, u.sourceY);" Hooks/AxsMetalSand.xm || { echo "finger origin missing"; exit 1; }
grep -Fq "float2 start = finger + float2(cos(ang), sin(ang))*(9.0 + 48.0*r4);" Hooks/AxsMetalSand.xm || { echo "finger burst missing"; exit 1; }
grep -Fq "if (u.openMode == 2u) {" Hooks/AxsMetalSand.xm || { echo "deposited-tile vertex branch missing"; exit 1; }
grep -Fq "float open = step(arrival2 - 0.006, u.time);" Hooks/AxsMetalSand.xm || { echo "tile arrival gate missing"; exit 1; }
grep -Fq "outT.uv=(cell+corner)/grid;" Hooks/AxsMetalSand.xm || { echo "tile uv mapping missing"; exit 1; }
grep -Fq "outT.isOpen=2.0;" Hooks/AxsMetalSand.xm || { echo "tile open flag missing"; exit 1; }
grep -Fq "float2 dest = u.origin + landing*u.cardSize;" Hooks/AxsMetalSand.xm || { echo "per-cell window target missing"; exit 1; }
grep -Fq "float2 pos = b*b*b*start + 3.0*b*b*t*c1 + 3.0*b*t*t*c2 + t*t*t*dest;" Hooks/AxsMetalSand.xm || { echo "cubic Bezier flight missing"; exit 1; }
grep -Fq "pos.x += sin(t*(4.0 + 5.0*r3)*6.2831853 + r*6.2831853)" Hooks/AxsMetalSand.xm || { echo "decaying sway missing"; exit 1; }
grep -Fq "float2 c2 = dest + float2((r-0.5)*u.cardSize.x*0.45, approach*(0.4 + 1.0*r3));" Hooks/AxsMetalSand.xm || { echo "randomized c2 missing"; exit 1; }
grep -Fq "dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.06 * NSEC_PER_SEC))," Hooks/AxsMetalSand.xm || { echo "handoff-before-fade delay missing"; exit 1; }
! grep -Fq "b*b*b*src" Hooks/AxsMetalSand.xm || { echo "stale src-based pos line still present (redefinition)"; exit 1; }
grep -Fq "float2 dustSize = float2(mix(1.15, 2.4, r3));" Hooks/AxsMetalSand.xm || { echo "fine dust size missing"; exit 1; }
grep -Fq "float gone = 1.0 - step(arrival - 0.006, u.time);" Hooks/AxsMetalSand.xm || { echo "arrival delete gate missing"; exit 1; }
grep -Fq "outO.fade=born*gone*kill;" Hooks/AxsMetalSand.xm || { echo "dust fade gate missing"; exit 1; }
grep -Fq "outO.noiseX=r;" Hooks/AxsMetalSand.xm || { echo "dust noise output missing"; exit 1; }
grep -Fq "out.isOpen=0.0;" Hooks/AxsMetalSand.xm || { echo "dismiss branch open flag reset missing"; exit 1; }
grep -Fq "if (in.isOpen > 1.5) {" Hooks/AxsMetalSand.xm || { echo "fragment tile branch missing"; exit 1; }
grep -Fq "return texel*in.fade;" Hooks/AxsMetalSand.xm || { echo "tile texel output missing"; exit 1; }
grep -Fq "if (in.isOpen > 0.5) {" Hooks/AxsMetalSand.xm || { echo "fragment open branch missing"; exit 1; }
grep -Fq "float3 grain=mix(axsPalette(in.noiseX + phase*0.025), texelC, 0.35);" Hooks/AxsMetalSand.xm || { echo "35% real-texel dust mix missing"; exit 1; }
grep -Fq "float roundDust=1.0-smoothstep(0.32,0.51,length(in.local-0.5));" Hooks/AxsMetalSand.xm || { echo "round dust shape missing"; exit 1; }
grep -Fq "return float4(grain,1.0)*(roundDust*in.fade);" Hooks/AxsMetalSand.xm || { echo "dust fragment output missing"; exit 1; }
grep -Fq "CFTimeInterval axs_metalAssembleStartTime(void *renderer)" Hooks/AxsMetalSand.xm || { echo "shared renderer clock accessor missing"; exit 1; }
grep -Fq "constant DustUniforms& u [[buffer(0)]], texture2d<float> image [[texture(0)]]" Hooks/AxsMetalSand.xm || { echo "fragment uniforms not bound (shader would not compile)"; exit 1; }
grep -Fq "[enc setFragmentBytes:&_u length:sizeof(AXSMetalDustUniforms) atIndex:0];" Hooks/AxsMetalSand.xm || { echo "fragment uniform buffer not set on encoder"; exit 1; }
grep -Fq "if (_u.openMode == 1u && _cardReady) {" Hooks/AxsMetalSand.xm || { echo "conditional tile draw pass missing"; exit 1; }
grep -Fq "_u.openMode = 2u;" Hooks/AxsMetalSand.xm || { echo "tile pass uniform switch missing"; exit 1; }
grep -Fq "@property (nonatomic, assign) BOOL cardReady;" Hooks/AxsMetalSand.xm || { echo "cardReady property missing"; exit 1; }
grep -Fq "self.cardReady = NO;" Hooks/AxsMetalSand.xm || { echo "cardReady reset missing"; exit 1; }
grep -Fq "if (openMode == 1u && tex.width >= 256 && tex.height >= 256) {" Hooks/AxsMetalSand.xm || { echo "initial-texture cardReady arming missing"; exit 1; }
grep -Fq "self.cardReady = YES;" Hooks/AxsMetalSand.xm || { echo "cardReady arming missing"; exit 1; }
grep -Fq "![sMsdActiveRenderers containsObject:r]" Hooks/AxsMetalSand.xm || { echo "stale-renderer guard missing"; exit 1; }
! grep -Fq "float4 col=mix(flying,texel,in.dock);" Hooks/AxsMetalSand.xm || { echo "stale particle-as-window crossfade still present"; exit 1; }
! grep -Fq "float2 size = mix(dustSize, tileSize, dock);" Hooks/AxsMetalSand.xm || { echo "stale grain->tile growth still present"; exit 1; }
! grep -Fq "startWithCardIdle" Hooks/AxsDismissEffect.xm || { echo "stale idle driver anchor still present"; exit 1; }
grep -Fq "if (particles > 48000) particles = 48000" Hooks/AxsMetalSand.xm || { echo "grains cap raise missing"; exit 1; }
grep -Fq "if (rows > 320) rows = 320" Hooks/AxsMetalSand.xm || { echo "rows clamp raise missing"; exit 1; }
grep -Fq "static UIImage *axs_open_sandTexture(void)" Hooks/AxsDismissEffect.xm || { echo "sand texture generator missing"; exit 1; }
grep -Fq "CGGradientCreateWithColors" Hooks/AxsDismissEffect.xm || { echo "sand gradient missing"; exit 1; }
grep -Fq "tex = axs_open_sandTexture(); texKind = @\"reference-dust\";" Hooks/AxsDismissEffect.xm || { echo "sand placeholder texture not used"; exit 1; }
! grep -Fq "UIImage *tex = axs_open_captureCardForAssembly(card);" Hooks/AxsDismissEffect.xm || { echo "stale hidden-card snapshot still present"; exit 1; }
grep -Fq "static UIImage *axs_dm_roundSnapshot(UIImage *img, UIView *refView)" Hooks/AxsDismissEffect.xm || { echo "rounded snapshot clip missing"; exit 1; }
grep -Fq "static void axs_dm_clearViewBackgrounds(UIView *view, NSMutableArray *saved)" Hooks/AxsDismissEffect.xm || { echo "background clearing missing"; exit 1; }
grep -Fq "static UIImage *axs_dm_fixSnapshotCorners(UIImage *img, UIView *refView)" Hooks/AxsDismissEffect.xm || { echo "true-corner fix missing"; exit 1; }
grep -Fq "return axs_dm_fixSnapshotCorners(shot, card);" Hooks/AxsDismissEffect.xm || { echo "open capture not corner-fixed"; exit 1; }
grep -Fq "axs_dm_fixSnapshotCorners(shot, sourceView)" Hooks/AxsDismissEffect.xm || { echo "dismiss capture not corner-fixed"; exit 1; }
grep -Fq "preShot = axs_open_captureVisibleCardCheap(card);" Hooks/AxsDismissEffect.xm || { echo "first-open pre-hide capture missing"; exit 1; }
grep -Fq "static NSString *axs_open_windowKeyForView(UIView *view)" Hooks/AxsDismissEffect.xm || { echo "window identity key missing"; exit 1; }
grep -Fq "sessionsByBundleID" Hooks/AxsDismissEffect.xm || { echo "bundle-id session lookup missing"; exit 1; }
grep -Fq "static void axs_open_cacheCardSnapshot(UIView *owner, UIImage *img)" Hooks/AxsDismissEffect.xm || { echo "snapshot cache helper missing"; exit 1; }
grep -Fq "axs_open_cacheCardSnapshot(sourceView, shot);" Hooks/AxsDismissEffect.xm || { echo "dismiss-time cache update missing"; exit 1; }
grep -Fq "UIImage *cachedCard = axs_open_cachedCardSnapshotForView(card);" Hooks/AxsDismissEffect.xm || { echo "per-window cached texture seed missing"; exit 1; }
grep -Fq "texKind = @\"cached-card\";" Hooks/AxsDismissEffect.xm || { echo "cached-card texture tag missing"; exit 1; }
grep -Fq "axs_open_captureVisibleCardCheap(c)" Hooks/AxsDismissEffect.xm || { echo "post-open cache refresh missing"; exit 1; }
grep -Fq "/var/mobile/Library/Caches/sc-open-cache" Hooks/AxsDismissEffect.xm || { echo "persistent snapshot cache missing"; exit 1; }
grep -Fq "UIImagePNGRepresentation" Hooks/AxsDismissEffect.xm || { echo "snapshot png persistence missing"; exit 1; }
grep -Fq "OPEN snapshot loaded from disk" Hooks/AxsDismissEffect.xm || { echo "disk cache load missing"; exit 1; }
grep -Fq "snapshot corners opaque=" Hooks/AxsDismissEffect.xm || { echo "corner decision log missing"; exit 1; }
grep -Fq "static void axs_dm_scanLayers(CALayer *layer, int depth, CGFloat *best, CGFloat *bgRadius)" Hooks/AxsDismissEffect.xm || { echo "layer radius scan missing"; exit 1; }
grep -Fq "axs_open_interceptUntil = 0" Hooks/AxsDismissEffect.xm || { echo "intercept disarm missing"; exit 1; }
! grep -Fq "AXSOpenWipeDriver" Hooks/AxsDismissEffect.xm || { echo "stale CPU mask driver class still present"; exit 1; }
! grep -Fq "axs_open_gridForDensity" Hooks/AxsDismissEffect.xm || { echo "stale CPU grid helper still present"; exit 1; }
! grep -Fq "displayLinkWithTarget:self selector:@selector(tick:)" Hooks/AxsDismissEffect.xm || { echo "stale per-frame CPU tick still present"; exit 1; }
! grep -Fq "CGPathAddLineToPoint(path, NULL, x, boundary*sz.height);" Hooks/AxsDismissEffect.xm || { echo "stale per-frame mask path still present"; exit 1; }
grep -Fq "screenH - 90.0" Hooks/AxsDismissEffect.xm || { echo "screen-bottom fallback source missing"; exit 1; }
grep -Fq "@\"fallback-screen-bottom\"" Hooks/AxsDismissEffect.xm || { echo "screen-bottom fallback tag missing"; exit 1; }
! grep -Fq "@\"fallback-card-center\"" Hooks/AxsDismissEffect.xm || { echo "stale card-center fallback still present"; exit 1; }
! grep -Fq "card.layer.mask = mv.layer;" Hooks/AxsDismissEffect.xm || { echo "stale flat rect mask still present"; exit 1; }
! grep -Fq "mv.frame = CGRectMake(-ov, -ov, sz.width + 2 * ov, sz.height + ov);" Hooks/AxsDismissEffect.xm || { echo "stale flat mask expand still present"; exit 1; }
! grep -Fq "card.alpha = 0.0;" Hooks/AxsDismissEffect.xm || { echo "whole-card alpha fade still present"; exit 1; }
! grep -Fq "CGFloat revealAt = duration * 0.92;" Hooks/AxsDismissEffect.xm || { echo "stale instant card swap still present"; exit 1; }
grep -Fq "nlDustVertex" Hooks/AxsMetalSand.xm || { echo "Metal shader vertex fn missing"; exit 1; }
grep -Fq "nlDustFragment" Hooks/AxsMetalSand.xm || { echo "Metal shader fragment fn missing"; exit 1; }
grep -Fq "CAMetalLayer" Hooks/AxsMetalSand.xm || { echo "CAMetalLayer missing"; exit 1; }
grep -Fq "instanceCount:(NSUInteger)" Hooks/AxsMetalSand.xm || { echo "single instanced draw call missing"; exit 1; }
grep -Fq "newLibraryWithSource" Hooks/AxsMetalSand.xm || { echo "runtime shader compile missing"; exit 1; }
grep -Fq "axs_metalSandPlay" Hooks/AxsDismissEffect.xm || { echo "Metal hookup in dismiss missing"; exit 1; }
grep -Fq "MTLStorageModeShared" Hooks/AxsMetalSand.xm || { echo "shared texture storage fix missing"; exit 1; }
grep -Fq "drawableSize = CGSizeMake" Hooks/AxsMetalSand.xm || { echo "drawable size fix missing"; exit 1; }
grep -Fq "first-frame probe" Hooks/AxsMetalSand.xm || { echo "first-frame self-probe missing"; exit 1; }
grep -Fq "id<MTLCommandQueue> sMsdQueue" Hooks/AxsMetalSand.xm || { echo "MTLCommandQueue singleton missing"; exit 1; }
grep -Fq "sMsdQueue = [sMsdDevice newCommandQueue]" Hooks/AxsMetalSand.xm || { echo "command queue creation missing"; exit 1; }
grep -Fq "@selector(commandBuffer)" Hooks/AxsMetalSand.xm || { echo "reference-plugin commandBuffer selector missing"; exit 1; }
grep -Fq "[sMsdQueue respondsToSelector:cbSel]" Hooks/AxsMetalSand.xm || { echo "runtime selector probe missing"; exit 1; }
grep -Fq "sMsdQueue, cbSel" Hooks/AxsMetalSand.xm || { echo "command buffer must be sent to queue, not device"; exit 1; }
! grep -Fq "sMsdDevice, @selector(newCommandBuffer)" Hooks/AxsMetalSand.xm || { echo "stale device newCommandBuffer call still present"; exit 1; }
grep -Fq "CGContextDrawImage(ctx, CGRectMake(0, 0, (CGFloat)w, (CGFloat)h), cg)" Hooks/AxsMetalSand.xm || { echo "plain texture draw missing"; exit 1; }
! grep -Fq "CGContextScaleCTM(ctx, 1, -1)" Hooks/AxsMetalSand.xm || { echo "stale texture flip still present (upside-down card)"; exit 1; }
