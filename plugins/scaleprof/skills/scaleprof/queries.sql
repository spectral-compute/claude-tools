-- PerfettoSQL queries for scaleprof traces (.json / .json.gz).
-- Run one section at a time:  trace_processor query -f <file-with-one-section> <trace>
-- or paste into an interactive session / `query --remote <session>`.
--
-- Trace layout (as imported by trace_processor):
--   slice.category ('cat'): 'API' (host API calls), 'sync' (API calls that blocked waiting for the GPU),
--                           'kernel', 'memory' (copies/memsets, plus "(host part)" async slices),
--                           'NVTX' (ranges/marks), 'error' (instant per failed API call).
--   Host threads are threads of the program's process. Each GPU is a process named "GPU <n> at <pci>: <arch>";
--   each stream is a thread of it, named after the stream ("Stream 2", "Legacy default stream", or an NVTX name).
--   Streams whose work overlapped get extra "(lane N)" threads.
--   Slice args are under 'args.*', e.g. extract_arg(arg_set_id, 'args.config.grid').
--   Flows (arrows) are in the flow table; their kind is extract_arg(arg_set_id, 'cat'):
--   'API call', 'Stream wait', 'Implicit sync', 'Synchronize', 'Graph dependency'.
--   Counter tracks: "<GPU> memory bytes" per process, "Kernels running" per GPU, and one per sampled counter.
--   All times are nanoseconds (CLOCK_MONOTONIC).

-- @ kernels: GPU time per kernel, heaviest first.
SELECT name AS kernel, COUNT(*) AS launches,
       ROUND(SUM(dur) / 1e6, 3) AS total_ms, ROUND(AVG(dur) / 1e3, 2) AS avg_us,
       ROUND(MIN(dur) / 1e3, 2) AS min_us, ROUND(MAX(dur) / 1e3, 2) AS max_us,
       ROUND(100.0 * SUM(dur) / (SELECT SUM(dur) FROM slice WHERE category = 'kernel'), 1) AS pct
FROM slice WHERE category = 'kernel'
GROUP BY name ORDER BY SUM(dur) DESC LIMIT 30;

-- @ longest-launches: the slowest individual launches, with configuration and occupancy.
SELECT s.name AS kernel, ROUND(s.dur / 1e3, 2) AS us,
       extract_arg(s.arg_set_id, 'args.launch') AS nth_launch,
       extract_arg(s.arg_set_id, 'args.config.grid') AS grid,
       extract_arg(s.arg_set_id, 'args.config.block') AS block,
       extract_arg(s.arg_set_id, 'args.config.VGPRs per thread') AS vgprs,
       extract_arg(s.arg_set_id, 'args.occupancy.theoretical (%)') AS occupancy_pct,
       extract_arg(s.arg_set_id, 'args.occupancy.limited by') AS limited_by,
       t.name AS stream
FROM slice s JOIN thread_track tt ON s.track_id = tt.id JOIN thread t USING (utid)
WHERE s.category = 'kernel'
ORDER BY s.dur DESC LIMIT 20;

-- @ streams: busy time per GPU stream (kernels + copies).
SELECT p.name AS gpu, t.name AS stream, COUNT(*) AS ops,
       ROUND(SUM(s.dur) / 1e6, 3) AS busy_ms,
       ROUND((MAX(s.ts + s.dur) - MIN(s.ts)) / 1e6, 3) AS span_ms
FROM slice s JOIN thread_track tt ON s.track_id = tt.id JOIN thread t USING (utid) JOIN process p USING (upid)
WHERE s.category IN ('kernel', 'memory')
GROUP BY p.name, t.name ORDER BY busy_ms DESC;

-- @ gpu-idle: per GPU, time between its first and last work with nothing running on any stream.
WITH work AS (
  SELECT t.upid, s.ts, s.ts + s.dur AS work_end
  FROM slice s JOIN thread_track tt ON s.track_id = tt.id JOIN thread t USING (utid)
  WHERE s.category IN ('kernel', 'memory')
), ordered AS (
  SELECT upid, ts, work_end,
         MAX(work_end) OVER (PARTITION BY upid ORDER BY ts ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS prev_end
  FROM work
)
SELECT p.name AS gpu,
       ROUND((MAX(work_end) - MIN(ts)) / 1e6, 3) AS span_ms,
       ROUND(SUM(MAX(ts - prev_end, 0)) / 1e6, 3) AS idle_ms,
       ROUND(100.0 * SUM(MAX(ts - prev_end, 0)) / (MAX(work_end) - MIN(ts)), 1) AS idle_pct,
       ROUND(MAX(MAX(ts - prev_end, 0)) / 1e6, 3) AS longest_gap_ms
FROM ordered JOIN process p USING (upid)
GROUP BY upid ORDER BY idle_ms DESC;

-- @ gpu-gaps: the longest idle gaps on each GPU, the work that ended each gap, and the API call that enqueued it.
WITH work AS (
  SELECT t.upid, s.id, s.ts, s.ts + s.dur AS work_end
  FROM slice s JOIN thread_track tt ON s.track_id = tt.id JOIN thread t USING (utid)
  WHERE s.category IN ('kernel', 'memory')
), ordered AS (
  SELECT upid, id, ts,
         MAX(work_end) OVER (PARTITION BY upid ORDER BY ts ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS prev_end
  FROM work
)
SELECT p.name AS gpu, ROUND((o.ts - o.prev_end) / 1e3, 1) AS gap_us,
       next_work.name AS next_work, cause.name AS caused_by_api_call
FROM ordered o JOIN process p USING (upid)
JOIN slice next_work ON next_work.id = o.id
LEFT JOIN flow f ON f.slice_in = o.id AND extract_arg(f.arg_set_id, 'cat') = 'API call'
LEFT JOIN slice cause ON cause.id = f.slice_out
WHERE o.ts > o.prev_end
ORDER BY gap_us DESC LIMIT 20;

-- @ gap-host: API calls and NVTX ranges on host threads during each GPU's 10 longest idle gaps.
-- API overlap well below gaps_total_us means the host was in its own code, outside the CUDA API.
WITH work AS (
  SELECT t.upid, s.ts, s.ts + s.dur AS work_end
  FROM slice s JOIN thread_track tt ON s.track_id = tt.id JOIN thread t USING (utid)
  WHERE s.category IN ('kernel', 'memory')
), ordered AS (
  SELECT upid, ts,
         MAX(work_end) OVER (PARTITION BY upid ORDER BY ts ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS prev_end
  FROM work
), gaps AS (
  SELECT upid, prev_end AS gap_start, ts AS gap_end FROM ordered
  WHERE ts > prev_end ORDER BY ts - prev_end DESC LIMIT 10
), host AS (
  SELECT s.category, s.name, s.ts, s.ts + s.dur AS host_end, t.name AS thread
  FROM slice s JOIN thread_track tt ON s.track_id = tt.id JOIN thread t USING (utid)
  WHERE s.category IN ('API', 'sync', 'NVTX')
    AND t.upid NOT IN (SELECT upid FROM process WHERE name GLOB 'GPU *')
)
SELECT p.name AS gpu, h.category, h.name AS host_activity, h.thread, COUNT(*) AS overlaps,
       ROUND(SUM(MIN(h.host_end, g.gap_end) - MAX(h.ts, g.gap_start)) / 1e3, 1) AS overlap_us,
       ROUND((SELECT SUM(gap_end - gap_start) FROM gaps g2 WHERE g2.upid = g.upid) / 1e3, 1) AS gaps_total_us
FROM gaps g JOIN process p USING (upid)
JOIN host h ON h.ts < g.gap_end AND h.host_end > g.gap_start
GROUP BY p.name, h.category, h.name, h.thread ORDER BY h.category = 'NVTX', overlap_us DESC LIMIT 20;

-- @ spans: per process, host time from first to last API call, and GPU time from first to last work.
SELECT p.name AS process, 'host' AS side, COUNT(*) AS slices,
       ROUND((MAX(s.ts + s.dur) - MIN(s.ts)) / 1e6, 3) AS span_ms
FROM slice s JOIN thread_track tt ON s.track_id = tt.id JOIN thread t USING (utid) JOIN process p USING (upid)
WHERE s.category IN ('API', 'sync') GROUP BY p.upid
UNION ALL
SELECT p.name, 'GPU', COUNT(*), ROUND((MAX(s.ts + s.dur) - MIN(s.ts)) / 1e6, 3)
FROM slice s JOIN thread_track tt ON s.track_id = tt.id JOIN thread t USING (utid) JOIN process p USING (upid)
WHERE s.category IN ('kernel', 'memory') GROUP BY p.upid;

-- @ api: host time per API call. blocked_ms is time in calls that waited for the GPU ('sync').
SELECT name AS api, COUNT(*) AS calls,
       ROUND(SUM(dur) / 1e6, 3) AS total_ms, ROUND(AVG(dur) / 1e3, 2) AS avg_us, ROUND(MAX(dur) / 1e3, 2) AS max_us,
       SUM(category = 'sync') AS blocked_calls,
       ROUND(SUM(IIF(category = 'sync', dur, 0)) / 1e6, 3) AS blocked_ms
FROM slice WHERE category IN ('API', 'sync')
GROUP BY name ORDER BY total_ms DESC LIMIT 30;

-- @ blocking: the longest calls that blocked, and what they waited for.
SELECT s.name AS api, ROUND(s.dur / 1e3, 1) AS us,
       extract_arg(s.arg_set_id, 'args.waited for') AS waited_for, t.name AS thread
FROM slice s JOIN thread_track tt ON s.track_id = tt.id JOIN thread t USING (utid)
WHERE s.category = 'sync'
ORDER BY s.dur DESC LIMIT 20;

-- @ launch-latency: from each API call's start to its GPU work's start, and time queued after the call returned.
SELECT w.name AS work, COUNT(*) AS n,
       ROUND(AVG(w.ts - api.ts) / 1e3, 1) AS avg_call_to_start_us,
       ROUND(MAX(w.ts - api.ts) / 1e3, 1) AS max_call_to_start_us,
       ROUND(AVG(extract_arg(w.arg_set_id, 'args.queued (µs)')), 1) AS avg_queued_us
FROM flow f
JOIN slice api ON api.id = f.slice_out
JOIN slice w ON w.id = f.slice_in
WHERE extract_arg(f.arg_set_id, 'cat') = 'API call' AND w.category IN ('kernel', 'memory')
GROUP BY w.name ORDER BY avg_call_to_start_us DESC;

-- @ memory: copies and memsets by name/direction/implementation, with bandwidth.
SELECT name, extract_arg(arg_set_id, 'args.implementation') AS implementation,
       extract_arg(arg_set_id, 'args.staged in pinned memory') AS staged,
       COUNT(*) AS ops, SUM(extract_arg(arg_set_id, 'args.bytes')) AS bytes,
       ROUND(SUM(dur) / 1e6, 3) AS total_ms,
       ROUND(SUM(extract_arg(arg_set_id, 'args.bytes')) * 1.0 / SUM(dur), 2) AS avg_gb_per_s
FROM slice
WHERE category = 'memory' AND name NOT GLOB '* (host part)'
GROUP BY 1, 2, 3 ORDER BY total_ms DESC;

-- @ errors: failed API calls.
SELECT s.name AS error, extract_arg(s.arg_set_id, 'args.API') AS api,
       extract_arg(s.arg_set_id, 'args.error message') AS message, COUNT(*) AS n, MIN(s.ts) AS first_ts
FROM slice s WHERE s.category = 'error'
GROUP BY 1, 2, 3 ORDER BY n DESC;

-- @ nvtx: wall time per NVTX range name, and GPU time of the kernels launched inside those ranges.
-- Kernels are matched through their launching API call, so they count even if they ran after the range ended.
-- Ranges from nvtxRangeStart/End are on process tracks and don't contain API calls, so their kernel_ms is NULL.
WITH ranges AS (
  SELECT id, name, ts, dur, track_id FROM slice WHERE category = 'NVTX' AND dur > 0
), kernels AS (
  SELECT r.name, SUM(w.dur) AS dur
  FROM ranges r
  JOIN slice api ON api.track_id = r.track_id AND api.ts >= r.ts AND api.ts < r.ts + r.dur
                AND api.category IN ('API', 'sync')
  JOIN flow f ON f.slice_out = api.id AND extract_arg(f.arg_set_id, 'cat') = 'API call'
  JOIN slice w ON w.id = f.slice_in AND w.category = 'kernel'
  GROUP BY r.name
)
SELECT r.name AS range, COUNT(*) AS instances, ROUND(SUM(r.dur) / 1e6, 3) AS wall_ms,
       ROUND(k.dur / 1e6, 3) AS kernel_ms
FROM ranges r LEFT JOIN kernels k USING (name)
GROUP BY r.name ORDER BY wall_ms DESC;

-- @ nvtx-breakdown: per NVTX range name, the average time per range instance of each kind of GPU work it enqueued
-- and of each API call made in it. Shows what one iteration (or other repeated range) consists of.
WITH ranges AS (
  SELECT id, name, ts, dur, track_id FROM slice WHERE category = 'NVTX' AND dur > 0
), counts AS (
  SELECT name, COUNT(*) AS instances, AVG(dur) AS avg_dur FROM ranges GROUP BY name
), calls AS (
  SELECT r.name AS range, api.id, api.name, api.category, api.dur
  FROM ranges r
  JOIN slice api ON api.track_id = r.track_id AND api.ts >= r.ts AND api.ts < r.ts + r.dur
                AND api.category IN ('API', 'sync')
), items AS (
  SELECT range, 'host: ' || name || IIF(category = 'sync', ' (blocked)', '') AS item, dur FROM calls
  UNION ALL
  SELECT c.range, 'GPU: ' || w.name, w.dur
  FROM calls c
  JOIN flow f ON f.slice_out = c.id AND extract_arg(f.arg_set_id, 'cat') = 'API call'
  JOIN slice w ON w.id = f.slice_in AND w.category IN ('kernel', 'memory')
)
SELECT i.range, ROUND(c.avg_dur / 1e3, 1) AS range_avg_us, i.item,
       ROUND(1.0 * COUNT(*) / c.instances, 2) AS per_range, ROUND(SUM(i.dur) / c.instances / 1e3, 1) AS us_per_range
FROM items i JOIN counts c ON c.name = i.range
GROUP BY i.range, i.item ORDER BY i.range, us_per_range DESC;

-- @ counters: hardware counters read with --counters, per kernel (averages over counted launches).
SELECT s.name AS kernel, REPLACE(a.key, 'args.counters.', '') AS counter,
       COUNT(*) AS launches, ROUND(AVG(COALESCE(a.real_value, a.int_value)), 3) AS avg,
       MIN(COALESCE(a.real_value, a.int_value)) AS min, MAX(COALESCE(a.real_value, a.int_value)) AS max
FROM slice s JOIN args a USING (arg_set_id)
WHERE s.category = 'kernel' AND a.key GLOB 'args.counters.*'
GROUP BY 1, 2 ORDER BY 1, 2;

-- @ sampled-counters: --sample-counters tracks, plus memory-in-use and kernels-running tracks.
SELECT t.name AS track, COUNT(*) AS samples,
       ROUND(MIN(c.value), 3) AS min, ROUND(AVG(c.value), 3) AS avg, ROUND(MAX(c.value), 3) AS max
FROM counter c JOIN counter_track t ON c.track_id = t.id
GROUP BY t.name ORDER BY t.name;

-- @ metadata: command line, versions, GPU clocks and memory.
SELECT REPLACE(name, 'json_metadata.', '') AS key, COALESCE(str_value, CAST(int_value AS TEXT)) AS value
FROM metadata WHERE name GLOB 'json_metadata.*' ORDER BY key;
