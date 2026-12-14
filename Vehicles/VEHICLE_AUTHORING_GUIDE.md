# Vehicle Addition & Authoring Guide

ApexDrive Simulator loads vehicles dynamically from standardized JSON packages inside `Vehicles/<vehicle_id>/manifest.json` without modifying any core driving or physics code.

## Folder Structure
```
Vehicles/
  <vehicle_id>/
    manifest.json
    exterior.usdz        (optional custom 3D exterior; procedural chassis used if omitted)
    interior.usdz        (optional custom 3D cockpit)
    wheel.usdz           (optional custom rim/tyre)
    engine.wav           (optional custom audio; procedural synth used if omitted)
    paint_diffuse.png    (optional livery/texture)
```

## Registration & Validation Workflow
1. Copy `Vehicles/solaris_vx_sedan/manifest.json` to `Vehicles/<your_car_id>/manifest.json`.
2. Edit dimensions, `torqueCurve`, `transmission`, `suspension`, `tyres`, `brakes`, `aero`, and `steering`.
3. Optionally attach `.usdz` / `.scn` / `.wav` / `.png` files under `assets` (relative paths are validated on load).
4. Run `VehicleRegistry.shared.loadExternalPackages(from: vehiclesURL)` (automatically called on app startup).
5. `VehicleRegistry.validate(_:packageDirectory:)` verifies:
   - Non-empty unique `id`, `name`, `manufacturer`
   - Valid RPM ordering (`0 <= idleRPM < redlineRPM <= maxRPM`)
   - Strictly increasing RPMs with >= 3 points in `torqueCurve`
   - Positive `gearRatios`, `finalDriveRatio`, `reverseRatio`
   - Physical mass (`>= 400 kg`), wheelbase (`>= 1.5 m`), track (`>= 1.0 m`)
   - Steering lock (`>= 15°`) and ratio (`>= 8.0`)
   - Presence of every non-null relative file path in `assets`.
6. Preview and test immediately in the Garage Showroom and Test Track.
