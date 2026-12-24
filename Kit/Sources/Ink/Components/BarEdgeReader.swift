import SwiftUI

/// Tells `content` which side the system keeps its vertical bar on, as iPhone Duo does closed and opened sideways, or
/// nil where bars run across the top and bottom.
public struct BarEdgeReader<Content: View>: View {
    private let content: (HorizontalEdge?) -> Content

    public init(@ViewBuilder content: @escaping (HorizontalEdge?) -> Content) { self.content = content }

    public var body: some View {
        if #available(iOS 27.1, macOS 27.1, *) {
            VerticalEdge(content: content)
        } else {
            content(nil)
        }
    }
}

@available(iOS 27.1, macOS 27.1, *)
private struct VerticalEdge<Content: View>: View {
    let content: (HorizontalEdge?) -> Content
    @Environment(\.toolbarVerticalEdge) private var edge

    var body: some View { content(edge) }
}
