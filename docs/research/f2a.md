# f2a — wallrun clip fingerprint

**the sampled Pose Off wallrun plays the Jump family, specifically female `jump_sprint`.** a single uninterrupted clip from source time **0.1259 to 1.1950 s**, at **0.9974×**, predicts both feet to **8.41 mm RMS**. neither Ground gait nor the `Jump/fall` loops explain it. Glide flattens the foot-to-hips motion after entry, but the hips retain the `jump_sprint` waveform. this confirms the need for the proto's new Jump coverage; it does not verify a live asset swap.

## fits and what they identify

- **Off:** 63 frames, 1.0720 s first-to-last (1.0886 s summing every `dt`, including the interval before frame 1). world hips Z spans 144.3 mm and left/right ankle Z relative to hips spans 598/790 mm. `left_foot` maps to `LeftFoot`; `right_foot` maps to `RightFoot`. swapping the prediction's sides (the height-channel effect of a sagittal mirror) makes the winning female `jump_sprint` **~310 mm** RMS, not 8.41. no mirror needed, and this fit does not identify the side of the wall. c1's eight-channel fit independently of this code, but using the same capture and extracts, found ~0.127 s, 0.997×, 8.5 mm on the height channels. the foot-fit timing also predicts hips to 13.9 mm RMS after a constant world-Z shift, with 137.2 mm predicted range. hips alone do not identify the body: the male `jump_sprint` hips fit (10.69 mm) is actually closer than female (12.59), but the male feet are not (55.45 vs 8.41).
- **Off runner-ups:** on female assets and correct sides, `jump_0` 133.90 mm, `fpp_sprint_0` 149.70, `fpp_sprint_right` 149.77. allowing swaps: `jump_270` 128.87 and `jump_90` 133.17, then `jump_0`. across either body the strongest non-`jump_sprint` model is male `jump_0` (121.70 mm). with a hard cut, the best female model still uses `jump_sprint` twice: split at 0.5181 s, source starts 0.1203/0.6457 s at 1.0163/0.9877×, 7.26 mm RMS. these segments are nearly continuous in clip time (first predicts 0.6468 s at the cut). the best distinct-clip hypothesis found switches to `fpp_sprint_left` at 0.857 s (17.86 mm, worse than the single full fit). no evidence for a gait or fall transition here. male best two-part fit also repeats `jump_sprint` (46.77 mm).
- **Glide feet:** 64 frames / 1.0596 s first-to-last. relative foot ranges are 431/68 mm over all frames; the left foot goes from −0.361 to −0.768 m in the first 67.7 ms, then the ≥0.22 s window spans just 33/45 mm L/R. these are *relative* holds, not stationary world-space feet: foot world Z (hips + relative Z) still spans 142/138 mm in that late window. single-clip winners (`thrusters_loop` female raw, 64.59 mm; `fall_loop` male swapped, 53.76 mm) lose to two fitted constants (49.78 mm full run; 9.27 mm late). two-part models fit onset + hold numerically (female swapped `jump_180` → `fall_loop`, 38.66 mm; male swapped `thrusters_start` → `fall_loop`, 22.52 mm; both cut at 0.2209 s). they are not graph sequences inferred from an IK-modified signal. the slip in winning body/side and the radically different fits to feet vs hips are reasons not to classify this run by feet.
- **Glide hips:** 143.8 mm world Z range, nearly identical to Off (144.3 mm), and the full range remains after the feet settle. on female assets the best hips-only fit is `jump_sprint` (12.51 mm RMS, offset 0.1041 s, 1.0074×, predicted range 140.8 mm); next is `fpp_jog_0` (17.82 mm); a constant is 37.16 mm. this explains ~89% of centered hip variance; even freezing timing to the Off **feet** fit gives 15.3 mm RMS. male hips also favor `jump_sprint` (10.85 mm). this is strong evidence of residual clip-shaped hip motion under Glide, not an exact decomposition: capture lacks player-origin Z, so body-relative hip motion and capsule trajectory aren't separately measured.

### single-clip ankle RMS by candidate

mm, over both feet; lower of raw and swapped (`*` = swapped). `—` means a one-shot cannot span the complete capture at ≥0.8×, not that the clip is absent. exact timings, unswapped/swapped columns and hips-only RMS for each clip are in [`Off-female.txt`](Off-female.txt), [`Off-male.txt`](Off-male.txt), [`Glide-female.txt`](Glide-female.txt), [`Glide-male.txt`](Glide-male.txt).

| clip | Off F | Off M | Glide F | Glide M |
|:--|--:|--:|--:|--:|
| `jump_sprint` | 8.41 | 55.45 | 284.46* | 337.59* |
| `jump_0` | 133.90 | 121.70 | 235.90 | 279.54 |
| `jump_90` | 133.17* | 133.17* | 297.28* | 297.28* |
| `jump_180` | 244.55 | 229.09 | 265.77* | 261.16* |
| `jump_270` | 128.87* | 148.03* | 288.47* | 334.85* |
| `jump_idle` | 336.80* | 301.81 | 77.95* | 63.65* |
| `fall_jog` | — | — | — | — |
| `jump_double` | 320.67* | 288.32* | 137.61* | 158.92* |
| `fpp_sprint_0` | 149.61* | 149.17* | 230.70* | 286.70 |
| `fpp_sprint_left` | 148.42* | 149.24* | 231.26* | 286.68 |
| `fpp_sprint_right` | 149.01* | 149.07* | 230.74* | 286.76 |
| `fpp_jog_0` | 205.49* | 136.84 | 117.86* | 197.66* |
| `fpp_walk_fast_0` | 296.91 | 263.66 | 69.11* | 62.96 |
| `fpp_walk_slow_0` | 297.59 | 265.06 | 69.13* | 62.97 |
| `jump_loop_0` | 386.60* | 364.43* | 383.75* | 366.11* |
| `jump_loop_090` | 353.94 | 332.08 | 354.61 | 337.70 |
| `jump_loop_180` | 390.77 | 369.00 | 384.46 | 366.44 |
| `jump_loop_270` | 368.18 | 346.17 | 370.41 | 353.45 |
| `fall_loop` | 335.41* | 303.09 | 68.38* | 53.76* |
| `thrusters_start` | — | — | — | — |
| `thrusters_loop` | 266.05 | 245.59 | 64.59 | 96.02 |
| `thrusters_end` | 282.48 | 262.53 | 80.38 | 68.81 |

### model-space FK motion by candidate

full-clip measurements; hips Z peak-to-peak in mm, raw `LeftFoot`/`RightFoot` minus `Hips` Z bounds in m. these are skeleton model coordinates (not player world/physics Z); min..max is reported rather than just the span. durations match between bodies at this precision. `jump_loop_0..3` are named `0`, `090`, `180`, `270` in the graph/assets. male `jump_loop_0` is in exploration, female in locomotion. `jump_double`, `fall_loop`, and all three thrusters assets are extracted in exploration for both bodies.

| clip | s | F hips | F left / right | M hips | M left / right |
|:--|--:|--:|:--|--:|:--|
| `jump_sprint` | 1.300 | 143 | −.874..−.282 / −.899..−.114 | 147 | −.851..−.191 / −.850..−.023 |
| `jump_0` | 1.033 | 162 | −.860..−.512 / −.844..−.272 | 162 | −.831..−.444 / −.797..−.189 |
| `jump_90` | 1.033 | 248 | −.793..−.175 / −.714..−.342 | 248 | −.793..−.175 / −.714..−.342 |
| `jump_180` | .933 | 29 | −.870..−.417 / −.860..−.157 | 30 | −.842..−.425 / −.828..−.184 |
| `jump_270` | 1.033 | 233 | −.838..−.227 / −.853..−.290 | 233 | −.769..−.183 / −.773..−.235 |
| `jump_idle` | 3.333 | 167 | −.902..−.740 / −.888..−.728 | 252 | −.866..−.657 / −.860..−.660 |
| `fall_jog` | .700 | 166 | −.894..−.512 / −.820..−.406 | 164 | −.868..−.448 / −.802..−.330 |
| `jump_double` | .900 | 230 | −.898..−.347 / −.880..−.167 | 233 | −.836..−.282 / −.821..−.107 |
| `fpp_sprint_0` | 2.667 | 109 | −.826..−.315 / −.826..−.309 | 43 | −.803..−.204 / −.771..−.312 |
| `fpp_sprint_left` | 2.667 | 109 | −.827..−.315 / −.828..−.308 | 43 | −.801..−.204 / −.771..−.312 |
| `fpp_sprint_right` | 2.667 | 109 | −.826..−.315 / −.826..−.317 | 43 | −.802..−.204 / −.771..−.312 |
| `fpp_jog_0` | 4.433 | 151 | −.869..−.467 / −.864..−.481 | 116 | −.800..−.350 / −.807..−.285 |
| `fpp_walk_fast_0` | 2.133 | 57 | −.882..−.707 / −.880..−.705 | 53 | −.854..−.629 / −.843..−.638 |
| `fpp_walk_slow_0` | 2.267 | 57 | −.882..−.706 / −.880..−.704 | 53 | −.854..−.629 / −.844..−.637 |
| `jump_loop_0` | .467 | 3 | −.883..−.879 / −.275..−.191 | 5 | −.851..−.846 / −.294..−.217 |
| `jump_loop_090` | .467 | 21 | −.317..−.229 / −.845..−.838 | 24 | −.337..−.257 / −.812..−.806 |
| `jump_loop_180` | .467 | 22 | −.275..−.191 / −.895..−.886 | 24 | −.294..−.217 / −.865..−.856 |
| `jump_loop_270` | .467 | 22 | −.293..−.207 / −.856..−.850 | 24 | −.313..−.235 / −.823..−.817 |
| `fall_loop` | .667 | 13 | −.856..−.843 / −.829..−.818 | 13 | −.814..−.800 / −.784..−.773 |
| `thrusters_start` | .833 | 243 | −.896..−.575 / −.888..−.446 | 144 | −.861..−.542 / −.853..−.392 |
| `thrusters_loop` | 3.033 | 88 | −.784..−.683 / −.797..−.739 | 44 | −.747..−.648 / −.756..−.713 |
| `thrusters_end` | 1.533 | 350 | −.889..−.641 / −.885..−.675 | 307 | −.859..−.639 / −.859..−.638 |

## implications: Ground vs Jump vs AirThrusters

**Ground-only would miss the measured run.** `player_locomotion.sm_clips.txt:19,61–64` puts `jump_sprint` in the Jump path's `jump`, `land`, and `optional_overlap`, not Ground Sprint or inner `fall`. this fit identifies the asset family, not those phases or blends, and not the physical PSM label. `dev/asset-proto/tools/build.py:21–30` now includes `jump_sprint` and seven peer Jump clips in addition to the 27 Ground gait clips for both bodies. that covers the clip observed here, not `Jump/fall` loops or `Double`/`Charge_jump`; test a longer run, kick/exit, wrapper resolution on an already-playing clip, and true landing with wrapper cleared. there is no basis here to remove Ground coverage, only to reject **Ground-only** coverage.

**AirThrusters is a separate state-control candidate, not evidence for a stock held pose.** `player_locomotion.statemachines.txt:7,79–80,416–424` shows the any-state `AirThrusterData.state → 1` entry, Startup/Loop, `Fall` or state→0 sending either to Recovery, and `StandEnter` as the explicit outer exit (any-state interrupts still apply). `sm_clips.txt:154–156` shows the three assets. replacing all three could cover that state independently of the previous Jump/Ground clip. the stock loop is quieter at the feet than sprint/jump but much less still than `fall_loop`; stock startup and recovery can move the feet and hips substantially. test all three phases and the exit, not just loop. a held `fall_loop` frame removes the source drift offline, but the snap, upper body, wrapper timing and vanilla events are runtime questions.

| clip | F foot spans L/R mm | F knees L/R ° | M foot spans L/R mm | M knees L/R ° |
|:--|:--|:--|:--|:--|
| `thrusters_start` | 321/442 | 89.9–180.0 / 66.8–177.6 | 319/461 | 88.6–164.4 / 58.9–167.2 |
| `thrusters_loop` | 101/58 | 103.7–121.4 / 116.4–133.4 | 99/43 | 100.5–118.8 / 116.4–130.0 |
| `thrusters_end` | 248/210 | 95.9–175.5 / 103.7–161.3 | 220/221 | 95.8–165.1 / 95.7–173.7 |
| `fall_loop` | 13/11 | 139.2–144.3 / 136.5–140.3 | 14/11 | 134.2–139.1 / 129.5–132.9 |

interior angle at `*Leg`, between vectors to `*UpLeg` and `*Foot` (straight = 180°). stock `thrusters_loop` has ~3.5× male / ~6.9× female the hips range of `fall_loop` and ~17–18° left knee swing vs ~5°. the 44 mm loop / 142 mm startup example in f1 is approximately **male**, not female. neither body's stock loop meets f1's tighter ≤30 mm hip and ≤80 mm each relative-foot criteria over a full loop; use the script-only stock-loop test as an entry/retention signal, not a final pose gate.

## reproduction and limits

```sh
python3 -I /tmp/cf-research/f2a/fingerprint.py \
  /tmp/cyberfall-fork-XVM7aF/repo/docs/data/prof-Off.csv female --two --stats
```

swap `Off` for `Glide`, or `female` for `male`. `--two` enables the cut search; `--stats` adds full-clip bounds and knees. use `--root`/`--tools` if the extraction/checkout moves. stdlib only; bytecode writes disabled before loading repo `animbuf.py` and `fk.py`. `bonetable.py` reports local channels; these tables instead use FK with the same buffer decoder, sampled at ≥120 Hz and interpolated. absolute feet comparison fits no per-foot offset, amplitude scaling or foot axes. hips-only fits remove only a constant Z offset. time is `sum(dt)` after the first row, so offsets are source time at the first sample of each segment. loop candidates can wrap, one-shots cannot; neither clip graph blends, actual cycle slicing/markers, frozen tails, IK nor additive layers are modeled. grid rate 0.8–1.2 at 0.04 steps and phase spacing ≤16 ms, then local refinements; `--two` searches a sample-aligned cut with ≥0.20 s per segment, same side mapping, independent phase/rate, refining top coarse hypotheses. these are numeric search estimates, not formal global optima. a high best RMS or a weak gap, especially with IK on, is not an identification.

checked staging `26-cyberfall/telemetry-2026-12-02`, `-03`, `-03b`, `-04`; no higher-resolution ankle/hip time series found. matching `LeftFoot`/`RightFoot`/`Hips` strings are `pose_caps` booleans, not transforms. CFEV gives event/velocity samples, not the frame-aligned capsule Z this analysis needs. sources: f1 prep item 2; c1 `REPORT.md` and fit code; repo `dev/harness/prof-run.lua`, `docs/data/prof-{Off,Glide}.csv`, `fk.py`, `bonetable.py`, `build.py`; extraction `json/base`, derived `anims/*gait.tsv` and `graph/player_locomotion.sm_clips.txt` / `.statemachines.txt`. offline only; no game, SSH, repo edits or staging.
