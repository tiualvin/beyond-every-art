import SwiftUI
import UIKit

enum EditorFocus: Hashable {
    case brush, move, erase, swatch, hide, show, size, palette, center, preview(Brush)
}
typealias EditorFocusBinding = AccessibilityFocusState<EditorFocus?>.Binding

struct EditorView: View {
    let studio: Studio
    let origin: String
    @Environment(\.colorScheme) private var scheme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var focus: EditorFocus?
    @State private var tipVisible = true
    @Namespace private var selection

    private var motion: Animation? { reduceMotion ? nil : GleamMotion.selection }

    var body: some View {
        // Read the safe insets before extending the drawing plane underneath
        // them. Both geometry readers describe the current window, even in
        // Split View. All transforms and touch coordinates use the inner one.
        GeometryReader { safe in
            let edges = safe.safeAreaInsets
            let insets = EditorLayout.Insets(
                top: edges.top, left: direction == .leftToRight ? edges.leading : edges.trailing,
                bottom: edges.bottom, right: direction == .leftToRight ? edges.trailing : edges.leading)
            GeometryReader { window in
                editor(
                    EditorLayout(
                        size: window.size, insets: insets, largeText: type >= .xxLarge,
                        paper: studio.artwork.paper))
            }
            .ignoresSafeArea(.container, edges: .all)
        }
    }

    private func editor(_ layout: EditorLayout) -> some View {
        ZStack(alignment: .topLeading) {
            DrawingCanvas(
                studio: studio, layout: layout, dark: scheme == .dark, reduceMotion: reduceMotion,
                tools: studio.tools, needsFit: studio.needsFit
            )
            .frame(width: layout.frame.width, height: layout.frame.height)
            .accessibilityHidden(studio.tools.tray != nil)
            .transaction {
                $0.animation = nil
                $0.disablesAnimations = true
            }

            if tipVisible, studio.kit.tips, !layout.side, !layout.largeText, !studio.needsFit,
                !studio.tools.hidden, studio.tools.tray == nil, !studio.hasSaveError
            {
                Text("Tap the selected brush or hold it for options.")
                    .font(.footnote.weight(.medium))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .controlSurface(RoundedRectangle(cornerRadius: 18))
                    .frame(maxWidth: min(388, max(0, layout.safeArea.width - 24)))
                    .position(x: layout.safeArea.midX, y: layout.quickTools.minY - 36)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            controls(layout)
                .controlGlassGroup()
                .animation(motion, value: studio.tools.hidden)
                .animation(motion, value: studio.needsFit)
        }
        .buttonStyle(PressFeedback())
        .foregroundStyle(.primary)
        .tint(.primary)
        .task {
            guard studio.kit.tips else { return }
            do { try await Task.sleep(for: .milliseconds(4500)) } catch { return }
            withAnimation(motion) { tipVisible = false }
        }
        .onChange(of: studio.tools) { _, _ in tipVisible = false }
        .onChange(of: studio.canUndo) { _, _ in tipVisible = false }
        .onChange(of: studio.needsFit) { _, changed in if changed { tipVisible = false } }
        .onChange(of: studio.tools.hidden) { _, hidden in focus = hidden ? .show : .hide }
        .onChange(of: studio.tools.tray) { old, next in
            guard !studio.tools.hidden else { return }
            switch next {
            case .brushes: focus = .preview(studio.kit.brush)
            case .adjust: focus = .size
            case .move: focus = .center
            case .color: focus = .palette
            case nil: focus = old == .color ? .swatch : (old == .move ? .move : .brush)
            }
        }
        .accessibilityAction(.escape) {
            if studio.tools.tray != nil {
                studio.dismissTray()
            } else if studio.tools.hidden {
                studio.showTools()
            } else {
                studio.close()
            }
        }
    }

    private func controls(_ layout: EditorLayout) -> some View {
        ZStack(alignment: .topLeading) {
            if studio.tools.hidden {
                Button(action: studio.showTools) {
                    Image(systemName: "paintbrush.fill")
                        .font(.system(size: 25, weight: .medium))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Circle())
                }
                .controlSurface(Circle(), interactive: true)
                .keyboardShortcut(.escape, modifiers: [])
                .accessibilityLabel("Show tools")
                .accessibilityHint("Return at the current zoom.")
                .accessibilityIdentifier("show-tools")
                .accessibilityFocused($focus, equals: .show)
                .placed(in: layout.showTools)
                .transition(.opacity)
            } else {
                header(layout)
                ToolTray(studio: studio, layout: layout, tray: studio.tools.tray, focus: $focus) {
                    quickTools(layout)
                }
                .transition(.opacity)
                // A zero-opacity label can still contribute a glass silhouette.
                // Remove the entire history surface when focusing on the page.
                history(layout)
                    .placed(in: layout.history)
                    .transition(.identity)
                    .transaction { $0.animation = nil }
            }
        }
    }

    @ViewBuilder
    private func header(_ layout: EditorLayout) -> some View {
        Button(action: studio.close) {
            Label("Back to \(origin)", systemImage: "chevron.left")
                .labelStyle(.iconOnly)
                .font(.system(size: 21, weight: .semibold))
                .frame(width: 48, height: 48).contentShape(Circle())
        }
        .controlSurface(Circle(), interactive: true)
        .accessibilityIdentifier("close-editor")
        .placed(in: layout.back)
        if studio.hasSaveError {
            SaveWarning(studio: studio)
                .placed(in: layout.modes)
        } else {
            HStack(spacing: 0) {
                paperMode(locked: false, width: layout.modes.width / 2)
                paperMode(locked: true, width: layout.modes.width / 2)
            }
            .animation(motion, value: studio.tools.locked)
            .controlSurface(Capsule())
            .placed(in: layout.modes)
        }
        let needsFit = studio.needsFit
        Button {
            studio.paper(needsFit ? .fit : .fill)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: needsFit ? "viewfinder" : "plus.magnifyingglass")
                    .font(.system(size: 20, weight: .medium))
                if layout.framing.width > 48 {
                    Text(needsFit ? "Fit" : "Fill").font(.subheadline.weight(.semibold))
                }
            }
            .frame(width: layout.framing.width, height: 48)
            .contentShape(Capsule())
        }
        .controlSurface(Capsule(), interactive: true)
        .accessibilityLabel(needsFit ? "Fit paper" : "Fill screen")
        .accessibilityHint(
            needsFit
                ? "Restore the whole page and keep tools visible."
                : "Fill the screen and hide tools. Tap the brush to restore them."
        )
        .accessibilityIdentifier(needsFit ? "fit" : "fill-screen")
        .placed(in: layout.framing)
        Button(action: studio.hideTools) {
            Label("Hide tools", systemImage: "arrow.up.left.and.arrow.down.right")
                .labelStyle(.iconOnly)
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(Color.primary.opacity(contrast == .increased ? 1 : 0.78))
                .frame(width: 48, height: 48).contentShape(Circle())
        }
        .controlSurface(Circle(), interactive: true)
        .accessibilityHint("Draw full screen at the current zoom. Tap with two fingers to show tools.")
        .accessibilityIdentifier("hide-tools")
        .accessibilityFocused($focus, equals: .hide)
        .placed(in: layout.hide)
    }

    private func paperMode(locked: Bool, width: CGFloat) -> some View {
        let active = studio.tools.locked == locked
        return Button {
            if !active { studio.toggleLock() }
        } label: {
            Image(systemName: locked ? "lock" : "doc")
                .symbolVariant(active ? .fill : .none)
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(Color.primary.opacity(active || contrast == .increased ? 1 : 0.72))
                .frame(width: width, height: 48)
                .background {
                    if active {
                        Capsule().fill(Color.primary.opacity(0.12))
                            .overlay {
                                if contrast == .increased {
                                    Capsule().strokeBorder(.primary, lineWidth: 1.5)
                                }
                            }
                            .matchedGeometryEffect(id: "paper", in: selection)
                            .padding(4)
                            .transition(.identity)
                    }
                }
                .contentShape(Rectangle())
        }
        .accessibilityLabel(locked ? "Lock paper position" : "Move paper freely")
        .accessibilityIdentifier(locked ? "paper-locked" : "paper-free")
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func quickTools(_ layout: EditorLayout) -> some View {
        let cell = layout.quickTools.width / 4
        return HStack(spacing: 0) {
            ForEach(Tool.allCases, id: \.self) { tool in
                QuickButton(studio: studio, tool: tool, focus: $focus, selection: selection)
                    .frame(width: cell)
            }
            Button(action: studio.showColors) {
                PigmentChip(color: studio.kit.color)
                    .frame(width: cell, height: layout.quickTools.height)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Color")
            .accessibilityIdentifier("color")
            .accessibilityValue(SwatchName.describe(studio.kit.color))
            .accessibilityFocused($focus, equals: .swatch)
        }
        .animation(motion, value: studio.tools.selected)
    }

    private func history(_ layout: EditorLayout) -> some View {
        HStack(spacing: 0) {
            Button(action: studio.undo) {
                historyImage("arrow.uturn.backward", layout)
            }
            .keyboardShortcut("z", modifiers: .command)
            .accessibilityLabel("Undo")
            .accessibilityIdentifier("undo")
            .disabled(!studio.canUndo)
            Button(action: studio.redo) {
                historyImage("arrow.uturn.forward", layout)
            }
            .keyboardShortcut("z", modifiers: [.command, .shift])
            .accessibilityLabel("Redo")
            .accessibilityIdentifier("redo")
            .disabled(!studio.canRedo)
        }
        .controlSurface(Capsule())
    }

    private func historyImage(_ name: String, _ layout: EditorLayout) -> some View {
        Image(systemName: name)
            .font(.system(size: 23, weight: .medium))
            .frame(width: layout.history.width / 2, height: layout.history.height)
            .contentShape(Rectangle())
    }
}

private struct QuickButton: View {
    let studio: Studio
    let tool: Tool
    let focus: EditorFocusBinding
    let selection: Namespace.ID
    @Environment(\.colorScheme) private var scheme

    @Environment(\.colorSchemeContrast) private var contrast
    private var chosen: Bool { studio.tools.selected == tool }
    private var icon: String {
        switch tool {
        case .brush: return "paintbrush"
        case .move: return "hand.raised"
        case .erase: return "eraser"
        }
    }

    private var button: some View {
        Button {
            studio.select(tool)
        } label: {
            HStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 24, weight: chosen ? .medium : .regular))
                if chosen && tool != .erase {
                    Image(systemName: "chevron.up").font(.system(size: 10, weight: .bold))
                }
            }
            .foregroundStyle(chosen ? Color.desk(scheme) : Color.primary.opacity(contrast == .increased ? 1 : 0.8))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if chosen {
                    Capsule().fill(Color.primary)
                        .matchedGeometryEffect(id: "tool", in: selection)
                        .padding(.horizontal, 2).padding(.vertical, 5)
                        .transition(.identity)
                }
            }
            .contentShape(Rectangle())
        }
        .disabled(tool == .move && studio.tools.locked)
        .accessibilityLabel(tool.rawValue)
        .accessibilityValue(tool == .brush ? studio.kit.brush.rawValue : "")
        .accessibilityIdentifier("tool-" + tool.rawValue.lowercased())
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityFocused(focus, equals: tool == .brush ? .brush : (tool == .move ? .move : .erase))
    }

    var body: some View {
        if tool == .erase {
            button
        } else {
            button
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.38, maximumDistance: 12)
                        .onEnded { _ in studio.select(tool, via: .hold) }
                )
                .accessibilityHint(chosen ? "Tap for options." : "Tap to select or hold for options.")
                .accessibilityAction(named: Text(tool == .brush ? "Show brush options" : "Show move options")) {
                    studio.select(tool, via: .options)
                }
        }
    }
}
