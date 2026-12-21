// WhiteboardView: a Cocoa NSView that hosts a HOOPS Visualize (HPS) canvas and
// turns mouse/keyboard input into whiteboard edits.
#import <Cocoa/Cocoa.h>

#include "Diagram.h"

#include "hps.h"
#include "sprk.h"

enum class Tool { Select, Place, Connect };

@interface WhiteboardView : NSView <CALayerDelegate> {
    HPS::Canvas canvas;
    HPS::View hpsView;
    HPS::Model model;
    Diagram diagram;

    Tool tool;
    NodeKind placeKind;
    int selectedNode;
    int selectedEdge;
    bool typingIntoSelected;

    // Drag & pan state
    bool draggingNode;
    bool panning;
    bool spaceDown;
    float dragOffsetX, dragOffsetY;
    NSPoint lastViewPoint;

    // Connect state
    int connectFrom;       // node where a connection started, or -1
    bool connectDragging;
    float cursorX, cursorY;
}
- (void)initializeCanvas;
- (void)shutdownCanvas;
- (void)redraw;
- (void)zoomToFit;
- (void)clearDiagram;
- (void)loadExample;
- (void)newBoxAtCursor:(id)sender;
- (void)convertSelectedToCylinder:(id)sender;
- (void)convertSelectedToPill:(id)sender;
@end
