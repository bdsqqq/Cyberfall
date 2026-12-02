//! The host-independent wall controller: the rules the game calls every frame.

mod common;

use common::*;
use glam::Vec3;
use pilot_core::wall::{touched_ground, wall_step, WallEnd, WallEvent, WallInput, WallReading, WallState};
use pilot_core::Tuning;

const UNIT: f32 = 0.0254;

/// A wall whose face looks along +Y, touching V.
fn wall_y() -> Option<WallReading> {
    Some(WallReading { normal: Vec3::Y, distance: 0.0 })
}

fn running(along: f32) -> (WallState, Vec3) {
    let state = WallState { running: true, normal: Vec3::Y, ..WallState::default() };
    (state, Vec3::new(along, 0.0, 0.0))
}

fn along_wall(v: Vec3) -> f32 {
    Vec3::new(v.x, 0.0, 0.0).length()
}

fn idle() -> WallInput {
    WallInput::default()
}

/// Stick pushed along +X, the direction these tests run in.
fn onward() -> WallInput {
    WallInput { move_forward: 1.0, ..WallInput::default() }
}

fn step(state: &WallState, v: Vec3, reading: Option<WallReading>, input: &WallInput, t: &Tuning) -> pilot_core::wall::WallStep {
    wall_step(state, v, reading, true, input, t, DT)
}

#[test]
fn contact_keeps_only_the_speed_along_the_wall() {
    let t = tuning();
    let angle = 61.5f32.to_radians();
    let speed = 260.0 * UNIT;
    let into_wall = Vec3::new(speed * angle.cos(), -speed * angle.sin(), 0.0);
    let out = step(&WallState::default(), into_wall, wall_y(), &idle(), &t);
    assert!(out.state.running);
    assert_eq!(out.events, vec![WallEvent::Started]);
    assert!((along_wall(out.velocity) - speed * angle.cos()).abs() < 1e-3, "kept {}", along_wall(out.velocity));
    assert!(out.velocity.y.abs() < 1e-5, "nothing left going into the wall");
}

#[test]
fn wall_friction_bleeds_off_speed_above_the_wall_cap() {
    let t = tuning();
    let (state, v) = running(t.wallrun_speed + 2.0);
    let out = step(&state, v, wall_y(), &onward(), &t);
    assert!(out.state.running);
    let expected = t.wallrun_speed + 2.0 * (-t.wallrun_friction * DT).exp();
    assert!((along_wall(out.velocity) - expected).abs() < 1e-4, "got {}", along_wall(out.velocity));
}

#[test]
fn excess_speed_halves_in_under_a_fifth_of_a_second() {
    let t = tuning();
    let (mut state, mut v) = running(t.wallrun_speed + 3.0);
    for _ in 0..12 {
        let out = step(&state, v, wall_y(), &onward(), &t);
        state = out.state;
        v = out.velocity;
    }
    assert!(along_wall(v) - t.wallrun_speed < 1.5, "excess is still {}", along_wall(v) - t.wallrun_speed);
}

#[test]
fn a_wall_that_bends_far_away_lets_go() {
    let t = tuning();
    let (state, v) = running(8.0);
    let bent = Some(WallReading { normal: Vec3::new(0.0, 0.5, 0.0).normalize() + Vec3::new(0.8, 0.0, 0.0), distance: 0.0 });
    let out = step(&state, v, bent, &idle(), &t);
    assert_eq!(out.ended, Some(WallEnd::Lost));
    let gentle = Some(WallReading { normal: Vec3::new(0.1, 1.0, 0.0).normalize(), distance: 0.0 });
    assert!(step(&state, v, gentle, &idle(), &t).state.running, "a gentle curve is followed");
}

#[test]
fn the_same_wall_stays_blocked_until_landing() {
    let t = tuning();
    let (mut state, v) = running(8.0);
    state.last_normal = Vec3::Y;
    state.running = false;
    state.time_since_wall = 30.0;
    state.grounded_since_wall = false;
    let out = step(&state, v, wall_y(), &idle(), &t);
    assert!(!out.state.running, "no timer frees the wall");
    let landed = touched_ground(&state);
    assert!(step(&landed, v, wall_y(), &idle(), &t).state.running);
}

#[test]
fn a_kick_keeps_the_along_wall_speed_and_adds_the_push() {
    let t = tuning();
    let (state, v) = running(8.0);
    let jump = WallInput { jump_pressed: true, ..idle() };
    let out = step(&state, v, wall_y(), &jump, &t);
    assert!(!out.state.running);
    assert_eq!(out.ended, Some(WallEnd::Kicked));
    assert!(out.events.contains(&WallEvent::Kicked));
    assert!(along_wall(out.velocity) >= 8.0 - 1e-4, "along-wall {}", along_wall(out.velocity));
    assert!((out.velocity.y - t.wall_kick_out_speed).abs() < 1e-4, "outward {}", out.velocity.y);
}

#[test]
fn a_new_run_refreshes_air_moves_and_the_same_wall_does_not() {
    let t = tuning();
    let fast = Vec3::new(8.0, -1.0, 0.0);
    let started = step(&WallState::default(), fast, wall_y(), &idle(), &t);
    assert!(started.state.running && started.refresh_air_moves);

    let left = step(&started.state, Vec3::new(8.0, 0.0, 0.0), None, &idle(), &t);
    assert!(!left.state.running);
    assert_eq!(left.state.time_since_wall, 0.0);

    let again = step(&left.state, fast, wall_y(), &idle(), &t);
    assert!(!again.state.running, "the same wall cannot be grabbed straight away");
    assert!(!again.refresh_air_moves);

    let landed = touched_ground(&left.state);
    let after_landing = step(&landed, fast, wall_y(), &idle(), &t);
    assert!(after_landing.state.running && after_landing.refresh_air_moves);
}

#[test]
fn losing_the_wall_ends_the_run_with_speed_kept() {
    let t = tuning();
    let (state, v) = running(9.0);
    let out = step(&state, v, None, &idle(), &t);
    assert!(!out.state.running);
    assert_eq!(out.events, vec![WallEvent::Ended]);
    assert_eq!(out.ended, Some(WallEnd::Lost));
    assert!((along_wall(out.velocity) - 9.0).abs() < 1e-4);
}

#[test]
fn a_hitch_is_several_small_steps() {
    let t = tuning();
    let (state, v) = running(7.0);
    let one = wall_step(&state, v, wall_y(), true, &idle(), &t, 0.1);
    let mut s = state;
    let mut velocity = v;
    for _ in 0..5 {
        let out = wall_step(&s, velocity, wall_y(), true, &idle(), &t, 0.02);
        s = out.state;
        velocity = out.velocity;
    }
    assert!((one.velocity - velocity).length() < 0.02, "one {:?} five {:?}", one.velocity, velocity);
    assert!((one.state.elapsed - 0.1).abs() < 1e-5);
    assert!(along_wall(one.velocity) <= t.wallrun_speed.max(7.0) + 1e-4, "no spike");
}

#[test]
fn no_reading_and_not_running_does_nothing() {
    let t = tuning();
    let v = Vec3::new(3.0, 2.0, -1.0);
    let out = step(&WallState::default(), v, None, &idle(), &t);
    assert_eq!(out.velocity, v);
    assert!(out.events.is_empty());
    assert!(!out.state.running);
    assert!(!out.refresh_air_moves);
}

#[test]
fn a_run_does_not_start_close_to_the_ground() {
    let t = tuning();
    let out = wall_step(&WallState::default(), Vec3::new(8.0, -1.0, 0.0), wall_y(), false, &idle(), &t, DT);
    assert!(!out.state.running);
    assert!(out.events.is_empty());
}

#[test]
fn entry_lifts_vertical_speed_by_the_boost_but_not_past_it() {
    let t = tuning();
    let touch = |vz: f32| step(&WallState::default(), Vec3::new(8.0, -1.0, vz), wall_y(), &idle(), &t).velocity.z;
    assert!((touch(1.0) - t.wallrun_entry_up_speed).abs() < 1e-4, "rising V is capped at the boost");
    assert!((touch(-7.0) - (-7.0 + t.wallrun_entry_up_speed)).abs() < 1e-4, "falling V gets the boost added");
}

#[test]
fn along_wall_speed_closes_on_the_ceiling_exponentially() {
    let t = tuning();
    let (state, v) = running(5.0);
    let out = step(&state, v, wall_y(), &onward(), &t);
    let expected = t.wallrun_speed - (t.wallrun_speed - 5.0) * (-t.wallrun_accel_rate * DT).exp();
    assert!((along_wall(out.velocity) - expected).abs() < 1e-4, "got {} expected {expected}", along_wall(out.velocity));
}

#[test]
fn vertical_speed_is_damped_and_sinks_more_the_longer_the_run() {
    let t = tuning();
    let mut early = running(8.0).0;
    early.elapsed = 0.0;
    let mut late = early;
    late.elapsed = 1.0;
    let rising = Vec3::new(8.0, 0.0, 3.0);
    let holding = WallInput { move_forward: 1.0, ..WallInput::default() };
    let e = step(&early, rising, wall_y(), &holding, &t).velocity.z;
    let l = step(&late, rising, wall_y(), &holding, &t).velocity.z;
    // Vertical speed is pulled toward a target that starts at a small lift and
    // falls the longer the run lasts.
    let toward = |target: f32| 3.0 + t.wallrun_vertical_damping * (target - 3.0) * DT;
    let expected_early = toward(t.wallrun_lift);
    let expected_late = toward(t.wallrun_lift - t.wallrun_sink_ramp * 1.0);
    assert!((e - expected_early).abs() < 1e-4, "early {e} expected {expected_early}");
    assert!((l - expected_late).abs() < 1e-4, "late {l} expected {expected_late}");
}

#[test]
fn gravity_arrives_after_the_slip_time() {
    let t = tuning();
    let (mut state, _) = running(8.0);
    let v = Vec3::new(8.0, 0.0, 3.0);
    state.elapsed = t.wallrun_slip_start - 0.5;
    let before = step(&state, v, wall_y(), &onward(), &t).velocity.z;
    state.elapsed = t.wallrun_slip_start + 0.2;
    assert!(state.elapsed < t.wallrun_time_limit, "the slip window must fit inside the run");
    let after = step(&state, v, wall_y(), &onward(), &t).velocity.z;
    assert!(after < before, "past the slip time V sinks faster: {after} vs {before}");
}

#[test]
fn a_neutral_stick_or_pushing_into_the_wall_drains_the_run_until_it_stalls() {
    let t = tuning();
    let into = WallInput { move_right: 1.0, yaw: 0.0, ..WallInput::default() };
    // yaw 0 faces +X with right at -Y; the wall's face looks +Y, so right is into the wall.
    for input in [idle(), into] {
        let (mut state, mut v) = running(t.wallrun_speed);
        for _ in 0..20 {
            let out = step(&state, v, wall_y(), &input, &t);
            assert!(out.state.running, "still above the stall speed");
            state = out.state;
            v = out.velocity;
        }
        let expected = t.wallrun_speed * (-t.wallrun_friction * 20.0 * DT).exp();
        assert!((along_wall(v) - expected).abs() < 1e-3, "got {} expected {expected}", along_wall(v));
        let ended = (0..60).find_map(|_| {
            let out = step(&state, v, wall_y(), &input, &t);
            state = out.state;
            v = out.velocity;
            out.ended
        });
        assert_eq!(ended, Some(WallEnd::Detached), "a drained run falls off");
    }
}

#[test]
fn pushing_back_brakes_harder_than_a_neutral_stick() {
    let t = tuning();
    let (state, v) = running(8.0);
    let back = WallInput { move_forward: -1.0, ..WallInput::default() };
    let neutral = step(&state, v, wall_y(), &idle(), &t);
    let braked = step(&state, v, wall_y(), &back, &t);
    assert!(along_wall(braked.velocity) < along_wall(neutral.velocity));
}

#[test]
fn pushing_away_from_the_wall_lets_go() {
    let t = tuning();
    let (state, v) = running(8.0);
    let away = WallInput { move_right: -1.0, ..WallInput::default() };
    assert_eq!(step(&state, v, wall_y(), &away, &t).ended, Some(WallEnd::Detached));
}

#[test]
fn the_input_sectors_are_four_quarters() {
    use pilot_core::wall::{wish_along, WishAlong};
    let (n, v) = (Vec3::Y, Vec3::new(8.0, 0.0, 0.0));
    let at = |deg: f32| Vec3::new(deg.to_radians().cos(), deg.to_radians().sin(), 0.0);
    assert_eq!(wish_along(at(0.0), v, n), WishAlong::Forward);
    assert_eq!(wish_along(at(40.0), v, n), WishAlong::Forward);
    assert_eq!(wish_along(at(50.0), v, n), WishAlong::Away);
    assert_eq!(wish_along(at(-50.0), v, n), WishAlong::Stop);
    assert_eq!(wish_along(at(180.0), v, n), WishAlong::Backward);
    assert_eq!(wish_along(Vec3::ZERO, v, n), WishAlong::Stop);
}

#[test]
fn running_out_of_time_pushes_v_away_from_the_wall() {
    let t = tuning();
    let (mut state, v) = running(8.0);
    state.elapsed = t.wallrun_time_limit;
    let out = step(&state, v, wall_y(), &idle(), &t);
    assert_eq!(out.ended, Some(WallEnd::TimedOut));
    assert!((out.velocity.y - t.wall_fall_off_push).abs() < 1e-4, "outward {}", out.velocity.y);
    assert!((along_wall(out.velocity) - 8.0).abs() < 1e-4);
}

#[test]
fn a_kick_follows_the_move_input_not_the_look() {
    let t = tuning();
    let (state, v) = running(8.0);
    // Looking 30 degrees into the wall changes nothing with a neutral stick.
    let neutral = WallInput { jump_pressed: true, yaw: -30f32.to_radians(), ..idle() };
    let out = step(&state, v, wall_y(), &neutral, &t);
    assert!((out.velocity.x - 8.0).abs() < 1e-4, "no input, no forward boost: {}", out.velocity.x);
    assert!((out.velocity.y - t.wall_kick_out_speed).abs() < 1e-4, "a plain push off: {}", out.velocity.y);
    assert!((out.velocity.z - t.wall_kick_up_speed).abs() < 1e-4);
    // Input along the wall adds the forward boost.
    let along = WallInput { jump_pressed: true, ..onward() };
    let out = step(&state, v, wall_y(), &along, &t);
    assert!((out.velocity.x - (8.0 + t.wall_kick_look_speed)).abs() < 1e-4, "along {}", out.velocity.x);
    assert!((out.velocity.y - t.wall_kick_out_speed).abs() < 1e-4);
}

#[test]
fn pressing_into_the_wall_weakens_the_kick_by_the_square_of_the_press() {
    let t = tuning();
    let (state, v) = running(8.0);
    // Right is into the wall here.
    let straight = WallInput { jump_pressed: true, move_right: 1.0, ..WallInput::default() };
    let out = step(&state, v, wall_y(), &straight, &t);
    assert!((out.velocity.y - (t.wall_kick_out_speed - t.wall_kick_in_speed)).abs() < 1e-4, "got {}", out.velocity.y);
    // Half the press is a quarter of the penalty: the dot is cos 60 = 0.5 at a 60 degree stick angle.
    let a = 60f32.to_radians();
    let angled = WallInput { jump_pressed: true, move_forward: a.sin(), move_right: a.cos(), ..WallInput::default() };
    let out = step(&state, v, wall_y(), &angled, &t);
    let expected = t.wall_kick_out_speed - 0.25 * t.wall_kick_in_speed;
    assert!((out.velocity.y - expected).abs() < 1e-3, "got {} expected {expected}", out.velocity.y);
}

#[test]
fn a_run_only_starts_on_a_wall_within_grab_distance() {
    let t = tuning();
    let near = Some(WallReading { normal: Vec3::Y, distance: t.wallrun_grab_distance * 0.5 });
    let between = Some(WallReading { normal: Vec3::Y, distance: (t.wallrun_grab_distance + t.wallrun_stick_distance) * 0.5 });
    let fast = Vec3::new(8.0, 0.0, 0.0);
    assert!(step(&WallState::default(), fast, near, &idle(), &t).state.running);
    assert!(!step(&WallState::default(), fast, between, &idle(), &t).state.running, "too far to grab");
    let (state, v) = running(8.0);
    assert!(step(&state, v, between, &idle(), &t).state.running, "but close enough to stay on");
}

#[test]
fn no_run_starts_moving_away_from_the_wall() {
    let t = tuning();
    // Walking off a roof past the facade below.
    let away = Vec3::new(4.0, 3.0, -2.0);
    assert!(!step(&WallState::default(), away, wall_y(), &idle(), &t).state.running);
}

#[test]
fn a_slight_drift_away_still_starts() {
    let t = tuning();
    let drift = Vec3::new(8.0, t.wallrun_max_away_speed * 0.5, 0.0);
    assert!(step(&WallState::default(), drift, wall_y(), &idle(), &t).state.running);
}

#[test]
fn no_run_starts_while_steering_away_from_the_wall() {
    let t = tuning();
    // Facing along the wall, holding toward open air.
    let steer_away = WallInput { move_right: -1.0, ..WallInput::default() };
    let along = Vec3::new(8.0, 0.0, 0.0);
    assert!(!step(&WallState::default(), along, wall_y(), &steer_away, &t).state.running);
}
