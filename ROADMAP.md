# ApexDrive Simulator — Implementation Roadmap

- **Phase 1 — Foundation:** Package architecture, cross-platform presets, save system, settings, logging, test harness.
- **Phase 2 — Realistic Vehicle Physics & Steering:** 120 Hz `simd` 4-wheel dynamics, engine/turbo/thermals, manual/auto/clutch/paddles, suspension/weight transfer, Pacejka-inspired tyre model (compounds, wear, temp, wet/aquaplane), ABS/TCS/ESC, FWD/RWD/AWD/4WD, continuous circular steering wheel + FFB/haptics.
- **Phase 3 — Vehicle Registry & Starter Fleet:** Data-driven JSON vehicle packages, strict validator, performance upgrade & tuning modifiers, 10 distinct vehicles across all categories + complete authoring template.
- **Phase 4 — Audio & 3D World/Cockpit:** Procedural `AVAudioEngine` multi-layer audio, SceneKit/Metal PBR vehicle & functional cockpit rendering, 8 cameras, city/highway/mountain/track/off-road/parking world, day/night/rain/fog, AI traffic & signals.
- **Phase 5 — UI, Modes & Customisation:** Automotive SwiftUI menus, interactive touch/mouse steering wheel, 360° Garage & Customisation, Free Roam / Driving School / Parking / Time Trial / Traffic Challenge modes, fuel & repair stations.
- **Phase 6 — Optimisation & QA:** Allocation audit, Intel UHD 620 & mobile quality presets, automated unit + physics + persistence + validation tests, runnable macOS `.app` verification, iOS/iPadOS Xcode project config.
