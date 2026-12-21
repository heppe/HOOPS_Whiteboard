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
    AddItem(appMenu, @"Load Example Diagram", @selector(exampleAction:), @"", 0);
    AddItem(appMenu, @"Clear Diagram", @selector(clearAction:), @"", 0);
    [appMenu addItem:[NSMenuItem separatorItem]];
    [appMenu addItemWithTitle:@"Quit HOOPS Whiteboard" action:@selector(terminate:) keyEquivalent:@"q"];
    appItem.submenu = appMenu;

    NSMenuItem* editItem = [[NSMenuItem alloc] init];
    [bar addItem:editItem];
    NSMenu* edit = [[NSMenu alloc] initWithTitle:@"Diagram"];
    editItem.submenu = edit;
    AddItem(edit, @"New Box", @selector(newBoxAtCursor:), @"b", NSEventModifierFlagCommand);
    AddItem(edit, @"New Cylinder", @selector(convertSelectedToCylinder:), @"c", NSEventModifierFlagCommand);
    AddItem(edit, @"New Pill", @selector(convertSelectedToPill:), @"p", NSEventModifierFlagCommand);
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

    NSMenuItem* helpItem = [[NSMenuItem alloc] init];
    [bar addItem:helpItem];
    NSMenu* help = [[NSMenu alloc] initWithTitle:@"Help"];
    helpItem.submenu = help;
    AddItem(help, @"Keyboard Shortcuts…", @selector(showShortcuts:), @"?", NSEventModifierFlagCommand);
    [NSApp setHelpMenu:help];
}

@interface AppDelegate : NSObject <NSApplicationDelegate, NSWindowDelegate>
@property (nonatomic, strong) NSWindow* window;
@property (nonatomic, strong) WhiteboardView* whiteboardView;
@end

@implementation AppDelegate

- (void)showShortcuts:(id)sender {
    NSAlert* alert = [[NSAlert alloc] init];
    alert.messageText = @"HOOPS Whiteboard Shortcuts";
    alert.informativeText =
        @"⌘B  —  New Box / Convert to Box\n"
        @"⌘C  —  New Cylinder / Convert to Cylinder\n"
        @"⌘P  —  New Pill / Convert to Pill\n"
        @"⌘←↑↓→  —  Branch connected node\n"
        @"C  —  Connect two nodes\n"
        @"1 / 2 / 3 / 4  —  Place Box / Cylinder / Pill / Client\n"
        @"Type directly  —  Rename selected node\n"
        @"Return  —  Finish typing\n"
        @"Esc  —  Unselect / cancel mode\n"
        @"Space + Drag  —  Pan canvas\n"
        @"Scroll / + / -  —  Zoom\n"
        @"F  —  Zoom to Fit\n"
        @"Delete  —  Delete selected node or edge";
    [alert addButtonWithTitle:@"OK"];
    [alert runModal];
}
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
