//! RED4ext plugin: the wall controller as global natives for the scripts.
//! Logic lives in `cyberfall-bridge`.

use std::fs::{self, File, OpenOptions};
use std::io::Write;
use std::sync::{Mutex, MutexGuard, OnceLock};
use std::time::{SystemTime, UNIX_EPOCH};

use cyberfall_bridge::Bridge;
use red4ext_rs::{
    Exportable, GlobalExport, Plugin, SemVer, U16CStr, export_plugin_symbols, exports, global,
    wcstr,
};

pub struct Cyberfall;

impl Plugin for Cyberfall {
    const AUTHOR: &'static U16CStr = wcstr!("Cyberfall");
    const NAME: &'static U16CStr = wcstr!("Cyberfall");
    const VERSION: SemVer = SemVer::new(2, 0, 0);

    fn exports() -> impl Exportable {
        exports![
            GlobalExport(global!(c"CyberfallWallVersion", version)),
            GlobalExport(global!(c"CyberfallWallSetSettings", set_settings)),
            GlobalExport(global!(c"CyberfallWallEnabled", enabled)),
            GlobalExport(global!(c"CyberfallWallNeedsPerk", needs_perk)),
            GlobalExport(global!(c"CyberfallWallSetVelocity", set_velocity)),
            GlobalExport(global!(c"CyberfallWallSetReading", set_reading)),
            GlobalExport(global!(c"CyberfallWallSetInput", set_input)),
            GlobalExport(global!(c"CyberfallWallStep", step)),
            GlobalExport(global!(c"CyberfallWallIsRunning", running)),
            GlobalExport(global!(c"CyberfallWallStarted", started)),
            GlobalExport(global!(c"CyberfallWallEnded", ended)),
            GlobalExport(global!(c"CyberfallWallRefreshAirMoves", refresh_air_moves)),
            GlobalExport(global!(c"CyberfallWallKickWindow", kick_window)),
            GlobalExport(global!(c"CyberfallWallVelocityX", velocity_x)),
            GlobalExport(global!(c"CyberfallWallVelocityY", velocity_y)),
            GlobalExport(global!(c"CyberfallWallVelocityZ", velocity_z)),
            GlobalExport(global!(c"CyberfallWallRoll", roll)),
            GlobalExport(global!(c"CyberfallWallAdvanceAir", advance_air)),
            GlobalExport(global!(c"CyberfallWallTouchedGround", touched_ground)),
            GlobalExport(global!(c"CyberfallWallReset", reset)),
            GlobalExport(global!(c"CyberfallWallAirDash", air_dash)),
            GlobalExport(global!(c"CyberfallWallSetAhead", set_ahead)),
            GlobalExport(global!(c"CyberfallWallMaxNormalZ", max_normal_z)),
            GlobalExport(global!(c"CyberfallWallBumpLookahead", bump_lookahead)),
            GlobalExport(global!(c"CyberfallWallBumpMaxClearance", bump_max_clearance)),
            GlobalExport(global!(c"CyberfallWallCameraRoll", camera_roll)),
            GlobalExport(global!(c"CyberfallWallGroundClearance", ground_clearance)),
            GlobalExport(global!(c"CyberfallWallStickDistance", stick_distance)),
            GlobalExport(global!(c"CyberfallWallSetCharge", set_charge)),
            GlobalExport(global!(c"CyberfallWallCharging", charging)),
            GlobalExport(global!(c"CyberfallWallChargeTier", charge_tier)),
            GlobalExport(global!(c"CyberfallWallSetContext", set_context)),
            GlobalExport(global!(c"CyberfallWallNoteAirMove", note_air_move)),
            GlobalExport(global!(c"CyberfallWallSetAirLimit", set_air_limit)),
            GlobalExport(global!(c"CyberfallWallAirAdjusted", air_adjusted)),
            GlobalExport(global!(c"CyberfallSlideSetSettings", slide_set_settings)),
            GlobalExport(global!(c"CyberfallSlideEnabled", slide_enabled)),
            GlobalExport(global!(c"CyberfallSlideNoteAir", slide_note_air)),
            GlobalExport(global!(c"CyberfallSlideWantsLanding", slide_wants_landing)),
            GlobalExport(global!(c"CyberfallSlideBegin", slide_begin)),
            GlobalExport(global!(c"CyberfallSlideSetInput", slide_set_input)),
            GlobalExport(global!(c"CyberfallSlideStep", slide_step)),
            GlobalExport(global!(c"CyberfallSlideVelocityX", slide_velocity_x)),
            GlobalExport(global!(c"CyberfallSlideVelocityY", slide_velocity_y)),
            GlobalExport(global!(c"CyberfallSlideVelocityZ", slide_velocity_z)),
            GlobalExport(global!(c"CyberfallSlideActive", slide_active)),
            GlobalExport(global!(c"CyberfallSlideEnd", slide_end)),
            GlobalExport(global!(c"CyberfallSlideLanded", slide_landed)),
            GlobalExport(global!(c"CyberfallSlideSetSprintSpeed", slide_set_sprint_speed))
        ]
    }
}

export_plugin_symbols!(Cyberfall);

fn bridge() -> MutexGuard<'static, Bridge> {
    static BRIDGE: OnceLock<Mutex<Bridge>> = OnceLock::new();
    BRIDGE
        .get_or_init(|| Mutex::new(Bridge::new()))
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
}

/// Event log: red4ext/logs/cyberfall-events-<unix seconds>.jsonl, one line per event.
/// Best effort: a failure to write never reaches the game.
fn write_events(lines: Vec<String>) {
    if lines.is_empty() {
        return;
    }
    static LOG: OnceLock<Mutex<Option<File>>> = OnceLock::new();
    let slot = LOG.get_or_init(|| {
        let opened = (|| {
            let exe = std::env::current_exe().ok()?;
            let dir = exe.parent()?.parent()?.parent()?.join("red4ext").join("logs");
            fs::create_dir_all(&dir).ok()?;
            let stamp = SystemTime::now().duration_since(UNIX_EPOCH).ok()?.as_secs();
            OpenOptions::new().create(true).append(true).open(dir.join(format!("cyberfall-events-{stamp}.jsonl"))).ok()
        })();
        Mutex::new(opened)
    });
    let mut guard = slot.lock().unwrap_or_else(|p| p.into_inner());
    if let Some(file) = guard.as_mut() {
        let stamp = SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_millis()).unwrap_or(0);
        for line in lines {
            let _ = writeln!(file, "{{\"ts\":{stamp},{line}}}");
        }
        let _ = file.flush();
    }
}

/// Run `f` on the bridge, then write whatever events it produced.
fn with_bridge<R>(f: impl FnOnce(&mut Bridge) -> R) -> R {
    let (out, lines) = {
        let mut b = bridge();
        let out = f(&mut b);
        (out, b.drain_events())
    };
    write_events(lines);
    out
}

fn version() -> String {
    env!("CARGO_PKG_VERSION").to_string()
}

fn set_settings(enabled: bool, needs_perk: bool, length: f32, speed: f32, kick: f32, tilt: f32) {
    with_bridge(|b| b.set_settings(enabled, needs_perk, length, speed, kick, tilt));
}

fn enabled() -> bool {
    bridge().enabled()
}

fn needs_perk() -> bool {
    bridge().needs_perk()
}

fn set_velocity(x: f32, y: f32, z: f32) {
    bridge().set_velocity(x, y, z);
}

fn set_reading(has_wall: bool, nx: f32, ny: f32, nz: f32, distance: f32, heights: i32) {
    bridge().set_reading(has_wall, nx, ny, nz, distance, heights);
}

fn set_input(forward: f32, right: f32, facing_x: f32, facing_y: f32, jump: bool, crouch: bool) {
    bridge().set_input(forward, right, facing_x, facing_y, jump, crouch);
}

fn step(ground_clear: bool, dt: f32) -> bool {
    with_bridge(|b| b.step(ground_clear, dt))
}

fn running() -> bool {
    bridge().running()
}

fn started() -> bool {
    bridge().started()
}

fn ended() -> i32 {
    bridge().ended()
}

fn refresh_air_moves() -> bool {
    bridge().refresh_air_moves()
}

fn kick_window() -> bool {
    bridge().kick_window_open()
}

fn velocity_x() -> f32 {
    bridge().velocity().x
}

fn velocity_y() -> f32 {
    bridge().velocity().y
}

fn velocity_z() -> f32 {
    bridge().velocity().z
}

fn roll() -> f32 {
    bridge().roll()
}

fn advance_air(dt: f32) {
    bridge().advance_air(dt);
}

fn touched_ground() {
    with_bridge(|b| b.touched_ground());
}

fn reset() {
    with_bridge(|b| b.reset());
}

fn air_dash() {
    with_bridge(|b| b.air_dash());
}

fn set_context(max_speed: f32, jumps_used: i32, air_dodges_used: i32) {
    bridge().set_context(max_speed, jumps_used, air_dodges_used);
}

fn set_air_limit(enabled: bool) {
    with_bridge(|b| b.set_air_limit(enabled));
}

fn air_adjusted() -> bool {
    bridge().air_adjusted()
}

fn note_air_move(kind: i32) {
    with_bridge(|b| b.note_air_move(kind));
}

fn set_ahead(blocked: bool, distance: f32, clearance: f32) {
    bridge().set_ahead(blocked, distance, clearance);
}

fn max_normal_z() -> f32 {
    bridge().wall_max_normal_z()
}

fn bump_lookahead() -> f32 {
    bridge().bump_lookahead()
}

fn bump_max_clearance() -> f32 {
    bridge().bump_max_clearance()
}

fn camera_roll(dt: f32) -> f32 {
    bridge().camera_roll(dt)
}

fn ground_clearance() -> f32 {
    bridge().ground_clearance()
}

fn stick_distance() -> f32 {
    bridge().stick_distance()
}

fn set_charge(has_charge_jump: bool, jump_held: bool) {
    bridge().set_charge(has_charge_jump, jump_held);
}

fn charging() -> bool {
    bridge().charging()
}

fn charge_tier() -> i32 {
    bridge().charge_tier()
}

fn slide_set_settings(enabled: bool, speed: f32) {
    bridge().slide_mut().set_settings(enabled, speed);
}

fn slide_enabled() -> bool {
    bridge().slide().enabled()
}

fn slide_note_air(vx: f32, vy: f32, crouch_pressed: bool, crouch_held: bool, toggle_tap: bool, dt: f32) {
    bridge().slide_mut().note_air(vx, vy, crouch_pressed, crouch_held, toggle_tap, dt);
}

fn slide_wants_landing() -> bool {
    bridge().slide().wants_landing_slide()
}

fn slide_begin(vx: f32, vy: f32, now: f32, from_landing: bool) {
    bridge().slide_mut().begin(vx, vy, now, from_landing);
}

fn slide_set_input(forward: f32, right: f32, facing_x: f32, facing_y: f32, crouch_held: bool) {
    bridge().slide_mut().set_input(forward, right, facing_x, facing_y, crouch_held);
}

fn slide_step(vx: f32, vy: f32, vz: f32, nx: f32, ny: f32, nz: f32, dt: f32) -> bool {
    bridge().slide_mut().step(vx, vy, vz, nx, ny, nz, dt)
}

fn slide_velocity_x() -> f32 {
    bridge().slide().velocity().x
}

fn slide_velocity_y() -> f32 {
    bridge().slide().velocity().y
}

fn slide_velocity_z() -> f32 {
    bridge().slide().velocity().z
}

fn slide_active() -> bool {
    bridge().slide().active()
}

fn slide_end() {
    bridge().slide_mut().end();
}

fn slide_landed() {
    bridge().slide_mut().landed();
}

fn slide_set_sprint_speed(speed: f32) {
    bridge().slide_mut().set_sprint_speed(speed);
}
