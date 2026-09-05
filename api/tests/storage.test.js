import {
  internalMinioClient,
  initBucket,
  uploadBuffer,
  getPresignedUrl,
  getObjectMetadata,
  getObjectStream,
} from '../src/services/storage/minioClient.js';

const BUCKET = process.env.MINIO_BUCKET;
const OBJECT_KEY = 'test/sample-audio.mp3';
const PAYLOAD = Buffer.from('fake-mp3-data-for-tests');

beforeAll(async () => {
  await initBucket();
});

afterAll(async () => {
  await internalMinioClient.removeObject(BUCKET, OBJECT_KEY).catch(() => {});
});

describe('MinIO storage service', () => {
  it('should create the bucket if missing (idempotent)', async () => {
    await expect(initBucket()).resolves.not.toThrow();
    const exists = await internalMinioClient.bucketExists(BUCKET);
    expect(exists).toBe(true);
  });

  it('should upload a buffer and stat its metadata', async () => {
    await uploadBuffer(OBJECT_KEY, PAYLOAD, { 'Content-Type': 'audio/mpeg' });

    const meta = await getObjectMetadata(OBJECT_KEY);
    expect(meta).toBeTruthy();
    expect(meta.size).toBe(PAYLOAD.length);
  });

  it('should stream an object back with the same content', async () => {
    const stream = await getObjectStream(OBJECT_KEY);
    const chunks = [];
    for await (const chunk of stream) chunks.push(chunk);
    expect(Buffer.concat(chunks).toString()).toBe(PAYLOAD.toString());
  });

  it('should return a presigned URL for an existing object', async () => {
    const url = await getPresignedUrl(OBJECT_KEY, 60);
    expect(url).toMatch(/^https?:\/\//);
    expect(url).toContain(encodeURIComponent(OBJECT_KEY).replace(/%2F/g, '/'));
  });

  it('should fail metadata lookup for a missing object', async () => {
    await expect(getObjectMetadata('test/does-not-exist.mp3')).rejects.toThrow();
  });
});
