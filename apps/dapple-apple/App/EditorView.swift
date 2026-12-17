import SwiftUI
import UIKit

enum EditorFocus: Hashable {
    case brush, move, erase, swatch, hide, show, size, palette, center, preview(Brush)
}
typealias EditorFocusBinding = AccessibilityFocusState<EditorFocus?>.Binding

struct EditorView: View {
    let studio: Studio
    @Environment(\.colorScheme) private var scheme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var focus: EditorFocus?
    @State private var tipVisible = true

    private var motion: Animation? { reduceMotion ? nil : .easeOut(duration: 0.16) }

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
                        paper: studio.artwork.paper, tilt: studio.kit.fixed ? 0 : PaperPose.tilt))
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
            .transaction { $0.animation = nil }

            if studio.tools.tray != nil {
                // Consume the whole dismissal tap. It never reaches UIKit.
                Button(action: studio.dismissTray) {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close tool options")
                .accessibilityHidden(true)
                .transition(.identity)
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
        .animation(motion, value: studio.tools.tray)
        .animation(motion, value: studio.tools.hidden)
        .animation(motion, value: studio.needsFit)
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
                if let tray = studio.tools.tray {
                    ToolTray(studio: studio, layout: layout, tray: tray, focus: $focus)
                        .placed(in: layout.tray)
                        .transition(
                            reduceMotion
                                ? .identity
                                : .opacity.combined(with: .scale(scale: 0.97, anchor: .bottomLeading)))
                } else {
                    quickTools(layout)
                        .placed(in: layout.quickTools)
                        .transition(.opacity)
                }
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
            Label("Back to Library", systemImage: "chevron.left")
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
                paperMode(locked: false)
                paperMode(locked: true)
            }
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
                .font(.system(size: 20, weight: .semibold))
                .frame(width: 48, height: 48).contentShape(Circle())
        }
        .controlSurface(Circle(), interactive: true)
        .accessibilityHint("Draw full screen at the current zoom. Tap with two fingers to show tools.")
        .accessibilityIdentifier("hide-tools")
        .accessibilityFocused($focus, equals: .hide)
        .placed(in: layout.hide)
    }

    private func paperMode(locked: Bool) -> some View {
        let active = studio.tools.locked == locked
        return Button {
            if !active { studio.toggleLock() }
        } label: {
            Image(systemName: locked ? "lock" : "doc")
                .font(.system(size: 20, weight: .medium))
                .rotationEffect(.degrees(locked ? 0 : -13))
                .frame(width: 49, height: 48)
                .background {
                    if active {
                        Capsule().fill(Color.primary.opacity(0.13))
                            .overlay(Capsule().stroke(Color.primary.opacity(0.64), lineWidth: 1.3))
                            .padding(4)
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
                QuickButton(studio: studio, tool: tool, focus: $focus)
                    .frame(width: cell)
            }
            Button(action: studio.showColors) {
                Circle()
                    .fill(Color(rgb: studio.kit.color))
                    .frame(width: 26, height: 26)
                    .padding(2)
                    .overlay(Circle().stroke(Color.primary, lineWidth: 1.4))
                    .frame(width: cell, height: layout.quickTools.height)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Color")
            .accessibilityIdentifier("color")
            .accessibilityValue(SwatchName.describe(studio.kit.color))
            .accessibilityFocused($focus, equals: .swatch)
        }
        .controlSurface(Capsule())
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
    @Environment(\.colorScheme) private var scheme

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
                    .font(.system(size: 24, weight: .medium))
                if chosen && tool != .erase {
                    Image(systemName: "chevron.up").font(.system(size: 10, weight: .bold))
                }
            }
            .foregroundStyle(chosen ? Color.desk(scheme) : Color.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if chosen {
                    Capsule().fill(Color.primary).padding(.horizontal, 2).padding(.vertical, 5)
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
