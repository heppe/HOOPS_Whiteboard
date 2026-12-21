// Diagram model + HOOPS Visualize drawing of system-design nodes and connectors.
#include "Diagram.h"

#include "hps.h"

#include <algorithm>
#include <cmath>

namespace {

constexpr float kPi = 3.14159265f;

struct Style {
    HPS::RGBColor fill;
    HPS::RGBColor border;
};

Style StyleFor(NodeKind k) {
    switch (k) {
        case NodeKind::Service: return {{0.80f, 0.90f, 0.99f}, {0.20f, 0.44f, 0.78f}};
        case NodeKind::Storage: return {{0.86f, 0.96f, 0.90f}, {0.18f, 0.55f, 0.35f}};
        case NodeKind::Event:   return {{1.00f, 0.94f, 0.82f}, {0.85f, 0.52f, 0.12f}};
        case NodeKind::Client:  return {{0.93f, 0.93f, 0.95f}, {0.40f, 0.40f, 0.46f}};
    }
    return {{1, 1, 1}, {0, 0, 0}};
}

char const* DefaultName(NodeKind k) {
    switch (k) {
        case NodeKind::Service: return "Service";
        case NodeKind::Storage: return "Storage";
        case NodeKind::Event:   return "Event Queue";
        case NodeKind::Client:  return "Client";
    }
    return "Node";
}

void SizeFor(NodeKind k, float& w, float& h) {
    switch (k) {
        case NodeKind::Service: w = 3.2f; h = 1.5f; break;
        case NodeKind::Storage: w = 2.2f; h = 1.9f; break;
        case NodeKind::Event:   w = 3.2f; h = 1.1f; break;
        case NodeKind::Client:  w = 2.2f; h = 1.1f; break;
    }
}

float EstimateCharWidth(unsigned char ch) {
    // Proportional advance widths measured directly from SF Pro (SFNS.ttf) for ASCII 32..126.
    static constexpr float kSfProAdvance[95] = {
        0.139f, 0.181f, 0.273f, 0.409f, 0.409f, 0.547f, 0.453f, 0.172f, 0.218f, 0.218f, 0.271f, 0.409f,
        0.146f, 0.290f, 0.146f, 0.189f, 0.411f, 0.300f, 0.383f, 0.401f, 0.409f, 0.396f, 0.418f, 0.370f,
        0.406f, 0.418f, 0.146f, 0.146f, 0.409f, 0.409f, 0.409f, 0.331f, 0.592f, 0.430f, 0.409f, 0.465f,
        0.460f, 0.374f, 0.357f, 0.479f, 0.474f, 0.152f, 0.335f, 0.407f, 0.355f, 0.563f, 0.474f, 0.495f,
        0.391f, 0.495f, 0.406f, 0.402f, 0.394f, 0.472f, 0.427f, 0.626f, 0.430f, 0.415f, 0.418f, 0.218f,
        0.189f, 0.218f, 0.409f, 0.357f, 0.339f, 0.340f, 0.375f, 0.339f, 0.375f, 0.347f, 0.206f, 0.372f,
        0.365f, 0.140f, 0.139f, 0.329f, 0.138f, 0.544f, 0.357f, 0.359f, 0.372f, 0.372f, 0.209f, 0.315f,
        0.204f, 0.357f, 0.327f, 0.484f, 0.317f, 0.329f, 0.317f, 0.218f, 0.146f, 0.218f, 0.409f,
    };
    if (ch >= 32 && ch <= 126) return kSfProAdvance[ch - 32];
    return 0.36f;
}

void FitNodeSize(Node& n) {
    float minW = 0.0f, minH = 0.0f;
    SizeFor(n.kind, minW, minH);

    float maxLineW = 0.0f;
    float curW = 0.0f;
    int lines = 1;
    for (unsigned char ch : n.label) {
        if (ch == '\n') {
            if (curW > maxLineW) maxLineW = curW;
            curW = 0.0f;
            ++lines;
        } else {
            curW += EstimateCharWidth(ch);
        }
    }
    if (curW > maxLineW) maxLineW = curW;

    float padX = (n.kind == NodeKind::Event) ? 0.90f : 0.55f;
    float lineH = 0.70f;
    float padY = (n.kind == NodeKind::Storage) ? 1.15f : 0.65f;

    n.w = std::max(minW, maxLineW + padX);
    n.h = std::max(minH, lines * lineH + padY);
}

using Points = std::vector<HPS::Point>;

void Arc(Points& pts, float cx, float cy, float r, float a0, float a1, float z, int steps = 8) {
    for (int i = 0; i <= steps; ++i) {
        float a = a0 + (a1 - a0) * static_cast<float>(i) / steps;
        pts.emplace_back(cx + r * std::cos(a), cy + r * std::sin(a), z);
    }
}

// Rounded rectangle outline (also used for pills when r == h/2).
Points RoundedRect(float cx, float cy, float w, float h, float r, float z) {
    float x0 = cx - w / 2, x1 = cx + w / 2, y0 = cy - h / 2, y1 = cy + h / 2;
    r = std::min(r, std::min(w, h) / 2);
    Points p;
    Arc(p, x1 - r, y1 - r, r, 0, kPi / 2, z);
    Arc(p, x0 + r, y1 - r, r, kPi / 2, kPi, z);
    Arc(p, x0 + r, y0 + r, r, kPi, 3 * kPi / 2, z);
    Arc(p, x1 - r, y0 + r, r, 3 * kPi / 2, 2 * kPi, z);
    return p;
}

// Point where the ray from the node center toward (tx, ty) leaves the node's box.
void BoundaryPoint(Node const& n, float tx, float ty, float& ox, float& oy) {
    float dx = tx - n.x, dy = ty - n.y;
    float hw = n.w / 2, hh = n.h / 2;
    if (std::fabs(dx) < 1e-6f && std::fabs(dy) < 1e-6f) { ox = n.x; oy = n.y; return; }
    float sx = std::fabs(dx) > 1e-6f ? hw / std::fabs(dx) : 1e9f;
    float sy = std::fabs(dy) > 1e-6f ? hh / std::fabs(dy) : 1e9f;
    float s = std::min(sx, sy);
    ox = n.x + dx * s;
    oy = n.y + dy * s;
}

void SetColors(HPS::SegmentKey seg, HPS::RGBColor const& fill, HPS::RGBColor const& border) {
    seg.GetMaterialMappingControl().SetFaceColor(fill).SetEdgeColor(border).SetLineColor(border);
}

void DrawPolygon(HPS::SegmentKey seg, Points const& pts) {
    seg.InsertPolygon(pts.size(), pts.data());
}

void DrawArrow(HPS::SegmentKey seg, float tipX, float tipY, float dirX, float dirY, float z) {
    float len = std::hypot(dirX, dirY);
    if (len < 1e-6f) return;
    dirX /= len; dirY /= len;
    float size = 0.28f, half = 0.12f;
    float bx = tipX - dirX * size, by = tipY - dirY * size;
    HPS::Point tri[3] = {
        HPS::Point(tipX, tipY, z),
        HPS::Point(bx - dirY * half, by + dirX * half, z),
        HPS::Point(bx + dirY * half, by - dirX * half, z),
    };
    seg.InsertPolygon(3, tri);
}

void DrawNode(HPS::SegmentKey parent, Node const& n, bool selected, bool showCursor, float cursorLabelW, float cursorGlyphW) {
    HPS::SegmentKey seg = parent.Subsegment();
    Style st = StyleFor(n.kind);
    HPS::RGBColor border = selected ? HPS::RGBColor(0.90f, 0.15f, 0.15f) : st.border;
    SetColors(seg, st.fill, border);
    seg.GetVisibilityControl().SetFaces(true).SetEdges(true).SetLines(true);
    seg.GetEdgeAttributeControl().SetWeight(selected ? 3.5f : 1.8f);
    seg.GetLineAttributeControl().SetWeight(selected ? 3.5f : 1.8f);

    float const zFill = 0.0f, zLine = 0.01f;
    float labelY = n.y;

    switch (n.kind) {
        case NodeKind::Service:
            DrawPolygon(seg, RoundedRect(n.x, n.y, n.w, n.h, 0.30f, zFill));
            break;
        case NodeKind::Client:
            DrawPolygon(seg, RoundedRect(n.x, n.y, n.w, n.h, 0.04f, zFill));
            break;
        case NodeKind::Event: {
            // Pill shape, plus two "message" ticks near the left end.
            DrawPolygon(seg, RoundedRect(n.x, n.y, n.w, n.h, n.h / 2, zFill));
            HPS::SegmentKey ticks = seg.Subsegment();
            ticks.GetMaterialMappingControl().SetLineColor(st.border);
            for (int i = 0; i < 2; ++i) {
                float x = n.x - n.w / 2 + 0.32f + i * 0.16f;
                ticks.InsertLine(HPS::Point(x, n.y - 0.25f, zLine), HPS::Point(x, n.y + 0.25f, zLine));
            }
            break;
        }
        case NodeKind::Storage: {
            // Database cylinder: body with rounded bottom, topped by an ellipse.
            float rx = n.w / 2, ry = 0.32f;
            float top = n.y + n.h / 2 - ry, bot = n.y - n.h / 2 + ry;
            Points body;
            body.emplace_back(n.x - rx, top, zFill);
            body.emplace_back(n.x - rx, bot, zFill);
            Arc(body, n.x, bot, rx, kPi, 2 * kPi, zFill, 16);
            for (size_t i = 2; i < body.size(); ++i)
                body[i].y = bot + (body[i].y - bot) * (ry / rx);
            body.emplace_back(n.x + rx, top, zFill);
            DrawPolygon(seg, body);
            HPS::SegmentKey cap = seg.Subsegment();
            SetColors(cap, st.fill, border);
            cap.GetEdgeAttributeControl().SetWeight(selected ? 3.5f : 1.8f);
            cap.InsertEllipse(HPS::Point(n.x, top, zLine), HPS::Point(n.x + rx, top, zLine),
                              HPS::Point(n.x, top + ry, zLine));
            labelY = n.y - 0.15f;
            break;
        }
    }

    float textCenterX = n.x + (n.kind == NodeKind::Event ? 0.2f : 0.0f);
    if (!n.label.empty()) {
        float lx = showCursor ? (textCenterX - 0.5f * cursorGlyphW) : textCenterX;
        HPS::TextKit text;
        text.SetPosition(HPS::Point(lx, labelY, 0.02f));
        text.SetText(n.label.c_str());
        text.SetAlignment(HPS::Text::Alignment::Center);
        text.SetFont("System Font");
        text.SetSize(30.0f, HPS::Text::SizeUnits::Pixels);
        HPS::SegmentKey label = seg.Subsegment();
        label.GetMaterialMappingControl().SetTextColor(HPS::RGBColor(0.12f, 0.12f, 0.15f));
        label.InsertText(text);
    }
    if (showCursor) {
        HPS::TextKit cur;
        cur.SetText("\xE2\x96\xA1");  // U+25A1 white square outline cursor (native in SF Pro)
        cur.SetFont("System Font");
        cur.SetSize(45.0f, HPS::Text::SizeUnits::Pixels);
        HPS::CharacterAttributeKit curAttr;
        curAttr.SetWidthScale(0.67f);
        cur.SetCharacterAttributes(curAttr, 0, 1);
        if (n.label.empty()) {
            cur.SetPosition(HPS::Point(textCenterX, labelY, 0.02f));
            cur.SetAlignment(HPS::Text::Alignment::Center);
        } else {
            float cx = textCenterX - 0.5f * cursorGlyphW + 0.5f * cursorLabelW;
            cur.SetPosition(HPS::Point(cx, labelY, 0.02f));
            cur.SetAlignment(HPS::Text::Alignment::CenterLeft);
        }
        HPS::SegmentKey curSeg = seg.Subsegment();
        curSeg.GetMaterialMappingControl().SetTextColor(HPS::RGBColor(0.08f, 0.45f, 0.16f));
        curSeg.InsertText(cur);
    }
}

}  // namespace

int Diagram::AddNode(NodeKind kind, float x, float y, std::string const& label) {
    Node n;
    n.id = nextNodeId_++;
    n.kind = kind;
    n.x = x;
    n.y = y;
    n.label = label;
    FitNodeSize(n);
    nodes_.push_back(n);
    return n.id;
}

bool Diagram::AddEdge(int from, int to) {
    if (from == to || !FindNode(from) || !FindNode(to)) return false;
    for (auto const& e : edges_)
        if (e.from == from && e.to == to) return false;
    edges_.push_back({nextEdgeId_++, from, to});
    return true;
}

void Diagram::RemoveNode(int id) {
    edges_.erase(std::remove_if(edges_.begin(), edges_.end(),
                                [&](Edge const& e) { return e.from == id || e.to == id; }),
                 edges_.end());
    nodes_.erase(std::remove_if(nodes_.begin(), nodes_.end(), [&](Node const& n) { return n.id == id; }),
                 nodes_.end());
}

bool Diagram::SetNodeKind(int id, NodeKind kind) {
    Node* n = FindNode(id);
    if (!n) return false;
    n->kind = kind;
    FitNodeSize(*n);
    return true;
}

void Diagram::FitNodeToLabel(int id) {
    if (Node* n = FindNode(id)) FitNodeSize(*n);
}

void Diagram::FitNodeToTextExtent(int id, float textWorldW, float textWorldH) {
    Node* n = FindNode(id);
    if (!n) return;
    float minW = 0.0f, minH = 0.0f;
    SizeFor(n->kind, minW, minH);
    float padX = (n->kind == NodeKind::Event) ? 0.90f : 0.55f;
    float padY = (n->kind == NodeKind::Storage) ? 1.15f : 0.65f;
    n->w = std::max(minW, textWorldW + padX);
    n->h = std::max(minH, textWorldH + padY);
}

void Diagram::ResolveOverlaps(int anchorId, float dirX, float dirY) {
    constexpr float pad = 0.7f;
    // Perpendicular unit vector for clean fan-out when spawning onto an occupied slot.
    float perpX = -dirY;
    float perpY = dirX;
    if (std::fabs(perpX) < 1e-4f && std::fabs(perpY) < 1e-4f) {
        perpX = 0.0f;
        perpY = 1.0f;
    }

    // Fan out exact center ties cleanly along the perpendicular axis.
    for (size_t i = 0; i < nodes_.size(); ++i) {
        for (size_t j = i + 1; j < nodes_.size(); ++j) {
            Node& a = nodes_[i];
            Node& b = nodes_[j];
            if (std::fabs(b.x - a.x) < 1e-3f && std::fabs(b.y - a.y) < 1e-3f) {
                float halfSep = (std::fabs(perpX) > 0.5f)
                    ? 0.5f * (0.5f * (a.w + b.w) + pad)
                    : 0.5f * (0.5f * (a.h + b.h) + pad);
                a.x -= perpX * halfSep;
                a.y -= perpY * halfSep;
                b.x += perpX * halfSep;
                b.y += perpY * halfSep;
            }
        }
    }

    for (int iter = 0; iter < 64; ++iter) {
        bool moved = false;
        for (size_t i = 0; i < nodes_.size(); ++i) {
            for (size_t j = i + 1; j < nodes_.size(); ++j) {
                Node& a = nodes_[i];
                Node& b = nodes_[j];
                float dx = b.x - a.x;
                float dy = b.y - a.y;
                float minX = 0.5f * (a.w + b.w) + pad;
                float minY = 0.5f * (a.h + b.h) + pad;
                float ox = minX - std::fabs(dx);
                float oy = minY - std::fabs(dy);
                if (ox <= 1e-4f || oy <= 1e-4f) continue;

                float pushX = 0.0f;
                float pushY = 0.0f;
                if (ox < oy) {
                    pushX = (dx >= 0.0f ? 1.0f : -1.0f) * ox;
                } else {
                    pushY = (dy >= 0.0f ? 1.0f : -1.0f) * oy;
                }

                bool aAnchored = (a.id == anchorId);
                bool bAnchored = (b.id == anchorId);
                if (aAnchored && !bAnchored) {
                    b.x += pushX;
                    b.y += pushY;
                } else if (bAnchored && !aAnchored) {
                    a.x -= pushX;
                    a.y -= pushY;
                } else {
                    a.x -= 0.5f * pushX;
                    a.y -= 0.5f * pushY;
                    b.x += 0.5f * pushX;
                    b.y += 0.5f * pushY;
                }
                moved = true;
            }
        }
        if (!moved) break;
    }
}

void Diagram::RemoveEdge(int id) {
    edges_.erase(std::remove_if(edges_.begin(), edges_.end(), [&](Edge const& e) { return e.id == id; }),
                 edges_.end());
}

void Diagram::Clear() {
    nodes_.clear();
    edges_.clear();
    nextNodeId_ = nextEdgeId_ = 1;
    for (auto& c : counters_) c = 0;
}

void Diagram::LoadStarterExample() {
    Clear();
    int client = AddNode(NodeKind::Client, 0.0f, 6.0f, "Web Client");
    int gateway = AddNode(NodeKind::Service, 0.0f, 3.0f, "API Gateway");
    int auth = AddNode(NodeKind::Service, -3.4f, 0.0f, "Auth Service");
    int app = AddNode(NodeKind::Service, 3.4f, 0.0f, "App Service");
    int db = AddNode(NodeKind::Storage, -3.4f, -3.2f, "User DB");
    int queue = AddNode(NodeKind::Event, 3.4f, -3.2f, "Event Queue");
    int worker = AddNode(NodeKind::Service, 3.4f, -6.2f, "Worker");
    AddEdge(client, gateway);
    AddEdge(gateway, auth);
    AddEdge(gateway, app);
    AddEdge(auth, db);
    AddEdge(app, queue);
    AddEdge(queue, worker);
}

Node* Diagram::FindNode(int id) {
    for (auto& n : nodes_)
        if (n.id == id) return &n;
    return nullptr;
}

Node const* Diagram::FindNode(int id) const {
    for (auto const& n : nodes_)
        if (n.id == id) return &n;
    return nullptr;
}

int Diagram::HitNode(float x, float y) const {
    for (auto it = nodes_.rbegin(); it != nodes_.rend(); ++it)
        if (std::fabs(x - it->x) <= it->w / 2 && std::fabs(y - it->y) <= it->h / 2) return it->id;
    return -1;
}

int Diagram::HitEdge(float x, float y, float tolerance) const {
    for (auto const& e : edges_) {
        Node const* a = FindNode(e.from);
        Node const* b = FindNode(e.to);
        if (!a || !b) continue;
        float x1, y1, x2, y2;
        BoundaryPoint(*a, b->x, b->y, x1, y1);
        BoundaryPoint(*b, a->x, a->y, x2, y2);
        float dx = x2 - x1, dy = y2 - y1;
        float len2 = dx * dx + dy * dy;
        float t = len2 > 0 ? ((x - x1) * dx + (y - y1) * dy) / len2 : 0;
        t = std::max(0.0f, std::min(1.0f, t));
        float d = std::hypot(x - (x1 + t * dx), y - (y1 + t * dy));
        if (d <= tolerance) return e.id;
    }
    return -1;
}

void Diagram::Render(HPS::SegmentKey& root, int selectedNode, int selectedEdge, int pendingFrom,
                     float cursorX, float cursorY, bool showPending, bool typingCursor,
                     float cursorLabelW, float cursorGlyphW) const {
    root.Flush();

    // Subtle grid.
    HPS::SegmentKey grid = root.Subsegment("grid");
    grid.GetMaterialMappingControl().SetLineColor(HPS::RGBColor(0.90f, 0.91f, 0.93f));
    grid.GetLineAttributeControl().SetWeight(1.0f);
    for (int i = -60; i <= 60; ++i) {
        float v = static_cast<float>(i);
        grid.InsertLine(HPS::Point(v, -60, -0.02f), HPS::Point(v, 60, -0.02f));
        grid.InsertLine(HPS::Point(-60, v, -0.02f), HPS::Point(60, v, -0.02f));
    }

    // Connectors (drawn under the nodes).
    HPS::SegmentKey edges = root.Subsegment("edges");
    edges.GetVisibilityControl().SetLines(true).SetFaces(true).SetEdges(false);
    for (auto const& e : edges_) {
        Node const* a = FindNode(e.from);
        Node const* b = FindNode(e.to);
        if (!a || !b) continue;
        float x1, y1, x2, y2;
        BoundaryPoint(*a, b->x, b->y, x1, y1);
        BoundaryPoint(*b, a->x, a->y, x2, y2);
        bool sel = e.id == selectedEdge;
        HPS::RGBColor c = sel ? HPS::RGBColor(0.90f, 0.15f, 0.15f) : HPS::RGBColor(0.30f, 0.32f, 0.38f);
        HPS::SegmentKey seg = edges.Subsegment();
        seg.GetMaterialMappingControl().SetLineColor(c).SetFaceColor(c);
        seg.GetLineAttributeControl().SetWeight(sel ? 3.5f : 2.0f);
        seg.InsertLine(HPS::Point(x1, y1, -0.01f), HPS::Point(x2, y2, -0.01f));
        DrawArrow(seg, x2, y2, x2 - x1, y2 - y1, -0.005f);
    }

    // Rubber-band connector while choosing a target.
    if (showPending) {
        if (Node const* a = FindNode(pendingFrom)) {
            float x1, y1;
            BoundaryPoint(*a, cursorX, cursorY, x1, y1);
            HPS::SegmentKey seg = edges.Subsegment();
            seg.GetMaterialMappingControl().SetLineColor(HPS::RGBColor(0.20f, 0.42f, 0.75f))
                .SetFaceColor(HPS::RGBColor(0.20f, 0.42f, 0.75f));
            seg.InsertLine(HPS::Point(x1, y1, -0.01f), HPS::Point(cursorX, cursorY, -0.01f));
        }
    }

    HPS::SegmentKey nodes = root.Subsegment("nodes");
    for (auto const& n : nodes_) DrawNode(nodes, n, n.id == selectedNode, typingCursor && n.id == selectedNode, cursorLabelW, cursorGlyphW);
}
