// HOOPS Whiteboard: a small Cocoa app hosting a HOOPS Visualize canvas.
#import <Cocoa/Cocoa.h>

#include "WhiteboardView.h"
#include "hoops_license.h"

#ifndef HOOPS_FONT_DIR
#define HOOPS_FONT_DIR ""
#endif

static HPS::World* gWorld = nullptr;

// The SDK's license macro may carry a trailing ';', so consume it through a function.
static char const* HoopsLicense() {
    return HOOPS_LICENSE;
}

static NSMenuItem* AddItem(NSMenu* menu, NSString* title, SEL action, NSString* key, NSEventModifierFlags mods) {
    NSMenuItem* item = [menu addItemWithTitle:title action:action keyEquivalent:key];
    item.keyEquivalentModifierMask = mods;
    return item;
}

static void BuildMenus(void) {
    NSMenu* bar = [[NSMenu alloc] init];
    [NSApp setMainMenu:bar];

    NSMenuItem* appItem = [[NSMenuItem alloc] init];
    [bar addItem:appItem];
    NSMenu* appMenu = [[NSMenu alloc] init];
    [appMenu addItemWithTitle:@"Quit HOOPS Whiteboard" action:@selector(terminate:) keyEquivalent:@"q"];
    appItem.submenu = appMenu;

    NSMenuItem* editItem = [[NSMenuItem alloc] init];
    [bar addItem:editItem];
    NSMenu* edit = [[NSMenu alloc] initWithTitle:@"Diagram"];
    editItem.submenu = edit;
    AddItem(edit, @"New Box at Cursor", @selector(newBoxAtCursor:), @"b", NSEventModifierFlagCommand);
    AddItem(edit, @"Convert to Cylinder", @selector(convertSelectedToCylinder:), @"c", NSEventModifierFlagCommand);
    AddItem(edit, @"New / Convert to Pill", @selector(convertSelectedToPill:), @"p", NSEventModifierFlagCommand);
    AddItem(edit, @"Select / Move", @selector(selectMode:), @"", 0);
    [edit addItem:[NSMenuItem separatorItem]];
    AddItem(edit, @"Place Box", @selector(placeService:), @"", 0);
    AddItem(edit, @"Place Cylinder", @selector(placeStorage:), @"", 0);
    AddItem(edit, @"Place Pill", @selector(placeEvent:), @"", 0);
    AddItem(edit, @"Place Client", @selector(placeClient:), @"", 0);
    AddItem(edit, @"Connect Nodes", @selector(connectMode:), @"", 0);
    [edit addItem:[NSMenuItem separatorItem]];
    AddItem(edit, @"Rename Selected…", @selector(renameAction:), @"", 0);
    AddItem(edit, @"Delete Selected", @selector(deleteAction:), @"\b", 0);
    [edit addItem:[NSMenuItem separatorItem]];
    AddItem(edit, @"Zoom to Fit", @selector(fitAction:), @"", 0);
    AddItem(edit, @"Load Example Diagram", @selector(exampleAction:), @"", 0);
    AddItem(edit, @"Clear Diagram", @selector(clearAction:), @"", 0);

    NSMenuItem* winItem = [[NSMenuItem alloc] init];
    [bar addItem:winItem];
    NSMenu* win = [[NSMenu alloc] initWithTitle:@"Window"];
    winItem.submenu = win;
    [win addItemWithTitle:@"Minimize" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    [NSApp setWindowsMenu:win];
}

@interface AppDelegate : NSObject <NSApplicationDelegate, NSWindowDelegate>
@property (nonatomic, strong) NSWindow* window;
@property (nonatomic, strong) WhiteboardView* whiteboardView;
@end

@implementation AppDelegate
- (void)applicationDidFinishLaunching:(NSNotification*)note {
    BuildMenus();

    NSRect frame = NSMakeRect(0, 0, 1200, 760);
    NSWindow* window = [[NSWindow alloc]
        initWithContentRect:frame
                  styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable |
                            NSWindowStyleMaskResizable
                    backing:NSBackingStoreBuffered
                      defer:NO];
    window.title = @"HOOPS Whiteboard";
    window.delegate = self;
    window.releasedWhenClosed = NO;
    [window setAcceptsMouseMovedEvents:YES];

    WhiteboardView* view = [[WhiteboardView alloc] initWithFrame:frame];
    view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    window.contentView = view;
    self.window = window;
    self.whiteboardView = view;
    [window center];
    [window makeKeyAndOrderFront:nil];
    [window makeFirstResponder:view];

    [view initializeCanvas];
    [NSApp activateIgnoringOtherApps:YES];
}

- (void)windowWillClose:(NSNotification*)note {
    [self.whiteboardView shutdownCanvas];
}

- (void)applicationWillTerminate:(NSNotification*)note {
    [self.whiteboardView shutdownCanvas];
    if (gWorld) {
        if (gWorld) { delete gWorld; gWorld = nullptr; }
        gWorld = nullptr;
    }
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication*)app { return YES; }
@end

int main(int argc, const char* argv[]) {
    @autoreleasepool {
        gWorld = new HPS::World(HoopsLicense());
        HPS::UTF8Array fontDirs;
        fontDirs.push_back("/System/Library/Fonts");
        fontDirs.push_back(HOOPS_FONT_DIR);
        gWorld->SetFontDirectories(fontDirs);

        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        AppDelegate* delegate = [[AppDelegate alloc] init];
        NSApp.delegate = delegate;
        [NSApp run];

        if (gWorld) { delete gWorld; gWorld = nullptr; }
    }
    return 0;
}
