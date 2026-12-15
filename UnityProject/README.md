# DejAra Unity Port

This is a parallel Unity implementation. The original Godot project remains intact on \`main\`.

## Source-of-truth rules

The current Godot implementation is the specification for this port. In particular:
- Buildable board: **44 × 44**, not 40 × 40.
- Non-buildable border: 3 cells.
- Fixed orthographic camera: 33° elevation, 45° azimuth.
- Existing footprint table and starting village coordinates are preserved.
- One-finger drag uses the existing inverse ground-follow behavior.
- Pinch zoom is anchored to the midpoint between fingers.
- Existing building selection and drag-to-move behavior is retained.

The root README in the original repository contains an older 40 × 40 description that conflicts with the executable Godot source. This Unity port follows the code, as requested; the old Godot files have not been edited.

## Visual pass

The first Unity pass rebuilds the existing procedural art with cleaner proportions, a more readable turquoise-and-stone Citadel, clearer resource buildings, a continuous 44 × 44 ground mesh, a distinct stone perimeter path, ponds, low-poly trees and distant hills. These are procedural placeholder models, not final authored art assets.

## Build APK

The Android workflow is manual: Actions → Build DejAra Unity Android APK → Run workflow.

It requires valid Unity Personal/Pro license credentials stored as repository Actions secrets:
- \`UNITY_LICENSE\`
- \`UNITY_EMAIL\`
- \`UNITY_PASSWORD\`

The workflow uses Unity 2022.3.62f1 and exports an ARM64 APK. A successful cloud build has not yet been verified. This source has not been compiled in Unity Editor or tested on a physical Android device; the first APK must be treated as an experimental test build.

## Device target

Initial target remains Android-first, lightweight stylized 3D and Compatibility-friendly materials. The first pass deliberately avoids URP and expensive real-time shadows to suit the current Poco C65 test device. Performance must be measured on-device before increasing scenery density or shader complexity.
