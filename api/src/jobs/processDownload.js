import ytdlp from 'yt-dlp-exec';
import path from 'path';
import fs from 'fs';
import os from 'os';
import crypto from 'crypto';
import { uploadFile } from '../services/storage/minioClient.js';
import { Recording, ArtistCreditName, Artist } from '../models/musicbrainz/index.js';
import { DownloadTask } from '../models/index.js';
import levenshtein from 'fast-levenshtein';

const MIN_SCORE = parseFloat(process.env.DOWNLOAD_MIN_SCORE || '0.5');
const PARALLEL_DOWNLOADS = parseInt(process.env.DOWNLOAD_PARALLEL_CANDIDATES || '3', 10);

export default async function processDownloadJob(job) {
  const { trackMbid, taskId } = job.data;
  let jobTempDir = null;
  let finalTempFilePath = null;

  try {
    if (taskId) {
      await DownloadTask.update(
        { status: 'processing', updated_at: new Date() },
        { where: { id: taskId } }
      );
    }
    await job.progress(5);

    const metadata = await getTrackMetadata(trackMbid);
    await job.progress(20);

    const candidates = await findYouTubeCandidates(metadata);
    if (!candidates.length) throw new Error('No YouTube results found');
    await job.progress(35);

    jobTempDir = path.join(os.tmpdir(), `download-job-${taskId}`);
    if (!fs.existsSync(jobTempDir)) fs.mkdirSync(jobTempDir, { recursive: true });

    let bestResult = null;

    const parallelBatch = candidates.slice(0, PARALLEL_DOWNLOADS);
    const settled = await Promise.allSettled(
      parallelBatch.map(async (candidate) => {
        const uniqueSuffix = `${Date.now()}_${crypto.randomBytes(4).toString('hex')}`;
        const candidateOutputPath = path.join(jobTempDir, `candidate_${uniqueSuffix}`);
        const downloadedPath = await downloadFromYouTubeUrl(candidate.url, candidateOutputPath);
        return { candidate, downloadedPath };
      })
    );

    settled.forEach((result, idx) => {
      if (result.status === 'rejected') {
        const candidate = parallelBatch[idx];
        console.warn(`Failed to download ${candidate.title} (${candidate.url}): ${result.reason.message}`);
      }
    });

    const successes = settled
      .filter(r => r.status === 'fulfilled')
      .map(r => r.value);

    if (successes.length) {
      const { candidate, downloadedPath } = successes[0];
      finalTempFilePath = downloadedPath;
      bestResult = candidate;
    } else {
      for (const candidate of candidates.slice(PARALLEL_DOWNLOADS)) {
        const uniqueSuffix = `${Date.now()}_${crypto.randomBytes(4).toString('hex')}`;
        const candidateOutputPath = path.join(jobTempDir, `candidate_${uniqueSuffix}`);
        try {
          const downloadedPath = await downloadFromYouTubeUrl(candidate.url, candidateOutputPath);
          finalTempFilePath = downloadedPath;
          bestResult = candidate;
          break;
        } catch (err) {
          console.warn(`Failed to download ${candidate.title} (${candidate.url}): ${err.message}`);
        }
      }
    }
    if (!bestResult) throw new Error('All YouTube attempts failed');

    console.log(`Downloaded to ${finalTempFilePath}`);
    await job.progress(80);

    const objectKey = `audio/${trackMbid}.mp3`;
    const encodeHeaderValue = (value) => {
      if (!value) return '';
      return /[^\x00-\x7F]/.test(value) ? encodeURIComponent(value) : value;
    };

    await uploadFile(objectKey, finalTempFilePath, {
      'Content-Type': 'audio/mpeg',
      'x-amz-meta-title': encodeHeaderValue(metadata.title),
      'x-amz-meta-artist': encodeHeaderValue(metadata.artist),
      'x-amz-meta-duration': metadata.duration?.toString() || ''
    });

    console.log(`Uploaded to MinIO: ${objectKey}`);

    await DownloadTask.update(
      {
        status: 'completed',
        source_url: objectKey,
        updated_at: new Date()
      },
      { where: { id: taskId } }
    );
    await job.progress(100);

    return { success: true, objectKey };
  } catch (error) {
    console.error('Download job failed:', error);
    if (taskId) {
      await DownloadTask.update(
        {
          status: 'failed',
          retries: job.attemptsMade,
          updated_at: new Date()
        },
        { where: { id: taskId } }
      );
    }
    throw error;
  } finally {
    if (jobTempDir && fs.existsSync(jobTempDir)) {
      fs.rmSync(jobTempDir, { recursive: true, force: true });
    }
  }
}

async function findYouTubeCandidates(metadata) {
  const searchQuery = `${metadata.artist} ${metadata.title}`;
  console.log(`Searching YouTube for: ${searchQuery}`);

  const entries = await ytdlp(`ytsearch30:${searchQuery}`, {
    dumpSingleJson: true,
    flatPlaylist: true,
    noPlaylist: true,
  });

  const list = entries?.entries || [];
  if (!list.length) return [];

  const penalizingWords = ['live', 'concert', 'tour', 'performance', 'on stage', 'live at', 'acoustic', 'cover', 'remix', 'instrumental', 'koncert'];
  const rewardingWords = ['official', 'original', 'music video', 'audio', 'studio', 'video'];

  const scored = list.map(entry => {
    const title = (entry.title || '').toLowerCase();
    const artistLower = metadata.artist.toLowerCase();
    const titleLower = metadata.title.toLowerCase();

    const artistSimilarity = stringSimilarity(artistLower, title);
    const titleSimilarity = stringSimilarity(titleLower, title);
    const similarity = artistSimilarity * 0.4 + titleSimilarity * 0.6;

    let durationScore = 1;
    if (metadata.duration && entry.duration) {
      const expectedDurationSec = metadata.duration / 1000;
      const diff = Math.abs(entry.duration - expectedDurationSec);
      durationScore = Math.max(0, 1 - diff / expectedDurationSec);
    }

    let penalty = 0;
    for (const word of penalizingWords) {
      if (title.includes(word)) penalty += 0.15;
    }
    let bonus = 0;
    for (const word of rewardingWords) {
      if (title.includes(word)) bonus += 0.1;
    }
    const totalScore = similarity * 0.6 + durationScore * 0.3 + bonus - penalty;
    console.log(`Candidate: ${entry.title} (duration: ${entry.duration}) -> score: ${totalScore.toFixed(3)}`);
    return { ...entry, totalScore };
  });

  const validCandidates = scored
    .filter(c => c.url && c.url.startsWith('http'))
    .sort((a, b) => b.totalScore - a.totalScore);

  const aboveThreshold = validCandidates.filter(c => c.totalScore >= MIN_SCORE);

  const selected = aboveThreshold.length ? aboveThreshold : validCandidates.slice(0, 1);

  console.log(`Found ${validCandidates.length} candidates, best: ${selected[0]?.title} (score ${selected[0]?.totalScore?.toFixed(3)})`);
  return selected;
}

function stringSimilarity(a, b) {
  if (!a || !b) return 0;
  const maxLen = Math.max(a.length, b.length);
  if (maxLen === 0) return 1;
  return 1 - levenshtein.get(a, b) / maxLen;
}

async function downloadFromYouTubeUrl(url, outputBasePath) {
  const dir = path.dirname(outputBasePath);
  if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
  await ytdlp(url, {
    extractAudio: true,
    audioFormat: 'mp3',
    output: `${outputBasePath}.%(ext)s`,
    noPlaylist: true,
    preferFreeFormats: true,
    'js-runtime': 'node',
  });

  const files = fs.readdirSync(dir).filter(f => f.startsWith(path.basename(outputBasePath)));
  if (!files.length) throw new Error('MP3 file not created');
  return path.join(dir, files[0]);
}

async function getTrackMetadata(trackMbid) {
  const recording = await Recording.findOne({
    where: { gid: trackMbid },
    include: [
      {
        model: ArtistCreditName,
        as: 'artistCreditNames',
        include: [{ model: Artist, as: 'Artist' }]
      }
    ]
  });
  if (!recording) throw new Error('Recording not found in MusicBrainz');

  const artistNames = recording.artistCreditNames
    .sort((a, b) => a.position - b.position)
    .map(acn => acn.name || acn.artist.name)
    .join(' ');

  return {
    title: recording.name,
    artist: artistNames,
    duration: recording.length
  };
}