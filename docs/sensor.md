# contact sensor (step 9)

Shadow only: `Sensor.reds` reads `GetCollisionReport()` beside the three-height rays and logs
`sensor_diff` (after 2 disagreeing frames) and `sensor_sum` (every 300 air frames). It drives nothing.

Flip to authoritative when, over 60 runs and 5000 wall frames: contact agrees with the rays on 99% of
compared frames, normal dot is at least 0.985 on 99%, and contact has a wall within 2 frames of
`run_start` on 95% of starts (`starts_with_contact_in_2` / `run_starts`). After the flip, the `lost`
share and the median run time must be no worse than before. If `report_nonempty` stays 0 in the air,
the report is not filled there: keep the rays.
