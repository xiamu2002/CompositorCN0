import SwiftUI

struct PenControls: View {
    @Bindable var session: EditorSession

    var body: some View {
        HStack(spacing: 12) {
            Text("Pen").font(ToolHeaderStyle.titleFont)
            Text("Click to add · drag anchors or handles to edit").font(.caption).foregroundStyle(.secondary)
            Button("Close Path") {
                session.penPath.close()
                session.penHandleDragIndex = nil
            }
            .disabled(!session.penPath.canClose)
            Button("Make Selection") { session.finishPenPathAsSelection() }
                .disabled(!session.penPath.isClosed || !session.canEditSelection)
            Button("Clear") { session.clearPenPath() }
                .disabled(session.penPath.isEmpty)
            Spacer()
        }
        .padding(.horizontal, 18)
        .toolHeaderBar()
    }
}
