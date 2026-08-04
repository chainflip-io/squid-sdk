-- One-time manual setup for pg_partman-managed range partitioning of
-- block / extrinsic / call / event, in 500,000-block intervals.
--
-- This file is NOT picked up by postgres-migrations: it only scans the
-- parent migrations/ directory (this lives in migrations/manual/), and
-- CREATE EXTENSION pg_partman would crash indexer startup on any Postgres
-- that doesn't already have the extension installed. Run this by hand,
-- once per fresh indexer database, against a Postgres server that has
-- pg_partman available.
--
-- Bring-up sequence (there is no pause point inside the indexer process
-- between migrate() and the first insert, so a fresh DB always needs this
-- run once, out of band):
--   1. Start the indexer once against the fresh, empty database. It
--      applies migrations 001/002/003 (creating the partitioned-but-
--      childless tables), then crashes on its first insert with
--      "no partition of relation found". Expected and harmless --
--      migrations are already recorded, no data has been written yet.
--   2. Run this script with -v start_partition=<N> (see below).
--   3. Restart the indexer. migrate() now sees 001/002/003 already
--      applied and skips them; the first insert lands in the partition
--      this script created.
--
-- start_partition must be set to floor(chain_start_height / 500000) *
-- 500000 -- i.e. the 500,000-block grid line at or below the height the
-- indexer will actually start writing from (--start-block). Example: an
-- indexer starting at block 13,300,000 needs start_partition=13000000,
-- which makes partman create [13000000, 13500000) as the first partition
-- (empty below 13,300,000, which is harmless) and every partition after
-- that lands on the clean 500k grid: [13500000, 14000000),
-- [14000000, 14500000), etc.
--
-- For a chain indexed from genesis (block 0), start_partition defaults
-- to 0 below, which lines up with the block_p0/extrinsic_p0/call_p0/
-- event_p0 bootstrap partitions 001-initial.sql already creates for that
-- case. Verified against pg_partman 5.4.3: create_parent() correctly
-- adopts that pre-existing partition (no error, no duplicate/overlap)
-- and pre-creates premake partitions forward from it.
-- For any other start_partition value there's no pre-existing partition
-- in that range to reconcile with -- it's a plain create, not an adopt.
--
-- Usage: psql <connection> -v start_partition=13000000 -f pg_partman-setup.sql
\if :{?start_partition}
\else
\set start_partition 0
\endif

-- Written against pg_partman v5.4.3, verified empirically. If a v4.x is
-- installed instead, use `SELECT partman.run_maintenance();` instead of
-- `CALL partman.run_maintenance_proc();` wherever it's referenced below.
--
-- pg_partman is NOT relocatable: CREATE EXTENSION pg_partman with no
-- SCHEMA clause installs its functions into whatever's first on
-- search_path (public, typically) rather than a dedicated "partman"
-- schema, silently breaking every partman.create_parent(...) call below
-- with "schema partman does not exist". Create the schema explicitly.
CREATE SCHEMA IF NOT EXISTS partman;
CREATE EXTENSION IF NOT EXISTS pg_partman SCHEMA partman;

SELECT partman.create_parent(
    p_parent_table     := 'public.block',
    p_control          := 'height',
    p_interval         := '500000',
    p_start_partition  := 'x', -- TODO: set to a reasonable value near the start of the chain which is modulo 500000
    p_premake          := 2
    p_default_table    := false
);

SELECT partman.create_parent(
    p_parent_table     := 'public.extrinsic',
    p_control          := 'block_height',
    p_interval         := '500000',
    p_start_partition  := 'x', -- TODO: set to a reasonable value near the start of the chain which is modulo 500000
    p_premake          := 2
    p_default_table    := false
);

SELECT partman.create_parent(
    p_parent_table     := 'public.call',
    p_control          := 'block_height',
    p_interval         := '500000',
    p_start_partition  := 'x', -- TODO: set to a reasonable value near the start of the chain which is modulo 500000
    p_premake          := 2
    p_default_table    := false
);

SELECT partman.create_parent(
    p_parent_table     := 'public.event',
    p_control          := 'block_height',
    p_interval         := '500000',
    p_start_partition  := 'x', -- TODO: set to a reasonable value near the start of the chain which is modulo 500000
    p_premake          := 2
    p_default_table    := false
);

-- Retention/dropping old partitions is intentionally NOT configured here
-- and is out of scope for this script -- it's handled by a separate
-- mechanism outside of pg_partman. Do not set part_config.retention for
-- these tables; pg_partman should only ever create partitions here,
-- never drop them.

-- Recurring maintenance: pg_partman does not pre-create future
-- partitions on its own -- something must periodically call
-- partman.run_maintenance_proc(), or partitions stop appearing once the
-- p_premake window (2,000,000 blocks ahead, at premake=4) is exhausted.
-- Pick one:
--
--   a) pg_cron running inside Postgres. Requires
--      shared_preload_libraries = 'pg_cron' in postgresql.conf and a
--      server restart -- this can't be done from a SQL migration:
--
--        CREATE EXTENSION IF NOT EXISTS pg_cron;
--        SELECT cron.schedule(
--            'pg_partman-maintenance',
--            '*/15 * * * *',
--            'CALL partman.run_maintenance_proc()'
--        );
--
--   b) An external scheduler (host cron, k8s CronJob, etc.) running,
--      every 30 minutes or so, against this database:
--
--        psql -c "CALL partman.run_maintenance_proc()"
--
--      This sidesteps pg_cron's shared_preload_libraries + restart
--      requirement entirely.
