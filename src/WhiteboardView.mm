#import "WhiteboardView.h"

#include <algorithm>
#include <cmath>
#include <string>

namespace {

char const* KindName(NodeKind k) {
    switch (k) {
        case NodeKind::Service: return "Box";
        case NodeKind::Storage: return "Cylinder";
        case NodeKind::Event: return "Pill";
        case NodeKind::Client: return "Client";
    }
    return "";
}

}  // namespace

@implementation WhiteboardView

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        tool = Tool::Select;
        placeKind = NodeKind::Service;
        selectedNode = selectedEdge = -1;
    typingIntoSelected = false;
        typingIntoSelected = false;
        draggingNode = panning = spaceDown = false;
        dragOffsetX = dragOffsetY = 0;
        lastViewPoint = NSZeroPoint;
        connectFrom = -1;
        connectDragging = false;
        cursorX = cursorY = 0;
    }
    return self;
}

- (BOOL)isFlipped { return NO; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent*)e { return YES; }

- (void)initializeCanvas {
    // Metal needs a layer-backed view on macOS.
    self.wantsLayer = YES;
    self.layerContentsRedrawPolicy = NSViewLayerContentsRedrawDuringViewResize;
    self.layer.delegate = self;

    HPS::ApplicationWindowOptionsKit opts;
    opts.SetDriver(HPS::Window::Driver::Metal);
    opts.SetAntiAliasCapable(true);
    canvas = HPS::Factory::CreateCanvas(reinterpret_cast<HPS::WindowHandle>(self), "whiteboard", opts);

    hpsView = HPS::Factory::CreateView("whiteboard_view");
    model = HPS::Factory::CreateModel("diagram");
    hpsView.AttachModel(model);
    canvas.AttachViewAsLayout(hpsView);

    HPS::SegmentKey vs = hpsView.GetSegmentKey();
    vs.GetCameraControl()
        .SetPosition(HPS::Point(0, 0, 20))
        .SetTarget(HPS::Point(0, 0, 0))
        .SetUpVector(HPS::Vector(0, 1, 0))
        .SetProjection(HPS::Camera::Projection::Orthographic)
        .SetField(22.0f, 22.0f);
    canvas.GetWindowKey().GetSubwindowControl().SetBackground(HPS::Subwindow::Background::GradientTopToBottom);
    canvas.GetWindowKey().GetMaterialMappingControl()
        .SetWindowColor(HPS::RGBAColor(0.985f, 0.985f, 0.98f, 1.0f))
        .SetWindowContrastColor(HPS::RGBAColor(0.68f, 0.69f, 0.72f, 1.0f));
    model.GetSegmentKey().GetVisibilityControl().SetLines(true).SetFaces(true).SetEdges(true);

    [self redraw];
    canvas.UpdateWithNotifier(HPS::Window::UpdateType::Complete).Wait();
}

- (void)shutdownCanvas {
    if (self.layer.delegate == self) self.layer.delegate = nil;
    if (!canvas.Empty()) {
        canvas.Delete();
        canvas = HPS::Canvas();
    }
    if (!hpsView.Empty()) {
        hpsView.Delete();
        hpsView = HPS::View();
    }
    if (!model.Empty()) {
        model.Delete();
        model = HPS::Model();
    }
}

- (void)dealloc {
    if (self.layer.delegate == self) self.layer.delegate = nil;
    [super dealloc];
}

- (void)fitNodeToExactText:(int)nodeId includeCursor:(BOOL)includeCursor {
    if (nodeId < 0 || canvas.Empty() || model.Empty()) return;
    Node const* n = diagram.FindNode(nodeId);
    if (!n) return;
    std::string text = n->label;
    if (includeCursor) text += "\xE2\x96\xA1";
    if (text.empty()) {
        diagram.FitNodeToTextExtent(nodeId, 0.0f, 0.0f);
        return;
    }
    model.GetSegmentKey().GetTextAttributeControl()
        .SetFont("System Font")
        .SetSize(30.0f, HPS::Text::SizeUnits::Pixels);
    HPS::KeyPath path = HPS::SprocketPath(canvas, canvas.GetAttachedLayout(), hpsView, model).GetKeyPath();
    float xf = 0.0f, yf = 0.0f;
    if (path.ComputeTextExtent(text.c_str(), xf, yf)) {
        HPS::Point bl = [self worldPointForViewPoint:NSMakePoint(0, 0)];
        HPS::Point tr = [self worldPointForViewPoint:NSMakePoint(self.bounds.size.width, self.bounds.size.height)];
        float worldW = xf * std::fabs(tr.x - bl.x);
        float worldH = yf * std::fabs(tr.y - bl.y);
        diagram.FitNodeToTextExtent(nodeId, worldW, worldH);
    } else {
        diagram.FitNodeToLabel(nodeId);
    }
}

- (void)measureText:(std::string const&)text sizePx:(float)sizePx outW:(float&)outW outH:(float&)outH {
    outW = 0.0f;
    outH = 0.0f;
    if (text.empty() || canvas.Empty() || model.Empty()) return;
    model.GetSegmentKey().GetTextAttributeControl()
        .SetFont("System Font")
        .SetSize(sizePx, HPS::Text::SizeUnits::Pixels);
    HPS::KeyPath path = HPS::SprocketPath(canvas, canvas.GetAttachedLayout(), hpsView, model).GetKeyPath();
    HPS::Point bl = [self worldPointForViewPoint:NSMakePoint(0, 0)];
    HPS::Point tr = [self worldPointForViewPoint:NSMakePoint(self.bounds.size.width, self.bounds.size.height)];
    float viewW = std::fabs(tr.x - bl.x);
    float viewH = std::fabs(tr.y - bl.y);
    float xf = 0.0f, yf = 0.0f;
    if (text.back() == ' ') {
        std::string padded = text + "|";
        float px = 0.0f, py = 0.0f, bx = 0.0f, by = 0.0f;
        if (path.ComputeTextExtent(padded.c_str(), px, py) && path.ComputeTextExtent("|", bx, by)) {
            outW = std::max(0.0f, px - bx) * viewW;
            outH = py * viewH;
        }
    } else if (path.ComputeTextExtent(text.c_str(), xf, yf)) {
        outW = xf * viewW;
        outH = yf * viewH;
    }
}

- (void)redraw {
    if (canvas.Empty() || model.Empty()) return;
    float cursorLabelW = 0.0f, cursorGlyphW = 0.0f;
    if (typingIntoSelected && selectedNode >= 0) {
        if (Node const* n = diagram.FindNode(selectedNode)) {
            float dummyH = 0.0f;
            if (!n->label.empty()) [self measureText:n->label sizePx:30.0f outW:cursorLabelW outH:dummyH];
            [self measureText:"\xE2\x96\xA1" sizePx:45.0f outW:cursorGlyphW outH:dummyH];
            cursorGlyphW *= 0.67f;
        }
    }
    HPS::SegmentKey root = model.GetSegmentKey();
    diagram.Render(root, selectedNode, selectedEdge, connectFrom, cursorX, cursorY,
                   tool == Tool::Connect && connectFrom >= 0, typingIntoSelected,
                   cursorLabelW, cursorGlyphW);
    canvas.Update();
    [self updateTitle];
}

- (void)updateTitle {
    NSString* mode;
    switch (tool) {
        case Tool::Place:
            mode = [NSString stringWithFormat:@"Place %s (click to place, Esc to finish)", KindName(placeKind)];
            break;
        case Tool::Connect:
            mode = connectFrom < 0 ? @"Connect: click or drag from a source node"
                                   : @"Connect: click the target node";
            break;
        default:
            mode = @"\u2318B box, \u2318C cylinder, \u2318P pill, \u2318\u2190\u2191\u2193\u2192 branch, C connect";
            break;
    }
    self.window.title = [NSString stringWithFormat:@"HOOPS Whiteboard — %@", mode];
}

- (void)displayLayer:(CALayer*)layer { [self refresh]; }
- (void)drawRect:(NSRect)dirty { [self refresh]; }
- (void)refresh {
    if (!canvas.Empty()) canvas.UpdateWithNotifier(HPS::Window::UpdateType::Refresh).Wait();
}

// ---- Coordinate helpers -------------------------------------------------

- (HPS::KeyPath)modelKeyPath {
    return HPS::SprocketPath(canvas, canvas.GetAttachedLayout(), hpsView, model).GetKeyPath();
}

// Convert Cocoa NSView event point (bottom-left origin, points) into HPS Window space ([-1, 1], +y up).
- (HPS::Point)windowPointForViewPoint:(NSPoint)p {
    NSSize sz = self.bounds.size;
    float wx = (sz.width > 0) ? (2.0f * static_cast<float>(p.x / sz.width) - 1.0f) : 0.0f;
    float wy = (sz.height > 0) ? (2.0f * static_cast<float>(p.y / sz.height) - 1.0f) : 0.0f;
    return HPS::Point(wx, wy, 0.0f);
}

- (HPS::Point)worldPointForViewPoint:(NSPoint)p {
    HPS::Point win = [self windowPointForViewPoint:p];
    HPS::Point world(0, 0, 0);
    // Must convert along the full Model->View->Layout->Canvas KeyPath so the View's camera is applied.
    HPS::KeyPath kp = [self modelKeyPath];
    if (kp.ConvertCoordinate(HPS::Coordinate::Space::Window, win, HPS::Coordinate::Space::World, world)) {
        return world;
    }
    // Fallback: direct orthographic projection from the View camera.
    HPS::CameraKit cam;
    hpsView.GetSegmentKey().ShowCamera(cam);
    HPS::Point tgt(0, 0, 0);
    float fw = 22.0f, fh = 22.0f;
    cam.ShowTarget(tgt);
    cam.ShowField(fw, fh);
    NSSize sz = self.bounds.size;
    float aspect = (sz.height > 0) ? static_cast<float>(sz.width / sz.height) : 1.0f;
    float halfW = fw * 0.5f, halfH = fh * 0.5f;
    if (fw / fh < aspect) halfW = halfH * aspect;
    else halfH = halfW / aspect;
    return HPS::Point(tgt.x + win.x * halfW, tgt.y + win.y * halfH, 0.0f);
}

- (HPS::Point)worldPointForEvent:(NSEvent*)e {
    return [self worldPointForViewPoint:[self convertPoint:e.locationInWindow fromView:nil]];
}

- (void)worldPerPointX:(float*)outX y:(float*)outY {
    HPS::KeyPath kp = [self modelKeyPath];
    HPS::Point a, b, c, d;
    NSSize sz = self.bounds.size;
    if (sz.width > 0 && sz.height > 0 &&
        kp.ConvertCoordinate(HPS::Coordinate::Space::Window, HPS::Point(-1, 0, 0), HPS::Coordinate::Space::World, a) &&
        kp.ConvertCoordinate(HPS::Coordinate::Space::Window, HPS::Point( 1, 0, 0), HPS::Coordinate::Space::World, b) &&
        kp.ConvertCoordinate(HPS::Coordinate::Space::Window, HPS::Point(0, -1, 0), HPS::Coordinate::Space::World, c) &&
        kp.ConvertCoordinate(HPS::Coordinate::Space::Window, HPS::Point(0,  1, 0), HPS::Coordinate::Space::World, d)) {
        *outX = std::max(1e-6f, std::fabs(b.x - a.x) / static_cast<float>(sz.width));
        *outY = std::max(1e-6f, std::fabs(d.y - c.y) / static_cast<float>(sz.height));
        return;
    }
    *outX = *outY = 0.02f;
}

// ---- Camera -------------------------------------------------------------

- (void)panByDX:(float)dx dy:(float)dy {
    HPS::CameraKit cam;
    hpsView.GetSegmentKey().ShowCamera(cam);
    HPS::Point pos, tgt;
    cam.ShowPosition(pos);
    cam.ShowTarget(tgt);
    cam.SetPosition(HPS::Point(pos.x - dx, pos.y - dy, pos.z));
    cam.SetTarget(HPS::Point(tgt.x - dx, tgt.y - dy, tgt.z));
    hpsView.GetSegmentKey().SetCamera(cam);
    canvas.Update();
}

- (void)zoomBy:(float)factor around:(HPS::Point)w {
    HPS::SegmentKey vs = hpsView.GetSegmentKey();
    HPS::CameraKit cam;
    vs.ShowCamera(cam);
    float fw, fh;
    cam.ShowField(fw, fh);
    float newW = fw * factor;
    if (newW < 2.0f || newW > 400.0f) return;
    HPS::Point pos, tgt;
    cam.ShowPosition(pos);
    cam.ShowTarget(tgt);
    // Keep the world point under the cursor fixed.
    float k = 1.0f - factor;
    float ox = (w.x - tgt.x) * k, oy = (w.y - tgt.y) * k;
    cam.SetField(fw * factor, fh * factor);
    cam.SetPosition(HPS::Point(pos.x + ox, pos.y + oy, pos.z));
    cam.SetTarget(HPS::Point(tgt.x + ox, tgt.y + oy, tgt.z));
    vs.SetCamera(cam);
    canvas.Update();
}

- (void)zoomToFit {
    HPS::SegmentKey vs = hpsView.GetSegmentKey();
    HPS::CameraKit cam;
    vs.ShowCamera(cam);
    if (diagram.Nodes().empty()) {
        cam.SetTarget(HPS::Point(0, 0, 0));
        cam.SetPosition(HPS::Point(0, 0, 20));
        cam.SetField(22, 22);
        vs.SetCamera(cam);
        canvas.Update();
        return;
    }
    float minx = 1e9f, miny = 1e9f, maxx = -1e9f, maxy = -1e9f;
    for (auto const& n : diagram.Nodes()) {
        minx = std::min(minx, n.x - n.w / 2); maxx = std::max(maxx, n.x + n.w / 2);
        miny = std::min(miny, n.y - n.h / 2); maxy = std::max(maxy, n.y + n.h / 2);
    }
    float cx = (minx + maxx) / 2, cy = (miny + maxy) / 2;
    float w = (maxx - minx) + 3.0f, h = (maxy - miny) + 3.0f;
    NSSize sz = self.bounds.size;
    float aspect = sz.height > 0 ? static_cast<float>(sz.width / sz.height) : 1.0f;
    if (w / h < aspect) w = h * aspect; else h = w / aspect;
    cam.SetTarget(HPS::Point(cx, cy, 0));
    cam.SetPosition(HPS::Point(cx, cy, 20));
    cam.SetField(w, h);
    vs.SetCamera(cam);
    canvas.Update();
}

// ---- Editing actions ----------------------------------------------------

- (void)clearDiagram {
    diagram.Clear();
    selectedNode = selectedEdge = connectFrom = -1;
    typingIntoSelected = false;
    [self redraw];
}

- (void)loadExample {
    diagram.LoadStarterExample();
    selectedNode = selectedEdge = connectFrom = -1;
    typingIntoSelected = false;
    [self redraw];
    [self zoomToFit];
}

- (void)deleteSelection {
    if (selectedNode >= 0) diagram.RemoveNode(selectedNode);
    else if (selectedEdge >= 0) diagram.RemoveEdge(selectedEdge);
    selectedNode = selectedEdge = -1;
    typingIntoSelected = false;
    [self redraw];
}

- (void)renameSelected {
    Node* n = diagram.FindNode(selectedNode);
    if (!n) { NSBeep(); return; }
    NSAlert* alert = [[NSAlert alloc] init];
    alert.messageText = @"Rename node";
    [alert addButtonWithTitle:@"OK"];
    [alert addButtonWithTitle:@"Cancel"];
    NSTextField* field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 260, 24)];
    field.stringValue = [NSString stringWithUTF8String:n->label.c_str()];
    alert.accessoryView = field;
    [alert.window setInitialFirstResponder:field];
    if ([alert runModal] == NSAlertFirstButtonReturn) {
        std::string s = field.stringValue.UTF8String ? field.stringValue.UTF8String : "";
        if (!s.empty()) { n->label = s; [self fitNodeToExactText:selectedNode includeCursor:NO]; }
    }
    [self.window makeFirstResponder:self];
    [self redraw];
}

- (void)startPlacing:(NodeKind)k {
    tool = Tool::Place;
    placeKind = k;
    connectFrom = -1;
    [self updateTitle];
}
- (void)placeService:(id)s { [self startPlacing:NodeKind::Service]; }
- (void)placeStorage:(id)s { [self startPlacing:NodeKind::Storage]; }
- (void)placeEvent:(id)s { [self startPlacing:NodeKind::Event]; }
- (void)placeClient:(id)s { [self startPlacing:NodeKind::Client]; }
- (void)connectMode:(id)s { tool = Tool::Connect; connectFrom = -1; [self updateTitle]; }
- (void)selectMode:(id)s { tool = Tool::Select; connectFrom = -1; [self redraw]; }
- (void)renameAction:(id)s { [self renameSelected]; }
- (void)deleteAction:(id)s { [self deleteSelection]; }
- (void)fitAction:(id)s { [self zoomToFit]; }
- (void)clearAction:(id)s { [self clearDiagram]; }
- (void)exampleAction:(id)s { [self loadExample]; }
- (void)newBoxAtCursor:(id)sender {
    if (selectedNode >= 0) {
        if (diagram.SetNodeKind(selectedNode, NodeKind::Service)) {
            [self fitNodeToExactText:selectedNode includeCursor:typingIntoSelected];
            [self redraw];
        }
        return;
    }
    NSPoint p = [self convertPoint:[self.window mouseLocationOutsideOfEventStream] fromView:nil];
    HPS::Point w = NSPointInRect(p, self.bounds) ? [self worldPointForViewPoint:p] : [self cameraTarget];
    selectedNode = diagram.AddNode(NodeKind::Service, w.x, w.y, "_");
    typingIntoSelected = false;
    selectedEdge = -1;
    [self redraw];
}

- (void)convertSelectedToCylinder:(id)sender {
    if (selectedNode >= 0) {
        if (diagram.SetNodeKind(selectedNode, NodeKind::Storage)) {
            [self fitNodeToExactText:selectedNode includeCursor:typingIntoSelected];
            [self redraw];
        }
        return;
    }
    NSPoint p = [self convertPoint:[self.window mouseLocationOutsideOfEventStream] fromView:nil];
    HPS::Point w = NSPointInRect(p, self.bounds) ? [self worldPointForViewPoint:p] : [self cameraTarget];
    selectedNode = diagram.AddNode(NodeKind::Storage, w.x, w.y, "_");
    typingIntoSelected = false;
    selectedEdge = -1;
    [self redraw];
}

- (void)convertSelectedToPill:(id)sender {
    if (selectedNode >= 0) {
        if (diagram.SetNodeKind(selectedNode, NodeKind::Event)) {
            [self fitNodeToExactText:selectedNode includeCursor:typingIntoSelected];
            [self redraw];
        }
        return;
    }
    NSPoint p = [self convertPoint:[self.window mouseLocationOutsideOfEventStream] fromView:nil];
    HPS::Point w = NSPointInRect(p, self.bounds) ? [self worldPointForViewPoint:p] : [self cameraTarget];
    selectedNode = diagram.AddNode(NodeKind::Event, w.x, w.y, "_");
    typingIntoSelected = false;
    selectedEdge = -1;
    [self redraw];
}

// ---- Mouse --------------------------------------------------------------

- (void)mouseDown:(NSEvent*)e {
    [self.window makeFirstResponder:self];
    HPS::Point w = [self worldPointForEvent:e];
    cursorX = w.x; cursorY = w.y;

    if (spaceDown) {
        panning = true;
        lastViewPoint = [self convertPoint:e.locationInWindow fromView:nil];
        return;
    }

    int hit = diagram.HitNode(w.x, w.y);

    if (tool == Tool::Place) {
        selectedNode = diagram.AddNode(placeKind, w.x, w.y);
        typingIntoSelected = false;
        selectedEdge = -1;
        tool = Tool::Select;
        [self redraw];
        return;
    }

    if (tool == Tool::Connect) {
        if (connectFrom < 0) {
            if (hit >= 0) { connectFrom = hit; connectDragging = true; }
        } else {
            if (hit >= 0 && hit != connectFrom) {
                diagram.AddEdge(connectFrom, hit);
                tool = Tool::Select;
            }
            connectFrom = -1;
            connectDragging = false;
        }
        selectedNode = hit;
        selectedEdge = -1;
        [self redraw];
        return;
    }

    // Select tool
    if (e.clickCount == 2 && hit >= 0) {
        selectedNode = hit; selectedEdge = -1;
        [self renameSelected];
        return;
    }
    if (hit >= 0) {
        if (selectedNode != hit) typingIntoSelected = false;
        selectedNode = hit;
        selectedEdge = -1;
        if (Node* n = diagram.FindNode(hit)) {
            dragOffsetX = n->x - w.x;
            dragOffsetY = n->y - w.y;
            draggingNode = true;
        }
    } else {
        float wxPerPt = 0.0f, wyPerPt = 0.0f;
        [self worldPerPointX:&wxPerPt y:&wyPerPt];
        int edge = diagram.HitEdge(w.x, w.y, 8.0f * std::max(wxPerPt, wyPerPt));
        selectedEdge = edge;
        selectedNode = -1;
        typingIntoSelected = false;
        if (edge < 0) {
            panning = true;
            lastViewPoint = [self convertPoint:e.locationInWindow fromView:nil];
        }
    }
    [self redraw];
}

- (void)mouseDragged:(NSEvent*)e {
    HPS::Point w = [self worldPointForEvent:e];
    cursorX = w.x; cursorY = w.y;
    if (panning) {
        NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
        HPS::Point wPrev = [self worldPointForViewPoint:lastViewPoint];
        HPS::Point wNow = [self worldPointForViewPoint:p];
        [self panByDX:(wNow.x - wPrev.x) dy:(wNow.y - wPrev.y)];
        lastViewPoint = p;
        return;
    }
    if (draggingNode) {
        if (Node* n = diagram.FindNode(selectedNode)) {
            n->x = w.x + dragOffsetX;
            n->y = w.y + dragOffsetY;
        }
        [self redraw];
        return;
    }
    if (tool == Tool::Connect && connectFrom >= 0) { [self redraw]; return; }
}

- (void)mouseUp:(NSEvent*)e {
    HPS::Point w = [self worldPointForEvent:e];
    if (tool == Tool::Connect && connectDragging && connectFrom >= 0) {
        int hit = diagram.HitNode(w.x, w.y);
        if (hit >= 0 && hit != connectFrom) {
            diagram.AddEdge(connectFrom, hit);
            connectFrom = -1;
            tool = Tool::Select;
        }
        // Otherwise keep connectFrom set so the user can click the target.
    }
    connectDragging = false;
    draggingNode = false;
    panning = false;
    [self redraw];
}

- (void)mouseMoved:(NSEvent*)e {
    if (tool == Tool::Connect && connectFrom >= 0) {
        HPS::Point w = [self worldPointForEvent:e];
        cursorX = w.x; cursorY = w.y;
        [self redraw];
    }
}

- (void)rightMouseDown:(NSEvent*)e {
    panning = true;
    lastViewPoint = [self convertPoint:e.locationInWindow fromView:nil];
}
- (void)rightMouseDragged:(NSEvent*)e { if (panning) [self mouseDragged:e]; }
- (void)rightMouseUp:(NSEvent*)e { panning = false; }
- (void)otherMouseDown:(NSEvent*)e { [self rightMouseDown:e]; }
- (void)otherMouseDragged:(NSEvent*)e { if (panning) [self mouseDragged:e]; }
- (void)otherMouseUp:(NSEvent*)e { panning = false; }

- (void)scrollWheel:(NSEvent*)e {
    float dy = static_cast<float>(e.scrollingDeltaY);
    if (e.hasPreciseScrollingDeltas) dy *= 0.1f;
    if (std::fabs(dy) < 1e-4f) return;
    float factor = std::pow(0.9f, dy);
    [self zoomBy:factor around:[self worldPointForEvent:e]];
}

- (void)magnifyWithEvent:(NSEvent*)e {
    float factor = 1.0f / (1.0f + static_cast<float>(e.magnification));
    [self zoomBy:factor around:[self worldPointForEvent:e]];
}

// ---- Keyboard -----------------------------------------------------------

- (BOOL)spawnBoxInDirectionDX:(float)dx dy:(float)dy {
    if (selectedNode < 0) return NO;
    Node const* src = diagram.FindNode(selectedNode);
    if (!src) return NO;
    float gap = 1.8f;
    float nx = src->x + dx * (src->w + gap);
    float ny = src->y + dy * (src->h + gap);
    int srcId = src->id;
    int newId = diagram.AddNode(NodeKind::Service, nx, ny, "_");
    diagram.AddEdge(srcId, newId);
    diagram.ResolveOverlaps(srcId, dx, dy);
    selectedNode = newId;
    selectedEdge = -1;
    typingIntoSelected = false;
    tool = Tool::Select;
    [self redraw];
    [self updateTitle];
    return YES;
}

- (BOOL)handleCommandArrow:(NSEvent*)e {
    NSEventModifierFlags cmdOnly = e.modifierFlags &
        (NSEventModifierFlagCommand | NSEventModifierFlagControl |
         NSEventModifierFlagOption | NSEventModifierFlagShift);
    if (cmdOnly != NSEventModifierFlagCommand) return NO;
    switch (e.keyCode) {
        case 123: return [self spawnBoxInDirectionDX:-1.0f dy: 0.0f];  // Left
        case 124: return [self spawnBoxInDirectionDX: 1.0f dy: 0.0f];  // Right
        case 125: return [self spawnBoxInDirectionDX: 0.0f dy:-1.0f];  // Down
        case 126: return [self spawnBoxInDirectionDX: 0.0f dy: 1.0f];  // Up
        default: return NO;
    }
}

- (BOOL)performKeyEquivalent:(NSEvent*)e {
    if ([self handleCommandArrow:e]) return YES;
    return [super performKeyEquivalent:e];
}

- (void)keyDown:(NSEvent*)e {
    if ([self handleCommandArrow:e]) return;
    NSEventModifierFlags mods = e.modifierFlags &
        (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption);
    if (mods != 0) {
        [super keyDown:e];
        return;
    }

    NSString* typed = e.characters;
    NSString* chars = e.charactersIgnoringModifiers;
    if (chars.length == 0) return;
    unichar c = [chars characterAtIndex:0];
    unsigned short key = e.keyCode;

    if (selectedNode >= 0) {
        if (Node* n = diagram.FindNode(selectedNode)) {
            if (key == 53) {  // Esc unselects
                if (typingIntoSelected) [self fitNodeToExactText:selectedNode includeCursor:NO];
                selectedNode = selectedEdge = connectFrom = -1;
                typingIntoSelected = false;
                tool = Tool::Select;
                [self redraw];
                return;
            }
            if ((key == 36 || key == 76) && typingIntoSelected) {  // Return finishes inline typing
                typingIntoSelected = false;
                [self fitNodeToExactText:selectedNode includeCursor:NO];
                [self redraw];
                return;
            }
            if (key == 51 && typingIntoSelected) {  // Backspace deletes last char while typing
                if (!n->label.empty()) n->label.pop_back();
                [self fitNodeToExactText:selectedNode includeCursor:YES];
                [self redraw];
                return;
            }
            if (typed.length > 0) {
                unichar tc = [typed characterAtIndex:0];
                bool isPrintable = (tc > 0x20 && tc < 0x7F) || (tc == ' ' && typingIntoSelected);
                if (isPrintable) {
                    if (!typingIntoSelected) {
                        n->label.clear();
                        typingIntoSelected = true;
                    }
                    char const* utf8 = typed.UTF8String;
                    if (utf8) n->label.append(utf8);
                    [self fitNodeToExactText:selectedNode includeCursor:YES];
                    [self redraw];
                    return;
                }
            }
        }
    }

    if (key == 49) { spaceDown = true; return; }             // Space (hold to pan)
    if (key == 51 || key == 117) { [self deleteSelection]; return; }  // Delete / Fwd Delete

    switch (c) {
        case '1': [self startPlacing:NodeKind::Service]; break;
        case '2': [self startPlacing:NodeKind::Storage]; break;
        case '3': [self startPlacing:NodeKind::Event]; break;
        case '4': [self startPlacing:NodeKind::Client]; break;
        case 'c': case 'C': [self connectMode:nil]; break;
        case 'v': case 'V': [self selectMode:nil]; break;
        case 'r': case 'R': case '\r': [self renameSelected]; break;
        case 'f': case 'F': [self zoomToFit]; break;
        case 'x': case 'X': [self clearDiagram]; break;
        case 'e': case 'E': [self loadExample]; break;
        case 27:  // Esc
            selectedNode = selectedEdge = connectFrom = -1;
            typingIntoSelected = false;
            tool = Tool::Select;
            [self redraw];
            break;
        case '+': case '=': [self zoomBy:0.85f around:[self cameraTarget]]; break;
        case '-': case '_': [self zoomBy:1.18f around:[self cameraTarget]]; break;
        default: break;
    }
}

- (HPS::Point)cameraTarget {
    HPS::CameraKit cam;
    hpsView.GetSegmentKey().ShowCamera(cam);
    HPS::Point t;
    cam.ShowTarget(t);
    return t;
}

- (void)keyUp:(NSEvent*)e {
    if (e.keyCode == 49) spaceDown = false;
}

@end
