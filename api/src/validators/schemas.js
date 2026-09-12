import { z } from 'zod';

export const uuidSchema = z.string().regex(/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i);

const typeEnum = z.enum(['artist', 'album', 'track']).transform(val => val);

// custom message for invalid type
export const typeSchema = z.string().refine(v => ['artist', 'album', 'track'].includes(v), {
  message: 'Invalid type parameter',
});

export const paginationQuery = {
  limit: z.coerce.number().int().optional(),
  offset: z.coerce.number().int().optional(),
};

// --- auth (permissive: controller handles required-field messages exactly) ---
export const registerSchema = {
  body: z.object({
    username: z.string().optional(),
    password: z.string().optional(),
  }),
};

export const loginSchema = registerSchema;

export const refreshSchema = {
  body: z.object({
    refreshToken: z.string().optional(),
  }),
};

// --- users ---
export const updateProfileSchema = {
  body: z.object({
    username: z.string().max(255).optional(),
  }).strict(),
};

// --- search ---
export const searchQuerySchema = {
  query: z.object({
    q: z.string().optional(),
    type: typeSchema.optional(),
    ...paginationQuery,
  }).strip(),
};

// --- playlists ---
export const playlistParamsSchema = {
  params: z.object({ gid: uuidSchema }),
};

export const createPlaylistSchema = {
  body: z.object({
    name: z.string({ required_error: 'name is required' }).min(1, 'name is required').max(255),
    description: z.string().optional(),
    is_public: z.boolean().optional(),
  }),
};

export const updatePlaylistSchema = createPlaylistSchema;

export const playlistTrackParamsSchema = {
  params: z.object({ gid: uuidSchema, track_mbid: uuidSchema }),
};

export const addTrackSchema = {
  params: z.object({ gid: uuidSchema }),
  body: z.object({
    track_mbid: uuidSchema,
    position: z.number().int().min(1).optional(),
  }),
};

export const reorderTracksSchema = {
  params: z.object({ gid: uuidSchema }),
  body: z.array(z.object({
    track_mbid: uuidSchema,
    position: z.number().int().min(1),
  })).min(1),
};

// --- favorites ---
export const favoritesQuerySchema = {
  query: z.object({
    type: z.string().optional(),
  }).passthrough(),
};

export const addFavoriteSchema = {
  body: z.object({
    item_type: typeSchema.optional(),
    item_mbid: uuidSchema.optional(),
  }),
};

export const deleteFavoriteSchema = {
  params: z.object({ id: uuidSchema }),
  query: z.object({
    type: typeSchema.optional(),
  }).passthrough(),
};

// --- tracks / albums / artists ---
export const mbidParamSchema = {
  params: z.object({ mbid: uuidSchema }),
};

export const taskIdParamSchema = {
  params: z.object({ taskId: z.coerce.number().int().positive() }),
};