/*
 * tuf-fnkeys.m — Lightweight, zero-permission macOS Fn-key helper
 * for ASUS TUF Gaming F15 (FX506HC) Hackintosh
 *
 * Uses Carbon RegisterEventHotKey (no Accessibility or Input Monitoring needed):
 *   kVK_F16 (0x6A) <- F4  (ACPI _Q21 -> PS2K 0x0367): Mic Mute toggle
 *   kVK_F17 (0x40) <- F6  (ACPI _Q7C -> PS2K 0x0368): Display Off
 *   kVK_F18 (0x4F) <- F12 (ACPI _QAF -> PS2K 0x0369): Airplane Mode (Wi-Fi + BT)
 *   kVK_F19 (0x50) <- F9  (VoodooPS2 Macro Win+P)   : Change Display (Mirror/Extend or Settings)
 *
 * Note: F1-F3 (Volume), F5 (Aura RGB WMI), F7-F8 (Brightness), F10 (Trackpad Toggle),
 * F11 (Sleep), Fn+Left/Right (Aura), and Fn+Up/Down (Keyboard Backlight) are handled
 * natively in ACPI / VoodooPS2Keyboard / BrightnessKeys with no userspace helper required.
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
};

typedef int (*BTGetStateFn)(void);
typedef void (*BTSetStateFn)(int);

static BTGetStateFn gBTGetState = NULL;
static BTSetStateFn gBTSetState = NULL;

static Float32 gSavedMicVolume = 0.75f;
static BOOL gMicMuted = NO;

static BOOL gAirplaneOn = NO;
static BOOL gPrevWifiOn = YES;
static BOOL gPrevBtOn = YES;
static NSString *gWifiDevice = @"en1";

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

static void showNotification(NSString *title, NSString *body) {
    NSString *script = [NSString stringWithFormat:
        @"display notification \"%@\" with title \"%@\"",
        [body stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""],
        [title stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""]];
    runAsync(@"/usr/bin/osascript", @[@"-e", script]);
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

static void initBluetoothAPI(void) {
    void *handle = dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", RTLD_LAZY);
    if (handle) {
        gBTGetState = (BTGetStateFn)dlsym(handle, "IOBluetoothPreferenceGetControllerPowerState");
        gBTSetState = (BTSetStateFn)dlsym(handle, "IOBluetoothPreferenceSetControllerPowerState");
    }
}

static BOOL getWifiPower(void) {
    NSString *out = runCommand(@"/usr/sbin/networksetup", @[@"-getairportpower", gWifiDevice]);
    return [out rangeOfString:@": On" options:NSCaseInsensitiveSearch].location != NSNotFound;
}

static void setWifiPower(BOOL on) {
    runCommand(@"/usr/sbin/networksetup", @[@"-setairportpower", gWifiDevice, on ? @"on" : @"off"]);
}

/* F4: Mic Mute Toggle (CoreAudio input volume + hardware mute if supported) */
static void handleMicMute(void) {
    AudioDeviceID deviceID = kAudioObjectUnknown;
    UInt32 size = sizeof(deviceID);
    AudioObjectPropertyAddress defaultAddr = {
        kAudioHardwarePropertyDefaultInputDevice,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain
    };
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &defaultAddr, 0, NULL, &size, &deviceID) != noErr || deviceID == kAudioObjectUnknown) {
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
    if (hasVol) {
        AudioObjectGetPropertyData(deviceID, &volAddr, 0, NULL, &volSize, &curVol);
    }

    UInt32 curMute = 0;
    UInt32 muteSize = sizeof(curMute);
    if (hasMute) {
        AudioObjectGetPropertyData(deviceID, &muteAddr, 0, NULL, &muteSize, &curMute);
    }

    BOOL currentlyMuted = gMicMuted || (hasMute && curMute != 0) || (hasVol && curVol <= 0.001f);

    if (!currentlyMuted) {
        if (hasVol && curVol > 0.01f) {
            gSavedMicVolume = curVol;
        }
        gMicMuted = YES;
        if (hasMute) {
            UInt32 m = 1;
            AudioObjectSetPropertyData(deviceID, &muteAddr, 0, NULL, sizeof(m), &m);
        }
        if (hasVol) {
            Float32 z = 0.0f;
            AudioObjectSetPropertyData(deviceID, &volAddr, 0, NULL, sizeof(z), &z);
        }
        showNotification(@"Microphone", @"Microphone Muted");
    } else {
        gMicMuted = NO;
        if (hasMute) {
            UInt32 m = 0;
            AudioObjectSetPropertyData(deviceID, &muteAddr, 0, NULL, sizeof(m), &m);
        }
        if (hasVol) {
            Float32 restore = (gSavedMicVolume > 0.05f) ? gSavedMicVolume : 0.75f;
            AudioObjectSetPropertyData(deviceID, &volAddr, 0, NULL, sizeof(restore), &restore);
        }
        showNotification(@"Microphone", [NSString stringWithFormat:@"Microphone On (%d%%)", (int)roundf(((gSavedMicVolume > 0.05f) ? gSavedMicVolume : 0.75f) * 100.0f)]);
    }
}

/* F6: Display Off */
static void handleDisplayOff(void) {
    runAsync(@"/usr/bin/pmset", @[@"displaysleepnow"]);
}

/* F9: Change Display (Mirror <-> Extend with 2+ displays, or Displays Settings with 1) */
static void handleChangeDisplay(void) {
    CGDirectDisplayID displays[16];
    uint32_t count = 0;
    if (CGGetOnlineDisplayList(16, displays, &count) != kCGErrorSuccess || count < 2) {
        runAsync(@"/usr/bin/open", @[@"x-apple.systempreferences:com.apple.Displays-Settings.extension"]);
        return;
    }

    CGDirectDisplayID mainDisplay = CGMainDisplayID();
    BOOL isMirrored = CGDisplayIsInMirrorSet(mainDisplay);

    CGDisplayConfigRef cfg = NULL;
    if (CGBeginDisplayConfiguration(&cfg) != kCGErrorSuccess) {
        return;
    }

    for (uint32_t i = 0; i < count; i++) {
        if (displays[i] == mainDisplay) continue;
        if (isMirrored) {
            CGConfigureDisplayMirrorOfDisplay(cfg, displays[i], kCGNullDirectDisplay);
        } else {
            CGConfigureDisplayMirrorOfDisplay(cfg, displays[i], mainDisplay);
        }
    }

    if (CGCompleteDisplayConfiguration(cfg, kCGConfigureForSession) == kCGErrorSuccess) {
        showNotification(@"Display", isMirrored ? @"Switched to Extended Display" : @"Switched to Mirrored Display");
    } else {
        CGCancelDisplayConfiguration(cfg);
    }
}

/* F12: Airplane Mode (Wi-Fi + Bluetooth toggle) */
static void handleAirplaneMode(void) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        BOOL wifiOn = getWifiPower();
        BOOL btOn = gBTGetState ? (gBTGetState() != 0) : NO;

        if (wifiOn || btOn) {
            gPrevWifiOn = wifiOn;
            gPrevBtOn = btOn;
            gAirplaneOn = YES;
            if (wifiOn) setWifiPower(NO);
            if (btOn && gBTSetState) gBTSetState(0);
            showNotification(@"Airplane Mode", @"Airplane Mode On (Wi-Fi & Bluetooth Off)");
        } else {
            gAirplaneOn = NO;
            BOOL restoreWifi = gPrevWifiOn || !gPrevBtOn;
            BOOL restoreBt = gPrevBtOn || !gPrevWifiOn;
            if (restoreWifi) setWifiPower(YES);
            if (restoreBt && gBTSetState) gBTSetState(1);
            showNotification(@"Airplane Mode", @"Airplane Mode Off (Wireless Restored)");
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
        case kHotKeyMicMute:
            handleMicMute();
            break;
        case kHotKeyDisplayOff:
            handleDisplayOff();
            break;
        case kHotKeyAirplaneMode:
            handleAirplaneMode();
            break;
        case kHotKeyChangeDisplay:
            handleChangeDisplay();
            break;
        default:
            break;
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
        initBluetoothAPI();

        EventTypeSpec eventType = { kEventClassKeyboard, kEventHotKeyPressed };
        InstallApplicationEventHandler(&hotKeyHandler, 1, &eventType, NULL, NULL);

        EventHotKeyRef r1 = NULL, r2 = NULL, r3 = NULL, r4 = NULL;
        EventHotKeyID id1 = { 'TUFK', kHotKeyMicMute };
        EventHotKeyID id2 = { 'TUFK', kHotKeyDisplayOff };
        EventHotKeyID id3 = { 'TUFK', kHotKeyAirplaneMode };
        EventHotKeyID id4 = { 'TUFK', kHotKeyChangeDisplay };

        RegisterEventHotKey(kVK_F16, 0, id1, GetApplicationEventTarget(), 0, &r1);
        RegisterEventHotKey(kVK_F17, 0, id2, GetApplicationEventTarget(), 0, &r2);
        RegisterEventHotKey(kVK_F18, 0, id3, GetApplicationEventTarget(), 0, &r3);
        RegisterEventHotKey(kVK_F19, 0, id4, GetApplicationEventTarget(), 0, &r4);

        NSLog(@"tuf-fnkeys started (wifi=%@, bt=%s)", gWifiDevice, gBTGetState ? "ok" : "unavailable");
        [NSApp run];
    }
    return 0;
}
