---
name: xcode27-swiftui-modernization
description: Use for Together SwiftUI migrations or behavior and availability questions specific to iOS 27 or Xcode 27. Skip routine edits and standard builds or tests.
---

# Xcode 27 SwiftUI Modernization

Read the relevant section of `references/wwdc26-xcode27-swiftui.md`. Check the affected target and deployment settings before adopting an API. Follow the project’s design and device constraints.

## Default Decisions

- For task rows and timeline interactions, avoid stacking multiple transitions on the same event. Use one local feedback animation plus one lightweight list transition.
- For drag, drop, and reordering, evaluate SwiftUI's WWDC26 APIs before keeping custom gesture state.
- For swipe actions on non-List rows, prefer the new SwiftUI support for arbitrary views before rebuilding row layout.
- For Liquid Glass, use system controls and glass behavior first; do not hand-roll high-saturation fake glass.
- For AsyncImage or remote image work, account for iOS 27 cache behavior and use URLRequest or custom URLSession only when policy control is needed.
- For UIKit interop, keep bridges narrow and let Observation drive updates where it reduces adapter state.
- For scroll geometry, transform measurements into the smallest `Equatable` semantic state before publishing (for example, whether a section crossed a boundary). Keep continuous frames and offsets in non-observable coordinators; never write per-frame geometry into root Observation state.

## Source Handling

When the user asks for "latest", "WWDC", "Xcode 27", "iOS 27", or exact API availability, re-check Apple official docs or videos before making claims. This skill captures the current project baseline, not a substitute for live API verification.
