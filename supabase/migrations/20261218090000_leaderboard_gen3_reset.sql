-- =============================================================
-- Leaderboard generation 3 reset (anti-cheat)
-- 2.0.x accepted laps driven partly in reverse (about 50-70% of the
-- distance) and recorded U-turn times as sector times. Those records are
-- on every gen-2 board and in the championship.
--
-- Apply this together with the app release that bumps
-- LeaderboardIDs.generation to 3 (it also resets the championship).
-- =============================================================

-- 1. Raise the generation gate: 2.0.x clients send p_client_generation = 2
--    and are rejected, so they can no longer post exploited laps.
CREATE OR REPLACE FUNCTION upsert_lap_time(
    p_player_id TEXT,
    p_player_name TEXT,
    p_track_id TEXT,
    p_lap_time_ms INTEGER,
    p_client_generation INTEGER
) RETURNS VOID AS $$
BEGIN
    IF p_client_generation IS NULL OR p_client_generation < 3 THEN
        RAISE EXCEPTION 'client generation % is no longer supported',
            COALESCE(p_client_generation, 0);
    END IF;

    INSERT INTO lap_times (player_id, player_name, track_id, lap_time_ms)
    VALUES (p_player_id, p_player_name, p_track_id, p_lap_time_ms)
    ON CONFLICT (player_id, track_id)
    DO UPDATE SET
        player_name = EXCLUDED.player_name,
        lap_time_ms = EXCLUDED.lap_time_ms,
        updated_at = now()
    WHERE lap_times.lap_time_ms > EXCLUDED.lap_time_ms;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 2. Wipe tainted data. TRUNCATE does not fire row-level triggers, so
--    championship_standings is truncated explicitly as well.
TRUNCATE lap_times;
TRUNCATE championship_standings;
