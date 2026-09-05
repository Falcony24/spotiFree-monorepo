-- Minimal MusicBrainz fixtures for the test database.
-- Matches the MBIDs hardcoded in the test suites. Idempotent (no constraints required).

BEGIN;

INSERT INTO artist (id, gid, name, sort_name)
SELECT 1, 'ed962474-bb85-47f9-b108-073184f09bc8', 'Test Artist', 'Test Artist'
WHERE NOT EXISTS (SELECT 1 FROM artist WHERE id = 1);

INSERT INTO artist_credit (id, name, artist_count, gid)
SELECT 1, 'Test Artist', 1, 'f47ac10b-58cc-4372-a567-0e02b2c3d479'
WHERE NOT EXISTS (SELECT 1 FROM artist_credit WHERE id = 1);

INSERT INTO artist_credit_name (artist_credit, position, artist, name, join_phrase)
SELECT 1, 0, 1, 'Test Artist', ''
WHERE NOT EXISTS (SELECT 1 FROM artist_credit_name WHERE artist_credit = 1 AND position = 0);

INSERT INTO release_group (id, gid, name, artist_credit)
SELECT 1, 'eb4db805-3c03-48d3-b6e7-0432de5f8bd3', 'Test Album', 1
WHERE NOT EXISTS (SELECT 1 FROM release_group WHERE id = 1);

INSERT INTO release (id, gid, name, artist_credit, release_group)
SELECT 1, '6b3b2d6e-1f2a-4c5d-8e9f-0a1b2c3d4e5f', 'Test Album', 1, 1
WHERE NOT EXISTS (SELECT 1 FROM release WHERE id = 1);

INSERT INTO medium (id, release, position, gid, track_count)
SELECT 1, 1, 1, '7c4c3e7f-2a3b-4d5e-9f0a-1b2c3d4e5f6a', 1
WHERE NOT EXISTS (SELECT 1 FROM medium WHERE id = 1);

INSERT INTO recording (id, gid, name, artist_credit, length)
SELECT 1, 'd3c4b7e2-8f9a-4b5c-9e2f-3a4b5c6d7e8f', 'Test Track', 1, 200000
WHERE NOT EXISTS (SELECT 1 FROM recording WHERE id = 1);

INSERT INTO recording (id, gid, name, artist_credit, length)
SELECT 2, '11111111-1111-1111-1111-111111111111', 'Second Track', 1, 180000
WHERE NOT EXISTS (SELECT 1 FROM recording WHERE id = 2);

INSERT INTO recording (id, gid, name, artist_credit, length)
SELECT 3, '22222222-2222-2222-2222-222222222222', 'Third Track', 1, 190000
WHERE NOT EXISTS (SELECT 1 FROM recording WHERE id = 3);

INSERT INTO recording (id, gid, name, artist_credit, length)
SELECT 4, '33333333-3333-3333-3333-333333333333', 'Fourth Track', 1, 210000
WHERE NOT EXISTS (SELECT 1 FROM recording WHERE id = 4);

INSERT INTO track (id, gid, recording, medium, position, number, name, artist_credit, length)
SELECT 1, '8d5d4f8a-3b4c-5e6f-0a1b-2c3d4e5f6a7b', 1, 1, 1, '1', 'Test Track', 1, 200000
WHERE NOT EXISTS (SELECT 1 FROM track WHERE id = 1);

SELECT setval('artist_id_seq', 100, true);
SELECT setval('artist_credit_id_seq', 100, true);
SELECT setval('release_group_id_seq', 100, true);
SELECT setval('release_id_seq', 100, true);
SELECT setval('medium_id_seq', 100, true);
SELECT setval('recording_id_seq', 100, true);
SELECT setval('track_id_seq', 100, true);

COMMIT;
