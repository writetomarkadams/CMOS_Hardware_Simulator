# AGENTS.md — ChipSim

## Project location

The canonical project directory is:

`/Users/mark.adams/Documents/GitHub/CMOS_Hardware_Simulator`

Open `ChipSim.xcodeproj` with the shared `ChipSim` scheme in the RN.3
migration worktree. The entry point is `ChipSimApp.swift` and the hosted
tests are in `ChipSimTests/`.

RN.5 is planned for the GitHub repository and primary WORK checkout rename.
RN.6 is planned for the HOME checkout migration. The canonical path above
continues to identify the primary WORK checkout until RN.5.

Do not modify the previous CMOS4000Simulator project location.

## Project purpose

Develop an interactive hardware simulator for CMOS digital logic circuits, initially focusing on the CD4000 series.

The simulator supports individual IC pin connections, interactive wiring, digital logic simulation and visual circuit behaviour.

## Development guidelines

- Preserve existing working functionality when adding components.
- Reuse existing component models, rendering and simulation infrastructure where practical.
- Keep electrical simulation logic separate from visual presentation.
- Use actual IC pin numbers and datasheet-verified behaviour.
- Model power connections, control inputs and logic polarity correctly.
- Preserve existing wiring and workspace functionality.
- Follow the project's established SwiftUI and naming conventions.
- Avoid unnecessary changes to unrelated files.
- Build and test changes before reporting completion.
- Do not commit or push changes unless requested.

## Component modelling standard

- Identify the manufacturer, part number and suffix or grade, package,
  datasheet revision and link. Cite the relevant pin diagram, truth table,
  electrical table or curve. If using a SPICE model, record its publisher,
  version, license and role in implementation or validation.
- Verify physical pin numbers, terminal roles and viewing orientation. Keep
  schematic symbols, package views, KiCad import, solver terminals and saved
  wiring consistent. Test rotation and archive compatibility when a component
  has multiple views or designations.
- Declare each simulation path and its fidelity, supported topology, operating
  range and fallback. Identify omitted effects that matter for the supported
  use case.
- Record every electrical parameter’s units, provenance and role as a solver
  input, display value or rating check. Preserve bias, load, temperature and
  pulse conditions. Label values as typical, guaranteed minimum or maximum,
  absolute rating, fitted value or approximation.
- Test the component through its normal simulator entry point. Keep behavior
  regressions and datasheet comparisons explicit. A datasheet comparison must
  state the fixture, operating conditions, expected result and tolerance.
  Report known discrepancies and unsupported fixtures with the model.

## Component inventory

The following components have been implemented and tested.

### Logic gates

| Component | Description |
|---|---|
| CD4011 | Quad two-input NAND gate |
| CD4071 | Separately placed two-input OR gates |
| CD4071B | Full DIP-14 quad two-input OR package |
| CD4078B | Eight-input gate with complementary OR and NOR outputs |
| CD4081 | Quad two-input AND gate |
| 74HC08 | Quad two-input AND gate, 74HC CMOS |
| CD40106 | Hex digital Schmitt-symbol inverter |

CD4011/CD4071/CD4081 use separately placed A–D gates and one shared E power unit. Preserve physical pin mapping (1/2→3, 5/6→4, 8/9→10, 12/13→11), VDD on 14, and VSS on 7. All units share one underlying chip instance.

The full CD4071B package models the TI CD4071BE PDIP-14 pinout and positive-logic
OR function (SCHS056D, page 1). It uses the same digital model and pin mapping,
with four gates and shared power in one placed part. Its separate archive entry
keeps existing 4071 unit archives and implicit power behavior compatible.
See the [TI CD4071B datasheet](https://www.ti.com/lit/ds/symlink/cd4071b.pdf).

For CD4071, any HIGH input establishes HIGH. Two LOW inputs establish LOW. Other combinations produce X, including LOW with an unknown or disconnected input. Preserve the shared unpowered-output X policy and Automatic Power behaviour.

74HC08 models the TI SN74HC08N DIP-14. Its gates use pins 1/2→3,
4/5→6, 9/10→8 and 12/13→11, with GND on 7 and VCC on 14. Preserve
the existing DIP artwork, the four schematic units and shared power unit, and
the distinct CD4081 mapping. See PROJECT_STATUS.md for the model and validation.

The TI CD4078BE PDIP-14 uses A–H on 2/3/4/5/9/10/11/12, K (OR) on 1,
J (NOR) on 13, VSS on 7, and VDD on 14. Pins 6 and 8 are NC. Preserve
the polarity and shared power policy across both Workbench views, archives
and duplication. See PROJECT_STATUS.md for the datasheet and digital model.

### Timers

| Component | Description |
|---|---|
| NE555 | Digital latch plus ideal RC timing for standard astable/monostable circuits |

NE555 uses pins 1 GND, 2 TRIG, 3 OUT, 4 active-LOW RESET, 5 CONT, 6 THRES, 7 DISCH, 8 VCC. RESET overrides the comparators; LOW TRIG sets OUT even with HIGH THRES. HIGH TRIG/HIGH THRES resets it; HIGH TRIG/LOW THRES holds its state. DISCH sinks LOW when OUT is LOW and is HIGH-Z when OUT is HIGH. Preserve shared power validation and latch invalidation on supply loss.

`NE555TimingSystem` recognises standard grounded-capacitor astable (two resistors) and monostable (one resistor) networks using actual nets and component values. It integrates ideal exponential charge/discharge, feeds 1/3 and 2/3 supply comparator inputs to NE555, and settles every output edge. Preserve the longer startup pulse (ln(3), versus steady-state ln(2)), held-trigger priority, and bounded elapsed-time catch-up alongside external clocks. Shared power validation remains in SimulationEngine.

This is a limited ideal 5 V RC model, not a general analog solver. Reject unsupported timing loads/networks and reversed polarized timing capacitors with a warning and X. Require actual +5 V/GND timing rails even in Automatic Power mode. CONT may be open or capacitor-bypassed to GND; driven control voltages remain unsupported. Rewiring/reopen/power restoration restarts timing-capacitor voltage at zero; value edits retain its current voltage. A monostable needs a valid reset/trigger to establish known state. Consult PROJECT_STATUS.md for wiring and test values.

### Crystal clock oscillator

CXO_DIP8 models a generic 5 V half-size DIP oscillator with EN on pin 1, GND on pin 4, OUT on pin 5, and VCC on pin 8. EN HIGH or open allows oscillation. EN LOW makes OUT high impedance. Explicit Power requires actual supply rails. Preserve the ideal half-period edge scheduling and exact configured frequencies through archives, Undo/Redo and duplication. New library placements save 1 Hz explicitly and use Hz or kHz configuration within 0.1 Hz–100 kHz. Existing native archives and KiCad imports can keep MHz values. Keep the 1 MHz fallback for older CXO records without a saved frequency and keep the legacy manual Clock Source available in existing circuits. The scheduler may run below wall-clock speed at high edge rates.

In Physical DIP, preserve the square metal can, inset top-view terminal order (1 EN upper left, 4 GND lower left, 5 OUT lower right, 8 VCC upper right), and separate pin-one mark. Read lid lettering from the configured Workbench frequency and keep both text controls independent. Existing attachment identities and the schematic pivot are stable across appearances.

### Capacitors

| Component | Description |
|---|---|
| C_Polarized | Editable µF; pin 1 positive, pin 2 negative; default 10 µF |
| C_Small | Editable nF; non-polarized; default 100 nF |

Preserve the KiCad capacitor plate styling: C_Polarized has an outlined positive plate and a filled negative plate, with the positive-side + marker. Import the plate fill metadata rather than guessing polarity from placement or rotation.

Preserve right-click Set Capacitance text editors, positive finite-value validation, labels, rotation, Undo/Redo and save/open. Outside recognised NE555 timing networks these are DC-open elements. Timing resistors must stop their legacy weak digital drive; ordinary resistors keep their existing digital behaviour. Do not silently extend the RC model to arbitrary circuits.

### Counters

| Component | Description |
|---|---|
| CD4017 | Decade counter with decoded outputs |
| CD4026 | Decade counter with 7-segment outputs |
| CD4029 | Presettable binary/decade up/down counter with active-low carry |
| CD4060 | External-clock binary divider |
| CD4510 | Presettable BCD up/down counter with carry |
| CD4516 | Binary up/down counter |
| CD4518 | Dual BCD counter |
| CD4520 | Dual binary counter |
| SN74LS90 | TTL decade ripple counter, independent ÷2 and ÷5 sections |
| SN74LS92 | TTL divide-by-12 ripple counter, independent ÷2 and ÷6 sections |
| SN74LS93 | TTL binary ripple counter, independent ÷2 and ÷8 sections |

The TI SN74LS90N, SN74LS92N and SN74LS93N share CKA on 14, CKB on 1,
QA on 12, VCC on 5 and GND on 10. The LS92 has distinct reset and QB–QD
pin assignments. Preserve the physical numbering, inert NC pins, separate
falling-edge clocks and LS90 set-to-nine priority. See PROJECT_STATUS.md for
wiring, the electrical abstraction and the TI datasheet references.


CD4029 uses PRESET ENABLE (1), active-low CARRY IN (5) and CARRY OUT (7), BINARY/DECADE (9), UP/DOWN (10), CLOCK (15), VSS (8) and VDD (16). JAM1–JAM4 are 4/12/13/3 and Q1–Q4 are 6/11/14/2, least significant first. PRESET ENABLE HIGH loads JAM asynchronously. With PRESET ENABLE and CARRY IN LOW, a rising CLOCK advances the count. BINARY/DECADE HIGH selects 0–15 and LOW selects 0–9. UP/DOWN HIGH counts up. Preserve shared power invalidation, common-clock cascading, and physical pin mapping for KiCad `4xxx:4029` and `4xxx_IEEE:4029`. See the [TI CD4029B datasheet](https://www.ti.com/lit/ds/symlink/cd4029b.pdf).

### Bidirectional switches

| Component | Description |
|---|---|
| CD4051 | One 8-channel switch |
| CD4052 | Two 4-channel switches with shared A/B selectors |
| CD4053 | Three 2-channel switches with independent A/B/C selectors |

These packages model closed channels as bidirectional digital net connections. Preserve driver strength, contention, and high impedance across connected nets. In Explicit Power mode wire VDD to +5 V and both VSS and VEE to GND. INH must be LOW to enable routing.

### BCD-to-7-segment decoders

| Component | Description |
|---|---|
| CD4511 | BCD-to-7-segment latch/decoder/driver |
| CD4543 | BCD-to-7-segment latch/decoder/driver |

Preserve the implemented control-pin behaviour, including latch, blanking, lamp-test and phase functions where applicable.

### Seven-segment displays

| Component | Type | Segment activation |
|---|---|---|
| MAN74A | Common cathode | Active HIGH |
| MAN72A | Common anode | Active LOW |

Both displays have been implemented and tested.

Preserve individual wiring of segments A–G and decimal point.

The MAN74A requires its common-cathode pins 4 and 12 connected to GND. The MAN72A requires its common-anode pins connected to VCC according to its verified pinout.

Display segments must respond to their electrical connections, not automatically interpret BCD values.

### Through-hole LEDs

`LED_D3.0mm` maps KiCad `Device:LED` with footprint `LED_THT:LED_D3.0mm`. Preserve pin 1 cathode and pin 2 anode. It glows when the DC solver finds forward current. Keep the existing one-pin Logic LED separate, and verify forward, reverse and disconnected wiring, import and archive round-trips.

### Transistors

The Transistor component defaults to onsemi 2N3904. The BC547B designation uses the onsemi BC547BG and reverses collector and emitter pin numbers relative to 2N3904. Preserve designation, pin numbers, rotation, KiCad symbol mapping and archive defaults. Both use ideal digital switching and limited grounded-emitter DC approximations. The onsemi 2N3906 uses E–B–C in the same TO-92 renderer, an inward schematic emitter arrow, and an ideal active-LOW high-side switch with a HIGH emitter. Keep its collector out of the discrete DC solve. See PROJECT_STATUS.md for eligibility, parameter provenance and known discrepancies.

### Enhancement-mode MOSFETs

The onsemi 2N7000 uses the straight-lead TO-92 Case 135AN. With the marked flat face forward and leads down, the pins are 1 source, 2 gate and 3 drain. Preserve those identities in the shared TO-92 artwork, the native schematic, KiCad `Transistor_FET:2N7000` / `Package_TO_SOT_THT:TO-92_Inline`, and Workbench archives. The gate is high impedance and the DC model uses source-referenced gate drive. The body diode conducts from source to drain. See PROJECT_STATUS.md for the supported DC topologies and model limits.

### Mechanical switches

Switch defaults to the normally open KiCad `Switch:SW_Push` (pins 1 and 2).
The `SW_SPDT` designation has common on pin 2 and throws on pins 1 and 3.
Preserve passive bidirectional connectivity, transient push-button press state,
persistent SPDT position, grid-aligned pins in both views, and the designation
lock for wired or embedded symbols. Existing Logic Pull-up archives remain
supported. See PROJECT_STATUS.md for the electrical model and its limits.

### Connectors

The vertical 2.54 mm pin headers (1×2, 1×3, 1×8) expose independent physical contacts. They never drive or bridge nets. Preserve pin numbering and validate the KiCad footprint together with the matching schematic symbol.

## Workbench files and controls

- Preserve File → Open… (⌘O) and File → Save… (⌘S). Commands use the focused Workbench window.
- Keep labelled Open and Save buttons accessible when the controls wrap in narrower windows.
- Save circuits as JSON. Open also accepts legacy Workbench files with other filename extensions.
- Validate archive contents before replacing the current circuit, and report file errors to the user.
- Preserve saved package identities, shared components, wiring, junctions, positions, rotations, component settings, and power mode.
- Manual Clock Source components reopen paused; valid powered NE555 RC circuits start automatically. Archives preserve circuit configuration, not running sequential state or capacitor charge.
- For file-workflow changes, verify the native Save/Open dialogs as well as archive round-trip tests.

ChipSim Settings owns the application-wide Light, Dark and System preference. Keep it in application preferences and apply it through AppKit so every inheriting window follows it. Circuit archives continue to own the Schematic and Physical DIP view choice. Changing the application preference must preserve circuit, simulation, oscilloscope and Workbench interaction state.

## Circuit checks

- Keep Check Circuit read-only. It may read settled pin states, actual net topology and existing model warnings, and adjust the viewport to reveal a finding. It must never settle or advance the simulator, modify the circuit, or create an undo step.
- Base each suggestion on the supported simulator model. Explain asserted controls as conditions the user may have intended. Infer a CD4026-to-display mapping only when a clear majority of distinct nets match one counter.
- When changing circuit checks, test known faults, corrected wiring, and archive and revision equality before and after diagnostics. Verify that selecting a finding highlights the correct pin or wire in the native workbench.

## Testing requirements

For all new or modified components, verify:

- Physical pin numbering and pin mapping.
- Power and common-connection behaviour.
- HIGH, LOW and disconnected input behaviour.
- Clock-edge and reset behaviour where applicable.
- Control-pin truth tables.
- Integration with existing components.
- No regressions in previously tested functionality.

## Development priorities

1. Maintain a stable and accurate digital simulation engine.
2. Expand the CMOS component library using verified datasheets.
3. Improve wiring, circuit editing and debugging.
4. Support increasingly complex circuits built from multiple interconnected components.
5. Work toward simulating a complete CMOS digital clock.

## Latest verification

On 27 November 2026, the macOS build and all 272 test case executions passed
with the three SN74LS counters. The 33 new cases cover independent falling
edges, both LS90 cascade modes, all LS90 reset/preset combinations, explicit
power, solved TTL input thresholds, DIP and schematic rotation, and KiCad
netlist and archive round-trips. Existing clock regressions passed.


On 26 November 2026, the macOS build and full test suite passed with 74HC08.
Coverage includes the four AND channels, explicit and automatic power, solved
input voltages, DIP and schematic rotation, KiCad import and archive restore.
The existing CD4081 regressions also passed.

On 25 November 2026, the macOS build and all 189 tests passed with the digital 2N3906 designation. Coverage includes high-side switching, open inputs, DC isolation at the collector, pin geometry, KiCad import and archive restore.

On 20 November 2026, all 100 macOS Xcode tests passed with the CD4029 addition. Coverage includes binary and decade rollover in both directions, asynchronous JAM, carry inhibit, common-clock cascading, supply loss, KiCad import, and Workbench archives.

On 20 November 2026, the capacitor/NE555 RC implementation passed all 84 test case executions. Coverage includes capacitor validation/DC isolation/symbols, Undo/Redo, archives, exponential charging, astable startup/steady-state timing, monostable reset/timeout/held trigger, R/C scaling, downstream edge counting, bounded scheduling, power cycling, polarity rejection, unsupported wiring, and Workbench automatic restart after reopen. The initial downstream-count test had an incorrect expected interval; this was corrected. Mixed-clock regression tests use an injected elapsed-time source to avoid mixing wall time with virtual time. No failing tests remain. Xcode emitted only the App Intents metadata extraction warning (no AppIntents dependency).

Native UI checks confirmed both capacitor symbols and text-field units, changed values to 47 µF and 22 nF, rejected zero, and saved/cleared/reopened those values through the native dialogs.

The subsequent capacitor negative-plate rendering correction also passed the full macOS Xcode suite.

The previous Save/Open fix passed the full suite and native save/clear/reopen checks. Preserve those file controls.

## Project maintenance

Update this document when new components are implemented and tested.

Keep the component inventory accurate and distinguish completed functionality from planned development.

The simulator should remain useful as both an educational tool and a practical circuit-design workbench.
