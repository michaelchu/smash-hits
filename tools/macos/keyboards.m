// Device identity is lost in Godot's InputEventKey. Match keyboard collections
// regardless of transport (including the internal composite and Bluetooth LE).
#import <AppKit/AppKit.h>
#import <IOKit/hid/IOHIDManager.h>
#import <IOKit/hidsystem/IOHIDLib.h>
#include <unistd.h>

// HID usages in wire order: A D W S LeftShift RightShift Space J K L I O.
static const uint32_t keys[] = {4, 7, 26, 22, 225, 229, 44, 13, 14, 15, 12, 18};
static IOHIDDeviceRef seats[2];
static pid_t parent;

static void sendByte(uint8_t code) {
    if (write(STDOUT_FILENO, &code, 1) != 1) _exit(1);
}

static void removed(void *context, IOReturn result, void *sender, IOHIDDeviceRef device) {
    if (device == seats[0] || device == seats[1]) {
        sendByte(4);
        _exit(0);
    }
}

static void route(IOHIDDeviceRef device, uint32_t usage, bool down) {
    unsigned index = 0;
    while (index < 12 && keys[index] != usage) index++;
    if (!usage || index == 12) return;

    if (!seats[1]) {
        if (down && index == 6 && device != seats[0]) {
            int side = seats[0] ? 1 : 0;
            seats[side] = device;
            sendByte(side + 1);
        }
        return;
    }
    if (device != seats[0] && device != seats[1]) return;
    sendByte(128 | (device == seats[1] ? 32 : 0) | (down ? 16 : 0) | index);
}

static void input(void *context, IOReturn result, void *sender, IOHIDValueRef value) {
    if (result || !value) return;
    IOHIDElementRef element = IOHIDValueGetElement(value);
    if (IOHIDElementGetUsagePage(element) != kHIDPage_KeyboardOrKeypad) return;
    if (NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier != parent) return;
    route(IOHIDElementGetDevice(element), IOHIDElementGetUsage(element),
          IOHIDValueGetIntegerValue(value) != 0);
}

int main(int argc, char **argv) {
    parent = getppid();
    IOHIDManagerRef manager = IOHIDManagerCreate(NULL, 0);
    NSDictionary *match = @{@kIOHIDDeviceUsagePageKey: @(kHIDPage_GenericDesktop),
                            @kIOHIDDeviceUsageKey: @(kHIDUsage_GD_Keyboard)};
    IOHIDManagerSetDeviceMatching(manager, (__bridge CFDictionaryRef)match);
    if (argc == 2 && !strcmp(argv[1], "--list")) {
        CFSetRef found = IOHIDManagerCopyDevices(manager);
        for (id item in (__bridge NSSet *)found) {
            IOHIDDeviceRef device = (__bridge IOHIDDeviceRef)item;
            NSLog(@"%@ (%@)", IOHIDDeviceGetProperty(device, CFSTR(kIOHIDProductKey)),
                  IOHIDDeviceGetProperty(device, CFSTR(kIOHIDTransportKey)));
        }
        return 0;
    }
    if (IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) != kIOHIDAccessTypeGranted) {
        IOHIDRequestAccess(kIOHIDRequestTypeListenEvent);
        sendByte(3);
        return 0;
    }
    IOHIDManagerRegisterInputValueCallback(manager, input, NULL);
    IOHIDManagerRegisterDeviceRemovalCallback(manager, removed, NULL);
    IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
    if (IOHIDManagerOpen(manager, 0) != kIOReturnSuccess) {
        sendByte(4);
        return 1;
    }
    while (getppid() == parent) {
        @autoreleasepool { CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.5, false); }
    }
    return 0;
}
