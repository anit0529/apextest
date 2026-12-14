# ApexDrive Simulator — Engine & Architecture Decision

## 1. Environment Inspection Results (Observed)
- **Host Hardware:** Intel Core i5-8265U (4C/8T @ 1.60 GHz), 8 GB RAM, Intel UHD Graphics 620 (1536 MB shared VRAM, Metal 3), 1920x1080 display.
- **Operating System:** macOS 15.8.1 (`x86_64`).
- **Installed Toolchains:**
  - Apple Swift 6.1.2 (`swiftlang-6.1.2.1.2 clang-1700.0.13.5`, CommandLineTools macOS 15.0 SDK).
  - Unity Hub + Unity CLI `1.0.1` (no Unity Editor installed in `/Applications/Unity/Hub/Editor`).
  - `godot`: not installed. `cmake` / `brew`: not installed.
  - `Xcode.app`: not installed (CommandLineTools only; iOS SDK/Simulator require Xcode).

## 2. Engine Selection & Trade-Offs
Evaluated candidates:
1. **Unity + URP:** Strong multi-platform asset pipeline, but no Unity Editor is installed locally, and Unity Editor + Xcode on 8 GB RAM / UHD 620 incurs heavy editor/runtime overhead.
2. **Godot 4:** Lightweight, Metal-capable, but not installed locally.
3. **Native Apple Stack — Swift 6 + `simd` + SceneKit/Metal + SwiftUI + `AVAudioEngine`:**
   - **Selected Architecture:** Shared cross-platform Swift Package (`ApexDriveSim`) targeting **iOS 17+ / iPadOS 17+ / macOS 14+**, paired with a runnable native macOS `.app` bundle today and an iOS/iPadOS app entry point ready for Xcode.
   - **Why:**
     - Compiles and tests natively right now using installed Swift 6.1.2.
     - Minimal memory footprint (~30–60 MB vs 500+ MB) and zero GC pauses—ideal for Intel UHD 620, iPhone battery/thermals, and 60–120 FPS ProMotion frame pacing.
     - Direct access to Apple `simd`, `SceneKit`/Metal PBR, `AVAudioEngine`, `CoreHaptics` (iPhone), `CoreMotion` (gyroscope steering), and `GameController` (controllers + Mac keyboard/mouse).
   - **Trade-Offs:**
     - Procedural 3D meshes and procedural PBR materials are generated cleanly in Swift/SceneKit/Metal instead of relying on Unity Store prefabs; external `.usdz` / `.scn` models can also be dropped into vehicle packages seamlessly.
     - Building the `.ipa` for iPhone/iPad requires installing `Xcode.app` (CommandLineTools only includes the macOS SDK).

## 3. Modular Package Boundaries
- `DriveSimCore`: Settings, Quality/Device Presets (iPhone/iPad/Apple Silicon/Intel), Save/Load persistence, Diagnostics/Logging, State Machine.
- `DriveSimVehicles`: Data-driven `VehicleSpec` JSON schema, asset validator, category registry, performance upgrade & tuning math, starter fleet, and Vehicle Authoring Guide.
- `DriveSimPhysics`: Zero-allocation fixed-timestep (`120 Hz`) vehicle simulation—engine torque curve + thermal + turbo/supercharger, manual/auto/clutch transmission, 4-wheel suspension + weight transfer, Pacejka-style tyre slip/wet/compound physics, ABS/TCS/ESC, FWD/RWD/AWD/4WD, collision/damage, and continuous steering wheel dynamics.
- `DriveSimInput`: Unified touch circular steering wheel tracker, gyro tilt, keyboard rate-mapping, GameController mapping, FFB/haptic feedback router.
- `DriveSimAudio`: Real-time procedural `AVAudioEngine` multi-layer engine, turbo/BOV, tyre squeal, wind, cabin acoustics, indicators, horn, collisions.
- `DriveSimRender`: SceneKit/Metal PBR 3D world, dynamic day/night/weather, AI traffic & signals, procedural exterior + functional cockpit (gauges, wheel, wipers, mirrors), 8 camera views, LOD & dynamic resolution scaling.
- `DriveSimUI`: Shared SwiftUI automotive HUD, interactive steering wheel overlay, 360° Garage/Showroom, Customisation & Tuning screens, Driving School, Maps, Settings.
- `ApexDriveMac`: Native macOS executable & `.app` launcher.
- `ApexDriveiOS`: Universal iPhone/iPad SwiftUI + CoreHaptics + CoreMotion entry point (Xcode-ready).
