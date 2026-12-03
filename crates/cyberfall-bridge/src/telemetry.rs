//! Event log: one JSON line per significant operation (settings change, wallrun start and
//! end, kick, air move, whole flight). No I/O here: the plugin drains `Bridge::drain_events`
//! and writes `red4ext/logs/cyberfall-events-<session>.jsonl`.
//!
//! Speeds are horizontal m/s unless the name says otherwise, distances metres, times seconds.
//! Every line carries what it needs to be read alone: flight id, air time, current speed,
//! the host's stats (`ctx`) and the player's Mod Settings (`cfg`).

use glam::Vec3;
use pilot_core::wall::{wish_along, WishAlong};
use pilot_core::Tuning;

pub const AIR_DASH: i32 = 1;
pub const DOUBLE_JUMP: i32 = 2;

/// A flight shorter than this with no wall or air move in it isn't worth a line. Plain hops
/// above it are kept: they are the baseline the wall flights are read against.
const NOTABLE_AIR_TIME: f32 = 0.3;
/// Frames to wait after an air move before reading the speed it produced.
const AIR_MOVE_SETTLE_FRAMES: u8 = 4;
/// Speed trace kept per flight, for the flight_end line: [air_t, h, vz] every TRACE_STEP seconds.
const TRACE_STEP: f32 = 0.25;
const TRACE_MAX: usize = 48;

fn n(x: f32) -> String {
    if x.is_finite() { format!("{x:.3}") } else { "null".to_string() }
}

fn flat(v: Vec3) -> f32 {
    (v.x * v.x + v.y * v.y).sqrt()
}

fn sector(s: WishAlong) -> &'static str {
    match s {
        WishAlong::Forward => "forward",
        WishAlong::Stop => "neutral_or_into_wall",
        WishAlong::Backward => "backward",
        WishAlong::Away => "away",
    }
}

#[derive(Clone, Copy, Default)]
struct Flight {
    t: f32,
    h0: f32,
    peak_h: f32,
    dist_h: f32,
    z: f32,
    z_max: f32,
    wall_t: f32,
    // Host air control along the stick, summed over the flight (before the limit), and what the
    // limit took back out, in m/s. Seconds with a stick direction held.
    air_gain: f32,
    air_limited: f32,
    wish_t: f32,
    runs: u32,
    kicks: u32,
    dashes: u32,
    double_jumps: u32,
}

#[derive(Clone, Copy)]
struct PendingMove {
    kind: i32,
    h_before: f32,
    vz_before: f32,
    frames: u8,
}

pub struct Telemetry {
    pending: Vec<String>,
    seq: u64,
    flight_id: u32,
    airborne: bool,
    f: Flight,
    last_v: Vec3,
    run_peak: f32,
    pending_move: Option<PendingMove>,
    trace: Vec<[f32; 3]>,
    next_trace: f32,
    ctx_max_speed: f32,
    ctx_jumps: i32,
    ctx_dodges: i32,
    cfg_speed: f32,
    cfg_length: f32,
    cfg_kick: f32,
    cfg_air_limit: bool,
}

impl Telemetry {
    pub fn new() -> Telemetry {
        Telemetry {
            pending: Vec::new(),
            seq: 0,
            flight_id: 0,
            airborne: false,
            f: Flight::default(),
            last_v: Vec3::ZERO,
            run_peak: 0.0,
            pending_move: None,
            trace: Vec::new(),
            next_trace: 0.0,
            ctx_max_speed: f32::NAN,
            ctx_jumps: -1,
            ctx_dodges: -1,
            cfg_speed: 1.0,
            cfg_length: 1.0,
            cfg_kick: 1.0,
            cfg_air_limit: true,
        }
    }

    pub fn drain(&mut self) -> Vec<String> {
        std::mem::take(&mut self.pending)
    }

    /// The host's own numbers, set each air frame: the player's MaxSpeed stat, and how many
    /// jumps and air dashes the game thinks are spent (-1 when unknown).
    pub fn set_context(&mut self, max_speed: f32, jumps_used: i32, air_dodges_used: i32) {
        self.ctx_max_speed = max_speed;
        self.ctx_jumps = jumps_used;
        self.ctx_dodges = air_dodges_used;
    }

    fn push(&mut self, ev: &str, v: Vec3, fields: Vec<String>) {
        self.seq += 1;
        let mut line = format!(
            "\"ev\":\"{ev}\",\"seq\":{},\"flight\":{},\"air_t\":{},\"h\":{},\"vz\":{}",
            self.seq,
            self.flight_id,
            n(self.f.t),
            n(flat(v)),
            n(v.z)
        );
        for field in fields {
            line.push(',');
            line.push_str(&field);
        }
        line.push_str(&format!(
            ",\"ctx\":{{\"max_speed\":{},\"jumps_used\":{},\"air_dodges_used\":{}}},\"cfg\":{{\"wall_speed\":{},\"wall_length\":{},\"kick\":{},\"air_limit\":{}}}",
            n(self.ctx_max_speed),
            self.ctx_jumps,
            self.ctx_dodges,
            n(self.cfg_speed),
            n(self.cfg_length),
            n(self.cfg_kick),
            self.cfg_air_limit
        ));
        self.pending.push(line);
    }

    pub fn air_limit(&mut self, enabled: bool) {
        self.cfg_air_limit = enabled;
    }

    pub fn settings(&mut self, enabled: bool, needs_perk: bool, length: f32, speed: f32, kick: f32, tilt: f32, t: &Tuning) {
        self.cfg_speed = speed;
        self.cfg_length = length;
        self.cfg_kick = kick;
        let fields = vec![
            format!("\"enabled\":{enabled}"),
            format!("\"needs_perk\":{needs_perk}"),
            format!("\"tilt\":{}", n(tilt)),
            format!(
                "\"tuning\":{{\"wallrun_speed\":{},\"time_limit\":{},\"friction\":{},\"kick_out\":{},\"kick_up\":{},\"kick_along\":{},\"kick_in\":{},\"entry_keep\":{},\"glue\":{},\"sprint\":{}}}",
                n(t.wallrun_speed),
                n(t.wallrun_time_limit),
                n(t.wallrun_friction),
                n(t.wall_kick_out_speed),
                n(t.wall_kick_up_speed),
                n(t.wall_kick_look_speed),
                n(t.wall_kick_in_speed),
                n(t.host_entry_keep),
                n(t.host_wall_glue_speed),
                n(t.sprint_speed)
            ),
        ];
        self.push("settings", self.last_v, fields);
    }

    /// Every air frame, with the game's velocity before this frame's wall step.
    /// `wall`: the normal of the wall V is running on, if any.
    pub fn sample(&mut self, v: Vec3, dt: f32, wall: Option<Vec3>, wish: Vec3, host_gain: f32, limited: f32) {
        let h = flat(v);
        if !self.airborne {
            self.airborne = true;
            self.flight_id += 1;
            self.f = Flight { h0: h, peak_h: h, ..Flight::default() };
            self.run_peak = 0.0;
            self.trace.clear();
            self.next_trace = 0.0;
        }
        self.f.t += dt;
        if wish != Vec3::ZERO {
            self.f.wish_t += dt;
        }
        self.f.air_gain += host_gain.max(0.0);
        self.f.air_limited += limited;
        self.f.dist_h += h * dt;
        self.f.z += v.z * dt;
        self.f.z_max = self.f.z_max.max(self.f.z);
        self.f.peak_h = self.f.peak_h.max(h);
        if let Some(normal) = wall {
            self.f.wall_t += dt;
            self.run_peak = self.run_peak.max(flat(v - normal * v.dot(normal)));
        }
        if self.f.t >= self.next_trace && self.trace.len() < TRACE_MAX {
            self.trace.push([self.f.t, h, v.z]);
            self.next_trace += TRACE_STEP;
        }
        self.last_v = v;
        if let Some(mut p) = self.pending_move {
            p.frames += 1;
            self.pending_move = Some(p);
            if p.frames >= AIR_MOVE_SETTLE_FRAMES {
                self.finish_air_move(v);
            }
        }
    }

    pub fn run_started(&mut self, entry: f32, v_in: Vec3, v_out: Vec3, normal: Vec3, wish: Vec3, refreshed_air_moves: bool) {
        self.f.runs += 1;
        let along_out = flat(v_out - normal * v_out.dot(normal));
        self.run_peak = along_out;
        let h_in = flat(v_in);
        let approach = if h_in > 1e-3 {
            (flat_dot(v_in, normal).abs() / h_in).clamp(0.0, 1.0).asin().to_degrees()
        } else {
            f32::NAN
        };
        let fields = vec![
            format!("\"entry_h\":{}", n(entry)),
            format!("\"h_in\":{}", n(flat(v_in))),
            format!("\"vz_in\":{}", n(v_in.z)),
            format!("\"h_out\":{}", n(flat(v_out))),
            format!("\"along_out\":{}", n(along_out)),
            format!("\"vz_out\":{}", n(v_out.z)),
            format!("\"approach_deg\":{}", n(approach)),
            format!("\"stick\":\"{}\"", sector(wish_along(wish, v_out, normal))),
            format!("\"refreshed_air_moves\":{refreshed_air_moves}"),
        ];
        self.push("run_start", v_out, fields);
    }

    pub fn run_ended(&mut self, cause: &str, duration: f32, v_end: Vec3, normal: Vec3, wish: Vec3) {
        let fields = vec![
            format!("\"cause\":\"{cause}\""),
            format!("\"duration\":{}", n(duration)),
            format!("\"peak_along\":{}", n(self.run_peak)),
            format!("\"along_end\":{}", n(flat(v_end - normal * v_end.dot(normal)))),
            format!("\"stick\":\"{}\"", sector(wish_along(wish, v_end, normal))),
        ];
        self.push("run_end", v_end, fields);
    }

    pub fn kicked(&mut self, v_before: Vec3, v_after: Vec3, normal: Vec3, wish: Vec3, tier: i32, late: bool, wall_time: f32) {
        self.f.kicks += 1;
        let fields = vec![
            format!("\"late\":{late}"),
            format!("\"wall_time\":{}", n(wall_time)),
            format!("\"charge_tier\":{tier}"),
            format!("\"h_before\":{}", n(flat(v_before))),
            format!("\"h_after\":{}", n(flat(v_after))),
            format!("\"h_gain\":{}", n(flat(v_after) - flat(v_before))),
            format!("\"away_from_wall\":{}", n(v_after.dot(normal))),
            format!("\"along_after\":{}", n(flat(v_after - normal * v_after.dot(normal)))),
            format!("\"vz_after\":{}", n(v_after.z)),
            format!("\"stick\":\"{}\"", sector(wish_along(wish, v_before, normal))),
        ];
        self.push("kick", v_after, fields);
    }

    /// A dash or double jump started. The speed it produced is read a few frames later.
    pub fn air_move(&mut self, kind: i32) {
        if !self.airborne {
            return;
        }
        match kind {
            AIR_DASH => self.f.dashes += 1,
            DOUBLE_JUMP => self.f.double_jumps += 1,
            _ => {}
        }
        if self.pending_move.is_some() {
            let now = self.last_v;
            self.finish_air_move(now);
        }
        self.pending_move = Some(PendingMove { kind, h_before: flat(self.last_v), vz_before: self.last_v.z, frames: 0 });
    }

    fn finish_air_move(&mut self, v_now: Vec3) {
        let Some(p) = self.pending_move.take() else { return };
        let fields = vec![
            format!("\"kind\":\"{}\"", if p.kind == AIR_DASH { "air_dash" } else { "double_jump" }),
            format!("\"h_before\":{}", n(p.h_before)),
            format!("\"h_after\":{}", n(flat(v_now))),
            format!("\"h_gain\":{}", n(flat(v_now) - p.h_before)),
            format!("\"vz_before\":{}", n(p.vz_before)),
            format!("\"vz_after\":{}", n(v_now.z)),
            format!("\"frames\":{}", p.frames),
        ];
        self.push("air_move", v_now, fields);
    }

    /// V is back on the ground.
    pub fn landed(&mut self) {
        if !self.airborne {
            return;
        }
        if self.pending_move.is_some() {
            let now = self.last_v;
            self.finish_air_move(now);
        }
        let f = self.f;
        let notable = f.runs + f.kicks + f.dashes + f.double_jumps > 0 || f.t >= NOTABLE_AIR_TIME;
        if notable {
            let fields = vec![
                format!("\"air_time\":{}", n(f.t)),
                format!("\"wall\":{}", f.runs + f.kicks > 0),
                format!("\"h_takeoff\":{}", n(f.h0)),
                format!("\"h_peak\":{}", n(f.peak_h)),
                format!("\"h_landing\":{}", n(flat(self.last_v))),
                format!("\"dist_h\":{}", n(f.dist_h)),
                format!("\"height_gain_max\":{}", n(f.z_max)),
                format!("\"wall_time\":{}", n(f.wall_t)),
                format!("\"air_gain\":{}", n(f.air_gain)),
                format!("\"air_limited\":{}", n(f.air_limited)),
                format!("\"wish_time\":{}", n(f.wish_t)),
                format!("\"runs\":{}", f.runs),
                format!("\"kicks\":{}", f.kicks),
                format!("\"air_dashes\":{}", f.dashes),
                format!("\"double_jumps\":{}", f.double_jumps),
                format!(
                    "\"trace\":[{}]",
                    self.trace.iter().map(|p| format!("[{},{},{}]", n(p[0]), n(p[1]), n(p[2]))).collect::<Vec<_>>().join(",")
                ),
            ];
            self.push("flight_end", self.last_v, fields);
        }
        self.airborne = false;
    }
}

fn flat_dot(v: Vec3, normal: Vec3) -> f32 {
    v.x * normal.x + v.y * normal.y
}
