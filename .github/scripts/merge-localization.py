#!/usr/bin/env python3
import pathlib
import re
import subprocess

paths = [
    "Compositor/CompositorApp.swift",
    "Compositor/UI/FilterSheet.swift",
    "Compositor/UI/LayersPanel.swift",
]

for path in paths:
    original = subprocess.check_output(["git", "show", "HEAD:" + path], text=True)
    merged_path = pathlib.Path(path)
    merged = merged_path.read_text()

    # Reapply every localization wrapper that existed before the upstream merge.
    literals = set(re.findall(r'("(?:\\.|[^"\\])*")\.localized', original))
    for literal in sorted(literals, key=len, reverse=True):
        merged = re.sub(
            re.escape(literal) + r'(?!\s*\.localized)',
            lambda match: match.group(0) + ".localized",
            merged,
        )

    if path.endswith("CompositorApp.swift"):
        merged = merged.replace(
            'Button("\\(kind.rawValue)…")',
            'Button(kind.localizedName + "…")',
        )
        merged = merged.replace(
            'Button(session.history.canUndo ? "Undo \\(session.history.undoName)" : "Undo")',
            'Button(session.history.canUndo ? String(format: "Undo %@".localized, session.history.undoName.localized) : "Undo".localized)',
        )
        merged = merged.replace(
            'Button(session.history.canRedo ? "Redo \\(session.history.redoName)" : "Redo")',
            'Button(session.history.canRedo ? String(format: "Redo %@".localized, session.history.redoName.localized) : "Redo".localized)',
        )

    if path.endswith("FilterSheet.swift"):
        merged = merged.replace(
            '.help("Choose the \\(title.lowercased()) color")',
            '.help(String(format: "Choose the %@ color".localized, title.lowercased()))',
        )
        merged = merged.replace(
            '.accessibilityLabel("\\(title) color")',
            '.accessibilityLabel(String(format: "%@ color".localized, title))',
        )
        merged = merged.replace(
            'Text("Light \\(index + 1)")',
            'Text(String(format: "Light %ld".localized, index + 1))',
        )
        # CompositorSegmentedPicker takes a LocalizedStringKey, not String.
        merged = merged.replace(
            'CompositorSegmentedPicker("Shape".localized,',
            'CompositorSegmentedPicker("Shape",',
        )

    merged_path.write_text(merged)
    print(f"Reapplied localization wrappers: {path}")
