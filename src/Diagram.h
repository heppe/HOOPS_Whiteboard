#pragma once
// Diagram model for the system-design whiteboard, plus its HOOPS Visualize rendering.
#include <string>
#include <vector>

namespace HPS { class SegmentKey; }

enum class NodeKind { Service, Storage, Event, Client };

struct Node {
    int id;
    NodeKind kind;
    std::string label;
    float x, y;   // center, world units
    float w, h;   // size
};

struct Edge {
    int id;
    int from, to; // node ids
};

class Diagram {
  public:
    int AddNode(NodeKind kind, float x, float y, std::string const& label = "");
    bool AddEdge(int from, int to);
    void RemoveNode(int id);
    bool SetNodeKind(int id, NodeKind kind);
    void FitNodeToLabel(int id);
    void FitNodeToTextExtent(int id, float textWorldW, float textWorldH);
    void ResolveOverlaps(int anchorId, float dirX, float dirY);
    void RemoveEdge(int id);
    void Clear();
    void LoadStarterExample();

    Node* FindNode(int id);
    Node const* FindNode(int id) const;
    // Topmost node containing the point, or -1.
    int HitNode(float x, float y) const;
    // Edge whose line passes within tolerance of the point, or -1.
    int HitEdge(float x, float y, float tolerance) const;

    std::vector<Node> const& Nodes() const { return nodes_; }
    std::vector<Edge> const& Edges() const { return edges_; }

    // Rebuilds all geometry under 'root' (which is flushed first).
    void Render(HPS::SegmentKey& root, int selectedNode, int selectedEdge,
                int pendingFrom, float cursorX, float cursorY, bool showPending,
                bool typingCursor = false, float cursorLabelW = 0.0f, float cursorGlyphW = 0.0f) const;

  private:
    std::vector<Node> nodes_;
    std::vector<Edge> edges_;
    int nextNodeId_ = 1;
    int nextEdgeId_ = 1;
    int counters_[4] = {0, 0, 0, 0};
};
