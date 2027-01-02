/*
 * tuf-fnkeys.m — Lightweight, zero-permission macOS Fn-key helper with native HUD
 * for ASUS TUF Gaming F15 (FX506HC) Hackintosh
 *
 * Uses Carbon RegisterEventHotKey (no Accessibility or Input Monitoring needed):
 *   kVK_F16 (0x6A) <- F4  (ACPI _Q21 -> PS2K 0x0367): Mic Mute toggle + HUD
 *   kVK_F17 (0x40) <- F6  (ACPI _Q7C -> PS2K 0x0368): Display Backlight Off/On (safe instant wake)
 *   kVK_F18 (0x4F) <- F12 (ACPI _QAF -> PS2K 0x0369): Airplane Mode (Wi-Fi + BT) + HUD
 *   kVK_F19 (0x50) <- F9  (VoodooPS2 Macro Win+P)   : Change Display (Mirror/Extend or Settings) + HUD
 *   kVK_F20 (0x5A) <- F11 (ACPI _Q31 -> PS2K 0x036B): Safe Sleep (Lock Screen + Backlight Off)
 *
 * Note: F1-F3 (Volume), F5 (Aura RGB WMI), F7-F8 (Brightness), F10 (Trackpad Toggle),
 * Fn+Left/Right (Aura), and Fn+Up/Down (Keyboard Backlight) are handled natively in
 * ACPI / VoodooPS2Keyboard / BrightnessKeys.
 */

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#import <CoreAudio/CoreAudio.h>
#import <CoreGraphics/CoreGraphics.h>
#import <AudioToolbox/AudioToolbox.h>
#include <dlfcn.h>

enum {
    kHotKeyMicMute       = 1,
    kHotKeyDisplayOff    = 2,
    kHotKeyAirplaneMode  = 3,
    kHotKeyChangeDisplay = 4,
    kHotKeySafeSleep     = 5,
};

typedef int  (*BTGetStateFn)(void);
typedef void (*BTSetStateFn)(int);
typedef int  (*DSGetBrightFn)(CGDirectDisplayID, float *);
typedef int  (*DSSetBrightFn)(CGDirectDisplayID, float);
typedef void (*LockScreenFn)(void);

static BTGetStateFn  gBTGetState = NULL;
static BTSetStateFn  gBTSetState = NULL;
static DSGetBrightFn gDSGetBright = NULL;
static DSSetBrightFn gDSSetBright = NULL;
static LockScreenFn  gLockScreen = NULL;

static Float32 gSavedMicVolume = 0.75f;
static BOOL    gMicMuted = NO;

static float   gSavedBrightness = 0.8f;
static BOOL    gDisplayOff = NO;

static BOOL    gPrevWifiOn = YES;
static BOOL    gPrevBtOn = YES;
static NSString *gWifiDevice = @"en1";

static NSPanel *gHudPanel = nil;
static NSTimer *gHudTimer = nil;

/* Native macOS translucent glass HUD (bottom-center, auto-fades, zero permissions) */
static void showHUD(NSString *symbolName, NSString *text) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gHudTimer) {
            [gHudTimer invalidate];
            gHudTimer = nil;
        }
        if (gHudPanel) {
            [gHudPanel orderOut:nil];
            gHudPanel = nil;
        }

        NSScreen *screen = [NSScreen mainScreen];
        if (!screen) return;
        NSRect sf = screen.frame;
        CGFloat w = 230.0, h = 64.0;
        NSRect frame = NSMakeRect(
            sf.origin.x + (sf.size.width - w) * 0.5,
            sf.origin.y + 120.0,
            w, h
        );

        NSPanel *panel = [[NSPanel alloc] initWithContentRect:frame
                                                    styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                                                      backing:NSBackingStoreBuffered
                                                        defer:NO];
        panel.opaque = NO;
        panel.backgroundColor = [NSColor clearColor];
        panel.hasShadow = YES;
        panel.ignoresMouseEvents = YES;
        panel.level = kCGOverlayWindowLevel;
        panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                                   NSWindowCollectionBehaviorStationary |
                                   NSWindowCollectionBehaviorIgnoresCycle;

        NSVisualEffectView *vev = [[NSVisualEffectView alloc] initWithFrame:NSMakeRect(0, 0, w, h)];
        vev.material = NSVisualEffectMaterialHUDWindow;
        vev.blendingMode = NSVisualEffectBlendingModeBehindWindow;
        vev.state = NSVisualEffectStateActive;
        vev.wantsLayer = YES;
        vev.layer.cornerRadius = 16.0;
        vev.layer.masksToBounds = YES;

        NSImageView *iconView = [[NSImageView alloc] initWithFrame:NSMakeRect(18, 16, 32, 32)];
        if (@available(macOS 11.0, *)) {
            NSImage *img = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:text];
            NSImageSymbolConfiguration *cfg = [NSImageSymbolConfiguration configurationWithPointSize:22 weight:NSFontWeightMedium];
            iconView.image = [img imageWithSymbolConfiguration:cfg];
            iconView.contentTintColor = [NSColor labelColor];
        }
        [vev addSubview:iconView];

        NSTextField *label = [NSTextField labelWithString:text];
        label.frame = NSMakeRect(60, 20, w - 74, 24);
        label.font = [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold];
        label.textColor = [NSColor labelColor];
        label.lineBreakMode = NSLineBreakByTruncatingTail;
        [vev addSubview:label];

        panel.contentView = vev;
        [panel orderFrontRegardless];
        gHudPanel = panel;

        gHudTimer = [NSTimer scheduledTimerWithTimeInterval:1.3 repeats:NO block:^(NSTimer * _Nonnull t) {
            (void)t;
            [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
                ctx.duration = 0.25;
                gHudPanel.animator.alphaValue = 0.0;
            } completionHandler:^{
                [gHudPanel orderOut:nil];
                gHudPanel = nil;
            }];
            gHudTimer = nil;
        }];
    });
}

static NSString *runCommand(NSString *launchPath, NSArray<NSString *> *args) {
    NSTask *task = [[NSTask alloc] init];
    task.launchPath = launchPath;
    task.arguments = args;
    NSPipe *pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    task.standardError = [NSPipe pipe];
    @try {
        [task launch];
        [task waitUntilExit];
    } @catch (NSException *ex) {
        return @"";
    }
    NSData *data = [[pipe fileHandleForReading] readDataToEndOfFile];
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
}

static void runAsync(NSString *launchPath, NSArray<NSString *> *args) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        runCommand(launchPath, args);
    });
}

static void detectWifiDevice(void) {
    NSString *out = runCommand(@"/usr/sbin/networksetup", @[@"-listallhardwareports"]);
    NSArray<NSString *> *lines = [out componentsSeparatedByString:@"\n"];
    BOOL sawWifi = NO;
    for (NSString *line in lines) {
        if ([line containsString:@"Hardware Port: Wi-Fi"] || [line containsString:@"Hardware Port: AirPort"]) {
            sawWifi = YES;
        } else if (sawWifi && [line hasPrefix:@"Device: "]) {
            NSString *dev = [[line substringFromIndex:8] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (dev.length > 0) {
                gWifiDevice = dev;
                return;
            }
        }
    }
}

static void initPrivateAPIs(void) {
    void *bt = dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", RTLD_LAZY);
    if (bt) {
        gBTGetState = (BTGetStateFn)dlsym(bt, "IOBluetoothPreferenceGetControllerPowerState");
        gBTSetState = (BTSetStateFn)dlsym(bt, "IOBluetoothPreferenceSetControllerPowerState");
    }
    void *ds = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY);
    if (ds) {
        gDSGetBright = (DSGetBrightFn)dlsym(ds, "DisplayServicesGetBrightness");
        gDSSetBright = (DSSetBrightFn)dlsym(ds, "DisplayServicesSetBrightness");
    }
    void *lg = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_LAZY);
    if (lg) {
        gLockScreen = (LockScreenFn)dlsym(lg, "SACLockScreenImmediate");
    }
}

static BOOL getWifiPower(void) {
    NSString *out = runCommand(@"/usr/sbin/networksetup", @[@"-getairportpower", gWifiDevice]);
    return [out rangeOfString:@": On" options:NSCaseInsensitiveSearch].location != NSNotFound;
}

static void setWifiPower(BOOL on) {
    runCommand(@"/usr/sbin/networksetup", @[@"-setairportpower", gWifiDevice, on ? @"on" : @"off"]);
}

static BOOL isWifiAssociated(void) {
    NSString *out = runCommand(@"/sbin/ifconfig", @[gWifiDevice]);
    return [out rangeOfString:@"status: active" options:NSCaseInsensitiveSearch].location != NSNotFound;
}

/*
 * ForbiddenItlwm 0.8.0-alpha.2 boot race workaround:
 * On cold boot, airportd powers on en1 before FWLOAD completes (isDriverAvailable=0),
 * leaving IO80211 SCAN_MANAGER in SCAN_MANAGER_STATE_HALTED until Wi-Fi is cycled once.
 * Runs at most once per boot (marker in /tmp clears on reboot) and only if Wi-Fi is ON
 * yet not associated.
 */
static void kickstartWifiAfterBoot(void) {
    NSString *marker = @"/tmp/.tuf-wifi-boot-kick";
    if ([[NSFileManager defaultManager] fileExistsAtPath:marker]) return;

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        [NSThread sleepForTimeInterval:2.5];
        if ([[NSFileManager defaultManager] fileExistsAtPath:marker]) return;
        [[NSFileManager defaultManager] createFileAtPath:marker contents:[NSData data] attributes:nil];

        if (!getWifiPower()) {
            NSLog(@"WiFi boot-kick: Wi-Fi is OFF, skipping");
            return;
        }
        if (isWifiAssociated()) {
            NSLog(@"WiFi boot-kick: %@ already active, skipping", gWifiDevice);
            return;
        }

        NSLog(@"WiFi boot-kick: %@ stuck unassociated after boot (SCAN_MANAGER_STATE_HALTED) -> cycling power", gWifiDevice);
        setWifiPower(NO);
        [NSThread sleepForTimeInterval:1.0];
        setWifiPower(YES);
        NSLog(@"WiFi boot-kick: %@ power cycled ON", gWifiDevice);
    });
}

/* F4: Mic Mute Toggle (CoreAudio input mute + volume + native HUD) */
static void handleMicMute(void) {
    AudioDeviceID deviceID = kAudioObjectUnknown;
    UInt32 size = sizeof(deviceID);
    AudioObjectPropertyAddress defaultAddr = {
        kAudioHardwarePropertyDefaultInputDevice,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain
    };
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &defaultAddr, 0, NULL, &size, &deviceID) != noErr || deviceID == kAudioObjectUnknown) {
        NSLog(@"F4 MicMute: no default input device");
        return;
    }

    AudioObjectPropertyAddress volAddr = {
        kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        kAudioDevicePropertyScopeInput,
        kAudioObjectPropertyElementMain
    };
    AudioObjectPropertyAddress muteAddr = {
        kAudioDevicePropertyMute,
        kAudioDevicePropertyScopeInput,
        kAudioObjectPropertyElementMain
    };

    BOOL hasVol = AudioObjectHasProperty(deviceID, &volAddr);
    BOOL hasMute = AudioObjectHasProperty(deviceID, &muteAddr);

    Float32 curVol = 0.0f;
    UInt32 volSize = sizeof(curVol);
    if (hasVol) AudioObjectGetPropertyData(deviceID, &volAddr, 0, NULL, &volSize, &curVol);

    UInt32 curMute = 0;
    UInt32 muteSize = sizeof(curMute);
    if (hasMute) AudioObjectGetPropertyData(deviceID, &muteAddr, 0, NULL, &muteSize, &curMute);

    BOOL currentlyMuted = (hasMute && curMute != 0) || (hasVol && curVol <= 0.001f);

    if (!currentlyMuted) {
        if (hasVol && curVol > 0.05f) gSavedMicVolume = curVol;
        gMicMuted = YES;
        if (hasMute) {
            UInt32 m = 1;
            AudioObjectSetPropertyData(deviceID, &muteAddr, 0, NULL, sizeof(m), &m);
        }
        if (hasVol) {
            Float32 z = 0.0f;
            AudioObjectSetPropertyData(deviceID, &volAddr, 0, NULL, sizeof(z), &z);
        }
        NSLog(@"F4 MicMute: MUTED (saved=%.2f)", gSavedMicVolume);
        showHUD(@"mic.slash.fill", @"Mic Muted");
    } else {
        gMicMuted = NO;
        Float32 restore = (gSavedMicVolume > 0.05f) ? gSavedMicVolume : 0.75f;
        if (hasMute) {
            UInt32 m = 0;
            AudioObjectSetPropertyData(deviceID, &muteAddr, 0, NULL, sizeof(m), &m);
        }
        if (hasVol) {
            AudioObjectSetPropertyData(deviceID, &volAddr, 0, NULL, sizeof(restore), &restore);
        }
        NSLog(@"F4 MicMute: UNMUTED (vol=%.2f)", restore);
        showHUD(@"mic.fill", [NSString stringWithFormat:@"Mic On (%d%%)", (int)roundf(restore * 100.0f)]);
    }
}

/* F6: Safe Display Backlight Off/On (keeps eDP link alive so wake is instant!) */
static void handleDisplayOff(void) {
    if (!gDSGetBright || !gDSSetBright) return;
    CGDirectDisplayID d = CGMainDisplayID();
    float cur = 1.0f;
    gDSGetBright(d, &cur);

    if (cur > 0.01f) {
        gSavedBrightness = cur;
        gDisplayOff = YES;
        gDSSetBright(d, 0.0f);
        NSLog(@"F6 DisplayOff: backlight -> 0.0 (saved=%.2f)", gSavedBrightness);
    } else {
        float restore = (gSavedBrightness > 0.05f) ? gSavedBrightness : 0.8f;
        gDisplayOff = NO;
        gDSSetBright(d, restore);
        NSLog(@"F6 DisplayOff: backlight -> %.2f", restore);
        showHUD(@"sun.max.fill", @"Display On");
    }
}

/* F11: Real System Sleep (S0ix Deep Idle via pmset sleepnow, 5s spam guard) */
static void handleSafeSleep(void) {
    static NSTimeInterval lastSleepTrigger = 0;
    NSTimeInterval now = [NSProcessInfo processInfo].systemUptime;
    if (now - lastSleepTrigger < 5.0) {
        NSLog(@"F11 Sleep: ignored rapid repeat (%.1fs)", now - lastSleepTrigger);
        return;
    }
    lastSleepTrigger = now;
    NSLog(@"F11 Sleep: triggering pmset sleepnow");
    showHUD(@"moon.fill", @"Sleeping...");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)),
                   dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        runCommand(@"/usr/bin/pmset", @[@"sleepnow"]);
    });
}

/* F9: Change Display (Mirror <-> Extend with 2+ displays, or Displays Settings with 1) */
static void handleChangeDisplay(void) {
    static NSTimeInterval lastDisplayTrigger = 0;
    NSTimeInterval now = [NSProcessInfo processInfo].systemUptime;
    if (now - lastDisplayTrigger < 0.6) return;
    lastDisplayTrigger = now;

    CGDirectDisplayID displays[16];
    uint32_t count = 0;
    if (CGGetOnlineDisplayList(16, displays, &count) != kCGErrorSuccess || count < 2) {
        NSLog(@"F9 ChangeDisplay: 1 display -> opening Displays Settings");
        showHUD(@"display", @"Displays Settings");
        runAsync(@"/usr/bin/open", @[@"x-apple.systempreferences:com.apple.Displays-Settings.extension"]);
        return;
    }

    CGDirectDisplayID mainDisplay = CGMainDisplayID();
    BOOL isMirrored = CGDisplayIsInMirrorSet(mainDisplay);

    CGDisplayConfigRef cfg = NULL;
    if (CGBeginDisplayConfiguration(&cfg) != kCGErrorSuccess) return;

    for (uint32_t i = 0; i < count; i++) {
        if (displays[i] == mainDisplay) continue;
        CGConfigureDisplayMirrorOfDisplay(cfg, displays[i], isMirrored ? kCGNullDirectDisplay : mainDisplay);
    }

    if (CGCompleteDisplayConfiguration(cfg, kCGConfigureForSession) == kCGErrorSuccess) {
        NSLog(@"F9 ChangeDisplay: %s", isMirrored ? "Extended" : "Mirrored");
        showHUD(@"display.2", isMirrored ? @"Display Extended" : @"Display Mirrored");
    } else {
        CGCancelDisplayConfiguration(cfg);
    }
}

/* F12: Airplane Mode (Wi-Fi + Bluetooth toggle + native HUD) */
static void handleAirplaneMode(void) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        BOOL wifiOn = getWifiPower();
        BOOL btOn = gBTGetState ? (gBTGetState() != 0) : NO;

        if (wifiOn || btOn) {
            gPrevWifiOn = wifiOn;
            gPrevBtOn = btOn;
            if (wifiOn) setWifiPower(NO);
            if (btOn && gBTSetState) gBTSetState(0);
            NSLog(@"F12 AirplaneMode: ON");
            showHUD(@"airplane", @"Airplane Mode On");
        } else {
            BOOL restoreWifi = gPrevWifiOn || !gPrevBtOn;
            BOOL restoreBt = gPrevBtOn || !gPrevWifiOn;
            if (restoreWifi) setWifiPower(YES);
            if (restoreBt && gBTSetState) gBTSetState(1);
            NSLog(@"F12 AirplaneMode: OFF");
            showHUD(@"wifi", @"Airplane Mode Off");
        }
    });
}

static OSStatus hotKeyHandler(EventHandlerCallRef nextHandler, EventRef theEvent, void *userData) {
    (void)nextHandler;
    (void)userData;
    EventHotKeyID hkID;
    if (GetEventParameter(theEvent, kEventParamDirectObject, typeEventHotKeyID, NULL, sizeof(hkID), NULL, &hkID) != noErr) {
        return noErr;
    }

    switch (hkID.id) {
        case kHotKeyMicMute:       handleMicMute(); break;
        case kHotKeyDisplayOff:    handleDisplayOff(); break;
        case kHotKeyAirplaneMode:  handleAirplaneMode(); break;
        case kHotKeyChangeDisplay: handleChangeDisplay(); break;
        case kHotKeySafeSleep:     handleSafeSleep(); break;
        default: break;
    }
    return noErr;
}

int main(int argc, const char *argv[]) {
    (void)argc;
    (void)argv;
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];

        detectWifiDevice();
        initPrivateAPIs();
        kickstartWifiAfterBoot();

        EventTypeSpec eventType = { kEventClassKeyboard, kEventHotKeyPressed };
        InstallApplicationEventHandler(&hotKeyHandler, 1, &eventType, NULL, NULL);

        EventHotKeyRef r1 = NULL, r2 = NULL, r3 = NULL, r4 = NULL, r4b = NULL, r5 = NULL;
        EventHotKeyID id1 = { 'TUFK', kHotKeyMicMute };
        EventHotKeyID id2 = { 'TUFK', kHotKeyDisplayOff };
        EventHotKeyID id3 = { 'TUFK', kHotKeyAirplaneMode };
        EventHotKeyID id4 = { 'TUFK', kHotKeyChangeDisplay };
        EventHotKeyID id5 = { 'TUFK', kHotKeySafeSleep };

        RegisterEventHotKey(kVK_F16, 0, id1, GetApplicationEventTarget(), 0, &r1);
        RegisterEventHotKey(kVK_F17, 0, id2, GetApplicationEventTarget(), 0, &r2);
        RegisterEventHotKey(kVK_F18, 0, id3, GetApplicationEventTarget(), 0, &r3);
        RegisterEventHotKey(kVK_F19, 0, id4, GetApplicationEventTarget(), 0, &r4);
        RegisterEventHotKey(kVK_F19, cmdKey, id4, GetApplicationEventTarget(), 0, &r4b);
        RegisterEventHotKey(kVK_F20, 0, id5, GetApplicationEventTarget(), 0, &r5);

        NSLog(@"tuf-fnkeys started (wifi=%@, bt=%s, ds=%s, lock=%s)",
              gWifiDevice,
              gBTGetState ? "ok" : "no",
              gDSSetBright ? "ok" : "no",
              gLockScreen ? "ok" : "no");
        [NSApp run];
    }
    return 0;
}
