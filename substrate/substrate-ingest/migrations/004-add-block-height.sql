
ALTER TABLE event ADD COLUMN block_height bigint;
ALTER TABLE call ADD COLUMN block_height bigint;
ALTER TABLE extrinsic ADD COLUMN block_height bigint;


CREATE INDEX IDX_event__block_height ON event(block_height);
CREATE INDEX IDX_call__block_height ON call(block_height);
CREATE INDEX IDX_extrinsic__block_height ON extrinsic(block_height);
