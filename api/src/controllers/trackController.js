import { Recording } from '../models/musicbrainz/index.js';
import { withCache, TTLS } from '../services/cache/redisClient.js';
import { DownloadTask } from '../models/index.js';
import { getPresignedUrl, getObjectStream, getObjectMetadata } from '../services/storage/minioClient.js';
import downloadQueue from '../queues/downloadQueue.js';
import mime from 'mime-types'; 
async function getOrCreateTask(trackMbid) {
  let task;
  let created;
  try {
    [task, created] = await DownloadTask.findOrCreate({
      where: { track_mbid: trackMbid },
      defaults: { track_mbid: trackMbid, status: 'pending' },
    });
  } catch (err) {
    if (err.name === 'SequelizeUniqueConstraintError') {
      task = await DownloadTask.findOne({ where: { track_mbid: trackMbid } });
      if (!task) throw err;
      created = false;
    } else {
      throw err;
    }
  }

  if (created) {
    await downloadQueue.add({ trackMbid: trackMbid, taskId: task.id }, { jobId: trackMbid });
  } else if (task.status === 'failed') {
    await task.update({ status: 'pending', retries: 0, updated_at: new Date() });
    await downloadQueue.add({ trackMbid: trackMbid, taskId: task.id }, { jobId: trackMbid });
  }

  return task;
}

export const stream = async (req, res, next) => {
  try {
    const { mbid } = req.params;
    const recording = await withCache(`mb:recording:${mbid}`, TTLS.mbEntity, () =>
      Recording.findOne({ where: { gid: mbid }, raw: true })
    );
    if (!recording) return res.status(404).json({ error: 'Track not found' });
    const task = await getOrCreateTask(mbid);
    if (task.status !== 'completed' || !task.source_url) {
      return res.status(202).json({ taskId: task.id, status: task.status });
    }
    const url = await getPresignedUrl(task.source_url);
    res.json({ streamUrl: url });
  } catch (err) {
    next(err);
  }
};

export const streamAudio = async (req, res, next) => {
  try {
    const { mbid } = req.params;

    const task = await getOrCreateTask(mbid);

    if (task.status === 'completed' && task.source_url) {
      const meta = await getObjectMetadata(task.source_url);
      const contentType = meta?.contentType || mime.lookup(task.source_url) || 'audio/mpeg';

      res.setHeader('Content-Type', contentType);
      res.setHeader('Content-Disposition', `inline; filename="${mbid}.${meta?.ext || 'mp3'}"`);

      const stream = await getObjectStream(task.source_url, req.headers.range);
      stream.pipe(res);
      stream.on('error', (err) => {
        console.error('Stream error:', err);
        if (!res.headersSent) {
          res.status(500).json({ error: 'Stream error' });
        }
        if (err.code === 'NoSuchKey') {
          task.update({ status: 'failed' }).catch(console.error);
        }
      });
    } else if (task.status === 'pending' || task.status === 'processing') {
      return res.status(202).json({ taskId: task.id, status: task.status });
    } else {
      return res.status(404).json({ error: 'Audio not available' });
    }
  } catch (err) {
    next(err);
  }
};

export const getTaskStatus = async (req, res, next) => {
  try {
    const task = await DownloadTask.findByPk(req.params.taskId);
    if (!task) {
      return res.status(404).json({ error: 'Task not found' });
    }

    const result = {
      taskId: task.id,
      status: task.status,
      source_url: task.source_url,
    };

    if (task.status === 'completed' && task.source_url) {
      result.progress = 100;
      result.streamUrl = await getPresignedUrl(task.source_url, 15 * 60);
    } else {
      const job = await downloadQueue.getJob(String(task.track_mbid));
      result.progress = job ? await job.progress() : 0;
      result.attemptsMade = job ? job.attemptsMade : task.retries;
    }

    res.json(result);
  } catch (err) {
    next(err);
  }
};