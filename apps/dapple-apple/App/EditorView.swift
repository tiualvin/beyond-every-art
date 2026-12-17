import SwiftUI
import UIKit

enum EditorFocus: Hashable {
    case brush, move, erase, swatch, hide, show, size, palette, center, preview(Brush)
}
typealias EditorFocusBinding = AccessibilityFocusState<EditorFocus?>.Binding

struct EditorView: View {
    let studio: Studio
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var focus: EditorFocus?

    private var motion: Animation? { reduceMotion ? nil : .easeOut(duration: 0.16) }

    var body: some View {
        GeometryReader { proxy in
            let layout = EditorLayout(size: proxy.size, largeText: type >= .xxLarge)
            ZStack(alignment: .topLeading) {
                DrawingCanvas(
                    studio: studio, layout: layout, dark: scheme == .dark, reduceMotion: reduceMotion,
                    tools: studio.tools, needsFit: studio.needsFit
                )
                .frame(width: proxy.size.width, height: proxy.size.height)
                .accessibilityHidden(studio.tools.tray != nil)
                .transaction { $0.animation = nil }

                if studio.tools.tray != nil {
                    // Consume the whole dismissal tap. It never reaches UIKit.
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture { studio.dismissTray() }
                        .accessibilityHidden(true)
                        .transition(.identity)
                }

                controls(layout)
                    .controlGlassGroup()
            }
            .buttonStyle(PressFeedback())
            .foregroundStyle(.primary)
            .tint(.primary)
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
                    .placed(in: layout.header)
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
            }
            // Keep the keyboard actions registered in focus mode.
            history(layout)
                .placed(in: layout.history)
                .opacity(studio.tools.hidden ? 0 : 1)
                .allowsHitTesting(!studio.tools.hidden)
                .accessibilityHidden(studio.tools.hidden)
                .transaction { $0.animation = nil }
        }
    }

    private func header(_ layout: EditorLayout) -> some View {
        HStack(spacing: 6) {
            Button(action: studio.close) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 21, weight: .semibold))
                    .frame(width: 48, height: 48).contentShape(Circle())
            }
            .controlSurface(Circle(), interactive: true)
            .accessibilityLabel("Back to Library")
            .accessibilityIdentifier("close-editor")
            Spacer(minLength: 0)
            if studio.hasSaveError {
                SaveWarning(studio: studio)
            } else {
                HStack(spacing: 0) {
                    paperMode(locked: false)
                    paperMode(locked: true)
                }
                .controlSurface(Capsule())
            }
            Spacer(minLength: 0)
            if studio.needsFit {
                Button {
                    studio.paper(.fit)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "viewfinder").font(.system(size: 21, weight: .medium))
                        if !layout.largeText { Text("Fit").font(.subheadline.weight(.semibold)) }
                    }
                    .frame(width: layout.largeText ? 48 : 70, height: 48).contentShape(Capsule())
                }
                .controlSurface(Capsule(), interactive: true)
                .accessibilityLabel("Fit paper")
                .accessibilityHint("Restore the whole page and keep tools visible.")
                .accessibilityIdentifier("fit")
                .transition(.opacity)
            } else {
                // Keep the lock control still when a pinch first reveals Fit.
                Color.clear.frame(width: layout.largeText ? 48 : 70, height: 48)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            Button(action: studio.hideTools) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 48, height: 48).contentShape(Circle())
            }
            .controlSurface(Circle(), interactive: true)
            .accessibilityLabel("Hide tools")
            .accessibilityHint("Keep the current view. Tap with two fingers to show tools.")
            .accessibilityIdentifier("hide-tools")
            .accessibilityFocused($focus, equals: .hide)
        }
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
