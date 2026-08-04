
CREATE TABLE metadata (
    id varchar primary key,
    spec_name varchar not null,
    spec_version integer,
    block_height integer not null,
    block_hash char(66) not null,
    hex varchar not null
);


CREATE TABLE block (
    id char(16) not null,
    height integer not null,
    hash char(66) not null,
    parent_hash char(66) not null,
    state_root char(66) not null,
    extrinsics_root char(66) not null,
    timestamp timestamptz not null,
    validator varchar,
    spec_id text not null,
    primary key (id, height)
) PARTITION BY RANGE (height);


CREATE INDEX IDX_block__height ON block(height);
CREATE INDEX IDX_block__hash ON block(hash);
CREATE INDEX IDX_block__timestamp ON block(timestamp);
CREATE INDEX IDX_block__validator ON block(validator);


-- Bootstrap partition covering block 0 onward, named to match pg_partman's
-- id/serial partitioning convention (<table>_p<lower_bound>) so that
-- migrations/manual/pg_partman-setup.sql can later adopt it and take over
-- pre-creating partitions ahead of it. Without this, the very first insert
-- the indexer makes on a fresh database fails with "no partition of
-- relation found", since migrate() runs immediately before the first
-- write with no step in between to run the pg_partman setup script.
CREATE TABLE block_p0 PARTITION OF block FOR VALUES FROM (0) TO (5000);


CREATE TABLE extrinsic (
    id char(23) not null,
    block_id char(16) not null,
    block_height integer not null,
    index_in_block integer not null,
    version integer not null,
    signature jsonb,
    call_id varchar(30) not null,
    fee numeric,
    tip numeric,
    success bool not null,
    error jsonb,
    pos integer not null,
    hash char(66) not null,
    primary key (id, block_height),
    foreign key (block_id, block_height) references block (id, height) on delete cascade
) PARTITION BY RANGE (block_height);


CREATE INDEX IDX_extrinsic__block__index ON extrinsic(block_id, index_in_block);
CREATE INDEX IDX_extrinsic__call ON extrinsic(call_id);
CREATE INDEX IDX_extrinsic__hash ON extrinsic(hash);
CREATE INDEX IDX_extrinsic__signature ON extrinsic USING GIN (signature);
CREATE INDEX IDX_extrinsic__block_height ON extrinsic(block_height);


CREATE TABLE extrinsic_p0 PARTITION OF extrinsic FOR VALUES FROM (0) TO (5000);


CREATE TABLE call (
    id varchar(30) not null,
    parent_id varchar(30),
    block_id char(16) not null,
    block_height integer not null,
    extrinsic_id char(23) not null,
    name varchar not null,
    args jsonb,
    success bool not null,
    error jsonb,
    origin jsonb,
    pos integer not null,
    primary key (id, block_height),
    foreign key (block_id, block_height) references block (id, height) on delete cascade,
    foreign key (extrinsic_id, block_height) references extrinsic (id, block_height) on delete cascade,
    foreign key (parent_id, block_height) references call (id, block_height)
) PARTITION BY RANGE (block_height);


CREATE INDEX IDX_call__name__block ON call(name, block_id);
CREATE INDEX IDX_call__extrinsic__index ON call(extrinsic_id);
CREATE INDEX IDX_call__parent ON call(parent_id);
CREATE INDEX IDX_call__block ON call(block_id);
CREATE INDEX IDX_call__block_height ON call(block_height);


CREATE TABLE call_p0 PARTITION OF call FOR VALUES FROM (0) TO (5000);


CREATE TABLE event (
    id char(23) not null,
    block_id char(16) not null,
    block_height integer not null,
    index_in_block integer not null,
    phase varchar not null,
    extrinsic_id char(23),
    call_id varchar(30),
    name varchar not null,
    args jsonb,
    pos integer not null,
    primary key (id, block_height),
    foreign key (block_id, block_height) references block (id, height) on delete cascade,
    foreign key (extrinsic_id, block_height) references extrinsic (id, block_height) on delete cascade,
    foreign key (call_id, block_height) references call (id, block_height)
) PARTITION BY RANGE (block_height);


CREATE INDEX IDX_event__name__block ON event(name, block_id);
CREATE INDEX IDX_event__block__index ON event(block_id, index_in_block);
CREATE INDEX IDX_event__extrinsic ON event(extrinsic_id);
CREATE INDEX IDX_event__call ON event(call_id);
CREATE INDEX IDX_event__args ON event USING GIN (args);
CREATE INDEX IDX_event__block_height ON event(block_height);


CREATE TABLE event_p0 PARTITION OF event FOR VALUES FROM (0) TO (5000);


CREATE TABLE warning (
    block_id char(16),
    message varchar
);


CREATE TABLE frontier_evm_log (
    event_id char(23) primary key,
    contract char(42) not null,
    topic0 char(66),
    topic1 char(66),
    topic2 char(66),
    topic3 char(66)
);


CREATE INDEX IDX_evm_log__contract__event ON frontier_evm_log (contract, event_id);
CREATE INDEX IDX_evm_log__contract__topic0__event ON frontier_evm_log (contract, topic0, event_id);
CREATE INDEX IDX_evm_log__topic0__event ON frontier_evm_log (topic0, event_id);


CREATE TABLE gear_message_enqueued (
    event_id char(23) primary key,
    program varchar not null
);


CREATE INDEX IDX_gear_message_enqueued__program__event ON gear_message_enqueued(program, event_id);


CREATE TABLE gear_user_message_sent (
   event_id char(23) primary key,
   program varchar not null
);


CREATE INDEX IDX_gear_user_message_sent__program__event ON gear_user_message_sent(program, event_id);


CREATE TABLE contracts_contract_emitted (
    event_id char(23) primary key,
    contract varchar not null
);


CREATE INDEX IDX_contract_emitted__contract__event ON contracts_contract_emitted(contract, event_id);
