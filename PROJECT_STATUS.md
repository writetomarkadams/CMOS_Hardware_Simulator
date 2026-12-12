# ChipSim — Project Status

**Project:** ChipSim\
**Platform:** macOS / SwiftUI / Xcode  
**Repository:** https://github.com/writetomarkadams/CMOS_Hardware_Simulator  
**Branch:** main  
**Last updated:** 10 December 2026\
**Project root:** /Users/mark.adams/Documents/GitHub/CMOS_Hardware_Simulator

This is the current primary WORK checkout. RN.3 uses the isolated
`rn3/chipsim-naming` worktree from checkpoint `4f62e86`. The GitHub
repository and primary WORK checkout rename are planned for RN.5. Migration
of the HOME checkout is planned for RN.6.

## 1. Project Overview

A macOS application for building and simulating electronic circuits, with an initial focus on CMOS 4000-series integrated circuits.

The application opens directly into the Circuit Workbench. Users can place components, wire individual physical pins, configure sources and indicators, and run digital simulations. The longer-term target is a complete CMOS 12/24-hour clock.

The RN.3 Xcode project produces `ChipSim.app` with the `ChipSim` executable
and Swift module, and the hosted `ChipSimTests.xctest` test bundle. The app
and test bundle IDs, UserDefaults domain, document type and artwork remain
stable.

### RN.4 — Migration verification

Fourteen focused hosted tests passed in native ARM64 Debug. A disposable
Golden Master verified 1 Hz seconds, minute carry, RUN/SET, bidirectional
encoder adjustment, 12-hour and 24-hour rollover, scope acquisition and a
clean circuit check. The native Save As copy preserved the circuit JSON.
A separate RN.4 checkout compiled all 14 adapted pending files.

Finder still lists a legacy build as the default for .chipsim on WORK.
The exact ChipSim bundle accepted an explicitly targeted document open.
The owner accepted RN.4 functional verification. Default Finder routing
remains an RN.5 check.

### RN.4B — Document icon encoding

The existing document artwork was repackaged with Apple's iconutil. Native
extraction now renders both 16- and 32-pixel 1× representations correctly.
All ten sizes preserve dimensions and alpha, with identical opaque colours.
The ARM64 Debug app contains the replacement resource and retains its
original document icon declarations, bundle identity and application icon.

NSWorkspace and Finder Get Info still show the old small icon with the
legacy registered default. The corrected app opens the disposable circuit
when explicitly targeted. RN.5 owns the registration follow-up and the
final Finder icon check against the canonical app.

### RN.5 — Migration checkpoint

The approved Xcode naming changes and corrected document icon are included
in this checkpoint. The original WORK checkout and the RN.2 recovery backup
retain all pending work. The GitHub repository rename and replacement WORK
checkout require separate owner confirmation. Finder registration and
document icon rendering remain to be verified with the canonical build.

### CD4078B eight-input NOR/OR gate

- Stage 9C.2 has a placeable CD4078B in the 4000 Series CMOS library. The model follows the Texas Instruments CD4078BE PDIP-14, SCHS059C (September 2003), page 1 functional diagram and output equations and page 3 top-view terminal assignment. A–H are 2/3/4/5/9/10/11/12, K (OR) is 1, J (NOR) is 13, VSS is 7, VDD is 14, and 6/8 are NC. [TI CD4078B datasheet](https://www.ti.com/lit/ds/symlink/cd4078b.pdf)
- All LOW inputs give OR LOW and NOR HIGH. Any HIGH input gives OR HIGH and NOR LOW. With no HIGH and at least one X or Z input, both outputs are X. Explicit Power requires ChipSim's +5 V and GND rails. Loss or incorrect supply drives X at both outputs, and restoring power recomputes them from the current inputs. Automatic Power evaluates the device with its supply pins open.
- The schematic shows the two outputs, an inversion bubble on NOR, and the supply pins. Physical DIP shows all fourteen pins. Archives preserve wiring, rotation, and view, and copies get independent gate instances. The digital model uses settled logic levels and has zero modeled propagation delay. TI's 3–18 V recommended supply range, input thresholds, switching times, and loading are hardware specifications outside this model.
- The native ARM64 Debug build and 50 focused tests across seven suites passed, including all 256 binary combinations, X/Z handling, power recovery, DIP and schematic pin geometry, and archive and duplication checks. Manual acceptance is pending.

### Workbench temporary net highlight

- Right-click a wire and choose **Highlight Net** in Schematic or Physical DIP view. Gold traces the existing Workbench net, including branches, junctions, attached pins, and islands connected by matching net labels. Other wires are subdued. Independent crossings remain separate.
- **Clear Highlight** or Escape restores normal rendering. During routing, Escape cancels the route first. Highlighting a different wire replaces the trace. Topology edits update the trace while its source wire survives. Removing that wire or restoring a circuit through Open or topology Undo/Redo clears the trace.
- The highlight is session-only and does not affect the circuit, archive, undo history, or simulation. It follows the Workbench net graph and ends at component pins, including switch terminals. Manual acceptance is pending.

### Workbench free-space wire termination

- While routing, double-click empty grid to finish at a snapped point marked by a hollow circle. A single click adds a bend after the double-click interval. Escape cancels the route. Clicking a pin, wire segment or junction connects there.
- In Schematic and Physical DIP views, the endpoint belongs to the wire's net and supports starting another wire, attaching a net label and snapping a supported component pin onto it. Independent crossings stay separate. The endpoint survives save and reopen, and completion is one Undo/Redo step.
- Previous verification passed the native ARM64 build and 43 focused tests. The owner confirmed manual acceptance.

### Workbench electrical net labels and wire branching

- Matching case-sensitive net labels connect pins, wire segments and junctions within the current circuit. Labels can be renamed, moved and removed. Archives with labels use schema version 3, and the Workbench continues to read versions 1 and 2.
- Wiring can start and end at pins, unambiguous segments and existing junctions. An independent crossing remains electrically separate. Segment splits preserve route connectivity and remap existing scope probes. Cancelling leaves the circuit intact, and Undo/Redo treats a completed branch as one edit.
- Prior acceptance recorded 473 automated passes and the owner's manual net-label acceptance. The publication candidate passed 38 focused native ARM64 Debug tests covering wire placement, oscilloscope behavior, Workbench documents and selection.

### Phase WB.1 — Net label alignment

On 9 December 2026 the owner confirmed **13/13 manual acceptance tests passed**. Net labels align with their saved pin, wire or junction in both Workbench views, including on rotated parts. [Phase WB.1 acceptance](docs/history/PHASE_HISTORY.md#phase-wb1--net-label-alignment)

### Phase WB.2 — Persistent rotary encoder controls

On 9 December 2026 the owner confirmed **19/19 manual acceptance tests passed**. Encoder controls stay docked independently of component selection and close when their encoder leaves the circuit. [Phase WB.2 acceptance](docs/history/PHASE_HISTORY.md#phase-wb2--persistent-rotary-encoder-controls)

### Phase WB.3 — Workbench text annotations

On 9 December 2026 the owner confirmed **19/19 manual acceptance tests passed**. Workbench text annotations support formatting, movement, editing and undo in both views. Native archives preserve their IDs, positions and formatting in the optional `textAnnotations` field. [Phase WB.3 acceptance](docs/history/PHASE_HISTORY.md#phase-wb3--workbench-text-annotations)

### Phase WB.4 — Net label autocomplete and duplication

The owner formally accepted WB.4 with **18/18 manual acceptance tests passed**. The native ARM64 Debug build passed, along with all **38 focused automated tests**. Workbench suggestions preserve exact label spelling and case-sensitive net names. Duplication uses existing placement, with a new label identity and undo and redo support.

WB.4 build verification preserved all **39 circuit archives**. During the acceptance checkpoint, all archives were preserved as found. The current `dCircuit.chipsim` differs from its earlier build-verification checksum. The SHA-256 of `261209_rotary_clock_1Hz_GM.chipsim` remains `0431fe0bcb59ea3d2bc7196e6955e090445aa232de9f6d8bb17110f3903f3f54`. [Phase WB.4 acceptance](docs/history/PHASE_HISTORY.md#phase-wb4--net-label-autocomplete-and-duplication)

### Oscilloscope checkpoint — WB.5, WB.5A and WB.5B

- **WB.5 — Capture export.** 28 focused automated tests passed. Clipboard integration was demonstrated in ChatGPT. The full 22-item manual checklist awaits formal confirmation.
- **WB.5A — Status refinement.** 19 focused automated tests and 12/12 manual acceptance tests passed.
- **WB.5B — Analogue sampling resolution.** 60 focused automated tests and 10/10 manual acceptance tests passed. In the 10 kΩ / 1 µF fixture, each 96 ms charge and discharge trace increased from 8 to 248 samples. The maximum sample gap fell from 16 ms to 0.391 ms and the maximum observed plotting error from 370 mV to 0.92 mV. Electrical behaviour and digital acquisition were preserved.
- Additional samples are read-only evaluations of supported standalone grounded RC trajectories. The analogue trigger still interpolates between settled samples, so its time marker can be offset from the crossing in the denser displayed trace. See the [sampling and trigger limitations](docs/history/PHASE_HISTORY.md#phase-wb5b--analogue-oscilloscope-sampling-resolution).
- Golden Master verification passed. `261209_rotary_clock_1Hz_GM.chipsim` matched SHA-256 `0431fe0bcb59ea3d2bc7196e6955e090445aa232de9f6d8bb17110f3903f3f54` and passed 61 rising edges at its saved 1 Hz on a disposable copy, including the first minute carry.

### WB.6 — Electrical Rule Checker completion

- WB.6A completed the read-only architecture audit. Native ARM64 Debug builds and focused tests passed for WB.6B (9 tests), WB.6C (34), WB.6D.2 (18) and WB.6D.3 (20). The owner reported 28/28 original WB.6D checks and confirmed 6/6 final WB.6D.3 checks.
- Check Circuit evaluates saved connectivity and settled readings without editing or advancing the circuit. The existing panel shows severity counts and locates pins, wires, components and nets at the current zoom. Diagnostic and manual highlights have independent ownership.
- WB.6D.1 identified an outdated running build and a missing-bias coverage gap. WB.6D.2 added grounded-contact bias detection. WB.6D.3 corrected a false negative found in manual testing, where a resistor on the input with the other terminal floating cleared the warning. The rule now checks the remote terminal for a supply or defined drive.
- Ambiguous passive paths, resistor chains, conditional drivers, SPDT alternatives, switched-island analysis, generalized potential contention and incomplete electrical terminal classification limit coverage. See [WB.6 completion](docs/history/PHASE_HISTORY.md#phase-wb6--electrical-rule-checker).
- The protected `261209_rotary_clock_1Hz_GM.chipsim` matched SHA-256 `0431fe0bcb59ea3d2bc7196e6955e090445aa232de9f6d8bb17110f3903f3f54` and produced zero ERC diagnostics in the final focused check. All 39 inventoried archives matched their checkpoint-entry hashes.

### WB.13 — onsemi 2N7000 enhancement-mode MOSFET

The through-hole onsemi **2N7000**, straight-lead TO-92 Case 135AN, uses **1 source, 2 gate, 3 drain** from left to right with the marked flat face forward and leads down. Its intrinsic diode has its anode at source and cathode at drain. The native schematic and approved face-on TO-92 render use identical electrical terminals. KiCad's `Transistor_FET:2N7000` with `Package_TO_SOT_THT:TO-92_Inline` uses the same mapping. The importer also accepts the symbol when no footprint is specified. [onsemi NDS7002A/D, Rev. 11, March 2025, pp. 1–3, 7 and Case 135AN drawing](https://www.onsemi.com/pdf/datasheet/nds7002a-d.pdf)

At 25 °C the 2N7000 gate threshold is 0.8–3.0 V (2.1 V typical) at 1 mA with VDS = VGS. For on-state design, the same datasheet specifies 1.8 Ω typical / 5.3 Ω maximum at VGS = 4.5 V and ID = 75 mA, and 1.2 Ω typical / 5 Ω maximum at 10 V and 500 mA under the specified pulse test. Absolute ratings include 60 V VDS, ±20 V continuous VGS (±40 V non-repetitive, under 50 ms), 200 mA continuous ID and 500 mA pulsed ID. These limits are reference data only. [onsemi electrical characteristics and maximum ratings](https://www.onsemi.com/pdf/datasheet/nds7002a-d.pdf#page=2)

**Model.** The existing bounded 0–5 V DC solver stamps a bidirectional channel controlled by VGS = VG − VS and a one-way source-to-drain diode. The gate draws no DC current. The switch uses a 5.3 Ω on-resistance at VGS ≥ 4.5 V, borrowed from the 75 mA pulse specification as a fixed low-voltage approximation. The off region, VGS ≤ 0.8 V, uses a 1 GΩ numerical path so the drain behind a series LED has a determinate DC solution. The nominal diode approximation uses a 0.65 V knee and 10 Ω slope. Those two diode values and the off resistance are model choices without a 2N7000 datasheet fit. The solver rejects intermediate bias before publishing an operating point. Source and gate require an ideal or resistive bias path, so a floating or contended gate never acquires a made-up control voltage. The fallback recognises only clear 0/5 V gate/source states, with an unknown drain drive for unresolved control and no diode current. A closed mechanical contact is outside the DC solver's supported topology. The demo uses the Workbench Logic Input switch, which supplies an ideal 0 or 5 V gate drive.

The model omits gate charge and capacitance, switching delay, partial-enhancement curves, reverse recovery, avalanche, leakage fitting, temperature and current or thermal limits. The LED demonstration is a model-level test under Explicit Power. With 5 V, 330 Ω, the red LED's 1.8 V knee and 20 Ω slope, and a 5.3 Ω channel, it predicts approximately 9.0 mA and 47.7 mV at the drain when on. The test checks the calculated drain voltage to 1 µV and verifies that the indicator extinguishes at LOW. Hardware accuracy outside the reported datasheet conditions has not been characterised.

Native ARM64 Debug verification passed 46 focused tests across eight suites, including the disposable demo export. The owner accepted WB.13 after 9/9 manual checks passed.

### WB.14 — CXO-DIP8 physical package

Physical DIP uses a 120 × 120 point metal can with a raised brushed lid. Its side is 61% of the rendered CD4060 body's 196-point length and 1.2 times its 100-point width. The length ratio from the owner's breadboard photograph governs the square proportions. Four corner terminals sit 20 points inside the outline. The lid prints the configured frequency and keeps the imprint, pin markings and designation upright through all four rotations. The existing kHz/MHz editor remains in place. Sub-kHz frequencies appear in Hz on the lid.

The schematic drawing and rotation pivot are retained for native and KiCad-imported parts. Wires, pin net labels and pin probes use the same terminal identities, with physical coordinates derived from the new corner positions. Fixed wire waypoints and junctions stay at their saved coordinates. Existing routes can therefore take a different path near the can. The saved archive schema and oscillator electrical code are unchanged.

Native ARM64 Debug passed 20 focused tests, including the demonstration export. Light and Dark were rendered at matching scale. The owner accepted WB.14 after 16/16 manual checks passed. Visual compatibility of the existing crystal-driven clock remains open. Inspect its wire approaches, net labels and oscilloscope probe placement around the repositioned terminals in Physical DIP.

All 41 inventoried circuit files matched their checkpoint checksums. `261209_rotary_clock_1Hz_GM.chipsim` matched SHA-256 `0431fe0bcb59ea3d2bc7196e6955e090445aa232de9f6d8bb17110f3903f3f54`.

### WB.14A — Oscillator consolidation

**Oscillator (CXO-DIP8)** is the standard oscillator in the new-component library. Placement stores an explicit 1 Hz setting in the same Undo operation as the part. Set Frequency offers 12 presets and custom Hz/kHz values from 0.1 Hz to 100 kHz, inclusive. Invalid or out-of-range entries disable Apply. The WB.14 artwork and physical pin geometry are retained, and the lid reflects the configured frequency.

Existing archives retain their component types and exact frequency values, including MHz values. The original 1 MHz fallback remains for CXO archives and KiCad imports with no explicit frequency. The oscillator editor identifies an existing out-of-range value and leaves it in use until a valid replacement is applied. The legacy manual Clock Source still opens, edits, copies, and saves with its original frequency controls. Supply and enable behaviour, the 50% duty cycle, and simulation timing are unchanged.

Native ARM64 Debug verification passed 25 focused tests, including the acceptance demo export. The owner passed all 15 manual checks and verified the new CXO oscillator in the working six-digit clock. The Golden Master matched its expected SHA-256.

### WB.15 — Switch and rotary encoder design review

The owner accepted the existing switch and rotary encoder artwork and functionality. That decision completes the component artwork review. Separate working-tree changes to switch and encoder wiring interactions await review and validation. The switch diff suppresses actuation and releases a held contact while any wire start is active. The encoder diff releases a held push contact on the same condition. The broader check covers a wire started from a segment, which the terminal-only check missed. Neither diff changes artwork.

The existing crystal-driven clock still needs a visual compatibility check of wire approaches, net labels and oscilloscope probes near the repositioned CXO-DIP8 pads in Physical DIP.

### WB.16A — Application appearance settings

**Settings → Appearance** offers Light, Dark and System with selectable Workbench previews. System is the default and follows macOS. ChipSim saves the selection in UserDefaults, applies it at launch, and updates the AppKit application appearance immediately when it changes. Existing and newly opened windows inherit it. The circuit's Physical DIP and Schematic choice stays independent. The application preference leaves approved artwork, canvas colours, archive contents and simulation state intact.

The native ARM64 Debug build passed three focused appearance tests and one disposable six-digit clock test. The clock advanced through all three modes at 1 Hz. Native checks covered the Workbench, Settings, library, both oscilloscope placements, encoder controls and diagnostics. The owner approved the visual design and passed all 15 manual acceptance checks. The protected Golden Master matched its expected SHA-256 and existing archives and acceptance demonstrations retained their checksums.

### Workbench roadmap

- **Deferred by the owner** — WB.16B and WB.16C.
- **Future Workbench investigation** — Evaluate increasing wire stroke thickness to approximately three points at 100% zoom as an independent task.
- The ChipSim User Manual remains planned.
- Standalone logic probe is deferred. Live pin inspection remains in the backlog.

### Phase S.2 — Oscilloscope waveform zoom and navigation

- The owner confirmed manual acceptance of Phase S.2 and reaffirmed acceptance of the rotary encoder slider interaction on 4 December 2026.
- The scope has a shared four-channel display viewport. Zoom In, Zoom Out, Fit Capture, Go to Trigger, and Zoom Between Cursors operate on the displayed time range. The scope reports effective time per division separately from the acquisition window.
- Scroll vertically or pinch to zoom around the pointer. Drag the plot, scroll horizontally, or use Shift-scroll to pan within the capture. Cursor positions stay at their absolute simulation timestamps during navigation. Zoom Between Cursors requires two distinct timestamps inside the available window.
- Docking retains navigation and cursors. Digital edges stay at their recorded timestamps, and analogue lines are clipped between the original samples. A new trigger fits its own capture. The simulator continues to run while a held capture is examined.
- The native ARM64 Debug build and all 34 focused tests across five suites passed. Both validated clock archives retained their SHA-256 hashes. See [Phase S.2](docs/history/PHASE_HISTORY.md#phase-s2--oscilloscope-waveform-zoom-and-navigation).

### Phase S.1 — Oscilloscope triggered acquisition

- The owner confirmed manual acceptance of Phase S.1 on 4 December 2026.

- The four-channel scope supports CH1–CH4 trigger selection, rising and falling edges, an adjustable analogue threshold, Auto/Normal/Single modes, Rearm, and a trigger marker. The capture assigns 25% of its window to pre-trigger history and 75% to post-trigger acquisition.
- Triggers use settled acquisition samples and simulation timestamps. Digital triggers require adjacent definite levels. Analogue trigger time is interpolated between adjacent voltage samples. Single stops acquisition after the post-trigger window while the circuit keeps running.
- The scope retains the latest completed capture independently of its bounded live buffers. Normal keeps that capture visible while armed, and Auto returns to live scrolling after one window without a new trigger. Capture warnings identify incomplete pre-trigger history and buffer wrapping. Docking shares the same capture, and probe placement remains archive-compatible.
- The native ARM64 Debug build and all 29 focused tests across four suites passed, including a Single capture of one complete encoder detent, continued rotation, and a native dock/undock handoff. Both validated clock archives retained their SHA-256 hashes. See [Phase S.1](docs/history/PHASE_HISTORY.md#phase-s1--oscilloscope-triggered-acquisition).

### Phases RC.3 and RC.4 — Manual RC acceptance and rotary encoder

- The owner manually accepted the RC.3 switch, RC and CD40106 fixture. The separately observed GUI issues remain deferred. On 4 December 2026 the owner also confirmed RC.4 manual acceptance, including the native slider interaction.
- The 20-detent encoder has passive A, B, C, S1 and S2 terminals. With C grounded and external pull-ups, A leads B clockwise. Each detent queues four contact changes, each settled separately. The default interval is 5 ms per transition and the Workbench accepts 0.1–1,000 ms. The native slider recentres after a drag, and the physical shaft retains its simulated position. The independent push switch closes S1 to S2 while held.
- KiCad schematic and netlist import support `Device:RotaryEncoder_Switch`. The terminal names and native physical pad order were verified against the installed KiCad 10 symbol and vertical Alps EC11E switch footprint. Pending movement, push state and shaft angle are transient. Archives retain the part, wiring, placement and transition interval.
- The native ARM64 Debug build and 68 tests across eight focused suites passed. The validated disposable 1 Hz clock passed startup and all 3,601 rising edges, including both carry boundaries. Encoder integration into the six-digit clock remains a separate task. See [Phase RC.4](docs/history/PHASE_HISTORY.md#phase-rc4--rotary-encoder-with-integrated-push-switch).

### Phase RC.2 — Grounded RC inputs on the CD40106

- A supported grounded node can feed one or more CD40106 inputs. The existing Schmitt model evaluates the voltage at its 2.9 V rising and 1.9 V falling thresholds. The RC solver schedules only crossings that can change a receiver's state and settles at the crossing independently of scope refresh. A mechanical contact wired directly to physical ground discharges the node immediately.
- The 10 kΩ / 100 nF fixture measured **0.867500568 ms** from 0 V to the rising threshold with a 5 V source and **0.967584026 ms** from 5 V to the falling threshold with a 0 V source. An unreachable threshold produces no edge. Open resistor sources leave the stored charge available, and an undefined source produces X while the ground clamp is open.
- The native ARM64 Debug build and all 57 selected tests across seven suites passed. The validated 1 Hz clock passed startup and 3,601 rising edges from a disposable archive copy, including seconds-to-minutes and minutes-to-hours carry. See [Phase RC.2](docs/history/PHASE_HISTORY.md#phase-rc2--grounded-rc-and-cd40106-integration).

### Phase RC.1 — Grounded RC electrical correctness

- Standalone grounded RC uses the resolved physical ground rail, including through a closed mechanical contact. A logic LOW alone cannot establish that reference. Opening the ground return suspends integration and hides the ground-referenced voltage. Reclosing it resumes from the stored capacitor voltage.
- A high-impedance resistor source contributes no current. An undefined strong source suspends the whole network and the scope reports X, even with other driven legs. When the sources resolve, the solver resumes from the last stored voltage. Charge evolution while the source is undefined is outside the ideal model.
- The native ARM64 Debug build passed. All 51 selected tests across six suites passed. A disposable copy of the validated 1 Hz clock passed startup and 3,601 rising edges, including 00:00:59 → 00:01:00 and 00:59:59 → 01:00:00. Both validated reference archives retained their recorded hashes. See [Phase RC.1](docs/history/PHASE_HISTORY.md#phase-rc1--grounded-rc-electrical-correctness).

### Workbench changes verified on 27 November 2026

- The native arm64 macOS build and full Xcode suite passed. Xcode reported 209 tests, zero failures and zero skips. Coverage included the 74HC08, mechanical switches, the series 2N3904 pull-down and all three SN74LS counters.
- The component library groups parts by family and exposes the oscilloscope under Instruments. The 74HC group also includes 74HC00, 74HC02, 74HC04, 74HC14, 74HC32 and 74HC86 with full-package and individual-unit placement. The shared geometry regression covers their schematic pins. Dedicated truth-table and import tests in this change cover 74HC08. The 74HC14 is a digital approximation with no hysteresis state.
- Physical TO-92 rendering uses an outlined housing with black markings.

### 74HC08 quad AND gate

- The device models the Texas Instruments commercial SN74HC08N in the N
  (PDIP-14) package. Sections 4 and 7.4 give the top-view pinout and function
  table. The library offers a complete 74HC08 Package and separately placeable
  AND units with shared power unit E. The package reuses the CD4070 DIP artwork.
  [TI SN74HC08 datasheet, SCLS081J, February 2025](https://www.ti.com/lit/ds/symlink/sn74hc08.pdf)
- KiCad imports map `74xx:74HC08` and `74xx_IEEE:74HC08` by physical pin number.
  The installed KiCad library's pin-compatible `74xx:74LS08` symbol also maps
  when its value explicitly reads `74HC08`. Units A–E share the same model.
- TI §5.3 recommends 2–6 V across VCC and GND. This is a device rating.
  Explicit Power uses ChipSim's +5 V and ground rails. Missing or incorrect
  rails make every output X. Automatic Power assumes ideal 5 V operation.
  With binary inputs, the outputs follow the AND function table exactly.
  A known LOW determines the result with a floating or unknown partner.
  Other unresolved combinations yield X.
- At VCC = 2, 4.5 and 6 V, TI §5.3 lists maximum VIL of 0.5, 1.35 and 1.8 V
  and minimum VIH of 1.5, 3.15 and 4.2 V across the recommended operating
  temperature range. When the existing discrete DC solver supplies a voltage,
  ChipSim uses inclusive VIL ≤ 1.5 V and VIH ≥ 3.5 V, interpolated between the
  4.5 and 6 V rows for its fixed 5 V rails. Intermediate voltages are X.
  Nets without a DC solution use their resolved digital levels.
- The regression fixture checks all four gates against the function table
  with ideal 0 V/5 V inputs and unloaded outputs. The DC fixture holds one
  input at +5 V and checks a resistor divider at 1.4, 1.6, 3.4 and 3.6 V
  (voltage tolerance 1 µV) for LOW, X, X and HIGH. Its reverse-biased LED
  enables the existing solver without loading the divider in that model.
  The regression also checks CD4081's existing DC conversion on the same net.
- Outputs are ideal digital drivers. Propagation delay, slew, output droop
  and drive limits, current draw, leakage, input capacitance, clamp currents,
  floating-input transients, and temperature dependence are outside this
  model. The simulator has no variable supply or general analog solver to
  verify operation across the full recommended supply range.

### Workbench files and unsaved changes

- On 24 November 2026, the full macOS Xcode suite passed 171 tests (191 executions), with zero failures or skips. Regression coverage includes mode round-trips and legacy defaults, clipboard wiring, pin alignment and cursor-centred zoom. The native Save and Open dialogs restored Physical DIP in a fresh window.

- The macOS edited-window indicator reflects persisted circuit edits, including placement, wiring, component values, input-switch settings, power mode, component appearance and scope probe assignments. Undo and Redo track the last saved revision. Simulation state, scope captures and viewport changes do not mark a circuit edited.
- Closing a workbench window, quitting, clearing, opening another archive or replacing the circuit from a KiCad preview prompts to Save, Don’t Save or Cancel when the circuit has unsaved edits. Cancelling the prompt or a Save As panel, or failing to write the file, stops the requested action. Quit checks each workbench window.
- Save updates the current .chipsim document. Untitled circuits, legacy archives and File → Save As… use a native save panel for .chipsim. Legacy JSON and other previously supported filenames open directly. Save from a legacy archive chooses a separate .chipsim destination and keeps the original. The files use the same JSON schema and version. Finder opens .chipsim via the registered ChipSim Workbench type and the Workbench replacement safeguards. Clear starts a clean untitled workbench. A KiCad replacement starts an edited untitled workbench. Adding an import to the current circuit counts as an edit.
- On 21 November 2026, all 118 macOS Xcode tests passed. Native checks covered window close via ⌘W, quit with multiple workbench windows, Save As cancellation, save before clear, reopening the saved archive, and cancelling or confirming a KiCad replacement.

### Workbench GUI checkpoint (2 December 2026)

- Two-finger trackpad scrolling pans horizontally, vertically and diagonally. Opening an archive centres and fits the complete circuit, including junctions and routed wires. **Fit Circuit** repeats the operation without editing the archive.
- The Workbench title shows the archive filename or Untitled. Open and Save As update the title on success. Unsaved circuit edits use the native macOS indicator.
- Deleting a component leaves reconnectable junctions at its wired pins. Wire routes, colours and independent nets are preserved through save and reopen.
- **Validated Golden Master** — `AND_gate_12-24_Clock.json`, SHA-256 `f6c6fd07bca28161a9278b367cb7c4a79fad85fa79f5bfcc6f8d82f3c2bf324e`. The read-only audit verified 369 wires, 738 endpoint references, 144 junctions and 110 nets. Native ChipSim at the saved 10 Hz verified seconds and minutes carry, `12:59:59 → 01:00:00`, and `23:59:59 → 00:00:00`.
- The native arm64 build and 44 focused tests passed. A disposable Golden Master copy retained all 369 wires when a CD4511 was deleted. Reconnecting its 16 pins to a replacement restored the display path and passed the seconds-to-minutes rollover test.
- **Open issue** — Trackpad pinch is the verified gesture for zoom. Mouse-based zoom remains outstanding and will be addressed separately.

See [the Workbench GUI checkpoint](docs/history/PHASE_HISTORY.md#workbench-gui-checkpoint--2-december-2026).

### Two-pin component snapping (3 December 2026)

- Drag an unwired resistor, non-polarised or electrolytic capacitor, 1N4148, or two-pin through-hole LED into a matching pair of loose wire ends. Two green rings preview the match in Schematic and Physical DIP. Releasing the part reconnects both pins in one Undo step with the selected rotation and original wire IDs, colours and waypoints.
- A unique pair of single-wire junctions must line up with both pins after the same translation. Coincident pins or junctions, branches, and pairs on the same net fall back to ordinary placement. The screen-space tolerance is eight points, capped at one grid step in world space. Archives still store ordinary wires and junctions.
- The native arm64 app build and four focused tests (five argument executions) passed. On a disposable copy of `261203-2_AND_gate_12-24_hour_clock.json`, replacing vertical 10 kΩ R3 and horizontal 1N4148 D4 preserved all 367 wires through save and reopen. The reopened circuit passed startup and 3,601 rising edges, including seconds-to-minutes and minutes-to-hours carry. The original archive was preserved byte for byte.

See [Phase 1 in the verification history](docs/history/PHASE_HISTORY.md#workbench-phase-1--two-pin-component-snapping).

### General single-pin snapping (3 December 2026)

- Drag a supported two-pin part so a free terminal aligns with a loose wire end or an open pin on another component. The green ring previews the connection. A unique aligned pair takes priority over single matches. Hold Option during the drag to use ordinary placement. A partially wired part keeps its existing connections, and a successful drop takes one Undo step.
- Direct pin contact uses an existing wire attachment that becomes visible if the parts separate. Loose-end replacement preserves the existing wire. The Phase 1 zoom tolerance and selected orientation carry over. Snapping uses visible, grid-alignable terminals and falls back to ordinary placement on ambiguity.
- The native arm64 app build and both focused snapping suites passed (eight tests, ten executions). The disposable clock passed Phase 1 replacement of R3 and D4, save/reopen with all 367 wires, and 3,601 rising edges through seconds-to-minutes and minutes-to-hours carry.

- The owner confirmed successful manual acceptance of Workbench Phases 1 and 2 on 3 December 2026.

See [Phase 2 in the verification history](docs/history/PHASE_HISTORY.md#workbench-phase-2--general-single-pin-snapping).

### Junction and wire segment snapping (3 December 2026)

- A free terminal on a supported two-pin part can branch from an existing junction or a grid-aligned point on a visible wire. The green ring marks the proposed contact. Option suppresses the snap. A unique two-terminal replacement retains priority.
- A segment snap creates one junction and preserves the original route, colour, first wire ID and oscilloscope probe locations. An existing junction is reused. A separating drag reveals the connecting lead. Independent nets at a crossing or overlap stay separate.
- The native arm64 Debug build and 11 focused tests across 15 executions passed. On a disposable clock copy, R3 and D4 retained their Phase 1 replacement behavior. A capacitor branch split wire 17. All original nets survived Save/Open, and startup and 3,601 rising edges passed through both carry transitions.

- The owner confirmed successful Phase 3 manual acceptance on 3 December 2026.

See [Phase 3 in the verification history](docs/history/PHASE_HISTORY.md#workbench-phase-3--junction-and-wire-segment-snapping).

### Transistor snapping (3 December 2026)

- An unwired or partially wired 2N3904, BC547B or 2N3906 can snap one free physical pin per drop to a loose wire end, open pin, existing junction or grid-aligned wire segment. The existing zoom tolerance, green preview and Option override apply in both appearances. Existing wire attachments and the selected orientation are preserved.
- The native arm64 Debug build and 14 focused tests across 20 executions passed. On a disposable clock copy, Q3 was replaced and its emitter snapped to the loose end of wire 564 after ordinary wiring restored the base and collector. Save/Open preserved the original net partition and all 367 original wire IDs. Startup and 3,601 rising edges passed through both carry transitions.

- The owner authorised pushing Phases 3 and 4 on 3 December 2026. Phase 4 verification is automated, and manual acceptance is pending confirmation.

See [Phase 4 in the verification history](docs/history/PHASE_HISTORY.md#workbench-phase-4--transistor-snapping).

### Workbench layout and navigation

- The dotted canvas fills the workbench between two 40-point icon strips. The left strip offers Select (V), Wire (W), Add Part (A), Rotate, Zoom and Fit. Pin clicks start wires by default. Select mode cancels an unfinished wire and reserves canvas actions for selection. The right strip opens the Wire List and Oscilloscope, which are also available under View. The top bar keeps labelled Open, Save and Import buttons, and the bottom strip shows wiring hints, zoom, simulation status and power mode. The native menus retain the existing commands and shortcuts.
- Open **View → Wire List** to show the optional right sidebar. It remembers its visibility and supports selecting a wire or removing it from its context menu.
- Zoom spans 25–400%. The default KiCad navigation uses vertical scroll to zoom around the pointer and horizontal scroll to pan. Choose macOS navigation in Settings to pan with scroll and zoom with Command-scroll. Both styles support pinch to zoom, middle-button drag and Space-drag to pan. Use Fit Circuit (⌘9) in the left strip or click the zoom percentage to reset to 100% (⌘0). Fit uses the rendered component bounds, wire paths and schematic annotations. The viewport is independent of the circuit archive.

- On 20 November 2026 the full macOS suite passed all 117 case executions, including new viewport tests for cursor anchoring, zoom limits and fit. Native checks covered save/reopen, wiring, snapped part dragging at 400%, marquee selection, scroll panning, and reopening and docking a frozen scope with a probe attached. Physical trackpad pinch and moving the window between displays were not exercised.

### Workbench selection and duplication

- Click a component body to select it, Shift-click to toggle it, or drag a marquee from empty canvas. Use Space-drag or middle-button drag to pan the viewport. While a wire is in progress, empty-canvas clicks place waypoints and marquee selection is suspended. Logic switches and clock controls still operate on an ordinary click. Shift-click selects them without changing their output or run state.
- Drag any selected component to move the group by one grid-snapped offset. Internal wire bends and junctions travel with the group. Boundary wires keep their electrical endpoints and remaining waypoints, with orthogonal leads recalculated as the group moves. Crossings do not join nets.
- On the focused canvas, ⌘C copies the selection, ⌘V previews a paste, and ⌘D previews a duplicate. Click to place the preview on the grid, or press Escape to cancel. The clipboard captures component configuration and the connections between copied pins. It retains junction routes wholly inside the selection and trims branches to unselected parts. The preview uses outlines and visible wire routes. Each placement gets new part and junction IDs and the first free reference number per prefix, including when KiCad references already occupy that prefix. Multiple copied units of a chip share a fresh package.
- Delete removes the selection. A group move, paste, duplicate or delete is one Undo/Redo step. Archives retain copied settings, references and wiring. Separate KiCad schematic annotations stay at their source coordinates. Automatic boundary routes can overlap nearby wires or parts in dense layouts.

- The macOS Xcode suite passed all 121 tests. New cases cover grid-snapped group movement with a boundary wire, electrical independence at overlapping geometry, imported reference allocation, shared chip units, archive round-trip and Undo/Redo. Native checks covered Shift-click, marquee, group dragging, copy and paste placement, duplicate, Escape, and group Delete/Undo.

### Check Circuit

- Click **Check Circuit** to open a panel of findings. Each finding names the affected pin or wire, shows its current logic state, and suggests a change. Click it to center and highlight the pin or wire in orange. Checks and highlights leave the circuit, running simulation, and undo history untouched.
- Findings refresh after circuit edits. Use **Refresh Check** to reassess conditions that changed while the simulation was running. The built-in rules cover explicit supplies, display common pins, directly conflicting strong drivers, supported NE555 timing warnings, and CD4026 controls and clock input. A CD4026-to-common-cathode segment mismatch is suggested when at least four distinct matching segment nets identify a unique driver. A separate notice reports when the simulation did not settle.
- These checks cover known conditions in the simulator. They do not validate every component's control logic or infer arbitrary design intent. The macOS suite passed 123 tests, including reproduction and correction of the CD4026/display faults and read-only verification. Native checks confirmed opening the panel and clicking findings to highlight a pin and a wire.

### Workbench wire routing

- While wiring, click empty canvas to place grid-snapped waypoints. Click a pin or a clear wire segment to finish. If separate wires overlap at the click, choose a segment clear of the overlap to specify which wire to join.
- Electrical pin endpoints share the Workbench’s ten-unit grid. Library symbols use 50 mil per grid step, with body artwork and pin leads positioned around the model endpoints. The CD4510 pin order and all six CD40106 inverter pairs were checked against the KiCad reference and Texas Instruments pinouts.
- Open circles indicate unwired pins. An actual wire or hidden schematic net attachment removes the circle, and disconnecting restores it. A crossing alone leaves the circle visible. Imported explicit no-connect markers use an X until the pin is wired. Hovering in Wire mode highlights the pin with an outline and snaps the wire preview to it.
- New and generated routes use horizontal and vertical grid lanes. Wires, pin hit targets and junctions follow the same model coordinates through pan, zoom, drag and quarter-turn rotation. Older archives retain their wire waypoints and embedded artwork scale, so they can show short orthogonal leads between legacy off-grid route points and newly aligned pins.
- Moving or rotating a part changes the route to its pin while keeping the same electrical endpoint. Imported direct pin contacts become visible leads when separated. Older archives can recover a direct contact if the pin and junction still coincide when opened. Previously separated contacts in older files remain electrically connected as hidden links.
- Junction dots follow the current branches. Crossing lines, bends and overlaps alone have no electrical effect. Automatic routing can still overlap wires or pass through parts, so manual waypoints may be needed to clarify a dense drawing.

### Workbench component appearance

- **View → Component Appearance** switches the current window between **Schematic** and **Physical DIP**. New workbench windows start in Schematic. Saving a circuit stores its appearance in the archive. Older archives without that setting open in Schematic. Changing appearance marks the document edited and supports Undo and Redo while preserving live nets and scope acquisition. Pasting uses the destination workbench’s appearance.
- Add **CD4070** from **Chips** to place all four XOR gates and both supply pins in one part. In Physical DIP, the CD4070 has a cream body with a bold rounded black outline, a top notch and a pin-1 dot. The designation sits near the top, and each internal pin label aligns with its numbered tab. Inputs are green, outputs blue, and supply pins red. Pin order is 1–7 down the left and 14–8 down the right. In Schematic, the complete package shows separate XOR symbols U…A–D and the shared power unit U…E. Their pins retain the same wire and probe attachments when the appearance changes. Choose **CD4070 XOR Gate** to place individual schematic units the same way as for CD4071. The existing NE555 also supports the DIP renderer with its eight-pin layout. Imported drawings, separately placed chip units and other library parts keep their schematic appearance.
- Both views use the same rotation pivot, electrical terminal IDs, stored wire waypoints and junctions. Displayed wire paths follow the active pin coordinates, including at quarter-turn rotations. Scope probes keep their electrical attachments. As with schematic routing, an automatic route can cross nearby artwork or wires without creating an electrical connection.
- On 22 November 2026, the macOS Xcode suite passed all 141 tests after the CD4070 artwork correction. Coverage includes CD4070 pin order and XOR behaviour, grid-aligned DIP endpoints across four rotations, orthogonal wiring, live net and probe identity, archive reopen, and new and existing wire colours. The rebuilt native workbench displayed the schematic symbol with the green drawing default and the physical package with the black drawing default. The user approved the physical CD4070 screenshot on 22 November 2026. It is the visual reference for future physical DIP artwork.

- **CD4510** now uses the approved CD4070 artwork in Physical DIP. Pins 1-8 run down the left and 16-9 down the right. The body matches the CD4070 width. The carry pins use active-low overbars, and pin 10 is labelled U/D. Labels and colours use the existing component pins, verified against the [TI CD4510B datasheet](https://www.ti.com/lit/ds/symlink/cd4510b.pdf). The macOS suite passed all 143 tests on 22 November 2026, including pin order, grid alignment, connected movement and rotation, scope probe attachment, and counting through physical pins. The CD4510 screenshot is ready for review.

- **CD4511** uses the 16-pin DIP artwork in Physical DIP and retains its schematic symbol in Schematic. The decoder's wired segment outputs continue to drive the display across appearance changes and archive reopen.
- **MAN74A** uses a labelled seven-segment schematic symbol with segment pins on the left and common cathodes below. Physical DIP shows a dark red display face. **MAN72A** uses a labelled common-anode schematic symbol and a dark physical face with red segments. Segment illumination follows the wired segment and common-pin states.

- Physical DIP appearance also draws axial resistors, 1N4148 diodes and capacitors. Resistor bands and capacitor markings follow edited values. Values without an exact band or small-capacitor body code retain their numeric labels. The diode stripe marks pin 1 (cathode), and the polarized capacitor stripe marks pin 2 (negative). The printed 16 V capacitor marking is artwork only.
- Transistor designations share a top-down TO-92 package view with numbered contacts and designation-specific terminal labels. Connections follow the existing physical pin numbers when switching views or rotating. Designation changes that would alter the terminal layout or schematic symbol are disabled for wired parts and parts with imported graphics. The library transistor schematic artwork depends on the locally installed KiCad symbols.

### Workbench wire colours

- The wiring strip palette offers Black, Grey, Brown, Red, Orange, Yellow, Green, Blue and Violet in that order. New hand-drawn wires default to Green in Schematic and Black in Physical DIP. The palette remembers a chosen drawing colour per appearance within the window. Archives without wire colour and generated KiCad wires use Green.
- Click a wire segment or select a wire in the Wire List, then use the same palette to recolour that wire. Right-click a wire segment or Wire List entry and choose **Wire Colour** to recolour it directly. Clear the selection to return to the new-wire colour. The drawing preview follows the new-wire colour. Junction dots use canvas foreground contrast, selection uses an accent outline, and Yellow has a dark edge for visibility.
- Circuit JSON stores each wire colour. Colours persist through moves, rerouting, duplication, and Undo/Redo. When a new branch splits an existing wire, the two existing pieces keep their colour and the branch uses the drawing colour. Recolouring and its Undo/Redo preserve net identity, running signals, probe assignments and scope history.
- On 22 November 2026, all 138 macOS Xcode tests passed, including legacy archive decoding, colour save/reopen, split and move, and live scope continuity during recolouring. Native checks confirmed the palette and swatch, drawing in Yellow, recolouring a selected wire Grey, and junction contrast on the light canvas.

### LED_D3.0mm

- Add **LED_D3.0mm** from **Sources and Indicators**. The two-pin red LED uses cathode on pin 1 and anode on pin 2. Wire the anode to a driver through a current-limiting resistor and the cathode to GND for an active-HIGH indicator.
- The supported DC model uses a nominal 1.8 V forward knee and 20 Ω slope resistance. The symbol glows for forward current in supported DC networks. Colour, thermal effects, and reverse breakdown are outside this model.
- KiCad import accepts `Device:LED` with the exact `LED_THT:LED_D3.0mm` footprint. The regular Logic LED remains available as a separate one-pin indicator.

### CXO_DIP8 crystal oscillator

- Add **Oscillator (CXO-DIP8)** from **Sources and Indicators**. The default for a new placement is 1 Hz. Right-click the symbol, choose **Set Frequency…**, then select a preset or enter a value in Hz or kHz within 0.1 Hz–100 kHz. The configured value persists through Save/Open, Undo/Redo and duplication. Previously saved and imported values can remain outside the range.
- Pin 1 is EN, pin 4 is GND, pin 5 is OUT and pin 8 is VCC. With valid power, EN HIGH or open runs the oscillator automatically. EN LOW makes OUT high impedance. In Explicit Power, wire VCC to +5 V and GND to ground.
- The oscillator is an ideal 50% duty-cycle digital source. At high frequencies the simulator can show **Clock behind** and advance more slowly than wall-clock time. The configured frequency is applied in simulated time. KiCad imports CXO_DIP8 at 1 MHz by default or uses a valid kHz/MHz value stated in the schematic.

### Workbench oscilloscope

- Open **View → Oscilloscope** or use the waveform button in the right strip. The separate resizable window can move between displays. Use **Dock in Workbench** to attach it below the canvas at a fixed height, or **Undock** to return it to a window.
- Select **Probe** (eyedropper) in the drawing toolbar and click a pin, junction or clearly identifiable wire. The workbench highlights the connected net on hover, assigns the lowest free channel from CH1 to CH4, and returns to Select. The status bar shows channel occupancy. Multiple probes can share one net.
- Click a numbered marker to move that channel, or right-click it to remove the probe. Moving keeps the channel number. When all four channels are occupied, the toolbar directs you to the existing markers. The original four channel menus are also available.
- Probes sample settled net values without adding connectivity. The marker follows its pin, junction or relative position along a wire route through pan, zoom and layout edits. A wire split preserves the attachment on the appropriate branch. If its wire is removed, the marker follows an endpoint on a single identifiable surviving net. It disconnects if the net disappears or splits ambiguously. Where separate wires overlap, choose a clear stretch.
- The workbench owns acquisition even while the scope window is closed. Reopening or docking preserves the capture and display settings during the session. Probe placements support Undo/Redo and persist in circuit archives. Older archives retain their existing probes, and archives without probes open with empty channels.
- The time window ranges from 1 ms to 60 s. Digital lanes use logic levels and distinguish X and Z. Probes on a supported NE555 capacitor timing node show sampled voltage with a selectable 0–2 V, 0–5 V or 0–10 V range.
- Freeze holds the current waveform while the circuit keeps running. Run starts a fresh acquisition, Clear discards the displayed history, and Rearm keeps the last completed capture until a new shot completes. The time window scrolls during Auto fallback and anchors to the trigger during a shot.
- Turn on **Cursors** and drag handles **A** and **B** across the shared time axis. Read each simulation timestamp, the absolute separation **Δt**, and **1/Δt**. Coincident cursors show an undefined reciprocal. The reciprocal equals waveform frequency when the handles span exactly one full period.
- The default cursors track their fractions of the visible window until moved or used with waveform navigation. Thereafter they retain their absolute timestamps through zoom, pan, and Fit Capture. Off-screen cursor handles indicate which side contains the timestamp. Cursor and navigation settings follow the scope when docked or undocked during the session.
- The full macOS Xcode suite passed with three new cursor tests covering timestamp mapping across widths, drag limits, all four channels, time-window changes, Freeze/Run, and coincident cursors. Native checks covered both handles, crossing and aligning them, docking, and changing the frozen time window.
- Acquisition records settled scheduled clock edges and NE555 integration points in separate 8,192-entry channel buffers. The plot redraws at up to 30 FPS and groups overlapping digital edges by screen column. Dense activity appears as a band, and sustained high event rates shorten the time retained in each buffer. The scope sees simulation events and settled states, with no visibility into physical glitches or propagation delays between them.
- Analogue traces can show the recognised ideal NE555 timing node and DC operating-point voltages in supported discrete networks. The display connects integration samples with straight lines. Fast changes between samples, including ideal monostable discharge, may appear rounded or be undersampled.
- The full macOS Xcode test suite passed with the scope enabled. New tests cover buffer wraparound and visible windows, clock-edge capture between redraws, continuous scrolling and manual freeze, probe lifecycle and archive round-trip, and NE555 timing-node voltage and edge timestamps.

### KiCad netlist import

- Choose **Import Circuit…** and select a native KiCad S-expression netlist. The preview lists component references and values, electrical nets and physical pins, and warnings for omitted parts or endpoints, invalid values and possible floating connections.
- **Replace Workbench** uses Explicit Power. **Add to Workbench** places an electrically separate circuit below the existing one, retaining its power mode. Both actions support Undo and Redo. Imported package units share a physical simulator component. Wired net names, imported references, component values and placement survive Save/Open.
- Import uses the standard library symbol identity and physical pin numbers. Unknown/custom symbols, invalid values and parts with unsupported connected pin numbers are omitted after preview. Resistor and capacitor values accept decimal or scientific notation and SI markings such as `4k7`, `100nF` and `2.2 µF`. Import adds the simulator's two supported rails for uniquely named global `+5V` and `GND` nets. Other names retain their connectivity and can be wired to supplies manually.
- Initial grid placement and orthogonal routing are editable with the workbench's existing layout and wiring controls. Complex nets can cross or overlap visually. Circuit connectivity is based on wire endpoints and junctions. KiCad XML, schematic images, oscillator modules and other generic two-pin LED footprints are outside this stage.

### Native KiCad schematic import

- Choose **Import Circuit…** and open a modern single-sheet `.kicad_sch`. The existing preview lists mapped parts, physical pins, nets and omissions before Add or Replace changes the workbench. Both options support Undo and Redo. The existing KiCad netlist path still uses grid placement and automatic routing.
- The importer reads embedded symbol definitions and uses the reference, value, unit, physical pin positions, rotation and mirror from the file. It resolves source connectivity before translating, uniformly scaling and projecting pin endpoints, wire vertices, junctions and annotations onto the Workbench grid. Orthogonal wire segments retain their source direction. Off-grid source geometry can shift slightly or visually overlap after projection. For diagonal source segments, the parser resolves the source connectivity first, then the preview warns that the drawing will use right-angle bends. Converted lines can overlap or cross other lines visually. Electrical connections use the original endpoints, junctions and label links. The importer distinguishes shared endpoints, explicit junctions and label attachments from crossings. Matching single-sheet label names join nets electrically across the page.
- The existing symbol allowlist and value parsers map supported CMOS devices, discrete parts, NE555, MAN74A/MAN72A and compatible 2-, 3- and 8-pin headers, the 2×8 IDC header (`Conn_02x08_Odd_Even`, odd pins left, even pins right) and `Oscillator:CXO_DIP8`. KiCad does not store the oscillator frequency, so it imports at 1 MHz with a warning unless the value contains one such as `32.768kHz`. The rotary encoder (`Device:RotaryEncoder_Switch`) uses named pads A/B/C/S1/S2 in both native schematic and netlist import. Unknown parts, incompatible units and invalid values are reported. Only placed units are shown, and units of one package share a simulator component. Standard `power:+5V` and `power:GND` symbols supply their nets at their original locations. Other power symbols can name nets without driving them.
- Imported components, wires, and simulator values are editable. Workbench JSON stores embedded graphics, rotations, reference/value fields, routes, label links, and no-connect markers. Scope channels can probe a supported physical pin or visible wire using the existing scope controls. Labels and sheet markers are source annotations and stay at their imported coordinates. Rename and re-export operations for KiCad files are outside this import workflow.
- Hierarchical sheets and labels, buses, hidden implicit power connections, simulation-excluded parts and unsupported graphics are reported. Artwork and fonts use the Workbench renderer. Simulation continues to follow the simulator’s existing digital and NE555 models.
- The local `Display_Module.kicad_sch` acceptance case imports all nine parts. Its 15 connected pin groups matched KiCad’s exported netlist. MAN74A pins 4 and 12 share the net on J1 pin 8, with no ground source in the file. Pin 9 retains its explicit no-connect marker. Tests cover split and unmarked crossings, explicit junctions, label-linked nets, mirrored and rotated pins, unsupported inputs, scope probes, archive round-trip, and netlist regression. The canonical macOS Xcode suite passed all 96 tests on 20 November 2026. Native checks confirmed preview, import, Save, Open, and attaching an oscilloscope probe to MAN74A pin 12 after reopening.

## 2. Project Structure

- `ChipSim.xcodeproj` — Xcode project
- `ChipSimApp.swift` — Application entry point
- `Interface/` — SwiftUI workbench, component library, symbols, editors, and circuit archives
- `Netlist/` — KiCad netlist, schematic and symbol parsing
- `SimulationCore/` — Logic states, nets, pins, engine, shared power validation, and components
- `ChipSimTests/` — Swift Testing suites, including `AdditionalCounterTests.swift`
- `SimulationCore/NE555Timing.swift` — Standard NE555 RC topology recognition and exact exponential timing
- `SimulationCore/Components/AdditionalCounters.swift` — CD4017, CD4026, CD4029, CD4516, and shared CD4518/CD4520 models

## 3. Implemented Components

| Component | Implemented behaviour |
|---|---|
| NE555 | Digital latch plus ideal RC astable/monostable timing, active-LOW RESET, open-collector DISCH |
| C_Polarized | Polarized capacitor, editable µF value; pin 1 positive / pin 2 negative |
| C_Small | Non-polarized capacitor, editable nF value |
| CD40106 | Six inverters with Schmitt hysteresis on recognised grounded and supply-coupled RC inputs, with digital inversion on digital inputs |
| CD4011 | Four NAND gates |
| CD4027 | Two JK flip-flops, rising-edge clocking, asynchronous SET/RESET |
| CD4060 | External-clock binary divider, falling-edge counting, asynchronous RESET |
| CD4051 | One bidirectional 8-channel switch |
| CD4052 | Two bidirectional 4-channel switches with shared selectors |
| CD4053 | Three bidirectional 2-channel switches with independent selectors |
| CD4081 | Four AND gates |
| CD4071 | Four two-input OR gates, with four-state logic and shared power |
| CD4510 | BCD up/down counter, preset, RESET, Carry In/Out, cascading |
| CD4017 | Decade counter, ten decoded outputs, clock inhibit, RESET, divide-by-ten carry |
| CD4026 | Decade counter, active-HIGH segment outputs, display enable, ungated c, carry |
| CD4516 | Four-bit binary up/down counter, parallel preset, RESET, Carry In/Out |
| CD4518 | Two independent BCD counters |
| CD4520 | Two independent four-bit binary counters |
| CD4511 | BCD latch/decoder/driver, latch enable, blanking, lamp test |
| CD4543 | BCD latch/decoder/driver, latch control, blanking, phase selection |
| MAN74A | Common-cathode digit with independently wired segments and decimal point |
| MAN72A | Common-anode digit with independently wired segments and left decimal point |
| 1N4148 | Simplified digital forward-conduction model |
| 2N3904 | Digital NPN low-side switch and limited grounded-emitter DC approximation |
| BC547B | onsemi BC547BG, digital NPN low-side switch and separate limited DC approximation |
| 2N3906 | onsemi PNP, ideal active-LOW digital high-side switch |
| R_Small | Resistor symbol, editable Ω/kΩ/MΩ value, weak digital signal transfer |

The component library includes single-row vertical 2.54 mm pin headers with 2, 3, or 8 independent contacts. KiCad import recognizes matching footprints on the corresponding `Connector:Conn_01xNN_Pin` or `Connector_Generic:Conn_01xNN` schematic symbols.

Sources and indicators include +5 V, GND, a graphical Logic Switch, a clickable 0/1 Logic Input, the configurable CXO-DIP8 oscillator, a Logic Pull-up, and a text-free LED with independently selectable red, green, orange, blue, or yellow colour.

The CD4518 and CD4520 count on a rising CLOCK with ENABLE HIGH, or a falling ENABLE with CLOCK LOW. Their units roll over at 10 and 16 respectively.

### Symbols and physical packages

- KiCad symbol directory: `/Applications/KiCad/KiCad.app/Contents/SharedSupport/symbols`.
- Datasheets determine simulation behaviour. Symbol libraries supply available drawing geometry and pin mappings.
- CD4026 and CD4516 were absent from the installed libraries. They use matching rectangular symbols with datasheet-based pinouts.
- Multi-unit placements share one underlying IC instance and package designator.
- Duplicate gate/counter units and duplicate power units within a package are prevented.
- CD4011/CD4071/CD4081 use A–D logic units and E power. CD4027/CD4518/CD4520 use A/B logic units and C power. CD40106 uses A–F logic units and G power.

### CD4029 presettable counter

- Add **CD4029** from the Counters library. In Explicit Power mode, connect pin 16 to +5 V and pin 8 to GND. An asserted PRESET ENABLE (1) loads JAM1–JAM4 (4, 12, 13, 3) into Q1–Q4 (6, 11, 14, 2). To initialize at zero, drive all JAM inputs LOW and assert PRESET ENABLE.
- Release PRESET ENABLE LOW to count on a rising CLOCK (15) with CARRY IN (5) held LOW. BINARY/DECADE (9) selects binary on HIGH and decade on LOW. UP/DOWN (10) selects up on HIGH and down on LOW. CARRY OUT (7) is LOW at the terminal count with CARRY IN LOW. For synchronous cascading, connect CARRY OUT to the next stage’s CARRY IN and share the clock.
- A preset can load any four-bit pattern. An enabled decade count from a possible value above nine makes all Q bits X. Workbench Save/Open retains the device and wiring. KiCad import accepts `4xxx:4029` and `4xxx_IEEE:4029` using physical pin numbers. [TI CD4029B datasheet](https://www.ti.com/lit/ds/symlink/cd4029b.pdf)

### Display connections

- MAN74A common-cathode pins are 4 and 12. Segments light with a LOW common and a HIGH segment input.
- MAN72A common-anode pins are 3 and 14. Segments light with a HIGH common and a LOW segment input.
- CD4543 PH LOW suits MAN74A. PH HIGH suits MAN72A.
- Displays respond to individual segment wires.

### Mechanical switch model

- **Source and terminal roles.** The [official KiCad Switch library](https://kicad.github.io/symbols/Switch)
  defines these as generic components. Pin positions and roles follow the installed
  KiCad 10 `Switch.kicad_sym` (library format 20251024), specifically the
  `SW_Push` and `SW_SPDT` symbol pin entries. The physical view is a generic
  top-view illustration with the same numbered attachment points. There is no
  manufacturer, part suffix, footprint, datasheet rating, or SPICE model for
  these designations.
- **Digital operation.** In both workbench power modes, a closed contact joins
  its two nets into one digital electrical island. Strong and weak drivers,
  contention, and high impedance use the existing net resolver. The open
  contact contributes no connection or drive. SW_Push joins 1 to 2 during a
  press and opens on release or cancellation. SW_SPDT starts connected 2–1
  and alternates between 2–1 and 2–3. Archives and clipboard copies preserve
  the maintained position. A push button reopens or pastes released.
- **Electrical limits.** Contacts are ideal open circuits or ideal shorts in
  the digital model. There are no numeric contact parameters or part ratings.
  This model omits contact resistance, leakage, bounce, switching transients,
  and break-before-make timing. External pull resistors use the existing
  weak-driver approximation in digital circuits. Their resistance does not
  set an analogue voltage or current in this path.
- **DC and timing.** The discrete DC solver uses fixed wire nets and has no
  switch stamps. A DC device region touching a mechanical switch terminal's
  wire net uses the digital fallback in either contact position, including
  when the shared net is a supply rail. Independent eligible regions can
  still solve. The existing global DC bypass for CD4051/52/53 remains in
  effect. NE555 timing topology recognition still uses fixed wires, so
  switched timing networks remain outside the supported RC model.
- **Verification fixtures.** Workbench tests use ideal +5 V and GND logic rails.
  They check both directions of push-button conduction, high impedance at rest,
  contention, and exact HIGH/LOW readings with an external 470 Ω pull-up or
  pull-down (the default resistor value, used in the digital approximation).
  They also cover KiCad pin mapping, rotation, archives, clipboard copies, and
  an independent DC LED branch with a switch present.

### SN74LS90, SN74LS92 and SN74LS93 ripple counters

The 74LS Series TTL family includes TI SN74LS90N, SN74LS92N and SN74LS93N
in top-view PDIP-14. The model follows [TI SDLS940A, revised March 1988](https://www.ti.com/lit/ds/symlink/sn74ls90.pdf).
Page 1 gives pinouts and cascade wiring. Pages 3–4 specify the control
truth tables, settled output sequences and clock polarity. Pages 8–9 give
the SN74LS electrical limits and page 10 shows the falling-edge relationship.

| Part | R0(1)/R0(2) | R9(1)/R9(2) | QA/QB/QC/QD | NC |
|---|---|---|---|---|
| SN74LS90N | 2/3 | 6/7 | 12/9/8/11 | 4, 13 |
| SN74LS92N | 6/7 | — | 12/11/9/8 | 2, 3, 4, 13 |
| SN74LS93N | 2/3 | — | 12/9/8/11 | 4, 6, 7, 13 |

All three use pin 14 CKA, pin 1 CKB, pin 5 VCC and pin 10 GND.
Clock A toggles QA and clock B steps its own ÷5, ÷6 or ÷8 sequence,
respectively. Connect QA to CKB and clock CKA for ÷10, ÷12 or ÷16.
In QD–QA bit order, the LS92 cascaded sequence is 0–5 then 8–13.
On the LS90, QD to CKA with the external clock on CKB produces the
bi-quinary sequence and a divide-by-ten square wave on QA. Both R0 inputs
HIGH reset to zero asynchronously. On the LS90, both R9 inputs HIGH set
the outputs to nine and take priority over R0. Drive at least one input of
each inactive control pair LOW. NC pins have no internal connection.

The simulator uses ideal digital HIGH/LOW drivers and the shared 5 V DC
interface. The guaranteed SN74LS input limits, VIL max 0.8 V and VIH min
2.0 V, are the solver-to-logic thresholds for solved input voltages. The
intervening region is X. The TI limits apply over the SN74LS recommended
4.75–5.25 V supply and 0–70 °C range. The workbench supplies ideal 5 V and
ground in Explicit Power mode and assumes valid supply in Automatic Power
mode. Temperature and supply variation are outside the model. Count state
starts with every legal package state after power loss or archive reopen.
A definite reset or preset establishes a known count. Floating or X
clocks break edge qualification. Resolved X and Z on control inputs
admit both binary levels. A known LOW masks the other input of its pair.
TTL floating-input bias, output voltage drop, input and output current,
fan-out, propagation delay, ripple glitches, minimum pulse widths and
setup time are omitted.

Validation fixtures use ideal logic sources with settled observations
after each half-cycle. At ideal 5 V, the expected control and sequence bits
match TI page 3 exactly. Separate DC-divider fixtures exercise the input
regions at 0.79, 0.81, 1.99 and 2.01 V (fixture voltage tolerance 1 µV).
The physical DIP and built-in schematic share pin numbers with the
`74xx:74LS90`, `74xx:74LS92` and `74xx:74LS93` KiCad netlist mappings
and existing Workbench archive format.

## 4. Workbench Features

- Searchable component library opened with **A**, with collapsible sections.
- Free component placement within a zoomable, pannable canvas.
- Dotted grid with snapping for component placement and wire bends.
- New components appear within the visible canvas. Crowded areas can produce overlaps.
- In Wire mode, click a pin to start, click the canvas to add snapped waypoints, and click a pin or existing wire to finish. The preview and completed route use horizontal and vertical segments and follow live pin positions during move, rotation, zoom and pan. Press **Esc** or click **Cancel** to discard the unfinished wire and its bends.
- Connecting to an existing wire creates a shared electrical junction and a green junction dot.
- Click an existing wire with no wire in progress to select it. The optional **Wire List** sidebar also supports wire selection and removal.
- Right-click components or wires to remove them. Delete removes a selected wire or selected components.
- Drag empty canvas to select components.
- Selected components highlight and rotate in 90° increments with **⌘R**.
- **⌘Z / ⇧⌘Z** undo and redo additions, layout edits, completed wiring, deletion, component settings, power mode, and clearing.
- Right-click configurable components to edit resistance, clock frequency, or LED colour.
- Existing manual Clock Source parts still accept positive numeric frequencies in Hz, kHz, or MHz, including fractional values.
- Clock edges are processed in bounded batches. Supported exact periodic edges with one deadline publish together before settling. Pending edges retain their deadlines when processing falls behind, and the Workbench displays a slowdown warning.
- A timed 32,768 Hz → CD4060 → CD4027 check produced approximately one output cycle per second.
- CXO-DIP8 is the library oscillator for new circuits. Previously placed manual Clock Source parts retain their controls.
- Labelled Open and Save buttons remain in the file bar. File menu commands act on the focused Workbench window and are disabled while its library, value editor, or file dialog is open.
- **File → Save… (⌘S)** saves a Workbench JSON file. **File → Open… (⌘O)** opens it. The Open picker also accepts older Workbench files with a non-JSON extension; file contents are validated before replacing the circuit.
- Files preserve components, package identities, positions, rotations, wires, junctions, switch states, resistance values, LED colours, clock frequencies, power mode, and component appearance.
- Manual Clock Source components reopen paused. Recognised, powered NE555 RC circuits start automatically when reopened. Archives store circuit configuration, not capacitor voltage or running sequential state.

## 5. Power and Logic Architecture

The engine supports LOW, HIGH, HIGH-Z, and UNDEFINED. UNDEFINED represents X.

### Power modes

- **Automatic Power** is the default for new circuits and assumes a 5 V supply.
- **Explicit Power** requires VDD connected to +5 V and VSS connected to GND.
- Shared power units are available in the library after placing a package's first logic unit.
- Every unit in a physical package shares its power state.
- Supply rails carry their own identity. An ordinary logic HIGH or LOW cannot substitute for a supply connection.
- Missing or incorrect supplies display an orange warning on affected units.
- Unpowered CMOS outputs drive X through the shared power-validation layer.

### CD4051/CD4052/CD4053 switching

The Workbench uses one rectangular symbol per package with all 16 physical pins, based on the [TI CD405xB datasheet](https://www.ti.com/lit/ds/symlink/cd4051b.pdf). INH HIGH opens every channel. A bank closes its selected channel only when INH is LOW and its selectors are definite. Unknown or floating controls leave the affected bank open.

Automatic Power assumes VDD at +5 V and VSS/VEE at ground. In Explicit Power, connect VDD (16) to +5 V, and VSS (8) and VEE (7) to GND. Invalid power opens every channel. A closed channel joins the two digital nets for driver resolution, including through cascaded switches. The model treats closed switches as ideal connections. Negative supplies, continuous voltages, on-resistance, leakage, and switching timing are outside the digital model.

### Power-loss lifecycle

The engine invokes the `powerDidFail()` hook when it first observes an unpowered chip. Sequential models use the hook to discard stored state and reset edge detectors where applicable.

Implemented for:

- CD4027
- CD4029
- CD4060
- CD4510
- CD4017
- CD4026
- CD4516
- CD4518
- CD4520
- CD4511 and CD4543
- NE555
- SN74LS90, SN74LS92 and SN74LS93

A powered input operation can establish state after restoration. Counters
and flip-flops use their supported reset, set, preset or clocked operations.
CD4027 toggle mode cannot resolve an unknown prior state. CD4511 and CD4543
recover by sampling BCD in transparent mode. In hold mode, powered output
overrides can drive the segments while the stored code remains unknown.

New files save the selected power mode. Older version-1 files reopen in Explicit Power mode, with gate supply wires migrated to a separate shared power unit.

### NE555 RC timing and capacitor values

- C_Polarized preserves the KiCad + marker, outlined positive plate and filled negative plate. Imported fill metadata follows the symbol when rotated. The rendering correction passed the full macOS Xcode suite.
- Add C_Polarized (default 10 µF) or C_Small (default 100 nF) from Discrete Components. Right-click → Set Capacitance… opens a text field in the component's fixed unit. Positive finite fractional values are accepted; zero, negative, non-finite and underflowing values are rejected. Values, kinds, wires, positions and rotations survive save/open; value edits support Undo/Redo.
- Standard astable wiring: RA from +5 V to DISCH (7), RB from DISCH to joined TRIG/THRES (2/6), and the timing capacitor from 2/6 to GND. For C_Polarized use pin 1 at 2/6 and pin 2 at GND. Connect RESET (4) HIGH. In Explicit Power mode also wire VCC (8) to +5 V and GND (1) to GND.
- Two-diode astable wiring: connect +5 V through 10 kΩ to the joined 1N4148 anodes. Connect one cathode to DISCH (7) and the other to the joined TRIG/THRES and timing capacitor. Place 100 kΩ across the diode to TRIG/THRES. The simulator uses a nominal 0.60 V forward knee and 50 Ω slope. Supported resistor ratios keep the charging diode conducting through the upper comparator threshold.
- Standard monostable wiring: join THRES/DISCH (6/7), connect R from +5 V to that node and C from that node to GND, and drive TRIG (2) externally. Assert RESET LOW once to establish a known idle state, then release it HIGH before triggering.
- Ideal 5 V RC integration uses the capacitor's exponential voltage and 1/3 and 2/3 supply thresholds. Steady-state astable HIGH time is ln(2)(RA+RB)C and LOW time ln(2)RB*C. Startup from a discharged capacitor has a longer first HIGH pulse: ln(3)(RA+RB)C. Monostable pulse width is ln(3)RC, assuming TRIG is released before timeout. Source: [TI NE555 datasheet](https://www.ti.com/lit/ds/symlink/ne555.pdf).
- Example tested: RA=10 kΩ, RB=20 kΩ, C=10 µF → startup HIGH ≈329.584 ms, steady HIGH ≈207.944 ms, LOW ≈138.629 ms, frequency ≈2.885 Hz. Monostable R=10 kΩ and C=10 µF gives ≈109.861 ms.
- The timing solver is separate from chip logic and shared power validation. It recognises the actual nets and R/C values, suppresses the legacy digital weak-drive resistor model only within a recognised timing network, and supplies comparator inputs to NE555. Every output edge settles downstream digital components, including edges between screen updates.
- Time advances in bounded batches alongside manual clock sources. Unprocessed time remains pending; the existing slowdown indicator reports when processing falls behind. No output pulses are deliberately skipped.

### Supply-coupled power-on reset and CD40106 hysteresis

- CD40106 inputs driven by an RC network use the typical datasheet thresholds at VDD = 5 V (TI SCHS097F): VP 2.9 V and VN 1.9 V. The output goes LOW at or above VP, HIGH at or below VN and holds its level in between. An analog input that starts between the thresholds gives X until it crosses one. Digital inputs are unchanged. Minimum and maximum thresholds are not modelled, and hysteresis memory is lost with power.
- `SupplyCoupledResetSystem` recognises exactly one polarized capacitor from +5 V to a node, one resistor from that node to ground, and the node feeding only CD40106 inputs. The capacitor starts discharged, the node steps to +5 V and decays as 5·exp(−t/RC). The simulator steps to the exact VN crossing, ln(5/1.9)·RC, about 0.9676 s for 1 s. Losing and restoring +5 V restarts the pulse, and editing the capacitor value keeps its charge.
- Extra loads on a supply-coupled reset node, a reversed reset capacitor or a second capacitor show a warning on the CD40106 and disable reset timing. Phase RC.2 separately supports the single-capacitor grounded debounce topology.
- Scope probes on the reset node show its voltage. Tests are in `SupplyCoupledResetTests.swift`.

### Discrete diode and transistor DC model

The onsemi 2N3904 uses TO-92 case 135AN, with pins 1 emitter, 2 base and 3 collector from left to right facing the flat side with leads down. The simulator uses two paths.

- **Digital** — A LOW base releases the collector. A HIGH base and LOW emitter drive it LOW. Other states drive X. A simple resistive pull-up and base-resistor stage uses this path, so its logic state does not imply a measured saturation voltage or base current.
- **Series digital** — Two onsemi 2N3904s with a direct, two-pin upper-emitter to lower-collector junction and the lower emitter held at GND can act as a series pull-down in the ideal 5 V digital model. A known LOW at the lower base opens the path, allowing the upper collector to release a resistive pull-up even when the upper base is HIGH and the junction floats. When both bases are HIGH, the existing digital model pulls LOW. Base levels come from settled nets, including rails selected by mechanical SPDTs. The regression fixture uses +5 V, an 820 Ω pull-up and two 10 kΩ base resistors. It checks all four logic combinations and an open switch throw. This path applies ideal cutoff and conduction, using no fitted electrical parameters or SPICE model. It does not calculate midpoint voltage, require a particular resistor value, or verify base drive, loading, saturation headroom or switching time. Junctions with extra connections and open or ambiguous base inputs retain the ordinary digital rules.
- **DC** — A connected region qualifies with a physical LED (LED3mm) or a combination of a 1N4148 and a supported NPN transistor. The discrete pass requires at most 32 nodes, compatible ideal 0 V/5 V drivers, emitters fixed at 0 V and a resistive path from every unknown node to an ideal driver. An ineligible region or failed solve retains digital evaluation. A CD4051 or another modeled CMOS analog switch bypasses the discrete DC pass. Mechanical contacts join digital nets, while regions touching mechanical switch terminals are excluded from the DC pass. A scope probe can show solved DC voltage. The solver classifies voltages at or below 0.8 V as LOW, at or above 2.0 V as HIGH, and those between as X.
- **DC approximation** — The base current uses a 0.68 V knee and a 50 Ω slope resistance, clipped at zero. The collector law blends 100 times the base current (dimensionless multiplier) with the positive collector-emitter voltage divided by 20 Ω. All four values are solver inputs with undocumented derivation. The static model bounds trial voltages to 0–5 V and omits leakage, reverse conduction, breakdown, capacitance, charge storage, switching time, temperature, self-heating and device-rating enforcement.

The [onsemi 2N3904/D datasheet, October 2024, Rev. 3, pp. 1–2](https://www.onsemi.com/pdf/datasheet/2n3904-d.pdf) specifies the following on-characteristics at 25 °C for pulses up to 300 µs at up to 2% duty cycle. The simulator uses static resistive fixtures at the same terminal operating points. Tests characterize the current implementation and keep the datasheet comparison separate.

| Condition | onsemi limit | ChipSim DC approximation |
| --- | --- | --- |
| 10 mA collector, 1 V collector-emitter | DC gain 100–300 | 80, below minimum |
| 10 mA collector, 1 mA base | VCE(sat) ≤ 0.20 V, VBE(sat) 0.65–0.85 V | 0.222 V and 0.730 V, with VCE above maximum |
| 50 mA collector, 5 mA base | VCE(sat) ≤ 0.30 V, VBE(sat) ≤ 0.95 V | 1.111 V and 0.930 V, with VCE above maximum |

The existing 5 V diode AND and two-transistor circuit is a separate integration fixture with 10 kΩ resistors. It lights the logic LED only when both inputs are HIGH.

### BC547B transistor designation

The Workbench's Transistor Properties offers **BC547B**, based on the onsemi **BC547BG** B-grade part with straight leads, TO-92 case 29, style 17. Pins are **1 collector, 2 base, 3 emitter**. Looking down onto the package with its flat edge nearest you, the physical view reads C–B–E from left to right. Facing the flat side with the leads down gives the same lead order. KiCad's `Transistor_BJT:BC547` C–B–E symbol imports as the B grade, as does an explicit `Transistor_BJT:BC547B` symbol. The symbol and package rotate with their existing numbered endpoints. Designation changes that would swap collector and emitter are blocked on wired parts and parts with imported symbol graphics. Existing 2N3904 archives retain their E–B–C pinout and default designation. [onsemi BC546/D, August 2021, Rev. 8, pp. 1–2 and ordering/package drawings](https://www.onsemi.com/pub/Collateral/BC546-D.PDF)

BC547B reuses the ideal digital switch and the DC eligibility and fallback above. Its limited DC approximation uses separate solver inputs. The dimensionless multiplier of 290 follows the typical B-grade gain at 2 mA and VCE = 5 V. The clipped base law uses an empirical 0.675 V knee and a 50 Ω slope chosen together to give about 0.675 V at that gain point and 0.700 V at 0.5 mA base drive. The 5 Ω collector slope is a fitting value that keeps both forced-gain-20 points below their voltage maxima. The model makes saturation voltage proportional to collector current at a fixed forced gain, so it cannot reproduce both typical saturation voltages with one slope.

| Condition at 25 °C | onsemi data | ChipSim DC approximation |
| --- | --- | --- |
| 2 mA collector, VCE = 5 V | Gain 200–450, typical 290. VBE(on) 0.55–0.70 V | Gain 289.4 and VBE 0.675 V. The circuit test uses 4.99 V with a 10 mV sense drop. |
| 10 mA collector, 0.5 mA base | VCE(sat) typical 0.09 V, maximum 0.25 V. VBE(sat) typical 0.70 V. | VCE 0.054 V and VBE 0.700 V |
| 100 mA collector, 5 mA base | VCE(sat) typical 0.20 V, maximum 0.60 V | VCE 0.537 V. This is a boundary check at the device's continuous current rating. |

These checks cover static grounded-emitter switching in eligible 0–5 V regions. The collector law overestimates typical gain at the 10 µA and 100 mA active-region datasheet points (about 290 vs 150 and 261 vs 180, respectively, at 5 V). Gain variation with current, reverse bias, leakage, breakdown, switching transients, thermal behavior and rating enforcement are outside the approximation. Use the model for basic switching experiments. Its numerical checks cover the listed bias points.

### 2N3906 transistor designation

The model represents the onsemi **2N3906**, unsuffixed straight-lead bulk part in **TO-92 case 29, style 1**. Pins are **1 emitter, 2 base, 3 collector** from left to right facing the flat side with the leads down. In ChipSim’s top-down TO-92 view the flat edge is nearest the viewer and the leads read E–B–C. The KiCad `Transistor_BJT:2N3906` symbol uses the same numbered roles and its emitter arrow points toward the base. See the pin and package drawings and ordering table. [onsemi 2N3906/D, February 2010, Rev. 4, pp. 1–3 and case drawing](https://www.onsemi.com/pdf/datasheet/2n3906-d.pdf)

Define VXY = VX − VY and take current entering a pin as positive. In forward conduction a PNP emitter is above its base, so VEB is positive and conventional current enters E and leaves B and C. In forward active operation the collector is below the base. In saturation both emitter–base and collector–base junctions are forward biased and the collector approaches the emitter voltage. ChipSim implements only the digital endpoints for an ideal HIGH emitter in its 0/5 V logic environment.

| Emitter | Base | Collector drive |
| --- | --- | --- |
| HIGH | HIGH | High impedance, representing cutoff |
| HIGH | LOW | Ideal HIGH, representing an asserted high-side switch |
| Any other input combination | | X |

With a pull-down from collector to ground, the digital switching fixture expects exactly HIGH → LOW → HIGH as the base changes LOW → HIGH → LOW. Additional fixtures check disconnected inputs and confirm that a physical LED on the collector does not produce an analog solution on that node. Use a Logic LED or logic probe to observe switching.

The existing DC solver requires an emitter fixed at 0 V and stamps NPN current from base and collector into the emitter. PNP active-region gain, base current and saturation voltage require a separate solver model and review. A region that touches the digital PNP collector stays on the digital path, so an asserted collector does not masquerade as a DC source for a physical LED. There are no fitted PNP analog inputs, leakage, breakdown, rating checks, capacitance, thermal effects or switching delays.

The following datasheet values are reference data only. On-characteristics use 25 °C ambient and pulses of at most 300 µs and 2% duty cycle. Voltage and current limits are expressed as magnitudes for the PNP device.

| Parameter | onsemi datasheet value |
| --- | --- |
| Absolute maximum voltage magnitudes | 40 V collector–emitter, 40 V collector–base, 5 V reverse emitter–base |
| Absolute maximum continuous collector current magnitude | 200 mA |
| DC gain at 10 mA collector current and 1 V collector–emitter magnitude | 100–300, dimensionless |
| Saturation at 10 mA collector and 1 mA base current magnitudes | Collector–emitter maximum 0.25 V, emitter–base 0.65–0.85 V |
| Saturation at 50 mA collector and 5 mA base current magnitudes | Collector–emitter maximum 0.40 V, emitter–base maximum 0.95 V |

## 6. Verification and Current Milestone

Phase 5E.2R verified checkpoint `eaef1c4258968bcfc282179b21f4c8e101e68880` on 30 November 2026. Local main and live GitHub main matched at entry. Native ARM64 Debug passed 357 tests across 63 suites and 682 executions, with zero failures or skips. All 342 accepted test identities and 445 accepted parameterized argument identities were preserved. The current suite contains 448 argument identities. The standard Release build contains ARM64 and Intel slices. See [Phase 5E.2R evidence](docs/history/PHASE_HISTORY.md#phase-5e2r--post-update-baseline-reconciliation).

On 25 November 2026, the macOS build and full Xcode suite passed 189 tests across 216 executions, with zero failures or skips. The suite covered clock sources and edge handling, navigation, axial markings and pin geometry, TO-92 pin mapping and rotation, archive compatibility, 2N3904 and BC547B switching and DC fixtures, 2N3906 digital switching and DC isolation, and all four input combinations of the diode–transistor AND fixture. The app icon was verified in the built bundle. The suite did not include a manual visual or pointer-interaction pass.

On 21 November 2026 the macOS build and full Xcode suite passed with the grid-aligned pin geometry. Added coverage checks the library’s pin identity and grid positions through all four rotations, the CD4510 and CD40106 pin mapping, zoomed hit targets from 25–400%, crossing and marker visibility, imported mirrored pin positions and coincident pin contacts, and preservation of explicit bends and electrical connections across move, rotation, save/open and undo. Native checks wired the reference symbols by mouse at 25%, added a junction at 400%, and verified marker changes and continued connectivity when rotating and dragging the inverter.

The CD4029 addition passed all 100 macOS Xcode tests on 20 November 2026. Coverage includes up/down rollover in both modes, asynchronous JAM, carry inhibit and cascading, floating controls, supply loss and recovery, KiCad import, and archive round-trip.

The macOS Xcode build and full test suite passed on 20 November 2026 after adding CD4071. The first integration run exposed missing support for its multi-arc KiCad outline; the symbol loader was extended and the rerun passed. The OR-gate symbol was also checked in the running Workbench. A subsequent full test run passed after restoring File menu commands and adaptive file controls. Saving, clearing, and reopening a circuit were verified through the native dialogs.

The capacitor/RC timing addition passed the full suite: 84 test case executions, zero failures. Native UI checks confirmed both KiCad symbols, µF/nF editors, rejection of zero, and saving/clearing/reopening 47 µF and 22 nF capacitors. One initial timing test incorrectly expected five downstream edges after advancing through six; its time interval was corrected. A later mixed-clock test exposed its reliance on wall time after advancing virtual time; the Workbench now accepts an optional test time source, and this regression uses a consistent deterministic clock. All tests passed. Xcode reported only skipped App Intents metadata extraction (no AppIntents dependency).

Coverage includes:

- Capacitor value validation, physical symbols, DC isolation, Undo/Redo, archive validation and round-trip, exponential charge curve, astable startup and steady-state durations, monostable timeout/reset/held trigger, R/C scaling, downstream counting, bounded time batches, power cycling, reversed polarity, unsupported wiring, and automatic Workbench oscillator restart on reopen.

- NE555 four-state controls, reset/trigger priority, latch retention, discharge and weak pull-up, power-loss invalidation/restoration, incorrect rail provenance, downstream X, Automatic Power, KiCad symbol pins, and archive round-trip.

- Logic states, net resolution, gates, and clock-edge detection.
- CD4071 physical pin mapping, all four gates with LOW/HIGH/X/HIGH-Z inputs, shared package allocation, KiCad symbols, Explicit and Automatic Power, downstream propagation, supply-loss Undo, and save/reopen.
- CD4510 controls, power-loss invalidation, reset and BCD preset recovery, high-clock restoration, carry behaviour, and synchronous cascading in both power modes.
- CD4027 state loss, restoration with CLK already HIGH, downstream X propagation, and Automatic Power.
- Shared package allocation, power units, supply validation, Undo, and older-file migration.
- CD4511/CD4543 supply-loss invalidation, transparent recovery, hold, output overrides, invalid BCD blanking, wired seven-segment displays and downstream X.
- MAN72A polarity, symbol pin mapping, CD4543 integration, and save/reopen.
- New counter rollover, inhibit/enable behaviour, preset, RESET, carry cascading, power loss, symbols, and archive integration.
- CD4051/CD4052/CD4053 selector combinations, inhibit, floating controls, two-way propagation, switch cascades, contention, weak pulls, power loss and restoration, symbol pin mapping, and Workbench save/reopen.

Live Workbench checks have verified wiring previews and bends, wire deletion, Undo/Redo shortcuts, placement after scrolling, junctions, file reopening, separate power symbols, and the CD4026 library entry and rendered symbol.

Previous project notes record successful builds and launches on both the work and home Macs. The latest features have been tested on the current development Mac; their latest home-Mac build has not been independently confirmed.

Check commit and push status before switching Macs.

## 7. Known Limitations and Next Development Tasks

- Detailed Phase 4–5 history, including the Phase 5A–5E clock-history, performance and scheduling work, is in docs/history/PHASE_HISTORY.md.
- Phases 4B.1–4B.3 cover unknown and floating controls on CD4510,
  CD4516, CD4029 and CD4060. Phase 4C.1 covers CD4017 and CD4026.
  Phase 4C.2 covers CD4518 and CD4520. Phase 4D covers CD4027 JK
  flip-flop control uncertainty. Phase 4E covers CD4511 and CD4543
  display latch and output-control uncertainty. Phase 4F covers SN74LS90,
  SN74LS92 and SN74LS93 asynchronous reset and preset uncertainty.
- Phase 5B and 5D include receiver-local X/Z clock histories for the migrated models. Phase 5E.3a groups supported exact periodic deadlines in the Workbench. Phase 5C cross-device lifecycle work is deferred.
- Phase 6 reviews simulation convergence and feedback loops.
- RC simulation covers the NE555 timing networks described above, the supply-coupled CD40106 power-on reset network and grounded RC nodes for the oscilloscope and CD40106 inputs. Arbitrary RC networks, multiple capacitors on a timing node, extra timing-node loads, leakage, ESR, tolerances, saturation voltage and general analog node voltages are outside these ideal models. Unsupported NE555 timing wiring produces a warning and X unless RESET is asserted. Unsupported CD40106 reset wiring produces a warning and falls back to digital input evaluation.
- Leave CONT open or bypass it to GND with a capacitor. Externally driven control voltages remain unsupported and produce X unless RESET is asserted. C_Small may be reversed; reversed C_Polarized timing capacitors are rejected. Timing resistor supply and capacitor reference connections require actual +5 V/GND rail sources, even in Automatic Power mode.
- Recognised timing capacitors start at 0 V after circuit rewiring/reopening or power restoration; retained real-world charge is not modelled. Value edits preserve the current ideal voltage. Recognised timing-node voltages are available to scope probes. General analog pin readings are outside these models. Capacitors otherwise remain open circuits in digital simulation.
- CD4060 supports an external digital clock. Its RC/crystal oscillator circuitry is not simulated.
- CD40106 applies typical Schmitt thresholds (VP 2.9 V, VN 1.9 V) to inputs driven by a recognised supply-coupled reset or grounded RC network. Digital inputs are plain inversion, and minimum/maximum thresholds are not modelled.
- The discrete DC operating-point model covers mixed diode and grounded-emitter transistor networks. General analog analysis, propagation delays, leakage, and back-powering remain future work.
- Automatic supply voltage is currently fixed at 5 V.
- High requested clock rates can exceed real-time processing capacity in larger circuits.
- Phase 7 builds and verifies the complete 12/24-hour clock incrementally against the reference KiCad schematic.
- RC.4 provides manually accepted rotary encoder emulation for bench fixtures. Integration into the six-digit clock remains open.
- Expand the KiCad symbol allowlist and use the shared import topology for future schematic-image inputs.
- Track user-reported editing and simulation issues as circuits become more complex.

The reference schematic is `/Users/mark.adams/Downloads/24_12_hour_clock_project/24_12_hour_clock_project.kicad_sch`. Its oscillator/divider chain, six CD4510 counters, and 12/24-hour rollover logic provide an integration target.

## 8. Development Workflow

In the RN.3 worktree, open `ChipSim.xcodeproj` and select the shared
`ChipSim` scheme. For a native command-line build from that worktree:

```bash
arch -arm64 xcodebuild -project ChipSim.xcodeproj -scheme ChipSim \
  -configuration Debug -destination 'platform=macOS,arch=arm64' build
```

For normal development in the primary WORK checkout:

```bash
cd ~/Documents/GitHub/CMOS_Hardware_Simulator
git pull
```

Check the working tree before pulling if local edits are present.

After completing changes, when committing and pushing is requested:

```bash
git add .
git commit -m "Describe changes"
git push
```

Push changes before switching computers and pull before editing on the other Mac.

## 9. Handoff Notes

The Phase 4–5 verification logs, benchmarks and architecture-stop notes are in [docs/history/PHASE_HISTORY.md](docs/history/PHASE_HISTORY.md). Append new phase logs there and keep this file a summary of current behaviour, limits and the next task.

### Phase 5D and Phase 5E.2 checkpoint

The owner authorized publication of the accepted counter implementations, their regression tests, and the isolated logical-time foundation. The Phase 5D.3 Release exceptions remain in effect. Phase 5D.4 timing acceptance and the Phase 5D.5 larger real-time target remain open. Phase 5C lifecycle work remains deferred. The latest scheduler verification below records the restart point.

**Phase 5E.3a — Simultaneous periodic event grouping, processed-time ownership and edit barriers**

Supported exact periodic sources publish coincident changes together before settling. Workbench processes deadlines at the inclusive horizon and applies active edits at the processed frontier. Pending later deadlines keep their original time. The two RC models keep Double timing and settle before periodic publication at a shared target. Unsupported legacy rate or epoch combinations retain indexed Double scheduling and single-source delivery.

Native ARM64 Debug passed 364 tests across 64 suites and 692 executions, with zero failures or skips. All 357 baseline tests and 448 argument identities are preserved. The standard universal Release application built ARM64 and Intel slices with the approved macOS 27.0 deployment target. Details are in [Phase 5E.3a](docs/history/PHASE_HISTORY.md#phase-5e3a--simultaneous-periodic-event-grouping-processed-time-ownership-and-edit-barriers). General mixed-domain exact timing, Phase 5C lifecycle work and the open Phase 5D performance requirements remain outstanding.

### Clock integration track (30 November 2026)

- Supply-coupled power-on reset, CD40106 hysteresis, the 2×8 IDC header and CXO_DIP8 import are implemented and covered by tests (see section 5 and Native KiCad schematic import).
- Open: rotary encoder SW1 import and emulation, debounce RC networks, and future frequency-ownership work. Workbench remains the source of persisted frequency metadata.

### Phase 5E.3b — Scheduler acceptance and performance verification

**Formal acceptance remains open.** WORK main and live GitHub main matched `010d9b4be46e089598955afcd86e40707028bcaa` at entry. The Phase 5E.3a scheduler and incoming presettable-counter test correction were preserved. Native ARM64 Debug passed 364 tests, 64 suites and 692 executions, with zero failures or skips and all 453 parameterized argument identities preserved. Universal Release built ARM64 and Intel. The test target uses macOS 27.0. Both Release app slices advertise a macOS 14.0 minimum.

The independent oracle matched all 428 exact deliveries in 200 groups in both arm orders. Two additional counterexamples strand work at the requested horizon. An exact deadline can be blocked by its rounded presentation timestamp. An ineligible exact event can also block an eligible legacy event with the same projected time. A live rewiring witness shows the stranded exact edge later advancing a counter on the new wiring.

Release timings exceeded the 5% limit in both orders for single-source, scoped single-source, independent-source and legacy fallback workloads. Equivalent wired and mixed RC fixtures remained within 5%. The two-display fixture ran at 1.075–1.099× real time. The larger fixture remained at 0.504–0.513×. Prior Phase 5D.3 exceptions, Phase 5D.4 timing acceptance, Phase 5D.5 real-time work and Phase 5C deferral retain their recorded status.

**Restart point** — Resolve the horizon, mixed-source eligibility and active-edit witnesses in a focused correctness pass. Re-run the directed traces, then remeasure the confirmed scheduler overhead in a narrowly scoped Phase 5E.3c. Keep existing RC-first ordering and resolve the app deployment target separately. Phase 5E.4 has not started. See [Phase 5E.3b verification](docs/history/PHASE_HISTORY.md#phase-5e3b--scheduler-acceptance-and-performance-verification) for evidence and the acceptance matrix.

### Phase 5E.3b.1 — Scheduler correctness corrections

**The directed correctness requirements pass. Performance acceptance remains open.** At `010d9b4be46e089598955afcd86e40707028bcaa`, the retained witnesses reproduced the exact horizon stall, mixed exact/legacy obstruction and CD4017 replay after rewiring. The corrected scheduler admits events on their respective time axes, selects each domain's eligible minimum and delivers exact groups without a rounded timestamp veto. The active edit barrier drains due work on the original topology and rejects edits while a budget leaves due work outstanding. Equivalent rebuilds and future deadlines preserve their pending identities.

Native ARM64 Debug passed 372 tests across 64 suites and 703 executions, with zero failures or skips. All 364 baseline tests and 453 argument identities remain. The independent reference again matched 428 deliveries in 200 groups in both arm orders. Universal Release built ARM64 and Intel. Deployment targets remain as configured.

The existing RC-first ordering, derived propagation and scope acquisition passed the directed checks. General exact mixed-domain timing remains deferred. The targeted performance sanity check does not close the Phase 5E.3b performance findings. Phase 5D exceptions and outstanding requirements and the Phase 5C deferral remain in effect.

**Restart point** — Await authorization for narrowly scoped Phase 5E.3c performance work against this corrected baseline. Start with the measured frontier and source selection costs. Phase 5E.3c and Phase 5E.4 have not started. See [the detailed verification](docs/history/PHASE_HISTORY.md#phase-5e3b1--scheduler-correctness-corrections).

### Phase 5E.3c — Targeted scheduler performance

At the corrected local `010d9b4` baseline, native ARM64 Debug reproduced 372 tests, 64 suites and 703 executions. The standalone frontier and selection optimizations produced repeatable gains and were retained. The independent integral-deadline shortcut passed the rational oracle and showed no repeatable speedup. Production deadline advancement remains unchanged.

With the retained work combined, matched ARM64 Release median elapsed times fell 52.6–53.1% for legacy fallback, 22.2–23.1% for independent clocks and 16.5–18.7% for four tied clocks. The wired CD4060/CD4027 and mixed RC workloads remained within 2.5% of the corrected baseline. Event, group and settle counts matched. Formal performance acceptance across the earlier matrix remains open.

The combined native Debug run passed 373 tests across 64 suites and 704 executions with zero failures or skips. All 372 prior test identities and 459 argument identities were preserved. Universal Release succeeded. Live GitHub main had advanced to `88627e4` with separate supply-coupled reset changes. Phase 5E.3c was verified against the requested local baseline. Before installation, canonical main independently advanced to `88627e4`. The optimized scheduler and those reset changes were then verified together. The updated checkout passed 375 tests, 64 suites and 706 executions, with all 459 argument identities and zero failures or skips. Universal Release succeeded on this checkout as well. No commit or push was made.

**Restart point** — Preserve the verified local scheduler changes and the reset update at `88627e4`. Await further direction for broader performance acceptance and remaining timing work. The Phase 5D requirements and Phase 5C deferral remain in effect. Phase 5E.4 has not started. See [Phase 5E.3c verification](docs/history/PHASE_HISTORY.md#phase-5e3c--targeted-scheduler-performance).

### Phase 5E.3d — Final periodic scheduler performance acceptance

**Scheduler correctness and native regression pass. Historical performance acceptance remains open.** Local and live GitHub main matched `88627e4`. The complete native ARM64 Debug run preserved 375 tests, 64 suites and all 459 argument identities across 706 executions, with zero failures or skips. Universal Release built ARM64 and Intel. Both app slices still advertise macOS 14.0 while the test target uses 27.0.

The 720-trial matrix against `eaef1c4` found repeatable Release failures in standalone, scoped standalone, independent-source and legacy workloads. In Debug those four and scoped mixed RC failed. The Release divider and Debug unscoped mixed RC are inconclusive. The four tied-source configurations remain non-equivalent because the current scheduler delivers complete atomic groups.

The Release divider ran at 2.916–3.052× real time. The two-display fixture ran at 1.090–1.118× across scope configurations. The larger fixture remained at 0.502–0.516×. Phase 5D exceptions and open requirements, the deployment investigation and Phase 5C deferral retain their existing status.

**Restart point** — Await an owner decision on the remaining scheduler performance requirements. Correctness does not require another scheduler change before Phase 5E.4, but the historical performance gate has not passed. No scheduler or model changes were made in this phase. Phase 5E.4 has not started. See [Phase 5E.3d verification](docs/history/PHASE_HISTORY.md#phase-5e3d--final-periodic-scheduler-performance-acceptance).

## Phase 5E.3 — Owner-approved checkpoint

The owner approved retaining the verified periodic scheduler and
deferred its outstanding performance requirements to Phase 6. The
historical 5% requirement remains in force. The Phase 5E.3d failures
and inconclusive results retain their recorded classifications. No
performance waiver or acceptance pass was granted.

The approved checkpoint includes the scheduler, its regression
coverage and verification history. The incoming HOME supply-coupled
reset changes at `88627e4` are included through the parent commit.
Source checksums matched the tested snapshot. Native ARM64 Debug
passed 375 tests across 64 suites and 706 executions. All 459
parameterized argument identities were preserved, with zero failures
or skips. Standard Release built ARM64 and Intel.

Phase 5C and Phase 5D requirements, the larger-circuit real-time
target and the macOS deployment-target investigation remain open
as previously recorded. Phase 5E.4 awaits separate owner instruction.

### Functional recovery checkpoint — Archived CD4510 startup

The original `12-24_Clock.json` and `2_counter_Circuit.json` reproduced two startup regressions. At `06bb45b`, provisional preset enable made the hours-units count indeterminate. At `5fd69b1`, initial derived carry establishment was interpreted as a possible clock edge and made seconds tens indeterminate. On archive open, CD4510 now establishes its initial drives before observing the settled preset and clock levels. Genuine operating X/Z behavior remains covered.

Both unchanged owner archives passed the 21-test targeted run. The six-digit clock passed counter and display checks from 00:00:00 through 00:02:02. The two-digit circuit passed through 99→00. The full native ARM64 Debug run passed 398 tests across 69 suites and 729 executions, preserving all 396 previous test and 459 parameterized argument identities with zero failures or skips.

The owner manually confirmed that both circuits initialize at zero, the two-digit circuit counts 00–99, and the six-digit clock counts 00–59 seconds and increments minutes on rollover. Minutes-to-hours carry and 12/24-hour rollover verification remain outstanding. Other outstanding work and deferrals remain in force.
