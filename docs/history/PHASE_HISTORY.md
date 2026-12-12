# Phase history and verification logs

Moved out of `PROJECT_STATUS.md` on 30 November 2026 so that file stays a current-state summary. Content is unchanged and in its original order, starting at the former section 9.

## WB.16A — Application appearance acceptance

The owner approved the visual design and passed 15 of 15 manual checks. The
native ARM64 Debug build and four focused automated checks passed, including
the disposable six-digit 1 Hz clock continuity check across Light, Dark, and
System. The preference is application-wide and stored in UserDefaults. System
follows macOS. Circuit state, archives, and approved artwork are independent
of the application preference.

The owner deferred WB.16B and WB.16C. A separate future Workbench task will
evaluate increasing wire strokes to approximately three points at 100% zoom.

## 9. Current Session / Handoff Notes

**Recorded baseline:** On 27 November 2026, the native arm64 macOS Debug build succeeded and all 209 tests passed across 41 suites at commit `0508b2b`. Coverage includes 74HC08 logic, SN74LS90/92/93 counters, mechanical switches, series transistor behaviour, and existing clock regressions.

### CD4510 Phase 1 verification on 27 November 2026

- The clean WORK Mac checkout at `af137a7` reproduced the `0508b2b` baseline
  with 209 passing tests across 41 suites and 273 executions including parameterized
  cases. The intervening commit changes only this status document.
- With the local Phase 1 changes, the native arm64 macOS Debug build succeeded
  in Xcode 27.2. The full suite passed 211 tests across 41 suites, with 278
  executions, zero failures, and zero skips. All 209 baseline test identities
  remained passing. The build emitted the existing App Intents metadata warning.
- The model follows the TI CD4510BE top-view PDIP-16 pinout, CD4510B timing
  diagram and truth table (Fig. 15, p. 3-253), and common-clock cascade
  description. Reset and preset are asynchronous and active HIGH. Counting
  uses a rising clock with active-LOW carry-in, and terminal carry is active
  LOW. [TI CD4510B datasheet, SCHS071B, July 2003](https://www.ti.com/lit/ds/symlink/cd4510b.pdf)
- In Explicit Power, invalid ideal +5 V or GND rails invalidate the count
  and clock history through the shared power hook. The engine drives the
  unpowered outputs X. On restoration, the first clock sample establishes
  the level. Q remains X until reset or a valid BCD preset. A HIGH carry-in
  still forces powered carry-out HIGH. Automatic Power assumes valid
  rails and can restore a chip previously invalidated in Explicit Power.
- Tests compare exact settled logic levels and counts with ideal rails and
  discrete clock transitions. They exercise missing and incorrect VDD,
  reset and preset recovery with clock already HIGH, and common-clock
  cascading through 00–99 in both directions and both registration
  orders in each power mode.
- Power-loss invalidation is a digital simulator convention. The model
  retains its initial zero for a fresh, powered instance and accepts BCD
  presets 0–9. Supply ramps, retention voltage, non-BCD preset sequences,
  propagation delays and physical ripple glitches are outside this check.
  Unknown controls and uncertain clock transitions remain separate work.
  The full six-digit reference clock was outside this verification.

During the 23 November native UI check, the rebuilt app opened successfully. The View menu switched from Schematic to Physical DIP and the drawing palette changed from Green to Black. In the frozen oscilloscope, dragging both cursor handles updated both timestamps, Δt and the reciprocal. This pass did not visually compare the five component symbols and physical faces or exercise right-click recolouring, probe placement, native Save/Open, or dragging and rotating wired parts by mouse. Those paths were reviewed in code and their underlying behaviour was covered where available by the automated suite.

### CD4060 Phase 2 verification on 27 November 2026

- The CD4060 model follows the TI CD4060BE top-view PDIP-16 pinout and
  description. Pin 11 accepts the external clock, active-HIGH RESET on
  pin 12 asynchronously clears all 14 stages, and the counter advances on
  falling clock edges. Pin 3 is Q14 (÷16,384).
  [TI CD4060B datasheet, SCHS049C, October 2003](https://www.ti.com/lit/ds/symlink/cd4060b.pdf)
- In Explicit Power, invalid +5 V (VDD, pin 16) or ground (VSS, pin 8)
  clears the stored count and clock history through the shared power hook.
  The engine drives the unpowered outputs X. After restoration the first
  clock sample establishes the level and the divider outputs stay X until
  a powered RESET HIGH. A fresh instance still starts with an unknown count.
  Automatic Power assumes valid ideal rails.
- Tests compare exact settled digital levels for missing VDD, logic LOW
  without GND rail identity, restoration at either clock level, and
  asynchronous reset recovery. They verify all ten exposed ratios through
  14-bit rollover in both power modes. The wired Explicit Power reference
  uses the Workbench clock scheduler with deterministic simulated time.
  At 32,768 Hz, CD4060 pin 3 supplies 2 Hz to the toggling CD4027. CD4027
  rising edges at 0.25 s and 2.25 s span two 1 Hz periods, with the
  intervening rise at 1.25 s. Timing is checked at exact half-cycle
  boundaries with ideal rails and unloaded outputs.
- Power-loss invalidation is a digital simulation convention. The model
  covers an ideal external clock, with oscillator analog behavior, supply
  ramps, physical ripple delays, uncertain-clock changes, wall-clock
  throughput, and the full reference clock outside this verification.
- The native arm64 macOS Debug build and full suite passed in Xcode 27.2.
  The Phase 1 baseline reproduced 211 tests across 41 suites (278
  executions). Phase 2 passed 214 tests across 42 suites (285 executions),
  with zero failures or skips and all 211 baseline identities preserved.
  Xcode emitted the existing App Intents metadata warning.

### CD4511/CD4543 Phase 3 verification on 27 November 2026

- The TI CD4511BE top-view PDIP-16 pinout and truth table (p. 3-258)
  specify LE (5) LOW for transparent operation and HIGH for hold. LT (3)
  LOW drives all segments HIGH and takes priority over BI (4) LOW,
  which drives them LOW. [TI CD4511B, SCHS072B, July 2003](https://www.ti.com/lit/ds/symlink/cd4511b.pdf)
- The TI CD4543BE top-view PDIP-16 pinout and truth table (p. 3-333)
  specify LD (1) HIGH for transparent operation and LOW for hold. BI (7)
  HIGH blanks the display. PH (6) HIGH inverts all output levels,
  including the blanked levels. Use PH LOW for common cathode and HIGH for
  common anode. [TI CD4543B, SCHS086D, April 2004](https://www.ti.com/lit/ds/symlink/cd4543b.pdf)
- Invalid VDD (16) or VSS (8) in Explicit Power clears the stored code
  through the shared power hook and drives all seven outputs X. A fresh
  latch starts unknown. Restoring power in hold leaves the stored code
  unknown. Powered blanking and CD4511 lamp test still drive definite
  levels. Releasing either override in hold exposes the unknown state.
  Powered transparent operation samples the inputs, which hold retains.
  Definite BCD codes 10–15 still decode to blank and can be retained.
- The engine fixtures compare exact settled logic levels with ideal +5 V
  and GND. They cover both power modes, missing VDD, VSS without ground
  identity, recovery in hold and transparent modes, control priority,
  both CD4543 phases, MAN74A and MAN72A segment inputs and illumination,
  and propagation of X through a separately powered CD40106 inverter.
- The WORK Mac native arm64 macOS Debug build and full Xcode 27.2 suite
  passed on a copy of the local working tree. The pre-change run reproduced
  all 214 Phase 2 identities across 42 suites (285 executions). Phase 3
  passed 217 tests across 43 suites (294 executions), with zero failures
  or skips and all 214 baseline identities passing. Xcode emitted the
  existing App Intents metadata warning.
- This digital model omits supply ramps, retention voltage, propagation
  delays, setup and hold timing, display current and LCD backplane effects.
  Uncertain-control semantics are Phase 4 work. This phase used automated
  wired fixtures and left manual UI and full reference-clock checks for
  later verification.

### CD4510/CD4516 Phase 4B.1 verification on 27 November 2026

- The TI CD4510BE and CD4516BE top-view PDIP-16 pinout, truth table and
  figures 15–16 specify asynchronous active-HIGH RESET before active-HIGH
  PE, then counting on a rising CLOCK with active-LOW CI. Direction HIGH
  counts up. The model uses active-LOW CO at the direction's terminal count
  with CI LOW and samples the settled carry from before the edge in a
  common-clock cascade. [TI SCHS071B, July 2003](https://www.ti.com/lit/ds/symlink/cd4516b.pdf)
- Each counter stores whole-count candidates (up to 10 for CD4510 and 16
  for CD4516). Each resolved X or Z control or preset bit admits both
  levels. Q bits report consensus independently. Carry uses the resulting
  count and the CI and direction values from the same branch. Identical
  control samples retain that carry through repeated settling without
  counting again. Definite non-BCD CD4510 presets still hold the previous
  count. For a partial preset, each invalid completion also contributes
  the held count.
- Fresh CD4510 starts at zero and fresh CD4516 starts unknown. Invalid
  Explicit Power clears the stored certainty and clock history. Automatic
  Power assumes ideal rails. Restoring power with CLOCK already HIGH
  establishes the clock level. RESET and valid presets recover known counts.
- Tests compare exact digital levels with ideal +5 V and GND or Automatic
  Power, including both X and Z, the Phase 4A audit cases, ambiguous
  controls and partial presets, recovery of known bits, weak pull
  resolution, power loss and restoration, and repeated settling.
  Common-clock tests cover both count directions and component registration
  orders in both power modes. Two existing CD4510 fixtures now explicitly
  establish inactive controls or reset after wiring.
- The WORK Mac native arm64 macOS Debug build and full Xcode 27.2 suite
  passed on a copy of the local working tree. Phase 4A reproduced 217 tests
  in 43 suites (294 executions). Phase 4B.1 passed 222 tests in 44 suites
  (312 executions), with zero failures or skips. All 217 baseline test
  identities passed, including the existing clock regressions. Xcode
  emitted the existing App Intents metadata warning.
- The ideal digital model treats distinct receiver inputs independently,
  even when they share an uncertain net. Across effective control changes
  or another edge, the candidate set retains whole counts and drops the
  prior association between counts and sampled control values. Downstream
  components see only the settled pin consensus. These limits can produce
  additional X readings in correlated circuits. Propagation delays and
  analogue timing are outside the model. Uncertain clock transitions
  retain the existing edge qualification and are deferred to Phase 5.

### CD4029 Phase 4B.2 verification on 27 November 2026

- The TI CD4029BE top-view PDIP-16 pin diagram and description (page 1)
  specify asynchronous active-HIGH PRESET ENABLE, LOW CARRY IN to enable
  counting, LOW-to-HIGH CLOCK, HIGH binary select, HIGH up select, and
  active-LOW terminal carry. Figure 17 shows parallel clocking.
  [TI CD4029B datasheet, SCHS034C, October 2003](https://www.ti.com/lit/ds/symlink/cd4029b.pdf)
- The ideal digital model retains up to 16 whole-count candidates. X and Z
  at each resolved control or JAM receiver admit LOW and HIGH. Q bits
  drive their consensus. A possible preset loads every matching JAM value
  asynchronously. A possible normal branch holds or counts based on CI
  and the definite clock edge. Each branch calculates CO from its own
  count, mode, direction and CI. CI HIGH forces CO HIGH. Common-clock
  stages sample resolved pre-edge carry and consume the edge once.
- JAM accepts 0 through 15 in either mode. A held or newly preset non-BCD
  count keeps its Q bits, with uncertain CO in an enabled decade branch.
  If any enabled decade transition starts above nine, that branch contributes
  all 16 four-bit values and both carry levels. This covers mixed sets with
  valid and invalid decade transitions conservatively. Other branches
  still contribute their own outcomes.
- Fresh instances and invalid Explicit Power have no known count.
  Power loss clears clock history, so restoration with CLOCK already
  HIGH does not count. A definite preset can establish a new count.
  Automatic Power assumes ideal rails.
- Regressions exercise exact digital levels with ideal +5 V/GND or Automatic
  Power. Coverage includes X and Z controls and JAM, recovery, terminal
  carry, weak pulls and contention, invalid decade transitions, supply
  faults, and repeated settling. Common-clock cascades cover both modes,
  directions, registration orders and power modes. The existing
  preset-and-inhibit test adds an assertion for HIGH carry after the
  uncertain-CI rollover. The new ambiguous-PE edge fixture settles CLOCK
  LOW before changing PE and raising CLOCK together, isolating the concurrent
  preset and count branches from an earlier asynchronous preset.
- On the WORK Mac with Xcode 27.2, the native arm64 Debug build and full
  suite passed on a copy of the local working tree. Phase 4B.1 reproduced
  222 tests in 44 suites (312 executions). Phase 4B.2 passed 229 tests in
  45 suites (334 executions), with zero failures or skips. All 222 baseline
  test identities and their parameterised cases passed, including the
  clock regressions. The existing App Intents metadata warning remains.
  The clean baseline build also emitted Swift actor-isolation warnings
  from the earlier CD4510/CD4516 test suite.
- The model treats separate uncertain inputs independently and retains
  control/count association for carry only until an effective input change
  or another edge. Downstream stages receive settled pin consensus.
  Uncertain clock transitions remain Phase 5 work. Propagation delays,
  analogue timing and hardware behaviour outside the modeled counting
  sequences are outside this digital abstraction.

### CD4060 Phase 4B.3 verification on 27 November 2026

- TI's CD4060BE PDIP-16 top-view pinout and functional description specify
  14 counter stages, falling-edge counting on external clock pin 11,
  an asynchronous active-HIGH reset on pin 12, and Q14 on pin 3.
  Phase 4A identified that X or Z RESET discarded even a definite zero.
  The model now retains zero plus either the held counts or their successors
  on a definite falling edge. Definite HIGH clears to zero. Each divider
  output drives the consensus of whole-count candidates, preserving sparse
  correlations during later transitions. Resolved weak pulls can establish a
  definite RESET and conflicting strong drivers yield X.
  [TI CD4060B datasheet, SCHS049C, October 2003](https://www.ti.com/lit/ds/symlink/cd4060b.pdf)
- A singleton is a scalar with a masked increment. Partially uncertain
  states use sorted, merged inclusive ranges. Advancing shifts those ranges
  modulo 16,384, and optionally inserts zero. Consensus comes from range
  endpoints and the bit positions that vary within each range. Work scales
  with the number of ranges. A fully unknown sentinel needs no heap storage
  and stays invariant on hold, increment, or possible reset. Definite reset
  recovers zero after startup or power loss. The power hook clears clock
  history, so the first restored sample establishes a level. Repeated
  evaluation at a stationary clock cannot apply another count.
- On arm64 the candidate enum and the previous optional scalar both have a
  16-byte stride. Each stored range takes 16 bytes of element payload. The
  partial benchmark uses at most two live ranges (32 bytes of element
  payload). An alternating candidate pattern can require up to 8,192 ranges
  (128 KiB of element payload). An exact fixed bitset would cap the payload
  at 2 KiB and handle fragmentation better, at the cost of processing up to
  256 machine words per partial-state rotation and consensus. Ranges were
  chosen for the common singleton, sparse, and contiguous cases. These
  figures exclude array headers, spare capacity, temporary allocations and
  process memory.
- The native arm64 Debug build and complete Xcode 27.2 suite passed on the
  WORK Mac. The baseline was 229 tests in 45 suites (334 executions).
  Phase 4B.3 passed 232 tests in 45 suites (341 executions), with zero
  failures or skips. Xcode result identifiers confirm all 229 baseline
  tests and all 153 parameterised baseline cases remain. The existing
  supply-fault, ratio/rollover, and wired clock fixtures are unchanged.
  The CD4060 suite adds seven executions covering stationary X/Z RESET at
  zero and eight, reset and count branches at a falling edge, sparse
  consensus and recovery, candidate wrap/merge, X/Z clock samples under
  the existing edge policy, and resolved pulls and contention in both
  power modes. The wired Explicit Power regression still checks exact
  transitions for 32,768 Hz → 2 Hz on pin 3 → 1 Hz on the CD4027.
- The existing Swift actor-isolation warnings originate in the
  CD4510/CD4516 uncertainty test parameters. Separately, Xcode reports
  that App Intents metadata extraction was skipped because there is no
  framework dependency.

#### Phase 4B.3 wall-clock benchmark

Both versions used the same native arm64 Debug configuration and fixture
on the WORK Mac with Xcode 27.2 and parallel testing disabled. Each
workload used one warm-up and five measured runs. The table shows
monotonic wall time in milliseconds as median [minimum–maximum].
Timing excludes fixture creation and initial reset.

| Workload | Before (ms) | After (ms) | Median change |
| --- | ---: | ---: | ---: |
| Isolated, definite | 376.72 [373.54–378.32] | 393.57 [391.84–396.56] | +4.5% |
| Isolated, partially uncertain input schedule | 357.31 [356.86–358.00] | 567.63 [560.15–568.83] | +58.9% |
| Isolated, fully unknown | 353.60 [349.73–359.31] | 371.45 [370.64–372.25] | +5.0% |
| Wired CD4060 → CD4027 | 1,481.52 [1,465.44–1,509.68] | 1,467.86 [1,461.37–1,477.76] | −0.9% |

Each isolated run feeds 262,144 HIGH/LOW cycles directly into the model
(524,288 evaluates). The definite case starts at zero. The fully unknown
case starts fresh with RESET LOW. The partial case repeats 256-cycle blocks
with RESET HIGH on cycle 0, X on cycles 8–23 inclusive, and LOW otherwise
(zero-based). Both versions see the same inputs. The old version discarded
all state at the first X, which explains why the partial workload compares
different amounts of useful work. The definitive isolated path showed a
repeatable slowdown in this sample. The wired timing ranges overlap.
Caching divider output-pin lookups was also tried and dropped after it
increased the isolated definite median to 404.71 ms.

The wired workload uses the deterministic Explicit Power fixture and
services exactly one simulated second (65,536 half-period events) with
the virtual time source held fixed. Median host throughput was about
44,236 events/s before and 44,647 events/s after, or 0.675 and 0.681
simulated seconds per wall second. This measures a Debug build of the
whole clock circuit on this host. The simulated input and output remain
32,768 Hz, 2 Hz and 1 Hz regardless of host throughput. The benchmark
neither measures a Release build nor compares against a physical chip's
maximum switch rate. Oscillator analogue behavior, supply ramps and
ripple delays are outside this phase. Uncertain clock transitions remain
Phase 5 work.

### CD4017/CD4026 Phase 4C.1 verification on 28 November 2026

- The digital models follow the TI CD4017BE and CD4026BE top-view PDIP-16
  terminal diagrams. CD4017B clocking and carry follow SCHS027C (February
  2004), pp. 1–2, including the pin 13 clocking footnote and Fig. 2.
  CD4026B clocking, display gating, display-enable output, carry and ungated
  c follow SCHS031B (July 2003), pp. 1 and 3, Figs. 1 and 3.
  [TI CD4017B datasheet](https://www.ti.com/lit/ds/symlink/cd4017b.pdf) ·
  [TI CD4026B datasheet](https://www.ti.com/lit/ds/symlink/cd4026b.pdf)
- The Phase 4A audit found that X or Z reset discarded the entire count.
  Both chips now retain a bounded set of whole counts (0–9). An asserted
  reset selects zero and an X or Z reset adds zero to the ordinary outcome.
  Each decoded output and carry is driven by consensus. Carry is HIGH at
  counts 0–4. At stationary count 1 with X or Z reset, CD4017 Q0/Q1 are X
  and Q2–Q9 are LOW. With display enabled, CD4026 b/c are HIGH, g is LOW,
  and a/d/e/f are X. Both carries and ungated c are HIGH. DE LOW blanks
  all gated segments, including ones whose decoded values are X. DE OUT
  drives the resolved binary enable level or X when the input is X or Z.
- A LOW-to-HIGH CLOCK with stable LOW inhibit advances once. With stable
  X or Z inhibit it produces count-or-hold. A HIGH-to-LOW inhibit with
  CLOCK held HIGH also advances once. Each evaluation records the resolved
  pin samples, so repeated passes at the same levels consume no extra
  edges. Transitions through X/Z on clock-capable pins and samples where
  both clock-capable inputs change together have no qualified edge in this
  phase. Their timing and ordering are deferred to Phase 5. Candidate
  counts preserve correlations across outputs within a chip. Resolved X/Z
  carries no cross-pin or cross-chip correlation metadata.
- Explicit Power uses the existing ideal +5 V/GND supply validation.
  Automatic Power assumes valid supply. Fresh state and restoration after
  invalid supply start with all ten counts possible. The model uses settled
  logic levels and has no propagation, supply ramp, analogue input or
  timing tolerance parameters. Fixtures compare settled logic states
  exactly and exercise both power modes, weak pulls, strong contention,
  wired MAN74A outputs, and a carry-to-clock cascade in both registration
  orders.
- Native arm64 Debug build and the full Xcode 27.2 suite passed on the
  WORK Mac using a copy of the local working tree. Baseline: 232 tests,
  45 suites, 341 executions. Phase 4C.1: 236 tests, 46 suites, 351
  executions. Both runs had zero failures and zero skips. All 232 baseline
  test identities and 159 parameterized cases were retained. Baseline
  fixtures are unchanged. In the new resolved-reset fixture, the strong
  LOW driver is released before the weak HIGH pull recovers zero. An
  earlier run exposed the incorrect fixture expectation with both drivers
  active.
- Existing build warnings are the Swift actor-isolation diagnostics in
  the CD4510/CD4516 uncertainty test parameters on full compilation, and
  skipped App Intents metadata extraction without a framework dependency.

### CD4518/CD4520 Phase 4C.2 verification on 28 November 2026

- The TI CD4518BE and CD4520BE top-view PDIP-16 terminal diagram and
  truth table (SCHS076D, March 2004, p. 1) give CLOCK/ENABLE/RESET on
  pins 1/2/7 and 9/10/15, Q1–Q4 on 3–6 and 11–14 (LSB first),
  and shared VSS/VDD on 8/16. A rising CLOCK with ENABLE held HIGH
  or falling ENABLE with CLOCK held LOW increments the addressed half.
  TI specifies ripple cascading from Q4 to the next half's ENABLE
  with its CLOCK tied LOW.
  [TI CD4518B/CD4520B datasheet](https://www.ti.com/lit/ds/symlink/cd4518b.pdf#page=1)
- Each half stores its own whole-count candidates (0–9 or 0–15) and
  resolved CLOCK/ENABLE history. RESET HIGH asynchronously selects zero.
  Resolved RESET X or Z adds zero to the ordinary outcome. Each Q bit
  drives the consensus across candidates. The Phase 4A cases now give
  CD4518 {0,8} / X000 and CD4520 {0,15} / XXXX at a stationary clock.
  Releasing CD4520 RESET to LOW and counting once gives {0,1} / 000X.
- A clean rising CLOCK or falling ENABLE with its other input stable at
  X or Z retains both count and hold. Recording both input samples,
  including during reset, prevents repeated settling from consuming
  the same event. Phase 5 will address edges through X/Z and ordering
  when both clock-capable pins change in the same resolved sample.
  Receiver uncertainty carries no cross-pin or cross-package correlation.
- Shared Explicit Power validation uses ideal +5 V and GND. Invalid
  supplies invalidate both halves and drive X. Fresh and restored halves
  start with every count possible until controls constrain them.
  Automatic Power assumes ideal supply. The ideal digital model omits
  propagation and setup/hold timing, analogue thresholds, supply ramps
  and output loading.
- Wired engine fixtures compare exact settled logic levels with ideal
  rails or Automatic Power. They cover both halves, both rollovers,
  dominant reset, both definite edge mechanisms, stable X/Z gating,
  weak pulls, contention, repeated settling, invalid rails, restoration
  at either clock level, and Q4-to-ENABLE cascading in both registration
  orders. Existing fixtures were unchanged. The first run of the new
  reset fixture incorrectly expected the zero candidate to stay at zero
  after RESET release and a valid edge. The corrected fixture advances
  both candidates.
- The WORK Mac native arm64 Debug build and full Xcode 27.2 suite passed.
  Baseline on a copy of the original working tree: 236 tests, 46 suites,
  351 executions. Phase 4C.2 in the canonical checkout: 240 tests,
  47 suites, 367 executions. Both runs had zero failures and zero skips.
  The Xcode result bundles confirm all 236 baseline test identities and
  169 parameterized baseline executions still pass. Existing Swift
  actor-isolation and App Intents build warnings remain.

### CD4027 Phase 4D verification on 28 November 2026

- The model follows the Texas Instruments CD4027BE top-view PDIP-16
  terminal diagram and function table in SCHS032D (July 2021), §§5 and
  8.2. Unit A uses Q/Q̅/CLK/RESET/K/J/SET on 1–7. Unit B uses the
  same order on 15–9. Both share VSS on 8 and VDD on 16.
  [TI CD4027B datasheet](https://www.ti.com/lit/ds/symlink/cd4027b.pdf#page=9)
- Each unit stores a set of at most three correlated (Q, Q̅) pairs
  and its own clock history. The valid pairs are (LOW, HIGH),
  (HIGH, LOW), and (HIGH, HIGH). Asserted asynchronous controls take
  priority. The resolved X and Z input levels each admit both binary
  possibilities. Each output drives the consensus across candidates.
  SET HIGH with RESET X/Z produces (HIGH, X). RESET HIGH with SET X/Z
  produces (X, HIGH).
- Releasing one of two asserted controls leaves the other in command.
  A possible simultaneous release of both asserted controls admits
  either normal state, including when a rising clock is observed in
  that sample. With both asynchronous controls inactive, JK samples
  only on an adjacent resolved LOW-to-HIGH clock transition. From
  LOW, J determines the next Q. From HIGH, inverted K determines it.
  An unknown prior state stays unknown in toggle mode and a later
  definite set or reset can recover certainty.
- Fresh and restored units start with both complementary pairs
  possible and no clock history. Explicit Power requires the shared
  ideal +5 V and GND rails. Missing or incorrect rails clear both
  units and the engine drives X. Automatic Power assumes ideal rails.
  The model uses settled digital logic only. It omits analogue input
  thresholds, propagation delay, output loading, supply ramps, pulse
  width and setup/hold effects. Uncertain clock transitions and
  ordering of simultaneous input changes are deferred to Phase 5.
  Receiver uncertainty has no cross-pin correlation.
- Wired tests compare exact settled levels under ideal Explicit and
  Automatic Power. They exercise both physical units, the full JK
  truth table, unknown and floating controls, recovery, weak pulls,
  contention, downstream inversion, repeated settling, and restoration
  with clocks at different levels. The minutes/hours selector fixture
  uses clean pulses and complementary select outputs. The existing
  deterministic CD4060 fixture still verifies 32,768 Hz → 2 Hz → 1 Hz
  at exact simulated half-cycle boundaries. No existing fixture needed
  adjustment.
- The WORK Mac native arm64 Debug build and full Xcode 27.2 suite
  passed in the canonical checkout. Baseline: 240 tests, 47 suites,
  367 executions. Phase 4D: 246 tests, 48 suites, 378 executions.
  Both runs had zero failures and zero skips. The Xcode results
  preserve all 240 baseline test identities and 185 parameterized
  executions. Existing build warnings were left in place.

### CD4511/CD4543 Phase 4E verification on 28 November 2026

- The models follow Texas Instruments CD4511BE and CD4543BE top-view
  PDIP-16 terminal assignments, logic diagrams and output truth tables.
  Both use VSS 8 and VDD 16. CD4511 A–D are 7/1/2/6, LT/BI/LE are
  3/4/5, and a–g are 13/12/11/10/9/15/14. CD4543 A–D are 5/3/2/4,
  LD/PH/BI are 1/6/7, and a–g are 9/10/11/12/13/15/14.
  The tables differ on 6 and 9. The CD4511 omits segment a for 6 and d
  for 9. The CD4543 includes those segments. The previous definite
  glyphs match the TI rows. Codes 10–15 blank on both parts.
  [TI CD4511B SCHS072B, Fig. 8 and truth table](https://www.ti.com/lit/ds/symlink/cd4511b.pdf#page=4)
  · [TI CD4543B SCHS086D, Fig. 1](https://www.ti.com/lit/ds/symlink/cd4543b.pdf#page=2)
  · [CD4543B truth table](https://www.ti.com/lit/ds/symlink/cd4543b.pdf#page=5)
- Each latch stores up to 16 whole BCD words. Resolved X or undriven Z
  at a receiver admits both binary levels. CD4511 LE LOW and CD4543
  LD HIGH replace the candidates with the current input words. Hold
  retains the set. An ambiguous latch admits both hold and transparent
  outcomes. Re-evaluating unchanged inputs gives the same set. Fresh
  state and power loss admit all 16 words, so restoring in hold
  with overrides inactive drives X until transparent sampling recovers
  data. Explicit Power requires the existing +5 V and GND rail identities.
  The engine drives X for missing or incorrect rails. Automatic Power
  assumes valid rails.
- Output logic follows the Phase 4A audit and TI control priority. On
  CD4511, LT LOW forces all HIGH ahead of BI LOW blanking. CD4543 BI
  HIGH blanks, with PH HIGH inverting even the blanked levels. The
  model applies the full override rule in each possible output branch
  and drives per-segment consensus. Output overrides leave state
  selection to the latch control, including transparent sampling
  during lamp test or blanking.
- The digital model uses settled pin levels and ideal outputs.
  Candidate words preserve correlations within stored BCD values.
  Different uncertain receiver pins are expanded independently, even
  when they share a net or upstream source. This can introduce extra
  candidates and X outputs. Physical setup/hold, propagation delay,
  supply ramps, output loading, and analogue LCD behavior are outside
  the model. Uncertain clock transitions remain deferred to Phase 5.
- Wired fixtures use ideal +5 V/GND in Explicit Power and ideal
  assumed rails in Automatic Power. The truth-table sweep compares
  exact logic levels for all 16 words on both drivers, with both PH
  levels on CD4543. The five added tests also cover partial BCD,
  latch and override X/Z, repeated settling, recovery, weak pulls,
  contention, MAN74A/MAN72A illumination and downstream inversion.
  The existing SevenSegmentPowerTests checker now accepts mixed
  HIGH/LOW/X levels. Existing fixture inputs and expected behavior were
  preserved. The Phase 3 rail-loss, hold and transparent restoration
  tests, wired Workbench archive tests, and clock regressions passed.
- The WORK Mac native arm64 Debug build and full Xcode 27.2 suite
  passed in the canonical checkout. The baseline reproduced 246 tests,
  48 suites and 378 executions. Phase 4E passed 251 tests, 48 suites
  and 394 executions. Both runs had zero failures and zero skips.
  Xcode result identifiers confirm that all 246 baseline tests and
  195 baseline parameterized executions still pass. The existing
  App Intents metadata warning remains.

Read this status file and inspect the current working tree when resuming development. Update the document after significant features, architectural decisions, or confirmed issues.


### Phase 4F verification on 28 November 2026

- Each candidate stores the A state and the B sequence index together.
  The bounds are 10, 12 and 16 legal states for the LS90, LS92 and LS93.
  Reset, preset and normal counting contribute whole-package outcomes.
  A definite R9 pair on the LS90 overrides R0. Both clock inputs are
  sampled during asynchronous control, and only the branch with both
  controls inactive advances on a definite falling edge. The output
  pins drive their individual consensus across the candidate states.
- The Phase 4A audit cases now produce QD–QA `X00X` for the LS90 with
  R0 HIGH/HIGH and R9 HIGH/X or HIGH/Z, `00X0` for the LS92 from
  `0010`, and `000X` for the LS93 from `0001`, both with R0
  HIGH/X or HIGH/Z. Further settled steps exercise definite recovery,
  separate falling edges and repeated settling. The new input fixtures
  also exercise weak HIGH, strong LOW and strong contention.
- Phase 4F added four test identities with 20 parameterized executions
  to the existing SN74LSCounterTests suite. The new fixtures use ideal
  clock and control sources, compare exact settled pin levels, and run
  the ambiguity and rail cases in both power modes. The two-package
  cascade fixture checks both registration orders in Explicit Power
  mode. Existing fixtures, inputs and expectations were retained,
  including the bi-quinary hookup, DC thresholds, KiCad pin mapping,
  rotation and archive round-trip. No baseline fixture adjustments were
  needed.
- The WORK Mac native arm64 Debug build passed in the canonical checkout
  using Xcode 27.2. Before edits, the full suite passed 251 tests across
  48 suites and 394 executions. The final run passed 255 tests across
  48 suites and 414 executions. Both had zero failures and skips. Xcode
  result identifiers verified all 251 baseline tests and 211
  parameterized executions. The existing App Intents metadata warning
  remains.
- The model follows settled receiver values. When one unresolved source
  affects several control receivers, the model may admit extra outcomes
  across the separate pairs. Output consensus can also hide clock edges
  that are only possible in some candidates. Uncertain clock transitions
  and simultaneous edge ordering remain Phase 5 work. Physical ripple
  delays and TTL floating-input bias are outside this model.

## Phase 4G integration verification on 28 November 2026

### Verification

- WORK Mac, native arm64, Xcode 27.2 (27B52). The pre-edit Debug
  baseline reproduced 255 passing tests in 48 suites and 414 executions
  with zero failures and skips. Xcode reported 231 parameterized cases
  belonging to 72 test identities.
- The final full Debug suite passed 262 tests across 50 suites and 435
  executions with zero failures and skips. Xcode result identifiers
  confirmed that all 255 baseline test identities and all 231 baseline
  parameterized cases still pass. Phase 4G adds seven tests and 21
  executions. The native arm64 Debug app build and Release app build
  both succeeded.
- The first focused run expected an unknown CD4510 count on reopening.
  The existing model initializes a fresh CD4510 to zero. The fixture
  now verifies the established zero startup against a live count of 12
  before saving. The clock is HIGH and running before saving and starts
  LOW and paused after opening. Both modes pass with this
  fixture correction.

### Wired coverage

- A scheduled ideal 32,768 Hz Workbench clock drives CD4060 pin 11.
  CD4060 Q14 drives a toggle-connected CD4027, whose Q clocks both
  CD4510s. The ones carry drives the tens carry-in. CD4511/MAN74A shows
  ones and CD4543/MAN72A shows tens. The fixture checks the sample
  immediately before and exactly at each divider edge from 0.25 to
  1.25 simulated seconds, with JK rising edges at 0.25 and 1.25 s.
- A separate common-clock fixture with direct, immediate clock steps
  checks every displayed digit on both clock phases through 00–99–00
  up and 00–99–00–99 down, in Explicit and Automatic Power and both
  upstream-first and downstream-first registration. The CD4543 path
  exercises its distinct 6 and 9 glyphs. Explicit Power removes and
  restores the ones counter supply while the decoder remains powered.
  The state stays indeterminate until reset, after which both digits
  read 00 and one pulse displays 01.
- SN74LS90/92/93 exercises separate falling-edge A and B clocks and
  QA-to-CKB cascades (divide by 10, 12 and 16). The separate LS90
  bi-quinary hookup checks divide by ten and equal HIGH/LOW intervals
  on QA. The CD40106 → LS90 → CD4511 → MAN74A fixture verifies ideal
  digital CMOS/TTL interoperability in both directions. This is a
  digital model result. Physical voltage, fan-out, current and
  electrical compatibility are outside its coverage.
- With the ripple link isolated and both LS90 clock pins held at
  settled definite levels, the reset/preset case propagates X00X in
  QD–QA order to CD4511. Segments b and c stay definitely lit, and
  the remaining segments are X across repeated settles. Both power
  modes and registration orders are covered.
- The archive check round-trips the Workbench JSON for the accelerated
  chain in both power modes. It compares the saved configuration bytes
  after reopen and checks clock frequency, clock phase, running status,
  count initialization and the first count after reset.

### Throughput

The timed workload is one simulated second (65,536 source half-period
events) through the full two-display circuit in Explicit Power. Both
builds use the same fixture and virtual clock with no scope probes and
parallel testing disabled. Debug uses the project's default test settings.
The Release benchmark keeps the Release optimization settings and adds
`ENABLE_TESTABILITY=YES ONLY_ACTIVE_ARCH=YES` for that invocation. The
first Release test invocation stopped at compilation because the default
Release module does not support `@testable import`. A separate standard
Release app build uses the project defaults. Each configuration runs a
warm-up and five
measured trials, each with a newly wired and reset circuit. Wall time
uses a monotonic clock and excludes setup, reset and test launch. The
real-time ratio is simulated seconds per wall second.

| Build | Median wall time [min–max] | Median source events/s | Real-time ratio |
| --- | ---: | ---: | ---: |
| Debug | 5.4728 s [5.3979–5.4855] | 11,975 | 0.183× |
| Release | 0.6863 s [0.6805–0.6877] | 95,499 | 1.457× |

- Debug runs in seconds were 5.4855, 5.4728, 5.3979, 5.4417, 5.4827.
- Release runs in seconds were 0.6863, 0.6877, 0.6816, 0.6869, 0.6805.

The earlier Phase 4B.3 wired benchmark had the same source rate and
event count but a smaller circuit ending at CD4027. No performance
comparison is made across those workloads.

To repeat the measurement, temporarily add the following wrapper to the
test target and select only `CMOS4000SimulatorTests/Phase4GBenchmarkRunner`
in native arm64 Xcode tests. Set the configuration to Debug, then Release,
and disable parallel testing for both. Pass the Release overrides above
to its `xcodebuild test` invocation. Remove the wrapper before running
the full correctness suite.

```swift
import Testing

@MainActor
struct Phase4GBenchmarkRunner {
    @Test func measure() throws {
        let seconds = try Phase4GThroughput.measure()
        print("PHASE4G_BENCHMARK_SECONDS \(seconds)")
    }
}
```

### Working tree and checkpoint

- Phase 4G adds `CMOS4000SimulatorTests/Phase4GIntegrationTests.swift` and
  appends this entry to `PROJECT_STATUS.md`. The working tree still
  contains the 12 previously modified tracked files and eight previously
  untracked files, plus the new test file. No existing test source was
  edited during Phase 4G.
- `main` and `origin/main` were 0 ahead and 0 behind at
  `af137a722c949e4d180c15ccb910ff69deb88842`, also confirmed against
  GitHub's `refs/heads/main` with a read-only query. Local edits and
  untracked files are pending. Neither a commit nor a push was made.
- No integration defect or verification blocker was observed. Existing
  Xcode warnings remain, including App Intents metadata extraction
  and Swift Testing actor-isolation warnings in prior fixtures.
  Recommended checkpoint is the verified Phase 4G working tree.
  Review and preserve that checkpoint before moving to Phase 5
  uncertain clock transitions or switching Macs.

## Phase 5B.1 clock history foundation on 28 November 2026

### Sample identity and receiver history

- `SimulationCore/CorrelatedClockHistory.swift` defines a resolved receiver
  sample with a non-wrapping, strictly increasing ordinal scoped to one
  clock stream. The producer assigns a new ID for a causally relevant
  resolved receiver update, even if the symbol stays X or Z. A derived
  update can have its own ID at the same simulated time. Settling the same
  event reuses its ID and level. Unrelated activity produces no new clock
  sample. Repeated and stale deliveries skip the boundary callback.
- Startup and explicit history invalidation are uninitialized. A fresh first
  sample establishes binary history without an edge, including when it
  admits both LOW and HIGH. Invalidation uses a caller-supplied device
  state and retains the last consumed ID so the old event cannot initialize
  restored history. A live X or Z admits both binary levels and can produce
  a hold, rise or fall according to the preceding binary level.
- Each candidate carries its previous binary clock level and its device
  state. The boundary callback uses the controls captured for that sample
  and can return alternative device states. LOW→X/Z→HIGH admits one modeled
  rise and HIGH→X/Z→LOW one modeled fall under uninterrupted enabled
  sampling. A return to the origin can preserve both the hold history and
  the pulse history. These counts describe the sampled digital model.
- Equivalent state/level pairs merge on each sample. For a finite domain
  of N device states there are at most 2N live pairs after initialization.
  The caller owns that finite domain. A single candidate uses inline
  storage and requires no candidate set on a definite, single-successor
  transition.

### Native verification

- The canonical WORK Mac checkout was clean at
  `06bb45b8657a7b113e19732f74874bf67b5507fb` before edits. Local main, cached
  origin/main and live GitHub main matched. The Xcode 27.2 (27B52) native
  arm64 Debug baseline passed 262 tests in 50 suites and 435 executions,
  with zero failures or skips.
- Phase 5B.1 passed the native arm64 Debug app build and full suite.
  The updated suite passed 269 tests in 51 suites and 463 executions,
  with zero failures or skips. Xcode result IDs confirmed retention of
  all 262 baseline tests, 50 suites and 251 parameterized executions.
  The new suite adds seven tests and 28 executions, 24 parameterized.
  Xcode emitted the existing App Intents metadata warning.
- The focused suite covers all 16 resolved transitions, X and Z bridge and
  return histories in both directions, mixed and repeated symbols,
  caller-supplied sample boundaries, stale delivery, control snapshots,
  override precedence, invalidation, bounded merging and the singleton
  path. A fixture feeds resolved receiver observations from the existing
  net resolver with strong contention, a weak pull and undriven Z.

### Integration limits and next migration

- The producer contract is exercised with fixture-supplied IDs. Production
  engine event generation, control-only updates, shared-net correlation
  across devices, and derived-event ordering are deferred. The existing
  ClockEdgeDetector, chip models, scheduler batching and convergence code
  retain their current behavior.
- Proposed Phase 5B.2 starts with CD4510 and CD4516. Define where the engine
  emits receiver sample IDs and snapshots pre-edge carry and control inputs.
  Preserve asynchronous reset/preset priority and invalidate on power loss,
  then verify wired common-clock carry and uncertain-clock histories in
  both power modes and registration orders.

## Phase 5B.2 CD4510 and CD4516 on 28 November 2026

### Receiver behavior and supported provenance

- CD4510 and CD4516 now retain each possible count with its previous binary
  clock level in `CorrelatedClockHistory`. Equivalent pairs merge, so there
  are at most 20 pairs for CD4510 and 32 for CD4516. Definite controls and a
  single count/clock pair use the single-successor path without a candidate
  set. The receiver's increasing sample ordinal survives explicit power
  failure. Startup and the first powered observation after failure establish
  binary history without an edge, and the history rejects consumed and
  stale ordinals.
- Supported clock observations are the level at pin 15 when the receiver
  evaluates, and digital driver provenance when that level is X or Z.
  A different driver or drive at the winning tier can distinguish X from a
  previous X. A floating Z records the connected drive-capable pins, so a
  change in those connections can distinguish Z from a previous Z. An
  external source with an independently identified event can call
  `Pin.publishClockDrive` and settle at that boundary to distinguish
  consecutive X or Z deliveries from the same driver. Ordinary sources
  continue to use `drive`. Stable observations, shadowed weak drivers under
  a strong drive, and unrelated nets leave the receiver sample unchanged.
  Provenance compares driver identities and values independently of pin
  traversal order.
- Control-only changes update asynchronous state and carry while retaining
  each branch's previous binary clock. RESET takes priority over PE.
  CD4510 retains the existing hold policy for each invalid BCD preset
  completion. Carry consensus is computed from the same control branch
  that generated each count. On a directly shared clock with settled
  controls, both receivers use pre-edge carry from the current resolved pass.
  [TI CD4510B/CD4516B, SCHS071B, July 2003](https://www.ti.com/lit/ds/symlink/cd4510b.pdf)

### Event limits

- The receiver observes the final inputs for each evaluation pass. Multiple
  source mutations before the same resolution boundary are observed together.
  An ordinary repeated `drive(X)` or `drive(Z)` carries no event marker.
  Same-symbol changes hidden by an upstream model's unchanged output
  consensus, same-symbol analog/DC changes, and changes inside passive
  topology with identical relevant driver observations have no independent
  receiver provenance. The DC path contributes resolved level changes.
- Independently tracking a shared uncertain clock in two receivers does not
  correlate their choices across chips or with uncertain carry. The common
  clock guarantee above is for definite shared-clock edges with settled
  controls. Existing pass order governs derived clock/control arrival.
  Scheduler ordering, convergence, and the other chip models remain on
  their existing paths.

### Native verification

- On the canonical WORK Mac checkout at
  `06bb45b8657a7b113e19732f74874bf67b5507fb` with the local Phase 5B.1
  changes present, Xcode 27.2 (27B52) reproduced **269 tests in 51 suites,
  463 executions, zero failures and zero skips** in native arm64 Debug.
- The Phase 5B.2 native arm64 Debug app build and full suite passed
  **275 tests in 51 suites, 491 executions, zero failures and zero skips**.
  Comparing Xcode result identities confirmed retention of all 269 baseline
  tests, all 51 suite identities and all 275 parameterized executions. Six
  new tests add 28 parameterized executions.
- Wired fixtures cover X/Z bridges and returns, mixed and distinct
  same-symbol samples, repeated settling, separate-net activity and masked
  weak pulls, controls at both sample boundaries, asynchronous override
  and release, contention, LOW/HIGH/X/Z startup and restoration, and up/down
  decimal and binary common-clock cascades in both registration orders.
  Both Automatic and Explicit Power are exercised. The Phase 5B.1
  stale-delivery regression remains in the full suite.

## Phase 5B.3 CD4029 on 28 November 2026

### Clock history and device behavior

- CD4029 now uses the production pin-15 clock provenance and
  `CorrelatedClockHistory` used by CD4510 and CD4516. Each candidate pairs a
  four-bit count with its preceding binary clock level. Equivalent pairs
  merge, bounding the initialized history at 32 pairs. A definite clock
  with one count and a valid single successor uses inline history storage.
  The first powered sample, including X or Z, seeds the clock history
  without an edge. Explicit power loss invalidates the count and clock
  history while retaining the monotonically increasing receiver ordinal.
- With continuously enabled counting, LOW → X/Z → HIGH gives one rising
  edge. LOW → X/Z → LOW retains the possible hold and pulse paths. At each
  sample CD4029 uses the resolved controls for that boundary. A control-only
  update applies asynchronous JAM and updates carry with the existing clock
  histories. Repeated settling and unrelated activity do not consume a
  clock sample. A changed driver at the winning tier, a changed potential
  driver on a floating net, or an explicit `Pin.publishClockDrive` can
  distinguish consecutive samples with the same X or Z symbol.
- The ideal digital model retains the TI CD4029BE PDIP-16 pinout, the
  asynchronous active-HIGH PE/JAM behavior, binary and decade up/down
  counting, and active-LOW CI and CO. Each successor contributes carry
  using its own mode, direction and CI. Common-clock stages on a definite
  edge use pre-edge carry with settled controls in either registration order.
  The existing non-BCD decade policy still accepts any JAM value. An
  enabled transition from 10 through 15 admits all 16 results in that
  clock branch. A held invalid decade count preserves its Q bits and gives
  X for CO when CI is LOW.
  [TI CD4029B datasheet, SCHS034C, p. 1 and Fig. 17](https://www.ti.com/lit/ds/symlink/cd4029b.pdf)

### Native verification

- On the canonical WORK Mac checkout at
  `06bb45b8657a7b113e19732f74874bf67b5507fb`, with local Phases 5B.1–5B.2
  present, Xcode 27.2 (27B52) reproduced **275 tests in 51 suites,
  491 executions, zero failures and zero skips**.
- The Phase 5B.3 native arm64 Debug app build and full suite passed
  **280 tests in 51 suites, 513 executions, zero failures and zero skips**.
  Xcode result identities match all 275 baseline tests, all 51 baseline
  suites and all 303 baseline parameterized executions. Five new CD4029
  tests add 22 parameterized executions. Xcode emitted the existing App
  Intents metadata warning.
- New wired fixtures cover X/Z bridges and returns, published and
  driver-set same-symbol samples, repeated settle, unrelated activity,
  control changes at both clock boundaries, clock contention and weak
  pulls, and startup and restoration at LOW/HIGH/X/Z in both power modes.
  Retained CD4029 fixtures cover ambiguous mode, direction, CI, PE and JAM,
  invalid decade transitions, and definite binary and decade rollover and
  up/down cascades in both power modes and registration orders. Fixtures
  compare exact Q/CO logic states with ideal +5 V/GND or Automatic Power.

### Model limits

- Each receiver tracks its own uncertain clock histories. Choices on a
  shared uncertain clock and uncertain carry between chips remain
  independently evaluated. The simulator samples one resolved observation
  per evaluation pass, so source changes batched before resolution can
  collapse into a single sample. Repeated ordinary `drive` calls with the
  same symbol carry no event marker. Same-symbol analog/DC changes and
  provenance hidden by upstream output consensus remain unobservable.
- The existing scheduler determines when derived clocks and controls
  arrive. The model covers digital logic levels and sampled edges.
  Datasheet propagation delays, setup and hold times, and analog
  metastability are outside the model.

## Phase 5B.4 CD4027 on 28 November 2026

### Clock history and device behavior

- Each half uses production clock provenance on pin 3 or 13 and owns its
  own `CorrelatedClockHistory`. Each candidate pairs one of the three
  valid Q/Q̅ pairs (0,1), (1,0), or (1,1) with the preceding binary clock
  level. Equivalent histories merge, bounding each initialized half at
  six candidates. Definite operation with a single candidate and known
  controls uses inline history storage and single-successor transitions.
- With J and K HIGH, LOW → X/Z → HIGH toggles once. LOW → X/Z → LOW
  retains the hold and toggle alternatives. Each possible rising edge
  samples the J/K levels at that boundary. Asynchronous SET and RESET
  override clocked behavior, and simultaneous assertion drives both
  outputs HIGH. A possible simultaneous release admits both normal
  output pairs while retaining the clock levels. Control-only changes
  do not replay a clock sample.
- The first powered observation seeds the history without an edge at
  LOW, HIGH, X, or Z. Explicit power loss invalidates both halves and
  clears their sampled clock levels. Automatic Power continues to ignore
  missing rails. The ideal digital model retains the TI CD4027BE PDIP-16
  pinout and active-HIGH controls.
  [TI CD4027B datasheet, SCHS032D, Figure 5-1, Table 5-1 and §8.2](https://www.ti.com/lit/ds/symlink/cd4027b.pdf)

### Native verification

- Xcode 27.2 (27B52) reproduced **280 tests in 51 suites, 513 executions,
  zero failures and zero skips** on the canonical WORK Mac checkout at
  `06bb45b8657a7b113e19732f74874bf67b5507fb` with local Phases 5B.1–5B.3.
- The native arm64 Debug build and full suite passed **285 tests in
  51 suites, 535 executions, zero failures and zero skips**. Xcode
  result identities retain all 280 baseline tests, 51 suites, and 325
  parameterized executions. Five new tests add 22 parameterized
  executions. The existing App Intents metadata warning remains.
- Wired tests cover both halves, both power modes, boundary changes of
  J/K, asynchronous override and release, X/Z bridges and returns,
  repeated settling, unrelated activity, same-symbol event publication
  and driver replacement, contention, weak pulls, and startup and
  restoration across all four clock symbols. Logic checks use exact
  Q/Q̅ states with ideal +5 V/GND or Automatic Power. One existing test
  now expects a definite reset after its LOW → X/Z → HIGH sequence,
  since J LOW and K HIGH select reset at either possible rising boundary.
- The deterministic 32,768 Hz CD4060-to-CD4027 1 Hz timebase and the
  minutes/hours toggle fixture passed.

### Model limits

- Clock choices are local to each receiver, including both halves on a
  shared uncertain clock. Each pass samples the resolved observation,
  so source changes batched before resolution can collapse into one
  sample. Ordinary repeated same-symbol drives, same-symbol analog/DC
  changes, and events masked by upstream output consensus are invisible.
  The existing scheduler determines clock and control arrival.
- This is an ideal digital model. Propagation delays, setup and hold
  times, and analog metastability are outside its scope.

## Phase 5B.5 CD4060 performance gate on 28 November 2026

### Baseline

- Xcode 27.2 (27B52) reproduced **285 tests in 51 suites, 535 executions,
  zero failures and zero skips** in native arm64 Debug on the canonical
  WORK Mac checkout with local Phases 5B.1–5B.4 present. Xcode result
  identities matched all 285 tests, 51 suites and 347 parameterized
  executions from Phase 5B.4.
- The baseline passed the test of all ten exposed divider outputs through
  the complete 14-bit cycle and into the next in both power modes. It
  also passed the deterministic 32,768 Hz → 2 Hz → 1 Hz transition fixture.
  TI specifies the 14 stages, falling-edge advance, and active-HIGH
  reset for the CD4060BE PDIP-16.
  [TI CD4060B datasheet, SCHS049C, p. 1](https://www.ti.com/lit/ds/symlink/cd4060b.pdf)

### Matched Debug benchmark

The benchmark used the same native arm64 Debug test fixture on the WORK
Mac before and after applying the candidate, with parallel tests disabled.
Each workload used one warm-up and five measured trials. Wall times are
monotonic milliseconds as median [minimum–maximum], excluding fixture
creation and initial reset.

| Workload | Phase 5B.4 baseline (ms) | Migration candidate (ms) | Median change |
| --- | ---: | ---: | ---: |
| Isolated definite | 375.29 [367.18–378.20] | 413.24 [411.99–415.57] | +10.1% |
| Isolated partial RESET | 548.05 [547.16–562.41] | 588.27 [581.91–596.90] | +7.3% |
| Isolated partial clock | 383.78 [379.43–384.54] | 548.22 [545.18–549.01] | +42.8% |
| Isolated fully unknown count | 352.87 [350.13–355.76] | 391.32 [388.37–397.77] | +10.9% |
| Wired CD4060 → CD4027 | 1,686.32 [1,675.58–1,701.12] | 1,734.98 [1,713.35–1,744.60] | +2.9% |

The isolated workloads use 262,144 cycles with two evaluations per cycle.
Definite and fully unknown use HIGH/LOW with RESET LOW, starting from
zero or a fresh unknown count, respectively. Partial workloads repeat
256-cycle blocks with RESET HIGH on cycle 0. On cycles 8–23, partial
RESET drives RESET X, and partial clock substitutes X for HIGH.
The partial-clock comparison includes new work because the candidate
preserves separate LOW/HIGH histories where the baseline drops
ambiguous edges. The wired Explicit Power fixture services one
simulated second (65,536 half-period events) from a fixed virtual time
source and checks the endpoint states. This measures host Debug
throughput. It leaves Release throughput and physical timing unmeasured.

### Status and limits

- Phase 5B.5 stopped at the performance gate. The candidate stored
  exact ranges in up to two clock-level buckets with a scalar singleton
  path and a full-domain sentinel. It required no shared engine changes
  or per-count candidate objects. The candidate compiled and ran the
  benchmark. Its new correctness cases and final full regression suite
  were withheld at the stop, so the candidate is unverified.
- The benchmark harness was removed and the pre-migration CD4060 source
  restored byte for byte on the canonical checkout. The verified
  Phase 5B.4 local changes are preserved. CD4060 therefore still uses its
  previous ambiguous-clock policy. Oscillator analog behavior, ripple
  timing, and cross-receiver uncertainty remain outside this work.


## Phase 5B.5a CD4060 profiling on 28 November 2026

### Recovery and verification

- Recovered the exact CD4060 source and benchmark harness from the preceding
  performance-gate workspace. The gate run copied those files into the
  checkout and verified both against the saved files before restoration.
  The saved pre-migration source matches the canonical CD4060 byte for byte.
  This run used two isolated snapshots of the canonical WORK Mac checkout at
  `06bb45b8657a7b113e19732f74874bf67b5507fb`, including local Phases
  5B.1–5B.4. The benchmark trees differ in CD4060.swift alone.
- Xcode 27.2 (27B52) passed the native arm64 Debug baseline build and full
  suite with **285 tests in 51 suites, 535 executions, zero failures and
  zero skips**. All 285 test identities, 51 suite identities and 347
  parameterized executions match the prior gate baseline. Both power modes
  passed the ten divider ratios and 14-bit rollover. The deterministic
  32,768 Hz to 1 Hz integration test passed.
- The candidate was used for profiling and its benchmark assertions passed.
  Its migration correctness suite and full regression suite remain pending.

### Matched timing

On the same WORK Mac, the recovered harness ran serially with one warm-up
and five measured trials per workload and variant. Monotonic wall times are
in milliseconds as median [minimum–maximum]. Fixture setup and initial
reset are outside the timer. Debug uses `-Onone`. Release uses whole-module
`-O` and `ENABLE_TESTABILITY=YES`. The benchmark ran natively on arm64 in
both configurations.

The direct-pin fixtures run 262,144 cycles and two evaluations per cycle.
The partial-clock fixture substitutes X for HIGH on cycles 8–23 of each
256-cycle block and resets at block boundaries. It exercises additional
correlated histories in the candidate. The wired Explicit Power fixture
services 65,536 half-period events in one virtual second through the
production Workbench and checks the divider and flip-flop endpoints.

| Build | Workload | Baseline (ms) | Candidate (ms) | Median change |
| --- | --- | ---: | ---: | ---: |
| Debug | definite | 407.32 [405.85–410.19] | 438.38 [436.26–467.02] | +7.6% |
| Debug | partial-reset | 580.50 [579.46–583.80] | 613.88 [610.50–624.32] | +5.8% |
| Debug | partial-clock | 414.27 [409.70–416.66] | 573.04 [572.18–575.40] | +38.3% |
| Debug | unknown | 383.46 [378.71–384.32] | 419.01 [415.93–422.92] | +9.3% |
| Debug | wired | 1,750.87 [1,742.56–1,769.81] | 1,769.97 [1,759.62–1,775.67] | +1.1% |
| Release | definite | 73.41 [73.31–99.95] | 67.61 [67.58–81.90] | -7.9% |
| Release | partial-reset | 80.07 [78.88–81.00] | 81.25 [81.12–82.53] | +1.5% |
| Release | partial-clock | 70.73 [70.61–71.36] | 82.55 [81.49–83.27] | +16.7% |
| Release | unknown | 66.70 [66.52–66.91] | 66.73 [66.51–67.31] | +0.1% |
| Release | wired | 269.22 [260.29–273.89] | 268.83 [265.05–273.37] | -0.1% |

The isolated definite-clock Debug median was 7.6% slower, above the
advisory 5% target. The optimized median was 7.9% faster. The two Release
definite-clock ranges overlap because both builds had a slower fifth
trial. The wired ranges overlap in both configurations. These are
single-host, baseline-first runs and do not establish a minimum speedup
or a hard acceptance gate.

### Hotspots and attribution

- **Definite clock and output writes.** Native macOS `sample` collected
  roughly 3,000 steady-state main-thread samples per isolated workload.
  In Debug, stacks through the divider pin dictionary lookup and drive
  line accounted for 1,317/3,038 samples in the baseline and
  1,365/3,045 in the candidate. This is the largest clearly mapped
  common cost. The candidate also checks the clock symbol and optional
  second bucket and calls its reset/transition helper. In the definite
  fixture, each variant retained one scalar count. The
  samples do not apportion the 31 ms Debug median gap to individual
  scalar operations.
- **Provenance and identity.** The recovered candidate compares the
  last symbol and visible driver observations for X/Z. It has no
  separate sample-ordinal allocation path. On LOW/HIGH, the production
  net resolver returns before collecting driver observations, and the
  candidate skips observation dictionary comparison. In the isolated
  partial-clock workload each X is separated by LOW, so the symbol
  comparison short-circuits the dictionary equality and direct pin
  receives supply no driver observations. Same-symbol published samples,
  driver replacement and contentious nets are outside the timed fixtures.
- **Range and allocation work.** A separate instrumented isolated pass
  counted zero range merges, range buffer constructions, or range
  consensus scans in both definite variants and in the baseline
  partial-clock workload. Candidate partial clock entered 16,384
  unions, built 16,384 merge buffers and 252,928 range-advance buffers,
  materialized 2,048 singleton interval arrays, and scanned ranges for
  consensus 522,240 times across both buckets. It combined two buckets
  for consensus 16,384 times. Debug sampling found 436/2,986 candidate
  partial-clock samples under range transitions, 323/2,986 under
  output consensus and 20/2,986 under union. Array reserve and allocator
  frames appeared under range processing. Branch counts identify buffer
  construction sites. They are separate from heap allocation counts
  and from the uninstrumented wall times.
  Optimized partial clock still showed 491/3,069 samples under
  transitions and 48/3,069 under union. One steady-state range-advance
  stack alone contained 138 samples under Swift object allocation,
  with additional range buffer disposal and reference-counting frames.
  Optimized inlining limits output-consensus attribution.
- **Wired timebase.** Native samples attached to the actual workbench
  test process during the wired workload in both builds. Settling
  appeared in 2,451/2,547 baseline and 2,382/2,464 candidate Debug
  workload stacks, and in 472/504 and 530/563 Release stacks. Net
  resolution and timing configuration were prominent in Debug.
  CD4060 evaluation appeared in roughly 2–4% of wired workload
  stacks. Sampling and the overlapping timing ranges offer limited
  precision for the small wired median differences.

The isolated stacks came from a standalone native runner using the
recovered CD4060 and production Pin code with the same direct-pin clock
patterns. The wired stacks came from separate Xcode test invocations.
Sampling estimates inclusive activity and optimized frames may be
inlined. The full benchmark timings ran without sampling or counters.

### Ranked optimization proposals

1. Benchmark a definite-clock singleton path that handles known RESET
   and the previous binary level together before entering the two-bucket
   path. Keep power/startup invalidation, asynchronous reset, and X/Z
   observation identity intact. The Debug delta warrants this experiment.
   The optimized measurement provides little urgency for changing this path.
2. Cache each divider output pin and its precomputed bit mask at chip
   construction. Drive the same ten pins on every evaluation. This targets
   the largest common local cost in both builds while preserving output
   consensus and net settling.
3. Store a single contiguous count interval inline and advance it with
   scalar bounds, splitting explicitly at wrap. Merge scalar/inline
   intervals directly and retain sorted disjoint ranges for fragmented
   histories. Preserve the full-domain sentinel. This targets the
   observed range-advance allocations first and the smaller union cost
   second. Measure exact output-consensus caching only if scans remain
   expensive after the representation change.

Phase 5B.5a ends with profiling. The canonical CD4060 implementation and
all Phase 5B.4 files remain byte-identical to the starting snapshot.


## Phase 5B.5b.1 CD4060 output pin and bit-mask caching on 28 November 2026

The native arm64 WORK Mac runs used Xcode 27.2 (27B52) and isolated
snapshots of canonical HEAD `06bb45b8657a7b113e19732f74874bf67b5507fb`
with the local Phase 5B.1–5B.4 changes. The comparison source, migration
tests and timing fixture came from the original Phase 5B.5 gate workspace.
The source and timing fixture match the Phase 5B.5a recovery byte for byte.
The comparison CD4060 source SHA-256 is
`d9017692c9304edb0c234da97f4f84ab65e1158422fdb55d2b13a198aabcacc2`.

The only candidate source change creates a fixed list of the ten divider
output references and their bit masks during chip construction. Each list
entry holds the exact `Pin` instance installed at its physical number in
`pins`. Evaluation still makes all ten drive calls in the construction
iteration order and applies the same consensus expression. Clock history,
reset, power invalidation and startup code are byte-identical between
the two candidates.

### Native Debug correctness and regression

| Snapshot | Tests | Suites | Executions | Failures / skips |
| --- | ---: | ---: | ---: | ---: |
| Canonical Phase 5B.4 | 285 | 51 | 535 | 0 / 0 |
| Recovered candidate, focused CD4060 | 10 | 1 | 32 | 0 / 0 |
| Cached candidate, focused CD4060 | 10 | 1 | 32 | 0 / 0 |
| Recovered candidate, full regression | 289 | 51 | 553 | 0 / 0 |
| Cached candidate, full regression | 289 | 51 | 553 | 0 / 0 |

Xcode result identities for Phase 5B.4 match the preceding baseline
across all tests, suites and 347 parameterized executions. Both candidate
regressions retain all baseline identities and match one another,
including all 365 parameterized executions. The 18 added executions are
from `CD4060PowerTests.correlatedClock(automaticPower:unknown:)`,
`sameSymbolAndReset(automaticPower:unknown:)`,
`resolvedClock(automaticPower:)` and
`startupAndRestore(automaticPower:initial:)`. The focused suite also
passed `dividerRatios(automaticPower:)`, `candidateRollover()`,
`powerLoss(restoredClock:fault:)`, `uncertainReset(resetLevel:automaticPower:)`,
`resolvedReset(automaticPower:)` and `timebase()`. This covers all ten
physical divider outputs and 14-bit rollover, reset consensus, repeated
settling, explicit and automatic power, X/Z clock history, contention,
weak pulls and the deterministic 32,768 Hz to 1 Hz timebase. The existing
`uncertainReset` identity includes the recovered migration expectation
for a HIGH → X/Z → LOW bridge.


### Native arm64 matched benchmarks

Both variants ran the recovered Xcode fixture serially, with
`ENABLE_TESTABILITY=YES`, Debug `-Onone` and Release whole-module `-O`.
Each variant used one warm-up and five measured trials per workload, with
fixture creation and initial reset outside the timer. The unmodified
candidate ran first in Debug and the cached candidate ran first in Release.
Times are monotonic wall milliseconds, shown as median [minimum–maximum].
Negative changes indicate lower elapsed time.

The four direct-pin workloads each run 262,144 cycles and two evaluations
per cycle. The wired Explicit Power workload runs 65,536 half-period
events through Workbench in one virtual second and checks the CD4060 and
CD4027 endpoints. The harness assertions passed for both variants.

#### First pass

| Build | Workload | Unmodified (ms) | Cached (ms) | Median change |
| --- | --- | ---: | ---: | ---: |
| Debug | definite | 407.73 [405.05–416.34] | 429.01 [419.69–431.86] | +5.2% |
| Debug | partial-reset | 604.24 [598.90–608.26] | 628.49 [619.52–663.45] | +4.0% |
| Debug | partial-clock | 564.10 [554.34–569.06] | 571.13 [568.68–574.14] | +1.2% |
| Debug | unknown | 391.61 [390.74–393.63] | 398.34 [393.77–400.44] | +1.7% |
| Debug | wired | 1,776.01 [1,747.21–1,802.07] | 1,779.31 [1,754.87–1,822.35] | +0.2% |
| Release | definite | 68.97 [68.31–88.77] | 36.75 [36.66–37.23] | -46.7% |
| Release | partial-reset | 83.04 [81.92–83.76] | 48.74 [48.30–70.10] | -41.3% |
| Release | partial-clock | 84.26 [83.68–84.73] | 50.33 [49.95–51.24] | -40.3% |
| Release | unknown | 68.67 [67.84–68.68] | 36.77 [36.62–37.10] | -46.4% |
| Release | wired | 269.46 [268.94–271.91] | 281.24 [278.60–284.84] | +4.4% |

#### Reverse-order repeat

The repeat reused the built binaries, with the cached candidate first in
Debug and the unmodified candidate first in Release. Each run again used
one warm-up and five measured trials per workload.

| Build | Workload | Unmodified (ms) | Cached (ms) | Median change |
| --- | --- | ---: | ---: | ---: |
| Debug | definite | 400.08 [399.11–403.29] | 423.27 [404.32–427.93] | +5.8% |
| Debug | partial-reset | 583.52 [580.18–586.05] | 601.60 [595.72–603.49] | +3.1% |
| Debug | partial-clock | 531.72 [529.28–548.19] | 564.38 [554.86–575.39] | +6.1% |
| Debug | unknown | 381.98 [379.94–385.11] | 401.61 [399.96–405.51] | +5.1% |
| Debug | wired | 1,762.14 [1,740.23–1,772.85] | 1,760.98 [1,755.63–1,781.66] | -0.1% |
| Release | definite | 68.35 [67.50–83.53] | 35.85 [35.76–35.94] | -47.5% |
| Release | partial-reset | 80.82 [80.02–82.31] | 48.13 [47.10–62.36] | -40.4% |
| Release | partial-clock | 82.30 [81.98–82.88] | 48.95 [48.89–49.07] | -40.5% |
| Release | unknown | 67.33 [66.57–67.85] | 36.21 [35.94–36.63] | -46.2% |
| Release | wired | 273.85 [272.41–277.67] | 262.27 [260.56–264.40] | -4.2% |

### Retention decision and limits

Recommend retaining caching in the isolated Phase 5B.5 candidate for
review. All four isolated Release workloads were 40.3–47.5% faster by
median across the two passes, and their measured ranges were disjoint
within each comparison. The four isolated Debug medians were 1.2–6.1%
slower across the passes, including 5.2–5.8% for definite clock. Debug
wired medians stayed within 0.2% and the ranges overlapped. Release wired
changed from 4.4% slower to 4.2% faster when the order was reversed, so
the measurements do not establish a consistent wired benefit or
regression. Cached Release simulated 65,536 wired events in a median
262–281 ms per virtual second across the two passes.

These are single-host results from five timed trials per workload per
pass. The fixtures measure steady-state execution and exclude chip
construction. They do not quantify the cache's allocation cost or the
performance of the full six-digit clock. The Release result supports
retention for direct CD4060 evaluation with the measured Debug tradeoff.
Canonical production source remains at Phase 5B.4 pending review.


## Phase 5B.5b.2 CD4060 definite-clock singleton experiment on 28 November 2026

Used the native arm64 WORK Mac with Xcode 27.2 (27B52). The isolated
baseline is a byte-for-byte copy of the accepted Phase 5B.5b.1 cached
candidate. CD4060 source SHA-256 is
`684a396c1fb03739ac1bfcc13f7a995ce30210d9033be807fe97d19faa8ee0fb`.
The benchmark fixture has SHA-256
`95b13303d0cbead7ac29f6b8cea3ccda20472793033aa613adc0093f049c4f98`
in both trees. Canonical HEAD is
`06bb45b8657a7b113e19732f74874bf67b5507fb` with the local Phase 5B.4
production snapshot.

The isolated experiment adds a branch in `CD4060.evaluate()` gated on a
single count, a current binary clock, an initialized binary prior clock
and binary RESET. The prior clock is binary whenever a clock has been
sampled and the second bucket is absent. RESET HIGH sets the count to
zero asynchronously. RESET LOW advances only on HIGH to LOW, wrapping at
14 bits. The branch writes through the existing singleton and previous
clock fields and drives all ten cached pins using their cached masks.
The general path still handles startup, X/Z clocks and RESET, and
multi-count histories. It preserves correlated buckets, driver
observations and same-symbol publications. Power failure still clears the
count and clock history. The count range representation was unchanged.

The experiment extends the existing parameterized `correlatedClock`
test to traverse a second HIGH → X/Z → LOW bridge after seven definite
pulses, crossing the count-16 boundary with the expected exact count.
This exercises fast-path recovery and a second exit with accumulated
history in both power modes and for both uncertain symbols.

### Native arm64 Debug correctness

| Run | Tests | Suites | Executions | Failures / skips |
| --- | ---: | ---: | ---: | ---: |
| Exact cached baseline, full regression | 289 | 51 | 553 | 0 / 0 |
| Fast path, focused CD4060 suite | 10 | 1 | 32 | 0 / 0 |
| Fast path, full regression | 289 | 51 | 553 | 0 / 0 |

Both full runs match the accepted cached result in test and suite
identities, including all 365 parameterized argument identities. The
focused run matches all accepted focused identities. The full regressions
exclude the separately timed benchmark suite, as in Phase 5B.5b.1.

### Native arm64 matched benchmarks

Both versions used the same Xcode fixture with testability enabled, Debug
`-Onone` and Release whole-module `-O`. All workloads ran serially,
with one warmup and five measured trials per workload, per version and
order. Fixture construction and initial reset are outside the timer.
Each isolated workload runs 262,144 cycles and two evaluations per
cycle. The wired Explicit Power workload runs 65,536 clock events in
one simulated second through the Workbench CD4060 → CD4027 timebase.
Harness assertions passed in all runs. Times are monotonic wall
milliseconds as median [minimum–maximum]. Negative changes are faster.

#### First pass

Cached ran first in Debug. Fast path ran first in Release.

| Build | Workload | Cached baseline (ms) | Fast path (ms) | Median change |
| --- | --- | ---: | ---: | ---: |
| Debug | definite | 412.53 [407.91–422.51] | 419.69 [410.59–428.58] | +1.7% |
| Debug | partial-reset | 601.45 [598.78–603.70] | 616.52 [616.31–621.35] | +2.5% |
| Debug | partial-clock | 566.32 [560.15–570.64] | 578.31 [560.72–585.60] | +2.1% |
| Debug | unknown | 398.49 [392.52–400.81] | 416.83 [411.82–420.12] | +4.6% |
| Debug | wired | 1,767.23 [1,764.62–1,787.12] | 1,782.01 [1,767.73–1,808.83] | +0.8% |
| Release | definite | 36.29 [36.10–36.52] | 32.07 [31.67–32.89] | -11.6% |
| Release | partial-reset | 49.34 [48.70–62.85] | 51.07 [50.47–60.92] | +3.5% |
| Release | partial-clock | 50.18 [49.28–50.56] | 51.33 [50.06–51.92] | +2.3% |
| Release | unknown | 36.22 [35.86–36.57] | 38.66 [37.89–38.83] | +6.8% |
| Release | wired | 267.49 [264.32–268.69] | 267.27 [264.84–270.79] | -0.1% |

#### Reverse-order repeat

Fast path ran first in Debug. Cached ran first in Release. Both runs
reused the binaries from the first pass.

| Build | Workload | Cached baseline (ms) | Fast path (ms) | Median change |
| --- | --- | ---: | ---: | ---: |
| Debug | definite | 419.31 [415.32–421.62] | 418.65 [416.18–421.32] | -0.2% |
| Debug | partial-reset | 601.36 [592.86–625.30] | 615.47 [609.86–622.76] | +2.3% |
| Debug | partial-clock | 562.75 [556.28–593.02] | 579.86 [576.28–587.53] | +3.0% |
| Debug | unknown | 399.07 [397.76–404.80] | 401.42 [395.09–406.07] | +0.6% |
| Debug | wired | 1,773.28 [1,716.89–1,795.31] | 1,766.70 [1,742.30–1,772.43] | -0.4% |
| Release | definite | 36.70 [36.17–36.94] | 31.82 [31.55–31.93] | -13.3% |
| Release | partial-reset | 49.60 [47.75–50.12] | 50.09 [49.67–55.22] | +1.0% |
| Release | partial-clock | 50.25 [49.66–50.65] | 51.17 [51.00–51.38] | +1.8% |
| Release | unknown | 37.37 [36.79–37.66] | 38.70 [38.30–39.20] | +3.6% |
| Release | wired | 267.90 [255.17–269.45] | 260.40 [258.51–265.17] | -2.8% |

### Retention decision and limits

Discard the singleton branch and restore the isolated Phase 5B.5b.1
cached candidate. The Release definite-clock median fell by 11.6% and
13.3%, with disjoint trial ranges in both passes. That saved 4.2–4.9 ms
over 524,288 evaluations. Debug definite-clock medians changed by +1.7%
and −0.2%, with overlapping ranges. Release partial RESET, partial clock
and unknown count were slower in both orders. Unknown-count medians rose
by 6.8% and 3.6%, with disjoint ranges in both passes. Wired ranges
overlapped in all four comparisons. The wired median moved by +0.8% then
−0.4% in Debug and −0.1% then −2.8% in Release. The isolated Release
gain does not justify the extra branch and duplicated output loop given
the regressions outside definite-clock operation and the absence of a
clear wired gain.

The experiment changes and temporary test extension were removed from
the isolated source tree, which matched the accepted cached candidate
byte for byte after restoration. The experimental diff and native
result bundles remain in the phase workspace for inspection. Canonical
production source was verified byte for byte against Phase 5B.4.
Only this status entry was added to the canonical checkout.

These measurements cover one host, five timed trials per comparison and
steady-state fixtures. The timed direct-pin runs do not measure
same-symbol X/Z publication, contention, startup or power cycling.
Native correctness tests cover those paths. The benchmark excludes
construction and does not measure memory usage or the full six-digit
clock. Phase 5B.5b.2 ends here.


## Phase 5B.5b.3 CD4060 inline contiguous count intervals on 28 November 2026

Ran on the native arm64 WORK Mac with Xcode 27.2 (27B52). The
isolated baseline matched the accepted Phase 5B.5b.1 tree byte for byte.
Its CD4060 source SHA-256 was
`684a396c1fb03739ac1bfcc13f7a995ce30210d9033be807fe97d19faa8ee0fb`.
Both benchmark fixtures had SHA-256
`95b13303d0cbead7ac29f6b8cea3ccda20472793033aa613adc0093f049c4f98`.

Each correlated clock bucket can hold a scalar, an inline inclusive
interval, the full-domain sentinel, or sorted nonadjacent ranges backed
by an array. Contiguous advancement and union work directly on endpoints.
Advancing past 16,383 inserts zero and retains the shifted upper
fragment. The fallback merges sorted input ranges and defers allocating
an output buffer until it encounters a gap. Bit consensus uses the exact
ranges. Clock sampling, provenance, reset priority, and power
invalidation use the cached implementation's existing paths.

### Native arm64 Debug correctness

| Run | Tests | Suites | Executions | Failures / skips |
| --- | ---: | ---: | ---: | ---: |
| Accepted cached baseline, full regression | 289 | 51 | 553 | 0 / 0 |
| Inline interval, focused CD4060 suite | 12 | 1 | 37 | 0 / 0 |
| Inline interval, full regression | 291 | 51 | 558 | 0 / 0 |

The baseline reproduced every accepted test and suite identity and all
365 parameterized argument identities. The full candidate run preserved
them all and added two tests with five executions. The focused additions
compare unions, advancement, optional reset, canonical representations
and all 14 output bits against enumerated integer sets. The wired clock
test compares both clock buckets with an independent set model near
rollover in both power modes, including X/Z symbol changes, same-symbol
publication, control-only updates and reset. Existing tests cover the
power-loss lifecycle, contention and wired timebase.

### Native arm64 matched benchmarks

Used the unchanged five-workload fixture and the same testability,
Debug `-Onone` and Release whole-module `-O` settings for both
versions. Each workload ran one warmup and five timed trials per
version and order. The direct workloads use 524,288 evaluations.
The wired workload services 65,536 clock events through the explicit
power Workbench CD4060 → CD4027 timebase. Fixture construction and
initial reset are outside the timer. Times are median [minimum–maximum]
wall milliseconds. Negative changes are faster.

#### First pass

Cached ran first in Debug. Inline interval ran first in Release.

| Build | Workload | Cached baseline (ms) | Inline interval (ms) | Median change |
| --- | --- | ---: | ---: | ---: |
| Debug | definite | 421.98 [420.93–428.65] | 419.83 [416.08–425.23] | -0.5% |
| Debug | partial-reset | 610.04 [594.86–615.73] | 603.07 [598.85–606.78] | -1.1% |
| Debug | partial-clock | 571.56 [558.53–573.52] | 437.29 [434.92–438.84] | -23.5% |
| Debug | unknown | 400.28 [397.39–408.50] | 401.73 [396.32–406.23] | +0.4% |
| Debug | wired | 1,804.75 [1,784.20–1,827.16] | 1,740.65 [1,730.57–1,792.82] | -3.6% |
| Release | definite | 36.61 [36.47–36.91] | 36.84 [36.37–37.04] | +0.6% |
| Release | partial-reset | 48.01 [47.82–50.82] | 50.76 [49.63–63.13] | +5.7% |
| Release | partial-clock | 49.54 [49.09–49.84] | 41.96 [41.35–42.80] | -15.3% |
| Release | unknown | 36.63 [36.42–36.82] | 36.91 [36.73–37.15] | +0.8% |
| Release | wired | 274.30 [272.52–276.14] | 265.26 [264.34–268.17] | -3.3% |

#### Reverse-order repeat

Inline interval ran first in Debug. Cached ran first in Release. Both
runs reused the first-pass binaries.

| Build | Workload | Cached baseline (ms) | Inline interval (ms) | Median change |
| --- | --- | ---: | ---: | ---: |
| Debug | definite | 457.98 [444.76–459.93] | 422.16 [419.71–425.56] | -7.8% |
| Debug | partial-reset | 642.14 [641.43–645.11] | 602.96 [595.77–624.34] | -6.1% |
| Debug | partial-clock | 577.90 [574.23–593.19] | 441.54 [436.77–448.59] | -23.6% |
| Debug | unknown | 424.91 [424.07–428.39] | 403.36 [401.86–406.46] | -5.1% |
| Debug | wired | 1,781.73 [1,769.17–1,796.84] | 1,765.13 [1,757.07–1,796.89] | -0.9% |
| Release | definite | 36.62 [36.05–36.76] | 36.61 [36.36–37.16] | -0.0% |
| Release | partial-reset | 48.75 [48.36–54.00] | 51.48 [50.46–63.86] | +5.6% |
| Release | partial-clock | 49.49 [49.42–50.07] | 41.74 [41.61–42.01] | -15.7% |
| Release | unknown | 36.52 [36.21–36.76] | 36.99 [36.66–37.35] | +1.3% |
| Release | wired | 260.28 [259.72–264.46] | 261.66 [258.68–262.03] | +0.5% |

### Range buffers and representation cost

An untimed replay of the direct-pin loops counted source-level requests
for nonempty range buffers at array literals and initial reservations.
The partial-clock workload went from 271,360 requests per trial to zero
(265 per 256-cycle block across 1,024 blocks). Partial reset stayed at
254,976 because its sets remain fragmented after the reset is released.
Definite clock and full-domain unknown stayed at zero. Both the required
bucket and its optional companion increased in stride from 16 to 24 bytes
each on arm64, adding 16 bytes across those two stored fields. These
counts describe range-buffer requests and field stride. Heap bytes,
allocator calls, and overall process memory were outside the measurement.

### Retention decision and limits

Retain the inline interval optimization in the isolated Phase 5B.5
candidate. Partial-clock medians improved by 23.5% and 23.6% in Debug
(134–136 ms saved per trial) and 15.3% and 15.7% in Release (7.6–7.8 ms
saved). The partial-clock trial ranges were disjoint in all four
comparisons. The range-buffer reduction and repeatable advantage in
both build modes justify the extra representation and merge logic.

Release partial reset was 5.6–5.7% slower, costing about 2.7 ms per
trial with overlapping ranges in both orders. The fragmented branch
still constructs buffers and incurs extra merge bookkeeping. The
Release unknown median rose 0.8–1.3%, with overlapping ranges. Release
definite clock was within 0.7%. Debug workloads other than partial
clock varied with the order, including a broad shift in the cached
medians on the repeat. Wired Debug medians improved 3.6% then 0.9%
with overlapping ranges. Wired Release moved from 3.3% faster to 0.5%
slower. The wired timings do not establish a repeatable benefit.

The timings cover steady-state fixtures on one host. Same-symbol X/Z
publication, contention, power cycling and startup are covered by
correctness tests. The full six-digit clock was outside the benchmark.
The candidate, focused tests, diff and native result bundles are in the
Phase 5B.5b.3 workspace. Canonical production files were verified byte
for byte against Phase 5B.4. This entry is the only canonical change.
Phase 5B.5b.3 ends here.


## Phase 5B.5c CD4060 final correctness and integration on 28 November 2026

Passed on the native arm64 WORK Mac with Xcode 27.2 (27B52) and
macOS 27.2.1. The retained Phase 5B.5b.3 tree was copied and compared byte
for byte. Its CD4060 SHA-256 is
`cacf5bc008b2d8581b9825607db9eabc475715960a57c5d90244576c50bd0983`.
The candidate uses cached pins and inline intervals. The discarded
singleton fast path is absent. The expanded verification copy adds
only `CD4060FinalVerificationTests.swift`. No correctness defects were
demonstrated and no candidate production changes were needed.

### Native arm64 Debug regression and Release application

| Run | Tests | Suites | Executions | Failures / skips |
| --- | ---: | ---: | ---: | ---: |
| Exact retained 5B.5b.3 candidate | 291 | 51 | 558 | 0 / 0 |
| Candidate with final verification tests | 293 | 52 | 562 | 0 / 0 |

The exact run matched the retained run in every suite, test and all
369 parameterized argument identities. The expanded run preserved all
baseline identities and added one suite, two tests and four executions.
Both runs excluded the separately timed benchmark suite, following
the retained baseline convention. The arm64 Release app built and
its executable was verified as Mach-O arm64.

### Exact counter-state verification

An independent oracle enumerated individual (count, prior clock)
states and verified both correlated buckets, consensus for all 14
internal bits, and the ten physical outputs. In Explicit and Automatic
Power it checked every rising and falling half-cycle of a complete
16,384-count rollover. Directed traces exercised fragmented intervals
across wrap, X and Z changes, same-symbol publications, control-only
updates, repeated settling, strong contention, masked weak
publications and weak-pull recovery, asynchronous RESET, startup and
power loss and restoration. A fixed-seed 512-step trace per power mode
combined all clock and RESET symbols. The retained test suite also
rechecked interval union and advancement against exact sets, RESET
weak pulls and contention, and startup/restoration at all four clock
symbols.

### Deterministic wired timebase

A wired Workbench Clock Source fed CD4060 pin 11 at 32,768 Hz.
CD4060 pin 3 fed CD4027 clock pin 3 and CD4027 Q fed CD4017 clock
pin 14. An injected time source and Workbench oscilloscope confirmed
every one of 163,840 input half-cycle edges per power mode over
2.5 simulated seconds, with timestamps equal to integer multiples
of 1/65,536 second. CD4060 Q14 changed at 0.25-second intervals
from 0.25 s through 2.50 s. CD4027 Q changed at 0.25, 0.75, 1.25,
1.75 and 2.25 s. CD4017 decoded counts 0 through 3, advancing on
the CD4027 rising edges at 0.25, 1.25 and 2.25 s. Both power modes
matched the same expected trace.

### Evidence and limits

The wired check measures ideal simulated time with an injected source
and a single downstream decade. Wall-clock scheduling accuracy,
physical oscillator behavior, and a full six-digit clock using this
candidate chain were outside the focused verification. The oracle
checks the directed and fixed-seed histories and the full definite
count domain. Possible uncertain histories are unbounded.
The first restricted Debug attempt could not start Xcode's Swift
macro plug-in service. The native rerun succeeded. The build's App
Intents metadata warning and test host's auto-shortcut service
messages had no test or build failures associated with them.

The candidate, test-only verification copy, commands, logs, native
Xcode result bundles and identity comparisons are retained in
`referenced-chatgpt-conversation-this-is-an-18/work` in the
28 November Codex workspace. The canonical checkout's 116 other
tracked and unignored files were verified byte for byte against
Phase 5B.4. The Phase 5B.5c status entry is the only canonical
change. Phase 5B.5c ends here.


## Phase 5B.5d CD4060 comparison and adoption gate on 28 November 2026

### Provenance and native Debug regression

Compared the exact canonical Phase 5B.4 implementation with the exact
Phase 5B.5c verification tree on the arm64 WORK Mac, macOS 27.2.1,
Xcode 27.2 (27B52). The canonical checkout was checked against the
Phase 5B.4 snapshot, including existing local changes. The candidate
has correlated clock histories, cached output pins and masks, and
inline contiguous intervals. Its verified production source excludes
the discarded singleton fast path.

- Phase 5B.4 CD4060 SHA-256:
  `0c62f09049a61105414d219783ad9ee3bf6346c9b47ca2db8bf9f122cfe03e04`
- Phase 5B.5c CD4060 SHA-256:
  `cacf5bc008b2d8581b9825607db9eabc475715960a57c5d90244576c50bd0983`

| Isolated tree | Tests | Suites | Executions | Failures / skips |
| --- | ---: | ---: | ---: | ---: |
| Canonical Phase 5B.4 | 285 | 51 | 535 | 0 / 0 |
| Exact Phase 5B.5c candidate | 293 | 52 | 562 | 0 / 0 |

Both runs matched their historical test, suite and parameterized
argument identities exactly. The candidate preserved all canonical
identities. The timing harness was excluded from regression counts.

### Benchmark method

Used one byte-identical benchmark in both isolated trees, with Debug
and Release testability enabled and native arm64 execution. The
original five-workload fixture was reused with an exact serviced-time
assertion outside the timed region. Each workload ran one warmup
followed by five measured trials per binary in each pass. Builds were
reused on the reverse pass, with runs serialized. First-pass Debug was
canonical then candidate, and Release was candidate then canonical.
Both orders were reversed for the repeat. Changes compare median
candidate wall time with canonical wall time. Negative is faster.

The four isolated workloads each ran 262,144 cycles with direct CD4060
pin drives and checked the final Q14. The wired workload used the
explicit-power Workbench path, driving CD4060 into CD4027 from a
32,768 Hz Clock Source. It checked stable, advancing service to exactly
1 simulated second (65,536 half-cycle events) and both final outputs.
Both Debug regressions also checked output transitions immediately
before and at the same expected simulated times through 2.25 s. The
candidate additionally passed the Phase 5B.5c edge-by-edge timebase
verification in both power modes.
### First order

| Build | Workload | Phase 5B.4 median [range], ms | Phase 5B.5c median [range], ms | Change |
| --- | --- | ---: | ---: | ---: |
| Debug | definite | 418.70 [414.77–419.84] | 422.68 [407.58–426.37] | +0.9% |
| Debug | partial-reset | 593.21 [589.51–598.70] | 586.82 [583.97–588.40] | -1.1% |
| Debug | partial-clock | 418.24 [415.02–420.24] | 439.18 [428.70–441.66] | +5.0% |
| Debug | unknown | 387.73 [381.74–396.28] | 398.90 [395.96–400.51] | +2.9% |
| Debug | wired | 1,746.77 [1,734.88–1,784.89] | 1,749.93 [1,724.38–1,756.64] | +0.2% |
| Release | definite | 69.42 [68.51–70.15] | 36.28 [35.92–36.36] | -47.7% |
| Release | partial-reset | 82.19 [81.82–82.57] | 50.20 [49.25–65.48] | -38.9% |
| Release | partial-clock | 76.47 [75.58–77.13] | 41.47 [40.95–41.76] | -45.8% |
| Release | unknown | 72.01 [71.80–72.17] | 37.30 [36.28–37.63] | -48.2% |
| Release | wired | 267.63 [265.63–268.57] | 263.96 [261.83–264.62] | -1.4% |

### Reverse order

| Build | Workload | Phase 5B.4 median [range], ms | Phase 5B.5c median [range], ms | Change |
| --- | --- | ---: | ---: | ---: |
| Debug | definite | 412.59 [409.94–417.55] | 416.79 [411.42–420.47] | +1.0% |
| Debug | partial-reset | 597.07 [592.94–600.61] | 592.27 [588.77–600.61] | -0.8% |
| Debug | partial-clock | 413.79 [411.73–415.35] | 438.99 [432.85–440.07] | +6.1% |
| Debug | unknown | 394.64 [390.71–413.90] | 399.60 [396.98–416.05] | +1.3% |
| Debug | wired | 1,770.77 [1,756.91–1,789.34] | 1,769.35 [1,740.20–1,783.50] | -0.1% |
| Release | definite | 70.96 [70.40–79.86] | 36.18 [35.77–36.47] | -49.0% |
| Release | partial-reset | 81.84 [81.61–82.79] | 50.72 [49.87–65.93] | -38.0% |
| Release | partial-clock | 73.30 [73.08–73.79] | 41.42 [41.17–42.03] | -43.5% |
| Release | unknown | 69.10 [68.74–70.52] | 36.50 [36.43–36.68] | -47.2% |
| Release | wired | 264.71 [262.65–264.84] | 264.28 [262.09–266.57] | -0.2% |

### Decision, tradeoffs and limits

Adopt the exact verified candidate. The four isolated Release cases
improved in both orders with disjoint trial ranges. Definite improved
47.7–49.0%, partial RESET 38.0–38.9%, partial clock 43.5–45.8%, and
full unknown 47.2–48.2%. The fragmented partial-RESET candidate had
an upper-tail trial near 66 ms in each order, still below the fastest
canonical trial. Wired Release improved 1.4% then 0.2% (3.67 ms and
0.43 ms), and the repeat's ranges overlapped. Wired Debug changed
+0.2% then −0.1%, with overlapping ranges. These are small wired
differences, with no material repeatable regression or established
practical wired speedup.

Debug partial clock was repeatably 5.0–6.1% slower (21–25 ms per
262,144 cycles), with disjoint ranges in both orders. Debug definite
rose 0.9–1.0%, full unknown rose 1.3–2.9%, and partial RESET fell
0.8–1.1%. Accept the isolated Debug costs given the verified
four-state behavior, large Release improvements and stable wired
results. The earlier inline-interval comparison measured 16 extra bytes
across two stored bucket fields and fewer requests for nonempty
range buffers on its partial-clock fixture. Whole-process memory and
allocation counts were outside this comparison.

These are short, fixed fixtures on one host. The wired run measures
Workbench service of ideal simulated time for one divider and one
flip-flop. Physical oscillator timing, UI scheduling at real-time
rates and full six-digit clock performance remain unverified.

### Canonical adoption and git status

Copied the verified `SimulationCore/Components/CD4060.swift`,
`CMOS4000SimulatorTests/CD4060PowerTests.swift` and
`CMOS4000SimulatorTests/CD4060FinalVerificationTests.swift` byte for
byte. Verified the remaining canonical source and project files
against the pre-adoption snapshot. The benchmark harness stayed in
the isolated trees. The full native arm64 Debug suite passed all 293
test identities, 52 suites and 562 executions with zero failures or
skips, matching the verified candidate including parameterized
arguments. The standard Release app built with the project's normal
Release settings and an arm64 destination. Its executable is Mach-O
arm64.

Git remains on `main...origin/main` at
`06bb45b8657a7b113e19732f74874bf67b5507fb`, with local changes and
nothing staged. Relative to the starting worktree, the source and
power test are modified and the final verification test is untracked.
This entry extends the already modified `PROJECT_STATUS.md`.
The ten previously modified paths and two previously untracked paths
remain present. `git diff --check` passed.

Native result bundles, raw benchmark trials, identity lists, build
logs and source checks are in the 28 November Codex workspace under
`referenced-chatgpt-conversation-this-is-an-19/work`.
Phase 5B.5d ends here.

## Phase 5C.2 shared clock sample distribution on 29 November 2026

Started from clean `main` at `5fd69b1719666dccc23481d37a30d60ca49ee589`.
The local upstream and live GitHub branch matched. The arm64 Debug
checkpoint export reproduced 293 tests, 52 suites and 562 executions
with zero failures or skips on macOS 27.2.1 and Xcode 27.2 (27B52).

### Implementation

The engine captures an immutable clock sample at the settled electrical
boundary of each evaluation pass, after switch-link stabilization and
any discrete DC overrides. Each participating pin reads the latest
sample from its resolved island stream. The identity comprises a
runtime stream UUID and a strictly increasing ordinal. Samples
include the resolved symbol and the legacy winning-driver observations
for X, or potential-driver observations for Z. Distinct islands have
independent identities, including unwired inputs and nets with equal
names and symbols. A standalone input adapter supports direct pin
fixtures.

An unchanged set of live pin objects carries its stream across an
equivalent Workbench rebuild. A switch merge, split or changed pin
membership creates a fresh stream and retires the displaced streams.
Captures occur synchronously, so a provisional resolution or an old
stream value cannot be delivered by the engine. Per-pin power epochs
record receiver invalidation separately from the island sample.
Restoration reuses the island's current observation without creating
a clock event for its other receivers. Existing power and receiver
logic still governs seeding, control changes and edge detection.

A relevant same-symbol X/Z publication can keep resolution running
even when drive symbols are stable. Ordinary drive calls, publications
masked by a stronger tier and definite repeats do not create samples.
Each accepted publication is bounded by the existing settle iteration
limit. Multiple writes before resolution expose the final observation.
The distribution retains one current sample per island and performs
no joint-state enumeration. Phase 5C.2 provides publication-boundary
metadata only. Binary-choice sharing, derived branch payloads and
branch-conditioned carry remain for subsequent phases.

### Verification

The full native arm64 Debug suite passed 300 tests across 53 suites and
573 executions, with zero failures or skips. All 293 baseline test
identities, 52 suite identities and 373 parameterized argument
identities were preserved. Seven new tests provided 11 additional
executions. They compared the two observation streams at each
evaluation boundary and checked fan-out, independent nets, strong
contention, weak takeover and masking, same-symbol X/Z publications,
repeated settling, switch merge/split, equivalent Workbench rebuild,
actual rewire and legacy edge behavior, all four clock levels at
power restoration, unwired/direct input, late attachment and discrete
DC override. A test-only derived source published two metadata-only
events without advancing simulated time. Both registration orders
delivered each event once to both receivers. The original CD4060
component source and synchronous carry implementations are unchanged.

The standard Release application built with normal project settings.
Its universal executable includes arm64 and x86_64. Xcode emitted
the existing App Intents metadata warning.

### Native Release performance

The Phase 5B.5d harness ran separately with Release testability
enabled, one warmup and five measured trials per workload in each
order. The wired fixture reached exactly one simulated second at
32,768 Hz, with identical asserted final divider and flip-flop
outputs. Medians in milliseconds compare checkpoint to Phase 5C.2.

| Workload | Checkpoint first | Phase 5C.2 first |
| --- | --- | --- |
| Isolated definite | 37.16 → 36.72 (−1.2%) | 36.81 → 36.77 (−0.1%) |
| Partial reset | 51.06 → 50.26 (−1.6%) | 51.15 → 51.29 (+0.3%) |
| Partial clock | 42.56 → 42.27 (−0.7%) | 42.25 → 41.86 (−0.9%) |
| Unknown | 37.27 → 37.48 (+0.6%) | 37.09 → 36.91 (−0.5%) |
| Wired | 281.75 → 281.18 (−0.2%) | 274.37 → 275.23 (+0.3%) |

The wired differences changed sign with run order. These workloads
showed no repeatable Release slowdown. Runtime work includes one
observation comparison per captured island per evaluation pass,
topology rebinding on membership changes and an extra resolution
when an effective metadata-only publication requires it. Whole-app
memory, Debug microbenchmarks and larger fan-out performance were
outside this measurement.

The native result bundles, test identity comparison and raw benchmark
trials are retained under `work/phase5c2` in the 29 November Codex
workspace `referenced-chatgpt-conversation-this-is-an`. Phase 5C.2
ends here. No commit or push was made.

## Phase 5C.3a bounded joint-state correlation on 29 November 2026

Started from `main` at `5fd69b1719666dccc23481d37a30d60ca49ee589`
with the complete uncommitted Phase 5C.2 implementation. A snapshot of
the canonical tracked and unignored files reproduced 300 tests in
53 suites and 573 native arm64 executions with zero failures or skips
on macOS 27.2.1 and Xcode 27.2 (27B52).

### Foundation

`BoundedClockRelations` accepts the immutable Phase 5C.2 shared
samples. For each dependency group it stores joint rows of encoded
receiver states and realized binary stream levels. A fresh X or Z
branches once per stream and the receivers in that group share its
choice. Unrelated streams in a group supply independent choices, and
distinct groups advance independently. Startup and restoration seed
the previous level without an edge. A control-only update transforms
state without clock replay. Receiver watermarks incorporate attachment
and power epochs, with an optional ordinal fence for a new binding to
a live stream. An invalidation can preserve state or supply an
independent replacement range, including an entire device domain.

Stable group and receiver keys order admission and candidate traversal.
Exact rows merge by full state and level equality. The group
preflights the candidate product, including independent state
replacements, and checks row and fragment admission before retaining
each new row. Default limits are 16 receivers, 64 exact rows and
256 candidate rows per group boundary, 64 normalized interval
fragments per receiver projection across its level buckets, and
4,096 retained exact rows and 16,384 explicitly stored state fragments
across the coordinator. Each exact row charges one fragment per
receiver. Empty sets and full finite domains have an implicit form.

An overflow projects all predecessor rows, then applies a sound
coarse transition to each receiver lane conditioned on its stream's
level. An overflowing interval union takes a hull or a full domain.
Coarse maps use a caller-supplied interval cover, or the full domain
when an ambiguous input has no map. Projected lanes use a linear
pass over configured receivers and their bounded intervals. This
work is separate from the exact candidate budget. Diagnostics record
widening reasons, reserved and evaluated candidate peaks, retained
rows and stored fragment peaks. Recovery requires a unanimous state
for every lane and room for the independent current stream choices.

The coordinator is opt-in with a fixed set of receiver definitions.
Callers provide stable keys, complete dependency groups, state domains
and transition maps. The foundation covers exogenous clock samples,
deterministic receiver rules and independent invalidation ranges.
Dynamic group composition, arbitrary branch-dependent controls,
derived dependency payloads and synchronous carry integration remain
future work. Production receivers and carry still run through their
Phase 5C.2 paths. The optimized CD4060, Workbench UI and archive code
were byte-identical to the Phase 5C.2 snapshot.

### Verification

The direct binary oracle compared full state and stream-level tuples
after each boundary for 320 exhaustive traces, with alternate
registration orders. A separate fixed-seed 512-boundary trace checked
exact equality or containment of every oracle world after widening.
Directed tests exercised LOW–X/Z–LOW and LOW–X/Z–HIGH, shared and
independent streams, mixed rising and falling edges, repeated and
stale delivery, control-only updates, power loss and restoration,
attachment fences, deduplication and deterministic recovery.

Resource tests reached 16 exact receivers, 64 group rows,
256 actually evaluated candidates in one group boundary,
64 normalized lane fragments, 4,096 coordinator rows and
16,384 stored state fragments. They exercised below-limit operation
and above-limit fallback, including preflight rejection of a
512-candidate product and storage pressure under reversed
registration. Widened projections contained the known feasible
states and preserved the current clock-bit conditioning.

The final native Debug run passed 310 tests in 54 suites and
586 executions, with zero failures or skips. The result tree
preserved all 300 baseline test identities, 53 suite identities,
and 379 parameterized argument identities. Ten new tests added
13 executions. The standard Release application built with
normal project settings, producing a universal executable with
arm64 and x86_64 slices.

### Foundation cost

A disposable, optimized native arm64 harness exercised 65,536
sample boundaries per trial, with one warmup and five timed trials.
These figures measure an opted-in foundation group, including sample
and boundary construction, updates, and accounting.

| Synthetic group | Median elapsed | Peak exact rows | Peak evaluated candidates | Peak stored fragments |
| --- | ---: | ---: | ---: | ---: |
| One receiver, definite clock | 107.79 ms | 1 | 1 | 1 |
| Eight receivers, shared definite clock | 291.76 ms | 1 | 1 | 8 |
| Eight receivers, shared sustained uncertainty | 353.97 ms | 64 | 65 | 512 |

The production definite path bypasses this coordinator. The synthetic
timings do not measure Workbench or chip-model overhead. Native
result bundles, the identity comparison and raw benchmark data are
in `work/phase5c3a` in the 29 November Codex workspace
`referenced-chatgpt-conversation-this-is-an`. Phase 5C.3a ends here.
All changes are local and uncommitted.

## Phase 5C.3b architecture stop on 29 November 2026

The checkout remains at `5fd69b1719666dccc23481d37a30d60ca49ee589`
with the local Phase 5C.2 and 5C.3a implementation. A snapshot
reproduced 310 tests, 54 suites and 586 native arm64 executions with
zero failures or skips. The result tree matched the Phase 5C.3a
tests, suites and parameterized argument identities. The standard
Release build of the unchanged application passed and produced a
universal executable with arm64 and x86_64 slices.

Integration stopped at the foundation's transition contract.
`ClockRelationRule.step` receives only one receiver's state and clock
transition. Experiment C requires the tens receiver to take different
actions from the same local inputs. After the first LOW–X–LOW
excursion from 08, its state is 0 and the prior clock is LOW in
both predecessor rows. On a possible rise in the second excursion,
the tens receiver must hold in the 08 row and advance in the 09 row.
That distinction requires branch-conditioned carry from the frozen
predecessor tuple.

A disposable native arm64 harness exercised the existing
`BoundedClockRelations` transition contract without widening and
compared it to independent enumeration of the binary choices.

| Carry input given to the tens rule | Combined counts |
| --- | --- |
| Uniform HIGH (inhibit) | 00, 08, 09 |
| Uniform LOW (enable) | 08, 09, 10, 19 |
| Branch-conditioned oracle | 08, 09, 10 |

Publishing carry from a partially updated row would make the result
depend on receiver iteration order. A foundation revision needs a
bounded transition at the whole-row boundary, with read-only
predecessor state and separately produced successor rows. Group
lifecycle also needs an import or repartition contract for complete
live histories. The current coordinator registers fixed groups from
single initial values, while the existing per-counter histories
retain clock-conditioned state sets.

Production integration, post-migration acceptance experiments and
matched performance measurements remain pending. The disposable
harness and native baseline artifacts are in `work/phase5c3b` in the
29 November Codex workspace `referenced-chatgpt-conversation-this-is-an`.

## Phase 5C.3b.1 atomic whole-row transitions on 29 November 2026

The local Phase 5C.2 and 5C.3a baseline at `5fd69b1` reproduced
310 tests in 54 suites and 586 native arm64 executions, with zero
failures or skips. The original Phase 5C.3b harness again produced
00, 08, 09 with uniform inhibit and 08, 09, 10, 19 with uniform
enable. The independent branch-conditioned result was 08, 09, 10.

An optional whole-row rule claims selected receiver lanes for one
boundary. It reads the immutable predecessor, effective inputs after
attachment replacements, realized current stream bits, and each
receiver's transition. The rule constructs a complete patch for its
owned lanes, and the coordinator combines it with locally evaluated
lanes before admitting any successor. Indexed alternatives allow
bounded nondeterminism without materializing an unbounded result
list. Exact deduplication compares complete receiver and level tuples.
The declared alternative bound participates in candidate preflight
alongside clock choices and independent replacement states. All six
Phase 5C.3a resource limits remain in force.

A rejected exact expansion projects every predecessor and applies
the owned lanes' sound interval covers or their full domains. That
fallback retains clock-level conditioning and uses the existing
fragment admission checks. Whole-row boundaries leave a widened
group in its coarse form. Recovery can still use the existing
convergence checks on receiver-local boundaries. Group lifecycle and
live-history transfer remain outside this phase.

Synthetic BCD and binary cascades compute active-LOW carry through
the frozen predecessor tuple. A separate projection of the committed
states represents post-edge carry. The X and Z traces from 08 both
produce exactly 08, 09, and 10. The binary oracle also checked 2-,
3-, and 6-stage up/down cascades, shared and independent clocks,
reversed registration and evaluation order, repeated and stale
deliveries, and asynchronous state changes. Branch tests exercised
63, 64 and 65 distinct rows and 254, 256 and 258 candidate attempts.
The over-budget candidate case entered the coarse path before any
rule call. A sustained widening trace retained every oracle state.

Production CD4510 and CD4516 still use their existing counter and
carry paths. Evidence is retained in `work/phase5c3b1` in the
29 November Codex workspace `referenced-chatgpt-conversation-this-is-an`.

The final native Debug regression passed 316 tests in 55 suites
and 593 executions, with zero failures or skips. All 310 baseline
test identities and parameterized arguments were preserved. The
standard Release build passed and includes arm64 and x86_64.

## Phase 5C.3b.1a performance verification on 29 November 2026

The local Phase 5C.3b.1 checkpoint at `5fd69b1` reproduced 316 tests,
55 suites and 593 native arm64 Debug executions with zero failures or
skips. All identities matched the previous Phase 5C.3b.1 run. The
benchmarks compared isolated Phase 5C.3a and Phase 5C.3b.1 snapshots on
macOS 27.2.1, Xcode 27.2 and Apple Swift 6.4.2. Builds were matched by
configuration. Standalone Debug used `-Onone -g` and Release used
`-O`. Runs were serialized in both orders, with one warm-up and five
measured trials per workload. Each foundation trial timed 65,536
prebuilt sample boundaries. Setup and correctness checks were
outside the monotonic elapsed time.

| Workload | Debug median change, first / reverse | Release median change, first / reverse |
| --- | --- | --- |
| Local one receiver, definite | +3.1% / +4.8% | +0.1% / +2.2% |
| Local eight receivers, definite | +1.3% / +2.7% | +2.2% / +0.05% |
| Local eight receivers, uncertain | −0.01% / −0.4% | +0.5% / +2.5% |
| Production CD4060 definite | +0.4% / −0.4% | −0.1% / −1.9% |
| Production wired 32,768 Hz | −0.6% / +1.9% | +1.5% / −1.5% |

The production definite and wired gate passed in both configurations.
The one-receiver Debug local cost repeated across orders. The local
exact-transition source now performs optional row dispatch and shared
successor admission. The benchmark does not isolate those costs
instruction by instruction. The unchanged CD4060 unknown fixture
measured −8.5% and −2.8% in Release. The prior implementation's
first-order trials had a wider range, and the measured difference
varied with order. All five production cases passed their state
checks, including exact serviced time and final divider and
flip-flop outputs in the wired case.

Exact whole-row results covered two, three and six BCD and binary
stages, alternating up and down blocks with definite clocks or mixed
X and Z. The six-stage uncertain Release medians ranged from 1,255.01
to 1,263.99 ms per 65,536 boundaries. These exact workloads reached
16 rows and 96 stored fragments with six receivers. The sustained
widened two-stage BCD workload took 127.07 and 127.69 ms in Release,
with 64 peak rows, 65 peak evaluated candidates, 128 stored fragments
and one row-limit widening per trial. Its widened lanes contained
the packed-number oracle's feasible states.

The pressure-and-recovery workload reached 64 rows and 256 evaluated
candidate attempts in both orders, with 1,024 row-cap widenings and
1,024 candidate-cap preflight rejections per trial. The fixture
checked containment after each kind of overflow and recovered
through receiver-local reset. Release pressure medians were 160.82
and 162.54 ms per 65,536 boundaries. Separate timing grouped the
pressure transitions by category for attribution within the trace.
Whole-row timings establish a synthetic baseline. The production
models continue to bypass the coordinator.

Raw results, min/median/max timings and rates, diagnostic counts,
regression evidence, source and harness checksums, and scripts are
retained under `work/phase5c3b1a` in the 29 November Codex workspace
`referenced-chatgpt-conversation-this-is-an`. The checkout retains
all previous local changes. This status entry is the only repository
change in Phase 5C.3b.1a.

## Phase 5C.3b.2 lifecycle architecture stop on 29 November 2026

The approved Phase 5C.1 audit distinguishes an actual rewire of a live
receiver from late attachment or power restoration. A live rewire
preserves the old-to-new observation where it can advance the
receiver. The Phase 5C.2 Workbench regression already requires a
LOW-to-Z-to-HIGH wiring edit to advance a CD4510 once. An equivalent
rebuild preserves the sample identity.

The current foundation associates a binary previous level with the
receiver's current stream and stores a separate seeded flag. A
binding change clears that flag and previous-level lookup requires
the same binding. A topology-only boundary can also retire the old
stream's sample and remove its level from the row. This makes the
first observation on the destination stream a seed, even for a
live receiver with valid predecessor history.

A disposable native arm64 fixture rebound two rising-edge receivers
to one new HIGH stream. Both started at count zero. The second had
already sampled HIGH, and the first had sampled LOW, X or Z after an
initial LOW. The topology transaction and first observation were
separate boundaries. The binary oracle used each receiver's old
realization and the new shared HIGH. No widening occurred.

| First receiver's old clock | Oracle count pairs after HIGH | Foundation count pairs |
| --- | --- | --- |
| LOW | (1,0) | (0,0) |
| X | (1,0) | (0,0), (1,0) |
| Z | (1,0) | (0,0), (1,0) |

The definite case loses the required feasible result. In the
uncertain cases every exact predecessor leads to count one, but the
foundation leaves a spurious count-zero branch. Repeating the new
sample and delivering a stale sample from the retired island left
the faulty result unchanged.

Lifecycle implementation stopped at this representation boundary.
The handoff needs each live receiver's prior validity and correlated
binary level to survive the topology transaction, independently of
the destination stream's delivery watermark. Those facts can then
be consumed against the first shared observation. Late attachment
and power restoration still seed. The same distinction must carry
through widened projections before live-history import, split/rejoin
lineage, and lifecycle resource accounting can be verified.

Witness source, output and build evidence are retained under
`work/phase5c3b2` in the 29 November Codex workspace
`referenced-chatgpt-conversation-this-is-an`. Phase 5C.3b.1a
performance evidence remains in its original directory. Lifecycle
acceptance and matched lifecycle measurements remain pending.

The checkpoint remained at 5fd69b1719666dccc23481d37a30d60ca49ee589.
Native arm64 Debug reproduced 316 tests, 55 suites and 593
executions with zero failures or skips. All prior identities and
arguments matched. The standard Release build of the preserved
baseline passed and includes arm64 and x86_64. This status entry
is the sole repository change.

## Phase 5C.3b.2a receiver clock-history continuity on 29 November 2026

Started from the local checkpoint
`5fd69b1719666dccc23481d37a30d60ca49ee589` and reproduced 316 tests,
55 suites and 593 native arm64 Debug executions, with zero failures
or skips. The retained Phase 5C.3b.2 witness reproduced the incorrect
count pairs. The corrected native witness returned only (1,0) for a
LOW, X or Z predecessor followed by the joined HIGH stream.

The foundation now distinguishes invalid history, a receiver following
its current stream, and a live handoff awaiting destination delivery.
During a handoff, exact rows store the prior binary bit alongside
the correlated receiver count. Widened lanes keep the prior-bit
conditioned intervals. The stream registry retains current identities
and watermarks separately. A topology-only boundary preserves the
pending predecessor without advancing a receiver. Repeated rewires
preserve it until eligible delivery. A new attachment, explicit
invalidation, state replacement or power transition discards the
obsolete clock history. An equivalent rebuild preserves a consumed
sample and any pending ordinal fence.

An observation already established on the destination can be
delivered to a newly bound receiver without replay for following
peers. A fresh uncertain destination supplies one shared choice.
A retired stream is removed when its final receiver leaves, and
its observations are ignored while unbound. Stream identity reuse
remains governed by the Phase 5C.2 producer contract. Whole-row
rules still evaluate a frozen predecessor. Receiver-level continuity
works within the existing fixed group model. Group repartition and
general live-history import remain future work.

Five new tests checked 26 additional executions. The binary oracle
covered all 16 pairs of four-state observations for rising and
falling rules, repeat and stale delivery, multiple topology
boundaries, established and fresh destinations, independent
predecessors, reversal of registration order, explicit invalidation
and power restoration. The limit fixture retained 64 exact prior
rows, then verified both clock-conditioned ranges after widening
and across rebinding. The branch-conditioned BCD trace from 08
retained only 08, 09 and 10 for X and Z with a live rewire.

The full arm64 Debug suite passed 321 tests, 56 suites and 619
executions with zero failures or skips. All 316 baseline test
identities and all parameterized arguments matched. The normal
Release app build passed with arm64 and x86_64 slices. Production
counter, engine, scheduler, UI and archive sources, including
CD4060, are byte-identical to the starting snapshot.

### Performance and storage

Matched native Debug and Release runs timed 65,536 prebuilt
boundaries per trial, one warm-up and five measured trials per order.
They covered one and eight local receivers, two-, three- and
six-stage atomic cascades, and sustained widening. The eight-receiver
uncertain Debug case took +0.99% and +3.70% versus baseline. Release
receiver-local medians ranged from −2.64% to +3.48% across orders.
The direction and magnitude of several differences changed with
run order. The Release live-rebind fixture took 79.18 and 79.05 ms
per 65,536 boundaries, including 32,768 new streams. Its final count
was 16,384 and only the current stream and no pending entries
remained. Benchmark resource high-water marks and widening reasons
matched the baseline on equivalent fixtures.

Exact row stride increased from 16 to 24 bytes, and widened lane
stride remained 24 bytes. Ordinary exact rows hold a nil optional
map. Pending maps have one entry per affected receiver represented
by the already charged exact state fragments. They are bounded at
1,024 entries per exact group and 16,384 coordinator-wide, and are
released on delivery or invalidation. A disposable allocator probe
measured about 98, 160, 224 and 384 allocated bytes per map at 1, 4, 8
and 16 entries. Those heap measurements exclude whole-process
resident memory and transient copy-on-write storage.

Both witnesses, test bundles, source checksums and raw benchmark
and storage trials are retained under `work/phase5c3b2a` in the
29 November Codex workspace `referenced-chatgpt-conversation-this-is-an`.
The Phase 5C.3b.1a performance evidence remains intact.

Two Release workloads exceeded +5% in one main order. A targeted
rerun with matched compiler flags, both orders and the same trials
measured +1.37% and +1.64% for the two-stage uncertain cascade, and
+2.49% and +0.61% for the three-stage definite cascade. The large
single-order differences did not repeat. Follow-up raw logs are in
`work/phase5c3b2a/followup`.

Phase 5C.3b.2a ends here with uncommitted local changes.

## Phase 5C.3b.2b live-history architecture stop on 29 November 2026

The in-scope receiver-local donor history retains correlated state
and clock candidates and a receiver-local sample ordinal.
`SharedClockSampleID` independently identifies the electrical
stream and its publication ordinal. The receiver-local history
does not record which shared publication its local ordinal consumed.
Receiver clock continuity from Phase 5C.3b.2a handles a live handoff
with known binding information. It cannot recover an absent receipt.

A disposable native arm64 witness used the unchanged
`CorrelatedClockHistory` transition logic and exposed its private
snapshot for inspection. Source observations X at ordinals 2 and 4
had identical symbols and driver provenance, as can occur with an
ordinary drive away and back between them. Two synthetic donors
had both seen LOW and one X while reset was asserted. They had
identical local ordinal 2 and exact pairs (0, LOW) and (0, HIGH)
when reset was released. One donor's last delivered source sample
was X at source ordinal 2. The other donor had consumed the
destination's current X at source ordinal 4.

| Donor | Correct treatment at transfer | Possible counts |
| --- | --- | --- |
| Last consumed shared ordinal 2 | Deliver shared ordinal 4 once | 0, 1 |
| Last consumed shared ordinal 4 | Suppress duplicate delivery | 0 |

The electrical sample, driver provenance, device candidates,
previous binary levels and local ordinal therefore cannot
determine which treatment is required. Replaying can fabricate a
rise, while suppressing can discard a feasible rise. This ambiguity
occurs below all resource limits. A wider count range cannot verify
sample continuity. The current joint foundation also derives each
following receiver's watermark from a single group stream cursor.
Transfer of distinct consumption frontiers on one stream needs
receiver-level receipts or a proven common delivery boundary.

Implementation stopped at the transfer contract. A donor with a
proven last-consumed shared identity can provide the information
needed for a loss-aware transfer. A receiver-local snapshot without
that evidence needs an explicit import policy before lifecycle
work can continue. The continuity correction, historical
performance evidence and all existing local implementation and
test files are preserved. Lifecycle implementation, lifecycle
acceptance experiments and matched lifecycle benchmarks remain
pending.

The witness, source checksums and native test and build artifacts
are retained under `work/phase5c3b2b` in the 29 November Codex
workspace `referenced-chatgpt-conversation-this-is-an`.

The checkpoint remained at 5fd69b1719666dccc23481d37a30d60ca49ee589.
Native arm64 Debug reproduced 321 tests, 56 suites and 619
executions with zero failures or skips. Every baseline identity
and argument matched. The standard Release build passed with
arm64 and x86_64 slices. This status entry is the sole repository
change.

## Phase 5C.3b.2b.1 shared sample receipts on 29 November 2026

The local checkpoint at `5fd69b1` reproduced 321 tests, 56 suites
and 619 native arm64 Debug executions with zero failures or skips.
The original witness again showed identical local candidates and
ordinal 2 for donors that consumed different shared publications.

The opt-in receiver-local API records a shared sample ID, attachment
and power epochs, and its associated local ordinal only after
consumption succeeds. Plain local observations retain their existing
ordinal semantics and have no shared receipt. Invalidation or a
subsequent unproven local observation obsoletes a prior receipt. The
shared API takes the active stream and epochs from the caller.
The transfer preflight distinguishes missing or obsolete receipts,
stale destinations and missing uncertain row correspondence. A
receipt proves consumption and leaves historical row correspondence
as a separate prerequisite for a later import.

The joint foundation keeps the group stream cursor for receivers at
the common frontier. A selective delivery freezes each skipped
live receiver's previous bit with its state and retains its earlier
ordinal on the same stream. It does not advance that receiver's
receipt. Delivery of the current publication to a lagging receiver
uses the electrical bit already held in each exact row. Widened lanes
conservatively project the same bit and retain the receipt
independently of state precision. The separate ordinal is released
when the receiver catches up, moves to another stream or loses
clock validity. Normal broadcast use leaves it empty.

The retained electrical word is the current publication. Delivery of
a superseded sample is rejected as stale. A donor entering an
uncertain established relation needs explicit historical row
correspondence. The transfer preflight returns unsupported where
that evidence is absent. General history import and dependency-group
lifecycle remain future work. Production call sites, clock
publication, chip models and scheduler logic continue on their
existing paths.

The corrected X and Z witnesses consumed ordinal 4 once for donor A,
yielding (0, LOW), (0, HIGH) and (1, HIGH). Donor B retained only
(0, LOW) and (0, HIGH) on duplicate delivery. Six new tests checked
13 executions. They covered receipt creation and invalidation,
mixed rising and falling receivers, publication provenance and
shared current realizations, delayed and stale delivery, attachment
and power epochs, and exact and widened state containment.
The earlier atomic carry and live handoff witnesses still passed
in the full regression.

The final native arm64 Debug suite passed 327 tests, 57 suites and
632 executions with zero failures or skips. Every baseline test and
parameterized argument identity matched. The standard Release
build passed and includes arm64 and x86_64.

### Performance and storage

Matched native arm64 Debug and Release trials timed 65,536 prebuilt
boundaries with a warm-up and five measured trials in each order.
The new Release common-frontier fixture took 89.79 and 93.52 ms.
The distinct-frontier fixture took 100.37 and 106.30 ms and reached
64 retained rows, 66 reserved candidates, 65 evaluated candidates,
128 state fragments and one row-limit widening in each trial.
These fixtures characterize different input traces.

Release initially showed +5.88% for the one-receiver definite case
and +5.63% for the two-stage definite cascade. In reverse order
these changed by +0.81% and −1.03%. Targeted retests measured +0.49%
and +0.41% for the one-receiver case, +0.49% and −1.82% for the
two-stage case, and +1.31% and +1.40% for the eight-receiver
uncertain case. The larger increases did not repeat. Benchmark state
checks and common-workload resource diagnostics matched.

Exact row and widened lane strides remain 24 bytes. The local Int
history stride increased from 32 to 40 bytes. The joint receiver
stride increased from 152 to 168 bytes for the optional earlier
ordinal. The local status occupies 8 inline bytes and an opt-in
consumed receipt used approximately 96 heap bytes in the allocator
probe. Selective delivery can temporarily retain the preceding
active sample table while publishing a new version. An isolated
copy-on-write probe measured approximately 192, 1,023 and 2,046
bytes for tables of one, eight and sixteen streams. These are
allocator estimates for the tested table shapes. Ordinary broadcast
delivery keeps the group cursor and skips the extra table snapshot.
No archived publication sequence is kept.

The native results, original and corrected witnesses, source
checksums, raw trials and allocation probes are retained under
`work/phase5c3b2b1` in the 29 November Codex workspace
`referenced-chatgpt-conversation-this-is-an`.
Phase 5C.3b.2b.1 ends here with uncommitted local changes.

## Phase 5C.3b.2b.2 historical row correspondence stop on 29 November 2026

The Phase 5C.1 audit, three earlier architecture stops and corrected
native regressions were reviewed. The checkout and local changes
matched the preceding receipt phase. SHA-256 manifests matched all
29 production chip, engine, net, pin, distribution and Workbench
paths against the preserved Phase 5C.3b.1a snapshot. The receipt
phase source and harness checksums also verified.

A new disposable native arm64 witness advanced two rising-edge
receivers through LOW–X–LOW. One history used a common old stream
and the other used two independent old streams. Both histories
then rebound to the same new stream and consumed the same definite
LOW at the same attachment epoch. No resource widening occurred.

| Historical clock choices | Exact joint counts after rebinding |
| --- | --- |
| Shared | (0,0), (1,1) |
| Independent | (0,0), (0,1), (1,0), (1,1) |

The local projections were identical, including the LOW-conditioned
counts {0,1} of each receiver. Each corresponding shared receipt was
also identical. The existing transfer preflight returned
`alreadyConsumed` for both histories even when row correspondence
was explicitly required and absent. Its missing-correspondence check
is gated by the current electrical symbol being X or Z. A definite
present clock can therefore bypass that check while historical
uncertainty still changes the joint relation.

The delivery receipt proves that the current electrical observation
must be suppressed. Exact lifecycle admission additionally needs
evidence linking the donor and destination rows, or proof that their
histories are independent. Projecting the first relation to its local
lanes loses that information even below every resource limit. A
Cartesian merge would admit the impossible mixed counts for the
shared case. Using its diagonal for the independent case would
discard feasible states.

Implementation stopped during the prerequisite admission audit.
An exact transfer must carry or verify row correspondence independently
of the current symbol. Where source lineage is unavailable, an
explicit unsupported result or an authorised conservative transfer
with established sample continuity is required. The planned lifecycle
transactions, lifecycle oracle experiments and lifecycle measurements
remain pending. The disposable witness, oracle output, checksums and
native artifacts are retained under `work/phase5c3b2b2`.

Native arm64 Debug reproduced 327 tests, 57 suites and 632
executions with zero failures or skips. All 327 baseline test
identities and 421 parameterized argument identities matched. The
atomic carry, live continuity and receipt witness suites passed.
The standard Release build passed with arm64 and x86_64 slices.
The repository remains at 5fd69b1719666dccc23481d37a30d60ca49ee589.
This status entry is the sole repository change.

## Phase 5C.3b.2b.2a transfer-contract audit stop on 29 November 2026

The audit reviewed the four prior architecture stops, the
Phase 5C.1 contract and the retained historical correspondence
witness. Native arm64 Debug reproduced 327 tests in 57 suites and
632 executions with zero failures or skips. All 327 test identities
and 421 parameterized argument identities matched. The standard
Release build passed. All 29 production SHA-256 checks matched the
preserved Phase 5C.3b.1a manifest.

The original historical witness reproduced for X and Z. Shared
history yielded only (0,0) and (1,1), while independent history
yielded all four pairs. The new shared definite LOW, local
projections, previous bits and consumption receipts matched.
Current preflight returned `alreadyConsumed` even when required
row correspondence was absent. No resource widening occurred.
The earlier atomic carry, live rewire and receipt witnesses all
passed in the baseline suites.

A separate native witness exposed a missing electrical authority
check. Receivers A and B shared the same stream and attachment
and power epochs. A had consumed ordinal 2. B consumed the
current X or Z at ordinal 4 while held at count zero. The receipt
is extracted by receiver key, but the standalone value carries
only electrical scope and observation ordinals. A's receipt
produced `deliver`; presenting B's genuine receipt for A produced
`alreadyConsumed`, even with exact joint rows available.
The independent oracle and actual delivery yielded count 0 on
LOW and 1 on HIGH for A. The substituted receipt would suppress
the feasible HIGH-branch increment. The diagnostic left the
original preflight inputs unchanged.

An independently verifiable transfer needs to bind each receipt
to the receiver and immutable donor snapshot that supplied its
device state. A verified extraction or ownership-bearing envelope
can carry that evidence. Receiver identity alone cannot establish
that an old state and a newer receipt describe the same snapshot.
Historical admission separately needs current-generation row
correspondence, retained joint backing, or proof of independence
at every present electrical symbol.

Implementation stopped at this additional representation limit.
The transfer-contract matrix records exact, conservative and
unsupported cases and their continuity and historical risks.
It covers 14 operations, including merge/split, delayed delivery,
pending histories, atomic controls and resource reclamation.
Admission implementation, corrected acceptance experiments, and
matched performance and storage measurements remain pending.

The witnesses, machine-readable matrix, source checksums and
native artifacts are retained under `work/phase5c3b2b2a` in the
29 November Codex workspace. The repository remains at
`5fd69b1719666dccc23481d37a30d60ca49ee589`. This status entry is
the sole repository change.

## Phase 5C.3b.2b.2a continued, verified transfer admission on 29 November 2026

Reproduced both outstanding native witnesses before editing. After X
or Z historical uncertainty, shared history contained only (0,0) and
(1,1), while independent history contained all four count pairs.
They presented identical LOW-conditioned projections and receipts.
In the ownership witness, presenting B's real ordinal-4 receipt for
lagging A changed the old preflight from deliver to alreadyConsumed,
omitting the feasible HIGH-branch count 1.

The transfer API now takes a sealed receiver handle extracted from an
immutable, transaction-scoped source. Its owner key includes the
source relation identity and receiver key. Its unique lease generation
binds the model, domain, predecessor state and validity, current
sample, receipt, binding, epochs and fence together. An opt-in
fixed-binding local donor also preserves the local ordinal independently
of the shared ordinal. The lease expires on leaving the scope and
frees its backing even if the caller keeps a handle. Existing
production call sites continue using their previous clock paths.

Admission independently reports electrical and historical verdicts.
It rejects a wrong owner, an old snapshot, a mismatched publication
or inadequate electrical proof. An exact historical claim needs the
same retained complete source or proven factorisation. The
factorisation proof compares complete, bounded projections over
disjoint receiver and stream sets and tests cardinality without
building a Cartesian product. Distinct stream IDs alone supply no
independence evidence. The receipt-only preflight also checks
required correspondence at every electrical symbol. An explicit
conservative policy permits conditioned projection after electrical
validation and preserves the coarse designation. Preflight is
read-only. Cross-source row joins, destination compatibility and
atomic lifecycle commits remain for the lifecycle phase.

The corrected X/Z tests retained the original distinct joint sets and
rejected missing correspondence even at definite LOW. The ownership
checks rejected another receiver and an expired generation for all
four symbols. Valid delayed delivery, historical dependence after
electrical separation, exact factorisation, explicit seed admission,
local ordinals and widened containment passed. Earlier witness
suites for atomic carry, live continuity and receipts also passed.

Native arm64 Debug reproduced 327 tests, 57 suites and 632 baseline
executions. The candidate passed 333 tests, 58 suites and 642
executions with zero failures or skips. All 327 baseline identities
and 421 argument identities matched. The standard Release build
passed. All 29 production file SHA-256 values matched the preserved
Phase 5C.3b.1a manifest.

Matched native Debug and Release benchmarks used one warm-up, five
measured trials, and both execution orders. A 64-row source validated
65,536 exact admissions in 29.08 and 28.94 ms in Release. The
4,096-operation partition trials took 423.51 and 423.03 ms. The
first-order Release distinct-frontier increase of 5.59% measured
4.20% in reverse and 3.96% and 1.04% in targeted repeat orders.
Benchmark state checks and shared workload high-water marks matched.

The fixed group stride increases by 16 bytes for its UUID, from
32 to 48 bytes. Exact row stride remains 24 bytes. The isolated
allocator reported a 448-byte lease object, a 24-byte owner,
16-byte receiver handle and 24-byte partition certificate. The
lease borrows existing row backing by copy-on-write. Partition
validation uses bounded temporary projections and constructs no
product. The reported lease allocation excludes nested buffers.
The existing transition and storage limits were retained.

The scoped contract supplies the evidence needed to design lifecycle
transactions. Before enabling them, the implementation must verify
multi-source capture and resource reservation, prove any cross-source
history relationship, and commit a destination against the captured
generation. The tests here do not exercise those operations.

Raw evidence is in `work/phase5c3b2b2a-continued`. The checkpoint
remains `5fd69b1` with changes uncommitted.

## Phase 5C.3b.2b pending publication provenance stop on 30 November 2026

The verified transfer contract and five architectural witnesses
were reviewed. Native arm64 Debug reproduced 333 tests in 58
suites and 642 executions with zero failures or skips. All 333
test identities and 427 parameterized argument identities matched.
The earlier atomic carry, rewire, receipt, historical correspondence,
and ownership witness tests passed. The standard Release application
built with arm64 and x86_64 slices. The 29 production SHA-256 values
matched the preserved Phase 5C.3b.1a manifest.

A disposable native arm64 witness found that clock-history handoff
retains the predecessor bit and device state but drops the
publication identity that established them. It staged a receiver
after consuming X or Z under reset at ordinal 2 or at current
ordinal 4, while the publisher remained live outside staging.
Both captured snapshots had the same two count-zero predecessor
rows, no staging publication and no receipt. The old stream cursor
was absent from the staging group.

The oracle for returning to that same live publisher allows
(0, LOW), (0, HIGH), and (1, HIGH) when ordinal 4 is still owed.
When ordinal 4 was already consumed, it permits only (0, LOW) and
(0, HIGH). The foundation produced all three pairs in both cases
for X and Z, with no resource widening. This synthetic trace
holds the publisher identity live. A physically retired identity
requires rejection under the existing electrical contract.

The missing predecessor provenance blocks receipt-preserving
import of already-pending history. A verified owner snapshot must
carry the predecessor publication ID alongside its correlated bit
and device state, while keeping that evidence separate from active
destination receipt authority. Rejoin to a verified identical live
publication must reuse its established realization. Neither a
blanket suppression nor a resampling policy preserves both traces.

Implementation stopped at the representation boundary. The
14-operation lifecycle matrix marks verified baseline behavior,
admission conditions, resource and oracle evidence, and unverified
lifecycle work. Lifecycle transactions, acceptance experiments and
matched benchmarks remain pending, along with production
CD4510/CD4516 integration. Raw evidence is under
`work/phase5c3b2b2b` in the 29 November Codex workspace.
The checkpoint remains `5fd69b1`. This status entry is the only
repository change.

## Phase 5C controlled checkpoint and development deferral on 30 November 2026

Phase 5C is partially complete. This checkpoint preserves shared electrical
sample identity and distribution, bounded correlated-state relations, and
atomic whole-row transitions from immutable predecessor states. The tested
foundation preserves receiver clock-history continuity and distinguishes
shared sample receipts from individual receiver consumption frontiers.
Transaction-scoped transfer admission validates receiver ownership, immutable
snapshot binding, historical row correspondence and proven independence.
Bounded preflight and conservative widening limit resource use. The matched
native Debug and Release performance evidence remains in
`work/phase5c3b1a` and the subsequent phase evidence directories.

The five architectural witnesses resolved within the tested foundation cover
atomic predecessor state, receiver clock-history continuity, shared sample
consumption identity, historical row correspondence, and receipt ownership
with snapshot binding. Production components retain Phase 5B correlated
clock-history behavior. No production model has migrated to the joint
relation foundation.

Pending predecessor publication provenance remains unresolved. The retained
X and Z witness in `work/phase5c3b2b2b/witness` stages two indistinguishable
pending histories, one owing live publication 4 and one having already
consumed it. On returning to the still-live publisher, only the first history
allows the successor (count 1, HIGH). The foundation currently allows it in
both cases. Future lifecycle design should carry authoritative correlated
state and predecessor publication provenance while keeping it separate from
active destination receipt authority. This checkpoint implements no such change.

Fresh native ARM64 Debug verification passed 333 tests in 58 suites and
642 executions with zero failures or skips. All 333 test identities and 427
parameterized argument identities matched the retained baseline. The five
resolved witness regressions passed. The standard Release application built,
and all 29 production source SHA-256 values matched the Phase 5C.3b.1a
manifest, including the unchanged optimized CD4060. Experimental fixtures,
benchmark data and build products remain local.

Deferred Phase 5C work:

- Phase 5C.3b.2b.2b — Dynamic dependency-group lifecycle.
- Phase 5C.3b.3 — CD4510/CD4516 production integration.
- Phase 5C.3c — CD4029 shared-history integration.
- Phase 5C.3d — CD4027 shared-history integration.
- Phase 5C.3e — CD4060 shared-history and derived-clock integration.
- Phase 5C.4 — Complete shared-history integration verification.

Development roadmap:

- Phase 5D — Gated clocks and ripple counters, beginning with a read-only
  architecture audit.
- Phase 5E — Simultaneous clock-source scheduling.
- Phase 5F — Integration and performance verification.
- Phase 6 — Simulation convergence and feedback.
- Phase 7 — Complete six-digit clock verification.

Prioritize improvements that can proceed independently of the deferred
lifecycle work. Record dependencies on that work and preserve its established
continuity, consumption and correlation requirements.

## Phase 5D.1 gated-clock and ripple-counter audit on 30 November 2026

WORK main began clean at e37238a1a2c6f7ff3f977bd85182c27cb189077d.
Local and live GitHub main matched. Fresh native ARM64 Debug passed
333 tests in 58 suites and 642 executions with zero failures or skips.
All 333 test identities and 427 parameterized argument identities
matched. Five disposable fixture tests passed with four power and
registration-order cases each.

The wired fixtures confirmed definite CD4017/CD4026 decade carries,
CD4026 display blanking while counting, CD4518/CD4520 independent halves
and Q4-to-ENABLE ripple, and the SN74LS90/92/93 standard and independent
sections. LS90 biquinary wiring and the ideal Clock Source → LS90 →
CD4511 → MAN74A sequence passed. The latter is a logic-model result.
TI's LS HIGH output limit and CD4511B HIGH input threshold do not
guarantee a direct hardware interface. CD4017 carry reached the next
stage on a subsequent settling pass in both registration orders.

Confirmed receiver-local defects are missed forced and possible edges
through X/Z in all three families. A tracked shadow observer on the
CD4017 clock island distinguished new same-symbol publications from
repeated settling while the target counter remained at zero. For the
directed simultaneous clock/gate witness, the model held at zero when
both transitions arrived in one settle. The separately settled orders
counted once for CD4017 and both dual counter variants. Observed boundary
behavior is distinct from physical setup, hold and propagation timing.

Proceed in the existing order when authorized. Use Phase 5B observation
and history mechanisms for receiver-local fixes in 5D.2 CD4017/CD4026,
5D.3 CD4518/CD4520 and 5D.4 SN74LS90/92/93. Retain both realized
predecessor bits where either pin can clock the device, and preserve
both asynchronous control priority and definite ripple. Use 5D.5 for
integration, regression and matched performance. Phase 5E owns source
scheduling policy and Phase 6 owns general convergence. Exact historical
correlation across devices and delayed publication provenance remain
Phase 5C dependencies. Local X/Z edge fixes can proceed independently.

Manufacturer references, fixture source, oracle, traces and result
bundles are retained under `work/phase5d1` in the 29 November Codex
workspace. Only this status update is in the canonical worktree.

## Phase 5D.2 CD4017/CD4026 correlated gated-clock history

The CD4017BE and CD4026BE PDIP-16 models use the TI pin diagrams
and timing references. For CD4017B, see SCHS027C (February 2004),
pp. 1–2, the INHIBIT clocking footnote and Fig. 2. For CD4026B,
see SCHS031B (July 2003), pp. 1 and 3, Figs. 1 and 3, for clocking,
carry and display behaviour.
[TI CD4017B](https://www.ti.com/lit/ds/symlink/cd4017b.pdf) ·
[TI CD4026B](https://www.ti.com/lit/ds/symlink/cd4026b.pdf)

The binary model counts on rising CLOCK with INHIBIT held LOW or
falling INHIBIT with CLOCK held HIGH. RESET HIGH asynchronously
selects zero. Carry is HIGH at counts 0–4 and rises at 9→0.
CD4017 drives one decoded output HIGH. CD4026 gates its digit
segments with DE IN and retains DE OUT and ungated segment c.
X/Z represent feasible binary input levels in ChipSim. Treating
a realized two-bit change as hold preserves the existing simulator
boundary policy pending Phase 5E. These conventions do not
describe physical timing or open-pin voltages.

Each device holds one bitmap with four ten-bit lanes for the
realized CLOCK/INHIBIT pair and whole counts. Before the first
samples after startup or power invalidation, history is explicitly
unseeded. Both pins use the existing shared electrical observation
identity and provenance, with the standalone adapter for direct
evaluation. A new X/Z can branch. A pin whose sample ID did not
change retains its realized predecessor. A pair on the same
observed electrical island uses one realization inside the device.
The bitmap exactly deduplicates at most 40 valid-history states.
No clock history grows with run time.

A definite edge rotates one ten-bit lane without allocating
candidates. Stable clock observations with RESET LOW return
immediately. RESET can update the count within each occupied lane
without replaying its edge. Output consensus projects the count
lanes once per device evaluation. This is a bounded receiver-local
model. Cross-device historical correlation and causal same-symbol
publication by uncertain derived sources remain deferred.

The checkpoint baseline passed 333 tests in 58 suites and 642
native ARM64 Debug executions. The candidate passed 334 tests
in 58 suites and 646 executions, both with zero failures or skips.
All 333 baseline test identities and 427 argument identities remain.
The previous clock/inhibit test retained its identity and now
expects branch convergence after inhibit resolves LOW. Added
cases cover both inputs through forced and possible X/Z edges,
unchanged settles, relevant new publications, unrelated activity,
masked weak-driver changes and segment consensus. The standard
Release app build passed. Phase 5D.1 reference witnesses remain in
`work/phase5d1`, with this verification under `work/phase5d2`.

## Phase 5D.2 verification closure

| Acceptance check | Result | Evidence |
|---|---|---|
| Datasheet verification | PASS | TI SCHS027C and SCHS031B pin, clock/inhibit, reset, output, carry and display references recorded above and in the closure report. |
| Independent oracle and state bounds | PASS | 2,560 exhaustive transitions per device and two 4,096-boundary tuple traces with output consensus checks. High-water 40 independent or 20 tied rows. State size 65 bytes, stride 72, with inline bitmap. |
| Simultaneous input policy | PASS | Two realized bits changing at one boundary hold. Separately observed changes retain their individual edge semantics. Source ordering stays with 5E. Physical setup, hold and propagation are outside the ideal logic model. |
| Wired acceptance | PASS | CD4017 decoded and CD4026 MAN74A cascades through 00–99 and rollover in both power modes and registration orders. Carry, inhibit clocking, display blanking/restoration, DE OUT and ungated c verified. |
| Electrical observation integrity | PASS | Contention, weak-pull recovery, masked changes, repeated settles, relevant X/Z publications, direct/derived clocks, equivalent rebuild and live stream replacement. |
| Power lifecycle | PASS | Explicit supply loss and restoration, initial seeding, reset recovery and Automatic Power bypass. |
| Matched performance | FAIL | Release CD4017 definite median +63.54% to +65.20%, wired +17.34% to +20.86%, repeated in both execution orders. Debug equivalent paths stayed within the 5% slowdown limit. CD4026 and CD4060 reference passed. Uncertain runs process newly retained feasible branches, so those timings compare different semantics. |
| Full ARM64 Debug regression | PASS | 334 tests, 58 suites, 646 executions, zero failures/skips. All 333 baseline tests and 427 argument identities retained. |
| Standard Release build | PASS | ARM64 and x86_64 application slices. |
| Source integrity | PASS | All other simulation source and deferred Phase 5C code match the checkpoint, including the unchanged CD4516, CD4029 and CD4518/CD4520 sections in AdditionalCounters.swift. No shared infrastructure edits. |
| Remaining limitations | DEFERRED | Cross-device historical correlation and delayed publication provenance (5C), source-ordering semantics (5E), and causal same-symbol publication from uncertain derived sources. Physical analogue timing remains outside this phase. |

Phase 5D.2 passes correctness checks. Formal acceptance remains open
on the reproducible Release CD4017 regression. The implementation and
existing tests were preserved without optimisation. Oracle fixtures,
raw trials, throughput, range, investigation and native result bundles
are under `work/phase5d2/verification-closure`. The checkpoint remains
`e37238a1a2c6f7ff3f977bd85182c27cb189077d` with uncommitted work.

## Phase 5D.2a gated-clock performance acceptance

Native Release profiling and optimized disassembly located the regression
in clock-sample acquisition and identity handling in the decade history,
with additional electrical capture in the wired path. CD4026 had more
segment-decoding and projection work to save, which offset that shared
overhead. Pin caching, direct output mask projection and their combination
were measured separately. Output changes alone failed the 5% target.

The accepted path caches CD4017's physical pins and projects decoded and
carry outputs directly from the count mask. The shared receiver-local
state reads definite binary inputs directly and consumes sample identity
for X/Z. Repeated definite observations can update reset in the occupied
lane. All transitions retain the common rule and all output drives.
Electrical capture, provenance distribution and scheduling are unchanged.
CD4026 uses the observation path with its existing output semantics.

| Matched Release workload | Optimized vs checkpoint | Optimized vs original 5D.2 |
|---|---:|---:|
| CD4017 definite | 26.97–27.90% faster | 55.26–55.92% faster |
| CD4017 wired | 2.72–3.83% slower | 14.16–16.01% faster |
| CD4026 definite | 35.86–36.57% faster | 24.92–25.02% faster |
| CD4026 wired | 8.42–9.60% faster | 5.50–6.53% faster |
| CD4060 reference | within 0.43% | within 4.11% |

All equivalent Debug and Release workloads met the 5% checkpoint
tolerance. Uncertain CD4017 and CD4026 improved relative to the
original 5D.2 candidate while retaining feasible states lost at the
checkpoint. No further optimisation was performed.

The independent oracle passed 2,560 transitions per chip and both
4,096-boundary traces. The bitmap reached 40 independent and 20 tied
rows and uses 66 bytes with a 72-byte stride. Wired 00–99, rollover,
both power modes and registration orders, power and observation
fixtures passed. Native ARM64 Debug passed 334 tests, 58 suites and
646 executions with zero failures or skips. All 334 test identities
and 431 parameterized argument identities matched. Standard Release
built both architectures. Unrelated models and deferred Phase 5C
sources are byte-identical.

Phase 5D.2 meets the criteria for formal acceptance. Evidence is in
`work/phase5d2a` in the 29 November Codex workspace. WORK main and
origin/main remain at `e37238a1a2c6f7ff3f977bd85182c27cb189077d`.
Changes remain uncommitted. Phase 5D.3 has not started.

## Phase 5D.3 CD4518/CD4520 gated-clock histories

WORK starts from the accepted uncommitted Phase 5D.2a working state
at e37238a1a2c6f7ff3f977bd85182c27cb189077d. Each half now stores whole-
count candidates correlated with realized CLOCK and ENABLE in an
inline bitmap. It compares observation identity for X/Z and uses the
resolved value directly for definite levels. Q outputs are projected
by consensus from whole counts with fixed physical pin references.
The two halves retain independent histories and shared supply
validation. The accepted decade hot path and clock distribution
remain byte-identical.

| Acceptance check | Result | Evidence |
|---|---|---|
| Datasheet verification | PASS | TI CD4518BE/CD4520BE PDIP-16, SCHS076D (March 2004), pin diagram, truth table and recommended clock/enable pulse widths. |
| Exact receiver-local oracle | PASS | 2,560 BCD and 4,096 binary cases per half, with 4,096-boundary traces for independent and tied inputs. Exact tuples, validity and every Q bit matched. |
| Bounds and storage | PASS | 40/64 independent, 20/32 tied. History 82 bytes, stride 88. Complete half 114 bytes, stride 120. Package 288 bytes before referenced storage. |
| Edge, reset and power policy | PASS | Forced/possible X/Z edges, two-realized-input hold, separately observed edges, asynchronous reset priority, no replay on reset release, shared explicit supply invalidation and initial reseeding. |
| Wired acceptance | PASS | BCD 00–99, binary 0–255, rollover inside and across packages, both power modes and registration orders, CD4511/MAN74A sequence. |
| Electrical observation integrity | PASS | Direct and derived edges, contention, pulls, independent halves, same-symbol X/Z, repeated settles, tied inputs and equivalent/live stream rebuilding. |
| Matched performance | FAIL | Release standalone BCD ripple +7.07–9.38%, binary +6.45–9.68%, confirmed by a repeat. Isolated definite and display workloads met 5%. Capture diagnostic attributed comparable extra cost to tracking the new electrical islands. |
| Reference performance | PASS | CD4026/CD4060 within tolerance. One CD4017 wired order showed +7.21%, with −1.05% in reverse. Both repeat orders were within tolerance. |
| Native ARM64 regression | PASS | 336 tests, 58 suites, 654 executions, zero failures/skips. All 334 accepted test and 431 argument identities preserved. |
| Standard Release app | PASS | ARM64 and Intel slices. |
| Source integrity | PASS | Other models and deferred Phase 5C sources byte-identical. No scheduler or shared infrastructure changes. |
| Remaining limitations | DEFERRED | Exact cross-device historical dependency and delayed publication provenance (5C), source ordering (5E), physical timing outside the ideal model. |

[TI CD4518B/CD4520B datasheet](https://www.ti.com/lit/ds/symlink/cd4518b.pdf).
The binary ripple circuit uses Q4 into ENABLE with CLOCK LOW. At 5 V
and 25 °C TI's recommended minimum CLOCK and ENABLE pulse widths are
200 ns and 400 ns. These are physical conditions outside the simulated
boundary semantics.

Correctness checks pass. Formal performance acceptance remains open
on the Release ripple overhead. The diagnostic disabled observation
tracking only in a disposable definite fixture. Production retains
the tracking required for X/Z publication identity. Evidence is in
`work/phase5d3` in the 29 November Codex workspace. The intended
local changes remain uncommitted. Phase 5D.4 has not started.

## Phase 5D.3a ripple observation performance investigation

The exact accepted Phase 5D.2a and current Phase 5D.3 source snapshots
and SHA-256 manifests are retained under `work/phase5d3a`. Matched
native ARM64 Debug and Release used all thirteen existing workloads,
one warm-up and five measured trials, in both orders for both
references and the contiguous-island experiment.

| Acceptance check | Result | Evidence |
|---|---|---|
| Capture attribution | PASS | Native profiles and the definite-only diagnostic located comparable overhead in iterating and capturing tracked islands each settling pass. Bind-time collection work is outside ordinary capture. |
| Controlled changes | PASS | Screened a contiguous list and a provenance-free early return independently. Neither materially improved the full circuit. The contiguous list increased isolated equivalent-rebind cost. |
| Release ripple tolerance | FAIL | Retained BCD +10.07–11.67% and binary +9.57–11.74% vs accepted 5D.2a. Contiguous experiment BCD +7.49–12.26% and binary +7.71–10.14%. |
| Exact oracle and electrical fixtures | PASS | Both implementations preserve exact tuples and outputs with 40/64 independent and 20/32 tied rows. The experiment's focused rebuild, retirement and new X/Z publication test also passed. |
| Wired acceptance | PASS | BCD 00–99 and binary 0–255 with rollover, both wiring arrangements, power modes and registration orders, CD4511/MAN74A and all existing observation fixtures. |
| Native ARM64 regression | PASS | Retained source 336 tests, 58 suites, 654 executions, zero failures/skips. All 336 test and 439 argument identities preserved. Experimental shared capture passed 337 tests with its focused fixture. |
| Universal Release | PASS | Both retained and experimental applications built ARM64 and Intel slices. |
| Source integrity | PASS | All original production and test sources retained, including shared clock capture and deferred Phase 5C lifecycle. Only this status entry was added during closure. |
| Further optimisation | DEFERRED | The tested constant-factor changes did not recover the required throughput. Further work on how often capture runs or how it is scheduled falls outside this focused investigation. |

The retained Release CD4518 display measured +6.37–6.46% in this
repeat, compared with +2.58–4.36% in Phase 5D.3. Exact output
checks passed. Both standalone ripple slowdowns are repeatable.
The experimental code and focused test remain outside the canonical
tree. The production sampler still tracks every required island and
preserves electrical sample identity. Formal Phase 5D.3 performance
acceptance remains open.

Local and live remote main remain at
`e37238a1a2c6f7ff3f977bd85182c27cb189077d`. Prior intended Phase 5D
changes are uncommitted. Phase 5D.4 has not started.

The unchanged CD4017 wired reference ranged from +2.93% to +6.79%
across Release orders. That exceedance was specific to one order,
as in the initial 5D.3 measurements, and both orders passed in the
5D.3 targeted repeat. The raw trials preserve the variance.

## Phase 5D.3 owner acceptance and Phase 5D.4 TTL histories

The owner accepted Phase 5D.3, with the documented Release exceptions
relative to Phase 5D.2a: CD4518 ripple +10.07–11.67%, CD4520 ripple
+9.57–11.74% and CD4518 display +6.37–6.46% in the latest repeat.
The verified implementation and 5D.3a experiments are retained.
Observation capture performance will be revisited collectively in
Phase 5D.5. The 5% tolerance for new regressions remains in force.

Phase 5D.4 uses four 16-bit clock lanes for whole-package TTL state.
Falling CKA swaps A bits and falling CKB rotates B pairs. Simultaneous
realized falls advance both independent sections. Tied inputs use one
realized bit. Reset and set-to-nine preserve priority and consume the
clock observation. Output masks preserve the non-contiguous LS92
encoding. Existing electrical sample capture and other models are
byte-identical to the accepted Phase 5D.3 working source.

| Acceptance check | Result | Evidence |
|---|---|---|
| Manufacturer verification | PASS | TI SDLS940A, March 1988, pp. 1–4 and 8–10, pin and control tables, standard and biquinary sequences, LS supply and thresholds. |
| Exact tuple oracle and bounds | PASS | 640/768/1,024 clock cases plus all four-state control combinations and 4,096-boundary traces per device and topology. Exact rows and outputs, 40/48/64 independent and 20/24/32 tied. |
| Observation and power lifecycle | PASS | Forced and possible X/Z falls, same-symbol capture, contention, masked weak sources, weak recovery, repeated settle, independent and tied clocks, rebuild and live replacement, reset/preset and invalidation. |
| Wired acceptance | PASS | All standard sequences and LS90 biquinary QA, two-package rollover, LS90/CD4511/MAN74A, both power modes and both registration orders. |
| Matched TTL performance | FAIL | Release wired regressions persist, including LS90 +6.58–7.19% in the repeat. LS92, LS93 and binary cascade exceedances also recur. Isolated definite Release and Debug wired satisfy the target. |
| Reference performance | PASS | Release rerun kept all CMOS/reference variants within 5% of the Phase 5D.3 working baseline in both orders. Source is unchanged. |
| Regression and universal Release | PASS | Native ARM64 Debug 337 tests, 58 suites, 660 executions, zero failures/skips. All 336 prior test and 439 argument identities retained. Universal Release built. |
| Source integrity | PASS | Only the TTL model, its regression file and status documentation changed in this phase. Other models, scheduler, deferred Phase 5C and shared observation infrastructure match byte for byte. |
| Remaining limitations | DEFERRED | Exact history across derived signals and packages (5C), source ordering (5E), observation cost (5D.5), and physical TTL timing and voltages outside this ideal model. |

[TI SN74LS counter datasheet](https://www.ti.com/lit/ds/symlink/sn74ls90.pdf).
The model retains ideal logic compatibility in the display fixture.
A real LS output cannot guarantee CD4511B's HIGH input threshold at 5 V.

A definite-only diagnostic found 8.20–12.29% extra wired capture cost
with tracking enabled. Production retains the tracking required for
uncertain observations. Correctness passes. Formal Phase 5D.4
performance acceptance remains open. Raw timing, snapshots,
profiles, oracles and result bundles are under `work/phase5d4`.
The checkpoint remains e37238a1a2c6f7ff3f977bd85182c27cb189077d and
changes remain uncommitted. Phase 5D.5 awaits instruction.

## Phase 5D.5 collective integration and electrical observation performance

The exact working source at e37238a1a2c6f7ff3f977bd85182c27cb189077d
was snapshotted and hashed. Native ARM64 Debug passed 337 tests,
58 suites and 660 executions with no failures or skips. All 337
test and 445 parameterized argument identities matched. Universal
Release built both architectures.

| Acceptance check | Result | Evidence |
|---|---|---|
| Historical evidence and attribution | PASS | Each comparison retains its original baseline. Scaled instrumentation confirmed one capture visit per tracked island per pass, including unchanged islands, with no duplicate visit for shared receivers. |
| Shared optimization | FAIL | Separate no-return capture and immutable reference island experiments did not establish meaningful wired improvement. Neither was adopted. |
| Electrical observation and existing receiver semantics | PASS | Phase 5B, Phase 5C shared and foundation tests, independent tuple oracles and experimental observation-trace checks passed. |
| Wired integration | PASS | Decimal and binary rollover, LS92 sequence, LS90 biquinary and display, both display types, power and registration orders, preset/reset and mixed non-coincident clocks. |
| One-second reference clock | PASS | Delivered each of 65,536 scheduled events. Release two-display Workbench 1.337× real time and 1.327× with scope. The larger fixture was 0.579×. Engine-only ratios were 1.328× and 0.567× for the corresponding unscoped fixtures. |
| Larger real-time target | FAIL | The tested larger circuit was below real time. The smaller fixture does not establish six-digit real-time capability. |
| Matched performance and source integrity | PASS | Current code retained byte-identically. Measured 22 workloads in both native modes and orders for the no-return experiment, plus the historical Release rerun. Other models, scheduler, UI, archive and deferred Phase 5C remain unchanged. |
| Calibrated allocation and rendering measurement | NOT VERIFIED | Source allocation paths and sampled ARC were reviewed. No allocator census, process memory peak or rendered UI timing was measured. |
| Phase 5D.4 performance closure | FAIL | Above-5% TTL exceedances remain open. The latest repeats show order sensitivity. Raw comparisons and complete ranges are retained; no additional exception is approved. |
| Deferred architecture | DEFERRED | Exact historical dependency remains 5C. Simultaneous source ordering remains 5E. Broader capture/dirty-state and convergence investigation remains Phase 6. |

5D.2 remains accepted. 5D.3 retains the owner's approved Release
exceptions against 5D.2a. 5D.4 remains correct with timing acceptance
open. The original/repeat Release pairs against accepted 5D.3 were
LS90 standard +7.60/+3.67% and +6.58/+7.19%, LS92 +5.29/+6.23% and
+3.97/+7.35%, LS93 +10.26/+5.28% and +4.65/+8.22%, and LS93 cascade
+5.93/+6.33% and +0.85/+6.25%. LS90 biquinary and decimal cascade
had order-specific exceedances. The newer historical rerun also
varied by order. All six workloads are tabulated with the actual
reference in `work/phase5d5`.

The confirmed bottleneck is whole-island capture and evaluation
during settling, including repeated stable passes. In Phase 6,
measure dependency dirtiness before changing execution. Treat
winning-driver publication, DC resolution, topology and power as
distinct causes and compare exact observation traces against the
existing whole-pass engine. No engine redesign was undertaken here.

Functional integration supports a read-only Phase 5E audit when
authorized. Formal timing closure remains for owner review.
Evidence, including raw trials, traces, source hashes and native
result bundles, is in `work/phase5d5`. Only this status entry changed.
Local and live remote main retain the same Git checkpoint. Existing
Phase 5D changes remain uncommitted.

## Phase 5E.1 simultaneous clock scheduling audit

Native ARM64 Debug passed 337 tests, 58 suites and 660 executions
with zero failures or skips. All 337 test identities and 445
parameterized argument identities matched. Universal Release built
arm64 and x86_64. Canonical WORK and live GitHub main remain at
e37238a1a2c6f7ff3f977bd85182c27cb189077d. All prior Phase 5D changes
and timing decisions remain intact.

| Investigation | Result | Evidence |
|---|---|---|
| Source and previous evidence review | PASS | Clock, RC, shared samples and derived passes traced from current source. Read Phase 5B, 5C and 5D retained findings. |
| Standalone Phase 5A report | NOT VERIFIED | The standalone document was not located. Its scheduler findings were independently revalidated. |
| Independent source events and controls | FAIL | Workbench settles individual tied source edges in arm order. Changing arm order changes final counts, including paired CD4017 and CD4518 witnesses with source placement fixed. Both power and receiver orders reproduced the results. |
| Independent transition reference | PASS | 36 device/control cases matched the serial reference rules in both orders and power modes. The paired gating fixture verifies combined, equal-but-serial and distinct boundaries. |
| Derived ripple and carry | PASS | CD4017 rollover trace uses three causal passes at one timestamp and advances the follower once. Established common-clock and ripple fixtures pass, including the repeated CD4516/CD4029 full rollover. |
| Horizon, budget and pause | FAIL | A second edge due exactly at the horizon remains pending on identical repeated calls with clock-behind false. Both count and injected wall budgets can split a tie. Pending events resumed on a later horizon in the exercised cases. |
| Frequency edits and active rewiring | FAIL | Manual frequency metadata edits leave the current arm unchanged. An actual wire edit at wall 0.75 s advanced the frontier past a pending 0.5 s edge, then processed it at 0.75 s. Stop/rearm and service suspension have distinct semantics. |
| Timestamp equality | FAIL | At 2 and 49 Hz, mathematical coincidence at 0.5 s compares as 0.5 and 0.49999999999999994. A genuinely different event can be equally close. |
| NE555 interaction | PASS | Exact astable/periodic coincidence settled timer first, with two separate scope states. Two RC networks, a triggered monostable and coincident reset were traced. |
| General simultaneous RC contract | DEFERRED | Separate work after periodic staging, with numeric boundary and control precedence evidence. |
| Scope and scaling | PASS | Scope retains changed equal-time samples. Sixteen coincident sources made 2,048 settles at 128 timestamps in Release. Scopes were disabled in the scaling runs and measured separately in trace fixtures. |
| Production source integrity | PASS | No scheduler, Workbench, receiver, scope or Phase 5C lifecycle source changes. Only this status entry changes. |

Recommend defining logical time and source arm/edge identity in 5E.2,
then implementing independent periodic grouping and inclusive
frontier/budget policy together. Keep derived passes distinct.
Audit RC participation and scope semantics in subsequent stages.
No arbitrary time tolerance is proposed. The independent traces,
snapshot manifest, reference predictions, baseline bundles and
staged roadmap are in `work/phase5e1`. Existing Phase 5D edits
remain uncommitted. Phase 5E.2 awaits instruction.

## Phase 5E.2 — Logical time and source event identity

Checkpoint `e37238a1a2c6f7ff3f977bd85182c27cb189077d`. Local HEAD and upstream matched the live remote. The Phase 5D working changes were preserved. Evidence and reproducible harnesses are retained in `work/phase5e2/` in the Codex workspace. Start with `REPORT.md`, `baseline.sha256` and `foundation.sha256`.

| Requirement | Status | Evidence |
| --- | --- | --- |
| Isolated exact logical time | PASS | Reduced rational time with checked full-width arithmetic, exact rate input and explicit overflow. At 0.5 s the 2 Hz and 49 Hz events coincide. Distinct near-neighbours remain ordered. |
| Source identity and arm lifecycle | PASS | Immutable source/generation/index identity. Cursor rejects duplicate, foreign and retired events. Failed rearm preserves the current event. Terminal index and generation cannot wrap. |
| Independent numerical reference | PASS | 76,115 Python Fraction checks, including 65,536 crystal deadlines, 68,610 total deadlines and 1,537 expected overflow rejections. |
| Release foundation benchmark | PASS | Native ARM64, one warm-up and five measured trials. Median 7.697 ms for 65,536 mixed deadline constructions and 3.198 ms for crystal generation and consumption. Raw timings, ranges, throughput and storage are in `benchmark/`. |
| Native ARM64 Debug regression | PASS | 342 tests, 59 suites, 665 executions, zero failures or skips. All 337 original tests and all 445 argument identities preserved. |
| Standard universal Release build | PASS | ARM64 and x86_64 slices verified. |
| Source integrity | PASS | The existing scheduler, component models, Phase 5C and Phase 5D sources match the entry snapshot. Only the foundation, its tests and this status entry were added. |
| Workbench integration and actual throughput | DEFERRED | Establish a single authority for the processed frontier and explicit due-at-equality and edit ordering. Preserve pending deadlines across service pauses and equivalent rebuilds. |
| Configured-rate adapter and NE555 compatibility | DEFERRED | Existing saved Double rates and NE555 thresholds retain current semantics. Define explicit conversion and cross-domain ordering before use. |

Exact rate input accepts positive reduced ratios with numerator up to 9,000,000,000 and denominator up to 1,000,000,000, within 1 nHz to 1 GHz. Exact decimal input allows up to nine fractional digits subject to those bounds. UInt64 whole seconds, fractions and indices bound the timeline. Incompatible rational denominators or exhausted counters return explicit errors. Double presentation can collapse distinct deadlines and cannot decide scheduling equality.

Resume by defining the Phase 5E.3 processed-time ownership and edit barrier against the Phase 5E.1 witnesses. Keep wall time, requested horizon, processed frontier and pending logical deadlines separate. Carry forward the Phase 5E.2 oracle and baseline identities. Phase 5E.3 has not started.

## Phase 5D and Phase 5E.2 checkpoint

The owner authorized publication of the accepted counter implementations, their regression tests, and the isolated logical-time foundation. The Phase 5D.3 Release exceptions remain in effect. Phase 5D.4 timing acceptance and the Phase 5D.5 larger real-time target remain open. Phase 5C lifecycle work remains deferred. The Phase 5E.2 verification above is the restart baseline.

**Next development task: Phase 5E.3 — Simultaneous periodic event grouping, processed-time ownership and edit barriers.**

Phase 5E.3 has not started.

## Phase 5E.2R — Post-update baseline reconciliation

### Checkpoint and verification

Canonical WORK main, origin/main and live GitHub main matched
`eaef1c4258968bcfc282179b21f4c8e101e68880` at entry. The working
tree was clean. Compared against accepted `5a8e8ef0006ce538f8655670ceb6113ab1591ea4`,
the update changed 21 repository files. The Phase 5D counter models
and their tests, the deferred Phase 5C infrastructure and the isolated
Phase 5E.2 exact time and event identity files remain byte-identical.

On macOS 27.2.1 with Xcode 27.2 (27B52), the complete Xcode Debug run
on native ARM64 passed **357 tests across 63 suites and 682 executions**,
with zero failures or skips. The result tree preserves all 342 baseline
test identities, 59 suite identities and 445 parameterized argument
identities. There are 15 additional tests, four additional suites and
three new argument identities, for 448 argument identities total.
The standard Release application built successfully. The binary contains
x86_64 and arm64 slices. The checkpoint changes the two macOS deployment
setting entries from 27.2 to 26.6. Launch on a separate Intel Mac was
outside this verification.

New coverage checks shared timing topology and diagnostics, registration
of both RC timing systems and their scope voltages, Schmitt thresholds
and power invalidation, decay crossing and preset timing, power-cycle
restart, capacitance edits and rejected reset wiring. Import and archive
tests cover the CXO default/warning, explicit KiCad frequencies, invalid
values, per-source unit rules and 2×8 IDC contacts and round-trip. The
existing parameterized pin-header test gained the 2×8 argument.

### Timing and Phase 5E.3a dependencies

- Workbench still owns absolute `servicedTime` and schedules from indexed
  Double deadlines, selecting one periodic source per settle. The exact
  Phase 5E.2 types remain isolated. Net rebuild and first activation can
  move the frontier to wall time. An explicit edit boundary must prevent
  overdue events from silently moving to the edited topology or a later
  timestamp. Treat equality at the horizon and budget checks as part of
  the periodic commit contract.
- The engine now registers NE555 and supply-coupled reset timing systems.
  It steps all active systems to the earliest relative Double delay or
  requested limit and settles before returning elapsed time. NE555
  configuration clears timing-element flags before the reset system can
  claim its resistor. A timing crossing at a periodic boundary currently
  settles before the periodic source delivery. Preserve that ordering as
  a compatibility reference. The 1e-9 V CD40106 comparison guard is a
  voltage guard, with no role in timestamp equality.
- The reset node follows an ideal exponential decay to the CD40106
  falling threshold. The Schmitt level is per input and stateful between
  thresholds. Explicit power invalidation clears that memory. Keep RC
  threshold events and Schmitt output/reset propagation causal through
  settles and scope sampling. Workbench reconciles oscillator activity
  after the bounded RC advance, so enable/disable inside that interval
  is an additional directed test dependency. The risk of delayed
  activation or retirement was identified by inspection.
- Workbench retains frequency metadata as a Double and unit by part ID.
  Archive shape is unchanged and validation is shared with the editor.
  Import parses the KiCad value into the same representation. The legacy
  accepted values differ from the exact-rate domain. Define a compatible
  adapter before production exact arming. Manual frequency edits keep
  the live arm and active CXO edits replace it when its half-period
  changes. Current pending-event preservation across edits remains
  incomplete.
- No blocker requires postponing scoped periodic grouping. The mixed
  timing contract needs explicit tests for reset release before, at and
  after a periodic edge, both RC producers, RC-driven oscillator enable,
  budget boundaries and topology edits. General RC, exact mixed-domain
  equality and Phase 5C dynamic lifecycle remain deferred.

### Historical witnesses and handoff

The retained Phase 5E.1 fixture suite passed 11 tests in three suites
using a disposable copy and two read-only audit hooks. It reproduced
serial coincidence and input order effects, the 2 Hz/49 Hz timestamp
split, the due-at-horizon stall, both limits splitting pending work,
the 0.5 s event delivered at 0.75 s after rewiring and the manual rate
edit retaining its pending event. Existing NE555 coincidence, scope,
and derived ripple witnesses also passed. These tests assert the
observed baseline, including known defects. They do not establish
new mixed reset/periodic precedence. The fixture includes its original
small scaling check. No historical performance matrix was rerun.

Current status corrects outdated CXO replacement/import claims,
definite-only clock-history wording, CD40106/NE555 fallback descriptions,
scope voltage documentation, the status date and the restart baseline.
Historical Phase 5D.3 Release exceptions and the open Phase 5D.4 and
5D.5 performance requirements retain their original status.

Evidence is retained in `work/phase5e2r/` in the Codex workspace.
See the source archive and SHA-256 manifest, `changed-files.txt`,
`REVIEW.md`, result bundles and `identities.log`, `architectures.txt`,
and `witness-verified.log`. Phase 5E.3a is the next task. Phase 5E.2R
changes only the two documentation files and has no commit or push.

## Phase 5E.3a — Simultaneous periodic event grouping, processed-time ownership and edit barriers

### Timing contract

- Workbench retains the processed frontier. An active edit takes effect at that frontier, after work already due there. It does not advance to wall time to hide backlog. Future pending deadlines retain their arm epoch and identity through equivalent rebuilds and live topology changes. They are evaluated on the topology effective at their deadline. Inactive circuits align to wall time before edits. Start, stop, replacement and oscillator frequency or enable changes use the committed frontier.
- Under the supported exact representation, sources publish all periodic drive changes at the same rational deadline before one engine settle. Independent exact timestamps are ordered even if their displayed Double values match. Derived electrical propagation still settles through its ordinary causal engine passes. Event-count and wall-time limits are checked after complete groups. Work due exactly at the requested horizon is included. Clock-behind includes pending due events.
- The two RC timing systems keep the current engine's Double relative time. An RC boundary at the target is settled before periodic drive publication. Workbench reconciles oscillator activity after each timed settle. If an oscillator starts, stops or changes arm, the engine returns to Workbench so the scheduler can recompute the next deadline. Capacitor integration, threshold constants, component models and archive representations retain their baseline implementation.
- Workbench adapts the shortest round-trip decimal spelling of a Double rate to the Phase 5E.2 bounds. Native idle epochs use monotonic integer nanoseconds. Requested Double horizons and other epochs use the same decimal interpretation where representable. A legacy rate or epoch outside the exact bounds keeps indexed Double scheduling, with single-source delivery and no inferred exact coincidence. An exact arm that exhausts its representable dates is retired. A scheduled source has a stable source identity and a fresh arm generation on rearm. Explicit single stepping applies to paused sources.
- Scope projects rational deadlines to Double. This changes the last bit of some timestamps from the previous indexed multiplication. The existing scope regression still checks every delivered edge and now uses the independent quotient for its 1 kHz reference.

### Boundaries

Exact identity and ordering apply to supported periodic arms. RC and legacy fallback retain Double boundaries. The phase does not define a general exact mixed-domain ordering contract. The archive schema and frequency ownership remain unchanged. Resource consumption is proportional to live sources. The service path has no unbounded event history. Renderer benchmarks and the full historical performance matrix are outside this phase. Phase 5D performance exceptions and open requirements, and Phase 5C lifecycle deferral, remain in effect.

### Verification

The approved macOS 27.0 deployment setting was included in both builds. Native ARM64 Debug reproduced the Phase 5E.2R baseline exactly: 357 tests, 63 suites, 448 argument identities and 682 executions. The implementation passed 364 tests, 64 suites, 453 argument identities and 692 executions. An identity comparison preserved every baseline test, suite and parameterized argument. Both runs had zero failures or skips.

Seven new tests cover the 2 Hz and 49 Hz coincidence, arm-order-independent gate evaluation, exact neighbors with identical displayed times, inclusive horizons, the 4,096-group limit, the wall budget, actual rewiring while behind, supply-reset release around a periodic edge and RC-driven oscillator activation. Existing NE555 timed and mixed-clock regressions pass. The standard universal Release build contains ARM64 and x86_64 slices. The accepted counter implementations and deferred Phase 5C infrastructure were preserved.

## Phase 5E.3b — Scheduler acceptance and performance verification

### Starting point

Canonical WORK main, its upstream and live GitHub main matched
`010d9b4be46e089598955afcd86e40707028bcaa`. The intended Phase 5E.3a
working changes and approved project-file edits were retained. The
combined snapshot includes the incoming `nonisolated` presettable
counter fixture correction. The reference is `eaef1c4` with the same
project file used to build the candidate. Both manifests cover their
complete source snapshots.

### Directed correctness

The independent reference materializes a calendar of integer ticks at
196 Hz for 2, 49, 7 and 49 Hz sources. It checks complete delivered
source-ID groups against production settling boundaries. Both arm
orders agree on 200 groups and 428 deliveries through 2 seconds,
including the repeated 0.5 s request, the 2 Hz/49 Hz coincidence and
all coincident peer deliveries. The pause/invalid rearm/stop/restart
and removal/replacement directed fixture passed. The combined
regression covers both budget mechanisms, close exact neighbors,
frontier-preserving rewiring and the original causal counter fixtures.

Two independent horizon counterexamples prevent formal acceptance:

1. **Mixed exact and legacy selection.** Arm a supported 1 Hz clock at
   1e-17 s so its deadline is 0.50000000000000001 s and projects to 0.5.
   Arm a legacy 1.0.nextUp Hz clock at 1e-16 s so its indexed Double
   deadline equals 0.5. Request 0.5. The exact event is correctly
   ineligible, but the legacy event is also undelivered and
   `clockIsBehind` is false. Production checks eligibility only after
   selecting a minimum ordered across timing representations.
2. **Exact-only projection guard.** Arm 1 Hz at 1.0007 s and request
   1.5007 s. The deadline is the exact rational 15007/10000 and the
   scheduler considers it due. The presentation projection is
   1.5007000000000001. The delivery guard compares the projection
   against the Double frontier, stranding the edge at the inclusive
   horizon. Repeating the same request does not unblock it. The next
   representable Double horizon releases it. In the edit variant,
   attaching that clock to CD4017 at the stalled frontier succeeds
   while the event is pending. The delayed event then advances the
   counter on the new wiring, which demonstrates an edit-barrier failure.

No production correction was made. Keep selection, eligibility and
pending-work status consistent across exact and fallback sources.
Use authoritative logical time for exact delivery and use Double
conversions only at an explicitly defined mixed-domain boundary.
Before optimisation, close both witnesses and verify that an active
edit cannot proceed past due work that the scheduler failed to drain.

The equivalent-topology fixture retains the same pending event and
source identity, then observes a new generation on restart. The
scope XOR output remains LOW across an exact paired edge in both
power modes and arm orders. The derived CD4017 carry fixture captures
separate settling passes at the same timestamp and counts once.
NE555 astable/monostable timing traces, CD40106 supply reset, and
oscillator activation and retirement pass for the exercised cases.
The astable witness asserts that the timer has already settled when
the periodic event publishes.

### Combined regression and deployment

Native ARM64 Debug passed 364 tests, 64 suites and 692 executions with
zero failures or skips. The test tree exactly matches all 364 accepted
test identities and all 453 argument identities. Universal Release
built both ARM64 and Intel. The test target build settings are 27.0.
The **app target** build settings are 14.0, and both Release Mach-O
headers report a 14.0 minimum. The intended 27.0 project-file changes
are preserved. Correct the intended app deployment minimum separately
if 27.0 is required for the executable.

Existing warnings include App Intents metadata extraction and an
unnecessary `try` in the verified transfer test. Compared with the
reconciled pre-scheduler baseline, the scheduler adds one trailing
closure matching warning in the scope test. The incoming correction
eliminates the two static actor-isolation warnings.

### Measurement

The same disposable fixtures and counters were used for both variants,
under Xcode native ARM64 Debug and Release. Fixture setup is excluded.
One warm-up and five measured trials are retained per series. Runs
are serial in both variant orders. Monotonic elapsed time measures
one simulated second per fixture except that the independent sources
fixture advances a small initial interval while establishing its arm
offsets. One source event falls in that setup interval and is excluded
from its measured throughput. Every wired 32,768 Hz trial checks all
65,536 deliveries and validates its outputs. Benchmarks count periodic
deliveries, group-triggering settles, all settle invocations and inner
evaluation passes separately.

The 2/4/8/16 tie fixtures are semantically different. The old
scheduler settles each source serially and leaves N−1 final
events at the inclusive horizon. The new one delivers the complete
group and settles once. The coincident benchmark series characterize
that change and do not establish a strictly equivalent speedup.

The 720 trial rows and 120 complete series are in `raw-trials.csv` and
`performance.csv`. The latter retains medians, minima, maxima, source
events per second, groups per second, settle invocations, internal passes,
real-time ratios and the baseline-relative elapsed change for each order.
`performance.md` presents the paired medians.

Release elapsed time increased in both orders for single source
(+16.30% to +20.82%), scoped single source (+10.73% to +16.48%),
independent sources (+36.12% to +44.28%) and fallback
(+98.45% to +124.21%). Debug shows the same pattern. The wired
CD4060/CD4027, two-display and larger circuits and the mixed RC fixtures
all remained within 5% of their matched baselines. The two-display
workload reached 1.075–1.099× real time in Release across its scope
variants. The larger workload reached 0.504–0.513×. Both retained
their 65,536 source events and periodic settle calls. The larger
fixture's existing real-time requirement remains open.

The 16-source coincident run delivers 65,536 source events in 4,096
settles. The serial baseline delivered 65,521 events in 65,521
settles before reaching its horizon stall. Release wall time fell
88.11–89.38% for this semantically different workload.

### Evidence and reproduction

- `snapshot/` and `reference/` hold the accepted inputs, with the
  matching SHA-256 manifests. `pre/` and `post/` are disposable
  instrumented performance variants prepared with `setup.py`.
- `Witness.swift`, `Directed.swift`, `witness.log` and `directed.log`
  retain the oracle, horizon and edit counterexamples, identity
  checks, scope traces and RC/derived observations. Xcode's directed
  host remained open after the failed assertions were recorded.
  The host was closed and the automatic retry canceled. The first
  complete assertion transcript is in the raw log, separate from the
  successful combined regression bundle.
- `Benchmark.swift` and `run-bench.sh` define the clock fixtures,
  counters and serial measurement order. `summarize.py` and
  `table.py` regenerate the performance evidence from the native
  benchmark logs. `Profile.swift` and `profile.sh` are separate
  diagnostic runs that do not contribute measured trials.

### Performance attribution and next phase

Separate native Release samples localize different paths. Exact
single-source execution shows rational deadline generation and
reduction under event advancement, and frontier assignments at
the two exact delivery call sites. The independent-source profile
also shows the minimum scan, full-width deadline comparisons and
source-record access. Legacy fallback profiles show the largest
new path beneath `commitFrontier`: converting each Double boundary
to a string and parsing it into an exact epoch. Rate adaptation is
performed during arm setup outside the measured interval. It is
the repeated frontier conversion that appears in the fallback
hot path. Scope changes and RC coordination are not necessary to
reproduce the regressions. Wired settle/pass counts are unchanged.
The CPU samples identify hot paths, with no allocator census or
claim of isolating every percentage point to a single operation.

Formal acceptance is blocked. First close the deadline eligibility,
projection and edit-barrier defects. Keep the verified implementation
and witnesses available, then use a narrowly scoped Phase 5E.3c to
investigate repeated frontier conversion, duplicate frontier commits,
and the exact selection/advance overhead. Retain equality and group
atomicity in follow-up measurements. Phase 5D.3 Release exceptions,
Phase 5D.4 timing acceptance, the Phase 5D.5 larger real-time target
and deferred Phase 5C work retain their existing status. Phase 5E.4
has not started.

### Acceptance matrix

| Requirement | Result | Evidence |
| --- | --- | --- |
| Exact periodic event ordering | FAIL | Integer-grid oracle passed in both arm orders. An exact deadline can still stall when its Double projection exceeds an equal logical horizon. |
| Simultaneous event grouping | PASS | Independent calendar found 200 groups and 428 events in both arm orders. The 2 Hz and 49 Hz coincidence is included. |
| Inclusive scheduling horizons | FAIL | The exact-only projection stall and mixed exact/legacy selection witness reproduce unprocessed due work. |
| Processing budget atomicity | PASS | Existing directed group-count and injected wall-budget fixtures passed. |
| Source lifecycle and event identity | PASS | Directed pause, invalid rearm, stop/restart and replacement passed. Existing immutable identity and generation tests passed. |
| Processed-time ownership | FAIL | The exact-only witness reaches the requested frontier while a deadline at that frontier remains pending. |
| Active edit barriers | FAIL | Future deadlines are preserved in the existing test. A stranded exact edge due at the frontier can cross the edit barrier and count on newly attached wiring. |
| Legacy frequency compatibility | FAIL | An exact edge rounding onto a legacy deadline can block the eligible legacy edge and suppress the behind indicator. |
| Derived electrical causality | PASS | CD4060/4027 scope and ripple, CD4017 carry, CD4518/4520 and LS90/92/93 cascades, and synchronous common-clock regressions passed. |
| Existing RC timing compatibility | PASS | NE555 astable/monostable directed crossings, CD40106 and supply-reset crossing tests, oscillator activation/retirement, and timed scope traces passed. |
| General exact mixed-domain timing | DEFERRED | Phase 5E.4 remains unopened. |
| Scope acquisition | PASS | Existing acquisition tests and directed grouped XOR scope traces passed. |
| Regression integrity | PASS | 364 tests, 64 suites, 692 executions and all 453 arguments preserved. Zero failures/skips in the combined regression suite. Disposable witnesses intentionally assert the acceptance contract separately. |
| Release build and deployment | FAIL | Universal build passed. Test target uses 27.0. The app binary advertises 14.0 on both slices, so an app minimum of 27.0 is unverified by configuration and contradicted by the binary. |
| Release performance | FAIL | Four equivalent lightweight workloads exceed the 5% threshold in both orders. Wired and mixed-RC workloads remain within 5%. |
| Real-time throughput | FAIL | Two-display Release exceeds real time. The larger fixture remains at 0.504–0.513×. |
| Source integrity | PASS | Phase 5E.3a and incoming test correction verified. All changes in this phase are verification artifacts or documentation. |

## Phase 5E.3b.1 — Scheduler correctness corrections

### Baseline and reproduction

Canonical WORK main, its tracking branch and live GitHub main matched
`010d9b4be46e089598955afcd86e40707028bcaa`. The accepted Phase 5E.3a
working changes, incoming test correction and existing docs were preserved.
The original Phase 5E.3b logs and benchmark artifacts remain in their
original directory. Before editing production source, the retained
fixtures were rerun in a disposable copy with assertions for the
observed failures. The combined baseline reproduced 364 tests, 64
suites, 453 parameterized argument identities and 692 native ARM64
executions, with zero failures or skips.

| Witness | Before | After |
| --- | --- | --- |
| 1 Hz armed at 1.0007 s | Exact deadline 15007/10000. Its Double projection is 1.5007000000000001. Two requests at 1.5007 s each delivered zero events and left the behind flag set. The next representable horizon finally delivered one. | The first request at 1.5007 s delivers once and clears the pending indication. The repeat and the raised horizon leave the count at one. |
| Mixed exact/legacy at 0.5 s | Exact deadline 0.50000000000000001 s is ineligible even though it projects to 0.5. The legacy deadline equals 0.5. Neither was delivered and behind was false. | The legacy event is delivered once and the exact event remains pending for the later horizon. Repeating 0.5 does not replay it. |
| Active CD4017 rewiring | The edge remained pending at wiring time. Advancing the horizon delivered it on the new wiring and drove Q1 HIGH. | The edge is already delivered on the old topology. The attachment of an already-HIGH clock can create its own electrical observation. Advancing the horizon replays no source edge and leaves all decoded outputs unchanged. After reset, subsequent scheduled edges count normally on the new topology. |

### Scheduler and edit contract

A service boundary carries a Double coordinate and an optional exact
coordinate. Exact schedules compare against the supported round-trip
decimal form of a Double horizon. If that decimal cannot fit the
bounded rational representation, the exact deadline is compared against
the binary value of the request with full-width cross multiplication.
This affects horizon admission only. Legacy schedules retain their
indexed Double deadlines and Double horizon comparisons.

The scheduler filters for eligibility before choosing the minimum within
each representation. Exact deadlines order and group by rational equality.
Legacy deadlines order on their own axis and publish serially in existing
arm order on ties. When both domains have eligible work, their selected
minima compare by the Double coordinate, with exact publication first
at a projected tie. Mixed events never form one group. This bounded
policy does not define general exact ordering for RC or legacy time.

The scheduler uses the projected coordinate to advance RC and present
scope time. A rounded coordinate beyond the inclusive Double horizon
is clipped to that horizon when the exact event is already admitted.
The exact event identity and rational deadline retain their values.
Finishing the chosen interval permits delivery without another comparison
against the rounded deadline. RC settles first. If RC settlement
changes the arm set, the scheduler recomputes eligibility against the
new pending events. Pending-work status uses the same admission rule.

An edit drains all eligible work at the existing processed frontier
through the original topology. If that bounded attempt leaves work due,
the edit is rejected before history or topology changes. A directed
wall-budget test confirms that an attempted wire remains pending for
retry and can be applied after due work drains. Future events at the
same projected time remain queued when their exact deadline is after
the frontier. Equivalent rebuilds preserve pending event identity.
The correction does not change the analogue models or deployment settings.

### Verification

Permanent coverage adds eight tests to the existing scheduler suite.
It covers both original horizon failures, rewiring, blocked/retried
edits under the wall budget, mixed ties under both arm orders, binary
fallback for unrepresentable decimal horizons, and the independent
integer calendar. The oracle produces 428 deliveries in exactly 200
groups in both arm orders. Existing count-budget, paired edge, reset,
oscillator activation, derived carry and scope regressions remain in
the full suite. The retained directed trace also covers equivalent
rebuild, restart generation, replacement, RC-first and retirement.

Native ARM64 Debug passed 372 tests, 64 suites and 703 executions with
zero failures or skips. Every one of the 364 baseline test identities
and all 453 baseline arguments were preserved. The current suite has
459 argument identities. The standard universal Release application
contains ARM64 and Intel slices with the existing project settings.

Both Release slices still advertise macOS 14.0 and the test target
remains configured for 27.0. The Release build emits the existing
App Intents metadata warning.

### Targeted performance sanity check

Matched native ARM64 Release copies ran one warm-up and three measured
trials per workload, baseline first, with setup outside the timer.
Both runs preserved delivery and settle counts. The five corrected
median elapsed changes were −1.18% for the wired CD4060/CD4027,
+1.01% for single-source, +4.46% for four tied sources, +4.27% for
legacy fallback and +2.12% for mixed RC/periodic operation. Each
32,768 Hz trial delivered all 65,536 edges. The four-source case
delivered all 16,384 source events in 4,096 groups. This limited
comparison is against the immediately prior scheduler and does not
close the Phase 5E.3b formal performance failures. No optimisation
or threshold change was introduced.

### Evidence and handoff

The baseline and candidate snapshots and hashes, original and
corrected directed fixtures, Xcode result bundles, identity
comparison, native build output and raw timings are retained in
`work/phase5e3b1/` in the Codex workspace. The independent deadline
arithmetic is in `independent-deadlines.txt`. The full code delta
is in `correction.diff`.

The directed correctness criteria pass. Mixed-domain compatibility
keeps a projected-coordinate comparison between domains, with exact
eligibility and ordering within the supported rational domain.
The general exact mixed-domain policy and the prior performance
requirements remain open. The next task is the separately authorised
Phase 5E.3c performance investigation. Phase 5C, Phase 5D and Phase
5E.4 retain their previously recorded status.

## Phase 5E.3c — Targeted scheduler performance

### Baseline

The canonical WORK checkout was at `010d9b4be46e089598955afcd86e40707028bcaa`
with the verified uncommitted Phase 5E.3b.1 scheduler corrections. The
source and test checksums match the accepted snapshot. Local native
ARM64 Debug reproduced 372 tests in 64 suites and 703 executions,
preserving all 459 parameterized argument identities with zero failures
or skips.

Live GitHub main was `88627e475beed1f41026ddb2b4077b5de2f68f42`, one
commit ahead of local HEAD. A disposable fetch showed changes limited
to supply-coupled reset and its tests. The requested local scheduler
baseline was used for the experiment. The incoming commit was kept
separate from the timing measurements. The canonical checkout advanced
to that commit independently during verification.

### Independent changes

| Candidate | Native Release elapsed-time difference, forward and reverse | Decision |
| --- | --- | --- |
| Deferred frontier conversion | Legacy −49.8% / −50.1% | Retain |
| Integral rational addition shortcut | Single +3.0% / −4.2%, tied four +0.5% / −2.5% | Discard |
| Per-domain minimum caching | Independent −21.6% / −19.9%, tied four −15.2% / −9.4% | Retain |

The frontier can hold either an exact value or the latest unconverted
Double visited by the legacy path. Consecutive decimal interpretations
follow monotonic Double coordinates. A retained exact frontier that
leads its displayed coordinate still takes precedence when the existing
comparison requires it. Code needing a rational epoch or an edit
boundary resolves the deferred value on demand. An unrepresentable
decimal has the same result as eager conversion. An independent
300,000-transition model compared these cases with the previous eager
recurrence. A permanent scheduler test arms an exact clock after
a budget-limited legacy advance.

Selection caches the best deadline in each domain during its scan.
An exact deadline that cannot improve the current eligible exact
minimum needs no horizon comparison. A legacy deadline is computed once
per scanned source. Stable ties, exact/legacy eligibility, atomic
exact groups and the compatibility comparison of the two domain
winners stay the same.

The deadline experiment bypassed unnecessary rational normalization
when either summand was integral. It passed the independent Fraction
oracle's 76,115 checks including overflow tests. Its performance effect
did not repeat by execution order, so production advancement is unchanged.

### Measurement

The six workloads were the standalone periodic source, independent
sources, four tied sources, legacy fallback, mixed RC and periodic
operation, and the wired 32,768 Hz CD4060/CD4027 path. Native ARM64
Release runs used an isolated baseline and one variant per change.
Each series ran one warm-up and five measured trials with fixture
construction outside the timer. Variant order was reversed for the
second pass. The combined implementation was measured against the
same baseline in both orders. The harness checks delivered events,
groups, settle invocations and internal passes. See `raw.csv` and
`summary.csv` for the raw runs and medians/ranges.

| Workload | Combined forward | Combined reverse |
| --- | ---: | ---: |
| Legacy fallback | −52.6% | −53.1% |
| Independent sources | −23.1% | −22.2% |
| Four tied sources | −16.5% | −18.7% |
| Standalone periodic | −3.1% | −7.6% |
| Wired CD4060/CD4027 | +2.5% | +0.3% |
| Mixed RC and periodic | +0.2% | +1.8% |

All 432 trials completed. All paired workload counts matched.
The wired fixture and standalone runs delivered all 65,536 half-period
events. The four-source case delivered 16,384 events in 4,096 atomic
groups. The shifts in the two heavier workloads are below 5% in
this limited comparison. Reversal and fixture timing do not establish
formal acceptance across the broader Phase 5E.3b performance matrix.

### Regression and handoff

The final native ARM64 Debug suite passed 373 tests across 64 suites
and 704 executions with zero failures or skips. All 372 prior
test identities and 459 parameterized argument identities remain.
The independent calendar, exact and legacy horizon witnesses, live
edit barriers, RC-first fixtures, source lifecycle and scope tests
passed. Standard Release built ARM64 and x86_64 using the existing
deployment settings. Production changes are limited to Workbench
frontier storage and source selection. The deadline implementation,
analogue and digital component models and Phase 5C infrastructure
match the entry snapshot.

The source snapshots and hashes, test result bundles and identity
comparison, native benchmark logs and the rejected deadline
experiment are retained in `work/phase5e3c/` in the Codex workspace.
Phase 5D exceptions and outstanding requirements remain recorded.
The targeted optimization work is complete. Formal performance
acceptance and Phase 5E.4 await further direction.

Each retained optimization also passed all 15 existing scheduler tests independently in its native ARM64 Release build.

After the independent checkout update to `88627e4`, a fresh snapshot
with the same scheduler changes and both incoming reset files passed
375 tests, 64 suites and 706 executions, with zero failures or skips.
All 459 parameterized argument identities remain. Standard universal
Release succeeded on the updated source as well. The benchmark
comparison continues to use the explicitly requested 5E.3b.1 baseline.

## Phase 5E.3d — Final periodic scheduler performance acceptance

### Repository and verification

Canonical WORK main, its tracking reference and live GitHub main agreed
at `88627e475beed1f41026ddb2b4077b5de2f68f42` on entry. The expected
uncommitted scheduler, test and project settings matched the previously
verified 5E.3c snapshot. The two phase documents already contained
the 5E.3c handoff. No changes outside the expected working state were
found. The source snapshots and SHA-256 manifests are in this phase's
evidence directory.

Native ARM64 Debug reproduced 375 tests across 64 suites and 706
executions, with zero failures or skips. The test tree matched all 375
test and 459 argument identities from the accepted baseline. The full
suite includes the independent integer calendar matching 428 deliveries
in 200 groups in both arm orders, permanent exact/mixed horizon and
rewiring counterexamples, both service budgets, edit rejection and
retry, immutable event receipts and rearm generation, deferred frontier
semantics, legacy-to-exact arming, derived-clock and carry propagation,
RC-first ordering and scope acquisition. The focused trace and native
result bundle are retained. Source code was frozen for acceptance.

The standard universal Release build verifies ARM64 and x86_64.
The separate deployment discrepancy remains open. App slices advertise
macOS 14.0 while the test target is configured for 27.0. The existing
App Intents metadata warning and baseline Debug warnings were retained.

### Reference and matched method

The unmodified historical source archive is `eaef1c4258968bcfc282179b21f4c8e101e68880`.
The two instrumented copies share the current project settings for
their benchmark builds. The benchmark fixture file is byte-identical
to the Phase 5E.3b fixture. The instrumentation counts source deliveries
and group-triggered settles separately from all settle invocations and
the internal evaluation passes. Debug and optimized Release use native
ARM64 and run serially. Each workload series has one warm-up and five
measured trials in both variant orders, timed with monotonic uptime
after setup. The existing mixed RC fixture is also exercised with scope.

The incoming `88627e4` reset change stops reporting an active
supply-coupled network once its node has decayed. No benchmark
fixture contains a CD40106 or a recognized supply-coupled reset
network. The mixed RC fixture exercises the original NE555 astable.
On an empty reset-network list both implementations report inactive,
so the reset change does not create a different timed workload in
this matrix. The incoming model and tests are present in the full
regression. Performance in a crystal circuit with a live decaying
reset node is outside this reference matrix.

Equivalent workloads are assessed against the original 5% elapsed
threshold. Both median changes at or below 5% qualify as PASS, both
above 5% qualify as FAIL, and an order that straddles the threshold
is INCONCLUSIVE. The two, four, eight and sixteen tied-source workloads
are NON-EQUIVALENT. The old implementation serializes and leaves
the final peers due at the horizon. Current scheduling delivers the
complete final group and settles each group once. The count differences
and reduced serial work are useful operational comparisons and carry
no equivalent-work acceptance claim.

Each wired 32,768 Hz trial verifies all 65,536 source events and
the expected settled outputs over one simulated second. The independent
workload advances a small setup interval to create its arm epochs.
Its one setup event is excluded from throughput. The CSV separates
total events, measured events, group-triggered periodic settles,
total settles and evaluation passes. The earlier 5E.3b, 5E.3b.1 and
5E.3c evidence remains available for attribution and intermediate
comparisons. No performance exception is added here.

### Historical performance acceptance

The complete matrix contains 720 trials, including 120 warm-ups.
Debug has five PASS, five FAIL, one INCONCLUSIVE and four
NON-EQUIVALENT workloads. Release has six PASS, four FAIL, one
INCONCLUSIVE and four NON-EQUIVALENT workloads. The phase therefore
fails the historical performance gate. The wired Release divider
straddles the threshold at −1.16% and +6.54%, so its relative result
is inconclusive even though it exceeds real time in both orders.
The unscoped mixed RC workload is inconclusive in Debug. The scoped
mixed RC workload fails in Debug and passes in Release.

#### Repeatable failures and absolute differences

| Mode | Workload | Extra median elapsed, history first | Extra median elapsed, current first |
| --- | --- | ---: | ---: |
| Debug | single | +72.963 ms (+16.57%) | +92.044 ms (+21.10%) |
| Debug | single-scope | +67.138 ms (+13.55%) | +72.536 ms (+14.80%) |
| Debug | independent | +35.319 ms (+27.89%) | +31.536 ms (+24.70%) |
| Debug | legacy | +6.935 ms (+12.72%) | +6.492 ms (+12.01%) |
| Debug | mixed-scope | +19.364 ms (+5.10%) | +32.784 ms (+8.94%) |
| Release | single | +5.463 ms (+12.11%) | +7.142 ms (+15.86%) |
| Release | single-scope | +2.882 ms (+5.52%) | +5.718 ms (+11.26%) |
| Release | independent | +2.411 ms (+16.96%) | +2.613 ms (+19.42%) |
| Release | legacy | +0.416 ms (+7.67%) | +0.323 ms (+5.81%) |

Identical event, settle and evaluation-pass counts on the failing
equivalent workloads rule out additional simulation work by count.
They do not attribute every cycle. The existing 5E.3b profiles
locate single-source costs in rational deadline generation and
frontier publication, and independent-source costs also in minimum
selection and source-record access. The single-source regression
persists with scope disabled, so scope acquisition alone does not
explain it. Deferred frontier conversion addressed the earlier
dominant legacy string-conversion path. The remaining sub-millisecond
Release legacy overhead is most consistent with the general frontier,
selection and delivery path. No fresh allocation census or per-line
cycle attribution was made. For scoped mixed Debug, the same RC settle
and pass counts and the passing Release result point to Debug
orchestration and observation cost as candidates. Existing profiles
do not isolate that combination.

The sixteen-source fixture changes from 65,521 serial deliveries
and settles to 65,536 source events delivered in 4,096 groups and
4,096 settles. Its median Release elapsed time falls about 91%.
This is a non-equivalent operational improvement.

### Absolute Release real-time throughput

| Workload | History first | Current first | Periodic settles | Internal passes |
| --- | ---: | ---: | ---: | ---: |
| jk | 3.052× | 2.916× | 65536 | 69634 |
| two-displays | 1.118× | 1.090× | 65536 | 69636 |
| two-displays-scope | 1.101× | 1.101× | 65536 | 69636 |
| larger | 0.516× | 0.504× | 65536 | 102404 |
| larger-scope | 0.506× | 0.502× | 65536 | 102404 |

The divider and both two-display scope configurations pass the
1.0× absolute real-time reference. The larger configurations fail.
They use the same 65,536 periodic settles as the smaller wiring but
perform 102,404 internal evaluation passes versus 69,636 for the
two-display fixture. Their historical baseline is also below real
time. These results point to circuit evaluation and settling costs
as the larger circuit's main throughput constraint. They do not
establish six-digit clock throughput.

### Handoff

Scheduler correctness and the full Debug regression and universal
build pass. Historical performance and the larger real-time
requirement remain open. Keep the confirmed lightweight failures
visible as scheduler-specific acceptance work. If the owner requires
closure before proceeding, prioritize exact single-source advancement
and independent selection overhead, and confirm the remaining legacy
gap with the same fixtures. Recheck the divider with a focused repeat
to resolve order sensitivity. The scoped Debug RC result warrants a
targeted repeat before any production timing work. Consider the
larger fixture's electrical settling costs during the separately
authorized Phase 6 investigation while keeping its real-time
requirement open.

No correctness result requires a further scheduler change before
Phase 5E.4. The historical performance gate is still open. Proceeding
to 5E.4 on this scheduler requires an explicit owner decision to
carry the unresolved performance requirements forward. Phase 5E.4
has not started. The Phase 5D exceptions, outstanding timing and
real-time requirements, Phase 5C deferral and deployment discrepancy
retain their recorded status. No source change, commit or push was
made for this phase.

### Debug

| Workload | Historical → current median (history first) | Δ | Historical → current median (current first) | Δ | Result |
| --- | ---: | ---: | ---: | ---: | --- |
| single | 0.44036 → 0.51332 s | +16.57% | 0.43622 → 0.52826 s | +21.10% | FAIL |
| single-scope | 0.49543 → 0.56257 s | +13.55% | 0.49022 → 0.56276 s | +14.80% | FAIL |
| independent | 0.12663 → 0.16195 s | +27.89% | 0.12767 → 0.15920 s | +24.70% | FAIL |
| legacy | 0.05453 → 0.06147 s | +12.72% | 0.05406 → 0.06055 s | +12.01% | FAIL |
| tie2 | 0.06294 → 0.03882 s | -38.33% | 0.06303 → 0.03829 s | -39.25% | NON-EQUIVALENT |
| tie4 | 0.15577 → 0.05081 s | -67.38% | 0.15521 → 0.05037 s | -67.55% | NON-EQUIVALENT |
| tie8 | 0.42869 → 0.07522 s | -82.45% | 0.42367 → 0.07384 s | -82.57% | NON-EQUIVALENT |
| tie16 | 1.31956 → 0.12070 s | -90.85% | 1.31453 → 0.12004 s | -90.87% | NON-EQUIVALENT |
| jk | 2.22523 → 2.28751 s | +2.80% | 2.18215 → 2.27434 s | +4.22% | PASS |
| two-displays | 7.08614 → 7.20125 s | +1.62% | 6.94682 → 7.25758 s | +4.47% | PASS |
| two-displays-scope | 7.19395 → 7.26899 s | +1.04% | 7.08239 → 7.20957 s | +1.80% | PASS |
| larger | 15.20777 → 15.47134 s | +1.73% | 14.83258 → 15.12418 s | +1.97% | PASS |
| larger-scope | 15.29356 → 15.55712 s | +1.72% | 14.98864 → 15.25274 s | +1.76% | PASS |
| mixed | 0.36730 → 0.39374 s | +7.20% | 0.37043 → 0.38411 s | +3.69% | INCONCLUSIVE |
| mixed-scope | 0.37961 → 0.39897 s | +5.10% | 0.36652 → 0.39931 s | +8.94% | FAIL |

5 FAIL, 1 INCONCLUSIVE, 4 NON-EQUIVALENT, 5 PASS.

### Release

| Workload | Historical → current median (history first) | Δ | Historical → current median (current first) | Δ | Result |
| --- | ---: | ---: | ---: | ---: | --- |
| single | 0.04510 → 0.05057 s | +12.11% | 0.04503 → 0.05217 s | +15.86% | FAIL |
| single-scope | 0.05219 → 0.05507 s | +5.52% | 0.05079 → 0.05651 s | +11.26% | FAIL |
| independent | 0.01421 → 0.01662 s | +16.96% | 0.01345 → 0.01606 s | +19.42% | FAIL |
| legacy | 0.00543 → 0.00585 s | +7.67% | 0.00557 → 0.00589 s | +5.81% | FAIL |
| tie2 | 0.00689 → 0.00409 s | -40.58% | 0.00662 → 0.00393 s | -40.57% | NON-EQUIVALENT |
| tie4 | 0.01785 → 0.00565 s | -68.36% | 0.01724 → 0.00557 s | -67.68% | NON-EQUIVALENT |
| tie8 | 0.05134 → 0.00864 s | -83.17% | 0.04920 → 0.00837 s | -82.98% | NON-EQUIVALENT |
| tie16 | 0.17063 → 0.01489 s | -91.27% | 0.15757 → 0.01419 s | -91.00% | NON-EQUIVALENT |
| jk | 0.33150 → 0.32765 s | -1.16% | 0.32184 → 0.34290 s | +6.54% | INCONCLUSIVE |
| two-displays | 0.91817 → 0.89468 s | -2.56% | 0.90113 → 0.91771 s | +1.84% | PASS |
| two-displays-scope | 0.91602 → 0.90845 s | -0.83% | 0.92911 → 0.90849 s | -2.22% | PASS |
| larger | 1.94922 → 1.93916 s | -0.52% | 1.95186 → 1.98351 s | +1.62% | PASS |
| larger-scope | 1.93409 → 1.97800 s | +2.27% | 1.99865 → 1.99018 s | -0.42% | PASS |
| mixed | 0.05485 → 0.05552 s | +1.23% | 0.05550 → 0.05462 s | -1.59% | PASS |
| mixed-scope | 0.05637 → 0.05572 s | -1.16% | 0.05598 → 0.05666 s | +1.23% | PASS |

4 FAIL, 1 INCONCLUSIVE, 4 NON-EQUIVALENT, 6 PASS.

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

## Workbench GUI checkpoint — 2 December 2026

The Workbench supports two-axis and diagonal trackpad panning, automatic fit
on archive Open, and a labelled **Fit Circuit** toolbar button. Fit uses the
visible canvas and the complete circuit bounds without editing wiring or
coordinates. The title tracks the current filename or Untitled and uses the
native macOS unsaved-edit indicator. Deleting a part retains each attached
wire and replaces disconnected pins with reconnectable junctions.

The validated Golden Master is the audited upload `AND_gate_12-24_Clock.json`
with SHA-256 `f6c6fd07bca28161a9278b367cb7c4a79fad85fa79f5bfcc6f8d82f3c2bf324e`.
The static audit verified all 369 wires, 738 endpoint references, 144
junctions and 110 nets. Native ChipSim ran the unchanged archive at 10 Hz
and verified seconds and minutes carry, the 12-hour wrap from 12:59:59 to
01:00:00, and the 24-hour wrap from 23:59:59 to 00:00:00.

The checkpoint's native arm64 build completed and 44 focused tests passed.
The native UI verified automatic and manual fit, filename updates, cancellation
of Open and Save As, and reopening an edited archive with detached wires. A
disposable Golden Master copy kept all 369 wires when a CD4511 was deleted.
The automated check reconnected all 16 pins to a replacement and verified
seconds-to-minutes carry. The original archive was preserved byte for byte.
Panning axes and zoom levels were covered in tests. Physical diagonal
trackpad input was not exercised.

**Outstanding** — The verified zoom gesture is trackpad pinch. Mouse-based
zoom remains open for a later change.

## Functional recovery checkpoint — Archived CD4510 startup

### Confirmed regressions

The original six-digit archive passed startup and the first minute rollover at `af137a7`. Its immediate successor, `06bb45b`, admitted a possible asynchronous preset while the hours-units preset enable was still provisional during opening. Its successor, `5fd69b1`, seeded both possible previous clock levels from provisional Z. The subsequent idle HIGH carry could therefore count as a rising edge on seconds tens before the first user tick.

### Correction and verification

Archive loading now lets the CD4510s present their initial outputs while the derived nets settle. The next pass samples the settled controls and seeds clock history without replaying the initial carry establishment as an edge. Normal four-state counter evaluation is preserved. The new regression tests cover actual ripple wiring with preset feedback and genuine floating inputs after startup.

The unchanged owner archives passed the targeted native ARM64 Debug tests. Every checked counter and display value matched from startup through second 122. The six-digit clock reached 00:02:02 and the two-digit circuit wrapped from 99 to 00. Twenty-one targeted tests passed. One full native ARM64 Debug run passed 398 tests in 69 suites and 729 executions with zero failures or skips. All 396 prior test identities and 459 parameterized argument identities were preserved.

The owner manually confirmed zero initialization on both originals, 00–99 counting on the two-digit circuit, and 00–59 seconds with successful seconds-to-minutes carry on the six-digit clock. Minutes-to-hours and 12/24-hour rollover were outside this acceptance. Prior requirements and deferrals remain in force.


## Workbench Phase 1 — Two-pin component snapping

Verified on 3 December 2026. The Workbench previews two green endpoint rings
when an unwired supported component is dragged into a unique pair of loose
wire ends. Both pins must align after one translation at the user's chosen
rotation. The drop replaces both junction endpoints in one undoable edit and
preserves wire IDs, colours, waypoints and existing routing attributes. The
editing path uses the existing archive format and simulation engine.

Without detached endpoint metadata, eligibility is based on geometry and
topology. Each eligible end is a single-wire junction, and the pair must
belong to different nets. Ambiguous matches, coincident pins or junctions,
multi-wire junctions, and pairs outside the tolerance use normal placement.
A one-wire stub with matching geometry is indistinguishable from a loose
end left by deletion. The feature applies to individual part drags.

The native arm64 Debug app build passed. Four focused Swift Testing tests
(five executions) passed, covering both appearances, capacitor and through-hole
LED replacement, pin ordering at quarter-turn rotations, ambiguity, occupied
pins, shared nets, tolerance, save/reopen, and Undo/Redo. The green preview was
checked through the placement model and built view. The owner subsequently
confirmed that Phase 1 passed manual acceptance on 3 December 2026.

On a disposable copy of `261203-2_AND_gate_12-24_hour_clock.json`, vertical
10 kΩ R3 and horizontal 1N4148 D4 were removed and replaced with the new
placement operation. A save/reopen preserved all 367 wire IDs, remapped
endpoints, colours, waypoints, routing attributes and the original junctions.
Native headless ChipSim verified startup and each of 3,601 rising edges at
the saved 1 Hz using deterministic simulated time. The transitions
00:00:59 → 00:01:00 and 00:59:59 → 01:00:00 passed. The original archive's
SHA-256 remained
`73b868e852a123d0348e506ea2ecfeafec4e93eefacb80c3f0e2b99cb9317754`.


## Workbench Phase 2 — General single-pin snapping

Verified on 3 December 2026. A free terminal on an unwired or partially wired
supported two-pin part can snap to a loose wire end or an open component pin.
A unique aligned pair takes priority over a single match. The original
rotation preserves pin order and polarity. Option suppresses the preview
and uses ordinary placement on drop. The search retains the Phase 1
zoom-scaled tolerance and requires grid alignment.

Direct pin contact uses the existing wire attachment route. Its wire is
visible when the components separate. Reconnecting a loose end keeps its
wire ID, colour and waypoints. The whole move and connection share one
undoable edit. Existing branch movement and archive encoding are reused.
The editing path excludes occupied pins, explicit no-connect marks, wire
segments and multi-wire junctions. As in Phase 1, a matching one-wire stub
is indistinguishable from an end left by deletion.

The normal native arm64 Debug build passed. The two focused suites passed
eight tests across ten executions. They checked a resistor connected to a
2N3904 base in both appearances, a partially wired vertical resistor
connected to a loose end, diode and capacitor contact to a CD4510 pin,
priority, ambiguity, suppression, Undo/Redo and archive round-trip.
Automated coverage verified suppression through the placement operation.
The owner subsequently confirmed that Phase 2 passed manual acceptance on
3 December 2026.

The disposable `261203-2_AND_gate_12-24_hour_clock.json` copy passed Phase 1
two-pin replacement of R3 and D4. Save/reopen preserved all 367 wire IDs,
remapped endpoints, colours, waypoints and routing attributes. Native
headless ChipSim passed startup and 3,601 rising edges at 1 Hz, including
00:00:59 → 00:01:00 and 00:59:59 → 01:00:00. The original archive retained
SHA-256 `73b868e852a123d0348e506ea2ecfeafec4e93eefacb80c3f0e2b99cb9317754`.


## Workbench Phase 3 — Junction and wire segment snapping

Verified on 3 December 2026 against baseline
`2af6dce433d11b782a30fb2a54d704229ba62ccd`. A free terminal on an unwired or
partially wired supported two-pin part can join an existing junction or a
grid-aligned point on a visible wire. The preview uses the existing green
ring and Option suppression. A unique Phase 1 or Phase 2 paired contact
takes priority. For a branch-only match, grid candidates must identify one
free terminal and one net. A tie between branch points falls back to
ordinary placement, as do independent wire crossings and overlaps.

A successful split reuses the wire editor's junction and scope remapping.
The two resulting sections keep the original colour and rendered route.
The first keeps the old wire ID, and the second gets a fresh ID. A scope
probe at the split becomes junction-attached. Before and after probes
retain their positions on the corresponding sections. An existing junction
takes the branch directly. The added contact becomes a visible lead if
the component is moved away. The move and electrical edit share one undo
entry and use the existing archive format and simulation engine.

The native arm64 Debug build and three focused suites passed. The 11 tests
ran 15 executions covering both appearances, horizontal and vertical
splits, junction reuse, diode orientation, partially wired components,
crossings, overlaps, probe placement, archive round-trip and Undo/Redo.
Option suppression was exercised through the placement operation.
Live pointer and Option-key interaction were outside this run. The owner
subsequently confirmed successful Phase 3 manual acceptance on 3 December
2026.

On a disposable `261203-2_AND_gate_12-24_hour_clock.json` copy, Phase 1
replacement of R3 and D4 preserved all 367 original wire IDs and routes.
Phase 3 added a capacitor branch by splitting wire 17 at (1530, 40).
Save/Open preserved all original electrical nets and the new branch.
Native headless ChipSim checked startup and 3,601 rising edges, including
00:00:59 → 00:01:00 and 00:59:59 → 01:00:00. Both validated reference
archives retained their pre-run SHA-256 hashes.


## Workbench Phase 4 — Transistor snapping

Verified on 3 December 2026. The Workbench uses the existing physical pin
numbers and appearance geometry for 2N3904, BC547B and 2N3906. One free
terminal can attach per drop, with the user's rotation and existing
attachments preserved. A partially wired transistor cannot snap its free
pin back to either net already attached to it. Several qualifying pins
or independent target nets cause ordinary placement. The earlier two-pin
replacement path remains available to supported two-pin parts.

The normal native arm64 Debug build and three focused suites passed
(14 tests across 20 executions). Coverage included independent base,
collector and emitter connections, the two lead orders, both appearances,
junction and wire segment attachment, partial wiring, ambiguous matches,
Undo/Redo and archive round-trip. The placement tests exercised Option
suppression through the existing flag. Live pointer and Option-key
interaction were outside this run.

On a disposable copy of `261203-2_AND_gate_12-24_hour_clock.json`, Q3
(2N3904) was replaced. The ordinary wire editor reconnected the base
and collector, and the free emitter snapped to the loose end of wire 564.
Save/Open preserved the partition of original electrical terminals and
all 367 original wire IDs. Native headless ChipSim passed startup and
3,601 rising edges at the saved 1 Hz, including 00:00:59 → 00:01:00 and
00:59:59 → 01:00:00. Both validated reference archives retained their
pre-run SHA-256 hashes.

On 3 December 2026, the owner authorised committing and pushing both
Workbench phases to `origin/main`. Phase 4 manual acceptance remains
unconfirmed. The validated archive hashes are:

- Golden Master `AND_gate_12-24_Clock.json` — `f6c6fd07bca28161a9278b367cb7c4a79fad85fa79f5bfcc6f8d82f3c2bf324e`
- `261203-2_AND_gate_12-24_hour_clock.json` — `73b868e852a123d0348e506ea2ecfeafec4e93eefacb80c3f0e2b99cb9317754`


## Phase RC.1 — Grounded RC electrical correctness

4 December 2026. The grounded RC solver inherited physical rail identity
from the existing electrical island resolution. A closed mechanical
ground-return contact enables the grounded voltage and exponential
integration. An open return leaves the capacitor voltage stored and
makes the ground-referenced measurement unavailable. A plain logic LOW
does not establish physical ground. A high-impedance source disconnects
only its own leg. An undefined strong source suspends the entire solution
and the scope shows X. With definite sources restored, integration
continues from the last stored voltage without estimating how charge
might have changed during contention.

The native ARM64 Debug build passed. All 51 selected tests passed across
GroundedRCSystemTests, MechanicalSwitchTests, CapacitorTimingTests,
SupplyCoupledResetTests, TimingSystemTests and OscilloscopeTests. The
grounded RC cases covered exponential charge and discharge, source and
return contacts, held capacitor voltage, logic LOW on the return, one
contended source, contention alongside another driven leg, recovery and
floating sources.

The native headless check opened a disposable copy of the validated
`261203-2_AND_gate_12-24_hour_clock.json` and verified all six counter
digits and display glyphs at startup and after each of 3,601 rising edges
at the archived 1 Hz setting. This included 00:00:59 → 00:01:00 and
00:59:59 → 01:00:00. The tested archive and the Golden Master matching the
recorded SHA-256 retained their hashes. The same-named working copy in
the ChipSim documents folder had a different hash before the run and
was also preserved byte for byte.

The model remains limited to the passive, single-capacitor timing node.
Contact and rail behavior is ideal, with no parasitic paths or charge
estimation during contention. Charge continuity across Workbench net
rebuilds and CD40106 debounce integration remain outside this phase.


## Phase RC.2 — Grounded RC and CD40106 integration

4 December 2026. Starting from RC.1, the solver recognises one grounded
capacitor with resistor sources and optional CD40106 fan-out. A contact
attached to the timing node is supported when its wired destinations
are physical ground. Closing a definite ground clamp sets the capacitor
to 0 V in the same settle. The clamp fixes the voltage even when a
resistor-isolated source is undefined. With the clamp open, X suspends
the solution and publishes an undefined Schmitt input. Z disconnects its
resistor leg, so an entirely undriven grounded capacitor holds its last
voltage. The CD40106 reuses its hysteresis evaluation in both RC models.
Power loss clears its memory, and valid voltage in the hysteresis band
does not initialise a new state after power returns.

Grounded RC solves the next reachable threshold from the current
voltage and Thévenin target whenever the existing engine evaluates a
timing step. A crossing that would leave all receivers in their current
state consumes no timing stop. Source reversal cancels the preceding
prediction. The recorded 10 kΩ / 100 nF fixture measured 0.867500568 ms
from 0 V to 2.9 V toward 5 V and 0.967584026 ms from 5 V to 1.9 V toward
0 V. Both were measured on engine settle callbacks at the Schmitt output
edge. The asymptote tests covered targets at both thresholds.

The normal native ARM64 Debug build passed. The focused native test
run rebuilt the final sources and passed 57 tests across seven suites,
covering grounded RC, CD40106 integration, mechanical switches, NE555
timing, supply-coupled reset, timing-system coexistence and oscilloscope
behavior. A native headless run on a disposable copy of the validated
`261203-2_AND_gate_12-24_hour_clock.json` checked startup and every one of
3,601 rising edges at the archived 1 Hz setting, including 00:00:59 →
00:01:00 and 00:59:59 → 01:00:00. Both validated reference archives
retained their recorded hashes.

The circuit model assumes ideal contacts, 0 V and 5 V definite sources,
and the typical fixed CD40106 thresholds. Additional timing-node loads,
coupled RC networks and direct contacts to non-ground sources are
outside the supported topology. Rotary encoder support and capacitor
voltage continuity across unrelated net rebuilds remain deferred.


## Phase RC.3 — Manual RC fixture acceptance

4 December 2026. The owner accepted the manual switch, grounded RC
and CD40106 fixture in 💼 WORK | ChipSim — Development. Minor GUI
issues were deferred for a separate session.

## Phase RC.4 — Rotary encoder with integrated push switch

A 20-detent encoder exposes passive A, B, C, S1 and S2 terminals. With
C at GND and external pull-ups, a clockwise detent produces
11 → 01 → 00 → 10 → 11 and anticlockwise produces 11 → 10 → 00 → 01 → 11.
Each change is delivered and settled separately by the Workbench at
5 ms intervals by default (20 ms per detent). The interval is editable
while the encoder queue is idle, from 0.1 ms to 1,000 ms per transition.
The push-switch contacts operate separately. Each contact is ideal,
with no generated voltage or mechanical bounce.

Selecting the encoder shows a native slider with 20 increments,
single-detent minus and plus buttons, and the momentary push button. The
slider returns to the centre after editing without queuing transitions.
The shaft advances on delivered contact changes and wraps once per
revolution. Archive and duplication retain the configured interval and
normal placement and wiring. New encoder instances start with open
contacts and no pending motion.

The installed KiCad 10 `Device:RotaryEncoder_Switch` symbol and
`Rotary_Encoder:RotaryEncoder_Alps_EC11E-Switch_Vertical_H20mm` footprint
both identify the five electrical pads as A, B, C, S1 and S2. The
Workbench maps them in that order to terminal IDs 1–5. The footprint
places A/C/B on the quadrature side and S2/S1 on the push side in top
view. Its two MP pads are mechanical and have no simulator terminal.
Native schematic import retains the embedded pin coordinates and
netlist import maps the same named pads. The generic detent convention
and timing still need confirmation against the fitted encoder.

One normal native ARM64 Debug build passed. The final focused native
run passed 68 tests in eight suites. It covered five clockwise detents,
three anticlockwise detents, rapid queued direction changes, silent
recentering, twenty detents per revolution, external pull-ups, independent
A/B/push grounded RC and CD40106 paths, scope timestamps, physical
pin geometry, KiCad schematic/netlist mapping, Archive Save/Open and
duplication. A native headless run on a disposable copy of the validated
1 Hz clock passed startup and 3,601 rising edges, including 00:00:59 →
00:01:00 and 00:59:59 → 01:00:00. Both validated reference archives
retained their recorded hashes.

On 4 December 2026 the owner confirmed manual acceptance of the RC.4
encoder, including slider interaction in the Workbench. The six-digit
circuit retained its validated source for regression. Encoder
integration remains a separate task.


## Phase S.1 — Oscilloscope triggered acquisition

The Workbench scope offers CH1–CH4 source selection, rising and falling
edges, an adjustable analogue threshold (2.5 V by default), and
Auto, Normal and Single acquisition. Auto starts on CH1 rising and
continues the existing live scroll until a trigger. Each triggered
window starts 25% of the span before the trigger and ends 75% after
it. The plot marks the trigger with T. The acquisition status is
Armed, Triggered during post-trigger collection, or Stopped.

Trigger detection reads consecutive acquisition samples at simulation
timestamps. Digital transitions require definite LOW→HIGH or HIGH→LOW.
X, Z, a missing reading or a change of signal type breaks continuity.
Analogue crossing time is estimated by linear interpolation between the
recorded voltages. The plot uses existing acquisition points, so
changes between samples remain limited by the sample spacing. The
idle acquisition path uses the same simulation frontier as scheduled
work. View refresh and placement have no trigger clock.

The existing 8,192-entry ring per channel remains the live acquisition
buffer, with one separately held completed capture of up to the same
size per channel. Nearby recorded samples can provide boundary context.
Missing pre-trigger coverage and samples lost to buffer wrap are
reported per channel. Normal rearms after a shot and displays the
completed capture until the next shot. Auto also rearms and returns
to the rolling view after one capture span beyond the last completed
window without a new trigger. Single freezes the completed capture
without pausing the circuit. Rearm starts a fresh trigger history while
retaining the completed capture. Run and Clear start fresh history.
Changing a probe clears its held capture to keep probe labels consistent.

The native ARM64 Debug build passed. The four focused suites passed
29 tests covering digital and analogue triggers, 25/75 timestamps,
independent four-channel capture, X/Z rejection, repeat and rearm,
capacity and pre-trigger loss, idle sample timing, one complete
encoder detent in Single mode, continued rotation, and shared capture
state through the native dock/undock handoff. Existing cursor,
probe-archive and free-run checks passed. Both validated reference
clock archives retained their recorded SHA-256 hashes.

Trigger settings and waveforms are session state. Existing archives
continue to persist probe attachments. The owner confirmed Phase S.1
manual acceptance on 4 December 2026, before Phase S.2 began.


## Phase S.2 — Oscilloscope waveform zoom and navigation

A shared four-channel viewport is independent of the acquisition time
window. Zoom In and Zoom Out work at the centre, and the mouse wheel
and trackpad pinch zoom at the pointer. Drag the plot, scroll
horizontally, or Shift-scroll to pan. Pan clamps at either edge of the
retained capture, including when the live Auto window advances.
Fit Capture restores the full window. Go to Trigger brings the recorded
marker back into view at the current zoom where the bounds permit.
The display reports the effective time per division.

Zoom Between Cursors takes the smaller and larger of the existing
absolute A and B timestamps. It is unavailable when the timestamps
coincide or fall outside the capture. Navigation anchors the cursors
in simulation time. Off-screen handles retain their original
measurements and remain draggable from the edge. The Workbench
shares navigation with the undocked native window. A new trigger
starts with a fitted viewport.

Zoom and pan read the existing capture and change only display
coordinates. Digital steps stay at the acquired edge times. Analogue
rendering clips the existing straight lines between measured points,
with no additional sample detail or extrapolation in a zoomed view.
Captured data, the trigger timestamp and acquisition settings are
preserved while examining a held shot. The circuit remains independent
of display navigation.

The native ARM64 Debug build passed. All 34 focused tests across five
suites passed, including zoom in/out and Fit, panning and trigger
position, absolute and coincident cursor timestamps, rendered digital
and analogue segments, a completed Single capture while the circuit
continued, and the native dock/undock state handoff. Both validated
clock archives retained their recorded SHA-256 hashes.

On 4 December 2026 the owner confirmed manual acceptance of Phase S.2
and reaffirmed acceptance of the rotary encoder slider interaction.

## Phase WB.1 — Net label alignment

On 9 December 2026 the owner confirmed manual acceptance with all 13 tests passing. WB.1 aligns existing net labels to their attachment points without changing electrical connectivity or the archive schema. The native ARM64 Debug build and 45 focused automated tests passed during WB.1 verification. The clock Golden Master retained its SHA-256.

## Phase WB.2 — Persistent rotary encoder controls

On 9 December 2026 the owner confirmed manual acceptance with all 19 tests passing. Docked encoder controls keep their instance identity across selection and ordinary edits. Explicit closure, encoder deletion and document replacement remove obsolete controls. WB.2 passed the native ARM64 Debug build and 42 focused tests. The clock Golden Master retained its SHA-256.

## Phase WB.3 — Workbench text annotations

On 9 December 2026 the owner confirmed manual acceptance with all 19 tests passing. Workbench notes support multiline text, size, colour and regular, bold or italic styles. The notes are included in Fit Circuit and stay independent of electrical connections. The optional archive field preserves annotation identity and formatting, and older archives without notes still open normally. WB.3 passed the native ARM64 Debug build and 49 focused tests.

This completes manual acceptance of all three Workbench phases. WB.1 passed 13/13, WB.2 passed 19/19 and WB.3 passed 19/19.

## Phase WB.4 — Net label autocomplete and duplication

The owner formally accepted WB.4 with all **18 manual acceptance tests passing**. The native ARM64 Debug build and **38 focused automated tests** passed. The tests covered filtering, exact-name selection, case-sensitive connectivity, duplication and cancellation, undo and redo, archive persistence, and the existing label alignment.

WB.4 build verification preserved all **39 circuit archives**. During the acceptance checkpoint, all archives were preserved as found. The current `dCircuit.chipsim` differs from its earlier build-verification checksum. The SHA-256 of `261209_rotary_clock_1Hz_GM.chipsim` remains `0431fe0bcb59ea3d2bc7196e6955e090445aa232de9f6d8bb17110f3903f3f54`.

The next planned Workbench phases are **WB.5 — Oscilloscope capture export** and **WB.6 — Electrical rule checking**. The standalone logic probe is deferred. Live pin inspection remains in the backlog.

## Phase WB.5 — Oscilloscope capture export

The Workbench can copy a capture as an image or save it as PNG. Export uses the current displayed trace, viewport, trigger and cursor settings, and channel provenance. All 28 focused automated tests passed. Clipboard integration was demonstrated successfully in ChatGPT. The full 22-item manual acceptance checklist awaits formal confirmation.

## Phase WB.5A — Oscilloscope status refinement

The scope presents acquisition, trigger and held-capture state separately, with consistent status indicators when docked or in a separate window. All 19 focused automated tests and 12/12 manual acceptance tests passed.

## Phase WB.5B — Analogue oscilloscope sampling resolution

The oscilloscope now evaluates the existing analytical RC trajectory between settled readings for probed standalone grounded RC nodes. The acquisition window and RC time constant determine the spacing, with a cap on per-interval work and the existing history capacity. Electrical behaviour, CD40106 switching and digital acquisition were preserved.

In the 10 kΩ / 1 µF fixture, each 96 ms charge and discharge trace increased from 8 to 248 samples. The maximum gap dropped from 16 ms to 0.391 ms, and the maximum observed plotting error dropped from 370 mV to 0.92 mV. The original push button clamps the capacitor directly to ground. The exponential discharge test drove the same resistor to 0 V in memory.

Extra sampling applies to the existing standalone model with one ground-referenced capacitor and resistors driven from definite levels. Open resistor legs can be ignored when another leg supplies a definite drive. Clamp, floating return, undefined source, coupled nodes, extra capacitors and unsupported loads receive no extrapolated trajectory. The analogue trigger still interpolates between settled samples, so its marker can be offset from the threshold crossing on the denser trace.

All 60 focused automated tests and 10/10 manual acceptance tests passed.

### End-of-day Golden Master verification

`261209_rotary_clock_1Hz_GM.chipsim` matched SHA-256 `0431fe0bcb59ea3d2bc7196e6955e090445aa232de9f6d8bb17110f3903f3f54` and passed 61 rising edges at its saved 1 Hz on a disposable copy, including the first minute carry. The original circuit archive was preserved. WB.6 remains planned.

## Phase WB.6 — Electrical Rule Checker

### WB.6A — Read-only architecture audit

The audit identified the existing Check Circuit rules and navigation, saved net identities, available settled evidence, and gaps in electrical pin metadata. It established the read-only boundary for later phases.

### WB.6B — Core checks

The immutable diagnostic snapshot supports deterministic findings and severity. Checks cover saved-net rail shorts, required explicit supplies, existing definite contention, and floating or undriven inputs where component roles and connectivity provide adequate evidence. The native ARM64 Debug build and 9 focused tests passed.

### WB.6C — Interface and navigation

The existing Check Circuit panel gained severity counts, ordered findings, physical pin and net details, and component, pin, wire and net navigation. The canvas retains its zoom. Diagnostic highlights follow branches and matching labels, and clearing a diagnostic preserves a separate manual highlight. The native ARM64 Debug build and 34 focused tests passed.

### WB.6D — Owner acceptance and follow-up

The owner reported all 28 original WB.6D manual tests passed. WB.6D.1 later identified a running application that predated WB.6B and WB.6C. The current evaluator and panel both reported the isolated U30 input on the saved working copy. The separate missing encoder pull-up exposed a coverage gap in the rule for undriven nets.

WB.6D.2 added one missing-bias warning per saved grounded-contact input net when opening the contact leaves no defined drive. The rule accounts for grounded capacitors and preserves recognised analogue nodes and intentionally released signals. The native ARM64 Debug build and 18 focused tests passed.

During manual testing, a 10 kΩ resistor attached to ENC_A on one side with its other terminal floating incorrectly cleared the warning. WB.6D.3 corrected the rule to examine the opposite terminal. An open remote end or a remote net with only known non-driving terminals leaves the warning active. A complete connection to a physical rail or definite driver clears it. The native ARM64 Debug build and 20 focused tests passed. The owner confirmed **6/6 final WB.6D.3 manual tests passed**.

### Limits and archive protection

Ambiguous passive paths, resistor chains, conditional drivers and SPDT alternatives are deferred where the existing evidence cannot prove a fault. Switched-island analysis and generalized potential contention remain deferred, and electrical terminal classification is incomplete.

A fresh focused run on a disposable copy of the protected `261209_rotary_clock_1Hz_GM.chipsim` produced zero ERC diagnostics. Its SHA-256 matched `0431fe0bcb59ea3d2bc7196e6955e090445aa232de9f6d8bb17110f3903f3f54`. All 39 inventoried circuit archives matched their hashes at entry to this checkpoint.

Earlier observations showed that the separate working archive `261209_rotary_clock_1Hz.chipsim` changed between the WB.6D.1 investigation and later checks. An interim comparison showed an added 10 kΩ resistor and wire changes. Its checkpoint-entry SHA-256 is `ffcf9e407d525dd0f737351f3a3f4689d4d521e5551a9ae341f7e27d6c08a940`. The source of the archive changes was not verified. They were separate from the ERC implementation.

The ChipSim User Manual is the next planned project. WB.5's full 22-item manual checklist still awaits formal confirmation.


## Phase WB.13 — 2N7000 enhancement-mode MOSFET

The owner accepted WB.13 after 46 focused automated tests on native ARM64 Debug and 9/9 manual checks. ChipSim adds the onsemi 2N7000 as a separate component using the face-on TO-92 artwork, an N-channel schematic symbol and KiCad mapping for `Transistor_FET:2N7000` with `TO-92_Inline`. The front view has source on pin 1, gate on pin 2 and drain on pin 3. The disposable low-side circuit verified that an ideal 0/5 V gate control switches a red LED through a 330 Ω load resistor with a 10 kΩ gate pull-down. [onsemi datasheet NDS7002A/D, Rev. 11](https://www.onsemi.com/pdf/datasheet/nds7002a-d.pdf)

The limited 0–5 V DC solver uses a high-impedance gate, source-referenced drive, a fixed 5.3 Ω channel at VGS ≥ 4.5 V, and an approximate intrinsic diode from source to drain. Unresolved gate or intermediate bias yields no DC operating point. The digital fallback omits the diode. The model omits gate charge, transient effects, leakage fitting, breakdown and thermal or current limits. Mechanical contacts are outside the supported DC topology.

## Phase WB.14 — CXO-DIP8 Physical DIP package

The owner accepted WB.14 after 20 focused automated tests on native ARM64 Debug and 16/16 manual checks. Matching-scale Light and Dark renders showed the brushed-metal lid and live frequency imprint. The 120-point square body is 61% of the rendered CD4060 length and 1.2 times its width. The top-view terminals are inset 20 points, with 1 EN upper left, 4 GND lower left, 5 OUT lower right and 8 VCC upper right. The pin-one dot and terminal legends remain visible independently of designation and value settings. Text stays upright through rotation.

The schematic, oscillator behaviour, and attachment identities were retained. Wires, pin labels and pin probes follow the repositioned terminals while saved bends and junctions keep their coordinates. Visual compatibility of the existing crystal-driven clock in Physical DIP remains open, including wire approaches, labels and probe placement near the can.

### Archive integrity

All 41 inventoried circuit files matched their checkpoint-entry checksums. The Golden Master `261209_rotary_clock_1Hz_GM.chipsim` matched SHA-256 `0431fe0bcb59ea3d2bc7196e6955e090445aa232de9f6d8bb17110f3903f3f54`.


## Phase WB.14A — Oscillator library consolidation

Native ARM64 Debug and 25 focused automated tests passed. The owner confirmed 15/15 manual acceptance checks and verified the new oscillator in the working six-digit clock.

New circuits place **Oscillator (CXO-DIP8)** at 1 Hz. Set Frequency offers 12 presets and custom Hz/kHz entry within 0.1 Hz–100 kHz. Values outside that range remain in use on existing parts until a valid replacement is applied. Saved and KiCad-imported MHz settings, the 1 MHz fallback for unconfigured older oscillators, and manual Clock Source archives retain their original behaviour. The WB.14 metal can, terminal geometry, 50% duty cycle, enable and power behaviour, and timing implementation are unchanged.

## Phase WB.15 — Switch and rotary encoder design review

The owner retained the existing switch and rotary encoder artwork and functionality, completing the component artwork review. The pending switch and encoder diffs are separate interaction changes. They extend the wiring guard from selected terminals to all active wire starts, including wire segments. The switch blocks actuation and releases a held contact. The encoder releases its held push contact. Those diffs remain pending separate review and validation.

The existing crystal-driven clock still needs visual compatibility inspection around the relocated CXO-DIP8 terminals, including wire approaches, net labels and oscilloscope probes in Physical DIP. WB.16 Dark mode visibility is the next development phase.

The protected `261209_rotary_clock_1Hz_GM.chipsim` matched SHA-256 `0431fe0bcb59ea3d2bc7196e6955e090445aa232de9f6d8bb17110f3903f3f54`. The 41 inventoried circuit files retained their checksums.


## RN.3 — Isolated ChipSim Xcode naming migration

The `rn3/chipsim-naming` worktree started at checkpoint
`4f62e86f8fe025c481f7e14680ec3c42b7acbe55`. Xcode lists
`ChipSim.xcodeproj`, the shared `ChipSim` scheme, and the `ChipSim` and
`ChipSimTests` targets. The app entry point is `ChipSimApp.swift`,
the test sources are in `ChipSimTests/`, and 73 test source files
now import the `ChipSim` module.

The ARM64 Debug build and universal Release build passed using fresh
DerivedData. The Release executable includes ARM64 and x86_64.
Four focused hosted tests passed across application appearance and opening
native and legacy circuit files. The app bundle and executable are
`ChipSim.app` and `ChipSim`, and the hosted test bundle is
`ChipSimTests.xctest`. Both build configurations resolve the test host
and bundle loader to the renamed app executable. Generated metadata kept
the app and test bundle identifiers and the existing document declarations.

The primary WORK pending files and RN.2 recovery backup were verified
intact. All 41 circuit files and five acceptance demonstrations matched the
RN.2 checksums, including the owner-confirmed NE555 physical LED revision
and the protected Golden Master. RN.4 will validate the pending-work
mapping and broader functionality. The GitHub and primary checkout rename
is planned for RN.5, followed by the HOME migration in RN.6.


## RN.4 — Functional and pending-work migration validation

The RN.3 source inventory matched the naming-only transformations. Fourteen
focused native ARM64 Debug hosted tests passed. The disposable Golden Master
covered 1 Hz timing, seconds-to-minutes carry, RUN/SET, encoder adjustment,
both hour ranges and oscilloscope acquisition. Check Circuit reported no
issues. Short checks of the disposable NE555 and MOSFET demonstrations
verified timer output transitions and LED switching.

The separate combined checkout compiled with five modified tracked and nine
untracked pending paths restored, including the renamed test paths and
imports. WORK, the recovery backup and all 46 original archive and demo
checksums were preserved. ChipSim retained the recorded preferences. Native
Save As and reopen preserved the full circuit JSON.

Finder reported ChipSim Workbench as the document kind and retained the
legacy simulator as default. Explicit targeting opened the disposable circuit
in the RN.3 build. Default Finder routing, the Dock label and continuity of
pre-existing recent documents remain owner acceptance checks. RN.5 awaits
approval.


## RN.4B — Document icon correction

The original document ICNS was backed up outside the repository. Its
SHA-256 is `9206e6d130d1b8e5f1b81985aeedda0981bca553af0b05c23d474f6b7155ce86`.
The replacement SHA-256 is
`09beba8768203554e20bce715d8ec3814d45cceec7663c4632445061cfd85bc1`.
The same ten PNG representations were normalized with sips and packaged
with Apple's iconutil. Re-extraction rendered 16 and 32 pixels without
noise. The encoder used native ARGB chunks for those two 1× slots. All
alpha and opaque RGB values matched. The other eight decoded images
matched exactly, and the small ARGB slots differ at translucent edges.

The ARM64 Debug build included the replacement and preserved the document
UTI, extension and icon declarations. NSWorkspace and Finder Get Info
continued to use the legacy default on WORK, including its noisy small icon.
The rebuilt ChipSim opened a disposable document by explicit app path.
The RN.4A registration inventory was retained for RN.5. All 46 circuit and
demo checksums matched the RN.2 baseline.
