// Contact sensor, shadow mode: the controller's own collision report read beside the three-height
// raycasts, compared frame by frame, never driving anything. If the two agree, a later step can
// drop the rays. Logs `sensor_diff` after two consecutive disagreeing frames and a `sensor_sum`
// every 300 air frames. The report may be empty in the air: that is counted, not assumed.

public class CfSensorStats {
  public let frames: Int32;
  public let compared: Int32;
  public let reportsNonEmpty: Int32;
  public let contactWall: Int32;
  public let rayWall: Int32;
  public let hasMismatch: Int32;
  public let normalMismatch: Int32;
  public let heightsMismatch: Int32;
  public let diffs: Int32;
  public let streak: Int32;
  public let minDot: Float;
  public let startsSeen: Int32;
  public let startsWithContact: Int32;
  public let sinceStart: Int32;
  public let wasRunning: Bool;
  public let usableNormals: Int32;
  public let normalAgree: Int32;
  public let minNormalDot: Float;
}

// What the collision report says about a wall, as the controller would read it.
public func CyberfallContactReading(scriptInterface: ref<StateGameScriptInterface>, position: Vector4, velocity: Vector4, lastNormal: Vector4, k: ref<CyberfallK>, out hitCount: Int32, out wallHits: Int32, out usableNormals: Int32, out agree: Int32, out minDot: Float) -> ref<CfReading> {
  let reading: ref<CfReading> = new CfReading();
  reading.has = false;
  reading.normal = CfV(0.0, 0.0, 0.0);
  let hits: array<ControllerHit> = scriptInterface.GetCollisionReport();
  hitCount = ArraySize(hits);
  wallHits = 0;
  usableNormals = 0;
  agree = 0;
  minDot = 1.0;
  let radius: Float = 0.40;
  let centre: Vector4 = position + new Vector4(0.0, 0.0, 0.9, 0.0);
  let bestScore: Float = -1000.0;
  let best: Vector4 = CfV(0.0, 0.0, 0.0);
  let bestPos: Vector4 = best;
  let i: Int32 = 0;
  while i < hitCount {
    let rel: Float = hits[i].worldPos.Z - position.Z;
    let n: Vector4 = hits[i].worldNormal;
    // Vanilla never reads worldNormal; it rebuilds the direction from worldPos. Count how often the two agree.
    if CfDot(n, n) >= 0.25 && rel > 0.3 && rel < 1.7 {
      let derived: Vector4 = Vector4.Normalize2D(centre - hits[i].worldPos);
      let d: Float = Vector4.Dot2D(Vector4.Normalize2D(n), derived);
      usableNormals += 1;
      minDot = MinF(minDot, d);
      if d >= 0.9 {
        agree += 1;
      };
    };
    if CfDot(n, n) < 0.25 {
      // No usable normal in the report: face the hit from the player's centre.
      n = Vector4.Normalize2D(centre - hits[i].worldPos);
    };
    if AbsF(n.Z) < k.wallMaxNormalZ && rel > 0.3 && rel < 1.7 {
      wallHits += 1;
      // Prefer the wall already being run on; otherwise the one most opposed to the velocity.
      let score: Float = CfDot(lastNormal, lastNormal) > 0.0 ? CfDot(Vector4.Normalize2D(n), lastNormal) : -CfDot(Vector4.Normalize2D(n), Vector4.Normalize2D(velocity));
      if score > bestScore {
        bestScore = score;
        best = Vector4.Normalize2D(n);
        bestPos = hits[i].worldPos;
      };
    };
    i += 1;
  };
  if wallHits == 0 {
    return reading;
  };
  reading.has = true;
  reading.normal = best;
  reading.distance = MaxF(Vector4.Dot2D(centre - bestPos, best) - radius, 0.0);
  reading.heights = 1;
  return reading;
}

// Two short rays straight into the wall at knee and head height count the heights a contact saw.
public func CyberfallContactHeights(scriptInterface: ref<StateGameScriptInterface>, position: Vector4, wall: Vector4, k: ref<CyberfallK>) -> Int32 {
  let queries: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(scriptInterface.owner.GetGame());
  let hit: TraceResult;
  let seen: Int32 = 1;
  let reach: Float = 0.40 + k.stickDistance;
  let low: Vector4 = position + new Vector4(0.0, 0.0, 0.4, 0.0);
  let high: Vector4 = position + new Vector4(0.0, 0.0, 1.4, 0.0);
  if queries.SyncRaycastByCollisionGroup(low, low - wall * reach, n"Static", hit, true, false) {
    seen += 1;
  };
  if queries.SyncRaycastByCollisionGroup(high, high - wall * reach, n"Static", hit, true, false) {
    seen += 1;
  };
  return seen;
}

public func CyberfallSensorCompare(sys: ref<CyberfallSystem>, scriptInterface: ref<StateGameScriptInterface>, position: Vector4, velocity: Vector4, rays: ref<CfReading>, wall: ref<CfWall>) -> Void {
  let st: ref<CfSensorStats> = sys.sensor;
  let k: ref<CyberfallK> = wall.k;
  let hitCount: Int32;
  let wallHits: Int32;
  let usable: Int32;
  let agree: Int32;
  let nd: Float;
  let contact: ref<CfReading> = CyberfallContactReading(scriptInterface, position, velocity, wall.state.running ? wall.state.normal : wall.state.lastNormal, k, hitCount, wallHits, usable, agree, nd);
  st.usableNormals += usable;
  st.normalAgree += agree;
  if usable > 0 {
    st.minNormalDot = st.usableNormals == usable ? nd : MinF(st.minNormalDot, nd);
  };
  if contact.has {
    contact.heights = CyberfallContactHeights(scriptInterface, position, contact.normal, k);
  };
  st.frames += 1;
  if hitCount > 0 {
    st.reportsNonEmpty += 1;
  };
  if contact.has {
    st.contactWall += 1;
  };
  if rays.has {
    st.rayWall += 1;
  };
  // Run starts: does contact see the wall within two frames?
  if wall.Started() {
    st.startsSeen += 1;
    st.sinceStart = 0;
  };
  if wall.state.running {
    st.sinceStart += 1;
    if st.sinceStart <= 2 && contact.has {
      st.startsWithContact += 1;
      st.sinceStart = 100;
    };
  };
  st.wasRunning = wall.state.running;
  // Rays see 0.3 m out, contact sees 0: compare only when the ray gap is tiny or contact has a wall.
  let comparable: Bool = contact.has || (rays.has && rays.distance <= 0.05);
  let diff: Bool = false;
  let dot: Float = 1.0;
  if comparable {
    st.compared += 1;
    if NotEquals(contact.has, rays.has) {
      st.hasMismatch += 1;
      diff = true;
    } else {
      if contact.has {
        dot = CfDot(contact.normal, rays.normal);
        st.minDot = st.compared == 1 ? dot : MinF(st.minDot, dot);
        if dot < 0.985 {
          st.normalMismatch += 1;
          diff = true;
        };
        if NotEquals(Cast<Float>(contact.heights) >= k.minHeights, Cast<Float>(rays.heights) >= k.minHeights) {
          st.heightsMismatch += 1;
          diff = true;
        };
      };
    };
  };
  st.streak = diff ? st.streak + 1 : 0;
  if st.streak == 2 {
    st.diffs += 1;
    if st.diffs <= 60 {
      CyberfallLog("sensor_diff", "\"hits\":" + IntToString(hitCount) + ",\"wall_hits\":" + IntToString(wallHits)
        + ",\"rays\":{\"has\":" + (rays.has ? "true" : "false") + ",\"n\":" + CyberfallVec(rays.normal) + ",\"gap\":" + CyberfallF(rays.distance) + ",\"heights\":" + IntToString(rays.heights)
        + "},\"contact\":{\"has\":" + (contact.has ? "true" : "false") + ",\"n\":" + CyberfallVec(contact.normal) + ",\"gap\":" + CyberfallF(contact.distance) + ",\"heights\":" + IntToString(contact.heights)
        + "},\"dot\":" + CyberfallF(dot) + ",\"running\":" + (wall.state.running ? "true" : "false"));
    };
  };
  if st.frames % 300 == 0 {
    CyberfallLog("sensor_sum", "\"frames\":" + IntToString(st.frames) + ",\"report_nonempty\":" + IntToString(st.reportsNonEmpty) + ",\"ray_wall\":" + IntToString(st.rayWall)
      + ",\"contact_wall\":" + IntToString(st.contactWall) + ",\"compared\":" + IntToString(st.compared) + ",\"has_mismatch\":" + IntToString(st.hasMismatch)
      + ",\"normal_mismatch\":" + IntToString(st.normalMismatch) + ",\"heights_mismatch\":" + IntToString(st.heightsMismatch) + ",\"diffs\":" + IntToString(st.diffs)
      + ",\"min_dot\":" + CyberfallF(st.minDot) + ",\"world_normals\":" + IntToString(st.usableNormals) + ",\"world_normals_agree\":" + IntToString(st.normalAgree) + ",\"world_normal_min_dot\":" + CyberfallF(st.minNormalDot) + ",\"run_starts\":" + IntToString(st.startsSeen) + ",\"starts_with_contact_in_2\":" + IntToString(st.startsWithContact));
  };
}
